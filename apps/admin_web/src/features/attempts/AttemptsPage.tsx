import { useState } from 'react';
import { useQuery } from '@tanstack/react-query';
import { supabase } from '../../lib/supabase';
import { q, rpc } from '../../lib/api';
import { fmtDate } from '../../lib/i18n';
import { Badge, Button, Card, Dialog, EmptyState, ErrorState, Field, Loading, PageHeader, ReasonDialog, Select, Table, Td } from '../../components/ui';

interface Attempt { id: string; student_id: string; stream_id: string; mode: string; status: string; server_started_at: string | null; submitted_at: string | null; score: string | null; max_score: string | null; integrity_event_count: number; finalized_reason: string | null }
interface IEvent { id: string; event_type: string; client_timestamp: string | null; server_received_at: string; app_version: string | null; metadata: unknown; review_note: string | null; appeal_status: string }

export function AttemptsPage() {
  const [student, setStudent] = useState('');
  const [flagged, setFlagged] = useState('');
  const list = useQuery({ queryKey: ['attempts', student, flagged], queryFn: () => {
    let b = supabase.from('exam_attempts').select('id,student_id,stream_id,mode,status,server_started_at,submitted_at,score,max_score,integrity_event_count,finalized_reason').order('created_at', { ascending: false }).limit(200);
    if (/^[0-9a-f-]{36}$/i.test(student.trim())) b = b.eq('student_id', student.trim());
    if (flagged) b = b.gt('integrity_event_count', 0);
    return q<Attempt[]>(b);
  } });
  const [open, setOpen] = useState<Attempt | null>(null);
  return (
    <>
      <PageHeader title="Attempts & Integrity Events" description="Integrity events are client-reported signals (app backgrounded, multi-window, etc.). They are advisory and never proof of misconduct; calls, OS events and accessibility services can trigger them." />
      <div className="mb-3 grid max-w-2xl gap-3 sm:grid-cols-2">
        <Field label="Student internal ID" value={student} onChange={(e) => setStudent(e.target.value)} />
        <Select label="Filter" value={flagged} onChange={(e) => setFlagged(e.target.value)} placeholder="All attempts" options={[{ value: '1', label: 'With integrity events' }]} />
      </div>
      <Card>
        {list.isLoading && <Loading />}
        {list.error && <ErrorState error={list.error} />}
        {list.data?.length === 0 && <EmptyState title="No attempts." />}
        {!!list.data?.length && (
          <Table caption="Attempts" head={['Started', 'Student', 'Mode', 'Status', 'Score', 'Focus-loss events', '']}>
            {list.data.map((a) => (
              <tr key={a.id}>
                <Td>{fmtDate(a.server_started_at)}</Td><Td className="font-mono text-xs">{a.student_id.slice(0, 8)}</Td><Td>{a.mode}</Td>
                <Td><Badge>{a.status}</Badge>{a.finalized_reason && <span className="block text-xs">{a.finalized_reason}</span>}</Td>
                <Td>{a.score ?? '—'}{a.max_score && ` / ${a.max_score}`}</Td><Td>{a.integrity_event_count}</Td>
                <Td><Button variant="ghost" onClick={() => setOpen(a)}>Timeline</Button></Td>
              </tr>
            ))}
          </Table>
        )}
      </Card>
      {open && <Timeline attempt={open} onClose={() => setOpen(null)} />}
    </>
  );
}

function Timeline({ attempt, onClose }: { attempt: Attempt; onClose: () => void }) {
  const ev = useQuery({ queryKey: ['ievents', attempt.id], queryFn: () => q<IEvent[]>(supabase.from('integrity_events').select('*').eq('attempt_id', attempt.id).order('server_received_at')) });
  const [annotate, setAnnotate] = useState<IEvent | null>(null);
  const [appeal, setAppeal] = useState('NONE');
  return (
    <Dialog open title="Integrity timeline (advisory)" onClose={onClose}>
      {ev.isLoading && <Loading />}
      {ev.error && <ErrorState error={ev.error} />}
      {ev.data?.length === 0 && <EmptyState title="No events for this attempt." />}
      <ol className="max-h-96 space-y-2 overflow-auto text-sm">
        {ev.data?.map((e) => (
          <li key={e.id} className="rounded border border-slate-200 p-2 dark:border-slate-700">
            <span className="font-medium">{e.event_type}</span> · server {fmtDate(e.server_received_at)} · client {fmtDate(e.client_timestamp)} · app {e.app_version ?? '—'}
            {e.review_note && <p className="text-xs">Note: {e.review_note} ({e.appeal_status})</p>}
            <Button variant="ghost" onClick={() => { setAppeal(e.appeal_status); setAnnotate(e); }}>Annotate</Button>
          </li>
        ))}
      </ol>
      <div className="mt-3 text-right"><Button variant="secondary" onClick={onClose}>Close</Button></div>
      <ReasonDialog open={!!annotate} title="Review note / appeal state" onCancel={() => setAnnotate(null)}
        onConfirm={async (note) => { await rpc('admin_annotate_integrity_event', { p_event_id: annotate!.id, p_note: note, p_appeal_status: appeal }); setAnnotate(null); void ev.refetch(); }}>
        <Select label="Appeal status" value={appeal} onChange={(e) => setAppeal(e.target.value)} options={['NONE', 'APPEALED', 'UPHELD', 'DISMISSED'].map((s) => ({ value: s, label: s }))} />
      </ReasonDialog>
    </Dialog>
  );
}
