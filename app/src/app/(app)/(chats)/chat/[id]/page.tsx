"use client";
// M3 Chat: live messages, voice notes, Golden Hour banner, Cupid openers (paid), shortcuts to Plan a date, Intent check, Guru Ji and Golden Hours.
import Link from "next/link";
import { useParams, useRouter, useSearchParams } from "next/navigation";
import { memo, Suspense, useCallback, useEffect, useMemo, useRef, useState } from "react";
import { ErrorNote, useAction, useDialog } from "@/components/ui";
import { Avatar, SampleTag, price, useApp, useTried } from "@/components/app";
import { api, type ChatData, type Msg } from "@/lib/api";
import { clock, goldenHours } from "@/lib/panchang";

// A message on screen: sent ones come from the server; mine start "pending" (shown at once) until the server confirms.
type Line = Msg & { pending?: boolean; failed?: boolean };
const PAGE = 100;                                           // chat_open returns the latest 100

/** Server list + anything of mine still in flight, no duplicates, in time order. */
function merge(server: Msg[], local: Line[]): Line[] {
  const ids = new Set(server.flatMap((m) => m.client_id ? [m.id, m.client_id] : [m.id]));   // a line's id is its client id until the server answers
  const inflight = local.filter((m) => (m.pending || m.failed) && !ids.has(m.id));
  return [...server, ...inflight];
}

const day = (iso: string) => {
  const d = new Date(iso), t = new Date();
  if (d.toDateString() === t.toDateString()) return "Today";
  if (d.toDateString() === new Date(t.getTime() - 864e5).toDateString()) return "Yesterday";
  return d.toLocaleDateString("en-IN", { day: "numeric", month: "short" });
};

