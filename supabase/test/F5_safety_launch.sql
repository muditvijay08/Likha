-- Part 40: launch safety fixes from the reviewer panel.
\set QUIET 1
set client_min_messages = notice;
create or replace function pg_temp.act_as(p uuid, aal text default 'aal1') returns void language plpgsql as $$
begin
  execute 'reset role';
  perform set_config('request.jwt.claim.sub', p::text, false);
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated', 'aal', aal)::text, false);
  execute 'set role authenticated';
end $$;
create or replace function pg_temp.act_as_server() returns void language plpgsql as $$
begin execute 'reset role'; perform set_config('request.jwt.claim.sub', '', false); perform set_config('request.jwt.claims', '{"role":"service_role"}', false); end $$;
create or replace function pg_temp.step(label text, q text) returns void language plpgsql as $$
begin execute q; raise notice 'PASS | %', label; exception when others then raise notice 'FAIL | % -> %', label, sqlerrm; end $$;
create or replace function pg_temp.check(label text, q text) returns void language plpgsql as $$
declare r boolean; begin execute q into r;
  if r then raise notice 'PASS | %', label; else raise notice 'FAIL | % -> returned false', label; end if;
exception when others then raise notice 'FAIL | % -> %', label, sqlerrm; end $$;
create or replace function pg_temp.denied(label text, q text) returns void language plpgsql as $$
begin execute q; raise notice 'FAIL | % -> was allowed', label;
exception when others then raise notice 'PASS | % (blocked: %)', label, left(sqlerrm, 60); end $$;
create or replace function pg_temp.q(sql text) returns jsonb language plpgsql security definer as $f$ declare r jsonb; begin execute 'select to_jsonb(x) from (' || sql || ') x' into r; return r; end $f$;
create or replace function pg_temp.n(sql text) returns bigint language plpgsql security definer as $f$ declare r bigint; begin execute sql into r; return r; end $f$;
do $$ declare f regprocedure; begin
  for f in select p.oid::regprocedure from pg_proc p where p.pronamespace = pg_my_temp_schema() loop execute format('grant execute on function %s to public', f); end loop;
end $$;

select pg_temp.act_as_server();
insert into auth.users (id, phone) values ('f5000000-0000-0000-0000-000000000001','+919857000001'), ('f5000000-0000-0000-0000-000000000002','+919857000002'),
  ('f5000000-0000-0000-0000-000000000003','+919857000003');
insert into public.profiles (id, first_name, gender, show_me) values ('f5000000-0000-0000-0000-000000000001','Tara','woman','{man}'),
  ('f5000000-0000-0000-0000-000000000002','Yash','man','{woman}'), ('f5000000-0000-0000-0000-000000000003','Omar','man','{woman}');
update public.profiles set status = 'active', selfie_status = 'passed', age = 28, city_id = (select id from public.cities where slug = 'jaipur'),
  last_active_at = now() - interval '40 days', created_at = now() - interval '40 days' where id::text like 'f5000000%';
update public.profiles set i_message_first = true where id = 'f5000000-0000-0000-0000-000000000001';
insert into public.matches (id, user_a, user_b) values ('f5a00000-0000-0000-0000-000000000001','f5000000-0000-0000-0000-000000000001','f5000000-0000-0000-0000-000000000002');

\echo ======================= I message first =======================
select pg_temp.act_as('f5000000-0000-0000-0000-000000000002');
select pg_temp.check('Yash sees that Tara goes first', $q$select (public.chat_open('f5a00000-0000-0000-0000-000000000001') ->> 'they_go_first')::boolean$q$);
select pg_temp.denied('Yash cannot send the first message', $q$select public.send_message('f5a00000-0000-0000-0000-000000000001', 'Hi Tara')$q$);
select pg_temp.act_as('f5000000-0000-0000-0000-000000000001');
select pg_temp.step('Tara says hi first', $q$select public.send_message('f5a00000-0000-0000-0000-000000000001', 'Hi Yash')$q$);
select pg_temp.act_as('f5000000-0000-0000-0000-000000000002');
select pg_temp.step('now Yash can reply', $q$select public.send_message('f5a00000-0000-0000-0000-000000000001', 'Hi Tara!')$q$);

\echo ======================= Retries never double =======================
select pg_temp.step('send with a client id', $q$select public.send_message('f5a00000-0000-0000-0000-000000000001', 'Chai?', 'text', null, 'c5000000-0000-0000-0000-000000000001')$q$);
select pg_temp.check('the same send again returns the saved message', $q$select (public.send_message('f5a00000-0000-0000-0000-000000000001', 'Chai?', 'text', null, 'c5000000-0000-0000-0000-000000000001') ->> 'duplicate')::boolean$q$);
select pg_temp.check('only one copy is stored', $q$select pg_temp.n('select count(*) from public.messages where body = ''Chai?''') = 1$q$);

