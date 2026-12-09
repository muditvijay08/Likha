"use client";
// Shell for every screen with the bottom navigation. Only active members get here; everyone else goes back to onboarding.
import { usePathname, useRouter } from "next/navigation";
import { useEffect, type ReactNode } from "react";
import { AppProvider, BottomNav, FeatureGate, useApp } from "@/components/app";
import { api } from "@/lib/api";
import { ConsentGate } from "@/components/gates";
import { resumePath } from "@/lib/flow";
import { useGuard } from "@/lib/guard";
import { takeClaim } from "@/lib/referral";

/** A Check With Anyone or gift link opened before signing up: claim it now and open the reading. */
function PendingClaim() {
  const router = useRouter();
  const { toast } = useApp();
  useEffect(() => {
    const c = takeClaim(); if (!c) return;
    (c.type === "crush" ? api().claimCrush(c.token) : api().openGift(c.token))
      .then((id) => router.push(`/readings/${id}`)).catch((e: Error) => toast(e.message));
  }, [router, toast]);
  return null;
}

const TITLES: Record<string, string> = {
  home: "Saathi", stars: "Kundli", "my-kundli": "My kundli", discover: "Discover", matches: "Connect", likes: "Likes", chat: "Chat", menu: "You",
  profile: "Profile", me: "My profile", wallet: "Wallet", store: "Astro Store", checkout: "Checkout", readings: "My readings", report: "Compatibility report",
  check: "Check With Anyone", saathi: "Saathi", settings: "Settings", safety: "Safety", sos: "SOS", events: "Events", date: "Plan a date",
  intent: "Intent check", kick: "Daily Kick", tiers: "Tiers", couple: "Couple", family: "Family", notifications: "Notifications", filters: "Filters",
  help: "Help", invoice: "Invoice", gift: "Gift a reading", "why-not": "Why Not", cupid: "Be a Cupid", travel: "Travel", boost: "Boost",
};

export default function AppLayout({ children }: { children: ReactNode }) {
  // Start Home's data now, in parallel with the sign-in check below (AppProvider picks up the same request).
  useEffect(() => { api().signedIn().then((yes) => { if (yes) api().prefetchHome?.(); }).catch(() => {}); }, []);
  const s = useGuard();
  const router = useRouter();
  const path = usePathname();
  const ready = s?.status === "active";
  useEffect(() => {
    if (!s || ready) return;
    if (s.status && ["suspended", "banned", "under_review"].includes(s.status)) router.replace("/account-status");
    else if (s.status === "deleted") api().signOut().then(() => router.replace("/start"));
    else router.replace(resumePath(s) === "/home" ? "/bonus" : resumePath(s));
  }, [s, ready, router]);
  // a title per screen, so screen readers announce where you are and browser tabs say it
  useEffect(() => {
    const top = path.split("/")[1] ?? "";
    document.title = `${TITLES[top] ?? "Likha"}${TITLES[top] ? " · Likha" : ""}`;
  }, [path]);
  // stay in Discover while using the app: on open, and whenever the app comes back to the front (the server throttles to 5 minutes)
  useEffect(() => {
    if (!ready) return;
    const touch = () => { if (document.visibilityState === "visible") api().touchActive().catch(() => {}); };
    touch();
    document.addEventListener("visibilitychange", touch);
    return () => document.removeEventListener("visibilitychange", touch);
  }, [ready]);
  if (!ready) return <main className="app" aria-busy="true"><div className="app-body"><div className="skel" style={{ height: 120 }} /></div></main>;
  return (
    <AppProvider>
      <PendingClaim />
      <div className="app">
        {api().demo && <div className="demo-bar" role="note">Demo mode · sample profiles, not real people</div>}
        <ConsentGate><FeatureGate path={path}>{children}</FeatureGate></ConsentGate>
      </div>
      {path !== "/sos" && <BottomNav />}{/* nothing to tap by mistake in an emergency */}
    </AppProvider>
  );
}
