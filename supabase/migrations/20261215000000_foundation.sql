begin;
create function public.life_stamp() returns trigger
language plpgsql set search_path = '' as $$
begin
  if tg_op = 'UPDATE' then
    new.id := old.id;
    new.created_at := old.created_at;
  else
    new.created_at := clock_timestamp();
  end if;
  new.updated_at := clock_timestamp();
  return new;
end;
$$;
revoke all on function public.life_stamp() from public, anon, authenticated;

do $$
declare
  t text;
begin
  foreach t in array array['profiles','shifts','ar','ap'] loop
    execute format('create table public.%I (
      id uuid primary key default gen_random_uuid(),
      user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
      created_at timestamptz not null default now(),
      updated_at timestamptz not null default now()
    )', t);
    execute format('create index on public.%I (user_id, updated_at, id)', t);
    execute format('create trigger stamp before insert or update on public.%I
                    for each row execute function public.life_stamp()', t);
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from public, anon, authenticated', t);
    execute format('grant select, insert, update, delete on public.%I to authenticated', t);
    execute format('create policy owner_only on public.%I for all to authenticated
      using ((select auth.uid()) = user_id)
      with check ((select auth.uid()) = user_id)', t);
  end loop;
end $$;
alter table public.profiles add unique (user_id);
commit;