\echo ======================= Photos and voice notes after 3 messages each =======================
select pg_temp.denied('a photo this early is refused', $q$select public.send_message('f5a00000-0000-0000-0000-000000000001', null, 'image', 'f5000000-0000-0000-0000-000000000002/f5a00000-0000-0000-0000-000000000001/p.jpg')$q$);
select pg_temp.check('chat says photos aren''t open yet', $q$select not (public.chat_open('f5a00000-0000-0000-0000-000000000001') ->> 'media_ok')::boolean$q$);
select public.send_message('f5a00000-0000-0000-0000-000000000001', 'Message ' || g) from generate_series(1, 2) g;
select pg_temp.act_as('f5000000-0000-0000-0000-000000000001');
select public.send_message('f5a00000-0000-0000-0000-000000000001', 'Reply ' || g) from generate_series(1, 2) g;
select pg_temp.check('after 3 each, photos are open', $q$select (public.chat_open('f5a00000-0000-0000-0000-000000000001') ->> 'media_ok')::boolean$q$);
select pg_temp.step('and a photo goes through', $q$select public.send_message('f5a00000-0000-0000-0000-000000000001', null, 'image', 'f5000000-0000-0000-0000-000000000001/f5a00000-0000-0000-0000-000000000001/p.jpg')$q$);

\echo ======================= Early-message filter =======================
select pg_temp.act_as_server();
insert into public.matches (id, user_a, user_b) values ('f5a00000-0000-0000-0000-000000000002','f5000000-0000-0000-0000-000000000002','f5000000-0000-0000-0000-000000000003');
select pg_temp.act_as('f5000000-0000-0000-0000-000000000003');
select pg_temp.check('spaced number 98290 12345 is held', $q$select (public.send_message('f5a00000-0000-0000-0000-000000000002', 'mera number 98290 12345') ->> 'held')::boolean$q$);
select pg_temp.check('dashed number is held', $q$select (public.send_message('f5a00000-0000-0000-0000-000000000002', 'call 98-290-12-345') ->> 'held')::boolean$q$);
select pg_temp.check('UPI id is held', $q$select (public.send_message('f5a00000-0000-0000-0000-000000000002', 'bhej do omar.k@okaxis') ->> 'held')::boolean$q$);
select pg_temp.check('insta handle is held', $q$select (public.send_message('f5a00000-0000-0000-0000-000000000002', 'insta pe add karo @omar.k_jpr') ->> 'held')::boolean$q$);
select pg_temp.check('wa.me link is held', $q$select (public.send_message('f5a00000-0000-0000-0000-000000000002', 'wa.me/919829012345') ->> 'held')::boolean$q$);
select pg_temp.check('blocked phrase without spaces is held', $q$select (public.send_message('f5a00000-0000-0000-0000-000000000002', 'paytmmebhejo yaar') ->> 'held')::boolean$q$);
select pg_temp.check('an ordinary message is not', $q$select not (public.send_message('f5a00000-0000-0000-0000-000000000002', 'Weekend plans? Maybe 2 hours at Jawahar Kala Kendra') ->> 'held')::boolean$q$);

\echo ======================= Read receipts =======================
select pg_temp.act_as_server();
update public.profiles set read_receipts = false where id = 'f5000000-0000-0000-0000-000000000002';
select pg_temp.act_as('f5000000-0000-0000-0000-000000000002');
select pg_temp.step('Yash (receipts off) opens the chat', $q$select public.mark_read('f5a00000-0000-0000-0000-000000000001')$q$);
select pg_temp.act_as('f5000000-0000-0000-0000-000000000001');
select pg_temp.check('Tara never sees "Seen" on her messages', $q$select bool_and((m ->> 'read_at') is null) from jsonb_array_elements(public.chat_open('f5a00000-0000-0000-0000-000000000001') -> 'messages') m where (m ->> 'mine')::boolean$q$);

\echo ======================= Active members stay in Discover =======================
select pg_temp.act_as('f5000000-0000-0000-0000-000000000003');
select pg_temp.check('Omar (signed up 40 days ago) was hidden as inactive', $q$select pg_temp.n('select count(*) from public.profiles where id = ''f5000000-0000-0000-0000-000000000003'' and last_active_at < now() - interval ''30 days''') = 0$q$);
select pg_temp.step('Omar opens the app', $q$select public.touch_active()$q$);
select pg_temp.act_as('f5000000-0000-0000-0000-000000000001');
select pg_temp.check('Tara now sees Omar in Discover', $q$select exists (select 1 from public.discover(20, 0) d where d.first_name = 'Omar')$q$);
select pg_temp.act_as_server();
update public.cities set status = 'waitlist' where slug = 'jaipur';
select pg_temp.act_as('f5000000-0000-0000-0000-000000000001');
select pg_temp.check('nobody in a city that isn''t live is shown', $q$select not exists (select 1 from public.discover(20, 0) d where d.first_name = 'Omar')$q$);
select pg_temp.act_as_server();
update public.cities set status = 'live' where slug = 'jaipur';

\echo ======================= Unmatch ends dates and family pages =======================
select pg_temp.act_as_server();
insert into public.date_plans (id, match_id, proposer, idea, place, starts_at, status) values
  ('d5000000-0000-0000-0000-000000000001','f5a00000-0000-0000-0000-000000000001','f5000000-0000-0000-0000-000000000001','Chai','Tapri, C-Scheme', now() + interval '20 hours','accepted');
