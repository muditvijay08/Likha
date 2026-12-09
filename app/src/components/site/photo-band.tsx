// A wide mood photo (or two side by side) with the stock credit. Models from Pexels, never shown as members.
import { StockPhoto } from "@/components/stock-photo";
import type { PhotoKey } from "@/lib/photos";

export function PhotoBand({ photos, credit = "Photo: Pexels. Models, not Likha members." }: { photos: PhotoKey[]; credit?: string }) {
  return (
    <section className="tight photo-band-wrap"><div className="wrap narrow">
      <div className={`photo-band n${photos.length}`}>
        {photos.map((p) => <figure key={p}><StockPhoto name={p} sizes={photos.length > 1 ? "(max-width: 760px) 100vw, 380px" : "(max-width: 800px) 100vw, 760px"} /></figure>)}
      </div>
      <p className="credit">{credit}</p>
    </div></section>
  );
}
