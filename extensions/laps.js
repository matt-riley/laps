// Pi keeps nested call metadata but omits child results. Add a bounded
// equality tag and UTF-8 size to the *outer* result's private details.
// The random key never leaves memory. Reloads intentionally break matching.
import { createHmac, randomBytes } from "node:crypto";

function measure(result, key) {
  const { content, details } = result ?? {};
  if (!Array.isArray(content) || !content.length ||
      details?.truncation?.truncated || details?.fullOutputPath || details?.truncated) return;
  if (content.some(part => part?.type !== "text" || typeof part.text !== "string")) return;
  const text = content.map(part => part.text).join("");
  if (!text.trim() || text.trim() === "(no output)") return;
  return { bytes: Buffer.byteLength(text), digest: createHmac("sha256", key).update(text).digest("hex") };
}

export default function laps(pi) {
  let key = randomBytes(32);
  let lapsScope = randomBytes(16).toString("hex");
  const pending = new Map();
  pi.on("session_start", () => {
    pending.clear();
    key = randomBytes(32);
    lapsScope = randomBytes(16).toString("hex");
  });
  pi.on("agent_end", () => { pending.clear(); });
  pi.on("tool_execution_end", (event) => {
    const { parentToolCallId: parent, toolCallId: id, toolName: name } = event;
    if (!parent || event.isError || (name !== "read" && name !== "bash")) return;
    if (!pending.has(parent) && pending.size >= 256) return;
    const batch = pending.get(parent) ?? new Map();
    if (batch.size >= 256) return;
    // Never select a result from an ambiguous ID or rely on completion order.
    const stats = batch.has(id) ? undefined : measure(event.result, key);
    batch.set(id, stats ? { id, name, ...stats } : null);
    pending.set(parent, batch);
  });
  pi.on("message_end", ({ message }) => {
    if (message.role !== "toolResult") return;
    const batch = pending.get(message.toolCallId);
    pending.delete(message.toolCallId);
    if (!batch || message.toolName !== "codemode") return;
    const calls = message.nestedCalls?.calls;
    if (!Array.isArray(calls)) return;
    const lapsV1 = [];
    for (const call of calls) {
      const stats = batch.get(call.id);
      if (stats?.name === call.name && call.status === "ok") lapsV1.push(stats);
    }
    if (lapsV1.length) {
      return { message: { ...message, details: { ...message.details, lapsScope, lapsV1 } } };
    }
  });
}
