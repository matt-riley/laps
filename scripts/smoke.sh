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
"$exe" doctor --source pi --root "$fixture" --json | jq -e '
  (.sources | length) == 1 and .sources[0].status == "limited" and
  .sources[0].metrics.calls == 2 and .sources[0].metrics.nested == 2 and
  .sources[0].metrics.candidates == 2 and .sources[0].metrics.usable == 0 and
  .sources[0].metrics.rereads == 1 and .sources[0].metrics.comparable == 0 and
  .sources[0].metrics.repeats == 0 and .sources[0].metrics.scenario_usd == null and
  (tostring | test("synthetic|example|/tmp") | not)'

"$exe" waste --root "$fixture/session.jsonl" --json | jq -e '
  .pi_nested.unverified_reads == 1 and .pi_nested.unverified_shell == 0 and
  .totals.repeats == 0 and .totals.scenario_usd == null and .totals.estimated_tokens == 0'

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

mkdir -p "$fixture/claude/projects/example"
cat > "$fixture/claude/projects/example/thread.jsonl" <<'JSONL'
{"type":"queue-operation","sessionId":"example"}
{"type":"assistant","sessionId":"example","cwd":"/tmp/example","message":{"id":"one","content":[{"type":"tool_use","id":"a","name":"Read","input":{"file_path":"hidden"}},{"type":"tool_use","id":"b","name":"Read","input":{"file_path":"hidden"}}]}}
{"type":"user","sessionId":"example","message":{"content":[{"type":"tool_result","tool_use_id":"b","content":"private"},{"type":"tool_result","tool_use_id":"a","content":"private"}]}}
JSONL

export CLAUDE_CONFIG_DIR="$fixture/claude"
"$exe" analyse --source claude --json | jq -e '.source == "claude" and .totals.calls == 2 and .totals.identical == 1'
"$exe" simulate --source claude --read-limit 2 --json | jq -e '.thresholds[0].runs == 1 and .thresholds[0].one_batch == 1'
"$exe" explain example --source claude --json | jq -e '.detail.events[1].previous_line == 3 and (tostring | test("private|hidden") | not)'

agy="$fixture/.gemini/antigravity-cli/brain/demo/.system_generated/logs"
mkdir -p "$agy/chunks/transcript_full"
cat > "$agy/transcript_full.jsonl" <<'JSONL'
{"step_index":0,"source":"USER_EXPLICIT","type":"USER_INPUT","status":"DONE","created_at":"2026-01-01T00:00:00Z"}
{"step_index":1,"source":"MODEL","type":"PLANNER_RESPONSE","status":"DONE","tool_calls":[{"name":"read_file","args":{"Path":"hidden"}},{"name":"read_file","args":{"Path":"hidden"}}]}
{"step_index":2,"source":"MODEL","type":"GENERIC","status":"DONE","content":"private"}
{"step_index":3,"source":"MODEL","type":"GENERIC","status":"DONE","content":"private"}
JSONL
cp "$agy/transcript_full.jsonl" "$agy/transcript.jsonl"
cp "$agy/transcript_full.jsonl" "$agy/chunks/transcript_full/00000000.jsonl"
HOME="$fixture" "$exe" analyse --source antigravity --json | jq -e '.source == "antigravity" and .totals.files == 1 and .totals.calls == 2'
HOME="$fixture" "$exe" simulate --source agy --top-level --read-limit 2 --json | jq -e '.thresholds[0].with_rereads == 1'
HOME="$fixture" "$exe" explain demo --source agy --json | jq -e '.detail.events[1].previous_line == 3 and (tostring | test("private|hidden") | not)'

python3 - "$fixture" <<'PY'
import json
import sqlite3
import sys
from pathlib import Path

