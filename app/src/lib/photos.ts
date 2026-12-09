// Stock photos (Pexels, free licence), used as mood images only: never as a member, never with a name, quote or
// "they met on Likha". Served from our own server (/img/<id>, cached for a year), so a slow Pexels never leaves a gap.
// Every id here was looked at before use. To swap one, change its id here; /img only serves ids listed in this file.
export const PHOTOS = {
  laugh:  { id: 4307925, alt: "A young couple laughing together on a sofa" },
  chai:   { id: 4307800, alt: "A couple talking over cups of tea" },
  talk:   { id: 4307726, alt: "A couple chatting at home on a weekend" },
  her:    { id: 4307697, alt: "A young woman in Indian clothes smiling at her phone" },
  him:    { id: 4307663, alt: "A young man smiling while messaging on his phone" },
  lake:   { id: 8483801, alt: "A couple relaxing by a lake under a tree in Rajasthan" },
  jaipur: { id: 39018564, alt: "Jal Mahal on Man Sagar Lake, Jaipur, in the morning" },
} as const;
export type PhotoKey = keyof typeof PHOTOS;

/** Our own address for a photo: the server fetches it from Pexels once and keeps it. */
export const photoUrl = (id: number, w: number) => `/img/${id}?w=${w}`;
export const photoSet = (id: number) => [480, 800, 1200].map((w) => `${photoUrl(id, w)} ${w}w`).join(", ");
export const PHOTO_WIDTHS = [480, 800, 1200] as const;

export const pexels = (id: number, w: number) =>
  `https://images.pexels.com/photos/${id}/pexels-photo-${id}.jpeg?auto=compress&cs=tinysrgb&w=${w}`;
export const pexelsSet = (id: number) => [480, 800, 1200].map((w) => `${pexels(id, w)} ${w}w`).join(", ");
