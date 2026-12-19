begin;

alter table public.orders
  alter column user_id drop not null;
alter table public.orders
  drop constraint if exists orders_user_id_fkey;
alter table public.orders
  add constraint orders_user_id_fkey
  foreign key (user_id) references public.profiles (id) on delete set null;

alter table public.orders
  add column customer_email text,
  add column subtotal numeric(10,2) not null default 0,
  add column discount_amount numeric(10,2) not null default 0,
  add column voucher_code text;
update public.orders
set subtotal = total
where subtotal = 0 and total > 0;
alter table public.orders
  add constraint orders_discount_amount_check
  check (discount_amount >= 0 and discount_amount <= subtotal);
alter table public.orders
  add constraint orders_total_discount_check
  check (total = subtotal - discount_amount);

create table public.vouchers (
  id                    bigint generated always as identity primary key,
  code                  text not null unique,
  title                 text not null,
  description           text,
  discount_type         text not null
                          check (discount_type in ('percentage', 'fixed')),
  discount_value        numeric(10,2) not null check (discount_value > 0),
  minimum_order_amount  numeric(10,2) not null default 0
                          check (minimum_order_amount >= 0),
  starts_at             timestamptz not null default now(),
  expires_at            timestamptz,
  is_active             boolean not null default true,
  usage_limit           integer check (usage_limit is null or usage_limit > 0),
  per_user_limit        integer not null default 1 check (per_user_limit > 0),
  created_at            timestamptz not null default now(),
  constraint vouchers_code_format_check
    check (code = upper(btrim(code)) and char_length(code) between 2 and 40),
  constraint vouchers_expiry_check
    check (expires_at is null or expires_at > starts_at),
  constraint vouchers_percentage_check
    check (discount_type <> 'percentage' or discount_value <= 100)
);

create table public.voucher_redemptions (
  id               bigint generated always as identity primary key,
  voucher_id       bigint not null references public.vouchers (id) on delete restrict,
  user_id          uuid not null references public.profiles (id) on delete cascade,
  order_id         bigint not null unique references public.orders (id) on delete cascade,
  discount_amount  numeric(10,2) not null check (discount_amount >= 0),
  created_at       timestamptz not null default now()
);
create index voucher_redemptions_usage_idx
  on public.voucher_redemptions (voucher_id, user_id);

alter table public.vouchers enable row level security;
alter table public.voucher_redemptions enable row level security;

create policy vouchers_admin_manage on public.vouchers
  for all to authenticated
  using (public.is_admin())
  with check (public.is_admin());
create policy voucher_redemptions_admin_read on public.voucher_redemptions
  for select to authenticated
  using (public.is_admin());

grant select, insert, update, delete on public.vouchers to authenticated;
grant usage, select on sequence public.vouchers_id_seq to authenticated;
grant select on public.voucher_redemptions to authenticated;

create or replace function public.place_order(
  p_items                    jsonb,
  p_custom_boxes             jsonb,
  p_customer_name            text,
  p_customer_phone           text,
  p_customer_address         text,
  p_delivery_date            date,
  p_delivery_time            text,
  p_delivery_notes           text,
  p_payment_method           text,
  p_payment_screenshot_path  text
)
returns bigint
language plpgsql security definer set search_path = ''
as $$
declare
  v_uid       uuid := (select auth.uid());
  v_today     date := (now() at time zone 'Asia/Manila')::date;
  v_order_id  bigint;
  v_total     numeric(10,2) := 0;
  v_name      text := btrim(coalesce(p_customer_name, ''));
  v_address   text := btrim(coalesce(p_customer_address, ''));
  v_time      text := nullif(btrim(coalesce(p_delivery_time, '')), '');
  v_notes     text := nullif(btrim(coalesce(p_delivery_notes, '')), '');
  v_phone     text := btrim(coalesce(p_customer_phone, ''));
  v_phone_digits text;
  v_item      jsonb;
  v_box       jsonb;
  v_product   public.products%rowtype;
  v_size      public.box_sizes%rowtype;
  v_qty       int;
  v_line      numeric(10,2);
  v_flavors   text[];
  v_flavor    text;
  v_count     int := 0;