root = Path(sys.argv[1]) / "opencode"
root.mkdir()
db = sqlite3.connect(root / "opencode.db")
db.executescript("""
CREATE TABLE session (id TEXT, parent_id TEXT, directory TEXT, time_created INTEGER, time_archived INTEGER);
CREATE TABLE message (id TEXT, session_id TEXT, time_created INTEGER, data TEXT);
CREATE TABLE part (id TEXT, session_id TEXT, message_id TEXT, time_created INTEGER, data TEXT);
CREATE TABLE session_v2 (id TEXT, parent_id TEXT, directory TEXT, time_created INTEGER, time_archived INTEGER);
CREATE TABLE session_message (id TEXT, session_id TEXT, type TEXT, seq INTEGER, data TEXT);
CREATE TABLE session_part (message_id TEXT, session_id TEXT, ordinal INTEGER, data TEXT);
INSERT INTO session VALUES ('classic',NULL,'/tmp/project',1767225600000,NULL);
INSERT INTO session_v2 VALUES ('modern','classic','/tmp/project',1767225600001,NULL);
INSERT INTO session_v2 VALUES ('archived',NULL,'/tmp/project',1767225600002,1767225601234);
INSERT INTO message VALUES ('one','classic',1,'{"role":"assistant","modelID":"gpt-5.3-codex"}');
INSERT INTO session_message VALUES ('two','modern','assistant',1,'{"content":[]}');
""")
for i in [2, 1]:
    read = dict(type="tool", callID=str(i), tool="read",
                state=dict(status="completed", input=dict(filePath="hidden"), output="private", time=dict(end=i)))
    db.execute("INSERT INTO part VALUES (?, 'classic', 'one', ?, ?)", (str(i), i, json.dumps(read)))
    shell = dict(type="tool", id=str(i), name="shell", time=dict(completed=i),
                 state=dict(status="completed", input=dict(command="hidden"), metadata=dict(exit=1)))
    db.execute("INSERT INTO session_part VALUES ('two', 'modern', ?, ?)", (i, json.dumps(shell)))
shell["state"]["metadata"]["exit"] = 0
db.execute("INSERT INTO session_message VALUES ('three','modern','assistant',2,?)", (json.dumps(dict(content=[shell])),))
db.commit()
db.close()
PY

python3 "$(dirname "$0")/test-opencode-readonly.py" "$exe"

export XDG_DATA_HOME="$fixture"
unset OPENCODE_DB
"$exe" analyse --source opencode --json | jq -e '.totals.sessions == 2 and .totals.subagents == 1 and .totals.calls == 5 and .totals.identical == 1 and .totals.retries == 1 and .totals.opencode.recoveries == 1'
"$exe" simulate --source opencode --top-level --with-archive --read-limit 2 --json | jq -e '.totals.opencode.archived == 1 and .totals.sessions == 2 and .thresholds[0].with_rereads == 1'
"$exe" explain modern --source opencode --root "$fixture/opencode" --json | jq -e '.detail.events[2].previous_line == 2 and .failure_streaks[0].run.requests == 1 and (tostring | test("private|hidden") | not)'

export COPILOT_HOME="$fixture/copilot"
mkdir -p "$COPILOT_HOME/session-state/demo"
cat > "$COPILOT_HOME/session-state/demo/events.jsonl" <<'JSONL'
{"type":"session.start","data":{"sessionId":"copilot-demo","context":{"cwd":"/private/demo"}}}
{"type":"tool.execution_start","data":{"toolCallId":"a","toolName":"view","arguments":{"path":"hidden"}}}
{"type":"tool.execution_complete","data":{"toolCallId":"a","success":true,"result":{"content":"private"}}}
{"type":"tool.execution_start","agentId":"secret","data":{"toolCallId":"b","toolName":"bash","arguments":{"command":"hidden"}}}
{"type":"tool.execution_complete","agentId":"secret","data":{"toolCallId":"b","success":true,"shellExecution":{"exitCode":1}}}
{"type":"tool.execution_start","data":{"toolCallId":"c","model":"gpt-5.4","toolName":"view","arguments":{"path":"hidden"}}}
{"type":"tool.execution_complete","data":{"toolCallId":"c","success":true,"result":{"content":"private"}}}
JSONL
"$exe" analyse --source copilot --json | jq -e '.source == "copilot" and .totals.calls == 3 and .totals.copilot.nonzero == 1 and .totals.subagents == 1'
"$exe" simulate --source copilot --top-level --read-limit 2 --json | jq -e '.totals.calls == 2 and .thresholds[0].with_rereads == 1'
"$exe" explain copilot-demo --source github-copilot --json | jq -e '.detail.events[1].previous_line == 3 and (tostring | test("private|hidden|secret") | not)'

