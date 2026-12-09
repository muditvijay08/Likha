// Data the public website reads from the live database (anonymous, read-only, the same rows the app shows): prices and
// the company and Grievance Officer details from Admin > Settings. Cached for an hour. Without a database (demo build)
// these return null and the page says where to find the information instead.

const URL_ = process.env.NEXT_PUBLIC_SUPABASE_URL;
const KEY = process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY;
const live = () => !!URL_ && !!KEY && process.env.NEXT_PUBLIC_DEMO !== "1";

async function rest<T>(path: string, init?: RequestInit): Promise<T | null> {
  if (!live()) return null;
  try {
    const r = await fetch(`${URL_}/rest/v1/${path}`, { ...init, headers: { apikey: KEY!, authorization: `Bearer ${KEY}`, "content-type": "application/json" },
      next: { revalidate: 3600 }, signal: AbortSignal.timeout(8000) });
    return r.ok ? ((await r.json()) as T) : null;
  } catch { return null; }
}

export interface PublicPrices {
  packs: { id: string; label: string; credits: number; price_paise: number; bonus_pct: number }[];
  plans: { key: string; label: string; price_paise: number; interval: string; trial_note: string | null }[];
  items: { key: string; label: string; credits: number }[];
}

export async function publicPrices(): Promise<PublicPrices | null> {
  const [packs, plans, items] = await Promise.all([
    rest<PublicPrices["packs"]>("credit_packs?select=id,label,credits,price_paise,bonus_pct&active=eq.true&order=price_paise"),
    rest<PublicPrices["plans"]>("subscription_plans?select=key,label,price_paise,interval,trial_note&active=eq.true&order=price_paise"),
    rest<PublicPrices["items"]>("price_list?select=key,label,credits&active=eq.true&order=credits"),
  ]);
  return packs && plans && items ? { packs, plans, items } : null;
}

export interface PublicContact {
  company?: { legal_name?: string; gstin?: string; cin?: string; address?: string };
  grievance_officer?: { name?: string; email?: string; phone?: string; ack_hours?: number; resolve_days?: number };
  support_email?: string;
}
export async function publicContact(): Promise<PublicContact | null> {
  return rest<PublicContact>("rpc/public_settings", { method: "POST", body: "{}" });
}

/** A value from Admin that is still the seed placeholder isn't shown as if it were real. */
export const real = (v: unknown): v is string => typeof v === "string" && v.trim() !== "" && !/placeholder|xxxx|todo|example|0000000000|^tbd$/i.test(v);

export const rupees = (paise: number) => `₹${(paise / 100).toLocaleString("en-IN", { maximumFractionDigits: 0 })}`;
