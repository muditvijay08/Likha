"use client";
// Pieces shared by the member app screens (Home, Discover, Likes, Chats, Menu).
import Link from "next/link";
import { usePathname } from "next/navigation";
import { createContext, useCallback, useContext, useEffect, useState, type ReactNode } from "react";
import { api, type CityQueue, type HomeData, type Prices } from "@/lib/api";

// ---------------------------------------------------------------- app data (Home summary + prices, loaded once)
interface AppData { home: HomeData | null; prices: Prices; reload(): Promise<void>; toast(msg: string): void   /** Feature switches from Admin. A key that is missing counts as on. */
  features: Record<string, boolean>;
}
const Ctx = createContext<AppData>({ home: null, prices: {}, features: {}, reload: async () => {}, toast: () => {} });
export const useApp = () => useContext(Ctx);
/** Screen → feature switch. Screens not listed are always on. */
export const FEATURE_OF: Record<string, string> = {
  "/kick": "daily_kick", "/saathi": "saathi", "/maasi": "rishta_maasi", "/imagine": "imagine_us", "/couple": "couple_mode",
  "/travel": "travel_mode", "/check": "check_anyone", "/matches": "golden_hours", "/why-not": "why_not",
  "/events": "events",
};
/** Screens that need people nearby. In a city that isn't open yet they show "Opening soon" instead. */
const NEEDS_LOCAL_POOL = ["/discover", "/filters", "/boost", "/travel", "/events"];

export function FeatureGate({ path, children }: { path: string; children: ReactNode }) {
  const { features, home } = useApp();
  const top = "/" + (path.split("/")[1] ?? "");
  if (home?.city && home.city.status !== "live" && NEEDS_LOCAL_POOL.includes(top)) return <OpeningSoon city={home.city.name} />;
  if (top === "/matches" || featureOn(features, top)) return <>{children}</>;
  return (
    <div className="app-body" style={{ textAlign: "center", justifyContent: "center", gap: 10 }} role="status">
      <h1 style={{ margin: 0, fontFamily: "var(--serif)", fontSize: 24, fontWeight: 600 }}>Not available right now</h1>
      <p style={{ margin: 0, color: "var(--muted)" }}>This feature is switched off in your city for now. Everything else works as usual.</p>
      <a href="/home" className="pillbtn" style={{ alignSelf: "center" }}>Back to Home</a>
    </div>
  );
}
/** Pre-launch: everything that works without people nearby stays open; Discover waits for the city. */
function OpeningSoon({ city }: { city: string }) {
  const [q, setQ] = useState<CityQueue | null>(null);
  useEffect(() => { api().cityQueue().then(setQ).catch(() => {}); }, []);
  const pct = q ? Math.min(100, Math.round((q.members / q.threshold) * 100)) : 0;
  const row = { gap: 12, padding: "14px 16px", borderRadius: 12, border: "1px solid var(--line)", background: "#fff", color: "var(--ink)", textDecoration: "none" } as const;
  return (
    <div className="app-body pad" style={{ gap: 14 }} role="status">
      <h1 className="h1" style={{ margin: 0 }}>{city} opens soon</h1>
      <p className="sub" style={{ margin: 0 }}>Discover needs people near you, so we open a city once {q?.threshold.toLocaleString("en-IN") ?? "enough"} members join. Your profile is ready for that day.</p>
      {q && (
        <section aria-label="How close your city is" className="stack" style={{ gap: 8, padding: 16, borderRadius: 12, background: "var(--ink)", color: "#fff" }}>
          <div style={{ height: 8, borderRadius: 999, background: "#3A3632" }}><div style={{ width: `${pct}%`, height: 8, borderRadius: 999, background: "var(--action)" }} /></div>
          <div className="row small" style={{ justifyContent: "space-between", color: "#D8D2CB" }}><span>{q.members.toLocaleString("en-IN")} joined</span><span>{q.threshold.toLocaleString("en-IN")} opens {city}</span></div>
        </section>
      )}
      <strong style={{ fontSize: 15, marginTop: 4 }}>Works today</strong>
      <Link href="/my-kundli" className="row" style={row}><span className="stack" style={{ gap: 2, flex: 1 }}><strong>Your kundli</strong><span className="small">Chart, dasha and your Daily Kick</span></span><span aria-hidden="true">→</span></Link>
      <Link href="/check" className="row" style={row}><span className="stack" style={{ gap: 2, flex: 1 }}><strong>Check With Anyone</strong><span className="small">See your Gunas with someone you already know</span></span><span aria-hidden="true">→</span></Link>
      <Link href="/home" className="row" style={row}><span className="stack" style={{ gap: 2, flex: 1 }}><strong>Saathi</strong><span className="small">Your virtual companion, not a real person</span></span><span aria-hidden="true">→</span></Link>
      <Link href="/waitlist" className="btn" style={{ marginTop: 6 }}>Invite friends, open {city} sooner</Link>
    </div>
  );
}

