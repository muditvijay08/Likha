"use client";
// A stock mood photo (lib/photos.ts), served from our own server; if that fails, straight from Pexels. If neither loads, it disappears and the warm background behind it shows instead.
// A photo that failed before the page became interactive is caught on mount (onError would have been missed).
import { useEffect, useRef, useState } from "react";
import { PHOTOS, pexels, pexelsSet, photoSet, photoUrl, type PhotoKey } from "@/lib/photos";

export function StockPhoto({ name, sizes = "(max-width: 900px) 100vw, 33vw", style, eager = false }:
  { name: PhotoKey; sizes?: string; style?: React.CSSProperties; eager?: boolean }) {
  const [gone, setGone] = useState(false);
  const [direct, setDirect] = useState(false);   // our /img route failed: try Pexels itself once
  const ref = useRef<HTMLImageElement | null>(null);
  const fail = () => (direct ? setGone(true) : setDirect(true));
  useEffect(() => { const i = ref.current; if (i && i.complete && i.naturalWidth === 0) setDirect(true); }, []);
  const p = PHOTOS[name];
  if (gone) return null;
  return (
    <img ref={ref} src={direct ? pexels(p.id, 800) : photoUrl(p.id, 800)} srcSet={direct ? pexelsSet(p.id) : photoSet(p.id)} sizes={sizes} alt={p.alt} loading={eager ? "eager" : "lazy"} decoding="async"
      onError={fail}
      style={{ display: "block", width: "100%", height: "100%", objectFit: "cover", color: "transparent", ...style }} />
  );
}
