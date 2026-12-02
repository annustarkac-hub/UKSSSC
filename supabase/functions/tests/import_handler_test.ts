import { assertEquals } from '@std/assert';
import { handle, type RpcClient } from '../admin-import-questions/handler.ts';

const STREAM = '11111111-1111-4111-8111-111111111111';
const head =
  'section_key,topic_id,content_type,question_hi,correct_option,source_id,source_locator,option_a_hi,option_b_hi';

function fakeClient(
  calls: unknown[],
  reply: { data?: unknown; error?: { message: string; details?: string } },
): (r: Request) => RpcClient {
  return () => ({
    rpc: (fn, args) => {
      calls.push({ fn, args });
      return Promise.resolve({ data: reply.data ?? null, error: reply.error ?? null });
    },
  });
}

const req = (body: unknown, auth = true) =>
  new Request('http://x/admin-import-questions', {
    method: 'POST',
    body: JSON.stringify(body),
    headers: { 'content-type': 'application/json', ...(auth ? { authorization: 'Bearer user-jwt' } : {}) },
  });

Deno.test('rejects unauthenticated and malformed requests without calling the DB', async () => {
  const calls: unknown[] = [];
  const mk = fakeClient(calls, {});
  assertEquals((await handle(req({}, false), mk)).status, 401);
  assertEquals((await handle(req({ stream_id: 'nope', csv: 'a' }), mk)).status, 400);
  const bad = await handle(req({ stream_id: STREAM, csv: 'foo\n' }), mk);
  assertEquals(bad.status, 400);
  assertEquals((await bad.json()).error.code, 'CSV_INVALID');
  assertEquals(calls.length, 0);
});

Deno.test('stages via user-scoped RPC, defaults to dry-run, merges structural errors', async () => {
  const calls: { fn: string; args: Record<string, unknown> }[] = [];
  const mk = fakeClient(calls, {
    data: { ok: true, total_rows: 1, accepted_rows: 1, rejected_rows: 0, row_errors: [] },
  });
  const csv = [head, 'gk,t1,ORIGINAL_PRACTICE,प्रश्न,A,s1,p.1,क,ख', 'gk,t1,ORIGINAL_PRACTICE,x,A,s1,p.1'].join('\n');
  const res = await handle(req({ stream_id: STREAM, csv, file_name: 'q.csv' }), mk);
  assertEquals(res.status, 200);
  const body = await res.json();
  assertEquals(calls[0].fn, 'admin_stage_import');
  assertEquals(calls[0].args.p_dry_run, true);
  assertEquals((calls[0].args.p_rows as unknown[]).length, 1);
  assertEquals(String(calls[0].args.p_file_sha256).length, 64);
  assertEquals(body.rejected_rows, 1);
  assertEquals(body.row_errors, [{ row: 3, errors: ['COLUMN_COUNT_MISMATCH'] }]);
});

Deno.test('maps DB authorization errors to 403 with stable code', async () => {
  const mk = fakeClient([], { error: { message: 'FORBIDDEN', details: '{"required_roles":["CONTENT_ADMIN"]}' } });
  const res = await handle(
    req({ stream_id: STREAM, csv: head + '\n' + 'gk,t1,ORIGINAL_PRACTICE,प्रश्न,A,s1,p.1,क,ख' }),
    mk,
  );
  assertEquals(res.status, 403);
  const body = await res.json();
  assertEquals(body.error.code, 'FORBIDDEN');
  assertEquals(typeof body.error.request_id, 'string');
});
