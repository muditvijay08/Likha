// Pricing: read live from the same price list the app uses (cached for an hour), so this page is never out of date.
import type { Metadata } from "next";
import Link from "next/link";
import { Crumbs, Cta } from "@/components/site/chrome";
import { publicPrices, rupees } from "@/lib/public-data";

export const revalidate = 3600;
export const metadata: Metadata = {
  title: "Pricing · Likha is free to date",
  description: "Making your kundli, liking, matching and chatting on Likha are free. See the prices of credit packs, plans and optional extras.",
  alternates: { canonical: "/pricing" },
};

const FREE = ["Your kundli: Lagna, Moon sign, nakshatra, Manglik status and dasha", "Guna Milan and Jodi Score on every profile",
  "Liking, matching and chatting", "Seeing who liked you", "Share my date, check-ins and SOS", "Daily chats with Saathi, your virtual companion"];

export default async function Pricing() {
  const p = await publicPrices();
  return (
    <>
      <section><div className="wrap narrow">
        <Crumbs items={[["Likha", "/"], ["Pricing"]]} />
        <h1>Dating on Likha is free</h1>
        <p className="lead" style={{ marginTop: 12 }}>Extras are optional. Prices are in Indian rupees and include GST. You always see the price in the app before you pay.</p>
      </div></section>
      <section className="tight"><div className="wrap narrow">
        <h2>Free for everyone</h2>
        <ul className="prose" style={{ fontSize: 17 }}>{FREE.map((f) => <li key={f}>{f}</li>)}</ul>
        {p ? <>
          <h2 style={{ marginTop: 36 }}>Credit packs</h2>
          <table className="price-table"><thead><tr><th scope="col">Pack</th><th scope="col">Credits</th><th scope="col">Price</th></tr></thead>
            <tbody>{p.packs.map((x) => <tr key={x.id}><td>{x.label}</td><td>{x.credits}{x.bonus_pct ? ` (includes ${x.bonus_pct}% bonus)` : ""}</td><td>{rupees(x.price_paise)}</td></tr>)}</tbody></table>
          <h2 style={{ marginTop: 36 }}>What credits buy</h2>
          <table className="price-table"><thead><tr><th scope="col">Extra</th><th scope="col">Credits</th></tr></thead>
            <tbody>{p.items.map((x) => <tr key={x.key}><td>{x.label}</td><td>{x.credits}</td></tr>)}</tbody></table>
          <h2 style={{ marginTop: 36 }}>Plans</h2>
          <table className="price-table"><thead><tr><th scope="col">Plan</th><th scope="col">Price</th></tr></thead>
            <tbody>{p.plans.map((x) => <tr key={x.key}><td>{x.label}{x.trial_note ? <span className="small"> · {x.trial_note}</span> : null}</td><td>{rupees(x.price_paise)} / {x.interval === "year" ? "year" : "month"}</td></tr>)}</tbody></table>
          <p className="small" style={{ marginTop: 12 }}>New members get free credits while setting up their profile. Some members get lower credit prices through activity tiers; the app shows your price. Purchased credits never expire; bonus credits expire after 90 days. See the <Link href="/legal/refunds">refund policy</Link>.</p>
        </> : <p style={{ marginTop: 28 }}>Credit packs, plans and the price of each extra are shown in the app (You, then Wallet) before you pay anything.</p>}
      </div></section>
      <Cta title="Start free" sub="Make your kundli and see who matches you. No card needed." />
    </>
  );
}
