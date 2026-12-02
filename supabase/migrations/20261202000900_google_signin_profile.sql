-- Google sign-in (Supabase Auth OAuth) stores the name as `full_name` / `name`
-- in raw_user_meta_data. Use it for the initial display name. No other Google
-- profile data (photo, email) is copied into `profiles`.
create or replace function private.tg_handle_new_user() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  insert into public.profiles(id, display_name)
  values (
    new.id,
    left(coalesce(
      nullif(btrim(new.raw_user_meta_data->>'display_name'), ''),
      nullif(btrim(new.raw_user_meta_data->>'full_name'), ''),
      nullif(btrim(new.raw_user_meta_data->>'name'), ''),
      'Student'), 80)
  )
  on conflict (id) do nothing;
  return new;
end $$;
