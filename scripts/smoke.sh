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