export const featureOn = (f: Record<string, boolean>, href: string) => FEATURE_OF[href] ? f[FEATURE_OF[href]] !== false : true;

export function AppProvider({ children }: { children: ReactNode }) {
  const [home, setHome] = useState<HomeData | null>(null);
  const [prices, setPrices] = useState<Prices>({});
  const [msg, setMsg] = useState<string | null>(null);
  const [features, setFeatures] = useState<Record<string, boolean>>({});
  useEffect(() => { api().myFeatures().then(setFeatures).catch(() => {}); }, []);
  useEffect(() => { import("@/lib/push").then((m) => m.syncPush()).catch(() => {}); }, []);   // keep this device linked if notifications are on
  const reload = useCallback(async () => {
    const [h, p] = await Promise.all([api().home(), api().prices()]);
    setHome(h); setPrices(p);
  }, []);
  useEffect(() => { reload().catch(() => {}); }, [reload]);
  const toast = useCallback((m: string) => { setMsg(m); setTimeout(() => setMsg((cur) => (cur === m ? null : cur)), 5000); }, []);
  return (
    <Ctx.Provider value={{ home, prices, features, reload, toast }}>
      {children}
      {/* the live region stays in the page so screen readers announce each new message */}
      <div role="status" aria-live="polite" aria-atomic="true" className={msg ? "toast" : "sr"}>{msg ?? ""}</div>
    </Ctx.Provider>
  );
}

/** First try of a toolkit feature: a few credits once. The thank-you toast shows at most once a session (the wallet lists every reward). */
export function useTried() {
  const { reload, toast } = useApp();
  return useCallback((key: string, label: string) => {
    api().tried(key).then((first) => {
      if (!first) return;
      reload().catch(() => {});
      let shown = false;
      try { shown = sessionStorage.getItem("likha-tried-toast") === "1"; sessionStorage.setItem("likha-tried-toast", "1"); } catch { /* storage blocked */ }
      if (!shown) toast(`+5 credits for trying ${label}. More in your toolkit.`);
    }).catch(() => {});
  }, [reload, toast]);
}

/** The one place that says how the two scores relate (Gunas first, Jodi explained). Matches kundli/likha_kundli/milan.py jodi_score(). */
export const GUNA_INFO = "Guna Milan: the traditional 36-point kundli match. 18 or more is traditionally acceptable, 25 or more good.";
export const JODI_INFO = "Likha's own score, out of 100. 70 points come from your Gunas. 15 come from Manglik fit, and 15 from how each person's Venus sits with the other's Moon. If a Nadi or Bhakoot dosha is classically cancelled, its points count again. The Gunas are the traditional number; the Jodi Score is ours.";

/** Price label from the member's own price list (after tier discount). */
export const price = (p: Prices, key: string, fallback: number) => p[key] ?? fallback;

/** True on laptop-width screens (1024px+), where the app shows a sidebar and split views. False until mounted. */
export function useDesk(): boolean {
  const [desk, setDesk] = useState(false);
  useEffect(() => {
    const m = window.matchMedia("(min-width: 1024px)");
    const on = () => setDesk(m.matches); on();
    m.addEventListener("change", on); return () => m.removeEventListener("change", on);
  }, []);
  return desk;
}

