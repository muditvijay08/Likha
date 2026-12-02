// Payout worker: only a definite rejection counts as failed (part 42).
import { deepStrictEqual as assertEquals } from "node:assert";
import { fromEntity, readReply } from "../functions/_shared/payouts.ts";

Deno.test("processed payout is paid", () => assertEquals(fromEntity({ id: "pout_1", status: "processed", utr: "U1" }).kind, "paid"));
Deno.test("queued payout is still pending", () => assertEquals(fromEntity({ id: "pout_1", status: "queued" }).kind, "pending"));
Deno.test("reversed payout releases", () => assertEquals(fromEntity({ id: "pout_1", status: "reversed" }).kind, "reversed"));
Deno.test("a 4xx with a RazorpayX error is a definite failure", async () => {
  const o = await readReply(new Response(JSON.stringify({ error: { code: "BAD_REQUEST_ERROR", description: "Invalid VPA" } }), { status: 400 }));
  assertEquals(o.kind, "failed");
});
Deno.test("a 5xx is unknown, never failed", async () => assertEquals((await readReply(new Response("oops", { status: 502 }))).kind, "unknown"));
Deno.test("a 200 that isn't JSON is unknown", async () => assertEquals((await readReply(new Response("<html>", { status: 200 }))).kind, "unknown"));
Deno.test("a 4xx without an error code is unknown", async () => assertEquals((await readReply(new Response("{}", { status: 409 }))).kind, "unknown"));
