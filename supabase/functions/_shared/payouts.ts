// RazorpayX payout replies, read carefully (part 42): anything we can't be sure about is "unknown", never "failed".
export type Outcome = { kind: "paid"; id: string; utr: string | null } | { kind: "pending"; id: string | null }
  | { kind: "failed"; id: string | null; reason: string } | { kind: "reversed"; id: string | null; reason: string } | { kind: "unknown"; reason: string };

/** What a RazorpayX payout entity says. */
export function fromEntity(e: { id?: string; status?: string; utr?: string | null; failure_reason?: string | null; status_details?: { description?: string } }): Outcome {
  const id = e.id ?? null;
  switch (e.status) {
    case "processed": return { kind: "paid", id: id!, utr: e.utr ?? null };
    case "reversed": return { kind: "reversed", id, reason: e.failure_reason ?? e.status_details?.description ?? "reversed" };
    case "failed": case "rejected": case "cancelled": return { kind: "failed", id, reason: e.failure_reason ?? e.status_details?.description ?? e.status };
    default: return { kind: "pending", id };                       // queued, pending, processing, scheduled
  }
}

/** Read a reply carefully: anything we can't be sure about is "unknown", never "failed". */
export async function readReply(res: Response): Promise<Outcome> {
  const text = await res.text();
  let j: any = null;
  try { j = JSON.parse(text); } catch { /* not JSON */ }
  if (res.ok && j?.id) return fromEntity(j);
  if (res.status >= 400 && res.status < 500 && j?.error?.code) return { kind: "failed", id: null, reason: j.error.description ?? j.error.code };
  return { kind: "unknown", reason: `razorpayx ${res.status}${j?.error?.description ? `: ${j.error.description}` : ""}` };
}
