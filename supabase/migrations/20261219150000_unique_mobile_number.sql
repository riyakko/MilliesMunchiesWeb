-- Unique normalized mobile numbers on profiles + phone-level voucher anti-abuse.

create or replace function public.normalize_phone_number(p_phone text)
returns text
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_digits text := regexp_replace(coalesce(p_phone, ''), '[^0-9]', '', 'g');
begin
  if v_digits = '' then
    return null;
  end if;

  -- Canonicalize Philippine mobile formats to +639XXXXXXXXX.
  if v_digits ~ '^09[0-9]{9}$' then
    return '+63' || substring(v_digits from 2);
  end if;
  if v_digits ~ '^639[0-9]{9}$' then
    return '+' || v_digits;
  end if;
  if v_digits ~ '^9[0-9]{9}$' then
    return '+63' || v_digits;
  end if;

  return '+' || v_digits;
end;
$$;

-- Enforce unique normalized mobile number across profiles (allowing NULL for
-- legacy rows that have not provided a phone yet).
create unique index if not exists profiles_phone_key
  on public.profiles (public.normalize_phone_number(phone))
  where public.normalize_phone_number(phone) is not null;

-- Speed up checkout voucher lookups by normalized order phone.
create index if not exists orders_normalized_phone_idx
  on public.orders (public.normalize_phone_number(customer_phone))
  where customer_phone is not null;

-- Keep new signup profiles normalized on insert.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, username, role, phone, address)
  values (
    new.id,
    left(coalesce(
      nullif(btrim(new.raw_user_meta_data ->> 'username'), ''),
      nullif(split_part(coalesce(new.email, ''), '@', 1), ''),
      'baker'
    ), 80),
    'customer',
    left(public.normalize_phone_number(new.raw_user_meta_data ->> 'phone'), 40),
    nullif(left(btrim(coalesce(new.raw_user_meta_data ->> 'address', '')), 255), '')
  );
  return new;
end;
$$;

-- Zero-PII RPC to check whether a mobile number is already registered.
create or replace function public.check_phone_availability(
  p_phone text
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_normalized text := public.normalize_phone_number(p_phone);
  v_uid        uuid := (select auth.uid());
  v_taken      boolean;
begin
  if v_normalized is null or char_length(v_normalized) < 10 then
    return jsonb_build_object(
      'available', false,
      'normalized', v_normalized
    );
  end if;

  select exists (
    select 1
    from public.profiles p
    where public.normalize_phone_number(p.phone) = v_normalized
      and (v_uid is null or p.id <> v_uid)
  ) into v_taken;

  return jsonb_build_object(
    'available', not v_taken,
    'normalized', v_normalized
  );
end;
$$;

revoke all on function public.check_phone_availability(text) from public;
grant execute on function public.check_phone_availability(text) to anon, authenticated;

-- Also enforce per_user_limit by normalized mobile number during checkout so
-- users cannot create extra accounts with the same phone to reuse vouchers.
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
  p_voucher_code             text,
  p_fulfillment_method       text,
  p_delivery_zone_id         bigint
)
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_order_id bigint;
  v_subtotal numeric(10,2);
  v_discount numeric(10,2) := 0;
  v_delivery_fee numeric(10,2) := 0;
  v_delivery_zone_name text;
  v_pickup_instructions text;
  v_customer_address text := p_customer_address;
  v_email text := nullif(btrim(coalesce(p_customer_email, '')), '');
  v_code text := nullif(upper(btrim(coalesce(p_voucher_code, ''))), '');
  v_checkout_phone text := public.normalize_phone_number(p_customer_phone);
  v_profile_phone text;
  v_voucher public.vouchers%rowtype;