// ---------------------------------------------------------------- bottom navigation
const I = {
  home: <path d="M3 11l9-7 9 7v9a1 1 0 0 1-1 1h-5v-6h-6v6H4a1 1 0 0 1-1-1z" />,
  kundli: <><rect x="3.5" y="3.5" width="17" height="17" rx="1.5" /><path d="M3.5 3.5l17 17M20.5 3.5l-17 17M12 3.5L3.5 12 12 20.5 20.5 12z" /></>,
  discover: <path d="M12 3l2.6 5.6 6 .7-4.5 4.1 1.2 6L12 16.5 6.7 19.4l1.2-6L3.4 9.3l6-.7z" />,
  connect: <path d="M4 5h16v11H8l-4 4z" />,
  you: <><circle cx="12" cy="8" r="4" /><path d="M4 21c1.5-4 4.5-6 8-6s6.5 2 8 6" /></>,
};
// Nov 2026 redesign: Home (companion), Kundli, Discover, Connect (likes, matches, chats), You (profile, wallet, settings).
const TABS = [
  { href: "/home", label: "Home", tip: "Your companion and today", icon: I.home, also: ["/saathi"] },
  { href: "/stars", label: "Kundli", tip: "Your chart, your day, your best matches", icon: I.kundli,
    also: ["/my-kundli", "/kick", "/golden", "/readings", "/why-not", "/check", "/maasi", "/guru"] },
  { href: "/discover", label: "Discover", tip: "Find people your stars like", icon: I.discover, also: ["/profile", "/filters", "/report", "/travel", "/boost", "/events"] },
  { href: "/matches", label: "Connect", tip: "Likes, matches and chats", icon: I.connect,
    also: ["/likes", "/match", "/chat", "/couple", "/universe", "/seven", "/together", "/imagine", "/story", "/share-date", "/date", "/intent"] },
  { href: "/menu", label: "You", tip: "Profile, wallet and settings", icon: I.you,
    also: ["/me", "/wallet", "/store", "/settings", "/privacy", "/safety", "/plans", "/tiers", "/invite", "/cupid", "/family", "/trusted"] },
] as const;

export function BottomNav() {
  const path = usePathname();
  const { home } = useApp();
  return (
    <nav className="nav" aria-label="Main">
      <Link href="/home" className="nav-brand" aria-label="Likha home">Likha<span>.</span></Link>
      {TABS.map((t, i) => {
        const on = path === t.href || t.also.some((a) => path.startsWith(a));
        const badge = t.href === "/matches" ? (home?.unread ?? 0) + (home?.likes_count ?? 0) : 0;
        return (
          <Link key={t.href} href={t.href} aria-current={on ? "page" : undefined}
            className={`tip tip-up${i === 0 ? "" : i === 4 ? " tip-r" : " tip-c"}`} data-tip={t.tip}>
            <svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth={on ? 2.4 : 1.8} aria-hidden="true">{t.icon}</svg>
            {t.label}<span className="dot" />
            {!!badge && <span className="badge" aria-label={`${badge} new`}>{badge > 99 ? "99+" : badge}</span>}
          </Link>
        );
      })}
    </nav>
  );
}

// ---------------------------------------------------------------- small pieces
export function Info({ text, cls = "" }: { text: string; cls?: string }) {
  return <span className={`info tip ${cls}`} tabIndex={0} role="note" aria-label={text} data-tip={text}>i</span>;
}

// Initials stay readable (4.5:1 or better) and never code gender; no blue or purple (design system).
const PALETTE = [["#FFEDDE", "#9A3412"], ["#FFF8EF", "#C2410C"], ["#FFEDDE", "#7C2D12"], ["#E4F4EE", "#1F5E49"], ["#F3EFE9", "#111111"]];
export const tint = (name: string) => PALETTE[(name.charCodeAt(0) + (name.charCodeAt(1) || 0)) % PALETTE.length];

export function Avatar({ name, photo, size = 56, ring, style }: { name: string; photo?: string | null; size?: number; ring?: string; style?: React.CSSProperties }) {
  const [bg, fg] = tint(name);
  return (
    <span className="avatar" style={{ width: size, height: size, background: bg, color: fg, fontSize: size * 0.4, border: ring ? `3px solid ${ring}` : undefined, ...style }}>
      {photo ? <img src={photo} alt="" /> : name.slice(0, 1).toUpperCase()}
    </span>
  );
}

/** Large photo area: real photo if there is one, otherwise the initial on a soft colour (as in the design). */
export function PhotoBlock({ name, photos, height, index = 0, children }: { name: string; photos: string[]; height: number; index?: number; children?: ReactNode }) {
  const [bg, fg] = tint(name);
  const src = photos[index];
  return (
    <div style={{ position: "relative", height, flex: "none", background: bg, display: "flex", alignItems: "center", justifyContent: "center",
      fontFamily: "var(--serif)", fontSize: 96, color: fg, overflow: "hidden" }}>
      {src ? <img src={src} alt={`${name}, photo ${index + 1}`} style={{ position: "absolute", inset: 0, width: "100%", height: "100%", objectFit: "cover" }} />
           : <span aria-hidden="true">{name.slice(0, 1)}</span>}
      {children}
    </div>
  );
}

