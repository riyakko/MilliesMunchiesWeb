begin;

create table public.ingredients (
  id bigint generated always as identity primary key,
  name text not null check (char_length(btrim(name)) between 1 and 120),
  category text check (category is null or char_length(category) <= 80),
  quantity numeric(12,3) not null default 0 check (quantity >= 0),
  unit text not null check (char_length(btrim(unit)) between 1 and 20),
  minimum_quantity numeric(12,3) not null default 0
    check (minimum_quantity >= 0),
  updated_at timestamptz not null default now()
);

create index ingredients_name_idx on public.ingredients (name);
alter table public.ingredients enable row level security;

create policy ingredients_admin_manage on public.ingredients for all
  to authenticated
  using (public.is_admin())
  with check (public.is_admin());

grant select, insert, update, delete on public.ingredients to authenticated;

create function public.touch_ingredient_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

create trigger ingredients_touch_updated_at
  before update on public.ingredients
  for each row execute function public.touch_ingredient_updated_at();

create function public.adjust_ingredient_quantity(
  p_ingredient_id bigint,
  p_amount numeric
)
returns void
language plpgsql
set search_path = ''
as $$
begin
  if p_amount = 0 then
    raise exception 'Adjustment amount must not be zero.';
  end if;

  update public.ingredients
  set quantity = quantity + p_amount
  where id = p_ingredient_id;

  if not found then
    raise exception 'Ingredient not found.';
  end if;
end;
$$;

revoke all on function public.touch_ingredient_updated_at()
  from public, anon, authenticated;
revoke all on function public.adjust_ingredient_quantity(bigint, numeric)
  from public, anon, authenticated;
grant execute on function public.adjust_ingredient_quantity(bigint, numeric)
  to authenticated;

do $$
begin
  alter publication supabase_realtime add table public.orders;
exception
  when duplicate_object then null;
end;
$$;

do $$
begin
  alter publication supabase_realtime add table public.ingredients;
exception
  when duplicate_object then null;
end;
$$;

commit;
