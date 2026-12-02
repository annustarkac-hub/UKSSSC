// Scheduled sweep (e.g. every 5 minutes via Supabase Cron / pg_net) that
// finalizes attempts whose server expiry has passed even if the student never
// reconnects. Attempts are also expired lazily on every read/write, so this is
// a convenience, not a correctness requirement. Requires the service-role key
// as bearer token (set `verify_jwt = true`, call with the service key).
import { error, json, requestIdOf } from '../_shared/http.ts';
import { serviceClient } from '../_shared/supabase.ts';

Deno.serve(async (req) => {
  const rid = requestIdOf(req);
  const auth = req.headers.get('authorization') ?? '';
  if (auth !== `Bearer ${Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')}`) {
    return error(req, 401, 'UNAUTHORIZED', 'Service credentials required', rid);
  }
  const { data, error: e } = await serviceClient().rpc('system_expire_overdue_attempts');
  if (e) return error(req, 500, 'SWEEP_FAILED', 'Sweep failed', rid);
  return json(req, 200, { ok: true, expired: data }, rid);
});
