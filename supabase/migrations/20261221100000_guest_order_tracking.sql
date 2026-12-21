-- ════════════════════════════════════════════════════════════════════════════
-- Guest order ticket tracking RPC
-- Allows guest customers to check live order status using their Ticket Code
-- (e.g. MM-0010 -> order id 10). Returns non-PII status, items, fulfillment,
-- delivery zone, and cancellation reason so guests never need an account.
-- ════════════════════════════════════════════════════════════════════════════

create or replace function public.lookup_guest_order(
  p_order_id bigint,
  p_contact text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_contact text := lower(btrim(coalesce(p_contact, '')));
  v_digits text := regexp_replace(v_contact, '\D', '', 'g');
  v_order record;
  v_items jsonb;
begin
  if p_order_id is null or p_order_id <= 0 then
    return null;
  end if;

  select o.*
    into v_order
    from public.orders o
   where o.id = p_order_id
     and (
       v_contact = ''
       or lower(coalesce(o.customer_email, '')) = v_contact
       or (
         v_digits <> ''
         and right(regexp_replace(coalesce(o.customer_phone, ''), '\D', '', 'g'), 10)
             = right(v_digits, 10)
       )
     )
   limit 1;

  if not found then
    return null;
  end if;

  select coalesce(jsonb_agg(to_jsonb(oi.*)), '[]'::jsonb)
    into v_items
    from public.order_items oi
   where oi.order_id = v_order.id;

  -- Return privacy-safe ticket payload (masks phone, email, and street address
  -- unless the caller verified with matching contact info).
  return jsonb_build_object(
    'id', v_order.id,
    'status', v_order.status,
    'total', v_order.total,
    'subtotal', coalesce(v_order.subtotal, v_order.total),
    'discount_amount', coalesce(v_order.discount_amount, 0),
    'delivery_fee', coalesce(v_order.delivery_fee, 0),
    'fulfillment_method', coalesce(v_order.fulfillment_method, 'delivery'),
    'delivery_zone_name', v_order.delivery_zone_name,
    'customer_name', split_part(coalesce(v_order.customer_name, 'Guest'), ' ', 1),
    'created_at', v_order.created_at,
    'payment_method', coalesce(v_order.payment_method, 'cash'),
    'delivery_date', v_order.delivery_date,
    'delivery_time', v_order.delivery_time,
    'voucher_code', v_order.voucher_code,
    'cancellation_reason', v_order.cancellation_reason,
    'cancelled_by', v_order.cancelled_by,
    'order_items', v_items
  );
end;
$$;

revoke all on function public.lookup_guest_order(bigint, text) from public;
grant execute on function public.lookup_guest_order(bigint, text) to anon, authenticated;
