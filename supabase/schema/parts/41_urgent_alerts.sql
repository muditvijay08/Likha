-- 41 Urgent safety alerts reach people at once (reviewer panel, Dec 2026).
-- Before: urgent cases (under-18, unsafe meeting, SOS, "I need help" on a date) only added a row to the admin queue,
-- SOS during Share my date silently cancelled the SMS to trusted contacts, and a failed SMS was never retried.
-- Now every urgent event goes into private.safety_alerts, the safety worker is woken straight away (pg_net), and it
--   - posts to the team channel (LIKHA_ALERT_WEBHOOK) and texts the on-call phone (LIKHA_SAFETY_PHONE), and
--   - for SOS / help / missed check-in during Share my date, texts the member's trusted contacts,
-- retrying up to 6 times over about an hour. Admin > Dashboard shows open alerts and anything that failed.

create table if not exists private.safety_alerts (
  id          bigint generated always as identity primary key,
  kind        text not null check (kind in ('urgent_report','sos','date_help','share_help','missed_checkin','crisis')),
  audience    text not null check (audience in ('team','contacts')),
  user_id     uuid references public.profiles(id) on delete set null,
  ref_id      text,
  summary     text not null,
  payload     jsonb not null default '{}',          -- contacts: [{name, phone}], member, place, starts_at
  created_at  timestamptz not null default now(),
  next_try_at timestamptz not null default now(),
  attempts    int not null default 0,
  sent_at     timestamptz,
  failed_at   timestamptz,
  last_error  text
);
create index if not exists safety_alerts_due_idx on private.safety_alerts (next_try_at) where sent_at is null and failed_at is null;

-- queue an alert and wake the worker now (cron every 5 minutes is the backstop)
create or replace function private.raise_alert(p_kind text, p_audience text, p_user uuid, p_ref text, p_summary text, p_payload jsonb default '{}')
returns void language plpgsql security definer set search_path = public as $$
begin
  insert into private.safety_alerts (kind, audience, user_id, ref_id, summary, payload) values (p_kind, p_audience, p_user, p_ref, left(p_summary, 500), coalesce(p_payload, '{}'));
  begin
    perform private.call_function('safety-worker', '{"source":"alert"}');
  exception when others then null;             -- no pg_net / no function URL (tests, fresh installs): cron picks it up
  end;
end $$;

-- the trusted contacts of a Share my date, ready for the SMS
create or replace function private.share_contacts(d public.date_shares) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('name', t.name, 'phone', t.phone)), '[]') from public.trusted_contacts t where t.id = any(d.contact_ids)
$$;

-- every urgent report (under-18, unsafe meeting, or any report the settings mark urgent) alerts the team
create or replace function private.tg_report_urgent() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.priority = 'urgent' then
    perform private.raise_alert('urgent_report', 'team', new.reporter_id, new.id::text,
      'Urgent report: ' || replace(new.reason::text, '_', ' ') || coalesce(' - ' || left(new.details, 160), ''),
      jsonb_build_object('report', new.id, 'reason', new.reason));
  end if;
  return new;
end $$;
drop trigger if exists reports_urgent on public.reports;
create trigger reports_urgent after insert on public.reports for each row execute function private.tg_report_urgent();

-- SOS: the team hears at once; a Share my date that is running keeps its alert and the contacts are texted now
create or replace function public.sos_start(p_match uuid default null, p_lat numeric default null, p_lng numeric default null, p_flag boolean default false) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.sos_events; v_other uuid; d public.date_shares; v_name text;
begin
  if p_match is not null and not public.is_match_member(p_match) then raise exception 'not your match'; end if;
  insert into public.sos_events (user_id, match_id, lat, lng, share_until)
  values (auth.uid(), p_match, p_lat, p_lng, now() + make_interval(hours => coalesce(public.setting_int('sos_share_hours'), 2))) returning * into s;
  select first_name into v_name from public.profiles where id = auth.uid();
  if p_flag and p_match is not null then
    select case when user_a = auth.uid() then user_b else user_a end into v_other from public.matches where id = p_match;
    perform public.report_user(v_other, 'unsafe_meeting', 'SOS raised from Share my date');
  end if;
  perform private.raise_alert('sos', 'team', auth.uid(), s.id::text,
    'SOS pressed by ' || coalesce(v_name, 'a member') || case when p_lat is not null then ' (location shared)' else ' (no location yet)' end,
    jsonb_build_object('sos', s.id, 'match', p_match));
  for d in select * from public.date_shares where user_id = auth.uid() and status in ('scheduled','reminded')
           and starts_at < now() + interval '1 hour' and checkin_at > now() - interval '12 hours' for update loop
    update public.date_shares set status = 'help', alerted_at = now() where id = d.id;
    perform private.raise_alert('share_help', 'contacts', auth.uid(), d.id::text, coalesce(v_name, 'A member') || ' pressed SOS during a shared date',
      jsonb_build_object('member', v_name, 'place', d.place, 'starts_at', d.starts_at, 'contacts', private.share_contacts(d)));
  end loop;
  return jsonb_build_object('id', s.id, 'token', s.token, 'share_until', s.share_until);
