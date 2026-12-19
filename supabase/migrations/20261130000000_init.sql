-- ════════════════════════════════════════════════════════════════════════════
-- Millie's Munchies — Supabase schema (fresh start)
--
-- Replaces: schema.sql + migrate_features.sql + all SQL embedded in the PHP.
-- Design rules:
--   * Every table has Row Level Security (RLS). RLS replaces PHP's
--     requireLogin()/requireAdmin() and the `WHERE user_id = ?` checks.
--   * Customers cannot INSERT into orders directly. Checkout goes through
--     place_order(), which recomputes every price on the server.
--   * Shop settings that were hard-coded in PHP/JS (category order, BYO box
--     prices and flavors, time slots, allergy/heating text) live in tables.
-- ════════════════════════════════════════════════════════════════════════════

-- ── Profiles (replaces `users`; passwords/sessions live in Supabase Auth) ────
create table if not exists public.profiles (
  id          uuid primary key references auth.users (id) on delete cascade,
  username    text not null check (char_length(btrim(username)) between 1 and 80),
  role        text not null default 'user' check (role in ('user', 'admin')),
  phone       text check (char_length(phone) <= 40),
  address     text check (char_length(address) <= 255),
  created_at  timestamptz not null default now()
);
create unique index profiles_username_key on public.profiles (lower(username));

-- Admin check used by every RLS policy (replaces PHP requireAdmin()).
create function public.is_admin()
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.profiles
    where id = (select auth.uid()) and role = 'admin'
  );
$$;

-- Create the profile row automatically when someone signs up.
create function public.handle_new_user()
returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  insert into public.profiles (id, username)
  values (
    new.id,
    btrim(coalesce(nullif(new.raw_user_meta_data ->> 'username', ''),
                   split_part(new.email, '@', 1)))
  );
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ── Shop settings ────────────────────────────────────────────────────────────
create table public.categories (
  name                  text primary key,            -- matches products.category
  label                 text not null,               -- display name
  icon                  text not null default '',
  sort_order            int  not null default 0,
  default_allergy_info  text,                        -- used when a product has none
  default_heating_tip   text,
  default_shelf_life    text
);

create table public.box_sizes (                      -- Build-Your-Own cookie box
  pieces      int primary key check (pieces > 0),
  price       numeric(10,2) not null check (price > 0),
  badge       text
);

create table public.cookie_flavors (                 -- flavors offered in the BYO box
  name        text primary key,
  sort_order  int not null default 0,
  available   boolean not null default true
);

create table public.delivery_slots (
  label       text primary key,
  sort_order  int not null default 0
);

-- ── Products ─────────────────────────────────────────────────────────────────
create table public.products (
  id            bigint generated always as identity primary key,
  name          text not null check (btrim(name) <> ''),
  description   text not null default '',
  price         numeric(10,2) not null check (price > 0),
  category      text not null references public.categories (name) on update cascade,
  image_path    text,                                -- path in the `product-images` bucket (or a full URL)
  availability  boolean not null default true,
  allergy_info  text,
  heating_tip   text,
  shelf_life    text,
  created_at    timestamptz not null default now()
);
create index products_category_idx on public.products (category);

-- ── Orders ───────────────────────────────────────────────────────────────────
create table public.orders (
  id                       bigint generated always as identity primary key,
  user_id                  uuid not null references public.profiles (id) on delete cascade,
  status                   text not null default 'Pending'
                             check (status in ('Pending', 'Processing', 'Completed')),
  total                    numeric(10,2) not null check (total >= 0),
  customer_name            text not null,
  customer_phone           text,
  customer_address         text,
  delivery_date            date not null,
  delivery_time            text,
  delivery_notes           text,
  payment_method           text not null default 'cod'
                             check (payment_method in ('cod', 'gcash', 'paymaya')),
  payment_screenshot_path  text,                     -- path in the private `payment-proofs` bucket
  created_at               timestamptz not null default now()
);
create index orders_user_idx    on public.orders (user_id, created_at desc);
create index orders_status_idx  on public.orders (status, created_at desc);

