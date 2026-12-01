-- 40 Launch safety fixes from the 20-reviewer panel (Dec 2026).
--  1. "I message first" is enforced: the other member can't open the chat until she has sent the first message.
--  2. Read receipts: a member who turns them off never shows "Seen" to the sender.
--  3. Members stay in Discover while they use the app (touch_active), and Discover hides people in cities that aren't live.
--  4. Unmatch, block, ban or delete ends open dates and family pages between the two people; reminders stop.
--  5. Chat: members write only through send_message (no direct inserts), a retried send never doubles (client id),
--     photos and voice notes only after both have sent 3 messages, stronger early-message filter (Indian number formats,
--     handles, UPI ids, wa.me / t.me), counted on delivered messages only.
--  6. Evidence: senders can't delete chat or support files; a photo's file can't be swapped once its row exists.
--  7. Under-18 instant hide only after a match, max 3 such reports a day, and a dismissed report restores the profile.
--  8. Date safety records can only point at your own match and your own trusted contacts; consent rows can't be backdated.
--  9. Push queue: what can never be sent is dropped at once, so it can't hold up messages and safety pushes.
-- 10. Kundli jobs back off over hours instead of failing after 5 minutes; a daily sweep re-queues failures.

-- ------------------------------------------------------------------ messages: receipt + client id
alter table public.messages add column if not exists receipt boolean not null default true;
alter table public.messages add column if not exists client_id uuid;
create unique index if not exists messages_client_idx on public.messages (sender_id, client_id) where client_id is not null;
drop policy if exists messages_send on public.messages;            -- every send goes through send_message

-- ------------------------------------------------------------------ early-message filter
create or replace function private.tg_message_guard() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_count int; v_limit int := coalesce(public.setting_int('block_links_first_messages'), 10);
        v_words jsonb := coalesce(public.setting('blocked_phrases'), '[]'::jsonb); w text; v_norm text;
begin
  select count(*) into v_count from public.messages where match_id = new.match_id and sender_id = new.sender_id and not held;
  if new.body is not null then
    v_norm := lower(regexp_replace(new.body, '\s+', ' ', 'g'));
    if v_count < v_limit and (
         v_norm ~ '(https?://|www\.|\.(com|in|co|me|io|net|org|xyz|link|ly)\y)'
      or v_norm ~ '(\d[\s.()-]?){10,}'                                         -- 98290 12345, 98-290-12345, +91 98290...
      or v_norm ~ '[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}'                        -- email
      or v_norm ~ '[a-z0-9._-]+@(ok[a-z]*|ybl|paytm|ibl|axl|upi|apl|icici|sbi|hdfc[a-z]*)\y'   -- UPI id
      or v_norm ~ '(^|\s)@[a-z0-9._]{3,}'                                        -- @handle
      or v_norm ~ '(wa\.me|t\.me|telegram|whatsapp|insta(gram)?|snap(chat)?)\y.*(id|par|pe|on|handle|number|no\y|aao|add)'
      or v_norm ~ '(id|handle|number|no\.?)\s*(hai|is|:)\s*[a-z0-9._@-]{4,}') then
      new.held := true; new.held_reason := 'link_or_phone_early';
    end if;
    for w in select jsonb_array_elements_text(v_words) loop
      if position(lower(w) in v_norm) > 0 or position(replace(lower(w), ' ', '') in replace(v_norm, ' ', '')) > 0 then
        new.held := true; new.held_reason := 'blocked_phrase'; exit;
      end if;
    end loop;
  end if;
  update public.matches set last_message_at = now() where id = new.match_id;
  return new;
end $$;