insert into public.family_shares (id, owner, subject, token, status) values
  ('fa500000-0000-0000-0000-000000000001','f5000000-0000-0000-0000-000000000001','f5000000-0000-0000-0000-000000000002','tok-f5-1','active');
select pg_temp.act_as('f5000000-0000-0000-0000-000000000002');
select pg_temp.check('Yash sees the family page about him and can stop it', $q$select jsonb_array_length(public.my_family_shares() -> 'about_me') = 1$q$);
select pg_temp.check('the family page opens while they are matched', $q$select public.family_view('tok-f5-1') is not null$q$);
select pg_temp.step('Yash unmatches', $q$select public.unmatch('f5a00000-0000-0000-0000-000000000001')$q$);
select pg_temp.check('the date is cancelled', $q$select pg_temp.n('select count(*) from public.date_plans where id = ''d5000000-0000-0000-0000-000000000001'' and status = ''cancelled''') = 1$q$);
select pg_temp.check('the family page is revoked and no longer opens', $q$select public.family_view('tok-f5-1') is null and pg_temp.n('select count(*) from public.family_shares where status = ''revoked''') = 1$q$);
select pg_temp.act_as_server();
select pg_temp.check('no reminder goes out for the cancelled date', $q$select (private.date_tick() ->> 'reminders')::int = 0$q$);

\echo ======================= Under-18 reports =======================
select pg_temp.act_as('f5000000-0000-0000-0000-000000000001');
select pg_temp.step('Tara reports Omar (no match) as under 18', $q$select public.report_user('f5000000-0000-0000-0000-000000000003', 'under_18', 'looks young')$q$);
select pg_temp.check('a stranger''s report does not hide him', $q$select pg_temp.n('select count(*) from public.profiles where id = ''f5000000-0000-0000-0000-000000000003'' and status = ''active''') = 1$q$);
select pg_temp.act_as('f5000000-0000-0000-0000-000000000002');
select pg_temp.step('Yash (matched with Omar) reports him as under 18', $q$select public.report_user('f5000000-0000-0000-0000-000000000003', 'under_18', 'said he is in class 11')$q$);
select pg_temp.check('a match''s report hides him at once', $q$select pg_temp.n('select count(*) from public.profiles where id = ''f5000000-0000-0000-0000-000000000003'' and status = ''under_review''') = 1$q$);
select pg_temp.act_as_server();
insert into auth.users (id, phone) values ('f5000000-0000-0000-0000-0000000000a1','+919857000091');
insert into public.profiles (id, first_name, gender) values ('f5000000-0000-0000-0000-0000000000a1','Mod','woman');
insert into public.team_members (user_id, name, role) values ('f5000000-0000-0000-0000-0000000000a1','Mod','safety');
select pg_temp.act_as('f5000000-0000-0000-0000-0000000000a1', 'aal2');
select pg_temp.step('the team dismisses the report', $q$select public.admin_resolve_report((select id from public.reports where hid_profile), 'dismissed', 'ID checked, 28')$q$);
select pg_temp.act_as_server();
select pg_temp.check('the profile is restored', $q$select pg_temp.n('select count(*) from public.profiles where id = ''f5000000-0000-0000-0000-000000000003'' and status = ''active''') = 1$q$);

\echo ======================= Date safety and consents: only your own =======================
select pg_temp.act_as('f5000000-0000-0000-0000-000000000003');
select pg_temp.denied('Omar cannot log a date share on someone else''s match', $q$insert into public.date_shares (user_id, match_id, place, starts_at, checkin_at) values (auth.uid(), 'f5a00000-0000-0000-0000-000000000001', 'x', now(), now() + interval '2 hours')$q$);
select pg_temp.step('Omar gives a consent', $q$insert into public.user_consents (user_id, consent_key, version, granted, granted_at) values (auth.uid(), 'marketing', '1.0', true, '2020-01-01')$q$);
select pg_temp.check('...dated now, not backdated', $q$select pg_temp.n('select count(*) from public.user_consents where user_id = ''f5000000-0000-0000-0000-000000000003'' and granted_at > now() - interval ''1 minute''') = 1$q$);
select pg_temp.step('Omar withdraws it', $q$update public.user_consents set withdrawn_at = now(), granted_at = '2020-01-01' where user_id = auth.uid() and consent_key = 'marketing'$q$);
select pg_temp.check('withdrawn, original date kept', $q$select pg_temp.n('select count(*) from public.user_consents where consent_key = ''marketing'' and user_id = ''f5000000-0000-0000-0000-000000000003'' and withdrawn_at is not null and granted_at > now() - interval ''1 minute''') = 1$q$);

