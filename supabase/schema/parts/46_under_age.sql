-- 46 Under-18 sign-ups. Before: save_birth_details refused an under-18 date, kept nothing, and the same person could
-- type an older year straight away. Now an under-18 date ends the sign-up: everything entered is erased (erase_core,
-- part 44), and only a one-way code of the phone number is kept, until the date they gave makes them 18, so the
-- number can't start again before then. The birth date itself is never stored.
-- save_birth_details returns 'ok' or 'under_age' (it can't raise: a raised error would roll back the erasure).

alter table private.erased_records drop constraint if exists erased_records_kind_check;
alter table private.erased_records add constraint erased_records_kind_check check (kind in ('report_against','tax_kyc','ban','under_age'));

create or replace function private.age_hold(p_phone text) returns boolean
language sql stable security definer set search_path = public as $$
  select p_phone is not null and exists (select 1 from private.erased_records
    where kind = 'under_age' and phone_hash = private.phone_hash(p_phone) and keep_until > now())
$$;

-- a number that gave an under-18 date can't sign up again until that date makes them 18
create or replace function private.tg_profile_age_hold() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_phone text;
begin
  select phone into v_phone from auth.users where id = new.id;
  if private.age_hold(v_phone) then raise exception 'under_age_hold: Likha is for people 18 and older'; end if;
  return new;
end $$;
drop trigger if exists profiles_age_hold on public.profiles;
create trigger profiles_age_hold before insert on public.profiles for each row execute function private.tg_profile_age_hold();

drop function if exists public.save_birth_details(date, time, text, text, numeric, numeric, text, int, boolean);
create function public.save_birth_details(p_date date, p_time time, p_place text, p_place_id text,
  p_lat numeric, p_lng numeric, p_tz text, p_offset_min int, p_approx boolean default false) returns text
language plpgsql security definer set search_path = public as $$
declare v_user uuid := auth.uid(); v_age int; v_phone text; v_min int := greatest(coalesce(public.setting_int('min_age'), 18), 18);
begin
  if v_user is null then raise exception 'not signed in'; end if;
  if p_time is null then raise exception 'birth_time_required'; end if;
  if p_date is null or p_date > current_date or p_date < date '1900-01-01' then raise exception 'birth_date_invalid'; end if;
  v_age := date_part('year', age(current_date, p_date))::int;
  if v_age < v_min then
    select phone into v_phone from auth.users where id = v_user;
    if v_phone is not null then
      insert into private.erased_records (pseudonym, phone_hash, kind, data, keep_until)
      values ('under-age', private.phone_hash(v_phone), 'under_age', '{}', (p_date + make_interval(years => v_min))::timestamptz);
    end if;
    perform private.audit('under_age_signup', 'profile', 'erased', 'Sign-up ended: under 18. Account erased; number held until 18.', null, null, 'system');
    perform private.erase_core(v_user);
    return 'under_age';
  end if;
  if exists (select 1 from private.birth_details where user_id = v_user) then
    raise exception 'birth_details_locked: ask support for a correction';
  end if;
  insert into private.birth_details (user_id, birth_date, birth_time, birth_place, place_id, lat, lng, tz_name, utc_offset_minutes, time_approx)
  values (v_user, p_date, p_time, p_place, p_place_id, p_lat, p_lng, p_tz, p_offset_min, coalesce(p_approx, false));
  update public.profiles set age = v_age where id = v_user;
  return 'ok';
end $$;

select private.lockdown();
