// Shared HTTP helpers for Edge Functions: CORS, structured errors, request ids.
export const allowedOrigins = (Deno.env.get('ALLOWED_ORIGINS') ?? '')
  .split(',').map((s) => s.trim()).filter(Boolean);

export function corsHeaders(req: Request): HeadersInit {
  const origin = req.headers.get('origin') ?? '';
  const allow = allowedOrigins.includes(origin) ? origin : (allowedOrigins[0] ?? '');
  return {
    'Access-Control-Allow-Origin': allow,
    'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type, x-request-id',
    'Access-Control-Allow-Methods': 'POST, OPTIONS',
    Vary: 'Origin',
  };
}

export function json(req: Request, status: number, body: unknown, requestId: string): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders(req), 'content-type': 'application/json', 'x-request-id': requestId },
  });
}

/** Stable error envelope; never includes stack traces or secrets. */
export function error(
  req: Request,
  status: number,
  code: string,
  message: string,
  requestId: string,
  details: unknown = {},
) {
  return json(req, status, { ok: false, error: { code, message, details, request_id: requestId } }, requestId);
}

/** Map a PostgREST/RPC error (message = stable code) to an HTTP response. */
export function fromDbError(
  req: Request,
  e: { message?: string; details?: string | null; code?: string },
  requestId: string,
) {
  const code = (e.message ?? 'INTERNAL').split(/\s/)[0];
  let details: unknown = {};
  try {
    details = e.details ? JSON.parse(e.details) : {};
  } catch {
    details = {};
  }
  const status = code === 'UNAUTHORIZED'
    ? 401
    : code === 'FORBIDDEN' || code === 'ACCOUNT_SUSPENDED'
    ? 403
    : code === 'NOT_FOUND'
    ? 404
    : /^[A-Z_]+$/.test(code)
    ? 400
    : 500;
  return error(
    req,
    status,
    /^[A-Z_]+$/.test(code) ? code : 'INTERNAL',
    status === 500 ? 'Unexpected error' : code,
    requestId,
    details,
  );
}

export function log(level: 'info' | 'warn' | 'error', event: string, fields: Record<string, unknown>) {
  // Structured log line. Never log tokens, OTPs, answer keys or raw personal data.
  console[level](JSON.stringify({ level, event, ts: new Date().toISOString(), ...fields }));
}

export function requestIdOf(req: Request): string {
  const given = req.headers.get('x-request-id') ?? '';
  return /^[A-Za-z0-9-]{8,64}$/.test(given) ? given : crypto.randomUUID();
}
