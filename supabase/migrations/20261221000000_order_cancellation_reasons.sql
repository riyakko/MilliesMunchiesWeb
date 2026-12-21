-- ════════════════════════════════════════════════════════════════════════════
-- Order cancellation reasons for Admin and Customer
-- Adds cancellation_reason, cancelled_by ('admin' | 'staff' | 'customer'),
-- cancelled_at, and a secure RPC so customers can cancel their own Pending
-- orders with a reason.
-- ════════════════════════════════════════════════════════════════════════════

alter table public.orders
  add column if not exists cancellation_reason text,
  add column if not exists cancelled_by text
    check (cancelled_by is null or cancelled_by in ('admin', 'staff', 'customer')),
  add column if not exists cancelled_at timestamptz;

comment on column public.orders.cancellation_reason is
  'Reason provided when an order is cancelled by the bakery or customer.';

grant update (cancellation_reason, cancelled_by, cancelled_at)
  on public.orders to authenticated;

create or replace function public.cancel_customer_order(
  p_order_id bigint,
  p_reason text
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_trimmed text := nullif(btrim(coalesce(p_reason, '')), '');
  v_status text;
begin
  if v_uid is null then
    raise exception 'Please sign in to cancel your order.';
  end if;

  if v_trimmed is null then
    raise exception 'Please choose or enter a reason for cancelling.';
  end if;

  if char_length(v_trimmed) > 300 then
    v_trimmed := left(v_trimmed, 300);
  end if;

  select status
    into v_status
    from public.orders
   where id = p_order_id
     and user_id = v_uid
   for update;

  if not found then
    raise exception 'Order not found.';
  end if;

  if v_status <> 'Pending' then
    raise exception 'Only pending orders can be cancelled. Please message the bakery for help.';
  end if;

  update public.orders
     set status = 'Cancelled',
         cancellation_reason = v_trimmed,
         cancelled_by = 'customer',
         cancelled_at = now()
   where id = p_order_id
     and user_id = v_uid;
end;
$$;

revoke all on function public.cancel_customer_order(bigint, text) from public;
grant execute on function public.cancel_customer_order(bigint, text) to authenticated;