HOME="$fixture" "$exe" doctor --with-archive --json | jq -e '
  (.sources | length) == 6 and .partial == false and
  .sources[0].status == "no_history" and
  .sources[1].metrics.candidates == 2 and .sources[1].metrics.usable == 2 and
  .sources[1].metrics.repeats == 1 and .sources[1].metrics.priced_repeats == 0 and
  .sources[1].metrics.timed == 0 and
  ([.sources[].metrics.repeats] | add) == 4 and
  (tostring | test("private|secret|hidden|copilot-demo|thread") | not)'
HOME="$fixture" "$exe" compare --until 2026-01-08 --with-archive --json | jq -e '
  (.sources | length) == 6 and .partial == false and
  .current.sessions > 0 and .previous.sessions == 0 and
  .current.calls == ([.sources[].current.calls] | add) and
  .current.repeats == ([.sources[].current.repeats] | add) and
  .current.repeats > 0 and .current.scenario_usd > 0 and
  (tostring | test("private|secret|hidden|copilot-demo|thread") | not)'
# Existing fixtures include cross-result reads, a single-batch Claude pair
# and an empty Pi installation in the temporary HOME.
HOME="$fixture" "$exe" recommend --source all --with-archive --repeat-limit 2 --json | jq -e '
  .source == "all" and (.coverage | length) == 6 and .partial == false and
  .matched == 1 and .recommendations[0].rule == "identical_reads" and
  .recommendations[0].sessions == 4 and .recommendations[0].count == 8 and
  .recommendations[0].repeat_calls == 4 and .recent_days == 30 and
  .recommendations[0].impact.repeats == 4 and .recommendations[0].impact.estimated_tokens > 0 and
  .recommendations[0].impact.priced_repeats == 2 and .recommendations[0].impact.unpriced_bytes == 13 and
  .recommendations[0].impact.scenario_usd == 0.0000085 and
  (.recommendations[0] | [.owner, .action, .decision, .reason, .verification] | all(type == "string" and length > 0)) and
  (tostring | test("private|secret|hidden") | not)'
"$exe" recommend --source opencode --top-level --repeat-limit 2 --json | jq -e '
  .recommendations[0].sources[0].example.first == 1 and .recommendations[0].sources[0].example.last == 2'
"$exe" recommend --source codex --with-archive --json | jq -e '.matched == 0 and .coverage[0].calls == 2'

HOME="$fixture" "$exe" waste --source all --with-archive --sort tokens --top 2 --json | jq -e '
  .source == "all" and (.sources | length) == 6 and .partial == false and
  .sessions_with_repeats == 4 and .totals.repeats == 4 and .totals.reads == 4 and
  .totals.bytes == 27 and .totals.estimated_tokens == 7 and .totals.timed == 0 and
  .repeat_failures_excluded == 1 and (.top | length) == 2 and
  .totals.priced_repeats == 2 and .totals.unpriced_bytes == 13 and
  .totals.scenario_usd == 0.0000085 and
  (tostring | test("private|secret|hidden") | not)'
"$exe" waste --source codex --with-archive --bytes-per-token 2 --usd-per-million 2.5 --json | jq -e '
  .totals.estimated_tokens == 3 and .totals.scenario_usd == 0.0000075 and
  .top[0].previous_line == 2 and .top[0].line == 3'
"$exe" waste --source claude --json | jq -e '.totals.repeats == 0 and .top == []'

"$exe" waste --source codex --with-archive --json | jq -e '
  .totals.scenario_usd == null and .totals.priced_repeats == 0 and .totals.unpriced_bytes == 6'
"$exe" waste --source codex --with-archive --usd-per-million 0 --json | jq -e '
  .pricing == "override" and .totals.scenario_usd == 0 and .totals.priced_repeats == 1'

