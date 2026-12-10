// L9 Founding Members website (likha.in). Server-rendered for search engines; the form and city counts load in the browser.
// Design: night sky over the Pink City. The kundli in the hero draws itself once; everything else stays still.
import type { Metadata } from "next";
import Link from "next/link";
import { Cta, Faq, JsonLd, RashiLinks } from "@/components/site/chrome";
import { CityUnlocks, SignedInRedirect, WaitlistForm } from "@/components/site/client";
import { GUIDES, SITE_URL } from "@/lib/site";
import { appLd, organizationLd } from "@/lib/about";
import { StockPhoto } from "@/components/stock-photo";

export const metadata: Metadata = {
  title: "Likha · Modern dating with your kundli at the centre",
  description: "Are the stars on your side? Likha is a modern dating app built around your kundli: Guna Milan, Jodi Score and real-life fit on every profile, before you take it ahead. Real, verified people. Free to date. Jaipur is live.",
  alternates: { canonical: "/" },
  openGraph: { title: "Likha · Are the stars on your side?", description: "Modern dating with your kundli at the centre. Real, verified people. Free to date.", url: "/", siteName: "Likha", locale: "en_IN", type: "website" },
};

const FAQ: [string, string][] = [
  ["Is Likha free?", "Yes. Making your kundli, liking, matching and chatting are free. Some extras, like detailed readings and Boost, are paid, and you always see the price first."],
  ["What is a kundli-first dating app?", "Instead of only photos, every profile shows how your birth charts match: the traditional 36-Guna Milan and Likha's Jodi Score. You still decide who to like; the stars just help you start with better odds."],
  ["Do other people see my birth date or time?", "No. Your birth date, time and place stay private. Others see only your Moon sign, nakshatra and how well your charts match."],
  ["Are the profiles real?", "Every member signs up with their own phone number and takes a selfie at sign-up. Likha never creates fake profiles, and our safety team reviews every report."],
  ["When does my city open?", "Each city opens when it reaches its Founding Members. Join the list and we'll send you one SMS the day your city opens."],
];

// The hero: real people first, with a sample of what Likha adds (the kundli match). The mini chart draws itself and
// the Gunas count up once (one of the three motion moments); both stay still for people who prefer less motion.
function HeroArt() {
  return (
    <div className="hero-art">
      <figure className="hero-photo"><StockPhoto name="laugh" eager sizes="(max-width: 900px) 100vw, 46vw" /></figure>
      <div className="kundli-art hero-match" role="img" aria-label="Sample match: 27 of 36 Gunas, Jodi Score 92 of 100, Moon signs supportive, no dosha">
        <svg className="mini" viewBox="0 0 100 100" aria-hidden="true">
          <path className="ln" pathLength={1} d="M4 4H96V96H4Z" />
          <path className="ln soft" pathLength={1} d="M4 4L96 96" />
          <path className="ln soft" pathLength={1} d="M96 4L4 96" />
          <path className="ln" pathLength={1} d="M50 4L96 50L50 96L4 50Z" />
        </svg>
        <div className="score"><b className="count" aria-hidden="true" /><span>of 36 Gunas</span></div>
        <ul aria-hidden="true"><li><b>92</b>/100 Jodi Score</li><li>Moon signs: supportive</li><li>No dosha</li></ul>
        <span className="tag">Sample match</span>
      </div>
      <span className="sticker s1" aria-hidden="true">Mummy will ask your nakshatra. Ab answer ready hai.</span>
      <span className="sticker s2" aria-hidden="true">27/36. Shaadi material? 👀</span>
      <p className="hero-credit">Photo: Pexels. Models, not Likha members.</p>
    </div>
  );
}

// Real screens from the app (demo build, sample profiles). Regenerate them when the screens change.
const SCREENS: [string, string, string][] = [
  ["discover", "Gunas on every profile", "Know the score before you even say hi. From both real charts, not vibes."],
  ["stars", "Your stars, every day", "Who's into you, today's best match, and exactly when to text."],
  ["reallife", "Beyond the stars", "Chai or coffee? Kids now or later? Joint family? Ab pehle se pata chalega."],
  ["match", "Both said yes", "Ab baat karo! The stars even pick a good time to start."],
  ["sharedate", "Safe first dates", "Someone you trust knows where you are. Masti, but safely."],
];

