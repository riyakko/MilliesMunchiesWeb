begin;

alter table public.products
  add column stock_quantity integer,
  add constraint products_stock_quantity_check
    check (stock_quantity is null or stock_quantity >= 0);

alter table public.orders drop constraint if exists orders_payment_method_check;
update public.orders
set payment_method = case
  when payment_method = 'cod' then 'cash'
  when payment_method in ('gcash', 'paymaya') then 'ewallet'
  else payment_method
end;
alter table public.orders
  add constraint orders_payment_method_check
  check (payment_method in ('ewallet', 'cash', 'card'));

drop policy if exists products_read on public.products;
drop policy if exists products_ops on public.products;
drop policy if exists products_admin_manage on public.products;
drop policy if exists products_staff_stock_update on public.products;

create policy products_read on public.products for select
  using (availability or public.is_staff_or_admin());
create policy products_admin_manage on public.products for all
  to authenticated
  using (public.is_admin())
  with check (public.is_admin());
create policy products_staff_stock_update on public.products for update
  to authenticated
  using (public.current_user_role() = 'staff')
  with check (public.current_user_role() = 'staff');

revoke insert, update, delete on public.products from anon, authenticated;
grant select on public.products to anon, authenticated;
grant insert, update, delete on public.products to authenticated;

create or replace function public.guard_staff_product_update()
returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  if public.current_user_role() = 'staff' and (
    new.id is distinct from old.id
    or
    new.name is distinct from old.name
    or new.description is distinct from old.description
    or new.price is distinct from old.price
    or new.category is distinct from old.category
    or new.image_path is distinct from old.image_path
    or new.allergy_info is distinct from old.allergy_info
    or new.heating_tip is distinct from old.heating_tip
    or new.shelf_life is distinct from old.shelf_life
    or new.created_at is distinct from old.created_at
  ) then
    raise exception 'Staff can only update product stock and availability.'
      using errcode = '42501';
  end if;
  if new.stock_quantity = 0 then
    new.availability := false;
  end if;
  return new;
end;
$$;

drop trigger if exists products_guard_staff_update on public.products;
create trigger products_guard_staff_update
  before update on public.products
  for each row execute function public.guard_staff_product_update();

drop policy if exists orders_select on public.orders;
drop policy if exists orders_ops_update on public.orders;
drop policy if exists orders_customer_select on public.orders;
drop policy if exists orders_admin_select on public.orders;
drop policy if exists orders_staff_select_active on public.orders;
drop policy if exists orders_admin_update on public.orders;
drop policy if exists orders_staff_update_active on public.orders;

create policy orders_customer_select on public.orders for select
  to authenticated
  using (
    public.current_user_role() = 'customer'
    and user_id = (select auth.uid())
  );
create policy orders_admin_select on public.orders for select
  to authenticated using (public.is_admin());
create policy orders_staff_select_active on public.orders for select
  to authenticated
  using (
    public.current_user_role() = 'staff'
    and status not in ('Completed', 'Cancelled')
  );
create policy orders_admin_update on public.orders for update
  to authenticated
  using (public.is_admin())
  with check (public.is_admin());
create policy orders_staff_update_active on public.orders for update
  to authenticated
  using (
    public.current_user_role() = 'staff'
    and status not in ('Completed', 'Cancelled')
  )
  with check (
    public.current_user_role() = 'staff'
    and status in ('Pending', 'Received', 'Preparing', 'Ready', 'Out for delivery', 'Completed')
  );

revoke insert, update, delete on public.orders from anon, authenticated;
grant select on public.orders, public.order_items to authenticated;
grant update (status) on public.orders to authenticated;

drop policy if exists order_items_select on public.order_items;
create policy order_items_select on public.order_items for select
  to authenticated
  using (
    public.is_admin()
    or exists (
      select 1
      from public.orders o
      where o.id = order_items.order_id
        and (
          (
            public.current_user_role() = 'customer'
            and o.user_id = (select auth.uid())
          )
          or (
            public.current_user_role() = 'staff'
            and o.status not in ('Completed', 'Cancelled')
          )
        )
    )
  );
revoke insert, update, delete on public.order_items from anon, authenticated;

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
  if v_uid is null then
    raise exception 'Please log in to place an order.' using errcode = '28000';
  end if;
  if v_name = '' or char_length(v_name) > 120 then
    raise exception 'Full name is required.';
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
  if char_length(coalesce(p_customer_phone, '')) > 40
     or char_length(coalesce(v_notes, '')) > 255 then
    raise exception 'One of the fields is too long.';
  end if;

  insert into public.orders (
    user_id, status, total, customer_name, customer_phone, customer_address,
    delivery_date, delivery_time, delivery_notes, payment_method,
    payment_screenshot_path
  ) values (
    v_uid, 'Pending', 0, v_name,
    nullif(btrim(coalesce(p_customer_phone, '')), ''),
    v_address, p_delivery_date, v_time, v_notes, p_payment_method, null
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

create or replace function public.admin_dashboard_metrics()
returns jsonb
language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.is_admin() then
    raise exception 'Admin access is required.' using errcode = '42501';
  end if;

  return jsonb_build_object(
    'revenue_trend', (
      select coalesce(jsonb_agg(
        jsonb_build_object(
          'month', to_char(month_start, 'YYYY-MM'),
          'revenue', revenue,
          'orders', order_count
        ) order by month_start
      ), '[]'::jsonb)
      from (
        select months.month_start::date as month_start,
               coalesce(sum(o.total), 0)::numeric(12,2) as revenue,
               count(o.id)::int as order_count
        from generate_series(
          date_trunc('month', now()) - interval '5 months',
          date_trunc('month', now()),
          interval '1 month'
        ) as months(month_start)
        left join public.orders o
          on date_trunc('month', o.created_at) = months.month_start
          and o.status = 'Completed'
        group by months.month_start
      ) monthly
    ),
    'status_counts', (
      select coalesce(jsonb_agg(
        jsonb_build_object('status', status, 'count', order_count)
        order by status
      ), '[]'::jsonb)
      from (
        select status, count(*)::int as order_count
        from public.orders
        group by status
      ) counts
    ),
    'average_order_value', (
      select coalesce(round(avg(total), 2), 0)
      from public.orders
      where status = 'Completed'
    ),
    'stock_levels', (
      select coalesce(jsonb_agg(
        jsonb_build_object(
          'product', name,
          'category', category,
          'quantity', stock_quantity,
          'available', availability
        ) order by stock_quantity nulls first, name
      ), '[]'::jsonb)
      from public.products
    ),
    'product_frequency', (
      select coalesce(jsonb_agg(
        jsonb_build_object('product', product_name, 'quantity', quantity)
        order by quantity desc, product_name
      ), '[]'::jsonb)
      from (
        select oi.product_name, sum(oi.quantity)::int as quantity
        from public.order_items oi
        join public.orders o on o.id = oi.order_id
        where o.status <> 'Cancelled'
        group by oi.product_name
        order by sum(oi.quantity) desc
        limit 8
      ) frequency
    )
  );
end;
$$;

revoke execute on function public.guard_staff_product_update()
  from public, anon, authenticated;
revoke execute on function public.admin_dashboard_metrics()
  from public, anon, authenticated;
grant execute on function public.admin_dashboard_metrics()
  to authenticated;
revoke execute on function public.place_order(jsonb, jsonb, text, text, text, date, text, text, text, text)
  from public, anon, authenticated;
grant execute on function public.place_order(jsonb, jsonb, text, text, text, date, text, text, text, text)
  to authenticated;

commit;
