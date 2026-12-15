-- Run as database administrator. Never place service-role credentials in the client.
create table if not exists public.profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  full_name text,
  country text,
  age integer check (age between 0 and 130),
  place_of_birth text,
  highest_education text,
  photo_path text
);
alter table public.profiles enable row level security;
revoke all on public.profiles from anon, authenticated;
grant select on public.profiles to authenticated;
drop policy if exists "Read own profile" on public.profiles;
create policy "Read own profile" on public.profiles for select to authenticated
using (auth.uid() = user_id);
insert into storage.buckets (id, name, public)
values ('profile-photos', 'profile-photos', false)
on conflict (id) do update set public = false;
drop policy if exists "Read own profile photo" on storage.objects;
create policy "Read own profile photo" on storage.objects for select to authenticated
using (bucket_id = 'profile-photos' and (storage.foldername(name))[1] = auth.uid()::text);
-- Provision the user and row externally; photo_path must be <user UUID>/<filename>.