create table public.order_items (
  id            bigint generated always as identity primary key,
  order_id      bigint not null references public.orders (id) on delete cascade,
  product_id    bigint references public.products (id) on delete set null,
  product_name  text not null,
  price         numeric(10,2) not null,
  quantity      int not null check (quantity > 0),
  line_total    numeric(10,2) not null,
  custom_box    jsonb                                 -- {"box_size": 6, "flavors": [...]} for BYO boxes
);
create index order_items_order_idx   on public.order_items (order_id);
create index order_items_product_idx on public.order_items (product_id);

-- ── Contact messages ─────────────────────────────────────────────────────────
create table public.messages (
  id          bigint generated always as identity primary key,
  name        text not null check (char_length(btrim(name)) between 1 and 120),
  email       text not null check (char_length(email) between 3 and 150),
  subject     text check (char_length(subject) <= 200),
  message     text not null check (char_length(btrim(message)) between 1 and 5000),
  is_read     boolean not null default false,
  created_at  timestamptz not null default now()
);

-- ── Reviews ──────────────────────────────────────────────────────────────────
create table public.reviews (
  id          bigint generated always as identity primary key,
  product_id  bigint not null references public.products (id) on delete cascade,
  user_id     uuid   not null references public.profiles (id) on delete cascade,
  rating      smallint not null check (rating between 1 and 5),
  comment     text not null default '' check (char_length(comment) <= 2000),
  created_at  timestamptz not null default now(),
  unique (product_id, user_id)                        -- one review per user per product
);

-- Editing a review bumps its date (PHP: ON DUPLICATE KEY UPDATE ... created_at = NOW()).
create function public.touch_review()
returns trigger language plpgsql set search_path = ''
as $$ begin new.created_at := now(); return new; end; $$;
create trigger reviews_touch before update on public.reviews
  for each row execute function public.touch_review();

-- Average rating + count per product (replaces getProductRatings()).
create view public.product_ratings with (security_invoker = true) as
  select product_id,
         round(avg(rating), 1)::numeric(2,1) as avg_rating,
         count(*)::int                       as review_count
  from public.reviews
  group by product_id;

-- ════════════════════════════════════════════════════════════════════════════
-- Row Level Security
-- ════════════════════════════════════════════════════════════════════════════
alter table public.profiles       enable row level security;
alter table public.categories     enable row level security;
alter table public.box_sizes      enable row level security;
alter table public.cookie_flavors enable row level security;
alter table public.delivery_slots enable row level security;
alter table public.products       enable row level security;
alter table public.orders         enable row level security;
alter table public.order_items    enable row level security;
alter table public.messages       enable row level security;
alter table public.reviews        enable row level security;

-- profiles: you see/edit yourself; admins see everyone. Only username, phone and
-- address are editable, so nobody can promote themselves to admin.
create policy profiles_select on public.profiles for select
  using (id = (select auth.uid()) or public.is_admin());
create policy profiles_update on public.profiles for update
  using (id = (select auth.uid())) with check (id = (select auth.uid()));
revoke insert, update, delete on public.profiles from anon, authenticated;
grant update (username, phone, address) on public.profiles to authenticated;

-- shop settings: public read, admin write
create policy categories_read on public.categories for select using (true);
create policy categories_admin on public.categories for all
  using (public.is_admin()) with check (public.is_admin());
create policy box_sizes_read on public.box_sizes for select using (true);
create policy box_sizes_admin on public.box_sizes for all
  using (public.is_admin()) with check (public.is_admin());
create policy cookie_flavors_read on public.cookie_flavors for select using (true);
create policy cookie_flavors_admin on public.cookie_flavors for all
  using (public.is_admin()) with check (public.is_admin());
