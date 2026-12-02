// Sends approved Cupid payouts by UPI through RazorpayX, then records the result.
// Cron hourly (internal secret). RazorpayX webhooks (payout.processed / payout.failed / payout.reversed) also land here.
// Docs: https://razorpay.com/docs/api/x/payouts/
// Never pay twice: only a definite rejection (a 4xx with a RazorpayX error) marks a payout failed and frees the earnings.
// A timeout, a 5xx or an unreadable reply leaves it "processing"; the next run asks RazorpayX by reference id.
import { hmacHex, safeEqual } from "../_shared/razorpay.ts";
import { key, loadKeys, mustKey } from "../_shared/keys.ts";
import { admin, isInternal, json, rpc } from "../_shared/db.ts";
import { fromEntity, readReply, type Outcome } from "../_shared/payouts.ts";

const RZP = "https://api.razorpay.com/v1";
const auth = () => "Basic " + btoa(`${key("RAZORPAYX_KEY_ID")}:${key("RAZORPAYX_KEY_SECRET")}`);

async function record(payoutId: string, o: Outcome) {
  if (o.kind === "pending") {
    if (o.id) await admin.from("cupid_payouts").update({ provider_payout_id: o.id }).eq("id", payoutId);
    return;
  }
  await rpc("svc_cupid_payout_result", {
    p_payout: payoutId, p_ok: o.kind === "paid", p_provider_id: "id" in o ? o.id : null, p_utr: o.kind === "paid" ? o.utr : null,
    p_reason: "reason" in o ? o.reason : null, p_definite: o.kind !== "unknown", p_reversed: o.kind === "reversed",
  });
}

async function send() {
  const due = await rpc<any[]>("svc_cupid_payouts_to_send", { p_limit: 50 });
  let sent = 0, unclear = 0;
  for (const p of due) {
    let o: Outcome;
    try {
      const res = await fetch(`${RZP}/payouts`, {
        method: "POST", signal: AbortSignal.timeout(20_000),
        headers: { authorization: auth(), "content-type": "application/json", "X-Payout-Idempotency": p.payout_id },
        body: JSON.stringify({
          account_number: key("RAZORPAYX_ACCOUNT_NUMBER"), amount: p.net_paise, currency: "INR", mode: "UPI",
          purpose: "payout", queue_if_low_balance: true, reference_id: p.payout_id, narration: "Likha Cupid",
          fund_account: { account_type: "vpa", vpa: { address: p.upi_id },
            contact: { name: p.legal_name, type: "vendor", reference_id: p.payout_id } },
        }),
      });
      o = await readReply(res);
    } catch (e) {
      o = { kind: "unknown", reason: (e as Error).message };          // timeout or network: RazorpayX may still have it
    }
    if (o.kind === "unknown") unclear++; else sent++;
    await record(p.payout_id, o);
  }
  return { due: due.length, sent, unclear };
}

/** Payouts left "processing": ask RazorpayX what happened (by its id, or by our reference id). */
async function settle() {
  const open = await rpc<{ payout_id: string; provider_payout_id: string | null }[]>("svc_cupid_payouts_unsettled", { p_limit: 50 });
  let settled = 0;
  for (const p of open) {
    try {
      const url = p.provider_payout_id ? `${RZP}/payouts/${p.provider_payout_id}`
        : `${RZP}/payouts?account_number=${encodeURIComponent(key("RAZORPAYX_ACCOUNT_NUMBER") ?? "")}&reference_id=${p.payout_id}`;
      const res = await fetch(url, { headers: { authorization: auth() }, signal: AbortSignal.timeout(20_000) });
      if (!res.ok) continue;
      const j = await res.json();
      const entity = p.provider_payout_id ? j : j.items?.[0];
      if (!entity) continue;                                           // RazorpayX never got it: the team decides (Admin > Payments)
      const o = fromEntity(entity);
      if (o.kind !== "pending") settled++;
      await record(p.payout_id, o);
    } catch { /* try again next run */ }
  }
  return { checked: open.length, settled };
}

Deno.serve(async (req) => {
  await loadKeys();
  const raw = await req.text();
  const sig = req.headers.get("x-razorpay-signature");
  if (sig) {                                                         // webhook from RazorpayX
    if (!safeEqual(await hmacHex(mustKey("RAZORPAYX_WEBHOOK_SECRET"), raw), sig)) return json({ error: "bad signature" }, 401);
    const ev = JSON.parse(raw);
    const p = ev.payload?.payout?.entity;
    if (p?.reference_id && ["payout.processed", "payout.failed", "payout.reversed", "payout.rejected"].includes(ev.event)) {
      await record(p.reference_id, fromEntity(p));
    }
    return json({ ok: true });
  }
  if (!isInternal(req)) return json({ error: "internal only" }, 401);
  return json({ ...(await send()), ...(await settle()) });
});
