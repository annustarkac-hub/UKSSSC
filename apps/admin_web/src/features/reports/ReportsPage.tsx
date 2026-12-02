import { useState } from 'react';
import { Link } from 'react-router-dom';
import { useQuery } from '@tanstack/react-query';
import { supabase } from '../../lib/supabase';
import { q, rpc } from '../../lib/api';
import { fmtDate } from '../../lib/i18n';
import type { Report } from '../../lib/types';
import { Badge, Button, Card, Dialog, EmptyState, ErrorState, Field, Loading, PageHeader, Select, Table, TextArea, Td } from '../../components/ui';

const STATUSES = ['OPEN', 'INVESTIGATING', 'ACCEPTED', 'REJECTED', 'RESOLVED'];

export function ReportsPage() {
  const [status, setStatus] = useState('OPEN');
  const reports = useQuery({ queryKey: ['reports', status], queryFn: () => {
    let b = supabase.from('reported_questions').select('*').order('created_at', { ascending: false }).limit(200);
    if (status) b = b.eq('status', status);
    return q<Report[]>(b);
  } });
  const [edit, setEdit] = useState<Report | null>(null);
  return (
    <>
      <PageHeader title="Question Reports" description="Student reports never change live content. Accepting a report means a reviewer then corrects, reopens or retires the question through the normal workflow." />
      <div className="mb-3 max-w-xs"><Select label="Status" value={status} onChange={(e) => setStatus(e.target.value)} placeholder="All" options={STATUSES.map((s) => ({ value: s, label: s }))} /></div>
      <Card>
        {reports.isLoading && <Loading />}
        {reports.error && <ErrorState error={reports.error} />}
        {reports.data?.length === 0 && <EmptyState title="No reports with this status." />}
        {!!reports.data?.length && (
          <Table caption="Question reports" head={['Received', 'Category', 'Comment', 'Evidence', 'Question', 'Status', '']}>
            {reports.data.map((r) => (
              <tr key={r.id}>
                <Td>{fmtDate(r.created_at)}</Td><Td>{r.category}</Td><Td className="max-w-xs">{r.comment}</Td>
                <Td>{r.evidence_url && <a className="underline" href={r.evidence_url} target="_blank" rel="noopener noreferrer nofollow">link</a>}</Td>
                <Td><Link className="font-mono text-xs underline" to={`/questions/${r.question_id}`}>{r.question_id.slice(0, 8)}</Link></Td>
                <Td><Badge>{r.status}</Badge></Td>
                <Td><Button variant="ghost" onClick={() => setEdit(r)}>Update</Button></Td>
              </tr>
            ))}
          </Table>
        )}
      </Card>
      {edit && <UpdateDialog report={edit} onClose={() => { setEdit(null); void reports.refetch(); }} />}
    </>
  );
}

function UpdateDialog({ report, onClose }: { report: Report; onClose: () => void }) {
  const [f, setF] = useState({ status: report.status, assigned_to: report.assigned_to ?? '', note: report.resolution_note ?? '' });
  const [err, setErr] = useState<unknown>(null);
  const [busy, setBusy] = useState(false);
  return (
    <Dialog open title="Update report" onClose={onClose}>
      <form className="space-y-3" onSubmit={async (e) => {
        e.preventDefault(); setBusy(true); setErr(null);
        try { await rpc('admin_update_report', { p_report_id: report.id, p_status: f.status, p_assigned_to: f.assigned_to || null, p_resolution_note: f.note || null }); onClose(); }
        catch (x) { setErr(x); } finally { setBusy(false); }
      }}>
        <Select label="Status" value={f.status} onChange={(e) => setF({ ...f, status: e.target.value })} options={STATUSES.map((s) => ({ value: s, label: s }))} />
        <Field label="Assign to (admin user ID)" value={f.assigned_to} onChange={(e) => setF({ ...f, assigned_to: e.target.value })} />
        <TextArea label="Resolution note (required to close)" value={f.note} onChange={(e) => setF({ ...f, note: e.target.value })} />
        {err != null && <ErrorState error={err} />}
        <div className="flex justify-end gap-2"><Button variant="secondary" onClick={onClose}>Cancel</Button><Button type="submit" busy={busy}>Save</Button></div>
      </form>
    </Dialog>
  );
}