\echo ======================= Push queue and kundli retries =======================
select pg_temp.act_as_server();
update public.notification_prefs set new_likes = false where user_id = 'f5000000-0000-0000-0000-000000000001';
insert into public.notifications (user_id, type, title, body, channel) select 'f5000000-0000-0000-0000-000000000001', 'like', 'x', 'like ' || g, 'push' from generate_series(1, 600) g;
insert into public.notifications (user_id, type, title, body, channel) values ('f5000000-0000-0000-0000-000000000002', 'checkin', 'All okay?', 'tap', 'push');
select pg_temp.check('600 pushes that can never go out don''t block the safety one', $q$select public.svc_push_outbox(500)::text like '%All okay?%'$q$);
select pg_temp.check('...and they are marked suppressed', $q$select pg_temp.n('select count(*) from public.notifications where data ->> ''push'' = ''suppressed''') = 600$q$);
insert into private.birth_details (user_id, birth_date, birth_time, birth_place, lat, lng, tz_name, utc_offset_minutes) values ('f5000000-0000-0000-0000-000000000003', '1996-01-01', '10:00', 'Jaipur', 26.9, 75.8, 'Asia/Kolkata', 330) on conflict do nothing;
select public.svc_kundli_claim(5);
select public.svc_kundli_failed('f5000000-0000-0000-0000-000000000003', 'engine asleep');
select pg_temp.check('a failed kundli waits before the next try', $q$select pg_temp.n('select count(*) from private.kundli_jobs where user_id = ''f5000000-0000-0000-0000-000000000003'' and status = ''queued'' and next_try_at > now()') = 1$q$);
select pg_temp.check('and isn''t picked up again straight away', $q$select not exists (select 1 from public.svc_kundli_claim(5) c where c.user_id = 'f5000000-0000-0000-0000-000000000003')$q$);
update private.kundli_jobs set status = 'failed' where user_id = 'f5000000-0000-0000-0000-000000000003';
select pg_temp.check('the daily sweep re-queues failed kundlis', $q$select private.kundli_sweep() >= 1$q$);

\echo ======================= Part 41: urgent alerts =======================
select pg_temp.act_as_server();
delete from private.safety_alerts;
select pg_temp.act_as('f5000000-0000-0000-0000-000000000001');
select pg_temp.step('Tara reports Yash for an unsafe meeting', $q$select public.report_user('f5000000-0000-0000-0000-000000000002', 'unsafe_meeting', 'followed me home')$q$);
select pg_temp.act_as_server();
select pg_temp.check('the team is alerted straight away', $q$select pg_temp.n('select count(*) from private.safety_alerts where kind = ''urgent_report'' and audience = ''team''') = 1$q$);
insert into public.trusted_contacts (id, user_id, name, phone, relation) values ('7c500000-0000-0000-0000-000000000001', 'f5000000-0000-0000-0000-000000000001', 'Didi', '+919414000001', 'sister');
insert into public.date_shares (id, user_id, place, starts_at, checkin_at, contact_ids) values
  ('d5500000-0000-0000-0000-000000000001', 'f5000000-0000-0000-0000-000000000001', 'Tapri, C-Scheme', now() - interval '30 minutes', now() + interval '1 hour', array['7c500000-0000-0000-0000-000000000001'::uuid]);
select pg_temp.act_as('f5000000-0000-0000-0000-000000000001');
select pg_temp.step('Tara presses SOS during her shared date', $q$select public.sos_start(null, 26.9, 75.8, false)$q$);
select pg_temp.act_as_server();
select pg_temp.check('the team hears about the SOS', $q$select pg_temp.n('select count(*) from private.safety_alerts where kind = ''sos''') = 1$q$);
select pg_temp.check('...and Didi''s SMS is queued instead of being cancelled', $q$select pg_temp.n('select count(*) from private.safety_alerts where kind = ''share_help'' and audience = ''contacts'' and payload -> ''contacts'' -> 0 ->> ''phone'' = ''+919414000001''') = 1$q$);
select pg_temp.check('the worker claims contacts first', $q$select public.svc_safety_alerts_claim(1) -> 0 ->> 'audience' = 'contacts'$q$);
select public.svc_safety_alert_done((select id from private.safety_alerts where audience = 'contacts' limit 1), false, 'MSG91 down');
select pg_temp.check('a failed SMS is kept for a retry', $q$select pg_temp.n('select count(*) from private.safety_alerts where audience = ''contacts'' and sent_at is null and failed_at is null and next_try_at > now()') = 1$q$);
update private.safety_alerts set attempts = 6 where audience = 'contacts';
select public.svc_safety_alert_done((select id from private.safety_alerts where audience = 'contacts' limit 1), false, 'MSG91 down');
select pg_temp.check('after 6 tries it shows as failed for the team', $q$select pg_temp.n('select count(*) from private.safety_alerts where failed_at is not null') = 1$q$);
select pg_temp.act_as('f5000000-0000-0000-0000-0000000000a1', 'aal2');
select pg_temp.check('Admin sees the failed alert and the urgent case', $q$select (s ->> 'alerts_failed')::int = 1 and (s ->> 'urgent_open')::int >= 1 and (s ->> 'sos_live')::int = 1 from (select public.admin_safety_now() s) x$q$);
select pg_temp.step('the team marks it handled by phone', $q$select public.admin_safety_alert_handled(pg_temp.n('select id from private.safety_alerts where failed_at is not null'), 'Called Didi, Tara is safe')$q$);

