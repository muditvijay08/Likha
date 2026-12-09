// Stock photos served from likha.in: fetched from Pexels once, then kept by the server (Next's data cache) and by
// browsers for a year. Only ids listed in lib/photos.ts are served, at three fixed widths, so this can't be used as an
// open proxy.
import { PHOTOS, PHOTO_WIDTHS, pexels } from "@/lib/photos";

const ALLOWED = new Set<number>(Object.values(PHOTOS).map((p) => p.id));

export async function GET(req: Request, { params }: { params: Promise<{ id: string }> }) {
  const id = Number((await params).id);
  const asked = Number(new URL(req.url).searchParams.get("w") ?? 800);
  const w = PHOTO_WIDTHS.find((x) => x >= asked) ?? 1200;
  if (!ALLOWED.has(id)) return new Response("Not found", { status: 404 });
  try {
    const r = await fetch(pexels(id, w), { next: { revalidate: 60 * 60 * 24 * 30 }, signal: AbortSignal.timeout(15_000) });
    if (!r.ok) return new Response("Photo unavailable", { status: 502 });
    return new Response(await r.arrayBuffer(), {
      headers: { "content-type": r.headers.get("content-type") ?? "image/jpeg", "cache-control": "public, max-age=31536000, immutable" },
    });
  } catch {
    return new Response("Photo unavailable", { status: 504 });
  }
}
