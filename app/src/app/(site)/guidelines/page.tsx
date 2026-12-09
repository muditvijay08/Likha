// Community guidelines: what's welcome on Likha and what gets an account warned, suspended or banned. Linked from Report.
import type { Metadata } from "next";
import Link from "next/link";
import { Crumbs } from "@/components/site/chrome";

export const metadata: Metadata = {
  title: "Community guidelines · Be real, kind and safe on Likha",
  description: "Be real, be kind, be safe. What's welcome on Likha, what isn't, and what happens when someone breaks the rules.",
  alternates: { canonical: "/guidelines" },
};

const RULES: [string, string][] = [
  ["Be real", "Use your own name, your own photos and your real birth details. One account per person. No fake profiles, no pretending to be someone else, no accounts for other people."],
  ["18 and over only", "Likha is for adults. Anyone under 18 is removed, and the details they entered are deleted."],
  ["Be kind", "No harassment, threats, insults or pressure. A no, or no reply, is an answer. Don't keep messaging someone who has stopped replying."],
  ["Respect consent", "No sexual messages, photos or requests unless both of you have clearly agreed, and never anything explicit in photos or your profile. Never share someone's photos or messages without their permission."],
  ["No hate, no caste", "No hate or discrimination based on religion, caste, community, gender, sexuality, disability, skin colour or where someone is from. Likha never asks about caste; don't ask others."],
  ["No money, no selling", "Never ask a match for money, gifts, UPI payments or investments, and never send any. No selling, promotions, links to other apps or recruiting."],
  ["Keep personal details for later", "Don't post phone numbers, addresses or social handles on your profile. Share contact details only when you're ready, and never someone else's."],
  ["Meet safely", "First meetings in a busy public place, with your own way home. Use Share my date. Never pressure anyone to meet somewhere private."],
  ["Nothing illegal", "No drugs, weapons, violence, or anything illegal in India, on the app or on a date arranged through it."],
];

export default function Guidelines() {
  return (
    <>
      <section><div className="wrap narrow">
        <Crumbs items={[["Likha", "/"], ["Community guidelines"]]} />
        <h1>Community guidelines</h1>
        <p className="lead" style={{ marginTop: 12 }}>Likha works when everyone feels safe to be themselves. These rules apply on your profile, in chats, in Saathi and on dates you plan through the app.</p>
      </div></section>
      <section className="tight"><div className="wrap narrow">
        <dl className="about-facts">{RULES.map(([t, d]) => <div key={t}><dt>{t}</dt><dd>{d}</dd></div>)}</dl>
        <div className="prose" style={{ marginTop: 32 }}>
          <h2>If someone breaks the rules</h2>
          <p>Report them from their profile or your chat with them. Reports are private: the person is never told who reported them. The safety team reviews every report, and the most serious ones (threats, anyone who may be under 18, someone who didn&apos;t check in after a date) first.</p>
          <p>Depending on what happened, we may warn the person, hide their profile while we check, suspend them for a period, or ban them. A banned person can&apos;t sign up again with the same number. Where the law requires it, we work with the police.</p>
          <h2>If you think we got it wrong</h2>
          <p>If your account was limited, you can appeal from the notice in the app. A different team member reviews it. You can also write to our Grievance Officer: see <Link href="/contact">Contact</Link>.</p>
          <p>These guidelines are part of our <Link href="/legal/terms">Terms</Link>. We may update them; the latest version is always on this page.</p>
        </div>
      </div></section>
    </>
  );
}