export default function Home() {
  return (
    <>
      <SignedInRedirect />
      <JsonLd data={[
        organizationLd(), appLd(),
        { "@context": "https://schema.org", "@type": "WebSite", name: "Likha", url: SITE_URL, inLanguage: "en-IN", publisher: { "@id": `${SITE_URL}/#organization` } },
      ]} />

      <section className="night home-hero">
        <div className="stars" />
        <div className="wrap grid">
          <div className="copy">
            <p className="deva" lang="hi" style={{ margin: 0 }}>जो लिखा है, वो मिलेगा</p>
            <h1>Dil bole yes. <span className="line2">Stars bole?</span></h1>
            <p className="lead">Likha is modern dating with your kundli at the centre. Before you take it ahead, find out if the stars are rooting for you two: Guna Milan, Jodi Score and real-life fit on every profile. Real people. Free to date. No pandit uncle needed.</p>
            <p className="proof">Planet positions from NASA JPL data. Haan, NASA. Plus the Lahiri ayanamsa and classical Guna Milan rules, so no guesswork.</p>
            <div className="actions">
              <Link className="pill-btn lg" href="/start">In Jaipur? Shuru karo, free</Link>
              <Link className="pill-btn lg ghost" href="#join">Other city? Line mein lag jao</Link>
            </div>
            <span className="live"><i aria-hidden="true" />Jaipur is open now. Your city? Bas thoda sa wait.</span>
          </div>
          <HeroArt />
        </div>
      </section>

      <section className="founding">
        <div className="wrap grid">
          <div id="join" className="form-col" style={{ scrollMarginTop: 90 }}><WaitlistForm /></div>
          <div className="f-info">
            <h2>Each city opens when its Founding Members join</h2>
            <p className="lead">Put your name down for your city. You&apos;ll get one SMS the day it opens, and an invite link that moves you up the list for every friend who joins.</p>
            <CityUnlocks />
          </div>
        </div>
      </section>

      <section className="screens" aria-labelledby="screens-h">
        <div className="wrap">
          <div className="sec-head"><h2 id="screens-h">Har step pe, stars saath</h2><p>From the first &ldquo;hi&rdquo; to the first date, your kundli is the wingman you never had.</p></div>
          <ul className="screen-row">
            {SCREENS.map(([f, t, d]) => (
              <li key={f}>
                <div className="screen-frame"><img src={`/screens/${f}.webp`} width={585} height={1266} alt={`Likha app: ${t}`} loading="lazy" decoding="async" /></div>
                <h3>{t}</h3><p>{d}</p>
              </li>
            ))}
          </ul>
          <p className="credit">Screens from the Likha app. Sample profiles, not real people.</p>
        </div>
      </section>

      <section className="written">
        <div className="wrap grid">
          <div>
            <div className="sec-head"><h2>Kaise likha jaata hai match</h2></div>
            <ol>
              <li><div><h3>Make your kundli</h3><p>Birth date, time and place. One minute, free, and your birth details stay private. No pandit appointment.</p></div></li>
              <li><div><h3>See how you match</h3><p>Every profile shows your Gunas out of 36 and your Jodi Score. Stalking, but make it astrological.</p></div></li>
              <li><div><h3>Like, match and chat</h3><p>They like you back? Chat khul gaya. Golden Hours tell you the best time for the two of you to talk or meet.</p></div></li>
              <li><div><h3>Meet safely</h3><p>Share the date with your bestie. We check in after, and text them if you go quiet.</p></div></li>
            </ol>
            <p style={{ marginTop: 28 }}><Link href="/how-it-works">More about how Likha works</Link></p>
          </div>
          <figure className="written-photo"><div className="ph"><StockPhoto name="her" sizes="(max-width: 900px) 100vw, 340px" /></div><figcaption>Photo: Pexels. A model, not a Likha member.</figcaption></figure>
        </div>
      </section>

      <section className="moments" aria-label="Moments worth matching for">
        <div className="wrap">
          <div className="sec-head"><h2>Moments worth matching for</h2><p>The chai that turns into an hour. The joke only you two get. The stars do the intro; the rest is all you.</p></div>
          <div className="mosaic">
            <figure className="m1"><StockPhoto name="lake" sizes="(max-width: 900px) 100vw, 55vw" /></figure>
            <figure className="m2"><StockPhoto name="chai" /></figure>
            <figure className="m3"><StockPhoto name="talk" /></figure>
          </div>
          <p className="credit">Photos: Pexels. Models, not Likha members.</p>
        </div>
      </section>

      <section style={{ background: "#fff" }}>
        <div className="wrap">
          <div className="sec-head"><h2>Made for how India actually dates</h2></div>
          <div className="promises">
            <div><h3>Real people only</h3><p>Phone sign-up and a selfie step for everyone. Likha never creates fake profiles, and a safety team reviews every report.</p></div>
            <div><h3>Women set the pace</h3><p>Women can choose to message first. Anyone can go incognito, so only people they&apos;ve liked can see them.</p></div>
            <div><h3>Manglik shown, never a filter</h3><p>Families check it, so we show it. We never hide anyone because of it. Caste? We don&apos;t ask. Next question.</p></div>
            <div><h3>Honest about the stars</h3><p>A good match is a great start, not a promise. No scary predictions, no gemstones for sale.</p></div>
          </div>
          <p style={{ marginTop: 32 }}><Link href="/safety">How Likha keeps you safe</Link></p>
        </div>
      </section>

      <section className="crush">
        <div className="wrap grid">
          <div className="stack" style={{ gap: 16 }}>
            <h2>Got a crush? See if it&apos;s written in the stars.</h2>
            <p className="lead">Check how your Moon signs get along for free, then send them an invite from your own WhatsApp to unlock the full match together.</p>
            <div><Link className="pill-btn lg" href="/check-your-crush">Check your crush</Link></div>
          </div>
          <div className="pair" aria-hidden="true"><span>Y</span><span>?</span></div>
        </div>
      </section>

      <RashiLinks />

      <section style={{ paddingTop: 0 }}>
        <div className="wrap">
          <div className="sec-head"><h2>Kundli matching, in plain words</h2></div>
          <div className="guide-list">{GUIDES.map((g) => <Link key={g.href} href={g.href}><strong>{g.title}</strong><span>{g.sub}</span></Link>)}</div>
        </div>
      </section>

      <section style={{ background: "#fff" }}>
        <div className="wrap narrow">
          <div className="sec-head"><h2>Questions</h2></div>
          <Faq items={FAQ} />
          <p style={{ marginTop: 20 }}><Link href="/faq">All questions</Link></p>
        </div>
      </section>
      <Cta title="Apni kahaani khud likho" sub="Jaipur is open. Other cities: Founding Members hear first, by SMS, the day their city opens." label="Join the list" />
    </>
  );
}
