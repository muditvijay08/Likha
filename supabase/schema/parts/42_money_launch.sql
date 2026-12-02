-- 42 Money fixes from the reviewer panel (Dec 2026).
--  1. Each payment keeps what it bought (credits, label) and the mode (test/live) from the moment of the order. A price change
--     while someone is paying no longer leaves them charged without credits; a real amount mismatch is flagged, never raised.
--  2. A payment only counts in the mode it was made in (a late test payment after going live buys nothing); test payments take no invoice number.
--  3. Bank refunds (and Razorpay refunds) take back the credits from that pack, as far as the balance allows; a refunded
--     subscription ends.
--  4. Credit refunds can't dodge the second approver; nobody refunds, adjusts or pays out to their own account;
--     credit adjustments take an idempotency key so a double click can't add twice.
--  5. Cupid payouts: an unclear RazorpayX answer (timeout, 5xx, not JSON) leaves the payout "processing" to be settled later,
--     never "failed"; a late "processed" settles it as paid; a reversal releases the earnings.
--  6. Gifts open within 30 days of their delivery date (max 180 days ahead); unopened gifts are refunded daily.
--  7. Retention can't erase the audit log or safety history early (floors: 3 years, 3 years, 30 days).
--  8. Payments can't go live while the company details or grievance officer are placeholders.

-- ------------------------------------------------------------------ 1-3 payments
alter table public.payments add column if not exists credits_snapshot int;
alter table public.payments add column if not exists label_snapshot text;
alter table public.payments add column if not exists mode text check (mode in ('test','live'));
alter table public.payments add column if not exists needs_review boolean not null default false;
alter table public.payments add column if not exists review_reason text;
alter table public.payments add column if not exists clawed_credits int not null default 0;

create or replace function public.svc_create_payment(p_user uuid, p_type text, p_key text, p_amount_paise int, p_order_id text) returns uuid
language plpgsql security definer set search_path = public as $$
declare v_price int; v_credits int; v_label text; v_id uuid;
begin
  perform private.require_service();
  if p_type = 'pack' then select price_paise, credits, label into v_price, v_credits, v_label from public.credit_packs where id = p_key and active;
  elsif p_type = 'subscription' then select price_paise, label into v_price, v_label from public.subscription_plans where key = p_key and active;
  end if;
  if v_price is null then raise exception 'unknown item %/%', p_type, p_key; end if;
  if v_price <> p_amount_paise then raise exception 'amount mismatch'; end if;
  insert into public.payments (user_id, item_type, item_key, amount_paise, gst_paise, razorpay_order_id, status, credits_snapshot, label_snapshot, mode)
  values (p_user, p_type, p_key, p_amount_paise, round(p_amount_paise - p_amount_paise / 1.18), p_order_id, 'created', v_credits, v_label, private.payments_mode())
  returning id into v_id;
  return v_id;
end $$;

