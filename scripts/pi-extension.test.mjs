import test from "node:test";
import assert from "node:assert/strict";
import laps from "../extensions/laps.js";

function host() {
  const hooks = {};
  laps({ on: (name, fn) => { hooks[name] = fn; } });
  hooks.session_start();
  function end(parent, id, text, extra = {}) {
    hooks.tool_execution_end({
      toolName: "read", parentToolCallId: parent, toolCallId: id,
      result: { content: [{ type: "text", text }] }, ...extra
    });
  }
  function wrap(parent, ids) {
    const message = {
      role: "toolResult", toolName: "codemode", toolCallId: parent,
      content: [{type: "text", text: "outer"}], details: { other: 1 },
      nestedCalls: { complete: true, calls: ids.map(id => ({ id, name: "read", status: "ok" })) }
    };
    const updated = hooks.message_end({ message })?.message;
    assert.deepEqual(message.details, { other: 1 });
    if (updated) {
      assert.deepEqual(updated.content, message.content);
      assert.equal(updated.details.other, 1);
    }
    return updated?.details;
  }
  return { hooks, end, wrap };
}

test("join by parent and child, count UTF-8 bytes and rotate equality tags", () => {
  const { hooks, end, wrap } = host();
  end("a", "a/2", "different");
  end("b", "b/1", "private🌙");
  end("a", "a/1", "private🌙");
  const a = wrap("a", ["a/1", "a/2"]);
  const b = wrap("b", ["b/1"]);
  assert.deepEqual(a.lapsV1.map(row => row.id), ["a/1", "a/2"]);
  assert.equal(a.lapsV1[0].bytes, 11);
  assert.equal(a.lapsV1[0].digest, b.lapsV1[0].digest);
  assert.notEqual(a.lapsV1[1].digest, b.lapsV1[0].digest);
  assert.equal(a.lapsScope, b.lapsScope);
  assert.doesNotMatch(JSON.stringify(a), /private|different/);
  assert.equal(wrap("a", ["a/1"]), undefined);
  end("z", "z/1", "not retained");
  hooks.session_start();
  assert.equal(wrap("z", ["z/1"]), undefined);
  end("a", "a/1", "private🌙");
  const other = wrap("a", ["a/1"]);
  assert.notEqual(other.lapsScope, a.lapsScope);
  assert.notEqual(other.lapsV1[0].digest, a.lapsV1[0].digest);
});

test("ignore direct tools, ambiguous IDs, errors, absent, mixed and truncated output", () => {
  const { hooks, end, wrap } = host();
  const text = { type: "text", text: "partial" };
  end(undefined, "a/0", "direct");
  end("a", "a/1", "first");
  end("a", "a/1", "second");
  end("a", "a/2", "failed", { isError: true });
  end("a", "a/3", " ");
  end("a", "a/4", "preview", { result: { content: [text], details: { truncation: { truncated: true } } } });
  end("a", "a/5", "mixed", { result: { content: [text, { type: "image" }] } });
  end("a", "a/6", "partial", { result: { content: [text], details: { fullOutputPath: "secret" } } });
  end("a", "a/7", "(no output)");
  end("a", "a/8", "unknown", { toolName: "other" });
  assert.equal(wrap("a", Array.from({length: 9}, (_, i) => "a/" + i)), undefined);
  end("x", "x/1", "discard");
  hooks.agent_end();
  assert.equal(wrap("x", ["x/1"]), undefined);
});
