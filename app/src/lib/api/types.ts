import type { Life } from "../match-intel";
// The one interface every screen uses. Two implementations: Supabase (real) and Demo (in the browser).
export type Gender = "woman" | "man" | "other";
export type MaritalStatus = "never_married" | "divorced" | "separated" | "widowed";
export type MarriageTimeline = "within_1y" | "1_2y" | "not_sure";
export type Goal = "dating" | "matchmaking";

export interface City { id: string; slug: string; name: string; status: "live" | "waitlist" | "locked" }

export interface OnboardingState {
  has_profile: boolean;
  first_name?: string;
  gender?: Gender;
  status?: string;
  step?: number;
  pct?: number;
  selfie_status?: "not_started" | "pending" | "passed" | "manual_review" | "failed";
  goal?: Goal | null;
  city?: City | null;
  has_birth?: boolean;
  photos?: number;
  prompts?: number;
  has_prefs?: boolean;
  kundli_ready?: boolean;
  consents?: string[];
}

export interface PublicSettings {
  onboarding_step_credits: Partial<Record<Gender, number[]>>;
  welcome_bonus: { woman: number; man: number; other?: number; expiry_days: number };
  grievance_officer?: { name: string; email: string; phone: string; ack_hours: number; resolve_days: number };
  company?: { legal_name: string; gstin: string; cin: string; address: string };
  /** Browser-safe keys set in Admin > Keys (Maps browser key, Razorpay key id in use). */
  public_keys?: { google_maps_browser_key?: string; razorpay_key_id?: string; onesignal_app_id?: string; turnstile_site_key?: string };
  /** Admin > Settings > General. When maintenance is on the app shows maintenance_message instead of screens. */
  app?: { maintenance?: boolean; maintenance_message?: string; support_email?: string; min_app_version?: string; otp_whatsapp?: boolean };
  // Admin > Onboarding and Matching
  max_age_filter?: number;
  gender_options?: Gender[];
  gender_theme?: Partial<Record<Gender, string>>;
  photos?: { min: number; max: number };
  prompts?: { required: number; max_length: number; interests_min: number; interests_max: number };
  saathi?: { max_session_minutes?: number };
  /** Admin > Verification: auto (let in, no check yet), manual (the team looks) or api */
  verification_modes?: { selfie: "auto" | "manual" | "api"; photos: "auto" | "manual" | "api" };
}

/** A required document (Terms, birth details…) republished in Admin that this member hasn't agreed to yet. */
export interface DataExport { id: string; status: "open" | "in_progress" | "resolved" | string; requested_at: string; ready_at: string | null;
  path: string | null; expires_at: string | null; url?: string | null }
export interface ConsentItem { key: string; version: string; granted_at: string; withdrawn_at: string | null; required: boolean }
export interface ConsentNeeded { key: string; version: string; title: string; body: string }
export interface Announcement { id: string; text: string; link: string | null }

export interface Place {
  name: string;          // "Jaipur"
  state?: string;        // "Rajasthan"
  country: string;       // "IN"
  label: string;         // "Jaipur, Rajasthan, India"
  place_id?: string;
  lat: number;
  lng: number;
}

export interface Basics {
  first_name: string;
  show_me: Gender[];
  height_cm: number | null;
  mother_tongue: string;
  education: string;
  profession: string;
  languages?: string[];
  college?: string;
  company?: string;
  hometown?: string;
}

export interface Lifestyle {
  diet: string | null; drinking: string | null; smoking: string | null;
  workout: string | null; kids: string | null; relocate: string | null;
  religion: string | null; show_religion: boolean;
}

export interface Birth { date: string; time: string; place: Place; tz: string; offsetMinutes: number; approx?: boolean }

export interface Photo { id: string; position: number; url: string; status: "pending" | "approved" | "rejected" }

export interface Prefs { age_min: number; age_max: number; distance: "same_city" | "any_city"; diets: string[] }

export interface Interest { id: number; slug: string; label: string }

export interface Refresh { pct: number; bonus_granted: boolean; balance: number }

export interface ChartPlanet { planet: string; sign: number; sign_name: string; house: number; retro: boolean; nakshatra: string }
export interface MyChart {
  summary: { lagna: string; moon_sign: string; nakshatra: string; pada: number; manglik: boolean; manglik_reason: string | null;
             current_dasha: string | null; borderline: boolean };
  planets: ChartPlanet[];
  dasha: { maha: string; antar: string; antar_end: string } | null;
  mahadashas?: { lord: string; start: string; end: string }[];
  /** Demo mode only: the chart is one example birth, not the member's own. Screens say so. */
  sample_birth?: { date: string; time: string; place: string };
  /** Worked out from an approximate birth time (part of the day). The member can set the exact time once. */
  time_approx?: boolean;
}

