-- 43 Companion safety reaches people (reviewer panel, Dec 2026).
--  1. A crisis message to Saathi now alerts the team at once (private.safety_alerts, part 41), not only a flag on the message.
--  2. Signs that a member is under 18 (age, school class) turn romance off for good, block memory suggestions and put the
--     account in front of Trust and Safety for an age check. svc_saathi_context tells the gateway (minor_flag).
--  3. Moderation can see open companion flags (admin_safety_now lists them through the alerts).

alter table public.profiles add column if not exists minor_flag_at timestamptz;     -- set by the companion; cleared by the team after an age check
alter table private.safety_alerts drop constraint if exists safety_alerts_kind_check;
alter table private.safety_alerts add constraint safety_alerts_kind_check
  check (kind in ('urgent_report','sos','date_help','share_help','missed_checkin','crisis','minor_signal'));

create or replace function public.svc_saathi_flag(p_user uuid, p_kind text) returns void
language plpgsql security definer set search_path = public as $$
declare v_name text;
begin
  perform private.require_service();
  select first_name into v_name from public.profiles where id = p_user;
  if p_kind = 'crisis' then
    -- one alert per member per 6 hours is enough to get a person to look
    if not exists (select 1 from private.safety_alerts where kind = 'crisis' and user_id = p_user and created_at > now() - interval '6 hours') then
      perform private.raise_alert('crisis', 'team', p_user, p_user::text,
        coalesce(v_name, 'A member') || ' wrote something that sounds like a crisis to their virtual companion. Help lines were shown. Review and reach out (Admin > Users).',
        jsonb_build_object('member', p_user));
    end if;
  elsif p_kind = 'minor' then
    update public.profiles set minor_flag_at = coalesce(minor_flag_at, now()) where id = p_user;
    update public.saathi_settings set romance = 'off', mode = case when mode in ('fun','companion','advisor','coach') then mode else 'companion' end where user_id = p_user;
    if not exists (select 1 from private.safety_alerts where kind = 'minor_signal' and user_id = p_user) then
      perform private.raise_alert('minor_signal', 'team', p_user, p_user::text,
        coalesce(v_name, 'A member') || ' said something that suggests they may be under 18. Companion romance is off. Check their age (Admin > Users).',
        jsonb_build_object('member', p_user));
    end if;
  else raise exception 'crisis or minor';
  end if;
end $$;

create or replace function public.svc_saathi_context(p_user uuid, p_char public.saathi_char_t, p_last int default 20) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.saathi_settings;
begin
  perform private.require_service();
  select * into s from public.saathi_settings where user_id = p_user;
  return jsonb_build_object(
    'first_name', (select first_name from public.profiles where id = p_user),
    'summary', (select to_jsonb(k) - 'user_id' from public.kundli_summary k where k.user_id = p_user),
    'styles', coalesce(s.styles, '{friendly,hinglish}'),
    'mode', coalesce(s.mode, 'companion'), 'romance', coalesce(s.romance, 'off'),
    'tone', coalesce(s.tone, '{"caring":30,"playful":40,"expressive":60,"detail":"short"}'), 'language', coalesce(s.language, 'hinglish'),
    'memory_on', coalesce(s.memory_on, false),
    'recent_crisis', exists (select 1 from public.saathi_messages where user_id = p_user and crisis and created_at > now() - interval '24 hours'),
    'minor_flag', (select minor_flag_at is not null from public.profiles where id = p_user),
    'memories', case when coalesce(s.memory_on, false) then coalesce((select jsonb_agg(body order by id desc)
                  from (select id, body from public.saathi_memories where user_id = p_user order by id desc limit 40) m), '[]') else '[]' end,
    'history', coalesce((select jsonb_agg(jsonb_build_object('role', role, 'body', body) order by id)
                         from (select id, role, body from public.saathi_messages where user_id = p_user and character = p_char and cleared_at is null
                               order by id desc limit p_last) h), '[]'),
    'messages_used_today', (select count(*) from public.saathi_messages where user_id = p_user and role = 'user'
                            and created_at >= private.ist_day_start()),
    'free_per_day', coalesce((public.setting('saathi') ->> 'free_messages_per_day')::int, 30),
    'left', private.saathi_left(p_user));
end $$;

-- romance stays off while a member is flagged as possibly under 18 (the app's own setting can't turn it back on)
create or replace function private.tg_saathi_minor_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.romance <> 'off' and exists (select 1 from public.profiles where id = new.user_id and minor_flag_at is not null) then
    new.romance := 'off';
  end if;
  return new;
end $$;
drop trigger if exists saathi_settings_minor on public.saathi_settings;
create trigger saathi_settings_minor before insert or update on public.saathi_settings for each row execute function private.tg_saathi_minor_guard();

-- members can't set or clear the flag themselves
create or replace function private.tg_profile_minor_guard() returns trigger
language plpgsql set search_path = public as $$
begin
  if current_user not in ('authenticated','anon') then return new; end if;
  new.minor_flag_at := case when tg_op = 'INSERT' then null else old.minor_flag_at end;
  return new;
end $$;
drop trigger if exists profiles_minor_guard on public.profiles;
create trigger profiles_minor_guard before insert or update on public.profiles for each row execute function private.tg_profile_minor_guard();

-- the team clears the flag after checking the age (or bans an under-18 account through the usual moderation)
create or replace function public.admin_clear_minor_flag(p_user uuid, p_note text) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform private.need('users.moderate');
  if coalesce(btrim(p_note), '') = '' then raise exception 'say how the age was checked'; end if;
  update public.profiles set minor_flag_at = null where id = p_user and minor_flag_at is not null;
  if not found then raise exception 'this member is not flagged'; end if;
  perform private.audit('minor_flag_cleared', 'profile', p_user::text, p_note, null, null);
end $$;

select private.lockdown();