\echo ======================= Part 42: money =======================
select pg_temp.act_as_server();
insert into auth.users (id, phone) values ('f5000000-0000-0000-0000-0000000000b1','+919857000092');
insert into public.profiles (id, first_name, gender) values ('f5000000-0000-0000-0000-0000000000b1','Fin','woman');
insert into public.team_members (user_id, name, role) values ('f5000000-0000-0000-0000-0000000000b1','Fin','owner');
-- an order at ₹499 for 600 credits; the pack is changed while Tara pays
select public.svc_create_payment('f5000000-0000-0000-0000-000000000001', 'pack', 'best', 49900, 'f5_order_1');
update public.credit_packs set price_paise = 59900, credits = 700 where id = 'best';
select public.svc_record_payment('f5_order_1', 'f5_pay_1', 'captured', 'upi', 49900, '{}');
select pg_temp.check('a price change mid-payment: Tara still gets the 600 credits she paid for', $q$select pg_temp.n('select credits_snapshot from public.payments where razorpay_payment_id = ''f5_pay_1'' and credited') = 600$q$);
update public.credit_packs set price_paise = 49900, credits = 600 where id = 'best';
select pg_temp.check('a test-mode payment gets a TEST reference, not a GST invoice number', $q$select pg_temp.n('select count(*) from public.payments where razorpay_payment_id = ''f5_pay_1'' and invoice_no like ''TEST-%''') = 1$q$);
-- Razorpay says it was refunded in full
select public.svc_record_payment('f5_order_1', 'f5_pay_1', 'refunded', 'upi', 49900, '{"amount_refunded": 49900}');
select pg_temp.check('a bank refund takes back the 600 credits', $q$select pg_temp.n('select clawed_credits from public.payments where razorpay_payment_id = ''f5_pay_1''') = 600$q$);
-- the same refund event arrives again
select public.svc_record_payment('f5_order_1', 'f5_pay_1', 'refunded', 'upi', 49900, '{"amount_refunded": 49900}');
select pg_temp.check('...nothing more is taken: still 600 taken in all', $q$select pg_temp.n('select clawed_credits from public.payments where razorpay_payment_id = ''f5_pay_1''') = 600$q$);

select pg_temp.act_as('f5000000-0000-0000-0000-0000000000b1', 'aal2');
select pg_temp.denied('nobody refunds their own account', $q$select public.team_refund('f5000000-0000-0000-0000-0000000000b1', 'credits', 'oops', 10)$q$);
select pg_temp.denied('nobody adjusts their own credits', $q$select public.admin_adjust_credits('f5000000-0000-0000-0000-0000000000b1', 50, 'me')$q$);
select pg_temp.step('a 5,000-credit refund with a tiny paise figure', $q$select public.team_refund('f5000000-0000-0000-0000-000000000001', 'credits', 'Goodwill', 5000, 100)$q$);
select pg_temp.check('...still waits for a second approver (value comes from the credits)', $q$select pg_temp.n('select count(*) from public.refunds where credits = 5000 and status = ''awaiting_second_approval''') = 1$q$);
select pg_temp.step('adjust +20 with a key', $q$select public.admin_adjust_credits('f5000000-0000-0000-0000-000000000002', 20, 'Sorry for the wait', 'dlg-1')$q$);
select pg_temp.step('the double click sends the same key', $q$select public.admin_adjust_credits('f5000000-0000-0000-0000-000000000002', 20, 'Sorry for the wait', 'dlg-1')$q$);
select pg_temp.check('...added once', $q$select pg_temp.n('select count(*) from public.credit_ledger where idempotency_key = ''adj:dlg-1''') = 1$q$);

\echo ======================= Part 42: payouts, gifts, retention =======================
select pg_temp.act_as_server();
insert into public.cupids (user_id, terms_version) values ('f5000000-0000-0000-0000-000000000003', 'v1') on conflict do nothing;
insert into public.cupid_payouts (id, cupid_id, gross_paise, net_paise, tds_rate_pct, fy, status) values
  ('c5500000-0000-0000-0000-000000000001', 'f5000000-0000-0000-0000-000000000003', 50000, 50000, 0, '2026-27', 'processing');
select public.svc_cupid_payout_result('c5500000-0000-0000-0000-000000000001', false, null, null, 'timed out', false);
select pg_temp.check('a timeout leaves the payout processing (never failed, so never paid twice)', $q$select pg_temp.n('select count(*) from public.cupid_payouts where id = ''c5500000-0000-0000-0000-000000000001'' and status = ''processing''') = 1$q$);
select public.svc_cupid_payout_result('c5500000-0000-0000-0000-000000000001', true, 'pout_1', 'UTR1');
select pg_temp.check('RazorpayX "processed" settles it as paid', $q$select pg_temp.n('select count(*) from public.cupid_payouts where id = ''c5500000-0000-0000-0000-000000000001'' and status = ''paid''') = 1$q$);

select pg_temp.act_as('f5000000-0000-0000-0000-000000000002');
select pg_temp.denied('a gift can''t be scheduled more than 6 months ahead', $q$select public.send_gift('Maa', '+919414000009', 'full_report', null, current_date + 200)$q$);
select pg_temp.act_as_server();
select pg_temp.denied('settings can''t set audit retention below 3 years', $q$update public.app_settings set value = '{"audit_years":0}' where key = 'retention'$q$);

