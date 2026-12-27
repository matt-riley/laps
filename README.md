# laps

Explore tool use in Pi, Codex, Claude Code, Antigravity, OpenCode and
GitHub Copilot CLI on your machine. Find repeated file reads,
shell retries and unchanged command results. Check how much output each
agent records and compare equal periods. Estimate repeated tool time and
input cost by model, get recommendations for recurring problems and replay
read-only thresholds against the same history.
Written in Blood with a small C binding to the system SQLite library.

## Install

```sh
brew install matt-riley/tools/laps
```

Download prebuilt archives and SHA-256 checksums from
[GitHub Releases](https://github.com/matt-riley/laps/releases).
The executable uses the system SQLite library and runs without Blood,
mise or the SQLite command-line tool. On Debian and Ubuntu the runtime
package is `libsqlite3-0`.

### Pi Codemode telemetry

Install the optional [companion extension](extensions/laps.js) with Pi.
The Laps binary works without it. Homebrew updates the binary only.

```sh
pi install git:github.com/matt-riley/laps@v0.1.11
```

Restart Pi or run `/reload`. After using Codemode, check the fingerprint
count with `laps doctor --source pi --since 1d` and run `laps waste`.
If you use a source checkout, `pi install /absolute/path/to/laps` also
works. Choose one installation. The release archives include the same
extension. Tested with Pi 1.11.0.

The companion observes successful nested `read` and `bash` results. It adds
a random scope ID and up to 256 records to the outer Codemode message's
`details` in the local session. Each record contains the existing child ID
and tool name, UTF-8 byte count and an HMAC-SHA256 fingerprint of the text.
The key lives only in memory and changes on session start or extension
reload. Equal text within a scope is linkable. The extension stores no
extra arguments, commands, output text or key, and sends nothing over the
network. It skips missing, blank, non-text and recognised truncated results.

Laps joins records to `nestedCalls` by child ID within each wrapper.
Only matching requests with the same fingerprint, byte count and scope
qualify as confirmed repeats. Separate children in one batch can match.
Their recorded durations may overlap, and the script can discard all the
text before the model sees it. Laps uses the wrapper request's model rate
when available and never attributes a whole wrapper response to a child.

Old logs remain unchanged. Laps reports repeated successful nested
requests without comparable results separately, including recorded child
time when available. These counts can include polling or changed output.
They add nothing to confirmed repeats, tokens, time or cost. In JSON,
see `pi_nested` in `waste` and the per-source metrics in `doctor` and
`compare`. Equality tags and scope IDs stay out of reports.

## Run

```sh
laps doctor --since 30d
laps compare
laps analyse
laps recommend --source all --since 30d
laps waste --source all --since 30d
laps analyse --since 30d --top 10
laps simulate --read-limit 10,20,30,40 --repeat-limit 3
laps analyse --project my-repo --json
laps explain SESSION_ID_PREFIX
laps analyse --source codex --with-archive
laps simulate --source codex --top-level --read-limit 10,20,40
laps explain SESSION_ID_PREFIX --source codex --with-archive
laps analyse --source claude
laps simulate --source claude --top-level --read-limit 5,10,20,40
laps explain SESSION_ID_PREFIX --source claude
laps analyse --source antigravity
laps simulate --source agy --top-level --read-limit 10,20,30,40
laps explain SESSION_ID_PREFIX --source agy
laps analyse --source opencode --with-archive
laps simulate --source opencode --top-level --read-limit 10,20,40
laps explain SESSION_ID_PREFIX --source opencode --with-archive
laps analyse --source copilot
laps simulate --source copilot --top-level --read-limit 10,20,40
laps explain SESSION_ID_PREFIX --source copilot
```

Start with `analyse`, then copy a session prefix from a ranking into
`explain`. Reuse the same source, roots and filters. Rankings show the full
ID when the first 12 characters are shared by multiple selected sessions.
An exact ID takes precedence over a longer ID with the same prefix.
The timeline labels nested calls
with `+`, groups consecutive identical tool names from one result where
possible, and gives the earlier JSONL line or OpenCode row for repeats. In JSON mode
`detail.events` has one event per completed call with its 1-based source
line or row and the enclosing result's Unix time in milliseconds, or -1 if unknown.

### Check coverage with `doctor`

```sh
laps doctor
laps doctor --since 30d --json
laps doctor --source pi --root ./logs
```

Run this before interpreting a low repeat count. For example, a Pi Codemode
log without the companion may expose a hundred successful reads without recording any individual
results. Laps can count those calls but cannot tell whether the text changed.

- **Usable output** counts successful file reads and shell calls with a
  request key and captured text that passes the scanner's preview checks.
  A shell read counts once. Missing keys, marked previews and unavailable
  text explain the gap. Some agents strip previews before reporting text,
  so those appear as unavailable. Other tools and failed calls stay out of
  the denominator. Reread comparisons are a separate content check and
  can include previews. For direct Pi reads and Bash results, a true
  `details.truncated` or `details.truncation.truncated` flag, or a nonempty
  `details.fullOutputPath`, marks a preview. Laps never opens that path.
- **Confirmed repeats** use the same criteria as `waste`. The timed and
  priced counts show which repeats contribute to the estimates.
- **Status** distinguishes `no_history`, `no_matches`, `no_calls` and
  `no_candidates` from `observed` (no detected gaps in the measured fields),
  `limited` (known gaps) and `partial` (skipped inputs or invalid records).
  For Pi, `incomplete` counts Codemode blocks with incomplete child lists.
  Requests with an ID that still lack a result at a gap, branch change or
  end of file count as unfinished. A successful scan cannot detect unlogged activity.

### Compare two periods

```sh
laps compare
laps compare --source codex --project my-repo --since 14d
laps compare --since 2026-01-08 --until 2026-01-15 --json
```

The default compares the last seven rolling days up to now with the seven
days immediately before them. `--since` sets the current window's length or
start. `--until YYYY-MM-DD` sets an exclusive end at midnight UTC. The
example above compares January 1–7 with January 8–14. A single scan assigns
each session by its start time, including all its calls. Sessions that span
a boundary stay together. Undated sessions are counted separately and
excluded. Active sessions can still grow when you repeat the scan.

Read **change** as current minus previous. Compare errors and repeated
shell failures per 1,000 completed calls and confirmed repeats per 1,000
usable results. A missing denominator gives `n/a` (`null` in JSON). Check
the mix of agents, tasks and output coverage before attributing a change
to a fix. Repeated tokens, recorded time and estimated input cost use the
same assumptions as `waste` below.

Per-source rule counts show how many sessions match each recommendation
rule before cross-session thresholds and ranking. This keeps a rare
recurrence visible after a fix. Per-session thresholds still apply.
Use `--repeat-limit` to change the consecutive-read threshold.

Both commands default to all six sources. Select one with `--source`
when using `--root`. They support `--project`, `--with-archive`,
`--top-level` and `--json`. Neither report includes session IDs, project
names, model IDs or transcript text. The comparison JSON has `previous`,
`current`, `delta` and per-source results in `sources`. Check `partial`
before automating comparisons.

### Waste estimates

```sh
laps waste
laps waste --source all --with-archive --sort time
laps waste --source all --since 30d --sort tokens --top 10 --json
laps waste --source codex --project my-repo --bytes-per-token 3 --usd-per-million 2.50
```

`waste` looks for successful calls that repeated a result on a different
line or row, or in distinct fingerprinted Pi children on one line.
A read must match a previous read in the same read-only run.
A shell command must match its nearest invocation within the previous ten
completed calls. Both need the same request key and identical, nonempty
captured output. A shell read can qualify both ways and counts once. Laps
skips the first copy, failed calls, missing text and recognised truncated
previews. Opaque wrappers and unverified nested calls contribute no estimate.

- **Tool time** sums recorded durations for matched calls in Pi Codemode, Codex,
  Copilot and OpenCode where available. Check `timed` for coverage. Parallel work can
  overlap. **Adjacent gaps** measure time between matching consecutive results
  up to 60 seconds apart, including waits and model work. The two measures
  overlap. Neither tells you how long a person waited.
- **Output tokens** approximate the size of repeated text. Laps divides UTF-8
  bytes by `--bytes-per-token` (default 4) and rounds up once per aggregate.
  **Estimated input cost** is the price of sending that text once at the
  requesting model's uncached input rate. Pricing is automatic and offline.
  Tools can filter output. Generation, context replay, caching, service-tier
  adjustments and subscription pricing are outside this estimate.
- **Pi usage** is separate. For a Pi response requesting just one repeated
  call, Laps reports the whole response's logged token usage, including cache
  reads, and any logged USD cost. That includes the surrounding context.
  Do not add those figures to the output estimate.

Polling and verification can be useful. Review examples before changing a
workflow. Actual savings are unknown. Use `--sort calls` (default), `time`
or `tokens` to rank sessions by repeats, recorded runtime or repeated bytes.
`--top` limits examples only. Each example gives the first matching pair of
lines or rows for use with `explain`. JSON includes `totals`, per-source
coverage and estimates in `sources`, `top` sessions and a `partial` flag.
The report keeps commands, arguments and result text private. Project labels,
model IDs and session IDs can still be sensitive.

#### How model pricing works

Laps associates a repeat with its own request, so switching models during a
session can change the price. It reads the Codex turn context, Claude Code
and Pi assistant messages, OpenCode message metadata, Copilot tool or
assistant events, and explicit Antigravity planner model fields.

1. **Logged rate** (`pi-log`). When Pi supplies both a positive input cost
   and an uncached input count, Laps divides them to recover that response's
   unit price. This also works for a shared response. Its total cost stays
   out of the single-tool usage figures.
2. **Published rate** (`catalog` or `catalog-long`). The offline
   [rate table](src/analysis/pricing.blood) uses exact model IDs and standard USD prices
   checked on 26 December 2026 against [OpenAI](https://developers.openai.com/api/docs/pricing.md),
   [Codex model pages](https://developers.openai.com/api/docs/models/gpt-5.3-codex),
   [Anthropic](https://platform.claude.com/docs/en/about-claude/pricing)
   and [Google](https://ai.google.dev/gemini-api/docs/pricing).
   When input counts are available, Laps applies the listed long-context
   threshold. Codex uses the latest request input count in that turn.
   Missing sizes use the base rate. Prices are a snapshot and may differ
   from historical or negotiated rates.
3. **Unpriced**. Without either source of pricing, Laps keeps the call,
   timing and text size, and excludes the bytes from the cost. For a fixed
   scenario, `--usd-per-million N` overrides all rates, including unknowns.

JSON exposes `pricing`, `catalog_date` and a nullable `usd_per_million`
for the override. Each estimate has `rates`, `priced_repeats`,
`unpriced_bytes` and `scenario_usd`. A null cost means no priced results.
For cost, each model, rate and basis combination rounds its own token count
up once. Totals for sessions, sources and the combined report can differ
slightly through independent rounding.

### Recommendations

```sh
laps recommend
laps recommend --source all --with-archive --top 10
laps recommend --source codex --project my-repo --since 30d
laps recommend --source pi --repeat-limit 4 --json
```

`recommend` runs deterministic rules locally. It never calls a model, runs
a command from a log or changes your configuration. Each finding shows
the evidence, where to make a change, what to try and how to verify it.
All instructions come from fixed templates. For example, a failed zsh loop
using `path` can suggest using `file_path` instead. To verify that fix, check
that `command -v tail` gives the same answer before, during and after the loop.

Use `laps explain ID` with the example's individual `--source` and the original
archive and root settings. For each source Laps prefers a recent example,
then the highest match count, breaking ties by session ID. The span can
include unrelated work. After a change, repeat the scan with
`--since YYYY-MM-DD` and the same project and source filters. Compare similar
tasks and check coverage. A rule can disappear when it falls below threshold.

Recent sessions started in the last 30 days, within the selected history.
Laps uses UTC dates for recurrence and for examples in the text report.
Laps ranks findings by decision, then by recent session and match counts,
evidence level, total count and rule name. A large historical incident can
therefore appear below a smaller recurring problem.

| Decision | How to use it |
| --- | --- |
| Change | Try the proposed fix on the affected agent or project. Recurrence on separate dates strengthens the case for persistent guidance. A single zsh loop can be corrected locally. |
| Review | Inspect the example. Calls may be intentional, dates unreliable or several sessions part of a single day's test. |
| Monitor | At most one recent session per source. Wait for a repeat before adding a standing rule. |
| Recheck on next use | An affected source has no recent sessions with calls. There is too little activity to judge the fix. |
| No change | No qualifying recurrence despite recent activity on every affected source. Save the proposed action for a recurrence. |

Pi remains the default for `recommend` and `waste`. Both accept `--source all`.
They scan the installed sources in turn and report coverage
for all six. Missing installations are normal. `--with-archive` adds available
Pi and Codex archives and archived OpenCode sessions. `--top-level` keeps
Pi and excludes identified subagents elsewhere. For `--root`, select one
source so Laps knows which format to read.

| Rule | Evidence needed |
| --- | --- |
| `github_checks` | At least three successful GitHub status reruns with identical captured output in a session. |
| `pending_checks` | At least three recognised `gh pr checks` results with exit 8 in a session. |
| `workspace_id` | At least three MCP errors reporting a missing workspace ID across the selected history. |
| `zsh_path` | A failed Codex zsh invocation with a literal `for path in` loop and a zsh command lookup failure. Verify the cause in a fresh shell. |
| `missing_tsc` | At least three failed shell calls with a recognised missing `tsc` diagnostic. Check for intentional test fixtures first. |
| `missing_command` | At least three other failed calls with a command-not-found diagnostic. Different commands can contribute. |
| `identical_reads` | At least three consecutive matching reads across multiple results, with identical captured content throughout. Set `--repeat-limit` to change the minimum. Counts include the first read of each sequence. The example is the longest sequence in the selected session. |
| `unchanged_shell` | At least five other unchanged shell reruns in a session, excluding file reads. |
| `batch_errors` | A session's longest shell error streak has at least four errors with one or two recorded assistant message IDs. |
| `file_probe` | At least three Codex retries in one session beginning with `test -s` and returning exit 1 with no captured output. A later part of the command could have failed. |
| `repeat_failure` | At least three other repeat shell failures in a session, each across distinct result lines or rows. |

The last four patterns need interpretation. The remaining rules match
specific diagnostics or repeated results. The evidence level (`direct` or
`review`) is separate from the decision about whether to act now.

`--top` limits the combined list to five by default. `--json` includes
`matched` before limiting, per-source coverage, `partial`, the scan clock
(`as_of_ms`), `recent_days` and ranked `recommendations`. Each row includes
`decision`, `reason`, `owner`, `action`, `verification`, `recent_count`,
`recent_sessions`, `undated_sessions`, `repeat_calls` and source examples.

For successful unchanged shell results and identical read sequences,
`impact` uses the waste estimator above on matching repeats only. It excludes
initial reads, same-record repeats and detected truncated previews. The
estimate uses 4 bytes/token and the same automatic per-model input rates.
Unpriced repeats still count toward measured output and time.
Time coverage varies. Estimates cover the full filtered history and can
include useful verification. When there are no measurable repeats, including
for failures, Laps leaves the impact unknown.

Shell repeats use the source's ten-call window. Where command metadata
is available, Laps recognises literal GitHub CLI check, run and selected
Actions API queries. It does not interpret scripts. Error rules depend on
recorded diagnostics, which can be missing, shortened or quoted by tools.
Three occurrences of the same lookup rule or pending checks in a session suppress its
generic failure advice. A qualifying batch also takes precedence over
generic retries. Long read streaks alone generate no advice. Use `simulate`
to see how a proposed threshold would have behaved.

### Sources and privacy

Pi is the default and reads `~/.pi/agent/sessions`. `--root` replaces it and can be
repeated. Pass directories or individual JSONL files. On macOS,
`--with-archive` adds local `~/Library/CloudStorage/ProtonDrive-*/pi-sessions`
folders. Cloud providers may hydrate files on access. The scanner itself
uses local filesystem reads and never invokes tools from a transcript.

```sh
laps analyse --with-archive
laps simulate --with-archive --read-limit 20,30,40,50
laps explain SESSION_ID_PREFIX --with-archive --json
laps analyse --root ./logs --root ./backup --since 2026-10-01
```

Use `--source codex` for `~/.codex/sessions`. Set `CODEX_HOME` to change
the base directory. `--with-archive` adds `archived_sessions` under that
base. Codex accepts plain `.jsonl` and Zstandard `.jsonl.zst` rollouts.
The built-in streaming decoder needs no external tools. Each thread counts
once, including subagents. Add `--top-level` to exclude threads with
a `parent_thread_id`. Use the same source and archive flags for `explain`.

Use `--source claude` (alias `claude-code`) for Claude Code JSONL transcripts
in `~/.claude/projects`. Laps respects `CLAUDE_CONFIG_DIR`. Subagent logs
under the project tree are included unless you use `--top-level`. To add a
separate archive, give both paths with `--root`. The `--with-archive`
shortcut applies to Pi, Codex and OpenCode.

Use `--source antigravity` (alias `agy`) to combine local desktop and CLI
transcripts from `~/.gemini/antigravity/brain` and
`~/.gemini/antigravity-cli/brain`. Only installed roots are included.
To scan one, use `--root` with that directory or a single transcript file.
The scanner leaves conversation databases, history indexes and other
artifacts alone. Conversations without a transcript are outside the report.

Use `--source opencode` for `~/.local/share/opencode/opencode.db`. Laps
respects `XDG_DATA_HOME` and `OPENCODE_DB`. Relative database names resolve
under the OpenCode data directory. Pass `--root` with an explicit SQLite
file or a directory containing `opencode.db`. Repeat it to add a backup
or a separate channel database. The first matching session ID wins.
Use `--with-archive` to include archived sessions and `--top-level` to
exclude sessions with a parent.

Use `--source copilot` (alias `github-copilot`) for [GitHub Copilot CLI
event logs](https://docs.github.com/en/copilot/reference/copilot-cli-reference/cli-config-dir-reference)
in `~/.copilot/session-state`. Laps respects `COPILOT_HOME`. Use `--root`
with a directory containing logs or with an individual file. Repeat it
to include a backup. Directory scans select only `events.jsonl`. The
session index, workspace files, VS Code chats and cloud history are
outside this scanner.

- JSONL directories are scanned recursively for the selected format. Symlink entries
  are skipped. Pi, Codex, Antigravity and Copilot select the first matching copy of each session
  in root order then sorted path order. Filter by the working directory's final component
  with `--project`. Labels use printable ASCII, limited to 120 bytes.
- `--since` uses the session **start**, with rolling 24-hour days or midnight
  UTC for an ISO date. Filesystem modification times are irrelevant.
- Reports expose IDs, dates, project labels, tool names and line numbers.
  Raw prompts, arguments, commands and tool output stay out of reports.
  Keep reports private. Only scan trusted local histories.
- Each JSONL file is read in 256 KiB windows up to its size at open. Zstandard
  streams are limited to 8 GiB of output per file and a 16 MiB window.
  Corrupt compressed inputs are skipped. Oversized records above 32 MiB
  for Pi, Claude Code, Antigravity and Copilot or 64 MiB for Codex break runs.
  So do malformed
  JSON records and detected Pi parent jumps. A valid final record needs no newline.
  Append-order replay includes work on abandoned branches. Independent forked
  sessions with different IDs can contain shared history.
- Exit 0 means success. Exit 1 signals a partial scan with skipped inputs
  or invalid records, or a write error. Exit 2 means invalid arguments,
  missing or ambiguous selection, or no matching sessions. Coverage counters
  disclose gaps in the recorded telemetry even on success. A combined
  `recommend` or `waste` scan reports empty sources and succeeds when no history
  is available. `doctor` and `compare` also report empty selections successfully.

## How GitHub Copilot CLI is counted

- One file can contain a main session and several interleaved subagents.
  Each has its own timeline, read streaks and shell history. Laps uses
  `agentId` and older `parentToolCallId` links. Subagent IDs such as
  `a1@SESSION_ID` use the order agents first appear in the log. Use this
  prefix with `explain` or use `--top-level` to exclude all subagents.
  Agents inherit the main project label and use their own start time
  where available.
- Laps pairs `tool.execution_start` with `tool.execution_complete` by
  `toolCallId` in completion order. A batch is one completion, at its
  physical JSONL line. Assistant requests identify parallel calls.
  Progress, hooks and external-tool notifications do not count again.
  Resumes, compaction, aborts and gaps reset comparisons.
- Read-only tools include `view`, search, glob, web, terminal and agent
  status reads. Directory views count as listings. Rereads require the
  same literal path and full `view_range`. Known shortened output is
  excluded from comparisons. MCP and custom tools use generic labels.
- Bash and PowerShell use the tool outcome and `shellExecution.exitCode`,
  falling back to the final Copilot shell status line. Commands can exit
  nonzero even when the tool reports success. Unknown exits break comparisons.
  Denied shell requests count as failed calls and are excluded from retry
  matching. Neither a denial nor a nonzero exit alone proves a mistake.
- Reruns match the shell, command, explicit working directory and mode
  within ten completed calls. Laps strips the changing shell ID trailer
  before comparing nonempty output. `totals.copilot` includes nonzero
  exits, denied requests, unknown exits, retries, duplicate results and
  unmatched completions.

## How OpenCode is counted

- Laps opens an existing database read-only, holds a read transaction and
  reads only session, message and part records and schema information.
  SQLite reads live write-ahead logs with a read-only shared-memory index.
  If only one of `-wal` and `-shm` is present, Laps skips the database.
  It never creates a missing sidecar. A standalone WAL-mode backup with
  no sidecars is treated as an immutable snapshot. Use a consistent SQLite
  backup when copying a live database. An empty, recognised database gives
  a zero-session report. A missing or unsupported database gives an error.
- Laps handles the original `session` / `message` / `part` tables, inline
  `session_message` content and the [newer OpenCode schema](https://github.com/anomalyco/opencode/blob/781a52dfe1eb556a08b02a989c8b2ef2ac5abb1c/packages/core/src/session/sql.ts)
  with `session_v2` and `session_part`. It prefers the newer session for
  overlapping IDs, then uses split parts where present. JSON exports and
  the legacy directory of JSON records are outside this scanner.
- Row numbers in `explain` and the JSON `line` field start at one for each
  session. Legacy rows follow message then part creation time with ID
  tie-breaks. Newer rows use message sequence and part ordinal. A message
  without separate parts occupies one row, including user messages. Inline
  calls from one message share that row. The event time is the recorded
  tool completion time when present.
- Completed and error tool parts count once per call ID within an assistant
  message. Unfinished tools, malformed data, compaction, user input and
  directory changes break comparisons. Readers include read, grep, glob,
  list, webfetch, websearch and todoread. A reread must match the literal
  path, offset and limit. Pruned and truncated output is excluded from
  comparisons. Custom tools are labelled `other`.
- Both `bash` and `shell` use recorded errors and structured exit metadata.
  Unknown exits can include background launches. These break comparisons.
  Repeats require the command, workdir and machine to match within ten
  completed calls. `totals.opencode` includes recoveries, duplicate calls,
  archived sessions and unknown exits. The failure ranking counts distinct
  assistant messages to identify errors launched together.
- Laps does not load external blob contents. JSON fields above 32 MiB
  interrupt replay. Separate fork IDs can contain shared history.

## How Antigravity is counted

- Each conversation directory supplies its ID. Laps prefers
  `.system_generated/logs/transcript_full.jsonl` and uses `transcript.jsonl`
  when the full version is absent. It skips chunk copies. The shorter
  format can omit part of a request or result.
- Planner calls match the following numbered model steps in array order.
  A buffer of 16 steps handles results logged before their planner.
  Replays use step order and retain physical line numbers and `created_at`
  times. Duplicate step numbers use the first record. A missing step
  breaks comparisons. Each matched DONE or ERROR result is one batch.
  RUNNING steps count as unfinished, including background launches.
- `--top-level` excludes conversations opened with a system message
  carrying a sender and older child IDs listed by `invoke_subagent`.
  Scan the parents as well as the children to recognise older agents.
  `--project` uses the basename of the first explicit command `Cwd`.
  This can be a subdirectory. A question mark means no directory was recorded.
- Read-only streaks include file reads, directory listings, file and web
  searches, URL and resource reads, board reads and command status.
  Rereads match the same read tool, literal path, line range and offsets.
  Commands, edits, messages and waits end a read-only streak. A user turn
  or checkpoint also clears recent command history.
- Shell outcomes use ERROR, a structured `exit_code` or a recognised
  command result header. An unknown exit counts as a completed call and
  breaks comparisons. Nonzero exits can indicate pending checks or other
  expected states. Repeat matching uses the command, directory (when
  present) and daemon flag within ten completed tools. Laps excludes
  hook-rewritten commands from matching and ignores timestamp wrappers
  and known truncated previews when comparing output.
- `totals.antigravity` reports unmatched results, step gaps, duplicate
  steps, running calls, hook rewrites, unknown exits and shell retries.
  The failure ranking counts distinct planner messages as well as errors
  so a batch of parallel failures is visible.

## How Claude Code is counted

- Claude Code uses user-role messages for both prompts and tool results.
  Laps pairs assistant `tool_use` blocks and user `tool_result` blocks by
  ID in result order. It ignores progress events and embedded copies of
  messages. A batch is one JSONL result record. Separate results from
  one assistant message can appear many lines apart.
- The first pass indexes metadata and result IDs. If the same thread
  occurs more than once, Laps chooses the copy with the most distinct
  results, then the most lines. Divergent copies are not merged. A fork
  can start with records from another session. The last conversation ID
  owns the file. Subagent IDs have the form `agentId@sessionId`.
- The second pass replays each selected thread. Shared `toolu_` result
  IDs count once across the indexed files. Top-level threads take priority,
  then earlier start times and session IDs. Laps compares the recorded instants
  across time zones and puts undated sessions last within each group.
  Filters apply after ownership is assigned, so `explain` agrees with
  `analyse` over the same roots.
  Coverage includes duplicate, inherited and unmatched results, and
  requests with no recorded result.
- Read-only streaks include Read, Grep, Glob, LS, ToolSearch, WebFetch
  and WebSearch. A repeated Read must match the directory, path, offset,
  limit and pages. Bash and MCP calls end the streak. A shell script can
  perform several operations and Laps never tries to interpret it.
- Bash repeats match the exact command, working directory and background
  flag within ten completed tools. A user turn, compaction, edit, write
  or gap resets the window. Laps compares captured nonempty results,
  excluding background launches and known placeholders.
- `totals.claude.recoveries` counts successful retries after a failure.
  `failure_streaks` ranks each thread's longest stretch of at least two
  consecutive Bash errors, including different commands. The message count
  uses distinct recorded assistant message IDs. One message may launch
  several commands before Claude sees any failures.

## How Codex is counted

- The first `session_meta.payload.id` identifies the thread. Laps reads
  `event_msg` → `item_completed` in file order. It ignores tool wrappers,
  messages, plans and progress updates. Each recorded tool completion
  counts once, even for a compound command. Duplicate items within a turn
  are excluded by type and ID. In forks Laps skips earlier turns identifiable
  by their start times or mismatched turn IDs. Shared history can still
  occur across threads.
- If a rollout has no structured tool completions, Laps pairs direct
  `exec_command` requests with outputs by call ID. Only explicit exit
  codes in result headers or JSON metadata count. These older records
  contribute to shell and failure totals. They lack parsed read metadata.
  There is no attempt to run or interpret JavaScript wrappers. Check
  `totals.with_calls` and `totals.request_only` before drawing conclusions.
- Read-only streaks include image views, web searches, MCP calls marked
  `readOnlyHint: true` and shell commands whose parsed parts are all
  `read`, `search` or `list_files`. Only successful all-`read` commands
  qualify for reread matching. Commands with unrecognised parts end the
  streak. User messages, compaction and aborted turns break runs.
- Shell repeats require an exact argument list and working directory.
  A repeat failure or success compares the latest matching command within
  ten completed tools. Opposite outcomes, file changes, user boundaries
  and gaps reset matching. For success pairs Laps compares nonempty
  captured output. Output may be truncated. Both repeated status checks
  and nonzero exits can be intentional.
- `unchanged_shell` ranks threads by successful reruns with unchanged
  output. The example shows the longest adjacent sequence, or the first
  interleaved pair if there is no adjacent sequence. File rereads and shell
  reruns can overlap. `failed_bash` in JSON includes all Codex shells.
  In Codex each batch is one completion. The Pi-specific outer-only
  simulation column does not apply.

## How Pi is counted

Pi v3 JSONL is the tested format.

| Measure | Rule |
| --- | --- |
| Completed calls | Count direct tool results and finished nested calls in recorded order. Replace each Codemode wrapper with its children. Opaque wrappers contribute no guessed calls. |
| Batch | One outer Pi tool result. A single result can hold hundreds of calls. Nested order is the order in the log. Concurrent completion times can differ. |
| Read-only run | Consecutive calls on the [15-tool allowlist](src/analysis/model.blood), based on Pi's diagnosis-nudge. Any other tool ends the run, including every Bash command. Reader errors still count. |
| Reread | Another successful `read` with the same literal path, offset and limit in the same run. Missing and null ranges are equivalent. Relative and absolute paths remain distinct. |
| Identical output | Direct reads compare serialized content. Nested reads compare matching companion fingerprints within one key scope. |
| Repeat failure | The same Bash command string fails again within ten completed calls. A success for that command, edit, write, user boundary, gap or unknown Bash command resets the relevant history. |
| Consecutive reads | An uninterrupted sequence of successful reads of exactly the same range, reaching the repeat limit across at least two outer results. Elapsed time is the span between first and last result timestamps. |
| Outer only | Apply the reader list to top-level Pi results, treating Codemode as a run boundary. This approximates what a wrapper-only hook can see. |

User messages and user shell executions reset repeat history while preserving
the allowlist run, following the nudge's tool-result counting convention.
An incomplete Codemode block is isolated on both sides. Unfinished calls
interrupt the run. Known children still count. Missing tool arguments
suppress matching for that call.

## Reading simulations

`simulate` counts a threshold once per qualifying run. The columns overlap.
“Rereads” counts runs with any repeat anywhere in that run. “Edit next”
counts immediately following edit/write calls, regardless of outcome.
The separate consecutive-read rule defaults to three. Replaying recorded
activity cannot establish which alerts a live hook delivered, whether a
read was useful or what an intervention would have changed.

## Project layout

Laps is one Blood package. Start at [`src/main.blood`](src/main.blood) for CLI
options and command dispatch. Tests live beside the code they cover in
`*_tests.blood` files.

| Directory | What lives here |
| --- | --- |
| [`src/scan/`](src/scan/) | Shared session discovery and parsing, with a directory for each agent. The [read-only SQLite bridge](src/scan/opencode/sqlite.c) lives with OpenCode. |
| [`src/analysis/`](src/analysis/) | Read runs, shell retries, repeat detection, pricing and waste estimates. |
| [`src/reports/`](src/reports/) | Rankings, timelines, simulations, diagnostics, comparisons and recommendations. |
| [`extensions/`](extensions/) | Optional Pi Codemode telemetry. |
| [`scripts/`](scripts/) | CLI and extension checks, integration tests and release publishing. |

## Build and test

Install [mise](https://mise.jdx.dev/) and the platform prerequisites for
[Blood 0.0.23](https://github.com/anomalyco/blood/releases/tag/v0.0.23).
On macOS install Xcode Command Line Tools. On Linux install the SQLite
development headers and library (e.g. `libsqlite3-dev` on Ubuntu). The project pins
the compiler through mise's GitHub backend. Blood is pre-alpha.

```sh
mise install
mise exec -- blood check
mise exec -- blood lint
mise exec -- blood test
mise exec -- blood test --tag vm --engine vm --seeds 256
mise exec -- blood test --release --skip-tag vm
mise exec -- blood build --release -o laps
bash scripts/smoke.sh
node --test scripts/pi-extension.test.mjs
```

The normal suite includes the property test. Blood requires its VM to
generate Tape inputs, so the native release pass excludes that tag.
Tests use synthetic events and in-memory files. The smoke tests use jq
and Python 3 with SQLite to create a temporary database. These checks run
without any of the profiled agents installed. For the optional real-host
test, run `PI_BIN="$(mise which pi)" node scripts/pi-smoke.mjs ./laps`.
It uses a temporary Pi profile, synthetic files and a scripted loopback
provider to verify telemetry, privacy and the reader together.


## Licence

Copyright © 2026 Matt Riley. Distributed under [GPL-3.0-only](LICENSE).
Release archives include the Blood runtime's licence and notices.