mkdir -p "$COPILOT_HOME/session-state/missing"
cat > "$COPILOT_HOME/session-state/missing/events.jsonl" <<'JSONL'
{"type":"session.start","data":{"sessionId":"missing","context":{"cwd":"/private/demo"}}}
{"type":"tool.execution_start","data":{"toolCallId":"a","toolName":"secret","mcpServerName":"hidden"}}
{"type":"tool.execution_complete","data":{"toolCallId":"a","success":false,"error":{"message":"Missing workspace_id. private"}}}
{"type":"tool.execution_start","data":{"toolCallId":"b","toolName":"secret","mcpServerName":"hidden"}}
{"type":"tool.execution_complete","data":{"toolCallId":"b","success":false,"error":{"message":"Missing workspace_id. private"}}}
{"type":"tool.execution_start","data":{"toolCallId":"c","toolName":"secret","mcpServerName":"hidden"}}
{"type":"tool.execution_complete","data":{"toolCallId":"c","success":false,"error":{"message":"Missing workspace_id. private"}}}
JSONL
"$exe" recommend --source copilot --project demo --json | jq -e '
  .recommendations[0].rule == "workspace_id" and .recommendations[0].count == 3 and
  .recommendations[0].decision == "review" and .recommendations[0].undated_sessions == 1 and
  .recommendations[0].impact == null and
  (tostring | test("private|secret|hidden") | not)'
echo 'bad record' >> "$COPILOT_HOME/session-state/missing/events.jsonl"
status=0
"$exe" doctor --source copilot --json > "$fixture/doctor.json" || status=$?
test "$status" = 1
jq -e '.partial and .sources[0].status == "partial" and .sources[0].invalid == 1' "$fixture/doctor.json"
status=0
"$exe" recommend --source copilot --json > "$fixture/partial.json" || status=$?
test "$status" = 1
jq -e '.partial and .coverage[0].invalid == 1 and .matched == 1' "$fixture/partial.json"
status=0
"$exe" waste --source copilot --json > "$fixture/partial.json" || status=$?
test "$status" = 1
jq -e '.partial and .sources[0].coverage.invalid == 1 and .totals.repeats == 1' "$fixture/partial.json"

cat > "$fixture/priced.jsonl" <<'JSONL'
{"type":"session_meta","payload":{"id":"priced","cwd":"/tmp/example"}}
{"type":"turn_context","payload":{"model":"gpt-5.4"}}
{"type":"event_msg","payload":{"type":"item_completed","item":{"type":"CommandExecution","command":["echo","demo"],"cwd":"/tmp","exit_code":0,"aggregated_output":"abcd"}}}
{"type":"event_msg","payload":{"type":"item_completed","item":{"type":"CommandExecution","command":["echo","demo"],"cwd":"/tmp","exit_code":0,"aggregated_output":"abcd"}}}
{"type":"turn_context","payload":{"model":"gpt-6.3-astra"}}
{"type":"event_msg","payload":{"type":"item_completed","item":{"type":"CommandExecution","command":["echo","demo"],"cwd":"/tmp","exit_code":0,"aggregated_output":"abcd"}}}
{"type":"turn_context","payload":{"model":"unlisted-private-model"}}
{"type":"event_msg","payload":{"type":"item_completed","item":{"type":"CommandExecution","command":["echo","demo"],"cwd":"/tmp","exit_code":0,"aggregated_output":"abcd"}}}
JSONL
"$exe" waste --source codex --root "$fixture/priced.jsonl" --json | jq -e '
  .totals.repeats == 3 and .totals.estimated_tokens == 3 and
  .pricing == "model" and .usd_per_million == null and
  .totals.priced_repeats == 2 and .totals.unpriced_bytes == 4 and
  .totals.scenario_usd == 0.0000105 and
  (.totals.rates | length) == 2 and
  (tostring | test("unlisted-private-model|abcd") | not)'

cat > "$fixture/claude/projects/example/priced.jsonl" <<'JSONL'
{"type":"assistant","sessionId":"priced","cwd":"/tmp/example","message":{"id":"one","model":"claude-opus-4-6","content":[{"type":"tool_use","id":"a","name":"Read","input":{"file_path":"hidden"}}]}}
{"type":"user","sessionId":"priced","message":{"content":[{"type":"tool_result","tool_use_id":"a","content":"text"}]}}
{"type":"assistant","sessionId":"priced","cwd":"/tmp/example","message":{"id":"two","model":"claude-sonnet-4-6","content":[{"type":"tool_use","id":"b","name":"Read","input":{"file_path":"hidden"}}]}}
{"type":"user","sessionId":"priced","message":{"content":[{"type":"tool_result","tool_use_id":"b","content":"text"}]}}
JSONL
"$exe" waste --source claude --json | jq -e '
  .totals.repeats == 1 and .totals.rates[0].model == "claude-sonnet-4-6" and .totals.scenario_usd == 0.000003'
