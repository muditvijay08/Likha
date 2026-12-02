// Safety worker. Woken at once when an urgent alert is raised (pg_net from private.raise_alert), and every 5 minutes by cron.
// 1. Share my date: at check-in time the member gets "All good?"; 15 minutes later with no answer an alert is queued.
// 2. Sends every queued alert (private.safety_alerts):
//    - audience "contacts": SMS to the member's trusted contacts (SOS, "I need help", missed check-in)
//    - audience "team": post to the team channel (LIKHA_ALERT_WEBHOOK) and SMS the on-call phone (LIKHA_SAFETY_PHONE)
//    A failed send is retried (2, 4, 8 ... minutes, 6 tries); failures show on Admin > Dashboard.
// 3. Deletes selfies kept for manual review once a person has decided.
// Cron (internal secret): */5 * * * *
import { key, loadKeys } from "../_shared/keys.ts";
import { admin, isInternal, json, rpc } from "../_shared/db.ts";
import { sendSafetySms, sendTeamSms } from "../_shared/sms.ts";

interface Alert { id: number; kind: string; audience: "team" | "contacts"; summary: string; created_at: string; attempts: number;
  payload: { member?: string; place?: string; starts_at?: string; contacts?: { name: string; phone: string }[] } }

async function deliver(a: Alert): Promise<void> {
  if (a.audience === "contacts") {
    const contacts = a.payload.contacts ?? [];
    if (!contacts.length) throw new Error("no trusted contacts on this date");
    const r = await sendSafetySms({ member: a.payload.member ?? "Your friend", place: a.payload.place ?? "their date", startsAt: a.payload.starts_at ?? a.created_at, contacts });
    if (r.sent === 0) throw new Error(`no SMS went out (${r.skipped} skipped)`);
    return;
  }
  const hook = key("LIKHA_ALERT_WEBHOOK"), phone = key("LIKHA_SAFETY_PHONE");
  if (!hook && !phone) throw new Error("no team channel: set LIKHA_ALERT_WEBHOOK or LIKHA_SAFETY_PHONE in Admin > Keys");
  let ok = false; const errs: string[] = [];
  if (hook) {
    const res = await fetch(hook, { method: "POST", headers: { "content-type": "application/json" }, signal: AbortSignal.timeout(10_000),
      body: JSON.stringify({ text: `URGENT (${a.kind.replace(/_/g, " ")}): ${a.summary}. Open Admin > Moderation.` }) }).catch((e) => { errs.push(`webhook: ${e.message}`); return null; });
    if (res?.ok) ok = true; else if (res) errs.push(`webhook ${res.status}`);
  }
  if (phone) {
    const sent = await sendTeamSms(phone, a.summary).catch((e) => { errs.push(`sms: ${(e as Error).message}`); return false; });
    if (sent) ok = true;
  }
  if (!ok) throw new Error(errs.join("; ") || "team alert not delivered");
}

Deno.serve(async (req) => {
  await loadKeys();
  if (!isInternal(req)) return json({ error: "internal only" }, 401);
  const due = await rpc<{ reminded: number; queued: number }>("svc_due_checkins", {});
  const alerts = await rpc<Alert[]>("svc_safety_alerts_claim", { p_limit: 50 });
  let sent = 0, failed = 0;
  for (const a of alerts) {
    try { await deliver(a); await rpc("svc_safety_alert_done", { p_id: a.id, p_ok: true }); sent++; }
    catch (e) { await rpc("svc_safety_alert_done", { p_id: a.id, p_ok: false, p_error: (e as Error).message }); failed++; console.error("alert", a.id, a.kind, (e as Error).message); }
  }
  // selfies kept for a person are deleted once decided
  const gone = await rpc<{ id: string; path: string }[]>("svc_selfies_to_delete", {}).catch(() => []);
  if (gone.length) {
    const { error } = await admin.storage.from("selfies").remove(gone.map((g) => g.path));
    if (!error) await rpc("svc_selfie_deleted", { p_ids: gone.map((g) => g.id) });
  }
  return json({ reminded: due.reminded, checkins_missed: due.queued ?? 0, alerts_sent: sent, alerts_failed: failed, selfies_deleted: gone.length });
});