-- take back the credits a refunded pack gave (only what's still in the balance; any shortfall is noted for Finance)
create or replace function private.claw_back_payment(p_payment uuid, p_refunded_paise int default null) returns int
language plpgsql security definer set search_path = public as $$
declare p public.payments; v_due int; v_take int; v_bal int;
begin
  select * into p from public.payments where id = p_payment for update;
  if p.id is null or not p.credited then return 0; end if;
  if p.item_type = 'subscription' then
    if coalesce(p_refunded_paise, p.amount_paise) >= p.amount_paise then
      update public.subscriptions set status = 'cancelled', cancel_at_period_end = false, current_period_end = least(current_period_end, now())
      where user_id = p.user_id and plan_key = p.item_key and status in ('active','trialing','past_due');
    end if;
    return 0;
  end if;
  v_due := ceil(coalesce(p.credits_snapshot, (select credits from public.credit_packs where id = p.item_key), 0)
                * least(coalesce(p_refunded_paise, p.amount_paise), p.amount_paise)::numeric / p.amount_paise)::int - p.clawed_credits;
  if v_due <= 0 then return 0; end if;
  v_bal := private.balance_of(p.user_id);
  v_take := least(v_due, greatest(v_bal, 0));
  if v_take > 0 then
    perform private.consume_credits(p.user_id, v_take, 'Refund of ' || coalesce(p.label_snapshot, 'a pack'), 'payment', p.id::text,
                                    'claw:' || p.id || ':' || (p.clawed_credits + v_take));
  end if;
  update public.payments set clawed_credits = clawed_credits + v_take,
    needs_review = needs_review or v_take < v_due,
    review_reason = case when v_take < v_due then concat_ws('; ', review_reason, (v_due - v_take) || ' credits already spent at refund') else review_reason end
  where id = p.id;
  perform private.audit('refund_clawback', 'payment', p.id::text, 'Credits taken back after a refund', null,
                        jsonb_build_object('due', v_due, 'taken', v_take), 'system');
  return v_take;
end $$;

create or replace function private.record_payment(
  p_user uuid, p_item_type text, p_item_key text, p_amount_paise int,
  p_order_id text, p_payment_id text, p_status public.payment_status_t, p_method text, p_raw jsonb)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_id uuid; p public.payments; v_credits int; v_label text; v_plan_interval text; v_mode text;
        v_prefix text := coalesce(public.setting('invoice') ->> 'prefix', 'LKH/');
begin
  insert into public.payments (user_id, item_type, item_key, amount_paise, gst_paise, razorpay_order_id, razorpay_payment_id,
                               status, method, raw, captured_at, mode)
  values (p_user, p_item_type, p_item_key, p_amount_paise, round(p_amount_paise - p_amount_paise / 1.18), p_order_id, p_payment_id, p_status, p_method, p_raw,
          case when p_status = 'captured' then now() end, private.payments_mode())
  on conflict (razorpay_payment_id) do update
    set status = excluded.status, raw = excluded.raw, method = coalesce(excluded.method, public.payments.method),
        captured_at = coalesce(public.payments.captured_at, excluded.captured_at)
  returning id into v_id;
  select * into p from public.payments where id = v_id;
  v_mode := coalesce(p.mode, private.payments_mode());

  if p_status in ('refunded','partially_refunded') then
    perform private.cupid_on_refund(v_id);
    -- Razorpay sends the whole event: payload.payment.entity.amount_refunded is the total refunded so far
    perform private.claw_back_payment(v_id, coalesce(nullif(p_raw #>> '{payload,payment,entity,amount_refunded}', ''), nullif(p_raw ->> 'amount_refunded', ''))::int);
    return v_id;
  end if;
  if p_status <> 'captured' or p.credited then return v_id; end if;

  -- a payment counts only in the mode it was made in: once payments are live, a late test-mode payment never buys credits
  if v_mode <> private.payments_mode() then
    update public.payments set needs_review = true, review_reason = v_mode || '-mode payment after switching to ' || private.payments_mode() || ': not credited' where id = v_id;
    perform private.audit('payment_mode_mismatch', 'payment', v_id::text, 'Not credited', null, jsonb_build_object('payment_mode', v_mode), 'system');
    return v_id;
  end if;
  -- what was paid must match what the order said; never raise here (Razorpay would retry forever)
  if p.amount_paise <> p_amount_paise then
    update public.payments set needs_review = true, review_reason = format('captured %s paise, order was %s', p_amount_paise, p.amount_paise) where id = v_id;
    perform private.audit('payment_amount_mismatch', 'payment', v_id::text, 'Captured amount differs from the order', null,
                          jsonb_build_object('captured', p_amount_paise, 'order', p.amount_paise), 'system');
    return v_id;
  end if;

  perform private.cupid_on_payment(v_id);
  -- real GST invoice numbers are a gapless series for live money only; test payments get a TEST reference
  update public.payments set invoice_no = coalesce(invoice_no, case when v_mode = 'live' then v_prefix || lpad(nextval('public.invoice_seq')::text, 6, '0')
                                                                     else 'TEST-' || upper(left(replace(v_id::text, '-', ''), 10)) end) where id = v_id;
  if p_item_type = 'pack' then
    select coalesce(p.credits_snapshot, cp.credits), coalesce(p.label_snapshot, cp.label) into v_credits, v_label from public.credit_packs cp where cp.id = p_item_key;
    v_credits := coalesce(v_credits, p.credits_snapshot);
    if v_credits is null then
      update public.payments set needs_review = true, review_reason = 'pack no longer exists' where id = v_id;
      return v_id;
    end if;
    perform private.add_credits(p_user, v_credits, 'purchase', 'Pack ' || coalesce(v_label, p_item_key), null,
                                'pay:' || p_payment_id, 'payment', v_id::text, v_id);
    update public.payments set credited = true, credits_snapshot = v_credits, label_snapshot = coalesce(label_snapshot, v_label) where id = v_id;
  elsif p_item_type = 'subscription' then
    select interval into v_plan_interval from public.subscription_plans where key = p_item_key;
    update public.subscriptions
      set status = 'active', cancel_at_period_end = false,
          current_period_end = greatest(current_period_end, now()) + case coalesce(v_plan_interval, 'month') when 'year' then interval '1 year' else interval '1 month' end
    where user_id = p_user and plan_key = p_item_key and status in ('active','trialing','past_due');
    if not found then
      insert into public.subscriptions (user_id, plan_key, status, current_period_end)
      values (p_user, p_item_key, 'active', now() + case coalesce(v_plan_interval, 'month') when 'year' then interval '1 year' else interval '1 month' end);
    end if;
    update public.payments set credited = true where id = v_id;
  end if;
  return v_id;
end $$;

-- ------------------------------------------------------------------ 4 refunds and adjustments
create or replace function private.not_self(p_user uuid) returns void
language plpgsql stable security definer set search_path = public as $$
begin
  if p_user = auth.uid() then raise exception 'not on your own account: ask another team member'; end if;
  if exists (select 1 from public.team_members t where t.user_id = auth.uid()) and private.linked_accounts(p_user, auth.uid()) then
    raise exception 'this account looks linked to yours (same device or face): ask another team member';
  end if;
end $$;

create or replace function public.team_refund(p_user uuid, p_method public.refund_method_t, p_reason text,
  p_credits int default null, p_amount_paise int default null, p_payment uuid default null) returns uuid
language plpgsql security definer set search_path = public as $$
declare v_id uuid; v_limit int := coalesce((public.setting('refunds') ->> 'second_approver_above_paise')::int, 50000);
        v_value_paise int; v_direct boolean; pay public.payments; v_already int;
begin
  if not (public.has_perm('refunds.small') or public.has_perm('refunds.large')) then raise exception 'not allowed'; end if;
  perform private.not_self(p_user);
  if coalesce(btrim(p_reason), '') = '' then raise exception 'add a reason'; end if;
  perform private.check_refund_rules(p_user, p_method, p_payment);
  if p_method = 'credits' then
    if p_credits is null or p_credits <= 0 then raise exception 'how many credits?'; end if;
    v_value_paise := p_credits * 100;                                  -- the value comes from the credits, whatever paise says
    p_amount_paise := null;
  else
    select * into pay from public.payments where id = p_payment and user_id = p_user and status in ('captured','partially_refunded');
    if pay.id is null then raise exception 'pick a captured payment of this member'; end if;
    select coalesce(sum(amount_paise), 0) into v_already from public.refunds where payment_id = p_payment and method <> 'credits' and status <> 'rejected';
    if p_amount_paise is null or p_amount_paise <= 0 or p_amount_paise > pay.amount_paise - v_already then
      raise exception 'refund between 1 and % paise for this payment', pay.amount_paise - v_already;
    end if;
    v_value_paise := p_amount_paise; p_credits := null;
  end if;
  v_direct := p_method = 'credits' and v_value_paise <= v_limit;
  insert into public.refunds (user_id, payment_id, method, amount_paise, credits, reason, requested_by, status)
  values (p_user, p_payment, p_method, p_amount_paise, p_credits, p_reason, auth.uid(),
          (case when v_direct then 'approved' else 'awaiting_second_approval' end)::public.refund_status_t)
  returning id into v_id;
  if v_direct then
    perform private.add_credits(p_user, p_credits, 'refund', p_reason, null, 'refund:' || v_id, 'refund', v_id::text, null, 'team');
    update public.refunds set status = 'processed', approved_by = auth.uid(), processed_at = now() where id = v_id;
  end if;
  perform private.audit('refund_' || case when v_direct then 'processed' else 'requested' end, 'profile', p_user::text, p_reason, null,
                        jsonb_build_object('refund_id', v_id, 'credits', p_credits, 'paise', p_amount_paise, 'method', p_method));
  return v_id;
end $$;

create or replace function public.approve_refund(p_refund uuid) returns void
language plpgsql security definer set search_path = public as $$
declare r public.refunds;
begin
  if not public.has_perm('refunds.large') then raise exception 'not allowed'; end if;
  select * into r from public.refunds where id = p_refund and status = 'awaiting_second_approval' for update;
  if not found then raise exception 'refund not waiting for approval'; end if;
  if r.requested_by = auth.uid() then raise exception 'second approver must be a different person'; end if;
  perform private.not_self(r.user_id);
  update public.refunds set status = 'approved', second_approver = auth.uid() where id = p_refund;
  if r.method = 'credits' then
    perform private.add_credits(r.user_id, r.credits, 'refund', r.reason, null, 'refund:' || r.id, 'refund', r.id::text, null, 'team');
    update public.refunds set status = 'processed', processed_at = now() where id = p_refund;
  end if;
  perform private.audit('refund_approved', 'profile', r.user_id::text, r.reason, null, jsonb_build_object('refund_id', r.id));
end $$;

-- a bank refund that Razorpay confirmed: record it, take back the pack's credits, and audit
create or replace function public.svc_refund_sent(p_refund uuid, p_razorpay_refund_id text) returns void
language plpgsql security definer set search_path = public as $$
declare r public.refunds; v_total int;
begin
  perform private.require_service();
  update public.refunds set razorpay_refund_id = p_razorpay_refund_id, status = 'processed', processed_at = now()
  where id = p_refund and status = 'approved' returning * into r;
  if r.id is null then return; end if;
  if r.payment_id is not null then
    select coalesce(sum(amount_paise), 0) into v_total from public.refunds where payment_id = r.payment_id and method <> 'credits' and status = 'processed';
    perform private.claw_back_payment(r.payment_id, v_total);
  end if;
  perform private.audit('refund_sent', 'profile', r.user_id::text, r.reason, null,
                        jsonb_build_object('refund_id', r.id, 'paise', r.amount_paise, 'razorpay_refund_id', p_razorpay_refund_id,
                                           'requested_by', r.requested_by, 'approved_by', r.second_approver), 'system');
end $$;

drop function if exists public.admin_adjust_credits(uuid, int, text);
create or replace function public.admin_adjust_credits(p_user uuid, p_delta int, p_reason text, p_idem text default null) returns int
language plpgsql security definer set search_path = public as $$
declare v_key text := 'adj:' || coalesce(nullif(btrim(p_idem), ''), gen_random_uuid()::text);
begin
  perform private.need('credits.adjust');
  perform private.not_self(p_user);
  if coalesce(btrim(p_reason), '') = '' then raise exception 'reason required'; end if;
  if p_delta = 0 or abs(p_delta) > 500 then raise exception 'adjust between 1 and 500 credits at a time'; end if;
  if exists (select 1 from public.credit_ledger where idempotency_key = v_key) then return private.balance_of(p_user); end if;   -- a double click
  if p_delta > 0 then
    perform private.add_credits(p_user, p_delta, 'adjustment', p_reason, null, v_key, 'adjustment', null, null, 'team');
  else
    perform private.consume_credits(p_user, -p_delta, p_reason, 'adjustment', null, v_key);
  end if;
  perform private.audit('credits_adjusted', 'profile', p_user::text, p_reason, null, jsonb_build_object('delta', p_delta));
  return private.balance_of(p_user);
end $$;

create or replace function public.admin_remove_maasi_pick(p_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare v public.maasi_picks;
begin
  perform private.need('users.moderate');
  delete from public.maasi_picks where id = p_id and response is null returning * into v;
  if v.id is null then raise exception 'only unanswered picks can be removed'; end if;
  perform private.audit('maasi_pick_removed', 'profile', v.user_id::text, 'Unanswered pick removed', to_jsonb(v), null);
end $$;

-- ------------------------------------------------------------------ 5 Cupid payouts
alter table public.cupid_payouts drop constraint if exists cupid_payouts_status_check;
alter table public.cupid_payouts add constraint cupid_payouts_status_check check (status in ('requested','approved','processing','paid','failed','cancelled','reversed'));
alter table public.cupid_payouts add column if not exists last_checked_at timestamptz;

drop function if exists public.svc_cupid_payout_result(uuid, boolean, text, text, text);
create or replace function public.svc_cupid_payout_result(p_payout uuid, p_ok boolean, p_provider_id text, p_utr text, p_reason text default null,
                                                          p_definite boolean default true, p_reversed boolean default false)
returns void language plpgsql security definer set search_path = public as $$
declare v public.cupid_payouts;
begin
  perform private.require_service();
  select * into v from public.cupid_payouts where id = p_payout for update;
  if v.id is null then return; end if;
  if p_ok then
    -- "processed" settles it even if an earlier unclear answer was recorded as failed; that case is flagged for the team
    if v.status = 'failed' then
      perform private.audit('payout_paid_after_failed', 'cupid_payout', p_payout::text, 'RazorpayX processed a payout recorded as failed', null,
                            jsonb_build_object('provider', p_provider_id), 'system');
    end if;
    update public.cupid_payouts set status = 'paid', provider_payout_id = coalesce(p_provider_id, provider_payout_id), utr = p_utr, paid_at = now()
    where id = p_payout and status in ('processing','failed');
    update public.cupid_earnings set status = 'paid' where payout_id = p_payout;
    -- a payout recorded as failed had its earnings released; the audit line above tells Finance to reconcile them by hand
  elsif not p_definite then
    -- timeout, 5xx, unreadable reply: we don't know. Keep it processing; the next run asks RazorpayX by reference id
    update public.cupid_payouts set provider_payout_id = coalesce(p_provider_id, provider_payout_id),
      failure_reason = left('unclear answer, checking: ' || coalesce(p_reason, ''), 300), last_checked_at = now()
    where id = p_payout and status = 'processing';
  elsif p_reversed then
    update public.cupid_payouts set status = 'reversed', failure_reason = left(coalesce(p_reason, 'reversed'), 300) where id = p_payout and status in ('processing','paid');
    update public.cupid_earnings set status = 'approved', payout_id = null where payout_id = p_payout;
  else
    update public.cupid_payouts set status = 'failed', provider_payout_id = coalesce(p_provider_id, provider_payout_id), failure_reason = left(p_reason, 300)
    where id = p_payout and status = 'processing';
    if found then update public.cupid_earnings set payout_id = null where payout_id = p_payout; end if;   -- back to withdrawable
  end if;
end $$;

-- payouts still "processing" after 15 minutes: the worker asks RazorpayX what happened
create or replace function public.svc_cupid_payouts_unsettled(p_limit int default 50)
returns table (payout_id uuid, provider_payout_id text)
language plpgsql security definer set search_path = public as $$
begin
  perform private.require_service();
  return query
  update public.cupid_payouts p set last_checked_at = now()
  where p.id in (select id from public.cupid_payouts where status = 'processing' and coalesce(last_checked_at, requested_at) < now() - interval '15 minutes'
                 order by requested_at limit p_limit)
  returning p.id, p.provider_payout_id;
end $$;

-- ------------------------------------------------------------------ 6 gifts
create or replace function public.send_gift(p_name text, p_phone text, p_kind public.reading_kind_t, p_note text,
  p_deliver_on date) returns text
language plpgsql security definer set search_path = public as $$
declare v_id uuid := gen_random_uuid(); v_ledger bigint; v_token text;
begin
  if (select count(*) from public.gifts where sender_id = auth.uid() and created_at > now() - interval '1 day')
     >= coalesce(public.setting_int('gift_links_per_day'), 3) then raise exception 'daily_limit'; end if;
  if p_deliver_on < (now() at time zone 'Asia/Kolkata')::date then raise exception 'delivery date is in the past'; end if;
  if p_deliver_on > (now() at time zone 'Asia/Kolkata')::date + 180 then raise exception 'pick a date within the next 6 months'; end if;
  v_ledger := public.spend_on('gift', 'gift', v_id::text, 'gift:' || v_id);
  insert into public.gifts (id, sender_id, recipient_name, recipient_phone_hash, reading_kind, note, deliver_on, ledger_id, expires_at)
  values (v_id, auth.uid(), p_name, private.phone_hash(p_phone), p_kind, p_note, p_deliver_on, v_ledger,
          (p_deliver_on + 30)::timestamp at time zone 'Asia/Kolkata')
  returning token into v_token;
  return v_token;
end $$;

alter table public.gifts add column if not exists refunded_at timestamptz;
create or replace function private.expire_gifts() returns int
language plpgsql security definer set search_path = public as $$
declare g public.gifts; n int := 0;
begin
  for g in select * from public.gifts where opened_by is null and refunded_at is null and expires_at < now() and ledger_id is not null for update skip locked loop
    perform private.refund_spend(g.ledger_id, 'Gift to ' || g.recipient_name || ' was not opened');
    update public.gifts set refunded_at = now() where id = g.id;
    perform private.notify(g.sender_id, 'gift_refund', 'Your gift wasn''t opened', g.recipient_name || ' didn''t open the reading in time, so your credits are back.', '/wallet');
    n := n + 1;
  end loop;
  return n;
end $$;
do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule(jobid) from cron.job where jobname = 'expire-gifts';
    perform cron.schedule('expire-gifts', '20 19 * * *', 'select private.expire_gifts()');
  end if;
end $$;

-- ------------------------------------------------------------------ 7 retention floors
create or replace function private.run_retention() returns jsonb
language plpgsql security definer set search_path = public as $$
declare cfg jsonb := coalesce(public.setting('retention'), '{}'); u uuid; n_users int := 0; n_logs int; n_audit int; n_reports int; v_proof jsonb;
        v_del_days int := greatest(coalesce((cfg ->> 'deleted_accounts_days')::int, 30), 30);
        v_rep_years int := greatest(coalesce((cfg ->> 'safety_reports_years')::int, 3), 3);
        v_aud_years int := greatest(coalesce((cfg ->> 'audit_years')::int, 3), 3);
        v_log_days int := greatest(coalesce((cfg ->> 'app_logs_days')::int, 90), 30);
begin
  for u in select id from public.profiles where status = 'deleted' and first_name <> 'Deleted user'
             and deleted_at < now() - make_interval(days => v_del_days) loop
    v_proof := private.erase_core(u);
    update public.data_requests set status = 'resolved', completed_at = now(), proof = v_proof || '{"by":"retention"}'
    where user_id = u and kind = 'delete' and status not in ('resolved','dismissed');
    perform private.audit('erase_user', 'profile', u::text, 'Retention: deleted account', null, v_proof, 'system');
    n_users := n_users + 1;
  end loop;
  delete from public.ai_calls where created_at < now() - make_interval(days => v_log_days);
  get diagnostics n_logs = row_count;
  delete from public.reports where status in ('resolved','dismissed') and resolved_at < now() - make_interval(years => v_rep_years);
  get diagnostics n_reports = row_count;
  delete from public.audit_log where created_at < now() - make_interval(years => v_aud_years);
  get diagnostics n_audit = row_count;
  return jsonb_build_object('accounts_erased', n_users, 'ai_logs', n_logs, 'reports', n_reports, 'audit_rows', n_audit);
end $$;

create or replace function private.tg_retention_floor() returns trigger
language plpgsql set search_path = public as $$
begin
  if new.key = 'retention' and (coalesce((new.value ->> 'audit_years')::int, 3) < 3 or coalesce((new.value ->> 'safety_reports_years')::int, 3) < 3
     or coalesce((new.value ->> 'deleted_accounts_days')::int, 30) < 30) then
    raise exception 'keep the audit log and safety reports at least 3 years, and deleted accounts at least 30 days';
  end if;
  return new;
end $$;
drop trigger if exists app_settings_retention_floor on public.app_settings;
create trigger app_settings_retention_floor before insert or update on public.app_settings for each row execute function private.tg_retention_floor();

-- ------------------------------------------------------------------ 8 going live needs real company details
create or replace function public.admin_set_payments_mode(p_mode text, p_confirm text default null) returns text
language plpgsql security definer set search_path = public as $$
declare v_missing text;
begin
  if not public.has_perm('keys.manage') then raise exception 'not allowed'; end if;
  if p_mode not in ('test','live') then raise exception 'test or live'; end if;
  if p_mode = 'live' then
    if coalesce(p_confirm, '') <> 'LIVE' then raise exception 'type LIVE to confirm'; end if;
    select string_agg(s.label, ', ' order by s.sort) into v_missing from public.api_key_slots s
    left join private.api_key_values v on v.key = s.key and v.mode = s.mode
    where s.mode = 'live' and s.grp = 'Payments' and v.key is null;
    if v_missing is not null then raise exception 'missing: %', v_missing; end if;
    if not exists (select 1 from private.api_key_values where key = 'RAZORPAY_KEY_SECRET' and mode = 'live' and test_ok) then
      raise exception 'test the live Razorpay secret first';
    end if;
    if coalesce(public.setting('company')::text, '[') like '%[%' then
      raise exception 'fill in the company name, GSTIN, CIN and address in Settings > General first (invoices print them)';
    end if;
    if coalesce(public.setting('grievance_officer')::text, '[') like '%[%' then
      raise exception 'fill in the grievance officer''s name and phone in Settings > General first (the law requires it)';
    end if;
  end if;
  update public.app_settings set value = to_jsonb(p_mode), updated_by = auth.uid(), updated_at = now(), version = version + 1 where key = 'payments_mode';
  perform private.audit('payments_mode', 'setting', 'payments_mode', null, null, jsonb_build_object('mode', p_mode));
  return p_mode;
end $$;

select private.lockdown();
