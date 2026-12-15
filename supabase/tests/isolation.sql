-- Run against a disposable migrated Supabase database as postgres.
begin;
insert into auth.users (id) values
 ('00000000-0000-4000-8000-000000000001'),
 ('00000000-0000-4000-8000-000000000002');
set local role authenticated;
set local request.jwt.claim.sub = '00000000-0000-4000-8000-000000000001';
do $$
declare
  t text;
  n integer;
begin
  foreach t in array array['profiles','shifts','ar','ap'] loop
    execute format('insert into public.%I default values', t);
    execute format('select count(*) from public.%I', t) into n;
    if n <> 1 then raise exception 'Owner read failed for %', t; end if;
    begin
      execute format('update public.%I set user_id = %L', t, '00000000-0000-4000-8000-000000000002');
      raise exception 'Ownership change allowed for %', t;
    exception when insufficient_privilege then null;
    end;
    perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000002',true);
    execute format('select count(*) from public.%I', t) into n;
    if n <> 0 then raise exception 'Foreign read allowed for %', t; end if;
    execute format('delete from public.%I', t);
    get diagnostics n = row_count;
    if n <> 0 then raise exception 'Foreign delete allowed for %', t; end if;
    perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000001',true);
  end loop;
end $$;
rollback;
