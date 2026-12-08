-- 44 Privacy and DPDP fixes from the reviewer panel (Dec 2026).
--  1. Erasure really erases: the login is deleted, so every table that hangs off the profile goes with it (cascade).
--     Only what the law makes us keep stays, without the person's name: payments and GST invoices, Cupid payouts with the
--     PAN for TDS, and safety reports against them (pseudonymised, 3 years, so a banned person can't simply come back).
--     Their files (photos, voice, chat media, stories, selfies, support uploads, exports) are removed by the safety worker.
--  2. Members download their own data from Settings: the worker builds the file, stores it privately for 7 days and the
--     app opens it through a short-lived link. Nothing is "emailed" any more.
--  3. Members see and withdraw their optional consents in Settings; withdrawing marketing also turns offers off.
--  4. Other people's details: Why Not and Check With Anyone take adults only (18+), a first name only, and record the
--     member's confirmation; Check With Anyone names and phone hashes are wiped when the link expires.

-- ------------------------------------------------------------------ 1 erasure
-- one placeholder that kept records point to once a person is erased
insert into auth.users (id) values ('00000000-0000-0000-0000-00000000dead') on conflict (id) do nothing;
insert into public.profiles (id, first_name, gender, status, deleted_at)
values ('00000000-0000-0000-0000-00000000dead', 'Deleted member', 'other', 'deleted', now())
on conflict (id) do nothing;

create table if not exists private.erased_records (
  id          bigint generated always as identity primary key,
  pseudonym   text not null,                 -- the same for every row of one erased person
  phone_hash  text,                          -- only to stop a banned person signing up again
  kind        text not null check (kind in ('report_against','tax_kyc','ban')),
  data        jsonb not null,
  keep_until  timestamptz not null,
  created_at  timestamptz not null default now()
);
create index if not exists erased_records_phone_idx on private.erased_records (phone_hash) where phone_hash is not null;

create table if not exists private.storage_purge (
  id         bigint generated always as identity primary key,
  user_id    uuid not null,
  created_at timestamptz not null default now(),
  done_at    timestamptz,
  attempts   int not null default 0,
  last_error text
);

create or replace function private.erase_core(p_user uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v_pseudo text := 'erased-' || substr(md5(p_user::text || clock_timestamp()::text), 1, 10);
        v_phone text; v_hash text; v_reports int := 0; v_payments int := 0; v_payouts int := 0; v_banned boolean;
        v_tomb uuid := '00000000-0000-0000-0000-00000000dead';
begin
  if p_user = v_tomb then raise exception 'not this one'; end if;
  select phone into v_phone from auth.users where id = p_user;
  v_hash := case when v_phone is not null then private.phone_hash(v_phone) end;
  select status = 'banned' into v_banned from public.profiles where id = p_user;

  -- safety reports against them, without names, for 3 years
  insert into private.erased_records (pseudonym, phone_hash, kind, data, keep_until)
  select v_pseudo, v_hash, 'report_against', jsonb_build_object('reason', r.reason, 'details', r.details, 'status', r.status,
         'resolution', r.resolution, 'created_at', r.created_at, 'resolved_at', r.resolved_at), now() + interval '3 years'
  from public.reports r where r.reported_id = p_user;
  get diagnostics v_reports = row_count;
  if coalesce(v_banned, false) then
    insert into private.erased_records (pseudonym, phone_hash, kind, data, keep_until)
    values (v_pseudo, v_hash, 'ban', jsonb_build_object('banned_at', now()), now() + interval '3 years');
  end if;

  -- money records the law makes us keep move to the placeholder
  update public.payments set user_id = v_tomb where user_id = p_user;
  get diagnostics v_payments = row_count;
  if exists (select 1 from public.cupid_payouts where cupid_id = p_user) then
    insert into public.cupids (user_id, terms_version, status) values (v_tomb, 'erased', 'paused') on conflict (user_id) do nothing;
    insert into private.erased_records (pseudonym, kind, data, keep_until)
    select v_pseudo, 'tax_kyc', jsonb_build_object('legal_name', k.legal_name, 'pan', k.pan,
           'payouts', (select jsonb_agg(jsonb_build_object('id', p.id, 'gross_paise', p.gross_paise, 'tds_paise', p.tds_paise, 'fy', p.fy, 'paid_at', p.paid_at))
                       from public.cupid_payouts p where p.cupid_id = p_user)), now() + interval '8 years'
    from private.cupid_kyc k where k.cupid_id = p_user;
    update public.cupid_payouts set cupid_id = v_tomb where cupid_id = p_user;
    get diagnostics v_payouts = row_count;
  end if;

  -- requests about them are closed before the row they point to goes
  update public.data_requests set status = 'resolved', completed_at = now(),
    proof = coalesce(proof, '{}') || jsonb_build_object('erased_at', now(), 'pseudonym', v_pseudo)
  where user_id = p_user and kind = 'delete' and status not in ('resolved','dismissed');

  insert into private.storage_purge (user_id) values (p_user);
  delete from auth.users where id = p_user;                    -- cascades to the profile and everything under it
  delete from public.profiles where id = p_user;               -- in case there was no login row

  return jsonb_build_object('erased_at', now(), 'by', auth.uid(), 'pseudonym', v_pseudo,
    'removed', 'login, profile and everything linked to it (matches, chats, likes, companion, readings, dates, events, consents, contacts, family pages); files queued for removal',
    'kept', jsonb_build_object('payments_gst', v_payments, 'cupid_payouts_tds', v_payouts, 'safety_reports_pseudonymised', v_reports));
end $$;

-- a banned person who was erased can't sign straight back up with the same number
create or replace function private.erased_ban(p_phone text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from private.erased_records where kind = 'ban' and phone_hash = private.phone_hash(p_phone) and keep_until > now())
$$;

create or replace function public.erase_user(p_user uuid, p_request uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v_proof jsonb;
begin
  if not public.has_perm('data.manage') then raise exception 'not allowed'; end if;
  update public.data_requests set handled_by = auth.uid() where id = p_request;
  v_proof := private.erase_core(p_user);
  update public.data_requests set status = 'resolved', completed_at = now(), proof = v_proof, handled_by = auth.uid() where id = p_request;
  perform private.audit('erase_user', 'data_request', p_request::text, 'Data deletion request', null, v_proof);
  return v_proof;
end $$;

create or replace function private.run_retention() returns jsonb
language plpgsql security definer set search_path = public as $$
declare cfg jsonb := coalesce(public.setting('retention'), '{}'); u uuid; n_users int := 0; n_logs int; n_audit int; n_reports int; n_old int; v_proof jsonb;
        v_del_days int := greatest(coalesce((cfg ->> 'deleted_accounts_days')::int, 30), 30);
        v_rep_years int := greatest(coalesce((cfg ->> 'safety_reports_years')::int, 3), 3);
        v_aud_years int := greatest(coalesce((cfg ->> 'audit_years')::int, 3), 3);
        v_log_days int := greatest(coalesce((cfg ->> 'app_logs_days')::int, 90), 30);
begin
  for u in select id from public.profiles where status = 'deleted' and id <> '00000000-0000-0000-0000-00000000dead'
             and deleted_at < now() - make_interval(days => v_del_days) loop
    v_proof := private.erase_core(u);
    perform private.audit('erase_user', 'profile', u::text, 'Retention: deleted account', null, v_proof, 'system');
    n_users := n_users + 1;
  end loop;
  delete from public.ai_calls where created_at < now() - make_interval(days => v_log_days);
  get diagnostics n_logs = row_count;
  delete from public.reports where status in ('resolved','dismissed') and resolved_at < now() - make_interval(years => v_rep_years);
  get diagnostics n_reports = row_count;
  delete from public.audit_log where created_at < now() - make_interval(years => v_aud_years);
  get diagnostics n_audit = row_count;
  delete from private.erased_records where keep_until < now();
  get diagnostics n_old = row_count;
  return jsonb_build_object('accounts_erased', n_users, 'ai_logs', n_logs, 'reports', n_reports, 'audit_rows', n_audit, 'erased_records', n_old);
end $$;

-- worker side of file removal
create or replace function public.svc_storage_purge_claim(p_limit int default 20) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v jsonb;
begin
  perform private.require_service();
  with c as (select id from private.storage_purge where done_at is null and attempts < 10 order by id limit p_limit for update skip locked),
  u as (update private.storage_purge s set attempts = s.attempts + 1 from c where s.id = c.id returning s.id, s.user_id)
  select coalesce(jsonb_agg(jsonb_build_object('id', id, 'user_id', user_id)), '[]') into v from u;
  return v;
end $$;
create or replace function public.svc_storage_purge_done(p_id bigint, p_ok boolean, p_error text default null) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform private.require_service();
  update private.storage_purge set done_at = case when p_ok then now() end, last_error = left(p_error, 300) where id = p_id;
end $$;

-- a banned person who was erased can't come straight back with the same number
create or replace function private.tg_profile_erased_ban() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_phone text;
begin
  select phone into v_phone from auth.users where id = new.id;
  if v_phone is not null and private.erased_ban(v_phone) then raise exception 'this number can''t be used on Likha'; end if;
  return new;
end $$;
drop trigger if exists profiles_erased_ban on public.profiles;
create trigger profiles_erased_ban before insert on public.profiles for each row execute function private.tg_profile_erased_ban();

-- ------------------------------------------------------------------ 2 download my data
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('exports', 'exports', false, 52428800, array['application/json'])
on conflict (id) do nothing;
drop policy if exists exports_own_read on storage.objects;
create policy exports_own_read on storage.objects for select to authenticated
  using (bucket_id = 'exports' and (storage.foldername(name))[1] = auth.uid()::text);

alter table public.data_requests add column if not exists file_path text;
alter table public.data_requests add column if not exists file_expires_at timestamptz;

-- everything Likha holds about one member (the member's own copy)
create or replace function private.export_json(u uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'generated_at', now(),
    'notes', 'Everything Likha holds about you. Other people''s messages and details are not included. Selfies are kept only until reviewed, then deleted.',
    'shared_with', jsonb_build_array(
      'Hosting and database: Supabase (Mumbai, India) and our own servers',
      'Sign-in codes and safety texts: MSG91 (India)',
      'Payments: Razorpay (India). We never see your card or UPI PIN',
      'Readings, companion replies and imagined pictures: Google, Anthropic or OpenAI, which may process data outside India. They get first names and chart facts, never your phone number',
      'Selfie checks: our verification provider, when one is switched on'),
    'phone', (select phone from auth.users where id = u),
    'profile', (select to_jsonb(p) - 'tier_override' - 'tier_override_until' - 'minor_flag_at' from public.profiles p where p.id = u),
    'birth_details', (select to_jsonb(b) - 'user_id' from private.birth_details b where b.user_id = u),
    'kundli', (select to_jsonb(k) - 'user_id' from public.kundli_summary k where k.user_id = u),
    'preferences', (select to_jsonb(x) - 'user_id' from public.preferences x where x.user_id = u),
    'prompts', coalesce((select jsonb_agg(to_jsonb(x) - 'user_id') from public.profile_prompts x where x.user_id = u), '[]'),
    'interests', coalesce((select jsonb_agg(i.label) from public.profile_interests pi join public.interests i on i.id = pi.interest_id where pi.user_id = u), '[]'),
    'photos', coalesce((select jsonb_agg(jsonb_build_object('position', position, 'path', storage_path, 'status', moderation_status)) from public.photos where user_id = u), '[]'),
    'consents', coalesce((select jsonb_agg(to_jsonb(x) - 'user_id') from public.user_consents x where x.user_id = u), '[]'),
    'notification_settings', (select to_jsonb(x) - 'user_id' from public.notification_prefs x where x.user_id = u),
    'likes_sent', (select count(*) from public.likes where from_user = u),
    'matches', (select count(*) from public.matches where u in (user_a, user_b)),
    'blocked', (select count(*) from public.blocks where blocker = u),
    'messages_sent', coalesce((select jsonb_agg(jsonb_build_object('at', created_at, 'body', body, 'kind', kind) order by created_at) from public.messages where sender_id = u and deleted_at is null), '[]'),
    'guru_questions', coalesce((select jsonb_agg(jsonb_build_object('at', created_at, 'body', body) order by created_at) from public.guru_messages where author_id = u), '[]'),
    'saathi', coalesce((select jsonb_agg(jsonb_build_object('at', created_at, 'role', role, 'body', body) order by id) from public.saathi_messages where user_id = u and cleared_at is null), '[]'),
    'saathi_settings', (select to_jsonb(x) - 'user_id' from public.saathi_settings x where x.user_id = u),
    'saathi_memories', coalesce((select jsonb_agg(jsonb_build_object('at', created_at, 'body', body, 'source', source) order by id) from public.saathi_memories where user_id = u), '[]'),
    'readings', coalesce((select jsonb_agg(jsonb_build_object('kind', kind, 'status', status, 'at', created_at, 'content', content) order by created_at) from public.readings where user_id = u), '[]'),
    'check_with_anyone', coalesce((select jsonb_agg(jsonb_build_object('first_name', invite_name, 'relation', relation, 'at', created_at, 'expires_at', expires_at)) from public.crush_checks where sender_id = u), '[]'),
    'credits', coalesce((select jsonb_agg(jsonb_build_object('at', created_at, 'delta', delta, 'kind', kind, 'reason', reason) order by id) from public.credit_ledger where user_id = u), '[]'),
    'payments', coalesce((select jsonb_agg(jsonb_build_object('at', created_at, 'item', item_key, 'amount_paise', amount_paise, 'status', status, 'invoice', invoice_no)) from public.payments where user_id = u), '[]'),
    'trusted_contacts', coalesce((select jsonb_agg(jsonb_build_object('name', name, 'phone', phone, 'relation', relation)) from public.trusted_contacts where user_id = u), '[]'),
    'shared_dates', coalesce((select jsonb_agg(jsonb_build_object('place', place, 'starts_at', starts_at, 'status', status)) from public.date_shares where user_id = u), '[]'),
    'sos', coalesce((select jsonb_agg(jsonb_build_object('at', created_at)) from public.sos_events where user_id = u), '[]'),
    'reports_filed', coalesce((select jsonb_agg(jsonb_build_object('reason', reason, 'at', created_at, 'status', status)) from public.reports where reporter_id = u), '[]'),
    'support', coalesce((select jsonb_agg(jsonb_build_object('subject', t.subject, 'at', t.created_at)) from public.support_tickets t where t.user_id = u), '[]'),
    'grievances', coalesce((select jsonb_agg(jsonb_build_object('category', g.category, 'at', g.created_at, 'status', g.status)) from public.grievances g where g.user_id = u), '[]'),
    'cupid', (select jsonb_build_object('since', c.created_at, 'status', c.status,
              'referrals', (select count(*) from public.cupid_referrals r where r.cupid_id = u),
              'earnings_paise', (select coalesce(sum(amount_paise), 0) from public.cupid_earnings e where e.cupid_id = u)) from public.cupids c where c.user_id = u),
    'family_pages', coalesce((select jsonb_agg(jsonb_build_object('status', status, 'views', views, 'expires_at', expires_at)) from public.family_shares where owner = u), '[]'),
    'events_hosted', coalesce((select jsonb_agg(to_jsonb(e) - 'host_id' - 'reviewed_by' order by e.created_at) from public.events e where e.host_id = u), '[]'),
    'event_rsvps', coalesce((select jsonb_agg(jsonb_build_object('event', e.title, 'starts_at', e.starts_at, 'status', r.status, 'at', r.created_at) order by r.created_at)
                             from public.event_rsvps r join public.events e on e.id = r.event_id where r.user_id = u), '[]'),
    'dates', coalesce((select jsonb_agg(jsonb_build_object('idea', dp.idea, 'place', dp.place, 'starts_at', dp.starts_at, 'status', dp.status, 'proposed_by_me', dp.proposer = u) order by dp.created_at)
                       from public.date_plans dp join public.matches mm on mm.id = dp.match_id where u in (mm.user_a, mm.user_b)), '[]'),
    'date_checkins', coalesce((select jsonb_agg(jsonb_build_object('ok', ok, 'at', at)) from public.date_checkins where user_id = u), '[]'),
    'date_reflections', coalesce((select jsonb_agg(jsonb_build_object('again', again, 'note', note, 'at', at)) from public.date_reflections where user_id = u), '[]'),
    'intent_answers', coalesce((select jsonb_agg(jsonb_build_object('answers', answers, 'at', updated_at)) from public.intent_answers where user_id = u), '[]'))
$$;

-- the team can still download a copy (it no longer claims anything was emailed); the member gets theirs in the app
create or replace function public.admin_export_user(p_request uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare d public.data_requests;
begin
  perform private.need('data.manage');
  select * into d from public.data_requests where id = p_request and kind = 'export';
  if not found then raise exception 'not an export request'; end if;
  perform private.audit('data_export_team_copy', 'profile', d.user_id::text, 'Team downloaded a copy of an export', null, jsonb_build_object('request', p_request));
  return private.export_json(d.user_id);
end $$;

-- member: ask for a download (one at a time; the worker builds it within minutes)
create or replace function public.request_my_data() returns uuid
language plpgsql security definer set search_path = public as $$
declare v_id uuid;
begin
  select id into v_id from public.data_requests where user_id = auth.uid() and kind = 'export' and status in ('open','in_progress');
  if v_id is not null then return v_id; end if;
  if exists (select 1 from public.data_requests where user_id = auth.uid() and kind = 'export' and created_at > now() - interval '1 day') then
    raise exception 'one download a day. Your last one is in Settings';
  end if;
  insert into public.data_requests (user_id, kind, details, due_at) values (auth.uid(), 'export', 'Download my data (Settings)', now() + interval '1 day')
  returning id into v_id;
  begin perform private.call_function('safety-worker', '{"source":"export"}'); exception when others then null; end;
  return v_id;
end $$;

create or replace function public.my_data_export() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('id', id, 'status', status, 'requested_at', created_at, 'ready_at', completed_at,
    'path', case when file_expires_at > now() then file_path end, 'expires_at', file_expires_at)
  from public.data_requests where user_id = auth.uid() and kind = 'export' order by created_at desc limit 1
$$;

create or replace function public.svc_exports_due(p_limit int default 10) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v jsonb;
begin
  perform private.require_service();
  with c as (select id from public.data_requests where kind = 'export' and status = 'open' and user_id is not null order by created_at limit p_limit for update skip locked),
  u as (update public.data_requests d set status = 'in_progress' from c where d.id = c.id returning d.id, d.user_id)
  select coalesce(jsonb_agg(jsonb_build_object('id', id, 'user_id', user_id)), '[]') into v from u;
  return v;
end $$;
create or replace function public.svc_export_json(p_user uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin perform private.require_service(); return private.export_json(p_user); end $$;
create or replace function public.svc_export_done(p_request uuid, p_path text, p_error text default null) returns void
language plpgsql security definer set search_path = public as $$
declare d public.data_requests;
begin
  perform private.require_service();
  if p_path is null then
    update public.data_requests set status = 'open', details = left(coalesce(details, '') || ' | retry: ' || coalesce(p_error, ''), 500) where id = p_request;
    return;
  end if;
  update public.data_requests set status = 'resolved', completed_at = now(), file_path = p_path, file_expires_at = now() + interval '7 days',
    proof = jsonb_build_object('exported_at', now(), 'delivered', 'in the app, private link, 7 days')
  where id = p_request returning * into d;
  perform private.audit('data_export', 'profile', d.user_id::text, 'Member downloaded their data', null, jsonb_build_object('request', p_request), 'system');
  perform private.notify(d.user_id, 'data', 'Your data is ready', 'Open Settings, then Download my data. The file stays for 7 days.', '/settings');
end $$;
create or replace function public.svc_exports_expired() returns jsonb
language plpgsql security definer set search_path = public as $$
declare v jsonb;
begin
  perform private.require_service();
  with x as (update public.data_requests set file_path = null where kind = 'export' and file_path is not null and file_expires_at < now()
             returning file_path as old_path)
  select coalesce(jsonb_agg(old_path), '[]') into v from x;
  return v;
end $$;

-- ------------------------------------------------------------------ 3 consents
create or replace function public.my_consents() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('key', c.consent_key, 'version', c.version, 'granted_at', c.granted_at, 'withdrawn_at', c.withdrawn_at,
    'required', c.consent_key in ('terms_privacy','birth_matching','selfie')) order by c.granted_at), '[]')
  from public.user_consents c where c.user_id = auth.uid() and c.granted
$$;

create or replace function public.withdraw_consent(p_key text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if p_key in ('terms_privacy','birth_matching','selfie') then
    raise exception 'Likha can''t work without this one. To withdraw it, delete your account in Settings';
  end if;
  update public.user_consents set withdrawn_at = now() where user_id = auth.uid() and consent_key = p_key and withdrawn_at is null;
  if not found then raise exception 'nothing to withdraw'; end if;
  if p_key = 'marketing' then update public.notification_prefs set offers = false where user_id = auth.uid(); end if;
  perform private.audit('consent_withdrawn', 'profile', auth.uid()::text, p_key, null, null, 'user');
end $$;

-- ------------------------------------------------------------------ 4 other people's details
alter table public.crush_checks add column if not exists confirmed_at timestamptz;
alter table public.crush_checks alter column invite_phone_hash drop not null;

drop function if exists public.create_crush_check(text, text, text, date);
create or replace function public.create_crush_check(p_name text, p_phone text, p_relation text default 'crush',
  p_dob date default null, p_confirm boolean default false) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v_id uuid := gen_random_uuid(); v_reading uuid := gen_random_uuid(); v_ledger bigint; v_token text; v_pre boolean := false; v_price int; v_name text;
begin
  if not coalesce(p_confirm, false) then raise exception 'please confirm they''re an adult and you may use their details'; end if;
  v_name := left(split_part(btrim(coalesce(p_name, '')), ' ', 1), 20);                       -- first name only
  if v_name = '' then raise exception 'their first name, please'; end if;
  if p_dob is not null and (p_dob > current_date - interval '18 years' or p_dob < date '1900-01-01') then raise exception 'Check With Anyone is for adults only'; end if;
  if regexp_replace(coalesce(p_phone, ''), '\D', '', 'g') !~ '^(91)?[6-9][0-9]{9}$' then raise exception 'enter a valid Indian mobile number'; end if;
  if (select count(*) from public.crush_checks where sender_id = auth.uid() and created_at > now() - interval '1 day')
     >= coalesce(public.setting_int('crush_links_per_day'), 5) then raise exception 'daily_limit'; end if;
  if private.phone_hash(p_phone) = private.phone_hash(coalesce(private.my_phone(), '')) then raise exception 'that is your own number'; end if;
  update public.prepaid_uses set remaining = remaining - 1, updated_at = now()
  where user_id = auth.uid() and key = 'check_anyone' and remaining > 0;
  v_pre := found;
  if not v_pre then
    v_ledger := public.spend_on('check_anyone', 'crush', v_id::text, 'crush:' || v_id);
    v_price := private.price_of('check_anyone', auth.uid());
  end if;
  insert into public.readings (id, user_id, kind, subject, status, price_key, credits_charged, ledger_id)
  values (v_reading, auth.uid(), 'check_anyone', jsonb_build_object('name', v_name, 'relation', p_relation, 'dob', p_dob, 'prepaid', v_pre, 'confirmed_at', now()),
          'pending_consent', 'check_anyone', coalesce(v_price, 0), v_ledger);
  insert into public.crush_checks (id, sender_id, invite_name, relation, invite_phone_hash, reading_id, confirmed_at)
  values (v_id, auth.uid(), v_name, p_relation, private.phone_hash(p_phone), v_reading, now())
  returning token into v_token;
  return jsonb_build_object('token', v_token, 'reading_id', v_reading, 'prepaid', v_pre);
end $$;

create or replace function private.expire_crush_checks() returns int
language plpgsql security definer set search_path = public as $$
declare c record; n int := 0;
begin
  for c in select cc.id, cc.sender_id, r.id as reading_id, r.ledger_id, (r.subject ->> 'prepaid')::boolean as prepaid
           from public.crush_checks cc join public.readings r on r.id = cc.reading_id
           where cc.expires_at < now() and cc.joined_user_id is null and r.status = 'pending_consent' for update of r loop
    if c.ledger_id is not null then perform private.refund_spend(c.ledger_id, 'Check With Anyone link expired');
    elsif c.prepaid then
      insert into public.prepaid_uses (user_id, key, remaining) values (c.sender_id, 'check_anyone', 1)
      on conflict (user_id, key) do update set remaining = public.prepaid_uses.remaining + 1, updated_at = now();
    end if;
    update public.readings set status = 'refunded', subject = null where id = c.reading_id;
    n := n + 1;
  end loop;
  -- the other person's name and phone hash go once the link has expired (unless they joined and agreed)
  update public.crush_checks set invite_name = '(removed)', invite_phone_hash = null
  where expires_at < now() and joined_user_id is null and invite_phone_hash is not null;
  return n;
end $$;

create or replace function public.start_reading(p_kind public.reading_kind_t, p_subject jsonb default null) returns uuid
language plpgsql security definer set search_path = public as $$
declare v_subject jsonb; c public.cities; v_gender text;
begin
  if p_kind = 'who_suits_me' then
    if not exists (select 1 from public.kundli_summary where user_id = auth.uid()) then raise exception 'kundli_not_ready'; end if;
    return public.request_reading('who_suits_me', 'who_suits_me', null, null, null, 'suits:' || auth.uid() || ':' || now()::date);
  elsif p_kind = 'why_not' then
    if not public.flag_on('why_not', (select ci.slug from public.profiles p join public.cities ci on ci.id = p.city_id where p.id = auth.uid())) then
      raise exception 'not available';
    end if;
    if p_subject ->> 'name' is null or length(p_subject ->> 'name') > 40 or (p_subject ->> 'birth_date') is null then raise exception 'name and date of birth needed'; end if;
    if coalesce((p_subject ->> 'confirm')::boolean, false) is not true then raise exception 'please confirm first'; end if;
    p_subject := p_subject || jsonb_build_object('name', left(split_part(btrim(p_subject ->> 'name'), ' ', 1), 20));
    if (p_subject ->> 'birth_date')::date > current_date - interval '18 years' or (p_subject ->> 'birth_date')::date < date '1900-01-01' then
      raise exception 'Why It Didn''t Work is for adults only: check the date of birth';
    end if;
    select ci.* into c from public.profiles p join public.cities ci on ci.id = p.city_id where p.id = auth.uid();
    select case gender when 'man' then 'woman' else 'man' end into v_gender from public.profiles where id = auth.uid();
    v_subject := jsonb_build_object('name', p_subject ->> 'name', 'gender', v_gender, 'duration', p_subject ->> 'duration',
      'time_known', (p_subject ->> 'birth_time') is not null, 'confirmed_at', now(),
      'birth', jsonb_build_object('birth_date', p_subject ->> 'birth_date', 'birth_time', coalesce(p_subject ->> 'birth_time', '12:00'),
                                  'lat', coalesce(c.lat, 26.9124), 'lng', coalesce(c.lng, 75.7873), 'tz_name', coalesce(c.timezone, 'Asia/Kolkata')));
    return public.request_reading('why_not', 'why_not', null, null, v_subject, null);
  end if;
  raise exception 'not sold here';
end $$;

alter table private.erased_records enable row level security;
alter table private.storage_purge enable row level security;

select private.lockdown();