export interface CityQueue {
  city: string; slug: string; status: string; threshold: number; members: number; position: number;
  invite_code: string | null; live_cities: string[]; next_cities: string[];
}

export type SelfieResult = { status: "passed" | "pending" | "manual_review" | "failed"; message?: string; /** let in without a check (Admin > Verification) */ auto?: boolean };

// ---------------------------------------------------------------- member app (Home, Discover, Likes, Matches)
export type Tier = "none" | "tara" | "graha" | "surya";
export interface Card {
  id: string; first_name: string; age: number | null; profession: string | null; goal: Goal | null; tier: Tier; city: string | null;
  verified: boolean; diet: string | null; gunas: number | null; jodi_score: number | null; summary: string | null;
  moon_sign: string | null; nakshatra: string | null; manglik: boolean | null;
  /** part 45: null = not Manglik; "cancelled: ..." or where Mars sits. time_approx: birth time not exact. Older databases send neither. */
  manglik_note?: string | null; time_approx?: boolean;
  photos: string[];                                   // signed URLs, approved photos only
  prompt: { label: string; answer: string } | null; interests: string[]; liked_me: boolean;
  /** what Match Intelligence compares: only answers the member shared on their profile */
  life?: Partial<Life> | null;
  is_sample?: boolean;                                // demo mode only: a labelled sample profile, never a real person
}
export interface Dosha { present: boolean; cancelled: boolean; reason: string | null }
export interface ProfileFull extends Card {
  height_cm: number | null; education: string | null; company: string | null; languages: string[]; drinking: string | null;
  smoking: string | null; kids: string | null; religion: string | null; voice_url: string | null;
  lagna: string | null; pada: number | null; borderline: boolean | null;
  prompts: { label: string; answer: string }[];
  kootas: Record<string, number> | null;
  doshas: { nadi?: Dosha; bhakoot?: Dosha; gana?: Dosha; manglik_match?: boolean } | null;
  i_liked: boolean; match_id: string | null;
  time_approx?: boolean; hometown?: string | null; relocate?: string | null; marital_status?: MaritalStatus | null; marriage_timeline?: MarriageTimeline | null;
}
export interface LikeCard extends Card { liked_at: string; kind: "like" | "cosmic_like"; note: string | null; new: boolean }
export interface MatchRow {
  match_id: string; matched_at: string; other_id: string; first_name: string; age: number | null; photo: string | null;
  jodi_score: number | null; gunas: number | null; last_body: string | null; last_kind: string | null; last_from_me: boolean | null;
  last_at: string | null; unread: number; couple: boolean;
}
export interface TimeWindow { label: string; time: string }
export interface Kick {
  date: string; unlocked: boolean; streak: number;
  teaser: { vibe: number; date_score: number; love_weather: string; line: string; lucky_window: string | null; rahu_kaal?: string };
  content: { fix: string[]; time_windows: TimeWindow[]; first_date_answer: string; tara?: string; today_moon?: string } | null;
}
export interface HomeCity { name: string; lat: number; lng: number; timezone: string; status: string }
export interface HomeData {
  first_name: string; gender: Gender; tier: Tier; status: string; pct: number; city: HomeCity | null; balance: number;
  kick: Kick | null; kick_pass: boolean; kick_price: number; streak: number; likes_count: number; top: Card[];
  feature: { key: string; title: string; body: string; link: string; reward: number; day: number } | null; unread: number;
  /** Unread Activity notices (the Home bell). */
  notices?: number;
}
export interface Pulse { city: string; matches_last_hour: number; top_score: number | null; minutes_ago: number }
/** Live popups: real activity only. City counts are null under 3; views and new_high_match are about the member. */
export interface Live { city: string | null; pulse: Pulse | null; online_now: number | null; joined_today: number | null; views_today: number; new_high_match: boolean }
export interface Filters {
  age_min: number; age_max: number; distance: "same_city" | "any_city"; diets: string[]; goals: Goal[]; languages: string[];
  height_min_cm: number | null; height_max_cm: number | null; active_this_week: boolean; has_voice_intro: boolean;
}
export interface LikeResult { matched: boolean; match_id?: string; already_liked?: boolean }
export interface Reading {
  id: string; status: "pending_consent" | "generating" | "ready" | "failed" | "refunded" | "declined";
  content: { title: string; summary: string; sections: { heading: string; body: string }[]; try_this: string;
             images?: string[]; imagined?: boolean; scene?: string } | null;
}
export type Prices = Record<string, number>;

// ---------------------------------------------------------------- chat, Guru Ji, Saathi
export interface Msg { id: string; mine: boolean; kind: "text" | "voice" | "image" | "system"; body: string | null; media_url: string | null;
  held: boolean; read_at: string | null; created_at: string; client_id?: string | null }
