-- Revoke all refresh tokens / sessions for a user (used after suspension or on
-- request). Access tokens already issued remain valid until their JWT expiry,
-- which is why every student RPC also checks `profiles.suspended_at`.
create or replace function public.system_revoke_sessions(p_user_id uuid) returns integer
language plpgsql security definer set search_path = public, pg_temp as $$
declare n integer := 0;
begin
  if coalesce(auth.role(), '') <> 'service_role' and current_user not in ('postgres', 'service_role') then
    raise exception 'FORBIDDEN' using errcode = '42501';
  end if;
  if to_regclass('auth.sessions') is not null then
    execute 'delete from auth.sessions where user_id = $1' using p_user_id;
    get diagnostics n = row_count;
  end if;
  insert into public.audit_logs(actor_id, action, entity_type, entity_id, reason)
  values (null, 'REVOKE_SESSIONS', 'auth.sessions', p_user_id::text, 'service operation');
  return n;
end $$;
revoke execute on function public.system_revoke_sessions(uuid) from public, anon, authenticated;
grant execute on function public.system_revoke_sessions(uuid) to service_role;
