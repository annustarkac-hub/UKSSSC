// POST {} with the user's JWT -> permanently deletes the caller's account.
// Cascades remove profile, selections, attempts, responses, bookmarks, reports
// and integrity events (see migrations). Admin accounts must be offboarded by a
// super admin first.
import { corsHeaders, error, json, log, requestIdOf } from '../_shared/http.ts';
import { currentUser, serviceClient, userClient } from '../_shared/supabase.ts';

Deno.serve(async (req) => {
  const rid = requestIdOf(req);
  if (req.method === 'OPTIONS') return new Response(null, { headers: corsHeaders(req) });
  if (req.method !== 'POST') return error(req, 405, 'METHOD_NOT_ALLOWED', 'Use POST', rid);
  const user = await currentUser(req);
  if (!user) return error(req, 401, 'UNAUTHORIZED', 'Sign in required', rid);
  const { data: roles } = await userClient(req).rpc('my_admin_roles');
  if (Array.isArray(roles) && roles.length > 0) {
    return error(req, 409, 'ADMIN_ACCOUNT', 'Admin roles must be revoked before deleting this account.', rid);
  }
  const { error: delErr } = await serviceClient().auth.admin.deleteUser(user.id);
  if (delErr) {
    log('error', 'account_delete_failed', { request_id: rid });
    return error(req, 500, 'DELETE_FAILED', 'Account could not be deleted. Please contact support.', rid);
  }
  log('info', 'account_deleted', { request_id: rid });
  return json(req, 200, { ok: true }, rid);
});
