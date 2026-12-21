-- ════════════════════════════════════════════════════════════════════════════
-- Guest order tracking RPC
-- Allows guest customers to securely check the live status of their order
-- using their Order # plus the phone number or email used at checkout.
-- ════════════════════════════════════════════════════════════════════════════

create or replace function public.lookup_guest_order(
  p_order_id bigint,
  p_contact text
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
  if p_order_id is null or v_contact = '' then
    return null;
  end if;

  select o.*
    into v_order
    from public.orders o
   where o.id = p_order_id
     and (
       lower(coalesce(o.customer_email, '')) = v_contact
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

  return to_jsonb(v_order) || jsonb_build_object('order_items', v_items);
end;
$$;

revoke all on function public.lookup_guest_order(bigint, text) from public;
grant execute on function public.lookup_guest_order(bigint, text) to anon, authenticated;
