// Manglik in three states: Manglik, Manglik cancelled (with the classical reason), Not Manglik.
// The engine writes kundli_summary.manglik_reason as "Mars in house 7 from Lagna, cancelled: Jupiter with or aspecting Mars";
// cards and the family page get manglik_note ("cancelled: ..." or the reason). Either form works here.
// Shown, never a filter (rule 3).
export interface ManglikText { label: string; detail: string | null }

export function manglikText(manglik: boolean | null | undefined, note?: string | null, timeApprox?: boolean): ManglikText {
  if (manglik === null || manglik === undefined) return { label: "–", detail: null };
  const approx = timeApprox ? "The birth time is approximate, so this could change with the exact time." : null;
  const join = (...xs: (string | null)[]) => xs.filter(Boolean).join(" ") || null;
  const cancelled = note && note.includes("cancelled: ") ? note.split("cancelled: ")[1] : null;
  if (manglik) return { label: "Manglik", detail: join(note ? `${note.replace(/, cancelled: .*$/, "")}.` : null, approx) };
  if (cancelled) return { label: "Manglik, cancelled", detail: join(`Mars sits in a Manglik house, but ${cancelled} cancels it.`, approx) };
  return { label: "Not Manglik", detail: approx };
}

/** One line for cards: "Manglik", "Manglik, cancelled" or "Not Manglik". */
export const manglikLabel = (manglik: boolean | null | undefined, note?: string | null) => manglikText(manglik, note).label;

export const MANGLIK_TIP = "Manglik: a Mars placement some families check. We check from the Lagna, apply the classical cancellations, and show it. We never filter by it.";
