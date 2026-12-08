// Safety worker. Woken at once when an urgent alert is raised (pg_net from private.raise_alert), and every 5 minutes by cron.
// 1. Share my date: at check-in time the member gets "All good?"; 15 minutes later with no answer an alert is queued.
// 2. Sends every queued alert (private.safety_alerts):
//    - audience "contacts": SMS to the member's trusted contacts (SOS, "I need help", missed check-in)
//    - audience "team": post to the team channel (LIKHA_ALERT_WEBHOOK) and SMS the on-call phone (LIKHA_SAFETY_PHONE)
//    A failed send is retried (2, 4, 8 ... minutes, 6 tries); failures show on Admin > Dashboard.
// 3. Deletes selfies kept for manual review once a person has decided.
// 4. Download my data: builds each member's file, stores it privately (exports/<user>/...), 7 days, then deletes it.
// 5. Erased members: removes every file under their folder in each bucket.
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

const BUCKETS = ["photos", "voice", "chat", "stories", "support", "selfies", "exports"];

/** Every file under a folder, at any depth. */
async function listAll(bucket: string, prefix: string): Promise<string[]> {
  const out: string[] = [];
  const { data, error } = await admin.storage.from(bucket).list(prefix, { limit: 1000 });
  if (error) throw new Error(`${bucket}: ${error.message}`);
  for (const f of data ?? []) {
    const path = `${prefix}/${f.name}`;
    if (f.id === null) out.push(...await listAll(bucket, path));      // a folder
    else out.push(path);
  }
  return out;
}

async function buildExports(): Promise<number> {
  const due = await rpc<{ id: string; user_id: string }[]>("svc_exports_due", { p_limit: 10 });
  for (const d of due) {
    try {
      const data = await rpc<unknown>("svc_export_json", { p_user: d.user_id });
      const path = `${d.user_id}/likha-data-${new Date().toISOString().slice(0, 10)}-${d.id.slice(0, 8)}.json`;
      const up = await admin.storage.from("exports").upload(path, new Blob([JSON.stringify(data, null, 2)], { type: "application/json" }), { upsert: true, contentType: "application/json" });
      if (up.error) throw new Error(up.error.message);
      await rpc("svc_export_done", { p_request: d.id, p_path: path });
    } catch (e) {
      await rpc("svc_export_done", { p_request: d.id, p_path: null, p_error: (e as Error).message });
    }
  }
  const old = await rpc<string[]>("svc_exports_expired", {});
  if (old.length) await admin.storage.from("exports").remove(old);
  return due.length;
}

async function purgeErased(): Promise<number> {
  const jobs = await rpc<{ id: number; user_id: string }[]>("svc_storage_purge_claim", { p_limit: 10 });
  for (const j of jobs) {
    try {
      for (const b of BUCKETS) {
        const files = await listAll(b, j.user_id).catch(() => [] as string[]);   // a bucket may not exist on this install
        for (let i = 0; i < files.length; i += 100) {
          const { error } = await admin.storage.from(b).remove(files.slice(i, i + 100));
          if (error) throw new Error(`${b}: ${error.message}`);
        }
      }
      await rpc("svc_storage_purge_done", { p_id: j.id, p_ok: true });
    } catch (e) {
      await rpc("svc_storage_purge_done", { p_id: j.id, p_ok: false, p_error: (e as Error).message });
    }
  }
  return jobs.length;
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
  const exports = await buildExports().catch((e) => { console.error("exports", e.message); return 0; });
  const purged = await purgeErased().catch((e) => { console.error("purge", e.message); return 0; });
  return json({ reminded: due.reminded, checkins_missed: due.queued ?? 0, alerts_sent: sent, alerts_failed: failed, selfies_deleted: gone.length, exports, purged });
});
