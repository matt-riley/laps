// Offline integration test. Pi sees only a temporary profile and a scripted loopback provider.
import assert from "node:assert/strict";
import { execFile as execute } from "node:child_process";
import { createServer } from "node:http";
import { mkdtemp, mkdir, readFile, writeFile, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";
import { promisify } from "node:util";
import { fileURLToPath } from "node:url";

const execFile = promisify(execute);
const cwd = await mkdtemp(join(tmpdir(), "laps-pi-"));
const agent = join(cwd, "agent");
const session = join(cwd, "test.jsonl");
const options = { cwd, timeout: 30000, env: {
  PATH: process.env.PATH, HOME: cwd, PI_CODING_AGENT_DIR: agent, PI_OFFLINE: "1"
}};
const pi = process.env.PI_BIN || "pi";
const pkg = fileURLToPath(new URL("../", import.meta.url));
const laps = resolve(process.argv[2] || "./laps");
let requests = 0;
let leaked = false;
const server = createServer(async (req, res) => {
  const chunks = [];
  for await (const chunk of req) chunks.push(chunk);
  const request = Buffer.concat(chunks).toString();
  if (request.includes("fixture-private") || request.includes("lapsV1")) leaked = true;
  const read = 'tools.read({path:"sample"})';
  const bash = 'tools.bash({command:"cat sample"})';
  const code = requests === 0 ? `await Promise.all([${read},${read}]); return "ok"`
    : requests === 1 ? `await ${read}; await ${bash}; return "ok"`
    : `await Promise.all([${bash},${bash}]); return "ok"`;
  const run = ++requests <= 3;
  const delta = run ? { role: "assistant", tool_calls: [{
    index: 0, id: "batch_" + requests, type: "function",
    function: { name: "codemode", arguments: JSON.stringify({ code }) }
  }] } : { role: "assistant", content: "done" };
  res.writeHead(200, { "content-type": "text/event-stream" });
  function chunk(delta, finish_reason) {
    res.write("data: " + JSON.stringify({ id: "msg_" + requests, object: "chat.completion.chunk",
      model: "gpt-5.4", created: 1, choices: [{ index: 0, delta, finish_reason }] }) + "\n\n");
  }
  chunk(delta, null);
  chunk({}, run ? "tool_calls" : "stop");
  res.end("data: [DONE]\n\n");
});

try {
  await mkdir(agent);
  await writeFile(join(cwd, "sample"), "fixture-private");
  await new Promise((ready) => server.listen(0, "127.0.0.1", ready));
  await writeFile(join(agent, "models.json"), JSON.stringify({ providers: { local: {
    baseUrl: "http://127.0.0.1:" + server.address().port + "/v1",
    api: "openai-completions", apiKey: "fixture",
    models: [{ id: "gpt-5.4", name: "Offline", reasoning: false, input: ["text"],
      contextWindow: 100000, maxTokens: 1000, cost: { input: 0, output: 0, cacheRead: 0, cacheWrite: 0 } }]
  } } }));
  await writeFile(join(agent, "settings.json"), JSON.stringify({
    retry: { enabled: false }, compaction: { enabled: false }, codemode: { mode: "only" }
  }));
  await execFile(pi, ["install", pkg], options);
  const child = execFile(pi, ["--no-approve", "--offline", "--tools", "+codemode", "--no-mcp", "--no-context-files",
    "--no-skills", "--no-themes", "--no-prompt-templates", "--provider", "local",
    "--model", "gpt-5.4", "--thinking", "off", "--session", session, "-p", "run fixture"], options);
  child.child.stdin.end();
  const result = await child;
  assert.equal(requests, 4, result.stderr);
  const log = await readFile(session, "utf8");
  const wrappers = log.trim().split("\n").map(line => JSON.parse(line).message)
    .filter(m => m?.toolName === "codemode");
  assert.equal(wrappers.length, 3);
  assert.equal(leaked, false);
  assert.ok(!log.includes("fixture-private"));
  for (const wrapper of wrappers) {
    assert.equal(wrapper.isError, false, JSON.stringify(wrapper.content));
    assert.equal(wrapper.nestedCalls.calls.length, 2);
    assert.equal(wrapper.details.lapsV1?.length, 2, "two per-call measurements");
  }
  const { stdout } = await execFile(laps, ["waste", "--root", session, "--json"], options);
  const report = JSON.parse(stdout);
  assert.equal(report.totals.repeats, 4);
  assert.equal(report.totals.timed, 4);
  assert.equal(report.totals.priced_repeats, 4);
  assert.equal(report.totals.pi_responses, 0);
  assert.equal(report.pi_nested.confirmed, 4);
  assert.equal(report.pi_nested.fingerprinted, 6);
  const doctor = JSON.parse((await execFile(laps, ["doctor", "--source", "pi", "--root", session, "--json"], options)).stdout);
  assert.equal(doctor.sources[0].status, "observed");
  assert.equal(doctor.sources[0].metrics.usable, 6);
  assert.equal(doctor.sources[0].metrics.pi_nested.fingerprinted, 6);
  assert.equal(report.totals.bytes, Buffer.byteLength("fixture-private") * 4);
  assert.equal(report.totals.reads, 2);
  assert.equal(report.totals.shell, 2);
  assert.ok(!JSON.stringify(report).includes(wrappers[0].details.lapsV1[0].digest));
  console.log("Pi host OK: six nested results, four timed and priced repeats. No raw output leaked.");
} finally {
  server.closeAllConnections();
  server.close();
  await rm(cwd, { recursive: true, force: true });
}