export interface ChatEvents { message(m: Msg): void; read?(ids: string[], at: string): void; resync?(): void }
export interface ChatData {
  match_id: string; open: boolean; jodi_score: number | null; gunas: number | null;
  /** The other member chose "I message first" and hasn't written yet. */
  they_go_first?: boolean;
  /** Photos and voice notes open once both have sent 3 messages. */
  media_ok?: boolean;
  other: { id: string; first_name: string; age: number | null; photo: string | null; is_sample?: boolean }; messages: Msg[];
}
export interface GuruState { allowed: number; used: number; left: number; pack_questions: number; other_name: string; waiting: boolean;
  messages: { id: number; from: "me" | "them" | "guru"; body: string; created_at: string }[] }
export type SaathiChar = "chandni" | "dhruv";
export interface SaathiState {
  available: boolean; setup: boolean; character: SaathiChar; styles: string[]; left: number; free_per_day: number; topup_messages: number;
  paused: boolean; pause_match: { match_id: string; first_name: string } | null; top_today: number;
  mode?: SaathiMode; romance?: Romance; romance_ack?: boolean; tone?: SaathiTone; language?: "english" | "hinglish" | "hindi"; memory_on?: boolean; memory_count?: number;
  history: { role: "user" | "assistant"; body: string; created_at?: string }[];
}
// ---------------------------------------------------------------- wallet, payments, store
export interface TierRule { key: Tier; label: string; discount: number; min_conversations: number; min_streak_days: number }
export interface TierInfo { tier: Tier; label: string; discount: number; paused_until: string | null; conversations: number; streak: number;
  qualifies_for: Tier; next: TierRule | null; tiers: TierRule[] }
export interface Pack { id: string; label: string; price_paise: number; credits: number; bonus_pct: number }
export interface Plan { key: string; label: string; price_paise: number; interval: "month" | "year"; trial_note: string | null; active_until: string | null }
export interface Wallet { balance: number; expiring: { credits: number; on: string } | null; packs: Pack[]; plans: Plan[]; tier: TierInfo;
  activity: { delta: number; kind: string; reason: string; at: string }[] }
export type UpiApp = "gpay" | "phonepe" | "paytm" | "other";
export interface PaymentStatus { status: "created" | "authorized" | "captured" | "failed" | "refunded" | "partially_refunded"; credited: boolean;
  item_type: "pack" | "subscription"; item_key: string; amount_paise: number; payment_ref: string | null; invoice_no: string | null; credits: number | null; balance: number }
export interface ReadingFull extends Reading { kind: string; created_at: string; credits_charged: number; helpful: boolean | null; name: string | null;
  suits: { nakshatras: number[]; moon_signs: number[]; best_score: number } | null; mine?: boolean; match_id?: string | null }
export interface ReadingItem { id: string; kind: string; status: Reading["status"]; created_at: string; name: string | null }
export interface CrushCheck { id: string; name: string; relation: string; token: string; joined: boolean; expires_at: string; reading_id: string; status: string }
export interface GiftItem { id: string; name: string; kind: string; note: string | null; token: string; deliver_on: string; opened: boolean; expires_at: string }
export interface MaasiPick extends Card { pick_id: string; note: string; response: "interested" | "not_for_me" | null; week_of: string }
export interface MaasiState { until: string | null; price_paise: number; picks: MaasiPick[] }

// ---------------------------------------------------------------- account, settings, safety, inbox, help
export interface MyProfile {
  id: string; first_name: string; gender: Gender; age: number | null; city: string | null; height_cm: number | null; mother_tongue: string | null;
  languages: string[]; education: string | null; profession: string | null; company: string | null; college: string | null; hometown: string | null;
  diet: string | null; drinking: string | null; smoking: string | null; workout: string | null; kids: string | null; relocate: string | null;
  religion: string | null; show_religion: boolean; goal: Goal | null; bio: string | null; voice_intro_path: string | null;
  marital_status?: MaritalStatus | null; marriage_timeline?: MarriageTimeline | null;
  family_setup?: string | null; career_plan?: string | null; comm_style?: string | null; conflict_style?: string | null;
  weekend_style?: string | null; money_style?: string | null; life_values?: string[];
  status: string; selfie_status: string; selfie_auto?: boolean; profile_complete_pct: number; tier: Tier;
  incognito: boolean; i_message_first: boolean; hide_company: boolean; read_receipts: boolean; show_online: boolean; paused: boolean;
  language_pref: "en" | "hinglish" | "hi";
  photos: Photo[]; prompts: { key: string; label: string; answer: string }[]; interests: number[];
  birth: { date: string; time: string; place: string } | null; balance: number; streak: number; matches: number; bonus_waiting: number | null;
}
export type ProfilePatch = Partial<Pick<MyProfile, "first_name" | "height_cm" | "mother_tongue" | "languages" | "education" | "profession" | "company" | "college" |
  "hometown" | "diet" | "drinking" | "smoking" | "workout" | "kids" | "relocate" | "religion" | "show_religion" | "goal" | "bio" | "incognito" | "marital_status" | "marriage_timeline" |
  "family_setup" | "career_plan" | "comm_style" | "conflict_style" | "weekend_style" | "money_style" | "life_values" |
  "i_message_first" | "hide_company" | "read_receipts" | "show_online" | "paused" | "language_pref">>;
