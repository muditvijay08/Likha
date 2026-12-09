// Contact: how to reach Likha, the company details and the Grievance Officer (India's IT Rules ask for these to be easy to find).
// Company and Grievance Officer come live from Admin > Settings; anything still unset says so instead of showing a placeholder.
import type { Metadata } from "next";
import Link from "next/link";
import { Crumbs, JsonLd } from "@/components/site/chrome";
import { COMPANY } from "@/lib/about";
import { publicContact, real } from "@/lib/public-data";
import { SITE_URL } from "@/lib/site";

export const revalidate = 3600;
export const metadata: Metadata = {
  title: "Contact Likha · Support, safety and the Grievance Officer",
  description: "How to reach Likha: help with your account, safety reports, the Grievance Officer under India's IT Rules, press and partnerships.",
  alternates: { canonical: "/contact" },
};

export default async function Contact() {
  const s = await publicContact();
  const c = s?.company ?? {}, g = s?.grievance_officer ?? {};
  const legal = real(c.legal_name) ? c.legal_name : COMPANY.legalName;
  return (
    <>
      <JsonLd data={{ "@context": "https://schema.org", "@type": "ContactPage", url: `${SITE_URL}/contact`, name: "Contact Likha" }} />
      <section><div className="wrap narrow">
        <Crumbs items={[["Likha", "/"], ["Contact"]]} />
        <h1>Contact us</h1>
        <p className="lead" style={{ marginTop: 12 }}>The fastest way to reach us is from the app: You, then Help. Every message gets a ticket number.</p>
      </div></section>
      <section className="tight"><div className="wrap narrow">
        <dl className="about-facts">
          <div><dt>Help with your account</dt><dd>In the app: You, then Help. Or email <a href="mailto:help@likha.in">help@likha.in</a>. We reply within one working day.</dd></div>
          <div><dt>Safety</dt><dd>Report someone from their profile or chat, and the safety team reviews it. In an emergency call 112. Women Helpline: 181 (free, 24x7). <Link href="/safety">How we keep you safe</Link>.</dd></div>
          <div><dt>Grievance Officer</dt><dd>
            {real(g.name) ? g.name : COMPANY.founder} · <a href={`mailto:${real(g.email) ? g.email : "grievance@likha.in"}`}>{real(g.email) ? g.email : "grievance@likha.in"}</a>{real(g.phone) ? <> · {g.phone}</> : null}<br />
            Complaints under the IT Rules, 2021 and India's data protection law are acknowledged within {g.ack_hours ?? 24} hours and resolved within {g.resolve_days ?? 15} days.
            You can also <Link href="/help#grievance">file a grievance online</Link>.</dd></div>
          <div><dt>Press and partnerships</dt><dd><a href="mailto:help@likha.in?subject=Press">help@likha.in</a> (subject: Press) · <Link href="/press">Press kit</Link></dd></div>
          <div><dt>Company</dt><dd>{legal}<br />{real(c.address) ? c.address : `${COMPANY.city}, ${COMPANY.region}, India`}
            {real(c.cin) ? <><br />CIN {c.cin}</> : null}{real(c.gstin) ? <><br />GSTIN {c.gstin}</> : null}</dd></div>
        </dl>
        <p style={{ marginTop: 20 }}><Link href="/legal/terms">Terms</Link> · <Link href="/legal/privacy">Privacy</Link> · <Link href="/guidelines">Community guidelines</Link></p>
      </div></section>
    </>
  );
}
