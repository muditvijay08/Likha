// Member-facing error text. Kept apart from the Supabase client so it can be unit-tested.
export const FRIENDLY: [string, string][] = [
  ["insufficient_credits", "Not enough credits. Top up your wallet to continue."],
  ["daily_like_limit", "That's all your likes for today. New ones arrive at midnight."],
  ["profile not available", "This profile isn't available any more."],
  ["kick_not_ready", "Today's Kick is still being written. Check back in a little while."],
  ["account not active", "Finish your profile to start liking people."],
  ["chat_closed", "This chat has ended."],
  ["she_messages_first", "They chose to send the first message. You can reply once they say hi."],
  ["media_after_chat", "Photos and voice notes open once you've both sent 3 messages."],
  ["verify_first", "Your selfie is being checked. Likes unlock once you're verified."],
  ["otp_needed", "Please confirm with the code we just sent."],
  ["pick a trusted contact", "Add someone you trust first."],
  ["appeal window closed", "The 30 days to appeal this decision have passed."],
  ["daily_limit", "That's the most for today. Try again tomorrow."],
  ["kundli_not_ready", "Your kundli is still being made. Try again in a minute."],
  ["delivery date is in the past", "Pick today or a later date."],
  ["guru_busy", "Guru Ji is still answering the last question."],
  ["guru_no_questions", "No questions left for you two. Get 20 more to keep asking."],
  ["both main photos must be approved first", "Both of your main photos need to be approved first."],
  ["boost_active", "You already have a Boost running or booked."],
  ["schedule within the next 24 hours", "Pick a time within the next 24 hours."],
  ["give the moment a title", "Give the moment a title."],
  ["kyc_needed", "Add your PAN and UPI details first. We check them within 2 working days."],
  ["below_minimum", "You can withdraw once you have ₹500 approved."],
  ["cash_payouts_india_only", "Cash payouts are for people living in India."],
  ["link_limit", "That's the most links you can have."],
  ["code not allowed", "Pick a different link name."],
  ["cupid_off", "Be a Cupid isn't open right now."],
  ["this link was sent to a different number", "This link was sent to a different number. Sign in with the number it was sent to."],
  ["this gift was sent to a different number", "This gift was sent to a different number. Sign in with the number it was sent to."],
  ["link expired or already used", "This link has expired or was already used."],
  ["gift expired or already opened", "This gift has expired or was already opened."],
  ["not yet: opens on", "This gift opens on the date they picked. Come back then."],
  ["invalid invite code", "That invite code didn't work."],
];

/** What a member reads when something fails: a known code's friendly line, else the server's own sentence without its
 *  code prefix, else a plain "try again". Database internals (table names, constraint text, JWT errors) never show. */
export function friendlyError(message: string, what: string): string {
  const f = FRIENDLY.find(([code]) => message.includes(code));
  if (f) return f[1];
  if (/failed to fetch|networkerror|load failed|network request failed/i.test(message)) return "No connection right now. Check your internet and try again.";
  const sentence = message.replace(/^[a-z][a-z0-9_]*:\s*/, "").trim();
  const technical = /violates|constraint|relation |column |function |permission denied|syntax|PGRST|JWT|duplicate key|null value|invalid input|uuid|schema|policy|\bsql\b|undefined|exception/i;
  if (sentence && sentence.length < 160 && !technical.test(sentence) && /\s/.test(sentence)) return sentence[0].toUpperCase() + sentence.slice(1).replace(/([^.!?])$/, "$1.");
  return `${what} didn't work just now. Please try again in a moment.`;
}