export interface NotifPrefs { kick_time: string; new_likes: boolean; matches: boolean; golden_hours: boolean; offers: boolean; quiet_start: string; quiet_end: string }
export interface TrustedContact { id: string; name: string; phone: string; relation: string | null }
export type ReportReason = "fake_profile" | "harassment" | "inappropriate_photos" | "scam" | "under_18" | "unsafe_meeting" | "other";
export interface DateShare { id: string; place: string; starts_at: string; checkin_at: string; status: string; match_id: string | null; with: string | null;
  contacts: TrustedContact[]; alert_after_minutes: number;
  /** Part 41: the SMS to trusted contacts went out / is still being sent (retried for about an hour). */
  contacts_texted?: boolean; contacts_pending?: boolean }
export interface Notice { id: number; type: string; title: string; body: string; data: { link?: string; discount?: number }; read: boolean; created_at: string; group: "likes" | "readings" | "account" }
export interface History {
  plans: { id: string; key: string; label: string; price_paise: number; interval: string; status: string; until: string }[];
  ledger: { at: string; reason: string; delta: number; kind: string; balance: number }[];
  invoices: { id: string; invoice_no: string; amount_paise: number; gst_paise: number; item: string; at: string }[];
}
export interface Invoice { invoice_no: string; date: string; amount_paise: number; gst_paise: number; taxable_paise: number; method: string | null; payment_ref: string | null;
  item: string; sac: string | null; company: { legal_name: string; gstin: string; cin: string; address: string }; customer: { name: string; phone: string | null } }
export interface Ticket { id: string; subject: string; status: string; created_at: string; messages: { from: "me" | "team"; body: string; at: string }[] }
export interface AccountState { status: string; selfie_status: string; paused: boolean; tier_paused_until: string | null;
  action: { id: string; action: string; reason: string; until: string | null; at: string; appealed: boolean; appeal_status: string | null; can_appeal: boolean } | null }
export interface Toolkit { reward: number; items: { key: string; title: string; body: string; link: string; tried: boolean }[] }

export interface SaathiReply { reply: string | null; left?: number; topup?: boolean; crisis?: boolean; message?: string;
  /** a memory the companion suggests keeping; stored only if the member taps Save */ remember?: string | null }
export type SaathiMode = "companion" | "advisor" | "fun" | "coach";
export type Romance = "off" | "warm" | "flirty" | "romantic";
export interface SaathiTone { caring: number; playful: number; expressive: number; detail: "short" | "detailed" }
export interface SaathiPrefs { character?: SaathiChar; mode?: SaathiMode; romance?: Romance; romance_ack?: boolean; tone?: SaathiTone;
  language?: "english" | "hinglish" | "hindi"; memory_on?: boolean; memory_ack?: boolean }
export interface SaathiMemory { id: number; body: string; source: "approved" | "added"; created_at: string }

// ---------------------------------------------------------------- batch 5: couples and growth
export type CoupleKind = "our_stars" | "our_alignment" | "imagine_us" | "seven_questions";
export interface Universe { match_id: string; other_id: string; other_name: string; tier: string | null; couple_plus: boolean; always_allowed: boolean;
  prices: Record<CoupleKind | "guru_20", number>; readings: Partial<Record<CoupleKind, { id: string; status: Reading["status"]; mine: boolean }>> }
export interface ConsentReq { id: string; kind: CoupleKind; from_id: string; from_name: string; scene: string | null; created_at: string }
export interface SevenState { other_name: string; mine: Record<string, string>; theirs_count: number; theirs: Record<string, string>;
  reading: { id: string; status: Reading["status"] } | null; price: number }
export interface CoupleState { match_id: string; matched_at: string; other_name: string; me_name: string; confirmed_me: boolean; confirmed_other: boolean;
  started_at: string | null; plus: boolean; plus_until: string | null; plus_price_paise: number; year_price_paise: number; jodi_score: number | null; gunas: number | null }
