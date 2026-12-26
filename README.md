# laps

Explore Pi and Codex tool use on your machine. Find repeated file reads,
shell retries and unchanged command results, then replay read-only
thresholds against the same history.
Written in Blood using only its standard library.

## Install

```sh
brew install matt-riley/tools/laps
```

Download prebuilt archives and SHA-256 checksums from
[GitHub Releases](https://github.com/matt-riley/laps/releases).
The standalone executable runs without Blood or mise.

## Run

```sh
laps analyse
laps analyse --since 30d --top 10
laps simulate --read-limit 10,20,30,40 --repeat-limit 3
laps analyse --project my-repo --json
laps explain SESSION_ID_PREFIX
laps analyse --source codex --with-archive
laps simulate --source codex --top-level --read-limit 10,20,40
laps explain SESSION_ID_PREFIX --source codex --with-archive
```

Start with `analyse`, then copy a session prefix from a ranking into
`explain`. Reuse the same source flags. The timeline labels nested calls
with `+`, groups consecutive identical tool names from one result where
possible, and gives the earlier JSONL line for repeats. In JSON mode
`detail.events` has one event per completed call with its 1-based source
line and the enclosing result's Unix time in milliseconds, or -1 if unknown.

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

- Directories are scanned recursively for the selected format. Symlink entries
  are skipped. The first selected copy of a session ID wins, in root order
  then sorted path order. Filter by the working directory's final component
  with `--project`. Labels use printable ASCII, limited to 120 bytes.
- `--since` uses the session **start**, with rolling 24-hour days or midnight
  UTC for an ISO date. Filesystem modification times are irrelevant.
- Reports expose IDs, dates, project labels, tool names and line numbers.
  Raw prompts, arguments, commands and tool output stay out of reports.
  Keep reports private. Only scan trusted local histories.
- Each file is read in 256 KiB windows up to its size at open. Zstandard
  streams are limited to 8 GiB of output per file and a 16 MiB window.
  Corrupt compressed inputs are skipped. Oversized records above 32 MiB
  for Pi or 64 MiB for Codex, malformed JSON and detected parent jumps
  break runs. A valid final record needs no newline.
  Append-order replay includes work on abandoned branches. Independent forked
  sessions with different IDs can contain shared history.
- Exit 0 means success. Exit 1 signals a partial scan with skipped inputs
  or invalid records, or a write error. Exit 2 means invalid arguments,
  missing or ambiguous selection, or no matching sessions. Coverage counters
  disclose gaps in the recorded telemetry even on success.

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
| Read-only run | Consecutive calls on the 15-tool allowlist in `model.blood`, based on Pi's diagnosis-nudge. Any other tool ends the run, including every Bash command. Reader errors still count. |
| Reread | Another successful `read` with the same literal path, offset and limit in the same run. Missing and null ranges are equivalent. Relative and absolute paths remain distinct. |
| Identical output | The previous matching read and this read both expose direct result content and their serialized content matches. Codemode usually only records individual arguments and status. |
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

## Build and test

Install [mise](https://mise.jdx.dev/) and the platform prerequisites for
[Blood 0.0.23](https://github.com/anomalyco/blood/releases/tag/v0.0.23).
On Apple Silicon that includes Xcode Command Line Tools. The project pins
the compiler through mise's GitHub backend. Blood is pre-alpha.

```sh
mise install
mise exec -- blood check
mise exec -- blood lint
mise exec -- blood test
mise exec -- blood test --tag vm --engine vm --seeds 256
mise exec -- blood test --release --skip-tag vm
mise exec -- blood build --release -o laps
```

The normal suite includes the property test. Blood requires its VM to
generate Tape inputs, so the native release pass excludes that tag.
Tests use synthetic events and in-memory files. Neither Pi nor Codex is
required to run them.


## Licence

Copyright © 2026 Matt Riley. Distributed under [GPL-3.0-only](LICENSE).
Release archives include the Blood runtime's licence and notices.