\echo ======================= Part 43: companion safety =======================
select pg_temp.act_as_server();
delete from private.safety_alerts;
select public.svc_saathi_flag('f5000000-0000-0000-0000-000000000002', 'crisis');
select public.svc_saathi_flag('f5000000-0000-0000-0000-000000000002', 'crisis');
select pg_temp.check('a crisis message alerts the team once (not on every message)', $q$select pg_temp.n('select count(*) from private.safety_alerts where kind = ''crisis''') = 1$q$);
insert into public.saathi_settings (user_id, romance) values ('f5000000-0000-0000-0000-000000000003', 'romantic') on conflict (user_id) do update set romance = 'romantic';
select public.svc_saathi_flag('f5000000-0000-0000-0000-000000000003', 'minor');
select pg_temp.check('a possible minor: romance is turned off and the team is asked to check the age', $q$select pg_temp.n('select count(*) from public.saathi_settings where user_id = ''f5000000-0000-0000-0000-000000000003'' and romance = ''off''') = 1 and pg_temp.n('select count(*) from private.safety_alerts where kind = ''minor_signal''') = 1$q$);
select pg_temp.check('the gateway is told', $q$select (public.svc_saathi_context('f5000000-0000-0000-0000-000000000003', 'chandni') ->> 'minor_flag')::boolean$q$);
update public.saathi_settings set romance = 'flirty' where user_id = 'f5000000-0000-0000-0000-000000000003';
select pg_temp.check('romance can''t be turned back on while flagged', $q$select pg_temp.n('select count(*) from public.saathi_settings where user_id = ''f5000000-0000-0000-0000-000000000003'' and romance = ''off''') = 1$q$);
select pg_temp.act_as('f5000000-0000-0000-0000-000000000003');
select pg_temp.step('the member tries to clear the flag', $q$update public.profiles set minor_flag_at = null where id = auth.uid()$q$);
select pg_temp.act_as_server();
select pg_temp.check('...the flag stays', $q$select pg_temp.n('select count(*) from public.profiles where id = ''f5000000-0000-0000-0000-000000000003'' and minor_flag_at is not null') = 1$q$);
select pg_temp.act_as('f5000000-0000-0000-0000-0000000000a1', 'aal2');
select pg_temp.step('the team checks the age and clears it', $q$select public.admin_clear_minor_flag('f5000000-0000-0000-0000-000000000003', 'Saw ID on a video call: 28')$q$);

\echo ======================= Part 44: privacy =======================
select pg_temp.act_as('f5000000-0000-0000-0000-000000000002');
select pg_temp.step('Yash asks for his data', $q$select public.request_my_data()$q$);
select pg_temp.check('...asking twice gives the same request', $q$select public.request_my_data() = public.request_my_data()$q$);
select pg_temp.act_as_server();
select pg_temp.check('the worker picks it up', $q$select jsonb_array_length(public.svc_exports_due(5)) = 1$q$);
select pg_temp.check('the file has his phone, trusted contacts, Check With Anyone and who we share with', $q$select e ? 'phone' and e ? 'trusted_contacts' and e ? 'check_with_anyone' and jsonb_array_length(e -> 'shared_with') >= 4 from (select public.svc_export_json('f5000000-0000-0000-0000-000000000002') e) x$q$);
select public.svc_export_done((select id from public.data_requests where kind = 'export' and user_id = 'f5000000-0000-0000-0000-000000000002'), 'f5000000-0000-0000-0000-000000000002/x.json');
select pg_temp.act_as('f5000000-0000-0000-0000-000000000002');
select pg_temp.check('Settings shows the file for 7 days', $q$select (e ->> 'path') is not null and (e ->> 'status') = 'resolved' from (select public.my_data_export() e) x$q$);

select pg_temp.act_as_server();
select private.add_credits('f5000000-0000-0000-0000-000000000001', 200, 'bonus', 'test', null, 'f5-crush-credits');
select pg_temp.act_as('f5000000-0000-0000-0000-000000000001');
select pg_temp.denied('a required consent can''t be withdrawn (delete the account instead)', $q$select public.withdraw_consent('birth_matching')$q$);
insert into public.user_consents (user_id, consent_key, version, granted) values (auth.uid(), 'marketing', '1.0', true);
select pg_temp.step('Tara withdraws marketing', $q$select public.withdraw_consent('marketing')$q$);
select pg_temp.check('...recorded and offers turned off', $q$select (select withdrawn_at is not null from public.user_consents where user_id = auth.uid() and consent_key = 'marketing')$q$);
select pg_temp.denied('Check With Anyone needs the confirm box', $q$select public.create_crush_check('Meena', '9784011111', 'crush', '1996-01-01')$q$);
select pg_temp.denied('...and adults only', $q$select public.create_crush_check('Meena', '9784011111', 'crush', current_date - 6000, true)$q$);
select pg_temp.step('with both', $q$select public.create_crush_check('Meena Kumari Sharma', '9784011111', 'crush', '1996-01-01', true)$q$);
select pg_temp.check('...only her first name is kept, with the confirmation', $q$select exists (select 1 from public.crush_checks where invite_name = 'Meena' and confirmed_at is not null)$q$);
select pg_temp.act_as_server();
update public.crush_checks set expires_at = now() - interval '1 minute' where invite_name = 'Meena';
select private.expire_crush_checks();
select pg_temp.check('when the link expires her name and phone hash go', $q$select exists (select 1 from public.crush_checks where invite_name = '(removed)' and invite_phone_hash is null)$q$);

