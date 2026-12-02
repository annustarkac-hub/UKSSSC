import { useState } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import { useMutation, useQueryClient } from '@tanstack/react-query';
import { supabase } from '../../lib/supabase';
import { q } from '../../lib/api';
import { useAuth } from '../../lib/auth';
import { can } from '../../lib/roles';
import { sourceLabel, useSources, useStreams } from '../../lib/queries';
import { Badge, Button, Card, Dialog, EmptyState, ErrorState, Field, Loading, PageHeader, Select, Table, Td } from '../../components/ui';

export function StreamsPage() {
  const { roles } = useAuth();
  const streams = useStreams();
  const [open, setOpen] = useState(false);
  return (
    <>
      <PageHeader title="Exam Streams" description="Each stream is one recruitment/post configured from its own official notification. Nothing is shared across recruitments."
        actions={can.editContent(roles) && <Button onClick={() => setOpen(true)}>New stream</Button>} />
      <Card>
        {streams.isLoading && <Loading />}
        {streams.error && <ErrorState error={streams.error} onRetry={() => void streams.refetch()} />}
        {streams.data?.length === 0 && <EmptyState title="No streams yet.">Create one from an official notification registered in the Source Registry.</EmptyState>}
        {!!streams.data?.length && (
          <Table caption="Exam streams" head={['Name', 'Recruitment / Post', 'Notification', 'Pattern', 'Status']}>
            {streams.data.map((s) => (
              <tr key={s.id}>
                <Td><Link className="font-medium text-indigo-700 underline dark:text-indigo-300" to={`/streams/${s.id}`}>{s.name}</Link>{s.is_synthetic && <> <Badge>SYNTHETIC</Badge></>}</Td>
                <Td>{s.recruitment_name}<br /><span className="text-slate-500">{s.post_name}</span></Td>
                <Td>{s.notification_number ?? 'NOT SPECIFIED'}<br /><span className="text-slate-500">{s.notification_date ?? ''}</span></Td>
                <Td>{s.active_pattern_version_id ? 'Active pattern set' : 'Pattern awaiting verification'}</Td>
                <Td><Badge>{s.status}</Badge></Td>
              </tr>
            ))}
          </Table>
        )}
      </Card>
      <NewStreamDialog open={open} onClose={() => setOpen(false)} />
    </>
  );
}

function NewStreamDialog({ open, onClose }: { open: boolean; onClose: () => void }) {
  const qc = useQueryClient();
  const nav = useNavigate();
  const sources = useSources();
  const [f, setF] = useState({ slug: '', name: '', recruitment_name: '', post_name: '', notification_number: '', notification_date: '', source_id: '' });
  const set = (k: keyof typeof f) => (e: { target: { value: string } }) => setF({ ...f, [k]: e.target.value });
  const m = useMutation({
    mutationFn: () => q<{ id: string }>(supabase.from('exam_streams').insert({
      ...f, notification_number: f.notification_number || null, notification_date: f.notification_date || null, source_id: f.source_id || null,
    }).select('id').single()),
    onSuccess: (row) => { void qc.invalidateQueries({ queryKey: ['streams'] }); onClose(); nav(`/streams/${row.id}`); },
  });
  const notices = (sources.data ?? []).filter((s) => ['OFFICIAL_NOTIFICATION', 'OFFICIAL_CORRIGENDUM'].includes(s.source_type));
  return (
    <Dialog open={open} title="New exam stream (draft)" onClose={onClose}>
      <form className="space-y-3" onSubmit={(e) => { e.preventDefault(); m.mutate(); }}>
        <Field label="Slug" required pattern="[a-z0-9][a-z0-9-]{1,80}" hint="lowercase-with-dashes, unique" value={f.slug} onChange={set('slug')} />
        <Field label="Display name" required value={f.name} onChange={set('name')} />
        <Field label="Recruitment name" required value={f.recruitment_name} onChange={set('recruitment_name')} />
        <Field label="Post name" required value={f.post_name} onChange={set('post_name')} />
        <Field label="Advertisement / notification number" value={f.notification_number} onChange={set('notification_number')} hint="Leave empty if not stated: shown as NOT SPECIFIED" />
        <Field label="Notification date" type="date" value={f.notification_date} onChange={set('notification_date')} />
        <Select label="Official notification source" value={f.source_id} onChange={set('source_id')} placeholder="— select (required before publishing) —"
          options={notices.map((s) => ({ value: s.id, label: sourceLabel(s) }))} />
        {m.error && <ErrorState error={m.error} />}
        <div className="flex justify-end gap-2"><Button variant="secondary" onClick={onClose}>Cancel</Button><Button type="submit" busy={m.isPending}>Create draft</Button></div>
      </form>
    </Dialog>
  );
}
