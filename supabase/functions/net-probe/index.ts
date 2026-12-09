// Connectivity check from Supabase to our own servers (site, admin, kundli engine). Internal only (x-likha-internal).
// Reads nothing private and sends nothing but a GET to each health URL. Called from SQL:
//   select private.call_function('net-probe');  then read net._http_response for the result.
import { key, loadKeys } from "../_shared/keys.ts";
import { isInternal, json } from "../_shared/db.ts";

async function probe(url: string) {
  const t = Date.now();
  try {
    const r = await fetch(url, { signal: AbortSignal.timeout(12_000), redirect: "manual" });
    const body = url.includes("ipify") ? (await r.text()).slice(0, 60) : undefined;   // the address Supabase calls out from
    return { url, status: r.status, ms: Date.now() - t, ...(body ? { body } : {}) };
  } catch (e) {
    return { url, error: (e as Error).name + ": " + (e as Error).message.slice(0, 120), ms: Date.now() - t };
  }
}

Deno.serve(async (req) => {
  await loadKeys();
  if (!isInternal(req)) return json({ error: "internal only" }, 401);
  const kundli = (key("KUNDLI_URL") ?? "").replace(/\/+$/, "");
  const site = Deno.env.get("LIKHA_SITE") ?? "https://likha.in";
  const admin = Deno.env.get("LIKHA_ADMIN_SITE") ?? "https://admin.likha.in";
  const urls = [`${site}/open`, `${admin}/login`, ...(kundli.startsWith("https://") ? [`${kundli}/health`] : []), "https://example.com/",
    // reference hosts: IPv4-only (ipify), and the providers our workers call
    "https://api.ipify.org/", "https://api64.ipify.org/", "https://control.msg91.com/", "https://api.razorpay.com/"];
  return json({ results: await Promise.all(urls.map(probe)) });
});
