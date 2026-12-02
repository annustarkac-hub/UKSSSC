import { useState } from 'react';
import { parseQuestionCsv, csvTemplate } from '@shared/csv.ts';
import { callFunction } from '../../lib/api';
import { Button, Card, EmptyState, ErrorState, PageHeader, Table, Td } from '../../components/ui';
import { StreamPicker, useStreamParam } from '../../components/StreamPicker';

interface StageResult { batch_id: string | null; dry_run: boolean; total_rows: number; accepted_rows: number; rejected_rows: number; row_errors: { row: number; errors: string[] }[]; note: string }

export function ImportPage() {
  const [streamId, setStreamId] = useStreamParam();
  const [csv, setCsv] = useState<{ name: string; text: string } | null>(null);
  const [result, setResult] = useState<StageResult | null>(null);
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState<unknown>(null);
  const local = csv ? parseQuestionCsv(csv.text) : null;

  const run = async (dryRun: boolean) => {
    if (!csv) return;
    setBusy(true); setErr(null);
    try { setResult(await callFunction<StageResult>('admin-import-questions', { stream_id: streamId, file_name: csv.name, csv: csv.text, dry_run: dryRun })); }
    catch (e) { setErr(e); } finally { setBusy(false); }
  };
  const download = () => {
    const url = URL.createObjectURL(new Blob([csvTemplate()], { type: 'text/csv' }));
    const a = document.createElement('a'); a.href = url; a.download = 'question-import-template.csv'; a.click(); URL.revokeObjectURL(url);
  };

  return (
    <>
      <PageHeader title="Bulk Import" description="CSV rows are validated row by row and staged as DRAFT / UNVERIFIED questions only. Every staged question still needs reviewer approval. See docs/CSV_IMPORT_GUIDE.md."
        actions={<Button variant="secondary" onClick={download}>Download CSV template</Button>} />
      <StreamPicker value={streamId} onChange={(v) => { setStreamId(v); setResult(null); }} />
      {streamId && (
        <div className="mt-4 space-y-4">
          <Card title="1. Choose file">
            <label htmlFor="csv-file" className="block text-sm font-medium">CSV file (UTF-8, ≤ 5 MB, ≤ 2000 rows)</label>
            <input id="csv-file" type="file" accept=".csv,text/csv" className="mt-1 text-sm" onChange={async (e) => {
              const f = e.target.files?.[0]; setResult(null);
              setCsv(f ? { name: f.name, text: await f.text() } : null);
            }} />
            {local && local.headerErrors.length > 0 && <ErrorState error={new Error(`Header problems: ${local.headerErrors.join(', ')}`)} />}
            {local && local.headerErrors.length === 0 && (
              <p className="mt-2 text-sm">{local.rows.length} data rows parsed locally; {local.errors.length} with obvious problems. The server re-checks topic, source, duplicates and PYQ rules.</p>
            )}
          </Card>
          <Card title="2. Validate, then stage">
            <div className="flex gap-2">
              <Button variant="secondary" busy={busy} disabled={!csv || !!local?.headerErrors.length} onClick={() => void run(true)}>Validate (dry run)</Button>
              <Button busy={busy} disabled={!result?.dry_run || result.accepted_rows === 0} onClick={() => void run(false)}>Stage {result?.accepted_rows ?? 0} valid rows as drafts</Button>
            </div>
            {err != null && <ErrorState error={err} />}
            {result && (
              <div className="mt-3 space-y-2">
                <p className="text-sm"><strong>{result.dry_run ? 'Dry run' : `Staged (batch ${result.batch_id})`}</strong>: {result.total_rows} rows · {result.accepted_rows} valid · {result.rejected_rows} rejected. {result.note}</p>
                {result.row_errors.length === 0 ? <EmptyState title="No row errors." /> : (
                  <Table caption="Row errors" head={['Row', 'Errors']}>
                    {result.row_errors.map((r) => <tr key={r.row}><Td>{r.row}</Td><Td>{r.errors.join(', ')}</Td></tr>)}
                  </Table>
                )}
              </div>
            )}
          </Card>
        </div>
      )}
    </>
  );
}
