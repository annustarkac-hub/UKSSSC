// POST { stream_id, file_name, csv, dry_run } -> staged DRAFT questions + row errors.
// Authorization happens in SQL (admin_stage_import requires CONTENT_ADMIN) using
// the caller's own JWT; this function never uses the service role.
import { MAX_IMPORT_BYTES, parseQuestionCsv } from '../_shared/csv.ts';
import { corsHeaders, error, fromDbError, json, log, requestIdOf } from '../_shared/http.ts';

export interface RpcClient {
  rpc(
    fn: string,
    args: Record<string, unknown>,
  ): PromiseLike<{ data: unknown; error: { message: string; details?: string | null } | null }>;
}

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const STRUCTURAL = new Set(['COLUMN_COUNT_MISMATCH', 'INVALID_TEXT_ENCODING']);

async function sha256Hex(text: string): Promise<string> {
  const buf = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(text));
  return [...new Uint8Array(buf)].map((b) => b.toString(16).padStart(2, '0')).join('');
}

export async function handle(req: Request, makeClient: (req: Request) => RpcClient): Promise<Response> {
  const rid = requestIdOf(req);
  if (req.method === 'OPTIONS') return new Response(null, { headers: corsHeaders(req) });
  if (req.method !== 'POST') return error(req, 405, 'METHOD_NOT_ALLOWED', 'Use POST', rid);
  if (!req.headers.get('authorization')) return error(req, 401, 'UNAUTHORIZED', 'Sign in required', rid);
  const len = Number(req.headers.get('content-length') ?? '0');
  if (len > MAX_IMPORT_BYTES + 64 * 1024) return error(req, 413, 'FILE_TOO_LARGE', 'CSV exceeds 5 MB', rid);

  let body: { stream_id?: unknown; file_name?: unknown; csv?: unknown; dry_run?: unknown };
  try {
    body = await req.json();
  } catch {
    return error(req, 400, 'INVALID_REQUEST', 'Body must be JSON', rid);
  }
  if (typeof body.stream_id !== 'string' || !UUID.test(body.stream_id)) {
    return error(req, 400, 'INVALID_REQUEST', 'stream_id must be a UUID', rid);
  }
  if (typeof body.csv !== 'string' || body.csv.length === 0) {
    return error(req, 400, 'INVALID_REQUEST', 'csv text is required', rid);
  }
  const fileName = typeof body.file_name === 'string' ? body.file_name.slice(0, 200) : 'upload.csv';
  const dryRun = body.dry_run !== false;

  const parsed = parseQuestionCsv(body.csv);
  if (parsed.headerErrors.length) {
    return error(req, 400, 'CSV_INVALID', 'The CSV header or file is invalid', rid, {
      header_errors: parsed.headerErrors,
    });
  }
  const structural = new Map(
    parsed.errors.filter((e) => e.errors.some((x) => STRUCTURAL.has(x))).map((e) => [e.row, e.errors]),
  );
  const sendable = parsed.rows.filter((r) => !structural.has(r.row_number));

  const { data, error: dbErr } = await makeClient(req).rpc('admin_stage_import', {
    p_stream_id: body.stream_id,
    p_file_name: fileName,
    p_file_sha256: await sha256Hex(body.csv),
    p_rows: sendable,
    p_dry_run: dryRun,
  });
  if (dbErr) {
    log('warn', 'import_rejected', { request_id: rid, code: dbErr.message });
    return fromDbError(req, dbErr, rid);
  }
  const result = data as { row_errors: { row: number; errors: string[] }[]; total_rows: number; rejected_rows: number };
  for (const [row, errors] of structural) result.row_errors.push({ row, errors });
  result.row_errors.sort((a, b) => a.row - b.row);
  result.total_rows += structural.size;
  result.rejected_rows += structural.size;
  log('info', 'import_staged', {
    request_id: rid,
    dry_run: dryRun,
    total: result.total_rows,
    rejected: result.rejected_rows,
  });
  return json(req, 200, result, rid);
}
