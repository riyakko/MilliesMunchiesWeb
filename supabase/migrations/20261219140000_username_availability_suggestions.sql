-- Username availability check and guaranteed-untaken suggestions RPC.
-- `public.profiles` already enforces case-insensitive uniqueness via
-- `profiles_username_key` on `(lower(username))`. Because `profiles` RLS
-- prevents users from reading other users' rows, this SECURITY DEFINER RPC
-- returns ONLY `{ available: boolean, suggestions: text[] }` with zero PII.

create or replace function public.check_username_availability(
  p_username text
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_trimmed    text := btrim(coalesce(p_username, ''));
  v_uid        uuid := (select auth.uid());
  v_taken      boolean;
  v_base       text;
  v_candidate  text;
  v_suffix     text;
  v_suffixes   text[] := array[
    '2', '3', '7', '24', '26', '_ph', '_bakes', '_sweet', '99', '101'
  ];
  v_suggestions text[] := array[]::text[];
  v_attempt    int := 0;
begin
  if char_length(v_trimmed) < 3 or char_length(v_trimmed) > 80 then
    return jsonb_build_object(
      'available', false,
      'suggestions', '[]'::jsonb
    );
  end if;

  select exists (
    select 1
    from public.profiles p
    where lower(p.username) = lower(v_trimmed)
      and (v_uid is null or p.id <> v_uid)
  ) into v_taken;

  if not v_taken then
    return jsonb_build_object(
      'available', true,
      'suggestions', '[]'::jsonb
    );
  end if;

  -- Keep a clean base with room for suffixes (max column length is 80).
  v_base := left(v_trimmed, 70);

  foreach v_suffix in array v_suffixes loop
    exit when array_length(v_suggestions, 1) >= 4;
    v_candidate := v_base || v_suffix;
    if not exists (
      select 1
      from public.profiles p
      where lower(p.username) = lower(v_candidate)
    ) and not (lower(v_candidate) = any (
      select lower(s) from unnest(v_suggestions) as s
    )) then
      v_suggestions := array_append(v_suggestions, v_candidate);
    end if;
  end loop;

  -- Fallback random numeric suffixes if all standard suffixes are taken.
  while coalesce(array_length(v_suggestions, 1), 0) < 4 and v_attempt < 20 loop
    v_attempt := v_attempt + 1;
    v_candidate := v_base || floor(100 + random() * 899)::int::text;
    if not exists (
      select 1
      from public.profiles p
      where lower(p.username) = lower(v_candidate)
    ) and not (lower(v_candidate) = any (
      select lower(s) from unnest(v_suggestions) as s
    )) then
      v_suggestions := array_append(v_suggestions, v_candidate);
    end if;
  end loop;

  return jsonb_build_object(
    'available', false,
    'suggestions', to_jsonb(v_suggestions)
  );
end;
$$;

revoke all on function public.check_username_availability(text) from public;
grant execute on function public.check_username_availability(text) to anon, authenticated;
