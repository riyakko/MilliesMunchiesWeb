begin;

alter table public.products
  add column ingredients text[] not null default '{}'::text[];

commit;