export interface StoryEvent { id: string; kind: string; title: string; body: string | null; photo_path: string | null; photo?: string | null; at: string; mine: boolean }
export interface Story { days: number; dates: number; jodi_score: number | null; matched_at: string; events: StoryEvent[] }
export interface DueCheckin { match_id: string; day_mark: 30 | 90 | 180; other_name: string; matched_at: string; jodi_score: number | null }
export interface BoostState { price: number; list_price: number; boost: { id: string; starts_at: string; ends_at: string; live: boolean; views: number } | null }
export interface TravelCity { id: string; name: string; status: string; people: number; top_score: number | null }
export interface TravelState { price: number; trip: { id: string; city: string; from: string; to: string } | null }
export interface Invites { code: string | null; reward: number; friend_reward: number; max_per_month: number; earned: number;
  invites: { first_name: string | null; status: string; selfie: string | null; at: string }[] }
export interface CupidLink { id: string; code: string; label: string; target: string; url: string; active: boolean; clicks: number; joined: number }
export interface CupidState { is_cupid: boolean; enabled?: boolean; signup_paise?: number; first_paid_paise?: number; status?: string;
  rates?: { signup_paise: number; first_paid_paise: number; hold_days: number; min_payout_paise: number }; links?: CupidLink[];
  people?: { joined: number; verified: number; paid: number }; recent?: { initial: string; status: string; at: string }[];
  money?: { on_hold_paise: number; withdrawable_paise: number; paid_paise: number; tds_this_fy_paise: number }; kyc?: string | null;
  payouts?: { id: string; gross: number; tds: number; net: number; status: string; requested_at: string; paid_at: string | null }[];
  /** Rewards come as credits unless the Cupid switches to cash (needs verified KYC; cash after the 30-day hold). */
  reward_mode?: "credits" | "cash"; credits_earned?: number }
// Connect > Meet: a date invitation inside a match. The other person's reflection is never shown, only both_again.
export type DatePhase = "proposed" | "declined" | "cancelled" | "upcoming" | "now" | "past";
export interface DatePlan { id: string; idea: string; place: string; starts_at: string; status: "proposed" | "accepted" | "declined" | "cancelled";
  note: string | null; mine: boolean; phase: DatePhase; my_checkin: boolean | null; my_reflection: "yes" | "maybe" | "no" | null; both_again: boolean }
/** Connect: upcoming dates and open invitations across all my matches. */
export interface DateItem { id: string; match_id: string; other_name: string; idea: string; place: string; starts_at: string;
  status: "proposed" | "accepted"; mine: boolean; waiting_for_me: boolean }
export interface DateInvite { idea: string; place: string; starts_at: string; public_place: boolean; note?: string }
// Connect > Understand: four private questions; theirs is revealed only once I've answered too.
export interface IntentAnswers { looking_for: "marriage" | "serious" | "getting_to_know"; timeline: "within_1y" | "1_2y" | "not_sure";
  family: "soon" | "in_a_few_months" | "when_serious"; exclusive: "now" | "soon" | "not_yet" }
export interface IntentState { mine: IntentAnswers | null; they_answered: boolean; theirs: IntentAnswers | null; other_name: string }
// Events: members post, the team approves each one. Members see counts, never who is going.
export type EventCategory = "music" | "food" | "fitness" | "culture" | "festival" | "workshop" | "social" | "spiritual" | "outdoors" | "other";
export interface EventCard { id: string; title: string; category: EventCategory; starts_at: string; ends_at: string; venue_name: string; venue_area: string;
  city: string; price_inr: number; capacity: number | null; singles_only: boolean; status: "pending" | "approved" | "rejected" | "cancelled";
  host: { first_name: string; verified: boolean }; host_is_me: boolean; going: number; interested: number; my_rsvp: "going" | "interested" | null;
  matches_going: number; strong_going: number; description?: string; status_reason?: string | null }
export interface EventDraft { title: string; category: EventCategory; description: string; starts_at: string; ends_at: string; venue_name: string;
  venue_area: string; price_inr: number; capacity: number | null; singles_only: boolean; public_venue: boolean }
export interface CrushLanding { name: string; open: boolean }
export interface GiftLanding { name: string; from: string; note: string | null; kind: string; deliver_on: string; open: boolean }

