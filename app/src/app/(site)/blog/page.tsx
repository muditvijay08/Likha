// Likha journal: plain-language guides to kundli matching and dating in India.
import type { Metadata } from "next";
import Link from "next/link";
import { Crumbs } from "@/components/site/chrome";
import { POSTS } from "@/lib/blog";

export const metadata: Metadata = {
  title: "Likha journal · Kundli matching and dating, explained",
  description: "Plain-language guides: what your Guna score means, Manglik dosha without the fear, and first-date safety in India.",
  alternates: { canonical: "/blog" },
};

export default function Blog() {
  return (
    <>
      <section><div className="wrap narrow">
        <Crumbs items={[["Likha", "/"], ["Journal"]]} />
        <h1>Likha journal</h1>
        <p className="lead" style={{ marginTop: 12 }}>Kundli matching and modern dating, explained calmly.</p>
      </div></section>
      <section className="tight"><div className="wrap narrow stack" style={{ gap: 16 }}>
        {POSTS.map((p) => (
          <Link key={p.slug} href={`/blog/${p.slug}`} className="feature" style={{ textDecoration: "none", color: "inherit" }}>
            <span className="small">{new Date(p.date).toLocaleDateString("en-IN", { day: "numeric", month: "long", year: "numeric" })} · {p.read} read</span>
            <h2 style={{ margin: 0, fontSize: 24 }}>{p.title}</h2>
            <p>{p.description}</p>
          </Link>
        ))}
      </div></section>
    </>
  );
}
