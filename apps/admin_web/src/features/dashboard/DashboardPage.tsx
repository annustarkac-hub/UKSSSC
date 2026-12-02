import { useState } from 'react';
import { useQuery } from '@tanstack/react-query';
import { rpc } from '../../lib/api';
import { fmtDate } from '../../lib/i18n';
import { Button, Card, EmptyState, ErrorState, Field, Loading, PageHeader, Table, Td } from '../../components/ui';

export interface Metrics {
  range: { from: string; to: string };
  refreshed_at: string;
  registered_students: number;
  active_students: number;
  attempts_by_stream: { stream_id: string; stream: string; total: number; finalized: number; in_progress: number }[];
  verified_questions: { stream_id: string; stream: string; section: string; count: number }[];
  needs_review: Record<string, number>;
  open_reports: number;
  generation_failures: number;
}

const isoDay = (d: Date) => d.toISOString().slice(0, 10);

export function DashboardPage() {
  const [from, setFrom] = useState(isoDay(new Date(Date.now() - 30 * 864e5)));
  const [to, setTo] = useState(isoDay(new Date()));
  const m = useQuery({
    queryKey: ['dashboard', from, to],
    queryFn: () => rpc<Metrics>('admin_dashboard_metrics', { p_from: `${from}T00:00:00Z`, p_to: `${to}T23:59:59Z` }),
  });

  return (
    <>
      <PageHeader title="Overview" description="Live aggregates from the database. Nothing here is estimated or sample data."
        actions={<Button variant="secondary" onClick={() => void m.refetch()} busy={m.isFetching}>Refresh</Button>} />
      <div className="mb-4 flex flex-wrap gap-3">
        <Field label="From" type="date" value={from} max={to} onChange={(e) => setFrom(e.target.value)} />
        <Field label="To" type="date" value={to} min={from} onChange={(e) => setTo(e.target.value)} />
      </div>
      {m.isLoading && <Loading />}
      {m.error && <ErrorState error={m.error} onRetry={() => void m.refetch()} />}
      {m.data && <DashboardBody m={m.data} />}
    </>
  );
}

export function DashboardBody({ m }: { m: Metrics }) {
  const stat = (label: string, value: number, note?: string) => (
    <div className="rounded-lg border border-slate-200 bg-white p-4 dark:border-slate-800 dark:bg-slate-900">
      <p className="text-sm text-slate-600 dark:text-slate-400">{label}</p>
      <p className="mt-1 text-2xl font-semibold tabular-nums">{value}</p>
      {note && <p className="text-xs text-slate-500">{note}</p>}
    </div>
  );
  return (
    <div className="space-y-4">
      <p className="text-xs text-slate-500">Range {fmtDate(m.range.from)} – {fmtDate(m.range.to)} · refreshed {fmtDate(m.refreshed_at)}</p>
      <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
        {stat('Registered students', m.registered_students, 'all time')}
        {stat('Active students', m.active_students, 'started an attempt in range')}
        {stat('Open question reports', m.open_reports, 'open + investigating')}
        {stat('Failed paper generations', m.generation_failures, 'insufficient verified pool, in range')}
      </div>
      <Card title="Content needing attention">
        <ul className="grid gap-2 text-sm sm:grid-cols-3">
          {Object.entries(m.needs_review).map(([k, v]) => (
            <li key={k} className="flex justify-between rounded bg-slate-50 px-3 py-2 dark:bg-slate-800"><span>{k.replace(/_/g, ' ')}</span><span className="font-semibold tabular-nums">{v}</span></li>
          ))}
        </ul>
      </Card>
      <Card title="Attempts by stream (in range)">
        {m.attempts_by_stream.length === 0 ? <EmptyState title="No attempts in this range." /> : (
          <Table caption="Attempts by stream" head={['Stream', 'Total', 'Finalized', 'In progress']}>
            {m.attempts_by_stream.map((r) => <tr key={r.stream_id}><Td>{r.stream}</Td><Td>{r.total}</Td><Td>{r.finalized}</Td><Td>{r.in_progress}</Td></tr>)}
          </Table>
        )}
      </Card>
      <Card title="Verified questions eligible for new papers">
        {m.verified_questions.length === 0 ? <EmptyState title="No verified content available.">Questions appear here only after reviewer approval.</EmptyState> : (
          <Table caption="Verified questions" head={['Stream', 'Section', 'Eligible']}>
            {m.verified_questions.map((r) => <tr key={`${r.stream_id}-${r.section}`}><Td>{r.stream}</Td><Td>{r.section}</Td><Td>{r.count}</Td></tr>)}
          </Table>
        )}
      </Card>
    </div>
  );
}
