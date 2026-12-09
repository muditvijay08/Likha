// Likha journal: plain-language guides. Same rules as every Likha page: tendencies not fate, no guarantees, no fear,
// no health or death predictions, no paid remedies, nothing about caste. Facts match the kundli engine (kundli/).
import type { PhotoKey } from "@/lib/photos";

export interface Post {
  slug: string; title: string; description: string; date: string; read: string; photo?: PhotoKey;
  body: { h?: string; p?: string; list?: string[] }[];
}

export const POSTS: Post[] = [
  {
    slug: "what-your-guna-score-means",
    title: "What your Guna score really means (and what it doesn't)",
    description: "18 out of 36, 27 out of 36: how Guna Milan is counted, what each of the 8 kootas looks at, and how to read the number without stress.",
    date: "2026-12-09", read: "6 min", photo: "talk",
    body: [
      { p: "Guna Milan, also called Ashtakoota, is the traditional way Indian families compare two kundlis. It adds up points from 8 comparisons (kootas) to a total out of 36. On Likha you see this number on every profile before you like someone." },
      { h: "Where the 36 points come from" },
      { list: [
        "Nadi (8 points): energy and temperament match, traditionally the most weighted.",
        "Bhakoot (7): how the two Moon signs sit with each other.",
        "Gana (6): temperament: easy-going, balanced or intense.",
        "Graha Maitri (5): friendship between the lords of the two Moon signs.",
        "Yoni (4): instinct and comfort with each other.",
        "Tara (3): how the two birth stars (nakshatras) count from each other.",
        "Vashya (2): who naturally leans towards whom.",
        "Varna (1): outlook on work and duty, from the two Moon signs. Nothing to do with caste.",
      ] },
      { p: "Graha Maitri and Bhakoot (12 points) come from your Moon signs. Tara, Yoni, Gana and Nadi (21 points) come from your nakshatras. Varna and Vashya (3 points) are the smaller kootas. That's why two people with the same Moon signs can still score very differently." },
      { h: "How to read the number" },
      { p: "Traditionally, 18 or more out of 36 is seen as a workable match, and higher is seen as easier. But the total hides detail. A 20 with a cancelled dosha can sit better than a 24 with an uncancelled one, which is why Likha shows each koota and whether a dosha is classically cancelled." },
      { h: "Doshas and cancellations" },
      { p: "A Nadi or Bhakoot dosha means that koota scored zero. Classical texts list conditions that cancel them, for example both Moon signs having the same lord. Likha applies those rules and tells you plainly when a dosha is present and when it is cancelled. A dosha is something to understand, never a reason for panic." },
      { h: "What the score can't tell you" },
      { p: "Guna Milan describes tendencies between two charts. It can't promise a good relationship, and it says nothing about kindness, values or how two people talk through a bad day. That's why Likha also shows Match Intelligence: what you both actually shared about life, food, family and plans." },
      { p: "Use the number as a good place to start a conversation, not the end of one." },
    ],
  },
  {
    slug: "manglik-dosha-explained",
    title: "Manglik dosha, explained calmly",
    description: "What being Manglik means, how it's checked, the classical cancellations, and why Likha shows it but never filters by it.",
    date: "2026-12-09", read: "5 min", photo: "chai",
    body: [
      { p: "Few words cause as much worry in Indian matchmaking as \"Manglik\". Here's what it actually means, without the fear." },
      { h: "What it is" },
      { p: "A person is called Manglik when Mars (Mangal) sits in certain houses of their birth chart: the 1st, 2nd, 4th, 7th, 8th or 12th, counted from the Lagna. Some traditions also count from the Moon or Venus. Likha counts from the Lagna, the most common practice." },
      { h: "Why the birth time matters" },
      { p: "The Lagna changes roughly every two hours, so the houses depend on an accurate birth time. If a birth time is approximate, Likha says so next to the Manglik result, because a different time could change it." },
      { h: "Classical cancellations" },
      { p: "Traditional texts list many conditions that cancel the effect, for example Mars in its own sign or exalted, or Jupiter with or aspecting Mars. Likha applies these rules and shows three clear states: Manglik, Manglik but cancelled (with the reason), or not Manglik." },
      { p: "Many families also consider two Manglik partners a natural match. Likha's Jodi Score gives its full Manglik points when both people are Manglik or both are not, after cancellations." },
      { h: "Why we never filter by it" },
      { p: "Hiding people because of one placement in their chart shuts out good matches over something most astrologers treat as one factor among many. So on Likha Manglik status is always shown, and you decide what it means to you. It is never used to hide anyone." },
      { p: "If it matters to your family, talk about it openly once you've matched. Many couples find it's a smaller conversation than they expected." },
    ],
  },
  {
    slug: "first-date-safety-checklist",
    title: "A first-date safety checklist for India",
    description: "Simple habits that make a first meeting from a dating app safer: where to meet, who to tell, how to get home, and what Likha does for you.",
    date: "2026-12-09", read: "4 min", photo: "lake",
    body: [
      { p: "Most first dates are simply a nice evening. A few habits make sure yours stays that way, whoever you're meeting." },
      { h: "Before the date" },
      { list: [
        "Chat in the app first. Likha holds back phone numbers and links in the first few messages for everyone's safety.",
        "Look at their profile badge: a verified badge means their selfie was checked.",
        "Pick a busy public place: a café, a mall food court, a well-known restaurant. Not their home, a hotel or a lonely spot.",
        "Plan your own way there and back, and keep your phone charged.",
      ] },
      { h: "Tell someone" },
      { p: "Share the plan with a friend or family member: who, where and when. Likha's Share my date does this for you, then checks in with you after the date. If you don't answer, your trusted contact gets a text." },
      { h: "During the date" },
      { list: [
        "Stay in public, and keep your drink with you.",
        "You can leave at any time, for any reason. You don't owe anyone an explanation.",
        "If something feels wrong, trust that feeling.",
      ] },
      { h: "If you need help" },
      { p: "Call 112 for an emergency anywhere in India. The Women Helpline 181 is free and open 24 hours. In the Likha app, SOS calls 112 and sends your trusted contacts a live-location link. You can report or block anyone from their profile or chat, and the safety team reviews every report." },
      { p: "None of this is about expecting the worst. It's about meeting with a clear head, so you can enjoy getting to know someone." },
    ],
  },
];

export const post = (slug: string) => POSTS.find((p) => p.slug === slug);
