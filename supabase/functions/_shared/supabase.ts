import { createClient, type SupabaseClient } from '@supabase/supabase-js';

function env(name: string): string {
  const v = Deno.env.get(name);
  if (!v) throw new Error(`Missing required environment variable ${name}`);
  return v;
}

/** Client that acts AS the calling user (RLS + role checks in SQL apply). */
export function userClient(req: Request): SupabaseClient {
  const auth = req.headers.get('authorization') ?? '';
  return createClient(env('SUPABASE_URL'), env('SUPABASE_ANON_KEY'), {
    global: { headers: { Authorization: auth } },
    auth: { persistSession: false, autoRefreshToken: false },
  });
}

/** Service-role client. Use only AFTER the caller has been authorized. */
export function serviceClient(): SupabaseClient {
  return createClient(env('SUPABASE_URL'), env('SUPABASE_SERVICE_ROLE_KEY'), {
    auth: { persistSession: false, autoRefreshToken: false },
  });
}

/** Resolve the authenticated user from the bearer token, or null. */
export async function currentUser(req: Request) {
  const { data, error } = await userClient(req).auth.getUser();
  if (error || !data.user) return null;
  return data.user;
}
