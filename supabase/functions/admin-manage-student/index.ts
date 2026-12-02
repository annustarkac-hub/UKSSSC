// POST { student_id, action: "SUSPEND" | "REACTIVATE" | "REVOKE_SESSIONS", reason }
// 1. Authorization + audited state change happen in SQL with the caller's JWT
//    (admin_set_student_suspension requires SUPPORT_ADMIN / SUPER_ADMIN).
// 2. Only then is the service role used, for Auth-level actions (ban / sign-out)
//    that SQL cannot perform.
import { corsHeaders, error, fromDbError, json, log, requestIdOf } from '../_shared/http.ts';
import { serviceClient, userClient } from '../_shared/supabase.ts';

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const BAN_DURATION = '876000h'; // ~100 years; lifted on reactivation

Deno.serve(async (req) => {
  const rid = requestIdOf(req);
  if (req.method === 'OPTIONS') return new Response(null, { headers: corsHeaders(req) });
  if (req.method !== 'POST') return error(req, 405, 'METHOD_NOT_ALLOWED', 'Use POST', rid);
  let body: { student_id?: string; action?: string; reason?: string };
  try {
    body = await req.json();
  } catch {
    return error(req, 400, 'INVALID_REQUEST', 'Body must be JSON', rid);
  }
  const { student_id, action, reason } = body;
  if (!student_id || !UUID.test(student_id)) {
    return error(req, 400, 'INVALID_REQUEST', 'student_id must be a UUID', rid);
  }
  if (!['SUSPEND', 'REACTIVATE', 'REVOKE_SESSIONS'].includes(action ?? '')) {
    return error(req, 400, 'INVALID_REQUEST', 'Unknown action', rid);
  }
  if (!reason || reason.trim().length < 5) {
    return error(req, 400, 'REASON_REQUIRED', 'A reason (min 5 chars) is required', rid);
  }

  const user = userClient(req);
  if (action === 'REVOKE_SESSIONS') {
    // authorize by calling a role-checked RPC that has no side effects
    const { error: authErr } = await user.rpc('admin_search_students', { p_query: student_id, p_limit: 1 });
    if (authErr) return fromDbError(req, authErr, rid);
  } else {
    const { error: dbErr } = await user.rpc('admin_set_student_suspension', {
      p_student_id: student_id,
      p_suspend: action === 'SUSPEND',
      p_reason: reason,
    });
    if (dbErr) return fromDbError(req, dbErr, rid);
  }

  const admin = serviceClient();
  if (action === 'SUSPEND' || action === 'REACTIVATE') {
    const { error: banErr } = await admin.auth.admin.updateUserById(student_id, {
      ban_duration: action === 'SUSPEND' ? BAN_DURATION : 'none',
    });
    if (banErr) {
      log('error', 'auth_ban_failed', { request_id: rid, action });
      return error(
        req,
        502,
        'AUTH_UPDATE_FAILED',
        'Suspension recorded, but the Auth ban could not be applied. Retry.',
        rid,
      );
    }
  }
  if (action === 'SUSPEND' || action === 'REVOKE_SESSIONS') {
    // Refresh tokens are revoked; access tokens expire at their JWT expiry.
    const { error: soErr } = await admin.rpc('system_revoke_sessions', { p_user_id: student_id });
    if (soErr) log('warn', 'session_revoke_failed', { request_id: rid });
  }
  log('info', 'student_managed', { request_id: rid, action });
  return json(req, 200, { ok: true, action }, rid);
});
