import { useState } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { supabase } from '../../lib/supabase';
import { callFunction, q } from '../../lib/api';
import { fmtDate } from '../../lib/i18n';
import { Badge, Button, Card, EmptyState, ErrorState, Field, Loading, PageHeader, Table, Td } from '../../components/ui';

interface AiJob {
  id: string; kind: string; status: string; stats: Record<string, number> | null; log: string[] | null;
  error: string | null; started_at: string; finished_at: string | null; triggered_by: string | null;
}
interface Ping { results: { provider: string; model: string; ok: boolean; detail: string }[] }
interface Pdf { url: string; text: string }

const FN = 'ai-content-pipeline';

export function AiPage() {
  const qc = useQueryClient();
  const [pdfUrl, setPdfUrl] = useState('');
  const jobs = useQuery({
    queryKey: ['ai_jobs'],
    refetchInterval: 15_000,
    queryFn: () => q<AiJob[]>(supabase.from('ai_jobs').select('*').order('started_at', { ascending: false }).limit(50)),
  });
  const aiCount = useQuery({
    queryKey: ['ai_question_count'],
    queryFn: async () => {
      const { count, error } = await supabase.from('questions').select('id', { count: 'exact', head: true })
        .eq('content_type', 'AI_PRACTICE').eq('status', 'APPROVED');
      if (error) throw error;
      return count ?? 0;
    },
  });
  const refresh = () => { void qc.invalidateQueries({ queryKey: ['ai_jobs'] }); void qc.invalidateQueries({ queryKey: ['ai_question_count'] }); };
  const generate = useMutation({ mutationFn: () => callFunction<{ job_id: string }>(FN, { action: 'generate' }), onSuccess: refresh });
  const ping = useMutation({ mutationFn: () => callFunction<Ping>(FN, { action: 'ping' }) });
  const discover = useMutation({ mutationFn: () => callFunction<{ pdfs: Pdf[] }>(FN, { action: 'discover' }) });
  const importPdf = useMutation({
    mutationFn: (url: string) => callFunction<{ job_id: string }>(FN, { action: 'import_notification', pdf_url: url }),
    onSuccess: refresh,
  });

  return (
    <>
      <PageHeader
        title="AI Automation"
        description="AI writes practice questions every 10 minutes. Two AI models from different families must both agree before a question is published. Questions are labelled “AI practice” in the app and retire automatically after 3 student reports. Policy: docs/AI_CONTENT_POLICY.md"
        actions={<Button busy={generate.isPending} onClick={() => generate.mutate()}>Run generation now</Button>}
      />
      {generate.error && <ErrorState error={generate.error} />}
      {generate.data && <p className="mb-3 text-sm">Started job {generate.data.job_id.slice(0, 8)}. It finishes in about 2 minutes.</p>}

      <div className="mb-4 grid gap-4 md:grid-cols-2">
        <Card title="Published AI questions">
          {aiCount.isLoading ? <Loading /> : aiCount.error ? <ErrorState error={aiCount.error} /> : <p className="text-3xl font-semibold">{aiCount.data}</p>}
        </Card>
        <Card title="AI providers" actions={<Button variant="secondary" busy={ping.isPending} onClick={() => ping.mutate()}>Check providers</Button>}>
          {ping.error && <ErrorState error={ping.error} />}
          {!ping.data && !ping.error && <p className="text-sm text-slate-600">Sends a one-word test request to each configured AI provider.</p>}
          {ping.data && (
            <ul className="text-sm">
              {ping.data.results.map((r) => (
                <li key={r.provider + r.model}>{r.ok ? '✅' : '❌'} {r.provider} · <span className="font-mono text-xs">{r.model}</span>{!r.ok && <span className="text-xs"> — {r.detail}</span>}</li>
              ))}
            </ul>
          )}
        </Card>
      </div>

      <Card title="Import an official notification" actions={<Button variant="secondary" busy={discover.isPending} onClick={() => discover.mutate()}>Find on UKSSSC website</Button>}>
        <p className="mb-2 text-sm text-slate-600">
          Only PDFs from the official UKSSSC website are accepted. Every number in the exam pattern must be quoted from the PDF; if anything cannot be verified, the stream stays DRAFT. Scanned PDFs without a text layer are refused.
        </p>
        {discover.error && <ErrorState error={discover.error} />}
        {discover.data && (discover.data.pdfs.length === 0 ? <EmptyState title="No advertisement PDFs found." /> : (
          <ul className="mb-3 text-sm">
            {discover.data.pdfs.map((p) => (
              <li key={p.url}><button type="button" className="text-left underline" onClick={() => setPdfUrl(p.url)}>{p.text || p.url}</button></li>
            ))}
          </ul>
        ))}
        <div className="flex flex-wrap items-end gap-2">
          <div className="min-w-0 flex-1"><Field label="PDF URL" value={pdfUrl} onChange={(e) => setPdfUrl(e.target.value)} /></div>
          <Button disabled={!pdfUrl.trim()} busy={importPdf.isPending} onClick={() => importPdf.mutate(pdfUrl.trim())}>Import</Button>
        </div>
        {importPdf.error && <ErrorState error={importPdf.error} />}
        {importPdf.data && <p className="mt-2 text-sm">Import job {importPdf.data.job_id.slice(0, 8)} started. Its result appears below.</p>}
      </Card>

      <div className="mt-4">
        <Card title="Recent AI jobs" actions={<Button variant="secondary" onClick={refresh}>Refresh</Button>}>
          {jobs.isLoading && <Loading />}
          {jobs.error && <ErrorState error={jobs.error} />}
          {jobs.data?.length === 0 && <EmptyState title="No AI jobs yet." />}
          {!!jobs.data?.length && (
            <Table caption="AI jobs" head={['Started', 'Kind', 'By', 'Status', 'Result', 'Details']}>
              {jobs.data.map((j) => (
                <tr key={j.id}>
                  <Td>{fmtDate(j.started_at)}</Td>
                  <Td>{j.kind}</Td>
                  <Td>{j.triggered_by ? 'admin' : 'schedule'}</Td>
                  <Td><Badge>{j.status}</Badge></Td>
                  <Td className="text-xs">{j.stats?.published != null ? `${j.stats.published} published` : ''}{j.error ? <span className="block text-red-700">{j.error}</span> : null}</Td>
                  <Td>
                    <details><summary className="cursor-pointer text-xs">log</summary>
                      <pre className="max-h-64 max-w-md overflow-auto whitespace-pre-wrap text-xs">{JSON.stringify({ stats: j.stats, log: j.log }, null, 1)}</pre>
                    </details>
                  </Td>
                </tr>
              ))}
            </Table>
          )}
        </Card>
      </div>
    </>
  );
}
