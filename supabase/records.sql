begin;
create table if not exists public.app_records (
  owner_id uuid not null references auth.users(id) on delete cascade,
  app text not null check (app in ('Ops','Learn')),
  collection text not null,
  payload jsonb not null,
  revision bigint not null check (revision > 0),
  primary key (owner_id, app, collection)
);
alter table public.app_records enable row level security;
revoke all on public.app_records from public, anon, authenticated;
grant select,insert,update on public.app_records to authenticated;
drop policy if exists own_records on public.app_records;
create policy own_records on public.app_records for all to authenticated
  using ((select auth.uid()) = owner_id)
  with check ((select auth.uid()) = owner_id);
commit;
