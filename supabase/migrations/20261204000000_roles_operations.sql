-- Align roles, order statuses and operational access with the Flutter app.
begin;

alter table public.profiles drop constraint if exists profiles_role_check;
update public.profiles set role = 'customer' where role = 'user';
alter table public.profiles alter column role set default 'customer';
alter table public.profiles
  add constraint profiles_role_check check (role in ('customer', 'staff', 'admin'));

create or replace function public.current_user_role()
returns text
language sql stable security definer set search_path = ''
as $$
  select coalesce(
    (select p.role from public.profiles p where p.id = (select auth.uid())),
    'customer'
  );
$$;

create or replace function public.is_admin()
returns boolean
language sql stable security definer set search_path = ''
as $$
  select public.current_user_role() = 'admin';
$$;

create or replace function public.is_staff_or_admin()
returns boolean
language sql stable security definer set search_path = ''
as $$
  select public.current_user_role() in ('staff', 'admin');
$$;

-- Ignore all client metadata except profile fields explicitly intended for signup.
create or replace function public.handle_new_user()
returns trigger
language plpgsql security definer set search_path = ''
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
    nullif(left(btrim(coalesce(new.raw_user_meta_data ->> 'phone', '')), 40), ''),
    nullif(left(btrim(coalesce(new.raw_user_meta_data ->> 'address', '')), 255), '')
  );
  return new;
end;
$$;

drop policy if exists profiles_select on public.profiles;
drop policy if exists profiles_update on public.profiles;
create policy profiles_select on public.profiles for select
  using (id = (select auth.uid()) or public.is_admin());
create policy profiles_update on public.profiles for update
  to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()));
revoke insert, update, delete on public.profiles from anon, authenticated;
grant update (username, phone, address) on public.profiles to authenticated;

alter table public.orders drop constraint if exists orders_status_check;
update public.orders set status = 'Preparing' where status = 'Processing';
alter table public.orders
  add constraint orders_status_check
  check (status in (
    'Pending', 'Received', 'Preparing', 'Ready', 'Out for delivery',
    'Completed', 'Cancelled'
  ));

drop policy if exists products_read on public.products;
drop policy if exists products_admin on public.products;
create policy products_read on public.products for select
  using (availability or public.is_staff_or_admin());
create policy products_ops on public.products for all
  to authenticated
  using (public.is_staff_or_admin())
  with check (public.is_staff_or_admin());
grant select on public.products to anon, authenticated;
grant insert, update, delete on public.products to authenticated;
grant select on public.categories to anon, authenticated;

drop policy if exists orders_select on public.orders;
drop policy if exists orders_admin_update on public.orders;
create policy orders_select on public.orders for select
  to authenticated
  using (user_id = (select auth.uid()) or public.is_staff_or_admin());
create policy orders_ops_update on public.orders for update
  to authenticated
  using (public.is_staff_or_admin())
  with check (public.is_staff_or_admin());
revoke insert, update, delete on public.orders from anon, authenticated;
grant update (status) on public.orders to authenticated;

drop policy if exists order_items_select on public.order_items;
create policy order_items_select on public.order_items for select
  to authenticated
  using (
    public.is_staff_or_admin()
    or exists (
      select 1 from public.orders o
      where o.id = order_items.order_id and o.user_id = (select auth.uid())
    )
  );
grant select on public.orders, public.order_items to authenticated;

revoke execute on function public.current_user_role() from public, anon, authenticated;
revoke execute on function public.is_staff_or_admin() from public, anon, authenticated;
grant execute on function public.current_user_role() to anon, authenticated;
grant execute on function public.is_admin() to anon, authenticated;
grant execute on function public.is_staff_or_admin() to anon, authenticated;

commit;
