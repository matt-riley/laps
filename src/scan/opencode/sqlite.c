// Small read-only bridge. SQL and all interpretation of OpenCode data live
// in Blood. Handles never outlive their owning connection or statement.
#include <sqlite3.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <stdio.h>
#include <sys/stat.h>
#include <errno.h>

// Use an immutable URI only for a standalone WAL-mode backup. Reject
// incomplete sidecar pairs rather than creating files or hiding WAL frames.
enum OpenMode { UNREADABLE, NORMAL, SNAPSHOT };

static enum OpenMode open_mode(const char *name) {
    unsigned char header[20];
    FILE *f = fopen(name, "rb");
    if (!f) return UNREADABLE;
    size_t n = fread(header, 1, sizeof(header), f);
    fclose(f);
    if (n != sizeof(header) || header[18] != 2 || header[19] != 2) return NORMAL;
    const char *suffixes[] = {"-wal", "-shm", "-journal"};
    int present[3];
    for (int i = 0; i < 3; ++i) {
        struct stat st;
        char *side = sqlite3_mprintf("%s%s", name, suffixes[i]);
        if (!side) return UNREADABLE;
        present[i] = lstat(side, &st) == 0;
        int invalid = present[i] ? !S_ISREG(st.st_mode) : errno != ENOENT;
        sqlite3_free(side);
        if (invalid) return UNREADABLE;
    }
    if (present[0] != present[1]) return UNREADABLE;
    return !present[0] && !present[2] ? SNAPSHOT : NORMAL;
}

static char *readonly_uri(const char *name, enum OpenMode mode) {
    static const char hex[] = "0123456789ABCDEF";
    char *uri = malloc(3 * strlen(name) + 32);
    if (!uri) return NULL;
    strcpy(uri, "file:");
    char *out = uri + 5;
    for (const unsigned char *p = (const unsigned char *)name; *p; ++p) {
        if (*p == '/' || (*p >= 'a' && *p <= 'z') || (*p >= 'A' && *p <= 'Z') ||
            (*p >= '0' && *p <= '9') || *p == '.' || *p == '-') *out++ = *p;
        else {
            *out++ = '%';
            *out++ = hex[*p >> 4];
            *out++ = hex[*p & 15];
        }
    }
    // SQLite's Unix VFS can create or rebuild the WAL index even for
    // SQLITE_OPEN_READONLY. Keep locking and read WAL frames when present.
    strcpy(out, mode == SNAPSHOT ? "?immutable=1" : "?readonly_shm=1");
    return uri;
}

uintptr_t laps_sqlite_open(const unsigned char *path, size_t n) {
    if (!n || n > 65535 || memchr(path, 0, n)) return 0;
    char *name = malloc(n + 1);
    if (!name) return 0;
    memcpy(name, path, n);
    name[n] = 0;
    // Canonicalise parent aliases such as macOS /var, rejecting symlink files.
    struct stat st;
    char *resolved = (lstat(name, &st) == 0 && S_ISREG(st.st_mode)) ? realpath(name, NULL) : NULL;
    free(name);
    if (!resolved) return 0;
    sqlite3 *db = NULL;
    int flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_URI;
    enum OpenMode mode = open_mode(resolved);
    name = mode == UNREADABLE ? NULL : readonly_uri(resolved, mode);
    free(resolved);
    if (!name) return 0;
#ifdef SQLITE_OPEN_NOFOLLOW
    flags |= SQLITE_OPEN_NOFOLLOW;
#endif
    int rc = sqlite3_open_v2(name, &db, flags, NULL);
    free(name);
    if (rc != SQLITE_OK || sqlite3_db_readonly(db, "main") != 1) goto fail;
    sqlite3_busy_timeout(db, 2000);
    if (sqlite3_exec(db, "PRAGMA query_only=ON; PRAGMA trusted_schema=OFF;"
                         "PRAGMA temp_store=MEMORY; BEGIN", NULL, NULL, NULL) != SQLITE_OK)
        goto fail;
    return (uintptr_t)db;
fail:
    sqlite3_close(db);
    return 0;
}

void laps_sqlite_close(uintptr_t db) {
    sqlite3_close((sqlite3 *)db);
}

uintptr_t laps_sqlite_prepare(uintptr_t db, const char *sql, size_t n,
                              const char *id, size_t len) {
    sqlite3_stmt *stmt = NULL;
    if (n > 65535 || len > 65535 ||
        sqlite3_prepare_v2((sqlite3 *)db, sql, (int)n, &stmt, NULL) != SQLITE_OK ||
        !stmt || !sqlite3_stmt_readonly(stmt) ||
        (len && sqlite3_bind_text(stmt, 1, id, (int)len, SQLITE_TRANSIENT) != SQLITE_OK)) {
        sqlite3_finalize(stmt);
        return 0;
    }
    return (uintptr_t)stmt;
}

void laps_sqlite_finish(uintptr_t stmt) {
    sqlite3_finalize((sqlite3_stmt *)stmt);
}

int32_t laps_sqlite_next(uintptr_t stmt) {
    int rc = sqlite3_step((sqlite3_stmt *)stmt);
    return rc == SQLITE_ROW ? 1 : rc == SQLITE_DONE ? 0 : -1;
}

// First call with an empty buffer to size it. Reject oversized payloads
// before allocating on the Blood side. No SQLite-owned pointer escapes.
int64_t laps_sqlite_text(uintptr_t handle, int32_t col, unsigned char *buf, size_t cap) {
    sqlite3_stmt *stmt = (sqlite3_stmt *)handle;
    if (col < 0 || col >= sqlite3_column_count(stmt)) return -1;
    if (sqlite3_column_type(stmt, col) == SQLITE_NULL) return 0;
    const unsigned char *text = sqlite3_column_text(stmt, col);
    int len = sqlite3_column_bytes(stmt, col);
    if (!text || len < 0 || len > 32 * 1024 * 1024) return -1;
    if (cap) {
        if ((size_t)len > cap) return -1;
        memcpy(buf, text, len);
    }
    return len;
}