sed 's/"type":"PLANNER_RESPONSE"/"type":"PLANNER_RESPONSE","model":"gemini-4-carbon"/' "$agy/transcript.jsonl" > "$agy/transcript_full.jsonl"
HOME="$fixture" "$exe" waste --source agy --json | jq -e '
  .totals.repeats == 1 and .totals.rates[0].model == "gemini-4-carbon" and .totals.scenario_usd == 0.000008'
"$exe" waste --source codex --root "$fixture/priced.jsonl" | grep -F 'USD 0.000010500 for 2/3 repeats'

# Half-open UTC windows. The session at --until must not leak in.
mkdir -p "$fixture/periods"
cp "$fixture/session.jsonl" "$fixture/periods/before.jsonl"
cat > "$fixture/periods/after.jsonl" <<'JSONL'
{"type":"session","id":"sensitive","timestamp":"2026-01-08T00:00:00Z"}
{"type":"message","message":{"role":"toolResult","toolName":"bash","isError":true,"content":"private"}}
JSONL
sed 's/sensitive/future/;s/01-08/01-15/' "$fixture/periods/after.jsonl" > "$fixture/periods/end.jsonl"
echo '{"type":"session","id":"undated"}' > "$fixture/periods/unknown.jsonl"
"$exe" compare --source pi --root "$fixture/periods" --until 2026-01-15 --json | jq -e '
  .partial == false and .undated == 1 and (.sources | length) == 1 and
  .previous.sessions == 1 and .current.sessions == 1 and
  .previous.calls == 2 and .current.calls == 1 and .delta.calls == -1 and
  .previous.errors_per_1000 == 0 and .current.errors_per_1000 == 1000 and
  .delta.errors_per_1000 == 1000 and .delta.repeats_per_1000_usable == null and
  (tostring | test("private|sensitive|synthetic|example") | not)'

# Counts the affected sessions even below the cross-session recommendation threshold.
sed 's/"content":"private"/"content":"zsh:1: command not found: tsc"/' "$fixture/periods/after.jsonl" > "$fixture/compiler.jsonl"
"$exe" compare --source pi --root "$fixture/compiler.jsonl" --since 2026-01-08 --until 2026-01-15 --json | jq -e '
  .previous.calls == 0 and .delta.errors_per_1000 == null and
  .sources[0].rules == [{"rule":"missing_tsc","previous_sessions":0,"current_sessions":1}]'
status=0
"$exe" compare --source copilot --until 2026-01-15 --json > "$fixture/partial.json" || status=$?
test "$status" = 1
jq -e '.partial and .sources[0].invalid == 1 and .undated > 0' "$fixture/partial.json"
"$exe" compare --source pi --root "$fixture/periods" --until 2025-01-01 | grep -F 'Insufficient activity'
"$exe" doctor --source pi --root "$fixture/session.jsonl" | grep -F 'Zero confirmed repeats is inconclusive.'
"$exe" doctor --source copilot > "$fixture/doctor.txt" || test "$?" -eq 1
grep -E '1 invalid record$' "$fixture/doctor.txt"

# An exact ID wins even when it is also a prefix. Shorter ambiguous inputs still fail.
mkdir -p "$fixture/prefixes"
echo '{"type":"session","id":"demo-long"}' > "$fixture/prefixes/a.jsonl"
echo '{"type":"session","id":"demo"}' > "$fixture/prefixes/b.jsonl"
"$exe" explain demo --root "$fixture/prefixes" --json | jq -e '
  .detail.id == "demo" and .totals.sessions == 1 and .totals.filtered == 1'
status=0
"$exe" explain dem --root "$fixture/prefixes" 2> "$fixture/ambiguous.txt" || status=$?
test "$status" = 2
grep -F 'Ambiguous prefix (2 sessions)' "$fixture/ambiguous.txt"