-- erasure: Omar has a payment, a report against him, trusted contacts, companion memories and a match
insert into public.payments (user_id, item_type, item_key, amount_paise, status, razorpay_order_id) values ('f5000000-0000-0000-0000-000000000003', 'pack', 'best', 49900, 'captured', 'f5_erase_order');
insert into public.saathi_memories (user_id, body, source) values ('f5000000-0000-0000-0000-000000000003', 'Likes chai', 'added');
insert into public.trusted_contacts (user_id, name, phone, relation) values ('f5000000-0000-0000-0000-000000000003', 'Bhai', '+919414000077', 'brother');
update public.profiles set status = 'banned' where id = 'f5000000-0000-0000-0000-000000000003';
select pg_temp.check('erase Omar', $q$select (private.erase_core('f5000000-0000-0000-0000-000000000003') ->> 'pseudonym') like 'erased-%'$q$);
select pg_temp.check('his login and profile are gone', $q$select not exists (select 1 from auth.users where id = 'f5000000-0000-0000-0000-000000000003') and not exists (select 1 from public.profiles where id = 'f5000000-0000-0000-0000-000000000003')$q$);
select pg_temp.check('companion memories, contacts and matches went with it', $q$select not exists (select 1 from public.saathi_memories where user_id = 'f5000000-0000-0000-0000-000000000003') and not exists (select 1 from public.trusted_contacts where user_id = 'f5000000-0000-0000-0000-000000000003') and not exists (select 1 from public.matches where 'f5000000-0000-0000-0000-000000000003' in (user_a, user_b))$q$);
select pg_temp.check('the payment is kept for GST, without his name', $q$select exists (select 1 from public.payments where razorpay_order_id = 'f5_erase_order' and user_id = '00000000-0000-0000-0000-00000000dead')$q$);
select pg_temp.check('reports against him are kept, pseudonymised, and the ban sticks to his number', $q$select pg_temp.n('select count(*) from private.erased_records where kind in (''report_against'',''ban'')') >= 2$q$);
select pg_temp.check('his files are queued for removal', $q$select pg_temp.n('select count(*) from private.storage_purge where user_id = ''f5000000-0000-0000-0000-000000000003''') = 1$q$);
select pg_temp.denied('he can''t sign straight back up with the same number', $q$insert into auth.users (id, phone) values ('f5000000-0000-0000-0000-0000000000c3', '+919857000003'); insert into public.profiles (id, first_name, gender) values ('f5000000-0000-0000-0000-0000000000c3', 'Omar', 'man')$q$);

\echo ======================= Manglik in three states (part 45) =======================
select pg_temp.act_as_server();
insert into public.kundli_summary (user_id, lagna, moon_sign, nakshatra, pada, nakshatra_index, moon_sign_index, venus_sign_index, manglik, manglik_reason, engine_version) values
  ('f5000000-0000-0000-0000-000000000001', 'Aries', 'Leo', 'Magha', 1, 9, 4, 3, false, 'Mars in house 7 from Lagna, cancelled: Jupiter with or aspecting Mars', 't'),
  ('f5000000-0000-0000-0000-000000000002', 'Aries', 'Leo', 'Magha', 1, 9, 4, 3, true, 'Mars in house 8 from Lagna', 't')
on conflict (user_id) do update set manglik = excluded.manglik, manglik_reason = excluded.manglik_reason;
select pg_temp.check('a cancelled Manglik is told apart from not Manglik', $q$select private.manglik_note(false, 'Mars in house 7 from Lagna, cancelled: Jupiter with or aspecting Mars') = 'cancelled: Jupiter with or aspecting Mars'$q$);
select pg_temp.check('not Manglik has no note', $q$select private.manglik_note(false, null) is null$q$);
select pg_temp.check('Manglik carries where Mars sits', $q$select private.manglik_note(true, 'Mars in house 8 from Lagna') = 'Mars in house 8 from Lagna'$q$);
select pg_temp.check('the card carries the cancellation and whether the birth time is approximate', $q$select (private.card('f5000000-0000-0000-0000-000000000001') ->> 'manglik_note') = 'cancelled: Jupiter with or aspecting Mars' and (private.card('f5000000-0000-0000-0000-000000000001') ? 'time_approx')$q$);

