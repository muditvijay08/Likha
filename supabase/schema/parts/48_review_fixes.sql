-- 48 Medium fixes from the 20-agent review (Dec 2026).
-- 1. Automatic suspension counts reports the team acted on (warned, hid, suspended or banned), from different people,
--    in 90 days. "Close, no action" no longer counts as upheld. It runs when a report closes with no action or a warning.
-- 2. The verified badge is checked again when a different photo becomes the main one by reordering, not only on upload.
-- 3. Payments: a late event never moves a payment backwards (captured -> authorized), and a second capture on the same
--    order is flagged for the team instead of jamming the webhook with a duplicate-order error.
-- 4. Cupid payouts go out only to a verified UPI ID: a payout whose KYC was changed after approval waits for re-checking.

-- 1 ---------------------------------------------------------------------------------------------------------------
create or replace function private.maybe_auto_suspend(p_user uuid, p_outcome text, p_action public.mod_action_t) returns void
language plpgsql security definer set search_path = public as $$
declare cfg jsonb := coalesce(public.setting('auto_suspend'), '{}'); n int;
begin
  if p_outcome <> 'resolved' or p_action in ('suspend', 'ban', 'hide') then return; end if;   -- the team already did more
  select count(distinct r.reporter_id) into n
  from public.reports r
  where r.reported_id = p_user and r.status = 'resolved' and r.resolved_at > now() - interval '90 days'
    and exists (select 1 from public.moderation_actions m where m.report_id = r.id and m.actor_type = 'team'
                and m.action in ('warn', 'hide', 'suspend', 'ban'));
  if n >= coalesce((cfg ->> 'upheld_reports')::int, 3) and (select status from public.profiles where id = p_user) = 'active' then
    perform private.apply_moderation(p_user, 'suspend', 'Automatic: ' || n || ' upheld reports in 90 days', coalesce((cfg ->> 'days')::int, 7), null, 'system');
  end if;
end $$;

-- 2 ---------------------------------------------------------------------------------------------------------------
drop trigger if exists photos_main_recheck_move on public.photos;
create trigger photos_main_recheck_move after update of position, storage_path on public.photos
  for each row when (new.position = 1 and (old.position is distinct from 1 or old.storage_path is distinct from new.storage_path))
  execute function private.tg_main_photo_recheck();

-- 3 ---------------------------------------------------------------------------------------------------------------
create or replace function private.payment_rank(s public.payment_status_t) returns int
language sql immutable as $$
  select case s when 'created' then 0 when 'failed' then 1 when 'authorized' then 2 when 'captured' then 3
                when 'partially_refunded' then 4 when 'refunded' then 5 end
$$;

create or replace function public.svc_record_payment(p_order_id text, p_payment_id text, p_status public.payment_status_t,
  p_method text, p_amount_paise int, p_raw jsonb) returns uuid
language plpgsql security definer set search_path = public as $$
declare p public.payments;
begin
  perform private.require_service();
  select * into p from public.payments where razorpay_order_id = p_order_id for update;
  if not found then raise exception 'unknown order %', p_order_id; end if;
  if p.razorpay_payment_id is not null and p.razorpay_payment_id <> p_payment_id and p.status in ('captured', 'partially_refunded', 'refunded') then
    -- another payment on an order that is already paid: never credit twice, never error (Razorpay would retry for days)
    if p_status = 'captured' then
      update public.payments set needs_review = true,
        review_reason = left(coalesce(review_reason || '; ', '') || format('second payment %s captured on this order (%s paise): refund it', p_payment_id, p_amount_paise), 300)
      where id = p.id;
      perform private.audit('payment_second_capture', 'payment', p.id::text, 'Second captured payment on one order', null,
                            jsonb_build_object('payment_id', p_payment_id, 'amount', p_amount_paise), 'system');
    end if;
    return p.id;
  end if;
  -- the same payment: events can arrive out of order; status only moves forward
  if p.razorpay_payment_id = p_payment_id and private.payment_rank(p_status) < private.payment_rank(p.status) then
    return p.id;
  end if;
  if p.razorpay_payment_id is null or (p.razorpay_payment_id <> p_payment_id and p.status in ('created','failed','authorized')) then
    update public.payments set razorpay_payment_id = p_payment_id where id = p.id;
  end if;
  return private.record_payment(p.user_id, p.item_type, p.item_key, p_amount_paise, p_order_id, p_payment_id, p_status, p_method, p_raw);
end $$;

-- 4 ---------------------------------------------------------------------------------------------------------------
create or replace function public.svc_cupid_payouts_to_send(p_limit int default 50)
returns table (payout_id uuid, net_paise int, upi_id text, legal_name text)
language plpgsql security definer set search_path = public as $$
begin
  perform private.require_service();
  return query
  with c as (select x.id from public.cupid_payouts x join private.cupid_kyc k on k.cupid_id = x.cupid_id
             where x.status = 'approved' and k.status = 'verified'                 -- changed UPI details wait for the team
             order by x.requested_at limit p_limit for update of x skip locked)
  update public.cupid_payouts p set status = 'processing' from c, private.cupid_kyc k
  where p.id = c.id and k.cupid_id = p.cupid_id
  returning p.id, p.net_paise, k.upi_id, k.legal_name;
end $$;

select private.lockdown();
