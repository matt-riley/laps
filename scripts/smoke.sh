#!/usr/bin/env bash
set -euo pipefail

exe="${1:-./laps}"
test "$("$exe" --version)" = "laps $(cat version.txt)"
test "$(awk -F'"' '/version:/{print $2}' package.blood)" = "$(cat version.txt)"
fixture="$(mktemp -d)"
trap 'rm -rf -- "$fixture"' EXIT
cat > "$fixture/session.jsonl" <<'JSONL'
{"type":"session","version":3,"id":"synthetic","cwd":"/tmp/example","timestamp":"2026-01-01T00:00:00Z"}
{"type":"message","message":{"role":"toolResult","toolName":"codemode","nestedCalls":{"complete":true,"calls":[{"name":"read","status":"ok","arguments":{"path":"a"}},{"name":"read","status":"ok","arguments":{"path":"a"}}]}}}
JSONL

"$exe" analyse --root "$fixture" --json | jq -e '.totals.calls == 2 and .totals.rereads == 1'
"$exe" simulate --root "$fixture" --read-limit 2 --json | jq -e '.thresholds[0].runs == 1'
"$exe" explain synth --root "$fixture" --json | jq -e '.detail.events[1].previous_line == 2'

mkdir -p "$fixture/codex/sessions" "$fixture/codex/archived_sessions"
cat > "$fixture/codex/archived_sessions/thread.jsonl" <<'JSONL'
{"type":"session_meta","payload":{"id":"thread","cwd":"/tmp/example"}}
{"type":"event_msg","payload":{"type":"item_completed","item":{"type":"CommandExecution","command":["cat","a"],"cwd":"/tmp","parsed_cmd":[{"type":"read"}],"exit_code":0,"aggregated_output":"hidden"}}}
{"type":"event_msg","payload":{"type":"item_completed","item":{"type":"CommandExecution","command":["cat","a"],"cwd":"/tmp","parsed_cmd":[{"type":"read"}],"exit_code":0,"aggregated_output":"hidden"}}}
JSONL

export CODEX_HOME="$fixture/codex"
"$exe" analyse --source codex --with-archive --json | jq -e '.totals.codex.unchanged == 1 and .unchanged_shell[0].example.count == 2'
"$exe" simulate --source codex --with-archive --read-limit 2 --json | jq -e '.thresholds[0].runs == 1'
"$exe" explain thread --source codex --with-archive --json | jq -e '.detail.events[1].previous_line == 2 and (tostring | contains("hidden") | not)'
