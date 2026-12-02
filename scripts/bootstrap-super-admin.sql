-- One-time bootstrap of the FIRST super admin (run in the Supabase SQL editor or
-- with psql as the database owner). All later role changes go through the
-- audited admin_grant_role RPC from the admin panel.
--
--   psql "$DATABASE_URL" -v email='owner@example.com' -f scripts/bootstrap-super-admin.sql
--
-- The user must already have signed up (Auth → Users).
\set ON_ERROR_STOP on
select set_config('bootstrap.email', :'email', false);
do $$
declare v_uid uuid;
begin
  select id into v_uid from auth.users where lower(email) = lower(current_setting('bootstrap.email'));
  if v_uid is null then
    raise exception 'No auth user with that email. Sign up first.';
  end if;
  if exists (select 1 from public.user_roles where role = 'SUPER_ADMIN' and revoked_at is null) then
    raise exception 'A super admin already exists; use the admin panel (audited) instead.';
  end if;
  perform set_config('app.audit_reason', 'bootstrap first super admin', true);
  insert into public.user_roles(user_id, role, reason) values (v_uid, 'SUPER_ADMIN', 'bootstrap');
  raise notice 'Granted SUPER_ADMIN to %', v_uid;
end $$;