export const Chevron = ({ color = "#706C67" }: { color?: string }) => (
  <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke={color} strokeWidth="2" aria-hidden="true" style={{ flex: "none" }}><path d="M9 5l7 7-7 7" /></svg>
);
export const LockIcon = ({ color = "#706C67" }: { color?: string }) => (
  <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke={color} strokeWidth="2" aria-hidden="true"><rect x="5" y="11" width="14" height="10" rx="2" /><path d="M8 11V8a4 4 0 0 1 8 0v3" /></svg>
);
export const Coin = () => (
  <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" aria-hidden="true"><circle cx="12" cy="12" r="8" /><path d="M12 8v8M9.5 10.5h4a1.5 1.5 0 0 1 0 3h-3" /></svg>
);

export function CreditsPill({ label }: { label?: string }) {
  const { home } = useApp();
  return (
    <Link href="/wallet" className="pillbtn credits tip tip-r" data-tip="Your credits. 1 credit = ₹1">
      <Coin />{home ? <>{home.balance}{label ? ` ${label}` : ""}</> : <span className="skel" aria-label="Loading balance" style={{ display: "inline-block", width: 44, height: 12, borderRadius: 6 }} />}
    </Link>
  );
}

export function SampleTag({ on }: { on?: boolean }) {
  return on ? <span className="sample-tag" title="Demo mode: this is a sample profile, not a real person">SAMPLE PROFILE</span> : null;
}

export const GOAL_LABEL: Record<string, string> = { dating: "Dating", matchmaking: "Matchmaking" };
export const TIER_LABEL: Record<string, string> = { tara: "Tara", graha: "Graha", surya: "Surya" };
export const DIET_LABEL: Record<string, string> = { vegetarian: "Vegetarian", jain: "Jain", eggetarian: "Eggetarian", non_veg: "Non-veg", vegan: "Vegan" };

export const ago = (iso: string) => {
  const m = Math.max(0, Math.floor((Date.now() - new Date(iso).getTime()) / 60000));
  if (m < 60) return m < 2 ? "New" : `${m}m`;
  if (m < 1440) return `${Math.floor(m / 60)}h`;
  return `${Math.floor(m / 1440)}d`;
};

/** ₹499, ₹1,299 (prices are stored in paise and include GST). */
export const rupees = (paise: number) => `₹${(paise / 100).toLocaleString("en-IN", { maximumFractionDigits: 0 })}`;

export function Progress({ label, value, max, color = "#C2410C" }: { label: string; value: number; max: number; color?: string }) {
  const pct = max <= 0 ? 100 : Math.min(100, (value / max) * 100);
  return (
    <div className="stack" style={{ gap: 6 }}>
      <div className="row" style={{ justifyContent: "space-between", fontSize: 12, color: "#3A3632" }}><span>{label}</span><span>{Math.min(value, max)} / {max}{label.includes("streak") ? " days" : ""}</span></div>
      <div style={{ height: 6, borderRadius: 999, background: "#EBE6DF" }} role="progressbar" aria-label={label} aria-valuemin={0} aria-valuemax={max} aria-valuenow={Math.min(value, max)}>
        <div style={{ width: `${pct}%`, height: 6, borderRadius: 999, background: color }} /></div>
    </div>
  );
}

/** A labelled switch row (checkbox underneath, so it works with keyboards and screen readers). */
export function Toggle({ id, label, hint, checked, onChange, disabled }: { id: string; label: string; hint?: string; checked: boolean; onChange(v: boolean): void; disabled?: boolean }) {
  return (
    <label htmlFor={id} className="row" style={{ justifyContent: "space-between", gap: 12, padding: "12px 16px", fontSize: 14, cursor: "pointer" }}>
      <span className="stack" style={{ gap: 2 }}><span>{label}</span>{hint && <span style={{ fontSize: 12, color: "var(--muted)" }}>{hint}</span>}</span>
      <input id={id} type="checkbox" checked={checked} disabled={disabled} onChange={(e) => onChange(e.target.checked)} style={{ width: 22, height: 22, margin: 0, flex: "none", accentColor: "var(--link)" }} />
    </label>
  );
}
