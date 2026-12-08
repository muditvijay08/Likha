"use client";
// Reading result (any paid reading). Waits while it's being written; refunded readings say so.
import Link from "next/link";
import { useParams } from "next/navigation";
import { useEffect, useState } from "react";
import { BackButton } from "@/components/ui";
import { Avatar, useApp } from "@/components/app";
import { api, type Card, type ReadingFull } from "@/lib/api";

const TITLE: Record<string, string> = { why_not: "Why It Didn't Work", who_suits_me: "Who Suits Me", check_anyone: "Check With Anyone", compat_report: "Compatibility report",
  gift: "Your year ahead", next_12_months: "Love forecast", our_stars: "Our Stars", our_alignment: "Our Alignment", imagine_us: "Imagine Us", seven_questions: "Seven Questions" };

export default function ReadingPage() {
  const { id } = useParams<{ id: string }>();
  const { reload } = useApp();
  const [r, setR] = useState<ReadingFull | null | undefined>(undefined);
  const [better, setBetter] = useState<Card[]>([]);
  useEffect(() => {
    let stop = false, n = 0;
    const load = async () => {
      const v = await api().readingView(id).catch(() => null);
      if (stop) return; setR(v);
      if ((v?.status === "generating" || v?.status === "pending_consent") && ++n < 60) setTimeout(load, 2500);
      if (v?.status === "refunded") reload().catch(() => {});
      if (v?.kind === "why_not" && v.status === "ready") api().discover(0).then((c) => setBetter(c.slice(0, 3))).catch(() => {});
    };
    load();
    return () => { stop = true; };
  }, [id, reload]);

  if (r === undefined) return <div className="app-body pad"><div className="skel" style={{ height: 400 }} /></div>;
  if (!r) return <div className="app-body pad"><BackButton href="/readings" /><div className="empty card"><strong>Reading not found</strong></div></div>;
  return (
    <div className="app-body pad" style={{ gap: 14 }}>
      <div className="titlebar"><BackButton href="/readings" /><h1>{TITLE[r.kind] ?? "Your reading"}</h1></div>
      {r.status === "generating" || r.status === "pending_consent" ? (
        <div className="card stack" style={{ alignItems: "center", textAlign: "center", gap: 10, padding: 24, borderRadius: 12 }}>
          <span className="spinner" aria-hidden="true" />
          <strong>{r.status === "pending_consent" ? (r.kind === "seven_questions" ? `Waiting for both of you to finish Seven Questions` : r.match_id ? `Waiting for ${r.name ?? "them"} to say yes` : `Waiting for ${r.name ?? "them"} to join and agree`) : r.kind === "imagine_us" ? "Painting your pictures" : "Writing your reading"}</strong>
          <span className="sub">{r.status === "pending_consent" ? (r.match_id && r.kind !== "seven_questions" ? "You're only charged if they say yes." : "The full reading unlocks for both of you then.") : "Usually under a minute. We'll notify you if you leave."}</span>
        </div>
      ) : r.status === "refunded" || r.status === "failed" ? (
        <div className="card stack" style={{ gap: 8, borderRadius: 12 }}><strong>We couldn&apos;t write this one</strong><span className="sub">Your {r.credits_charged} credits are back in your wallet.</span></div>
      ) : r.status === "declined" ? (
        <div className="card stack" style={{ gap: 8, borderRadius: 12 }}><strong>{r.name ?? "They"} said no to this reading</strong><span className="sub">Nothing was charged.</span></div>
      ) : r.content && <>
        {r.mine === false && <div className="note"><span>Shared with you by {r.name ?? "your match"}. You weren&apos;t charged.</span></div>}
        <h2 className="serif" style={{ margin: 0, fontSize: 24, fontWeight: 600, lineHeight: 1.2 }}>{r.content.title}</h2>
        {r.content.images?.map((src, i) => (
          <figure key={i} style={{ margin: 0 }} className="stack">
            <img src={src} alt={`Imagined picture ${i + 1}`} style={{ width: "100%", borderRadius: 12, display: "block" }} />
            <figcaption className="small" style={{ textAlign: "center", marginTop: 4 }}>Imagined, not a real photo</figcaption>
          </figure>
        ))}
        {r.content.summary && <p className="sub" style={{ color: "#3A3632", fontSize: 15 }}>{r.content.summary}</p>}
        {r.content.sections.map((s, i) => (
          <section key={s.heading} className="stack" style={{ padding: "14px 16px", borderRadius: 12, gap: 6, fontSize: 14, lineHeight: 1.55,
            background: ["#FFEDDE", "#FFF8EF", "var(--rose-soft)", "var(--green-soft)"][i % 4] }}>
            <strong style={{ fontSize: 15 }}>{i + 1} · {s.heading}</strong><span>{s.body}</span></section>
        ))}
        {r.content.try_this && <div className="note"><span><strong>Try this:</strong> {r.content.try_this}</span></div>}
        {r.kind === "seven_questions" && r.match_id && <Link className="btn ghost" href={`/seven/${r.match_id}`}>See both your answers</Link>}
        {r.match_id && r.kind !== "seven_questions" && <Link className="btn ghost" href={`/universe/${r.match_id}`}>Back to Our Universe</Link>}
        {better.length > 0 && (
          <section className="stack" style={{ gap: 8 }}>
            <strong style={{ fontSize: 14 }}>{r.content.sections.length + 1} · People in your feed who suit you better</strong>
            {better.map((c) => <Link key={c.id} href={`/profile/${c.id}`} className="rowlink"><Avatar name={c.first_name} photo={c.photos[0]} size={44} />
              <span className="t"><strong>{c.first_name}{c.age ? `, ${c.age}` : ""}</strong><span>Jodi Score {c.jodi_score}/100 · {c.gunas} Gunas</span></span></Link>)}
          </section>
        )}
        <span className="small">Guidance, not a verdict. Astrology shows tendencies, never fate.</span>
      </>}
    </div>
  );
}