create policy delivery_slots_read on public.delivery_slots for select using (true);
create policy delivery_slots_admin on public.delivery_slots for all
  using (public.is_admin()) with check (public.is_admin());

-- products: the public sees available products; admins see and manage all.
create policy products_read on public.products for select
  using (availability or public.is_admin());
create policy products_admin on public.products for all
  using (public.is_admin()) with check (public.is_admin());

-- orders: owner reads their own; admins read all and update status.
-- No INSERT policy on purpose: orders are created only by place_order().
create policy orders_select on public.orders for select
  using (user_id = (select auth.uid()) or public.is_admin());
create policy orders_admin_update on public.orders for update
  using (public.is_admin()) with check (public.is_admin());
revoke insert, delete on public.orders from anon, authenticated;
revoke update on public.orders from anon, authenticated;
grant update (status) on public.orders to authenticated;   -- RLS limits it to admins

create policy order_items_select on public.order_items for select
  using (
    public.is_admin() or exists (
      select 1 from public.orders o
      where o.id = order_items.order_id and o.user_id = (select auth.uid())
    )
  );
revoke insert, update, delete on public.order_items from anon, authenticated;

-- messages: anyone (including guests) can send; only admins read/manage.
create policy messages_insert on public.messages for insert
  to anon, authenticated with check (is_read = false);
create policy messages_admin on public.messages for all
  using (public.is_admin()) with check (public.is_admin());

-- reviews: public read; logged-in users manage their own.
create policy reviews_read on public.reviews for select using (true);
create policy reviews_insert on public.reviews for insert
  to authenticated with check (user_id = (select auth.uid()));
create policy reviews_update on public.reviews for update
  to authenticated using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));
create policy reviews_delete on public.reviews for delete
  to authenticated using (user_id = (select auth.uid()) or public.is_admin());

-- ════════════════════════════════════════════════════════════════════════════
-- Functions (RPC)
-- ════════════════════════════════════════════════════════════════════════════

-- Login with "email or username" (auth.php accepted both). The app calls this
-- first, then signs in with the returned email.
-- Trade-off: it reveals whether an email/username exists. Drop the username
-- path if you'd rather have email-only login.
create function public.email_for_login(p_identity text)
returns text
language sql stable security definer set search_path = ''
as $$
  select u.email::text
  from auth.users u
  left join public.profiles p on p.id = u.id
  where lower(u.email) = lower(btrim(p_identity))
     or lower(p.username) = lower(btrim(p_identity))
  limit 1;
$$;

-- Friendly "username taken" check before sign-up (the unique index is the real guard).
create function public.username_available(p_username text)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select not exists (
    select 1 from public.profiles where lower(username) = lower(btrim(p_username))
  );
$$;

-- Reviews with usernames (profiles are private, so this reads them server-side).
create function public.get_product_reviews(p_product_id bigint, p_limit int default 20)
returns table (rating smallint, comment text, created_at timestamptz, username text, is_mine boolean)
language sql stable security definer set search_path = ''
as $$
  select r.rating, r.comment, r.created_at, p.username,
         r.user_id = (select auth.uid()) as is_mine
  from public.reviews r
  join public.profiles p on p.id = r.user_id
  where r.product_id = p_product_id
  order by r.created_at desc
  limit least(greatest(p_limit, 1), 100);
$$;

-- "You Might Also Love": products most often ordered together with the cart,
-- topped up with random available products (replaces getFrequentlyBoughtTogether
-- plus its ORDER BY RAND() fallback in cart.php).
create function public.frequently_bought_together(p_product_ids bigint[], p_limit int default 6)
returns setof public.products
language sql stable security definer set search_path = ''
as $$
  with co as (
    select oi.product_id, count(*) as c
    from public.order_items oi
    where oi.order_id in (
            select order_id from public.order_items
            where product_id = any (coalesce(p_product_ids, '{}')))
      and oi.product_id is not null
    group by oi.product_id
  )
  select p.*
  from public.products p
  left join co on co.product_id = p.id
  where p.availability
    and not (p.id = any (coalesce(p_product_ids, '{}')))
  order by coalesce(co.c, 0) desc, random()
  limit least(greatest(p_limit, 1), 20);