begin
  if v_name = '' or char_length(v_name) > 120 then
    raise exception 'Full name is required.';
  end if;
  v_phone_digits := regexp_replace(v_phone, '[^0-9]', '', 'g');
  if char_length(v_phone) > 40
     or v_phone !~ '^[+0-9][0-9[:space:]()-]{6,39}$'
     or char_length(v_phone_digits) < 7
     or char_length(v_phone_digits) > 15 then
    raise exception 'Enter a valid phone number.';
  end if;
  if char_length(v_address) < 10 or char_length(v_address) > 255 then
    raise exception 'Please provide a complete delivery address.';
  end if;
  if p_delivery_date is null
     or p_delivery_date < v_today + 1
     or p_delivery_date > v_today + 30 then
    raise exception 'Choose a delivery date between tomorrow and 30 days from now.';
  end if;
  if extract(dow from p_delivery_date) = 0 then
    raise exception 'We''re closed on Sundays. Please select another day.';
  end if;
  if v_time is null or not exists (
    select 1 from public.delivery_slots where label = v_time
  ) then
    raise exception 'Choose an available delivery time.';
  end if;
  if p_payment_method not in ('ewallet', 'cash', 'card') then
    raise exception 'Choose a valid payment method.';
  end if;
  if char_length(coalesce(v_notes, '')) > 255 then
    raise exception 'One of the fields is too long.';
  end if;

  insert into public.orders (
    user_id, status, total, customer_name, customer_phone, customer_address,
    delivery_date, delivery_time, delivery_notes, payment_method,
    payment_screenshot_path
  ) values (
    v_uid, 'Pending', 0, v_name, v_phone, v_address, p_delivery_date, v_time,
    v_notes, p_payment_method, null
  ) returning id into v_order_id;

  for v_item in select * from jsonb_array_elements(coalesce(p_items, '[]'::jsonb)) loop
    v_qty := (v_item ->> 'qty')::int;
    if v_qty is null or v_qty < 1 or v_qty > 99 then
      raise exception 'Invalid quantity.';
    end if;
    select * into v_product
    from public.products
    where id = (v_item ->> 'product_id')::bigint and availability
    for update;
    if not found then
      raise exception 'A product in your cart is no longer available.';
    end if;
    if v_product.stock_quantity is not null
       and v_product.stock_quantity < v_qty then
      raise exception 'There is not enough stock for %.', v_product.name;
    end if;

    v_line := v_product.price * v_qty;
    insert into public.order_items (
      order_id, product_id, product_name, price, quantity, line_total
    ) values (
      v_order_id, v_product.id, v_product.name, v_product.price, v_qty, v_line
    );
    if v_product.stock_quantity is not null then
      update public.products
      set stock_quantity = stock_quantity - v_qty,
          availability = case
            when stock_quantity - v_qty = 0 then false
            else availability
          end
      where id = v_product.id;
    end if;
    v_total := v_total + v_line;
    v_count := v_count + 1;
  end loop;

  for v_box in select * from jsonb_array_elements(coalesce(p_custom_boxes, '[]'::jsonb)) loop
    select * into v_size
    from public.box_sizes
    where pieces = (v_box ->> 'box_size')::int;
    if not found then
      raise exception 'Invalid box size.';
    end if;
    select coalesce(array_agg(value), '{}'::text[]) into v_flavors
    from jsonb_array_elements_text(coalesce(v_box -> 'flavors', '[]'::jsonb))
      as flavors(value);
    if coalesce(array_length(v_flavors, 1), 0) < 1 then
      raise exception 'Select at least 1 flavor for your custom box.';
    end if;
    if array_length(v_flavors, 1) > v_size.pieces then
      raise exception 'Too many flavors for a %-piece box.', v_size.pieces;
    end if;
    foreach v_flavor in array v_flavors loop
      if not exists (
        select 1 from public.cookie_flavors
        where name = v_flavor and available
      ) then
        raise exception 'Unknown flavor: %', v_flavor;
      end if;
    end loop;
    insert into public.order_items (
      order_id, product_id, product_name, price, quantity, line_total, custom_box
    ) values (
      v_order_id, null,
      v_size.pieces || '-pc Custom Cookie Box (' ||
        array_to_string(v_flavors, ', ') || ')',
      v_size.price, 1, v_size.price,
      jsonb_build_object('box_size', v_size.pieces, 'flavors', to_jsonb(v_flavors))
    );
    v_total := v_total + v_size.price;
    v_count := v_count + 1;
  end loop;

  if v_count = 0 then
    raise exception 'Your cart is empty.';
  end if;
  update public.orders set total = v_total where id = v_order_id;
  return v_order_id;
end;
$$;

create or replace function public.checkout_vouchers(p_subtotal numeric)
returns table (
  id bigint,
  code text,
  title text,
  description text,
  discount_type text,
  discount_value numeric,
  minimum_order_amount numeric,
  expires_at timestamptz
)
language sql stable security definer set search_path = ''
as $$
  select v.id, v.code, v.title, v.description, v.discount_type,
         v.discount_value, v.minimum_order_amount, v.expires_at
  from public.vouchers v
  where (select auth.uid()) is not null
    and p_subtotal >= v.minimum_order_amount
    and v.is_active
    and v.starts_at <= now()
    and (v.expires_at is null or v.expires_at > now())
    and (
      v.usage_limit is null
      or (
        select count(*) from public.voucher_redemptions r
        where r.voucher_id = v.id
      ) < v.usage_limit
    )
    and (
      select count(*) from public.voucher_redemptions r
      where r.voucher_id = v.id and r.user_id = (select auth.uid())
    ) < v.per_user_limit
  order by v.minimum_order_amount, v.code;
