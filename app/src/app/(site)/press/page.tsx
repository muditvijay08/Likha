// Press kit: the facts, the one-liner, the logo and who to talk to. Only what is true today; no invented numbers or quotes.
import type { Metadata } from "next";
import Link from "next/link";
import { Crumbs } from "@/components/site/chrome";
import { COMPANY, FEATURES, ONE_LINER, PRINCIPLES, SUMMARY } from "@/lib/about";

export const metadata: Metadata = {
  title: "Press kit · Likha, the kundli-first dating app",
  description: "Press kit for Likha, the kundli-first dating app built in Jaipur: facts, logo and press contact.",
  alternates: { canonical: "/press" },
};

export default function Press() {
  return (
    <>
      <section><div className="wrap narrow">
        <Crumbs items={[["Likha", "/"], ["Press"]]} />
        <h1>Press kit</h1>
        <p className="lead" style={{ marginTop: 12 }}>{ONE_LINER}</p>
      </div></section>
      <section className="tight"><div className="wrap narrow">
        <dl className="about-facts">
          <div><dt>In short</dt><dd>{SUMMARY}</dd></div>
          <div><dt>Company</dt><dd>{COMPANY.legalName}, {COMPANY.city}, {COMPANY.region}. Founded by {COMPANY.founder}.</dd></div>
          <div><dt>Launch city</dt><dd>Jaipur. More cities open as people join from them.</dd></div>
          <div><dt>Press contact</dt><dd><a href="mailto:help@likha.in?subject=Press">help@likha.in</a> (subject: Press)</dd></div>
        </dl>
        <div className="prose" style={{ marginTop: 32 }}>
          <h2>What makes Likha different</h2>
          <ul>{FEATURES.slice(0, 6).map(([t, d]) => <li key={t}><strong>{t}.</strong> {d}</li>)}</ul>
          <h2>What Likha won&apos;t do</h2>
          <ul>{PRINCIPLES.map((p) => <li key={p}>{p}</li>)}</ul>
          <h2>Logo</h2>
          <p><img src="/icons/icon-512.png" alt="Likha app icon" width={120} height={120} style={{ borderRadius: 26 }} /></p>
          <p><a href="/icons/icon-512.png" download>Download the app icon (PNG, 512 px)</a>. Please don&apos;t change its colours or add effects.</p>
          <p>Writing about Likha? We&apos;re happy to explain how the kundli engine works. See <Link href="/about">About</Link> and <Link href="/how-it-works">How it works</Link>.</p>
        </div>
      </div></section>
    </>
  );
}