begin
  if p_fulfillment_method is null
     or p_fulfillment_method not in ('delivery', 'pickup') then
    raise exception 'Choose delivery or pickup.';
  end if;
  if p_fulfillment_method = 'delivery' then
    if p_delivery_zone_id is null then
      raise exception 'Choose a delivery area.';
    end if;
    select delivery_zone.delivery_fee, delivery_zone.name
      into v_delivery_fee, v_delivery_zone_name
    from public.delivery_zones delivery_zone
    where delivery_zone.id = p_delivery_zone_id and delivery_zone.is_active
    for share;
    if not found then
      raise exception 'That delivery area is no longer available.';
    end if;
  else
    if p_delivery_zone_id is not null then
      raise exception 'Pickup orders cannot have a delivery area.';
    end if;
    select settings.pickup_instructions
      into v_pickup_instructions
    from public.delivery_settings settings
    where settings.id = 1;
    v_customer_address := 'Pickup at bakery';
  end if;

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
    coalesce(v_checkout_phone, p_customer_phone),
    v_customer_address,
    p_delivery_date,
    p_delivery_time,
    p_delivery_notes,
    p_payment_method,
    p_payment_screenshot_path
  );
  select order_row.total into v_subtotal
  from public.orders order_row
  where order_row.id = v_order_id;

  if v_code is not null then
    select * into v_voucher
    from public.vouchers voucher
    where voucher.code = v_code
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
    if v_voucher.discount_type = 'free_delivery'
       and (p_fulfillment_method <> 'delivery' or v_delivery_fee <= 0) then
      raise exception 'This voucher requires a delivery order with a delivery fee.';
    end if;
    if v_uid is null then
      raise exception 'Sign in to apply a checkout voucher.'
        using errcode = '28000';
    end if;
    if v_voucher.usage_limit is not null and (
      select count(*) from public.voucher_redemptions redemption
      where redemption.voucher_id = v_voucher.id
    ) >= v_voucher.usage_limit then
      raise exception 'This voucher has reached its usage limit.';
    end if;
    if (
      select count(*) from public.voucher_redemptions redemption
      where redemption.voucher_id = v_voucher.id
        and redemption.user_id = v_uid
    ) >= v_voucher.per_user_limit then
      raise exception 'You have already used this voucher the maximum number of times.';
    end if;

    select public.normalize_phone_number(p.phone) into v_profile_phone
    from public.profiles p
    where p.id = v_uid;

    if (v_checkout_phone is not null or v_profile_phone is not null) and (
      select count(*)
      from public.voucher_redemptions redemption
      join public.orders ord on ord.id = redemption.order_id
      left join public.profiles prof on prof.id = redemption.user_id
      where redemption.voucher_id = v_voucher.id
        and (
          (v_checkout_phone is not null and (
            public.normalize_phone_number(ord.customer_phone) = v_checkout_phone
            or public.normalize_phone_number(prof.phone) = v_checkout_phone
          ))
          or (v_profile_phone is not null and (
            public.normalize_phone_number(ord.customer_phone) = v_profile_phone
            or public.normalize_phone_number(prof.phone) = v_profile_phone
          ))
        )
    ) >= v_voucher.per_user_limit then
      raise exception 'This mobile number has already used this voucher the maximum number of times.';
    end if;

    v_discount := case
      when v_voucher.discount_type = 'percentage'
        then round(v_subtotal * v_voucher.discount_value / 100, 2)
      when v_voucher.discount_type = 'free_delivery'
        then v_delivery_fee
      else least(v_subtotal, v_voucher.discount_value)
    end;
    insert into public.voucher_redemptions (
      voucher_id, user_id, order_id, discount_amount
    ) values (
      v_voucher.id, v_uid, v_order_id, v_discount
    );
  end if;

  update public.orders
  set customer_email = v_email,
      customer_address = case
        when p_fulfillment_method = 'pickup'
          then coalesce(v_pickup_instructions, 'Pickup at bakery')
        else p_customer_address
      end,
      subtotal = v_subtotal,
      discount_amount = v_discount,
      voucher_code = case when v_code is null then null else v_voucher.code end,
      fulfillment_method = p_fulfillment_method,
      delivery_zone_id = p_delivery_zone_id,
      delivery_zone_name = v_delivery_zone_name,
      delivery_fee = v_delivery_fee,
      total = v_subtotal + v_delivery_fee - v_discount
  where id = v_order_id;

  return v_order_id;
end;
$$;

revoke execute on function public.place_order_checkout(
  jsonb, jsonb, text, text, text, date, text, text, text, text, text, text,
  text, bigint
) from public, anon, authenticated;
grant execute on function public.place_order_checkout(
  jsonb, jsonb, text, text, text, date, text, text, text, text, text, text,
  text, bigint
) to anon, authenticated;
