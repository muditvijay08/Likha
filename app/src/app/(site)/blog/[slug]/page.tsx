import type { Metadata } from "next";
import Link from "next/link";
import { notFound } from "next/navigation";
import { Crumbs, Cta, JsonLd } from "@/components/site/chrome";
import { PhotoBand } from "@/components/site/photo-band";
import { POSTS, post } from "@/lib/blog";
import { COMPANY } from "@/lib/about";
import { SITE_URL } from "@/lib/site";

export const dynamicParams = false;
export function generateStaticParams() { return POSTS.map((p) => ({ slug: p.slug })); }

export async function generateMetadata({ params }: { params: Promise<{ slug: string }> }): Promise<Metadata> {
  const p = post((await params).slug);
  if (!p) return {};
  return { title: `${p.title} · Likha`, description: p.description, alternates: { canonical: `/blog/${p.slug}` },
    openGraph: { type: "article", title: p.title, description: p.description, publishedTime: p.date } };
}

export default async function BlogPost({ params }: { params: Promise<{ slug: string }> }) {
  const p = post((await params).slug);
  if (!p) notFound();
  return (
    <>
      <JsonLd data={{ "@context": "https://schema.org", "@type": "Article", headline: p.title, description: p.description, datePublished: p.date,
        author: { "@type": "Organization", name: COMPANY.brand }, publisher: { "@type": "Organization", name: COMPANY.brand, url: SITE_URL },
        mainEntityOfPage: `${SITE_URL}/blog/${p.slug}` }} />
      <section><div className="wrap narrow">
        <Crumbs items={[["Likha", "/"], ["Journal", "/blog"], [p.title]]} />
        <h1>{p.title}</h1>
        <p className="small" style={{ marginTop: 10 }}>{new Date(p.date).toLocaleDateString("en-IN", { day: "numeric", month: "long", year: "numeric" })} · {p.read} read</p>
      </div></section>
      {p.photo && <PhotoBand photos={[p.photo]} />}
      <section className="tight"><div className="wrap narrow prose">
        {p.body.map((b, i) => b.h ? <h2 key={i}>{b.h}</h2> : b.list ? <ul key={i}>{b.list.map((l) => <li key={l}>{l}</li>)}</ul> : <p key={i}>{b.p}</p>)}
        <p style={{ marginTop: 32 }}><Link href="/blog">More from the journal</Link></p>
      </div></section>
      <Cta />
    </>
  );
}