-- ------------------------------------------------------------------ send_message
drop function if exists public.send_message(uuid, text, public.message_kind_t, text);
create or replace function public.send_message(p_match uuid, p_body text default null, p_kind public.message_kind_t default 'text',
                                               p_media text default null, p_client_id uuid default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare m public.matches; v_other uuid; r public.messages; o public.profiles; v_media_after int := 3;
begin
  select * into m from public.matches where id = p_match and auth.uid() in (user_a, user_b);
  if not found then raise exception 'not your match'; end if;
  if m.unmatched_at is not null or public.is_blocked_between(m.user_a, m.user_b) then raise exception 'chat_closed'; end if;
  if p_kind = 'system' then raise exception 'not allowed'; end if;
  if p_client_id is not null then                                    -- a retry of a send the server already saved
    select * into r from public.messages where sender_id = auth.uid() and client_id = p_client_id;
    if found then return jsonb_build_object('id', r.id, 'held', r.held, 'held_reason', r.held_reason, 'created_at', r.created_at, 'duplicate', true); end if;
  end if;
  if p_kind = 'text' and coalesce(btrim(p_body), '') = '' then raise exception 'empty message'; end if;
  v_other := case when m.user_a = auth.uid() then m.user_b else m.user_a end;
  select * into o from public.profiles where id = v_other;
  if o.i_message_first and not exists (select 1 from public.messages x where x.match_id = p_match and x.sender_id = v_other and not x.held) then
    raise exception 'she_messages_first';
  end if;
  if p_kind in ('voice','image') then
    if p_media is null or split_part(p_media, '/', 1) <> auth.uid()::text or split_part(p_media, '/', 2) <> p_match::text then
      raise exception 'bad media path';
    end if;
    if (select count(*) from public.messages x where x.match_id = p_match and x.sender_id = auth.uid() and x.kind = 'text' and not x.held) < v_media_after
       or (select count(*) from public.messages x where x.match_id = p_match and x.sender_id = v_other and x.kind = 'text' and not x.held) < v_media_after then
      raise exception 'media_after_chat';
    end if;
  end if;
  insert into public.messages (match_id, sender_id, kind, body, media_path, client_id)
  values (p_match, auth.uid(), p_kind, nullif(btrim(p_body), ''), p_media, p_client_id)
  returning * into r;
  update public.profiles set last_active_at = now() where id = auth.uid() and last_active_at < now() - interval '5 minutes';
  if not r.held and not exists (select 1 from public.notifications n
       where n.user_id = v_other and n.type = 'message' and n.channel = 'push' and n.data ->> 'match_id' = p_match::text
         and n.created_at > now() - interval '2 minutes') then
    insert into public.notifications (user_id, type, title, body, data, channel)
    select v_other, 'message', p.first_name,
           case r.kind when 'voice' then 'Sent you a voice note' when 'image' then 'Sent you a photo' else left(r.body, 80) end,
           jsonb_build_object('link', '/chat/' || p_match, 'match_id', p_match), 'push'
    from public.profiles p where p.id = auth.uid();
  end if;
  return jsonb_build_object('id', r.id, 'held', r.held, 'held_reason', r.held_reason, 'created_at', r.created_at);
end $$;

-- ------------------------------------------------------------------ read receipts
create or replace function public.mark_read(p_match uuid) returns int
language plpgsql security definer set search_path = public as $$
declare n int; v_receipts boolean;
begin
  if not public.is_match_member(p_match) then raise exception 'not your match'; end if;
  select read_receipts into v_receipts from public.profiles where id = auth.uid();
  update public.messages set read_at = now(), receipt = coalesce(v_receipts, true)
  where match_id = p_match and sender_id <> auth.uid() and read_at is null and not held and deleted_at is null;
  get diagnostics n = row_count; return n;
end $$;

create or replace function public.chat_open(p_match uuid, p_before timestamptz default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare m public.matches; v_other uuid;
begin
  select * into m from public.matches where id = p_match and auth.uid() in (user_a, user_b);
  if not found then raise exception 'not your match'; end if;
  v_other := case when m.user_a = auth.uid() then m.user_b else m.user_a end;
  return jsonb_build_object(
    'match_id', m.id, 'matched_at', m.created_at,
    'open', m.unmatched_at is null and not public.is_blocked_between(m.user_a, m.user_b),
    'they_go_first', (select p.i_message_first from public.profiles p where p.id = v_other)
                     and not exists (select 1 from public.messages x where x.match_id = m.id and x.sender_id = v_other and not x.held),
    'media_ok', (select count(*) from public.messages x where x.match_id = m.id and x.sender_id = auth.uid() and x.kind = 'text' and not x.held) >= 3
            and (select count(*) from public.messages x where x.match_id = m.id and x.sender_id = v_other and x.kind = 'text' and not x.held) >= 3,
    'other', (select jsonb_build_object('id', p.id, 'first_name', p.first_name, 'age', p.age,
                     'photo', private.photo_paths(p.id, 1) ->> 0, 'last_active_at', case when p.show_online then p.last_active_at end)
              from public.profiles p where p.id = v_other),
    'jodi_score', (select jodi_score from public.compatibility c where c.user_a = m.user_a and c.user_b = m.user_b),
    'gunas', (select gunas from public.compatibility c where c.user_a = m.user_a and c.user_b = m.user_b),
    'messages', coalesce((select jsonb_agg(x order by x.created_at) from (
        select mm.id, mm.sender_id = auth.uid() as mine, mm.kind, mm.body, mm.media_path, mm.held,
               case when mm.receipt then mm.read_at end as read_at, mm.created_at, mm.client_id
        from public.messages mm
        where mm.match_id = m.id and mm.deleted_at is null and (not mm.held or mm.sender_id = auth.uid())
          and (p_before is null or mm.created_at < p_before)
        order by mm.created_at desc limit 100) x), '[]'));
end $$;

-- ------------------------------------------------------------------ active members stay visible
create or replace function public.touch_active() returns void
language sql security definer set search_path = public as $$
  update public.profiles set last_active_at = now() where id = auth.uid() and coalesce(last_active_at, 'epoch') < now() - interval '5 minutes'
$$;

create or replace function public.discover(p_limit int default 20, p_offset int default 0)
returns table (id uuid, first_name text, age int, city_id uuid, profession text, goal public.goal_t, tier public.tier_t,
               gunas numeric, jodi_score int, summary text, moon_sign text, nakshatra text, manglik boolean, last_active_at timestamptz)
language sql stable security definer set search_path = public as $$
  with me as (select p.id, p.gender, p.show_me, p.status, p.is_demo, private.current_city(p.id) as city_id, pf.age_min, pf.age_max, pf.distance, pf.goals, pf.diets, pf.languages as pf_languages,
                     pf.height_min_cm, pf.height_max_cm, pf.active_this_week, pf.has_voice_intro, pf.prefer_nakshatras
              from public.profiles p left join public.preferences pf on pf.user_id = p.id where p.id = auth.uid()),
       cfg as (select coalesce(public.setting_int('hide_inactive_days'), 30) as inactive_days,
                      coalesce(public.setting_int('max_age_filter'), 60) as max_age,
                      coalesce(public.setting_int('reshow_passed_days'), 30) as reshow_days)
  select c.id, c.first_name, c.age, c.city_id, c.profession, c.goal, c.tier,
         cmp.gunas, cmp.jodi_score, cmp.summary, ks.moon_sign, ks.nakshatra, ks.manglik, c.last_active_at
  from public.profiles c cross join me cross join cfg
  left join public.compatibility cmp on cmp.user_a = least(me.id, c.id) and cmp.user_b = greatest(me.id, c.id)
  left join public.kundli_summary ks on ks.user_id = c.id
  where c.id <> me.id and me.status = 'active'
    and not exists (select 1 from public.couples cp join public.matches m on m.id = cp.match_id
                    where cp.started_at is not null and cp.ended_at is null and c.id in (m.user_a, m.user_b))
    and c.status = 'active' and not c.paused and c.deleted_at is null and c.is_demo = me.is_demo
    and exists (select 1 from public.cities ci where ci.id = private.current_city(c.id) and ci.status = 'live')
    and (cardinality(me.show_me) = 0 or c.gender = any(me.show_me))
    and (cardinality(c.show_me) = 0 or me.gender = any(c.show_me))
    and c.age between coalesce(me.age_min, 18) and least(coalesce(me.age_max, 99), cfg.max_age)
    and coalesce(c.last_active_at, c.created_at) > now() - make_interval(days => cfg.inactive_days)
    and (coalesce(me.distance, 'same_city') = 'any_city' or current_setting('likha.force_any_city', true) = 'on' or c.city_id = me.city_id)
    and (me.goals is null or c.goal is null or c.goal = any(me.goals))
    and (me.diets is null or cardinality(me.diets) = 0 or c.diet = any(me.diets))
    and not c.incognito
    and (me.pf_languages is null or cardinality(me.pf_languages) = 0 or c.languages && me.pf_languages)
    and (me.height_min_cm is null or c.height_cm is null or c.height_cm >= me.height_min_cm)
    and (me.height_max_cm is null or c.height_cm is null or c.height_cm <= me.height_max_cm)
    and (not coalesce(me.active_this_week, false) or c.last_active_at > now() - interval '7 days')
    and (not coalesce(me.has_voice_intro, false) or c.voice_intro_path is not null)
    and not exists (select 1 from public.likes l where l.from_user = me.id and l.to_user = c.id)
    and not exists (select 1 from public.passes ps where ps.from_user = me.id and ps.to_user = c.id
                    and ps.created_at > now() - make_interval(days => cfg.reshow_days))
    and not public.is_blocked_between(me.id, c.id)
  order by (exists (select 1 from public.boosts b where b.user_id = c.id and now() between b.starts_at and b.ends_at)) desc,
           (cardinality(coalesce(me.prefer_nakshatras, '{}')) > 0 and ks.nakshatra_index = any(me.prefer_nakshatras)) desc,
           cmp.jodi_score desc nulls last, c.last_active_at desc
  limit least(p_limit, case when current_setting('likha.counting', true) = 'on' then 500 else 50 end) offset p_offset
$$;

-- ------------------------------------------------------------------ the relationship ended: dates and family pages end too
create or replace function private.end_between(p_a uuid, p_b uuid) returns void
language sql security definer set search_path = public as $$
  update public.date_plans d set status = 'cancelled'
  from public.matches m
  where d.match_id = m.id and m.user_a = least(p_a, p_b) and m.user_b = greatest(p_a, p_b) and d.status in ('proposed','accepted');
  update public.family_shares set status = 'revoked'
  where ((owner = p_a and subject = p_b) or (owner = p_b and subject = p_a)) and status in ('waiting','active');
$$;

create or replace function private.tg_match_ended() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.unmatched_at is not null and old.unmatched_at is null then perform private.end_between(new.user_a, new.user_b); end if;
  return new;
end $$;
drop trigger if exists matches_ended on public.matches;
create trigger matches_ended after update of unmatched_at on public.matches for each row execute function private.tg_match_ended();

create or replace function private.tg_profile_gone() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.status in ('banned','deleted','suspended') and old.status is distinct from new.status then
    update public.date_plans d set status = 'cancelled' from public.matches m
     where d.match_id = m.id and new.id in (m.user_a, m.user_b) and d.status in ('proposed','accepted');
    update public.family_shares set status = 'revoked' where new.id in (owner, subject) and status in ('waiting','active');
  end if;
  return new;
end $$;
drop trigger if exists profiles_gone on public.profiles;
create trigger profiles_gone after update of status on public.profiles for each row execute function private.tg_profile_gone();

-- family page: never shown once the match, the person or the share has ended; the subject sees and can stop shares about them
create or replace function public.family_view(p_token text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare f public.family_shares; v jsonb;
begin
  select * into f from public.family_shares where token = p_token and status = 'active' and expires_at > now();
  if f.id is null then return null; end if;
  if f.subject <> f.owner and (
       public.is_blocked_between(f.owner, f.subject)
       or not exists (select 1 from public.matches m where m.user_a = least(f.owner, f.subject) and m.user_b = greatest(f.owner, f.subject) and m.unmatched_at is null)) then
    return null;
  end if;
  if not exists (select 1 from public.profiles p where p.id = f.subject and p.status = 'active' and not p.paused and p.deleted_at is null)
     or not exists (select 1 from public.profiles p where p.id = f.owner and p.status = 'active' and p.deleted_at is null) then
    return null;
  end if;
  update public.family_shares set views = views + 1 where id = f.id;
  select jsonb_build_object(
    'kind', case when f.subject = f.owner then 'me' else 'match' end,
    'shared_by', (select first_name from public.profiles where id = f.owner),
    'expires_at', f.expires_at,
    'person', jsonb_build_object('first_name', p.first_name, 'age', p.age, 'city', ci.name, 'profession', p.profession, 'education', p.education,
       'goal', p.goal, 'marital_status', p.marital_status, 'marriage_timeline', p.marriage_timeline, 'hometown', p.hometown, 'diet', p.diet,
       'languages', p.languages, 'height_cm', p.height_cm, 'verified', p.selfie_status = 'passed' and not p.selfie_auto,
       'moon_sign', ks.moon_sign, 'nakshatra', ks.nakshatra, 'manglik', ks.manglik, 'time_approx', public.birth_time_approx(p.id),
       'prompts', (select coalesce(jsonb_agg(jsonb_build_object('label', b.label, 'answer', pp.answer) order by pp.position), '[]')
                   from public.profile_prompts pp join public.prompt_bank b on b.key = pp.prompt_key where pp.user_id = p.id)),
    'match', case when f.subject <> f.owner then
       (select jsonb_build_object('gunas', c.gunas, 'jodi_score', c.jodi_score, 'kootas', c.kootas, 'doshas', c.doshas)
          from public.compatibility c where c.user_a = least(f.owner, f.subject) and c.user_b = greatest(f.owner, f.subject)) end)
  into v
  from public.profiles p left join public.cities ci on ci.id = p.city_id left join public.kundli_summary ks on ks.user_id = p.id
  where p.id = f.subject and p.deleted_at is null;
  return v;
end $$;

create or replace function public.my_family_shares() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'mine', coalesce((select jsonb_agg(jsonb_build_object('id', f.id, 'about', case when f.subject = f.owner then null else s.first_name end,
                       'status', case when f.status = 'active' and f.expires_at <= now() then 'expired' else f.status end,
                       'token', case when f.status = 'active' and f.expires_at > now() then f.token end,
                       'expires_at', f.expires_at, 'views', f.views) order by f.created_at desc)
                      from public.family_shares f join public.profiles s on s.id = f.subject where f.owner = auth.uid()), '[]'),
    'requests', coalesce((select jsonb_agg(jsonb_build_object('id', f.id, 'from', o.first_name, 'created_at', f.created_at) order by f.created_at desc)
                          from public.family_shares f join public.profiles o on o.id = f.owner
                          where f.subject = auth.uid() and f.status = 'waiting'), '[]'),
    'about_me', coalesce((select jsonb_agg(jsonb_build_object('id', f.id, 'by', o.first_name, 'expires_at', f.expires_at, 'views', f.views) order by f.created_at desc)
                          from public.family_shares f join public.profiles o on o.id = f.owner
                          where f.subject = auth.uid() and f.owner <> auth.uid() and f.status = 'active' and f.expires_at > now()), '[]'))
$$;

-- date reminders and check-ins only while the match is open and both are active
create or replace function private.date_tick() returns jsonb
language plpgsql security definer set search_path = public as $$
declare d public.date_plans; n_rem int := 0; n_chk int := 0;
begin
  for d in select dp.* from public.date_plans dp join public.matches m on m.id = dp.match_id
           where dp.status = 'accepted' and dp.reminded_at is null and dp.starts_at between now() and now() + interval '24 hours'
             and m.unmatched_at is null and not public.is_blocked_between(m.user_a, m.user_b)
             and not exists (select 1 from public.profiles p where p.id in (m.user_a, m.user_b) and p.status <> 'active') loop
    perform private.notify(d.proposer, 'date', 'Date tomorrow: ' || d.idea, 'Share your plan with someone you trust. Meet at ' || d.place || '.', '/date/' || d.match_id);
    perform private.notify(private.date_other(d), 'date', 'Date tomorrow: ' || d.idea, 'Share your plan with someone you trust. Meet at ' || d.place || '.', '/date/' || d.match_id);
    update public.date_plans set reminded_at = now() where id = d.id; n_rem := n_rem + 1;
  end loop;
  for d in select dp.* from public.date_plans dp join public.matches m on m.id = dp.match_id
           where dp.status = 'accepted' and dp.checkin_sent_at is null and dp.starts_at < now() - interval '90 minutes' and dp.starts_at > now() - interval '12 hours'
             and m.unmatched_at is null and not public.is_blocked_between(m.user_a, m.user_b) loop
    perform private.notify(d.proposer, 'checkin', 'All okay?', 'One tap to tell us you''re fine, or get help.', '/date/' || d.match_id);
    perform private.notify(private.date_other(d), 'checkin', 'All okay?', 'One tap to tell us you''re fine, or get help.', '/date/' || d.match_id);
    update public.date_plans set checkin_sent_at = now() where id = d.id; n_chk := n_chk + 1;
  end loop;
  return jsonb_build_object('reminders', n_rem, 'checkins', n_chk);
end $$;

-- ------------------------------------------------------------------ storage: keep evidence, no photo swaps
drop policy if exists storage_own_delete on storage.objects;
create policy storage_own_delete on storage.objects for delete to authenticated
  using (bucket_id in ('voice','stories') and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists storage_own_write on storage.objects;
create policy storage_own_write on storage.objects for insert to authenticated
  with check (bucket_id in ('photos','voice','chat','stories','support') and (storage.foldername(name))[1] = auth.uid()::text
              and not (bucket_id = 'photos' and exists (select 1 from public.photos p where p.storage_path = objects.name))
              and not (bucket_id = 'chat' and exists (select 1 from public.messages x where x.media_path = objects.name)));

-- ------------------------------------------------------------------ under-18 reports
alter table public.reports add column if not exists hid_profile boolean not null default false;

create or replace function public.report_user(p_target uuid, p_reason public.report_reason_t, p_details text default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_id uuid; v_pri public.priority_t; v_hide boolean := false;
begin
  if p_target = auth.uid() then raise exception 'you can''t report yourself'; end if;
  if (select count(*) from public.reports r where r.reporter_id = auth.uid() and r.created_at > now() - interval '1 day') >= 10 then
    raise exception 'too many reports today. Our team will look at the ones you sent';
  end if;
  v_pri := coalesce((public.setting('report_priority') -> p_reason::text ->> 'priority')::public.priority_t,
                    case p_reason when 'under_18' then 'urgent' when 'unsafe_meeting' then 'urgent' when 'scam' then 'high' when 'harassment' then 'high' else 'normal' end::public.priority_t);
  -- under-18 reports hide the profile at once only from someone who matched with them, at most 3 a day,
  -- and only if that reporter hasn't had under-18 reports dismissed recently
  if p_reason = 'under_18'
     and exists (select 1 from public.matches m where m.user_a = least(auth.uid(), p_target) and m.user_b = greatest(auth.uid(), p_target))
     and (select count(*) from public.reports r where r.reporter_id = auth.uid() and r.reason = 'under_18' and r.created_at > now() - interval '1 day') < 3
     and not exists (select 1 from public.reports r where r.reporter_id = auth.uid() and r.reason = 'under_18' and r.status = 'dismissed'
                     and r.resolved_at > now() - interval '90 days') then
    v_hide := true;
  end if;
  insert into public.reports (reporter_id, reported_id, reason, details, priority, match_id, hid_profile)
  values (auth.uid(), p_target, p_reason, p_details, v_pri,
          (select id from public.matches where user_a = least(auth.uid(), p_target) and user_b = greatest(auth.uid(), p_target)), v_hide)
  returning id into v_id;
  if v_hide then update public.profiles set status = 'under_review' where id = p_target and status = 'active'; end if;
  return v_id;
end $$;

create or replace function public.admin_resolve_report(p_id uuid, p_outcome text, p_note text, p_action public.mod_action_t default null, p_days int default null) returns void
language plpgsql security definer set search_path = public as $$
declare r public.reports;
begin
  perform private.need('users.moderate');
  if p_outcome not in ('resolved','dismissed') then raise exception 'resolved or dismissed'; end if;
  if coalesce(btrim(p_note), '') = '' then raise exception 'add a short note'; end if;
  select * into r from public.reports where id = p_id for update;
  if not found then raise exception 'report not found'; end if;
  if p_action is not null then perform private.apply_moderation(r.reported_id, p_action, p_note, p_days, r.id, 'team'); end if;
  update public.reports set status = p_outcome::public.case_status_t, resolution = p_note, resolved_at = now(), assigned_to = auth.uid() where id = p_id;
  -- a dismissed report that hid the profile gives it back, unless another open report also hid it
  if p_outcome = 'dismissed' and r.hid_profile and p_action is null
     and not exists (select 1 from public.reports x where x.reported_id = r.reported_id and x.id <> r.id and x.hid_profile and x.status not in ('resolved','dismissed')) then
    update public.profiles set status = 'active' where id = r.reported_id and status = 'under_review';
    perform private.audit('profile_restored', 'profile', r.reported_id::text, 'Under-18 report dismissed: ' || p_note, null, jsonb_build_object('report', r.id));
  end if;
  perform private.audit('report_' || p_outcome, 'report', p_id::text, p_note, null, jsonb_build_object('action', p_action, 'days', p_days));
  perform private.maybe_auto_suspend(r.reported_id, p_outcome, p_action);
  perform private.notify(r.reporter_id, 'report_closed', 'Thanks for your report', 'We reviewed it and took action where needed. We don''t share details about other members.');
end $$;

-- ------------------------------------------------------------------ date shares and consents: only your own
create or replace function private.tg_date_share_guard() returns trigger
language plpgsql set search_path = public as $$
begin
  if current_user not in ('authenticated','anon') then return new; end if;
  if new.match_id is not null and not exists (select 1 from public.matches m where m.id = new.match_id and new.user_id in (m.user_a, m.user_b)) then
    raise exception 'not your match';
  end if;
  if exists (select 1 from unnest(new.contact_ids) c where not exists (select 1 from public.trusted_contacts t where t.id = c and t.user_id = new.user_id)) then
    raise exception 'pick from your own trusted contacts';
  end if;
  if tg_op = 'UPDATE' then new.alerted_at := old.alerted_at; new.created_at := old.created_at;
    if old.status in ('alerted','help') then new.status := old.status; end if;
  else new.alerted_at := null; new.created_at := now(); new.status := 'scheduled';
  end if;
  return new;
end $$;
drop trigger if exists date_shares_guard on public.date_shares;
create trigger date_shares_guard before insert or update on public.date_shares for each row execute function private.tg_date_share_guard();

create or replace function private.tg_consent_guard() returns trigger
language plpgsql set search_path = public as $$
begin
  if current_user not in ('authenticated','anon') then return new; end if;
  if tg_op = 'INSERT' then new.granted_at := now(); new.withdrawn_at := null;
  else                                                     -- members can only withdraw
    new.granted := old.granted; new.granted_at := old.granted_at; new.version := old.version; new.consent_key := old.consent_key;
    new.withdrawn_at := case when old.withdrawn_at is not null then old.withdrawn_at when new.withdrawn_at is not null then now() end;
  end if;
  return new;
end $$;
drop trigger if exists user_consents_guard on public.user_consents;
create trigger user_consents_guard before insert or update on public.user_consents for each row execute function private.tg_consent_guard();

-- ------------------------------------------------------------------ push queue
create or replace function private.push_never(n public.notifications) returns boolean
language plpgsql stable security definer set search_path = public as $$
declare kinds jsonb := coalesce(public.setting('push_types'), '{}'); k text := private.push_kind(n.type); pr public.notification_prefs; marketing boolean;
begin
  if n.type in ('checkin','sos','safety') then return false; end if;
  marketing := n.is_marketing or coalesce(kinds #>> array[k, 'kind'], '') = 'marketing';
  if k is not null and not coalesce((kinds #>> array[k, 'on'])::boolean, true) then return true; end if;
  select * into pr from public.notification_prefs where user_id = n.user_id;
  if found then
    if k = 'new_like' and not pr.new_likes then return true; end if;
    if k = 'new_match' and not pr.matches then return true; end if;
    if k = 'golden_hour' and not pr.golden_hours then return true; end if;
    if marketing and not pr.offers then return true; end if;
  elsif marketing then return true;
  end if;
  return false;
end $$;

create or replace function public.svc_push_outbox(p_limit int default 500) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v jsonb;
begin
  perform private.require_service();
  update public.notifications set sent_at = now(), data = data || '{"push":"skipped"}' where channel = 'push' and sent_at is null and created_at < now() - interval '1 day';
  update public.notifications n set sent_at = now(), data = n.data || '{"push":"suppressed"}'
  where n.channel = 'push' and n.sent_at is null and private.push_never(n);
  select coalesce(jsonb_agg(jsonb_build_object('id', n.id, 'user_id', n.user_id, 'title', n.title, 'body', n.body, 'link', n.data ->> 'link')), '[]') into v
  from (select * from public.notifications n where n.channel = 'push' and n.sent_at is null and private.push_ok(n)
        order by (n.type in ('checkin','sos','safety')) desc, n.created_at limit p_limit) n;
  return v;
end $$;
create index if not exists notifications_push_queue_idx on public.notifications (created_at) where channel = 'push' and sent_at is null;

-- ------------------------------------------------------------------ kundli jobs: back off over hours, sweep daily
alter table private.kundli_jobs add column if not exists next_try_at timestamptz;

create or replace function public.svc_kundli_claim(p_limit int default 20)
returns table (user_id uuid, birth_date date, birth_time time, lat numeric, lng numeric, tz_name text, gender public.gender_t)
language plpgsql security definer set search_path = public as $$
begin
  perform private.require_service();
  return query
  with c as (
    select j.user_id from private.kundli_jobs j
    where (j.status = 'queued' and coalesce(j.next_try_at, '-infinity') <= now())
       or (j.status = 'running' and j.updated_at < now() - interval '5 minutes')
    order by j.queued_at limit p_limit for update skip locked)
  update private.kundli_jobs j set status = 'running', attempts = j.attempts + 1, updated_at = now()
  from c, private.birth_details b, public.profiles p
  where j.user_id = c.user_id and b.user_id = c.user_id and p.id = c.user_id
  returning j.user_id, b.birth_date, b.birth_time, b.lat, b.lng, b.tz_name, p.gender;
end $$;

create or replace function public.svc_kundli_failed(p_user uuid, p_error text) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform private.require_service();
  -- 2, 4, 8 ... minutes, up to about 8 hours in all; then 'failed' until the daily sweep
  update private.kundli_jobs set status = case when attempts >= 9 then 'failed' else 'queued' end,
    next_try_at = now() + make_interval(mins => least(power(2, attempts)::int, 240)),
    last_error = left(p_error, 500), updated_at = now() where user_id = p_user;
end $$;

create or replace function private.kundli_sweep() returns int
language sql security definer set search_path = public as $$
  with s as (update private.kundli_jobs set status = 'queued', attempts = 0, next_try_at = null, updated_at = now()
             where status = 'failed' or (status = 'running' and updated_at < now() - interval '1 hour') returning 1)
  select count(*)::int from s
$$;

create or replace function public.admin_retry_kundli(p_user uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform private.need('users.moderate');
  update private.kundli_jobs set status = 'queued', attempts = 0, next_try_at = null, updated_at = now() where user_id = p_user;
  if not found then raise exception 'no kundli job for this member'; end if;
  perform private.audit('kundli_retry', 'profile', p_user::text, 'Team re-queued the kundli', null, null);
end $$;

select private.lockdown();