export interface Api {
  /** Real backend only: start Home and prices early, used once by the next home()/prices(). */
  prefetchHome?(): void;
  readonly demo: boolean;
  sendOtp(phoneE164: string, channel: "sms" | "whatsapp"): Promise<void>;
  verifyOtp(phoneE164: string, code: string): Promise<void>;
  signedIn(): Promise<boolean>;
  signOut(): Promise<void>;
  settings(): Promise<PublicSettings>;
  /** Feature switches from Admin > Settings > Features, for this member's city. Missing key = on. */
  myFeatures(): Promise<Record<string, boolean>>;
  myAnnouncement(): Promise<Announcement | null>;
  consentsNeeded(): Promise<ConsentNeeded[]>;
  acceptConsents(items: { key: string; version: string }[]): Promise<void>;
  state(): Promise<OnboardingState>;
  createProfile(firstName: string, gender: Gender, consents: string[]): Promise<void>;
  saveBasics(b: Basics): Promise<void>;
  setCity(p: Place, tz: string): Promise<City>;
  saveLifestyle(l: Lifestyle): Promise<void>;
  saveBirth(b: Birth): Promise<void>;
  photos(): Promise<Photo[]>;
  uploadPhoto(file: Blob, position: number): Promise<Photo>;
  removePhoto(id: string): Promise<void>;
  /** image: one JPEG frame as a data URL, sent only when a person or the check service will look at it */
  startSelfie(image?: string): Promise<SelfieResult>;
  interests(): Promise<Interest[]>;
  saveVibe(prompts: { key: string; answer: string }[], interestIds: number[]): Promise<void>;
  uploadVoice(audio: Blob): Promise<void>;
  saveGoal(g: Goal, life?: { marital_status: MaritalStatus | null; marriage_timeline: MarriageTimeline | null }): Promise<void>;
  savePrefs(p: Prefs): Promise<void>;
  setStep(step: number): Promise<void>;
  refresh(): Promise<Refresh>;
  cityQueue(): Promise<CityQueue | null>;
  myChart(): Promise<MyChart | null>;
  setExactBirthTime(time: string, offsetMinutes?: number): Promise<void>;
  savePushToken(token: string): Promise<void>;
  releasePushToken(token: string): Promise<void>;

  // member app
  home(): Promise<HomeData>;
  prices(): Promise<Prices>;
  unlockKick(): Promise<Kick>;
  discover(offset?: number): Promise<Card[]>;
  discoverCount(anyCity?: boolean): Promise<number>;
  pulse(): Promise<Pulse | null>;
  live(): Promise<Live | null>;
  profile(id: string): Promise<ProfileFull>;
  like(id: string, kind?: "like" | "cosmic_like", note?: string): Promise<LikeResult>;
  pass(id: string): Promise<void>;
  likesMe(): Promise<LikeCard[]>;
  markLikesSeen(): Promise<void>;
  matches(): Promise<MatchRow[]>;
  filters(): Promise<Filters>;
  saveFilters(f: Filters): Promise<void>;
  compatReport(otherId: string): Promise<Reading>;           // buys it the first time (idempotent), then returns it
  reading(kind: string, otherId?: string): Promise<Reading | null>;
  goldenUnlocked(matchId: string): Promise<boolean>;
  unlockGolden(matchId: string): Promise<void>;

  chat(matchId: string): Promise<ChatData>;
  /** clientId: the line's own id, sent again on a retry so the server never stores the message twice. */
  sendMessage(matchId: string, body: string, clientId?: string): Promise<Msg>;
  sendVoice(matchId: string, audio: Blob): Promise<Msg>;
  markRead(matchId: string): Promise<void>;
  /** Keeps the member in Discover while they use the app (throttled on the server to once per 5 minutes). */
  touchActive(): Promise<void>;
  /** Live updates for one chat. Returns a function that stops listening. */
  /** Messages before a time (the chat opens with the latest 100). */
  chatEarlier(matchId: string, before: string): Promise<Msg[]>;
  /** Live chat: new messages from the other person, "Seen" on mine, and a resync after the connection comes back. */
  onMessages(matchId: string, h: ChatEvents): () => void;
  openers(matchId: string): Promise<string[]>;
  guru(matchId: string): Promise<GuruState>;
  askGuru(matchId: string, question: string): Promise<GuruState>;
  buyGuru(matchId: string): Promise<GuruState>;
  saathi(): Promise<SaathiState>;
  saathiSetup(c: SaathiChar, styles: string[]): Promise<void>;
  saathiSend(c: SaathiChar, text: string): Promise<SaathiReply>;
  saathiTopup(): Promise<number>;
  saathiPrefs(p: SaathiPrefs): Promise<void>;
  saathiMemories(): Promise<SaathiMemory[]>;
  saathiMemorySave(body: string, id?: number | null, source?: "approved" | "added"): Promise<void>;
  saathiMemoryDelete(id?: number | null): Promise<void>;
  saathiClearChat(): Promise<void>;