$$;

-- Checkout (replaces the transaction in checkout.php).
--   p_items        [{"product_id": 12, "qty": 2}, ...]
--   p_custom_boxes [{"box_size": 6, "flavors": ["Biscoff", "S'mores"]}, ...]
-- Prices come from the database, never from the app. The payment screenshot must
-- already be uploaded to payment-proofs/<user id>/<file>.
create function public.place_order(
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
  v_today     date := (now() at time zone 'Asia/Manila')::date;  -- shop runs on Philippine time
  v_order_id  bigint;
  v_total     numeric(10,2) := 0;
  v_name      text := btrim(coalesce(p_customer_name, ''));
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

  -- Same rules as checkout.php, now enforced on the server:
  if v_name = '' or char_length(v_name) > 120 then
    raise exception 'Full name is required.';
  end if;
  if p_delivery_date is null then
    raise exception 'Please select a delivery/pick-up date.';
  end if;
  if p_delivery_date < v_today + 1 then
    raise exception 'Orders must be placed at least 1 day in advance.';
  end if;
  if p_delivery_date > v_today + 30 then
    raise exception 'Please choose a date within the next 30 days.';
  end if;
  if extract(dow from p_delivery_date) = 0 then
    raise exception 'We''re closed on Sundays! Please select another day.';
  end if;
  if v_time is not null and not exists (select 1 from public.delivery_slots where label = v_time) then
    raise exception 'Invalid time slot.';
  end if;
  if p_payment_method not in ('cod', 'gcash', 'paymaya') then
    raise exception 'Invalid payment method.';
  end if;
  if p_payment_method <> 'cod' then
    if p_payment_screenshot_path is null
       or split_part(p_payment_screenshot_path, '/', 1) <> v_uid::text then
      raise exception 'Please upload your payment screenshot.';
    end if;
  end if;
  if char_length(coalesce(p_customer_phone, '')) > 40
     or char_length(coalesce(p_customer_address, '')) > 255
     or char_length(coalesce(v_notes, '')) > 255 then
    raise exception 'One of the fields is too long.';
  end if;

  insert into public.orders (
    user_id, status, total, customer_name, customer_phone, customer_address,
    delivery_date, delivery_time, delivery_notes, payment_method, payment_screenshot_path
  ) values (
    v_uid, 'Pending', 0, v_name,
    nullif(btrim(coalesce(p_customer_phone, '')), ''),
    nullif(btrim(coalesce(p_customer_address, '')), ''),
    p_delivery_date, v_time, v_notes, p_payment_method,
    case when p_payment_method = 'cod' then null else p_payment_screenshot_path end
  ) returning id into v_order_id;

  -- Regular products
  for v_item in select * from jsonb_array_elements(coalesce(p_items, '[]'::jsonb)) loop
    v_qty := (v_item ->> 'qty')::int;
    if v_qty is null or v_qty < 1 or v_qty > 99 then
      raise exception 'Invalid quantity.';
    end if;
    select * into v_product from public.products
      where id = (v_item ->> 'product_id')::bigint and availability;
    if not found then
      raise exception 'A product in your cart is no longer available.';
    end if;
    v_line := v_product.price * v_qty;
    insert into public.order_items (order_id, product_id, product_name, price, quantity, line_total)
    values (v_order_id, v_product.id, v_product.name, v_product.price, v_qty, v_line);
    v_total := v_total + v_line;
    v_count := v_count + 1;
  end loop;

  -- Build-Your-Own boxes (priced from box_sizes, flavors validated)
  for v_box in select * from jsonb_array_elements(coalesce(p_custom_boxes, '[]'::jsonb)) loop
    select * into v_size from public.box_sizes where pieces = (v_box ->> 'box_size')::int;
    if not found then
      raise exception 'Invalid box size.';
    end if;
    select coalesce(array_agg(f), '{}') into v_flavors
      from jsonb_array_elements_text(coalesce(v_box -> 'flavors', '[]'::jsonb)) as f;
    if coalesce(array_length(v_flavors, 1), 0) < 1 then
      raise exception 'Select at least 1 flavor for your custom box.';
    end if;
    if array_length(v_flavors, 1) > v_size.pieces then
      raise exception 'Too many flavors for a %-piece box.', v_size.pieces;
    end if;
    foreach v_flavor in array v_flavors loop
      if not exists (select 1 from public.cookie_flavors where name = v_flavor and available) then
        raise exception 'Unknown flavor: %', v_flavor;
      end if;
    end loop;
    insert into public.order_items (order_id, product_id, product_name, price, quantity, line_total, custom_box)
    values (
      v_order_id, null,
      v_size.pieces || '-pc Custom Cookie Box (' || array_to_string(v_flavors, ', ') || ')',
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

-- Function permissions. Supabase grants EXECUTE to anon/authenticated by default,
-- so revoke first, then grant only what each function needs.
revoke execute on function public.is_admin()                          from public, anon, authenticated;
revoke execute on function public.handle_new_user()                   from public, anon, authenticated;
revoke execute on function public.touch_review()                      from public, anon, authenticated;
revoke execute on function public.email_for_login(text)               from public, anon, authenticated;
revoke execute on function public.username_available(text)            from public, anon, authenticated;
revoke execute on function public.get_product_reviews(bigint, int)    from public, anon, authenticated;
revoke execute on function public.frequently_bought_together(bigint[], int) from public, anon, authenticated;
revoke execute on function public.place_order(jsonb, jsonb, text, text, text, date, text, text, text, text)
                                                                       from public, anon, authenticated;

grant execute on function public.is_admin()                           to anon, authenticated;  -- used inside RLS policies
grant execute on function public.email_for_login(text)                to anon, authenticated;
grant execute on function public.username_available(text)             to anon, authenticated;
grant execute on function public.get_product_reviews(bigint, int)     to anon, authenticated;
grant execute on function public.frequently_bought_together(bigint[], int) to anon, authenticated;
grant execute on function public.place_order(jsonb, jsonb, text, text, text, date, text, text, text, text)
                                                                       to authenticated;

-- ════════════════════════════════════════════════════════════════════════════
-- Storage
--   product-images  PUBLIC   admin uploads menu photos (replaces the "Image URL" box)
--   payment-proofs  PRIVATE  customers upload to <their user id>/…; only they and
--                            admins can read (PHP's uploads/payments/ was web-readable)
-- ════════════════════════════════════════════════════════════════════════════
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values
  ('product-images', 'product-images', true,  5242880, array['image/jpeg', 'image/png', 'image/webp']),
  ('payment-proofs', 'payment-proofs', false, 5242880, array['image/jpeg', 'image/png', 'image/webp', 'image/gif'])
on conflict (id) do nothing;

create policy product_images_admin_write on storage.objects for insert
  to authenticated with check (bucket_id = 'product-images' and public.is_admin());
create policy product_images_admin_update on storage.objects for update
  to authenticated using (bucket_id = 'product-images' and public.is_admin());
create policy product_images_admin_delete on storage.objects for delete
  to authenticated using (bucket_id = 'product-images' and public.is_admin());

create policy payment_proofs_upload on storage.objects for insert
  to authenticated with check (
    bucket_id = 'payment-proofs'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );
create policy payment_proofs_read on storage.objects for select
  to authenticated using (
    bucket_id = 'payment-proofs'
    and ((storage.foldername(name))[1] = (select auth.uid())::text or public.is_admin())
  );
