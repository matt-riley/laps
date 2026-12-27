"""Exercise the release CLI against synthetic live and copied SQLite databases."""

import json
from pathlib import Path
import shutil
import sqlite3
import subprocess
import sys
import tempfile


def snapshot(directory):
    return {p.name: (p.stat().st_mtime_ns, p.read_bytes()) for p in directory.iterdir()}


def check(directory, expected):
    before = snapshot(directory)
    result = subprocess.run(
        [sys.argv[1], "doctor", "--source", "opencode", "--root", directory, "--json"],
        capture_output=True, text=True,
    )
    assert snapshot(directory) == before, f"scan changed files in {directory.name}"
    report = json.loads(result.stdout)
    source = report["sources"][0]
    if expected is None:
        assert result.returncode == 1 and report["partial"] and source["skipped"] == 1
    else:
        assert result.returncode == 0 and not report["partial"]
        assert source["metrics"]["sessions"] == expected


with tempfile.TemporaryDirectory() as temp:
    root = Path(temp)
    live = root / "live ?#%"
    live.mkdir()
    db = sqlite3.connect(live / "opencode.db")
    try:
        assert db.execute("PRAGMA journal_mode=WAL").fetchone() == ("wal",)
        db.executescript("""
            CREATE TABLE session (id TEXT, parent_id TEXT, directory TEXT, time_created INTEGER);
            CREATE TABLE session_message (id TEXT, session_id TEXT, type TEXT, seq INTEGER, data TEXT);
            INSERT INTO session VALUES ('saved', NULL, '/demo', 1);
            PRAGMA wal_checkpoint(TRUNCATE);
            INSERT INTO session VALUES ('in-wal', NULL, '/demo', 2);
        """)
        # The second session is committed but exists only in the WAL.
        check(live, 2)
        for name, suffixes, expected in [
            ("standalone", [""], 1),
            ("complete", ["", "-wal", "-shm"], 2),
            ("missing-shm", ["", "-wal"], None),
            ("missing-wal", ["", "-shm"], None),
        ]:
            dest = root / name
            dest.mkdir()
            for suffix in suffixes:
                shutil.copyfile(live / ("opencode.db" + suffix), dest / ("opencode.db" + suffix))
            check(dest, expected)
    finally:
        db.close()