$$;

create or replace function public.place_order_checkout(
  p_items                    jsonb,
  p_custom_boxes             jsonb,
  p_customer_name            text,
  p_customer_phone           text,
  p_customer_address         text,
  p_delivery_date            date,
  p_delivery_time            text,
  p_delivery_notes           text,
  p_payment_method           text,
  p_payment_screenshot_path  text,
  p_customer_email           text,
  p_voucher_code             text
)
returns bigint
language plpgsql security definer set search_path = ''
as $$
declare
  v_uid           uuid := (select auth.uid());
  v_order_id      bigint;
  v_subtotal      numeric(10,2);
  v_discount      numeric(10,2) := 0;
  v_email         text := nullif(btrim(coalesce(p_customer_email, '')), '');
  v_code          text := nullif(upper(btrim(coalesce(p_voucher_code, ''))), '');
  v_voucher       public.vouchers%rowtype;
begin
  if v_email is not null and (
    char_length(v_email) > 254
    or v_email !~ '^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$'
  ) then
    raise exception 'Enter a valid email address.';
  end if;
  if v_uid is not null
     and coalesce(public.current_user_role(), 'customer') <> 'customer' then
    raise exception 'Only customer accounts can place orders.'
      using errcode = '42501';
  end if;
  if v_code is not null and v_uid is null then
    raise exception 'Sign in to apply a checkout voucher.'
      using errcode = '28000';
  end if;

  v_order_id := public.place_order(
    p_items,
    p_custom_boxes,
    p_customer_name,
    p_customer_phone,
    p_customer_address,
    p_delivery_date,
    p_delivery_time,
    p_delivery_notes,
    p_payment_method,
    p_payment_screenshot_path
  );
  select o.total into v_subtotal
  from public.orders o
  where o.id = v_order_id;

  if v_code is not null then
    select * into v_voucher
    from public.vouchers v
    where v.code = v_code
    for update;
    if not found
       or not v_voucher.is_active
       or v_voucher.starts_at > now()
       or (v_voucher.expires_at is not null and v_voucher.expires_at <= now()) then
      raise exception 'That voucher is not active.';
    end if;
    if v_subtotal < v_voucher.minimum_order_amount then
      raise exception 'This voucher requires a minimum order of %.',
        v_voucher.minimum_order_amount;
    end if;
    if v_uid is null then
      raise exception 'Sign in to apply a checkout voucher.'
        using errcode = '28000';
    end if;
    if v_voucher.usage_limit is not null and (
      select count(*) from public.voucher_redemptions r
      where r.voucher_id = v_voucher.id
    ) >= v_voucher.usage_limit then
      raise exception 'This voucher has reached its usage limit.';
    end if;
    if (
      select count(*) from public.voucher_redemptions r
      where r.voucher_id = v_voucher.id and r.user_id = v_uid
    ) >= v_voucher.per_user_limit then
      raise exception 'You have already used this voucher the maximum number of times.';
    end if;

    if v_voucher.discount_type = 'percentage' then
      v_discount := round(v_subtotal * v_voucher.discount_value / 100, 2);
    else
      v_discount := least(v_subtotal, v_voucher.discount_value);
    end if;
    insert into public.voucher_redemptions (
      voucher_id, user_id, order_id, discount_amount
    ) values (
      v_voucher.id, v_uid, v_order_id, v_discount
    );
  end if;

  update public.orders
  set customer_email = v_email,
      subtotal = v_subtotal,
      discount_amount = v_discount,
      voucher_code = case when v_code is null then null else v_voucher.code end,
      total = v_subtotal - v_discount
  where id = v_order_id;

  return v_order_id;
end;
$$;

revoke execute on function public.place_order(
  jsonb, jsonb, text, text, text, date, text, text, text, text
) from public, anon, authenticated;
revoke execute on function public.checkout_vouchers(numeric)
  from public, anon, authenticated;
revoke execute on function public.place_order_checkout(
  jsonb, jsonb, text, text, text, date, text, text, text, text, text, text
) from public, anon, authenticated;
grant execute on function public.checkout_vouchers(numeric) to authenticated;
grant execute on function public.place_order_checkout(
  jsonb, jsonb, text, text, text, date, text, text, text, text, text, text
) to anon, authenticated;

commit;
