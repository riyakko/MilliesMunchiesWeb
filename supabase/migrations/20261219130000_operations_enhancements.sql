begin;

create table public.delivery_zones (
  id bigint generated always as identity primary key,
  name text not null check (char_length(btrim(name)) between 1 and 80),
  description text check (description is null or char_length(description) <= 300),
  delivery_fee numeric(10,2) not null default 0 check (delivery_fee >= 0),
  is_active boolean not null default true,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.delivery_settings (
  id smallint primary key check (id = 1),
  pickup_instructions text not null default 'Please collect your order from the bakery.'
    check (char_length(btrim(pickup_instructions)) between 1 and 500),
  updated_at timestamptz not null default now()
);
insert into public.delivery_settings (id) values (1)
on conflict (id) do nothing;

alter table public.delivery_zones enable row level security;
alter table public.delivery_settings enable row level security;
create policy delivery_zones_public_read on public.delivery_zones
  for select to anon, authenticated using (is_active or public.is_admin());
create policy delivery_zones_admin_manage on public.delivery_zones
  for all to authenticated
  using (public.is_admin())
  with check (public.is_admin());
create policy delivery_settings_public_read on public.delivery_settings
  for select to anon, authenticated using (true);
create policy delivery_settings_admin_manage on public.delivery_settings
  for all to authenticated
  using (public.is_admin())
  with check (public.is_admin());
grant select on public.delivery_zones, public.delivery_settings to anon, authenticated;
grant insert, update, delete on public.delivery_zones to authenticated;
grant insert, update on public.delivery_settings to authenticated;
grant usage, select on sequence public.delivery_zones_id_seq to authenticated;

alter table public.orders
  add column fulfillment_method text not null default 'delivery'
    check (fulfillment_method in ('delivery', 'pickup')),
  add column delivery_zone_id bigint
    references public.delivery_zones (id) on delete set null,
  add column delivery_zone_name text,
  add column delivery_fee numeric(10,2) not null default 0
    check (delivery_fee >= 0);

alter table public.orders
  drop constraint if exists orders_discount_amount_check,
  drop constraint if exists orders_total_discount_check;
alter table public.orders
  add constraint orders_discount_amount_check
    check (discount_amount >= 0 and discount_amount <= subtotal + delivery_fee);

alter table public.vouchers
  drop constraint if exists vouchers_discount_type_check,
  drop constraint if exists vouchers_discount_value_check,
  drop constraint if exists vouchers_percentage_check;
alter table public.vouchers
  add constraint vouchers_discount_type_check
    check (discount_type in ('percentage', 'fixed', 'free_delivery')),
  add constraint vouchers_discount_value_check
    check (
      (discount_type = 'free_delivery' and discount_value = 0)
      or (discount_type <> 'free_delivery' and discount_value > 0)
    ),
  add constraint vouchers_percentage_check
    check (discount_type <> 'percentage' or discount_value <= 100);

create table public.product_recipes (
  id bigint generated always as identity primary key,
  product_id bigint not null references public.products (id) on delete cascade,
  ingredient_id bigint not null references public.ingredients (id) on delete restrict,
  quantity_per_product numeric(12,3) not null check (quantity_per_product > 0),
  updated_at timestamptz not null default now(),
  unique (product_id, ingredient_id)
);
create index product_recipes_ingredient_idx
  on public.product_recipes (ingredient_id, product_id);
alter table public.product_recipes enable row level security;
create policy product_recipes_admin_manage on public.product_recipes
  for all to authenticated
  using (public.is_admin())
  with check (public.is_admin());
grant select, insert, update, delete on public.product_recipes to authenticated;
grant usage, select on sequence public.product_recipes_id_seq to authenticated;

create table public.cookie_flavor_recipes (
  id bigint generated always as identity primary key,
  flavor_name text not null
    references public.cookie_flavors (name) on update cascade on delete cascade,
  ingredient_id bigint not null
    references public.ingredients (id) on delete restrict,
  quantity_per_cookie numeric(12,3) not null check (quantity_per_cookie > 0),
  updated_at timestamptz not null default now(),
  unique (flavor_name, ingredient_id)
);
create index cookie_flavor_recipes_ingredient_idx
  on public.cookie_flavor_recipes (ingredient_id, flavor_name);
alter table public.cookie_flavor_recipes enable row level security;
create policy cookie_flavor_recipes_admin_manage on public.cookie_flavor_recipes
  for all to authenticated
  using (public.is_admin())
  with check (public.is_admin());
grant select, insert, update, delete on public.cookie_flavor_recipes
  to authenticated;
grant usage, select on sequence public.cookie_flavor_recipes_id_seq
  to authenticated;

create or replace function public.save_product_recipes(
  p_product_id bigint,
  p_recipes jsonb
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.is_admin() then
    raise exception 'Only administrators can change product recipes.'
      using errcode = '42501';
  end if;
  if not exists (
    select 1 from public.products product where product.id = p_product_id
  ) then
    raise exception 'Product not found.';
  end if;

  delete from public.product_recipes
  where product_id = p_product_id;
  insert into public.product_recipes (
    product_id, ingredient_id, quantity_per_product
  )
  select p_product_id,
         (recipe ->> 'ingredient_id')::bigint,
         (recipe ->> 'quantity_per_product')::numeric
  from jsonb_array_elements(coalesce(p_recipes, '[]'::jsonb))
    as entries(recipe);
end;
$$;
revoke all on function public.save_product_recipes(bigint, jsonb)
  from public, anon, authenticated;
grant execute on function public.save_product_recipes(bigint, jsonb)
  to authenticated;

create or replace function public.save_cookie_flavor_recipes(
  p_flavor_name text,
  p_recipes jsonb
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.is_admin() then
    raise exception 'Only administrators can change cookie flavor recipes.'
      using errcode = '42501';
  end if;
  if not exists (
    select 1 from public.cookie_flavors flavor
    where flavor.name = p_flavor_name and flavor.available
  ) then
    raise exception 'Cookie flavor not found or unavailable.';
  end if;

  delete from public.cookie_flavor_recipes
  where flavor_name = p_flavor_name;
  insert into public.cookie_flavor_recipes (
    flavor_name, ingredient_id, quantity_per_cookie
  )
  select p_flavor_name,
         (recipe ->> 'ingredient_id')::bigint,
         (recipe ->> 'quantity_per_product')::numeric
  from jsonb_array_elements(coalesce(p_recipes, '[]'::jsonb))
    as entries(recipe);
end;
$$;
revoke all on function public.save_cookie_flavor_recipes(text, jsonb)
  from public, anon, authenticated;
grant execute on function public.save_cookie_flavor_recipes(text, jsonb)
  to authenticated;

create table public.ingredient_stock_movements (
  id bigint generated always as identity primary key,
  ingredient_id bigint references public.ingredients (id) on delete set null,
  ingredient_name text not null,
  unit text not null,
  order_id bigint references public.orders (id) on delete cascade,
  movement_type text not null check (
    movement_type in ('manual_adjustment', 'order_consumption', 'order_restoration')
  ),
  quantity_delta numeric(12,3) not null check (quantity_delta <> 0),
  note text,
  created_at timestamptz not null default now(),
  check (
    (movement_type = 'manual_adjustment' and order_id is null)
    or (movement_type <> 'manual_adjustment' and order_id is not null)
  )
);
create index ingredient_stock_movements_order_idx
  on public.ingredient_stock_movements (order_id, ingredient_id);
alter table public.ingredient_stock_movements enable row level security;
create policy ingredient_stock_movements_admin_read
  on public.ingredient_stock_movements
  for select to authenticated using (public.is_admin());
grant select on public.ingredient_stock_movements to authenticated;

create or replace function public.save_ingredient(
  p_ingredient_id bigint,
  p_name text,
  p_category text,
  p_quantity numeric,
  p_unit text,
  p_minimum_quantity numeric
)
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id bigint;
  v_previous_quantity numeric(12,3) := 0;
  v_previous_unit text;
  v_name text := btrim(coalesce(p_name, ''));
begin
  if not public.is_admin() then
    raise exception 'Only administrators can manage ingredients.'
      using errcode = '42501';
  end if;

  if p_ingredient_id is null then
    insert into public.ingredients (
      name, category, quantity, unit, minimum_quantity
    ) values (
      v_name,
      nullif(btrim(coalesce(p_category, '')), ''),
      p_quantity,
      btrim(coalesce(p_unit, '')),
      p_minimum_quantity
    ) returning id into v_id;
  else
    select ingredient.quantity, ingredient.unit
      into v_previous_quantity, v_previous_unit
    from public.ingredients ingredient
    where ingredient.id = p_ingredient_id
    for update;
    if not found then
      raise exception 'Ingredient not found.';
    end if;
    if v_previous_unit <> btrim(coalesce(p_unit, ''))
       and (
         exists (
           select 1 from public.product_recipes recipe
           where recipe.ingredient_id = p_ingredient_id
         )
         or exists (
           select 1 from public.cookie_flavor_recipes recipe
           where recipe.ingredient_id = p_ingredient_id
         )
         or v_previous_quantity <> 0
         or exists (
           select 1 from public.ingredient_stock_movements movement
           where movement.ingredient_id = p_ingredient_id
         )
       ) then
      raise exception 'Create a replacement ingredient to change units after stock or recipe history exists.';
    end if;

    update public.ingredients
    set name = v_name,
        category = nullif(btrim(coalesce(p_category, '')), ''),
        quantity = p_quantity,
        unit = btrim(coalesce(p_unit, '')),
        minimum_quantity = p_minimum_quantity
    where id = p_ingredient_id;
    v_id := p_ingredient_id;
  end if;

  if p_quantity <> v_previous_quantity then
    insert into public.ingredient_stock_movements (
      ingredient_id, ingredient_name, unit, movement_type, quantity_delta, note
    ) values (
      v_id,
      v_name,
      btrim(coalesce(p_unit, '')),
      'manual_adjustment',
      p_quantity - v_previous_quantity,
      case when p_ingredient_id is null
        then 'Initial ingredient stock'
        else 'Stock changed while editing ingredient'
      end
    );
  end if;
  return v_id;
end;
$$;
revoke all on function public.save_ingredient(
  bigint, text, text, numeric, text, numeric
) from public, anon, authenticated;
grant execute on function public.save_ingredient(
  bigint, text, text, numeric, text, numeric
) to authenticated;

create or replace function public.adjust_ingredient_quantity(
  p_ingredient_id bigint,
  p_amount numeric
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_ingredient_name text;
  v_unit text;
begin
  if not public.is_admin() then
    raise exception 'Only administrators can adjust ingredient stock.'
      using errcode = '42501';
  end if;
  if p_amount = 0 then
    raise exception 'Adjustment amount must not be zero.';
  end if;

  update public.ingredients
  set quantity = quantity + p_amount
  where id = p_ingredient_id
  returning name, unit into v_ingredient_name, v_unit;
  if not found then
    raise exception 'Ingredient not found.';
  end if;

  insert into public.ingredient_stock_movements (
    ingredient_id, ingredient_name, unit, movement_type, quantity_delta, note
  ) values (
    p_ingredient_id, v_ingredient_name, v_unit, 'manual_adjustment', p_amount,
    'Manual stock adjustment'
  );
end;
$$;
revoke all on function public.adjust_ingredient_quantity(bigint, numeric)
  from public, anon, authenticated;
grant execute on function public.adjust_ingredient_quantity(bigint, numeric)
  to authenticated;

create or replace function public.apply_order_ingredient_movements()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_requirement record;
  v_movement record;
begin
  if old.status = 'Pending'
     and new.status in ('Received', 'Preparing', 'Ready', 'Out for delivery', 'Completed')
     and not exists (
       select 1
       from public.ingredient_stock_movements movement
       where movement.order_id = new.id
         and movement.movement_type = 'order_consumption'
     ) then
    for v_requirement in
      select ingredient.id as ingredient_id,
             ingredient.name as ingredient_name,
             ingredient.unit,
             sum(requirement.amount) as amount
      from (
        select recipe.ingredient_id,
               sum(item.quantity * recipe.quantity_per_product) as amount
        from public.order_items item
        join public.product_recipes recipe
          on recipe.product_id = item.product_id
        where item.order_id = new.id
          and item.product_id is not null
        group by recipe.ingredient_id

        union all

        select recipe.ingredient_id,
               sum(
                 recipe.quantity_per_cookie * (
                   (item.custom_box ->> 'box_size')::integer
                     / jsonb_array_length(item.custom_box -> 'flavors')
                   + case
                       when flavor.flavor_index <= mod(
                         (item.custom_box ->> 'box_size')::integer,
                         jsonb_array_length(item.custom_box -> 'flavors')
                       ) then 1
                       else 0
                     end
                 )
               ) as amount
        from public.order_items item
        cross join lateral jsonb_array_elements_text(
          item.custom_box -> 'flavors'
        ) with ordinality as flavor(name, flavor_index)
        join public.cookie_flavor_recipes recipe
          on recipe.flavor_name = flavor.name
        where item.order_id = new.id
          and item.custom_box is not null
        group by recipe.ingredient_id
      ) requirement
      join public.ingredients ingredient
        on ingredient.id = requirement.ingredient_id
      group by ingredient.id, ingredient.name, ingredient.unit
    loop
      update public.ingredients
      set quantity = quantity - v_requirement.amount
      where id = v_requirement.ingredient_id
        and quantity >= v_requirement.amount;
      if not found then
        raise exception 'Insufficient ingredient stock to accept order %.', new.id;
      end if;

      insert into public.ingredient_stock_movements (
        ingredient_id, ingredient_name, unit, order_id, movement_type,
        quantity_delta, note
      ) values (
        v_requirement.ingredient_id,
        v_requirement.ingredient_name,
        v_requirement.unit,
        new.id,
        'order_consumption',
        -v_requirement.amount,
        'Ingredient usage for accepted order'
      );
    end loop;
  elsif new.status = 'Cancelled' and old.status <> 'Cancelled' then
    for v_movement in
      select used.ingredient_id, used.ingredient_name, used.unit,
             used.quantity_delta
      from public.ingredient_stock_movements used
      where used.order_id = new.id
        and used.movement_type = 'order_consumption'
        and not exists (
          select 1
          from public.ingredient_stock_movements restored
          where restored.order_id = used.order_id
            and restored.ingredient_id = used.ingredient_id
            and restored.movement_type = 'order_restoration'
        )
    loop
      update public.ingredients
      set quantity = quantity - v_movement.quantity_delta
      where id = v_movement.ingredient_id;

      insert into public.ingredient_stock_movements (
        ingredient_id, ingredient_name, unit, order_id, movement_type,
        quantity_delta, note
      ) values (
        v_movement.ingredient_id,
        v_movement.ingredient_name,
        v_movement.unit,
        new.id,
        'order_restoration',
        -v_movement.quantity_delta,
        'Ingredient usage restored after order cancellation'
      );
    end loop;
  end if;
  return new;
end;
$$;
create trigger orders_apply_ingredient_movements
  after update of status on public.orders
  for each row
  when (old.status is distinct from new.status)
  execute function public.apply_order_ingredient_movements();
revoke all on function public.apply_order_ingredient_movements()
  from public, anon, authenticated;

create or replace function public.checkout_vouchers(
  p_subtotal numeric,
  p_fulfillment_method text,
  p_delivery_zone_id bigint
)
returns table (
  id bigint,
  code text,
  title text,
  description text,
  discount_type text,
  discount_value numeric,
  minimum_order_amount numeric,
  expires_at timestamptz,
  starts_at timestamptz,
  is_active boolean,
  usage_limit integer,
  per_user_limit integer
)
language sql
stable
security definer
set search_path = ''
as $$
  select v.id, v.code, v.title, v.description, v.discount_type,
         v.discount_value, v.minimum_order_amount, v.expires_at,
         v.starts_at, v.is_active, v.usage_limit, v.per_user_limit
  from public.vouchers v
  where (select auth.uid()) is not null
    and p_subtotal >= v.minimum_order_amount
    and v.is_active
    and v.starts_at <= now()
    and (v.expires_at is null or v.expires_at > now())
    and (v.discount_type <> 'free_delivery'
      or (p_fulfillment_method = 'delivery' and p_delivery_zone_id is not null))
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

create or replace function public.admin_voucher_usage()
returns table (voucher_id bigint, redemption_count bigint)
language sql
stable
security definer
set search_path = ''
as $$
  select redemption.voucher_id, count(*)
  from public.voucher_redemptions redemption
  where public.is_admin()
  group by redemption.voucher_id;
$$;
revoke all on function public.admin_voucher_usage()
  from public, anon, authenticated;
grant execute on function public.admin_voucher_usage() to authenticated;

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
    p_customer_phone,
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
language sql
security definer
set search_path = ''
as $$
  select public.place_order_checkout(
    p_items, p_custom_boxes, p_customer_name, p_customer_phone,
    p_customer_address, p_delivery_date, p_delivery_time, p_delivery_notes,
    p_payment_method, p_payment_screenshot_path, p_customer_email,
    p_voucher_code, 'delivery', null
  );
$$;

drop function if exists public.checkout_vouchers(numeric);
drop function if exists public.place_order_checkout(
  jsonb, jsonb, text, text, text, date, text, text, text, text, text, text
);

revoke execute on function public.checkout_vouchers(numeric, text, bigint)
  from public, anon, authenticated;
grant execute on function public.checkout_vouchers(numeric, text, bigint)
  to authenticated;
revoke execute on function public.place_order_checkout(
  jsonb, jsonb, text, text, text, date, text, text, text, text, text, text,
  text, bigint
) from public, anon, authenticated;
grant execute on function public.place_order_checkout(
  jsonb, jsonb, text, text, text, date, text, text, text, text, text, text,
  text, bigint
) to anon, authenticated;

do $$
begin
  alter publication supabase_realtime add table public.delivery_zones;
exception
  when duplicate_object then null;
end;
$$;

commit;