end $$;

-- "I need help" on a Share my date check-in texts the contacts and tells the team
create or replace function public.date_checkin(p_id uuid, p_answer text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare d public.date_shares; v_name text;
begin
  select * into d from public.date_shares where id = p_id and user_id = auth.uid() for update;
  if not found then raise exception 'not found'; end if;
  if p_answer = 'ok' then update public.date_shares set status = 'ok' where id = p_id;
  elsif p_answer = 'later' then update public.date_shares set status = 'scheduled', checkin_at = greatest(checkin_at, now()) + interval '1 hour' where id = p_id;
  elsif p_answer = 'help' then
    update public.date_shares set status = 'help', alerted_at = now() where id = p_id;
    if d.status not in ('help','alerted') then
      select first_name into v_name from public.profiles where id = auth.uid();
      perform private.raise_alert('share_help', 'contacts', auth.uid(), p_id::text, coalesce(v_name, 'A member') || ' asked for help during a shared date',
        jsonb_build_object('member', v_name, 'place', d.place, 'starts_at', d.starts_at, 'contacts', private.share_contacts(d)));
      perform private.raise_alert('date_help', 'team', auth.uid(), p_id::text,
        coalesce(v_name, 'A member') || ' tapped "I need help" during a shared date at ' || d.place, jsonb_build_object('share', p_id));
    end if;
  else raise exception 'answer must be ok, later or help'; end if;
  return public.date_share_view(p_id);
end $$;

-- the help screen says who was told
create or replace function public.date_share_view(p_id uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('id', d.id, 'place', d.place, 'starts_at', d.starts_at, 'checkin_at', d.checkin_at, 'status', d.status,
    'match_id', d.match_id,
    'with', (select p.first_name from public.matches m join public.profiles p on p.id = case when m.user_a = d.user_id then m.user_b else m.user_a end where m.id = d.match_id),
    'contacts', (select coalesce(jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name, 'phone', t.phone, 'relation', t.relation)), '[]')
                 from public.trusted_contacts t where t.id = any(d.contact_ids)),
    'alert_after_minutes', coalesce(public.setting_int('date_checkin_alert_minutes'), 15),
    'contacts_texted', exists (select 1 from private.safety_alerts a where a.ref_id = d.id::text and a.audience = 'contacts' and a.sent_at is not null),
    'contacts_pending', exists (select 1 from private.safety_alerts a where a.ref_id = d.id::text and a.audience = 'contacts' and a.sent_at is null and a.failed_at is null))
  from public.date_shares d where d.id = p_id and d.user_id = auth.uid()
$$;

-- missed check-ins: queued (and retried) like every other alert; the team hears too
create or replace function public.svc_due_checkins() returns jsonb
language plpgsql security definer set search_path = public as $$
declare v_grace interval := make_interval(mins => coalesce(public.setting_int('date_checkin_alert_minutes'), 15)); v_reminded uuid[]; a public.date_shares; v_name text; n_alert int := 0;
begin
  perform private.require_service();
  with remind as (
    update public.date_shares set status = 'reminded' where status = 'scheduled' and checkin_at <= now() returning *
  ), n as (
    insert into public.notifications (user_id, type, title, body, data, channel)
    select r.user_id, 'checkin', 'All good?', 'Tap to tell us you''re okay.', jsonb_build_object('link', '/checkin/' || r.id), 'push' from remind r
  ) select coalesce(array_agg(id), '{}') into v_reminded from remind;
  -- the member always gets the "All good?" nudge first: shares reminded in this run wait for the next one
  for a in update public.date_shares set status = 'alerted', alerted_at = now()
           where status = 'reminded' and checkin_at + v_grace <= now() and not (id = any(v_reminded)) returning * loop
    select first_name into v_name from public.profiles where id = a.user_id;
    perform private.raise_alert('missed_checkin', 'contacts', a.user_id, a.id::text, coalesce(v_name, 'A member') || ' missed a date check-in',
      jsonb_build_object('member', v_name, 'place', a.place, 'starts_at', a.starts_at, 'contacts', private.share_contacts(a)));
    perform private.raise_alert('missed_checkin', 'team', a.user_id, a.id::text,
      coalesce(v_name, 'A member') || ' missed a date check-in at ' || a.place || ' (' || to_char(a.starts_at at time zone 'Asia/Kolkata', 'HH24:MI') || ' IST). Contacts are being texted.',
      jsonb_build_object('share', a.id));
    n_alert := n_alert + 1;
  end loop;
  return jsonb_build_object('reminded', cardinality(v_reminded), 'alerts', '[]'::jsonb, 'queued', n_alert);