\echo ======================= Under-18 sign-ups (part 46) =======================
select pg_temp.act_as_server();
insert into auth.users (id, phone) values ('f5000000-0000-0000-0000-00000000c0c1', '+919857000099');
insert into public.profiles (id, first_name, gender) values ('f5000000-0000-0000-0000-00000000c0c1', 'Kid', 'man');
select pg_temp.act_as('f5000000-0000-0000-0000-00000000c0c1');
select pg_temp.check('an under-18 birth date ends the sign-up', $q$select public.save_birth_details((current_date - interval '15 years')::date, '10:00', 'Jaipur', 'x', 26.9, 75.7, 'Asia/Kolkata', 330) = 'under_age'$q$);
select pg_temp.act_as_server();
select pg_temp.check('everything they entered is erased', $q$select not exists (select 1 from auth.users where id = 'f5000000-0000-0000-0000-00000000c0c1') and not exists (select 1 from public.profiles where id = 'f5000000-0000-0000-0000-00000000c0c1')$q$);
select pg_temp.check('only a code of the number is kept, until they turn 18, never the date', $q$select exists (select 1 from private.erased_records where kind = 'under_age' and phone_hash = private.phone_hash('+919857000099') and keep_until::date = current_date + interval '3 years' and data = '{}')$q$);
select pg_temp.denied('the same number can''t start again with an older year', $q$insert into auth.users (id, phone) values ('f5000000-0000-0000-0000-00000000c0c2', '+919857000099'); insert into public.profiles (id, first_name, gender) values ('f5000000-0000-0000-0000-00000000c0c2', 'Kid', 'man')$q$);
select pg_temp.act_as('f5000000-0000-0000-0000-000000000002');
select pg_temp.check('an adult''s birth details save as before', $q$select public.save_birth_details('1996-05-01', '07:30', 'Jaipur', 'x', 26.9, 75.7, 'Asia/Kolkata', 330) in ('ok')$q$);
select pg_temp.denied('a date in the future is refused', $q$select public.save_birth_details((current_date + 1), '07:30', 'Jaipur', 'x', 26.9, 75.7, 'Asia/Kolkata', 330)$q$);

\echo ======================= Part 48: review fixes =======================
-- payments never move backwards; a second capture is flagged, not an error
select pg_temp.act_as_server();
select public.svc_create_payment('f5000000-0000-0000-0000-000000000002', 'pack', 'best', 49900, 'f5_order_48');
select public.svc_record_payment('f5_order_48', 'f5_pay_48', 'captured', 'upi', 49900, '{}');
select public.svc_record_payment('f5_order_48', 'f5_pay_48', 'authorized', 'upi', 49900, '{}');
select pg_temp.check('a late "authorized" event leaves the payment captured', $q$select status = 'captured' from public.payments where razorpay_order_id = 'f5_order_48'$q$);
select pg_temp.step('a second capture on the same order does not error', $q$select public.svc_record_payment('f5_order_48', 'f5_pay_48b', 'captured', 'upi', 49900, '{}')$q$);
select pg_temp.check('...it is flagged for a refund and credited only once', $q$select needs_review and review_reason like '%second payment%' and pg_temp.n('select count(*) from public.credit_ledger where idempotency_key like ''pay:f5_pay_48%''') = 1 from public.payments where razorpay_order_id = 'f5_order_48'$q$);

-- payouts wait for a verified UPI ID
insert into public.cupids (user_id, terms_version) values ('f5000000-0000-0000-0000-000000000002', 'v1') on conflict do nothing;
insert into private.cupid_kyc (cupid_id, legal_name, pan, upi_id, resident_india, status) values ('f5000000-0000-0000-0000-000000000002', 'Tara K', 'ABCDE1234F', 'tara@okicici', true, 'submitted')
  on conflict (cupid_id) do update set status = 'submitted', upi_id = 'tara@okicici';
insert into public.cupid_payouts (id, cupid_id, gross_paise, net_paise, tds_rate_pct, fy, status) values
  ('c5500000-0000-0000-0000-000000000048', 'f5000000-0000-0000-0000-000000000002', 50000, 50000, 0, '2026-27', 'approved');
select pg_temp.check('an approved payout to a changed, unverified UPI ID is not sent', $q$select not exists (select 1 from public.svc_cupid_payouts_to_send(50) x where x.payout_id = 'c5500000-0000-0000-0000-000000000048')$q$);
update private.cupid_kyc set status = 'verified' where cupid_id = 'f5000000-0000-0000-0000-000000000002';
select pg_temp.check('once the team verifies it, the payout goes out', $q$select exists (select 1 from public.svc_cupid_payouts_to_send(50) x where x.payout_id = 'c5500000-0000-0000-0000-000000000048')$q$);

-- verified badge: making another photo the main one asks for a fresh check
update public.profiles set selfie_status = 'passed', status = 'active' where id = 'f5000000-0000-0000-0000-000000000002';
insert into public.photos (user_id, storage_path, position, moderation_status) values
  ('f5000000-0000-0000-0000-000000000002', 'f5000000-0000-0000-0000-000000000002/m1.jpg', 1, 'approved'),
  ('f5000000-0000-0000-0000-000000000002', 'f5000000-0000-0000-0000-000000000002/m2.jpg', 2, 'approved')
  on conflict do nothing;
update public.profiles set selfie_status = 'passed' where id = 'f5000000-0000-0000-0000-000000000002';
select pg_temp.act_as('f5000000-0000-0000-0000-000000000002');
update public.photos set position = 6 where user_id = auth.uid() and position = 1;
update public.photos set position = 1 where user_id = auth.uid() and position = 2;
select pg_temp.act_as_server();
select pg_temp.check('swapping photos so a new face is first sends the badge back for review', $q$select selfie_status = 'manual_review' from public.profiles where id = 'f5000000-0000-0000-0000-000000000002'$q$);