  wallet(): Promise<Wallet>;
  /** Opens payment (Razorpay Checkout, UPI first) and resolves with the order id once the member has paid or left. */
  pay(type: "pack" | "subscription", key: string, upi: UpiApp, email?: string): Promise<{ order_id: string; paid: boolean }>;
  paymentStatus(orderId: string): Promise<PaymentStatus | null>;
  startReading(kind: "who_suits_me" | "why_not", subject?: Record<string, unknown>): Promise<string>;
  readingView(id: string): Promise<ReadingFull | null>;
  myReadings(): Promise<ReadingItem[]>;
  setSuitsSort(on: boolean): Promise<void>;
  buyCheckPack(): Promise<number>;
  createCrushCheck(name: string, phone: string, relation: string, dob: string | null, confirm?: boolean): Promise<{ token: string; reading_id: string; prepaid: boolean }>;
  /** Download my data (part 44): a file built in the background, kept 7 days. */
  requestMyData(): Promise<string>;
  myDataExport(): Promise<DataExport | null>;
  myConsents(): Promise<ConsentItem[]>;
  withdrawConsent(key: string): Promise<void>;
  myCrushChecks(): Promise<{ prepaid: number; checks: CrushCheck[] }>;
  sendGift(name: string, phone: string, kind: string, note: string, deliverOn: string): Promise<string>;
  myGifts(): Promise<GiftItem[]>;
  maasi(): Promise<MaasiState>;
  answerMaasi(pickId: string, interested: boolean): Promise<LikeResult>;

  myProfile(): Promise<MyProfile>;
  saveProfile(p: ProfilePatch): Promise<void>;
  notifPrefs(): Promise<NotifPrefs>;
  saveNotifPrefs(p: NotifPrefs): Promise<void>;
  trustedContacts(): Promise<TrustedContact[]>;
  addTrustedContact(name: string, phone: string, relation: string): Promise<TrustedContact>;
  removeTrustedContact(id: string): Promise<void>;
  blocks(): Promise<{ id: string; first_name: string; since: string }[]>;
  unblock(id: string): Promise<void>;
  block(userId: string): Promise<void>;
  unmatch(matchId: string): Promise<void>;
  report(userId: string, reason: ReportReason, details: string, alsoBlock: boolean): Promise<void>;
  /** Deleting needs a fresh OTP: first send it, then confirm with the code. */
  sendDeleteOtp(): Promise<void>;
  deleteAccount(code: string, reason: string): Promise<{ credits_lost: number }>;
  shareDate(matchId: string | null, place: string, startsAt: Date, checkinAt: Date, contactIds: string[]): Promise<string>;
  dateShare(id: string): Promise<DateShare | null>;
  checkin(id: string, answer: "ok" | "later" | "help"): Promise<DateShare>;
  sosStart(matchId: string | null, lat: number | null, lng: number | null, flag: boolean): Promise<{ id: string; token: string; share_until: string }>;
  sosUpdate(id: string, lat: number, lng: number): Promise<void>;
  sosStop(id: string): Promise<void>;
  // Family view: a read-only page for family, by WhatsApp link. A match's page needs their yes first.
  familyShares(): Promise<FamilyShares>;
  familyShareCreate(matchId?: string): Promise<{ id: string; token: string | null; status: FamilyShareStatus; expires_at: string }>;
  familyShareAnswer(id: string, yes: boolean): Promise<void>;
  familyShareRevoke(id: string): Promise<void>;
  familyView(token: string): Promise<FamilyPage | null>;
  sosView(token: string): Promise<{ first_name: string; lat: number | null; lng: number | null; updated_at: string; share_until: string } | null>;
  notices(): Promise<Notice[]>;
  markAllRead(): Promise<void>;
  history(): Promise<History>;
  invoice(paymentId: string): Promise<Invoice | null>;
  openTicket(subject: string, body: string): Promise<string>;
  tickets(): Promise<Ticket[]>;
  replyTicket(id: string, body: string): Promise<void>;
  fileGrievance(category: string, description: string, file?: Blob | null): Promise<{ ticket_no: string; resolve_due_at: string }>;
  accountState(): Promise<AccountState>;
  appeal(actionId: string, text: string): Promise<void>;
  toolkit(): Promise<Toolkit>;
  tried(feature: string): Promise<boolean>;
  // couples and growth
  universe(matchId: string): Promise<Universe>;
  startCoupleReading(matchId: string, kind: "our_stars" | "our_alignment" | "imagine_us", scene?: string): Promise<{ id: string; status: Reading["status"] }>;
  consentRequests(): Promise<ConsentReq[]>;
  decideConsent(id: string, allow: boolean, always: boolean): Promise<void>;
  seven(matchId: string): Promise<SevenState>;
  startSeven(matchId: string): Promise<string>;
  answerSeven(matchId: string, q: number, answer: string): Promise<number>;
  couple(matchId: string): Promise<CoupleState>;
  confirmCouple(matchId: string): Promise<boolean>;
  endCouple(matchId: string): Promise<void>;
  story(matchId: string): Promise<Story>;
  addMoment(matchId: string, title: string, body: string, at: Date, photo?: Blob | null): Promise<void>;
  dueCheckins(): Promise<DueCheckin[]>;
  answerCheckin(matchId: string, day: number, answer: string): Promise<void>;
  boost(): Promise<BoostState>;
  activateBoost(minutes: number, start: Date | null): Promise<BoostState>;
  noteView(userId: string): Promise<void>;
  travelCity(p: Place, tz: string): Promise<TravelCity>;
  travel(): Promise<TravelState>;
  startTravel(cityId: string, from: string, to: string): Promise<void>;
  endTravel(id: string): Promise<void>;
  invites(): Promise<Invites>;
  redeemInvite(code: string): Promise<boolean>;
  attachCupid(code: string, clickId: number | null): Promise<boolean>;
  cupid(): Promise<CupidState>;
  becomeCupid(): Promise<CupidState>;
  createCupidLink(code: string, label: string, target: string): Promise<void>;
  submitCupidKyc(legalName: string, pan: string, upi: string, resident: boolean): Promise<void>;
  requestPayout(): Promise<void>;
  cupidRewardMode(mode: "credits" | "cash"): Promise<void>;
  // Connect: dates and the intent check
  matchDates(matchId: string): Promise<DatePlan[]>;
  myDates(): Promise<DateItem[]>;
  dateInvite(matchId: string, d: DateInvite): Promise<string>;
  dateAnswer(dateId: string, yes: boolean): Promise<void>;
  dateCancel(dateId: string): Promise<void>;
  dateCheckin(dateId: string, ok: boolean): Promise<{ ok: boolean; sos: boolean }>;
  dateReflect(dateId: string, again: "yes" | "maybe" | "no", note?: string): Promise<{ both_again: boolean }>;
  intent(matchId: string): Promise<IntentState>;
  intentSave(matchId: string, a: IntentAnswers): Promise<IntentState>;
  // Events
  events(category?: EventCategory | null): Promise<EventCard[]>;
  event(id: string): Promise<EventCard | null>;
  eventCreate(d: EventDraft): Promise<string>;
  eventRsvp(id: string, status: "going" | "interested" | null): Promise<EventCard>;
  eventCancel(id: string, reason?: string): Promise<void>;
  myEvents(): Promise<{ hosting: EventCard[]; going: EventCard[] }>;
  eventReport(id: string, reason: string): Promise<void>;
  crushLanding(token: string): Promise<CrushLanding | null>;
  giftLanding(token: string): Promise<GiftLanding | null>;
  claimCrush(token: string): Promise<string>;
  openGift(token: string): Promise<string>;
  // Public website (no sign-in)
  cityCounters(): Promise<CityCounter[]>;
  /** Through the waitlist Edge Function (Turnstile + per-IP limit). Throws with a message for the form. */
  joinWaitlist(input: WaitlistJoin): Promise<WaitlistResult>;
}