function Chat() {
  const { id } = useParams<{ id: string }>();
  const q = useSearchParams();
  const router = useRouter();
  const { home, prices, reload } = useApp();
  const [c, setC] = useState<ChatData | null>(null);
  const [gone, setGone] = useState<string | null>(null);
  const [text, setText] = useState("");
  const [sheet, setSheet] = useState(q.get("opener") === "1");
  const sheetRef = useDialog<HTMLDivElement>(sheet, () => setSheet(false));
  const [openers, setOpeners] = useState<string[] | null>(null);
  const [rec, setRec] = useState<MediaRecorder | null>(null);
  const end = useRef<HTMLDivElement | null>(null);
  const { busy, error, run, setError } = useAction();
  const tried = useTried();

  // the queue sends my messages one after another in the background, so typing never waits for the network
  const queue = useRef<Promise<void>>(Promise.resolve());
  const readTimer = useRef<ReturnType<typeof setTimeout> | null>(null);
  const [older, setOlder] = useState<"more" | "loading" | "none">("none");
  const setLines = useCallback((f: (l: Line[]) => Line[]) => setC((x) => x && ({ ...x, messages: f(x.messages as Line[]) })), []);
  // mark read once a burst of messages settles, and only while the chat is actually on screen
  const markReadSoon = useCallback(() => {
    if (readTimer.current) clearTimeout(readTimer.current);
    readTimer.current = setTimeout(() => { if (document.visibilityState === "visible") api().markRead(id).catch(() => {}); }, 700);
  }, [id]);
  const resync = useCallback(() => {
    api().chat(id).then((x) => { setC((cur) => cur ? { ...x, messages: merge(x.messages, cur.messages as Line[]) } : x); markReadSoon(); }).catch(() => {});
  }, [id, markReadSoon]);

  useEffect(() => {
    api().chat(id).then((x) => {
      setC(x); setOlder(x.messages.length >= PAGE ? "more" : "none");
      api().markRead(id).then(reload).catch(() => {});
    }).catch((e) => setGone(e instanceof Error ? e.message : "Chat not available."));
    const off = api().onMessages(id, {
      message: (m) => { setC((x) => x && ({ ...x, they_go_first: false, messages: (x.messages as Line[]).some((y) => y.id === m.id) ? x.messages : [...x.messages, m] })); markReadSoon(); },
      read: (ids, at) => { const set = new Set(ids); setLines((l) => l.map((x) => set.has(x.id) && !x.read_at ? { ...x, read_at: at } : x)); },
      resync,
    });
    // phones pause the connection in the background: catch up when the chat is looked at again
    const onVisible = () => { if (document.visibilityState === "visible") resync(); };
    document.addEventListener("visibilitychange", onVisible);
    window.addEventListener("online", resync);
    return () => { off(); document.removeEventListener("visibilitychange", onVisible); window.removeEventListener("online", resync);
      if (readTimer.current) clearTimeout(readTimer.current); };
  }, [id, reload, setLines, markReadSoon, resync]);

  // follow the conversation, unless the member has scrolled up to read older messages
  const lastId = c?.messages.at(-1)?.id;
  const lastMine = c?.messages.at(-1)?.mine;
  const firstLoad = useRef(true);
  useEffect(() => {
    if (!lastId) return;
    const nearBottom = window.innerHeight + window.scrollY >= document.documentElement.scrollHeight - 320;
    if (firstLoad.current || nearBottom || lastMine) end.current?.scrollIntoView({ block: "end" });
    firstLoad.current = false;
  }, [lastId, lastMine]);

  const city = home?.city;
  const golden = useMemo(() => city ? goldenHours(city.lat, city.lng, city.timezone, new Date(), 2)[0] : null, [city]);
  const now = Date.now();
  const add = (m: Msg) => setLines((l) => l.some((x) => x.id === m.id) ? l : [...l, m]);

  const deliver = useCallback((tmp: string, body: string) => {
    queue.current = queue.current.then(async () => {
      try {
        const m = await api().sendMessage(id, body, tmp);          // the same id on a retry, so the server never stores it twice
        setLines((l) => l.map((x) => x.id === tmp ? m : x));
      } catch (e) {
        setLines((l) => l.map((x) => x.id === tmp ? { ...x, pending: false, failed: true } : x));
        setError(e instanceof Error ? e.message : "Not sent. Try again.");
      }
    });
  }, [id, setLines, setError]);
  const send = () => {
    const body = text.trim(); if (!body) return;
    setText(""); setError(null);
    const tmp = crypto.randomUUID();
    setLines((l) => [...l, { id: tmp, mine: true, kind: "text", body, media_url: null, held: false, read_at: null, created_at: new Date().toISOString(), pending: true }]);
    deliver(tmp, body);
  };
  const retry = useCallback((m: Line) => {
    if (!m.failed || !m.body) return;
    setLines((l) => l.map((x) => x.id === m.id ? { ...x, failed: false, pending: true } : x));
    deliver(m.id, m.body);
  }, [setLines, deliver]);
  const loadOlder = async () => {
    const first = c?.messages.find((m) => !(m as Line).pending);
    if (!first) return;
    setOlder("loading");
    const h = document.documentElement.scrollHeight;
    try {
      const prev = await api().chatEarlier(id, first.created_at);
      setLines((l) => [...prev.filter((p) => !l.some((x) => x.id === p.id)), ...l]);
      setOlder(prev.length >= PAGE ? "more" : "none");
      requestAnimationFrame(() => window.scrollTo(0, document.documentElement.scrollHeight - h + window.scrollY));   // keep the reading position
    } catch { setOlder("more"); }
  };
  const getOpeners = () => run(async () => { setOpeners(await api().openers(id)); await reload(); tried("cupid_opener", "Cupid openers"); });
  const record = async () => {
    if (rec) { rec.stop(); return; }
    if (!c?.media_ok) { setError("Voice notes open once you've both sent 3 messages."); return; }
    try {
      const stream = await navigator.mediaDevices.getUserMedia({ audio: true });
      const r = new MediaRecorder(stream); const parts: Blob[] = [];
      r.ondataavailable = (e) => parts.push(e.data);
      r.onstop = () => {
        stream.getTracks().forEach((t) => t.stop()); setRec(null);
        const blob = new Blob(parts, { type: r.mimeType || "audio/webm" });
        if (blob.size > 0) run(async () => add(await api().sendVoice(id, blob)));
      };
      r.start(); setRec(r);
      setTimeout(() => { if (r.state === "recording") r.stop(); }, 60000);   // one minute at most
    } catch { setError("Allow the microphone to send a voice note."); }
  };

  if (gone) return <div className="app-body"><div className="empty card"><strong>{gone}</strong><Link className="btn" href="/matches">Back to Chats</Link></div></div>;
  if (!c) return <div className="app-body"><div className="skel" style={{ height: 400 }} /></div>;

  return (
    <div className="app-body flush" style={{ paddingBottom: "var(--navh)", minHeight: "calc(100dvh - 26px)" }}>
      <header className="row" style={{ gap: 10, padding: "16px 16px 12px", borderBottom: "1px solid #EBE6DF", background: "#fff", position: "sticky", top: 0, zIndex: 5 }}>
        <button type="button" aria-label="Back" className="iconbtn tip desk-hide" data-tip="Back to chats" style={{ border: 0, width: 40, height: 40 }} onClick={() => router.push("/matches")}>
          <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" aria-hidden="true"><path d="M15 5l-7 7 7 7" /></svg></button>
        <Link href={`/profile/${c.other.id}`} className="row" style={{ gap: 10, flex: 1, minWidth: 0, color: "var(--ink)", textDecoration: "none" }}>
          <Avatar name={c.other.first_name} photo={c.other.photo} size={40} />
          <span className="stack" style={{ gap: 0 }}><strong style={{ fontSize: 15 }}>{c.other.first_name} <SampleTag on={c.other.is_sample} /></strong>
            <span style={{ fontSize: 12, color: "#1F5E49" }}>{c.jodi_score != null ? `Jodi Score ${c.jodi_score}/100` : "Matched"}</span></span>
        </Link>
        <Link href={`/safety/report?user=${c.other.id}&match=${c.match_id}`} aria-label="More options" className="tip tip-r" data-tip="Unmatch, block or report"
          style={{ width: 40, height: 40, borderRadius: 999, background: "#FFF8EF", color: "var(--ink)", display: "flex", alignItems: "center", justifyContent: "center" }}>
          <svg width="18" height="18" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><circle cx="5" cy="12" r="2" /><circle cx="12" cy="12" r="2" /><circle cx="19" cy="12" r="2" /></svg></Link>
      </header>

      {golden && city && (
        <Link href={`/golden/${c.match_id}`} className="row" style={{ gap: 10, margin: "12px 16px 0", padding: "10px 14px", borderRadius: 14, background: "var(--saffron-soft)", color: "var(--ink)", textDecoration: "none", fontSize: 13 }}>
          <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="#B5590A" strokeWidth="2" aria-hidden="true" style={{ flex: "none" }}><circle cx="12" cy="12" r="9" /><path d="M12 7v5l3 2" /></svg>
          {golden.start.getTime() <= now
            ? <span><strong>Golden Hour now</strong> until {clock(golden.end, city.timezone)}. The stars said now.</span>
            : <span><strong>Next Golden Hour:</strong> {golden.day.toLowerCase() === "tonight" ? "today" : golden.day} at {clock(golden.start, city.timezone)}</span>}
        </Link>
      )}

      <div style={{ flex: 1, display: "flex", flexDirection: "column", gap: 8, padding: "14px 16px", justifyContent: "flex-end" }}>
        {older !== "none" && <button type="button" className="btn sm outline" style={{ alignSelf: "center" }} disabled={older === "loading"} onClick={loadOlder}>
          {older === "loading" ? "Loading…" : "Load earlier messages"}</button>}
        {c.messages.length === 0 && (c.they_go_first
          ? <div className="empty" style={{ padding: 12 }}><strong>{c.other.first_name} sends the first message</strong><span className="sub">They chose to say hi first. You can reply as soon as they do.</span></div>
          : <div className="empty" style={{ padding: 12 }}><strong>Say hi to {c.other.first_name}</strong><span className="sub">A question about their prompts works better than &quot;hey&quot;.</span></div>)}
        <div role="log" aria-label={`Messages with ${c.other.first_name}`} aria-busy={older === "loading"} style={{ display: "flex", flexDirection: "column", gap: 8 }}>
          <Lines lines={c.messages as Line[]} other={c.other.first_name} onRetry={retry} />
        </div>
        <div ref={end} style={{ scrollMarginBottom: 240 }} />
      </div>

      <div style={{ position: "sticky", bottom: "var(--navh)", background: "var(--bg)", zIndex: 4 }}>
        <div className="row" style={{ gap: 8, padding: "10px 32px 10px 16px", overflowX: "auto", scrollbarWidth: "none", borderTop: "1px solid #EBE6DF",
          maskImage: "linear-gradient(to right, #000 calc(100% - 40px), transparent)", WebkitMaskImage: "linear-gradient(to right, #000 calc(100% - 40px), transparent)" }}>
          {[[`/date/${c.match_id}`, "Plan a date", "var(--action)", "var(--ink)"], [`/intent/${c.match_id}`, "Intent check", "#FFF8EF", "var(--ink)"],
            [`/guru/${c.match_id}`, "Ask Guru Ji", "#E4F4EE", "#1F5E49"], [`/universe/${c.match_id}`, "Our Universe", "#FFF8EF", "#3A3632"], [`/story/${c.match_id}`, "Our Story", "#FFEDDE", "#A3164C"],
            [`/golden/${c.match_id}`, "Golden Hours", "#FFEDDE", "#9A3412"], [`/share-date?match=${c.match_id}`, "Share my date", "#fff", "var(--ink)"]].map(([href, label, bg, fg]) => (
            <Link key={label} href={href} style={{ flex: "none", padding: "8px 12px", borderRadius: 999, background: bg, border: bg === "#fff" ? "1px solid var(--line)" : 0, color: fg, fontSize: 12, fontWeight: 700, textDecoration: "none" }}>{label}</Link>
          ))}
        </div>
        <ErrorNote error={error} />
        {c.open && c.they_go_first ? <div className="note" style={{ margin: "0 16px 10px" }}>Waiting for {c.other.first_name} to say hi. They chose to send the first message.</div>
        : c.open ? (
          <form onSubmit={(e) => { e.preventDefault(); send(); }} className="row" style={{ gap: 8, padding: "10px 12px", background: "#fff", borderTop: "1px solid #EBE6DF" }}>
            <button type="button" onClick={() => setSheet(true)} aria-label={`Cupid suggestions, ${price(prices, "cupid_opener", 15)} credits`}
              style={{ height: 44, padding: "0 12px", flex: "none", borderRadius: 999, background: "var(--rose-soft)", border: "1px solid #FFD2BC", color: "var(--rose-ink)", font: "700 12px var(--sans)" }}>Cupid</button>
            <label htmlFor="msg" className="sr">Message</label>
            <input id="msg" value={text} onChange={(e) => setText(e.target.value)} maxLength={2000} placeholder={rec ? "Recording… tap stop to send" : "Type a message"} autoComplete="off"
              style={{ flex: 1, minWidth: 0, height: 44, borderRadius: 999, border: "1px solid var(--line)", background: "var(--bg)", padding: "0 16px", font: "500 14px var(--sans)", color: "var(--ink)" }} />
            {text.trim() ? (
              <button type="submit" aria-label="Send" className="tip tip-r tip-up" data-tip="Send"
                style={{ width: 44, height: 44, flex: "none", borderRadius: 999, background: "var(--saffron)", border: 0, display: "flex", alignItems: "center", justifyContent: "center" }}>
                <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="#111111" strokeWidth="2" aria-hidden="true"><path d="M4 12l16-8-6 16-2-6z" /></svg></button>
            ) : (
              <button type="button" onClick={record} aria-label={rec ? "Stop and send voice note" : "Record voice note"} className="tip tip-r tip-up" data-tip={rec ? "Stop and send" : "Record voice note"}
                style={{ width: 44, height: 44, flex: "none", borderRadius: 999, background: rec ? "var(--rose)" : "var(--saffron)", border: 0, color: rec ? "#fff" : "var(--ink)", display: "flex", alignItems: "center", justifyContent: "center" }}>
                {rec ? <svg width="14" height="14" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><rect x="6" y="6" width="12" height="12" rx="2" /></svg>
                     : <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" aria-hidden="true"><rect x="9" y="3" width="6" height="12" rx="3" /><path d="M5 11a7 7 0 0 0 14 0M12 18v3" /></svg>}</button>
            )}
          </form>
        ) : <div className="note" style={{ margin: "0 16px 10px" }}>This chat has ended. You can still read it.</div>}
      </div>

      {sheet && (
        <div ref={sheetRef} role="dialog" aria-modal="true" aria-labelledby="cupid-openers-title" onClick={() => setSheet(false)}
          style={{ position: "fixed", inset: 0, zIndex: 60, background: "rgba(17,17,17,.4)", display: "flex", alignItems: "flex-end", justifyContent: "center" }}>
          <div onClick={(e) => e.stopPropagation()} style={{ width: "100%", maxWidth: 480, background: "#fff", borderRadius: "24px 24px 0 0", padding: "20px 20px calc(24px + env(safe-area-inset-bottom))", display: "flex", flexDirection: "column", gap: 12 }}>
            <strong id="cupid-openers-title" className="serif" style={{ fontSize: 20 }}>Cupid openers</strong>
            {openers ? <>
              <span className="sub">Tap one to put it in your message box. Edit it so it sounds like you.</span>
              {openers.map((o) => <button key={o} type="button" className="rcard" onClick={() => { setText(o); setSheet(false); }} style={{ fontSize: 14, lineHeight: 1.4 }}>{o}</button>)}
            </> : <>
              <span className="sub">Three first messages written from {c.other.first_name}&apos;s prompts. If they can&apos;t be written, your credits come back.</span>
              <button type="button" className="btn" onClick={getOpeners} disabled={busy}>{busy ? "Writing…" : `Get 3 openers · ${price(prices, "cupid_opener", 15)} credits`}</button>
            </>}
            <ErrorNote error={error} />
            <button type="button" className="btn text" onClick={() => setSheet(false)}>Close</button>
          </div>
        </div>
      )}
    </div>
  );
}

/** The conversation. Memoised so typing in the box doesn't redraw every message. */
const Lines = memo(function Lines({ lines, other, onRetry }: { lines: Line[]; other: string; onRetry(m: Line): void }) {
  const days = useMemo(() => lines.map((m) => day(m.created_at)), [lines]);
  const last = lines.at(-1);
  return <>
    {lines.map((m, i) => (
      <div key={m.id} style={{ display: "contents" }}>
        {(i === 0 || days[i - 1] !== days[i]) &&
          <span style={{ alignSelf: "center", fontSize: 11, color: "var(--muted)", padding: "4px 10px", borderRadius: 999, background: "#FFF8EF" }}>{days[i]}</span>}
        <div style={{ alignSelf: m.mine ? "flex-end" : "flex-start", maxWidth: "75%", padding: "10px 14px", fontSize: 14, lineHeight: 1.4,
          borderRadius: m.mine ? "18px 18px 6px 18px" : "18px 18px 18px 6px", background: m.mine ? "var(--saffron)" : "#fff", border: m.mine ? 0 : "1px solid var(--line)",
          opacity: m.held || m.pending ? 0.6 : 1, outline: m.failed ? "2px solid var(--red)" : undefined }}>
          <span className="sr">{m.mine ? "You" : other} said, {new Date(m.created_at).toLocaleTimeString("en-IN", { hour: "numeric", minute: "2-digit" })}: </span>
          {m.kind === "voice" ? (m.media_url ? <audio controls src={m.media_url} style={{ height: 32, maxWidth: 220 }} aria-label="Voice note" /> : "Voice note") : <span className="msg-body">{m.body}</span>}
        </div>
        {m.failed && <button type="button" onClick={() => onRetry(m)} className="btn text sm" style={{ alignSelf: "flex-end", fontSize: 12, color: "var(--red)", padding: "2px 4px", minHeight: 0 }}>Not sent. Try again</button>}
        {m.held && <span style={{ alignSelf: "flex-end", fontSize: 11, color: "var(--red)" }}>Not delivered: no numbers or links in the first few messages, for everyone&apos;s safety.</span>}
      </div>
    ))}
    {last?.mine && last.pending && <span style={{ alignSelf: "flex-end", fontSize: 11, color: "var(--muted)" }}>Sending…</span>}
    {last?.mine && last.read_at && <span style={{ alignSelf: "flex-end", fontSize: 11, color: "var(--muted)" }}>
      Seen {new Date(last.read_at).toLocaleTimeString("en-IN", { hour: "numeric", minute: "2-digit" })}</span>}
  </>;
});

export default function ChatPage() { return <Suspense><Chat /></Suspense>; }
