-- 49: final check (Dec 2026). The private schema is already closed to visitors and members (no USAGE), so this is
-- belt and braces: RLS on every remaining private table (owners and the service role are unaffected), and a fixed
-- search_path on the one helper the database linter flagged.
alter table private.api_key_values    enable row level security;
alter table private.birth_details     enable row level security;
alter table private.cupid_kyc         enable row level security;
alter table private.kundli_charts     enable row level security;
alter table private.kundli_jobs       enable row level security;
alter table private.safety_alerts     enable row level security;
alter table private.waitlist_attempts enable row level security;
alter table private.waitlist_city_sms enable row level security;
alter table private.waitlist_phones   enable row level security;
alter function private.payment_rank(public.payment_status_t) set search_path = '';

select private.lockdown();