/** members is null until a city passes the public counter minimum (Admin: 100). sample = demo numbers. */
export interface CityCounter { slug: string; name: string; status: "live" | "waitlist"; members: number | null; unlock_threshold: number; sample?: boolean }
export interface WaitlistJoin { first_name: string; phone: string; city: string; gender: Gender; consent: boolean; invite?: string | null; token?: string | null }
export interface WaitlistResult { existing?: boolean; position?: number; invite_code?: string; city?: string; city_live?: boolean; unlock_threshold?: number; jump_per_invite?: number }

// Family view
export type FamilyShareStatus = "waiting" | "active" | "declined" | "revoked" | "expired";
export interface FamilyShares {
  mine: { id: string; about: string | null; status: FamilyShareStatus; token: string | null; expires_at: string; views: number }[];
  requests: { id: string; from: string; created_at: string }[];
  /** Live family pages about me that a match made; I can stop any of them. */
  about_me?: { id: string; by: string; expires_at: string; views: number }[];
}
export interface FamilyPage {
  kind: "me" | "match"; shared_by: string; expires_at: string;
  person: { first_name: string; age: number | null; city: string | null; profession: string | null; education: string | null; goal: Goal | null;
    marital_status: MaritalStatus | null; marriage_timeline: MarriageTimeline | null; hometown: string | null; diet: string | null; languages: string[];
    height_cm: number | null; verified: boolean; moon_sign: string | null; nakshatra: string | null; manglik: boolean | null; manglik_note?: string | null; time_approx: boolean;
    prompts: { label: string; answer: string }[] };
  match: { gunas: number; jodi_score: number; kootas: Record<string, number>; doshas: ProfileFull["doshas"] } | null;
}
