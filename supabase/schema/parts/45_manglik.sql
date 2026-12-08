-- 45 Manglik in three states. The engine already records cancellations (kundli_summary.manglik_reason reads
-- "Mars in house 7 from Lagna, cancelled: Jupiter with or aspecting Mars"); members and families saw only Yes/No.
-- Cards, profiles and the family page now carry manglik_note: null (not Manglik), the reason (Manglik), or the
-- cancellation (Manglik, cancelled). time_approx on the card lets the app say it depends on the exact birth time.
-- Still shown, never a filter (rule 3).

create or replace function private.manglik_note(p_manglik boolean, p_reason text) returns text
language sql immutable set search_path = public as $$
  select case when p_reason is null then null
              when p_manglik then p_reason
              when position('cancelled: ' in p_reason) > 0 then 'cancelled: ' || split_part(p_reason, 'cancelled: ', 2)
              else null end
$$;

create or replace function private.card(p_user uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'id', p.id, 'first_name', p.first_name, 'age', p.age, 'profession', p.profession, 'goal', p.goal, 'tier', p.tier,
    'city', c.name, 'verified', p.selfie_status = 'passed' and not p.selfie_auto, 'diet', p.diet,
    'gunas', cmp.gunas, 'jodi_score', cmp.jodi_score, 'summary', cmp.summary,
    'moon_sign', ks.moon_sign, 'nakshatra', ks.nakshatra, 'manglik', ks.manglik, 'manglik_note', private.manglik_note(ks.manglik, ks.manglik_reason), 'time_approx', public.birth_time_approx(p.id),
    'photos', private.photo_paths(p.id, 3),
    'prompt', (select jsonb_build_object('label', b.label, 'answer', pp.answer) from public.profile_prompts pp
               join public.prompt_bank b on b.key = pp.prompt_key where pp.user_id = p.id order by pp.position limit 1),
    'interests', (select coalesce(jsonb_agg(i.label order by i.id), '[]') from public.profile_interests pi
                  join public.interests i on i.id = pi.interest_id where pi.user_id = p.id),
    'liked_me', exists (select 1 from public.likes l where l.from_user = p.id and l.to_user = auth.uid()),
    -- what Match Intelligence compares: only things the member chose to share on their profile
    'life', jsonb_build_object('drinking', p.drinking, 'smoking', p.smoking, 'kids', p.kids, 'relocate', p.relocate,
      'marriage_timeline', p.marriage_timeline, 'languages', p.languages, 'hometown', p.hometown, 'workout', p.workout,
      'family_setup', p.family_setup, 'career_plan', p.career_plan, 'comm_style', p.comm_style, 'conflict_style', p.conflict_style,
      'weekend_style', p.weekend_style, 'money_style', p.money_style, 'life_values', p.life_values))
  from public.profiles p
  left join public.cities c on c.id = p.city_id
  left join public.kundli_summary ks on ks.user_id = p.id
  left join public.compatibility cmp on cmp.user_a = least(auth.uid(), p.id) and cmp.user_b = greatest(auth.uid(), p.id)
  where p.id = p_user
$$;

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
       'moon_sign', ks.moon_sign, 'nakshatra', ks.nakshatra, 'manglik', ks.manglik, 'manglik_note', private.manglik_note(ks.manglik, ks.manglik_reason), 'time_approx', public.birth_time_approx(p.id),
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

select private.lockdown();