end $$;

-- "I need help" in a Plan a date check-in (part 39) already opens an urgent report, which now alerts the team via the trigger above.

-- worker side: claim due alerts, then report how each went
create or replace function public.svc_safety_alerts_claim(p_limit int default 50) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v jsonb;
begin
  perform private.require_service();
  with c as (
    select id from private.safety_alerts where sent_at is null and failed_at is null and next_try_at <= now()
    order by (audience = 'contacts') desc, created_at limit p_limit for update skip locked),
  u as (
    update private.safety_alerts a set attempts = a.attempts + 1, next_try_at = now() + interval '2 minutes'   -- a crashed run retries in 2 minutes
    from c where a.id = c.id returning a.*)
  select coalesce(jsonb_agg(jsonb_build_object('id', u.id, 'kind', u.kind, 'audience', u.audience, 'summary', u.summary, 'payload', u.payload,
           'created_at', u.created_at, 'attempts', u.attempts) order by u.created_at), '[]') into v from u;
  return v;
end $$;

create or replace function public.svc_safety_alert_done(p_id bigint, p_ok boolean, p_error text default null) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform private.require_service();
  if p_ok then update private.safety_alerts set sent_at = now(), last_error = null where id = p_id;
  else
    update private.safety_alerts set last_error = left(p_error, 500),
      failed_at = case when attempts >= 6 then now() end,
      next_try_at = now() + make_interval(mins => least(power(2, attempts)::int, 30))
    where id = p_id;
  end if;
end $$;

-- Admin: what the team must see right now
create or replace function public.admin_safety_now() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform private.need('users.moderate');
  return jsonb_build_object(
    'urgent_open', (select count(*) from public.reports where priority = 'urgent' and status not in ('resolved','dismissed')),
    'sos_live', (select count(*) from public.sos_events where share_until > now() and resolved_at is null),
    'alerts_failed', (select count(*) from private.safety_alerts where failed_at is not null and failed_at > now() - interval '7 days'),
    'alerts_pending', (select count(*) from private.safety_alerts where sent_at is null and failed_at is null),
    'recent', coalesce((select jsonb_agg(jsonb_build_object('id', a.id, 'kind', a.kind, 'audience', a.audience, 'summary', a.summary,
                 'created_at', a.created_at, 'sent', a.sent_at is not null, 'failed', a.failed_at is not null, 'error', a.last_error) order by a.created_at desc)
               from (select * from private.safety_alerts where created_at > now() - interval '48 hours' order by created_at desc limit 30) a), '[]'));
end $$;

-- the team clears failed alerts after handling them by phone
create or replace function public.admin_safety_alert_handled(p_id bigint, p_note text) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform private.need('users.moderate');
  if coalesce(btrim(p_note), '') = '' then raise exception 'add a short note'; end if;
  update private.safety_alerts set sent_at = now(), last_error = coalesce(last_error, '') || ' | handled: ' || p_note where id = p_id and sent_at is null;
  if not found then raise exception 'alert not found or already handled'; end if;
  perform private.audit('safety_alert_handled', 'safety_alert', p_id::text, p_note, null, null);
end $$;

insert into public.api_key_slots (key, mode, grp, label, provider, is_public, is_secret, testable, hint, sort) values
  ('LIKHA_SAFETY_PHONE',     'any', 'Alerts', 'On-call safety phone', null, false, false, false, 'Indian mobile that gets an SMS for every urgent case (SOS, under-18, unsafe meeting, missed check-in)', 71),
  ('MSG91_TEAM_TEMPLATE_ID', 'any', 'SMS',    'MSG91 team alert template id (DLT)', 'msg91', false, false, false, 'DLT template with one variable, text. Used to text the on-call phone', 42)
on conflict (key, mode) do nothing;

select private.lockdown();
