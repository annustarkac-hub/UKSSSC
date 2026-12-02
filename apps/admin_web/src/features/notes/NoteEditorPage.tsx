import { useState } from 'react';
import { useNavigate, useParams, useSearchParams } from 'react-router-dom';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import Markdown from 'react-markdown';
import { supabase } from '../../lib/supabase';
import { q, rpc } from '../../lib/api';
import { useAuth } from '../../lib/auth';
import { can } from '../../lib/roles';
import { both, fmtDate } from '../../lib/i18n';
import { sourceLabel, useSources, useTopics } from '../../lib/queries';
import type { Note } from '../../lib/types';
import { Badge, Button, Card, EmptyState, ErrorState, Field, Loading, PageHeader, ReasonDialog, Select, SyntheticBanner, TextArea } from '../../components/ui';

export function NoteEditorPage() {
  const { id } = useParams<{ id: string }>();
  const [params] = useSearchParams();
  const isNew = id === 'new';
  const note = useQuery({ queryKey: ['note', id], enabled: !isNew, queryFn: () => q<Note>(supabase.from('short_notes').select('*').eq('id', id!).single()) });
  const streamId = isNew ? params.get('stream') ?? '' : note.data?.stream_id ?? '';
  if (!isNew && note.isLoading) return <Loading />;
  if (!isNew && !note.data) return <ErrorState error={note.error ?? new Error('Not found')} />;
  if (!streamId) return <EmptyState title="Open from a stream." />;
  return <NoteEditor key={id} streamId={streamId} note={note.data ?? null} />;
}

const ACTIONS: { action: string; label: string; from: string[]; cap: 'editContent' | 'review' }[] = [
  { action: 'SUBMIT', label: 'Submit for review', from: ['DRAFT'], cap: 'editContent' },
  { action: 'PUBLISH', label: 'Publish', from: ['IN_REVIEW'], cap: 'review' },
  { action: 'WITHDRAW', label: 'Withdraw to draft', from: ['IN_REVIEW', 'RETRACTED'], cap: 'editContent' },
  { action: 'RETRACT', label: 'Retract', from: ['PUBLISHED'], cap: 'review' },
];

function NoteEditor({ streamId, note }: { streamId: string; note: Note | null }) {
  const { roles } = useAuth();
  const nav = useNavigate();
  const qc = useQueryClient();
  const topics = useTopics(streamId);
  const sources = useSources();
  const [f, setF] = useState({ title: note?.title ?? '', language: note?.language ?? 'hi', topic_id: note?.topic_id ?? '', body_markdown: note?.body_markdown ?? '', source_id: note?.source_id ?? '', source_locator: note?.source_locator ?? '' });
  const editable = can.editContent(roles) && (!note || note.status === 'DRAFT');
  const [pending, setPending] = useState<typeof ACTIONS[number] | null>(null);
  const save = useMutation({
    mutationFn: async () => {
      const row = { ...f, topic_id: f.topic_id || null, source_id: f.source_id || null, source_locator: f.source_locator || null };
      if (note) { await q(supabase.from('short_notes').update(row).eq('id', note.id)); return note.id; }
      return (await q<{ id: string }>(supabase.from('short_notes').insert({ ...row, stream_id: streamId }).select('id').single())).id;
    },
    onSuccess: (nid) => { void qc.invalidateQueries({ queryKey: ['note', nid] }); void qc.invalidateQueries({ queryKey: ['notes', streamId] }); if (!note) nav(`/notes/${nid}?stream=${streamId}`, { replace: true }); },
  });
  return (
    <>
      <PageHeader title={note ? note.title : 'New note'} description={note ? `v${note.version} · published ${fmtDate(note.published_at)}${note.retracted_reason ? ` · retracted: ${note.retracted_reason}` : ''}` : undefined}
        actions={note && <><Badge>{note.status}</Badge>{ACTIONS.filter((a) => a.from.includes(note.status) && can[a.cap](roles)).map((a) => <Button key={a.action} variant={a.action === 'RETRACT' ? 'danger' : 'secondary'} onClick={() => setPending(a)}>{a.label}</Button>)}</>} />
      {note && <SyntheticBanner show={note.is_synthetic} />}
      <div className="grid gap-4 lg:grid-cols-2">
        <Card title="Edit">
          <form className="space-y-3" onSubmit={(e) => { e.preventDefault(); save.mutate(); }}>
            <fieldset disabled={!editable} className="space-y-3">
              <Field label="Title" required minLength={2} value={f.title} onChange={(e) => setF({ ...f, title: e.target.value })} />
              <div className="grid gap-3 sm:grid-cols-2">
                <Select label="Language" value={f.language} onChange={(e) => setF({ ...f, language: e.target.value as 'hi' | 'en' })} options={[{ value: 'hi', label: 'Hindi' }, { value: 'en', label: 'English' }]} />
                <Select label="Topic" value={f.topic_id} onChange={(e) => setF({ ...f, topic_id: e.target.value })} placeholder="— none —" options={(topics.data ?? []).map((t) => ({ value: t.id, label: both(t.name) }))} />
                <Select label="Source (required to submit)" value={f.source_id} onChange={(e) => setF({ ...f, source_id: e.target.value })} placeholder="— select —" options={(sources.data ?? []).map((s) => ({ value: s.id, label: sourceLabel(s) }))} />
                <Field label="Source locator" value={f.source_locator} onChange={(e) => setF({ ...f, source_locator: e.target.value })} />
              </div>
              <TextArea label="Body (Markdown)" rows={18} lang={f.language} required value={f.body_markdown} onChange={(e) => setF({ ...f, body_markdown: e.target.value })} hint="Raw HTML is not rendered." />
            </fieldset>
            {save.error && <ErrorState error={save.error} />}
            {editable && <Button type="submit" busy={save.isPending}>Save draft</Button>}
            {!editable && note && <p className="text-sm text-slate-600">Locked while {note.status}. Withdraw to draft to edit.</p>}
          </form>
        </Card>
        <Card title="Student preview"><div lang={f.language} className="markdown text-sm"><Markdown skipHtml>{f.body_markdown || '*Empty*'}</Markdown></div></Card>
      </div>
      <ReasonDialog open={!!pending} title={pending?.label ?? ''} danger={pending?.action === 'RETRACT'} onCancel={() => setPending(null)}
        onConfirm={async (reason) => { await rpc('admin_note_transition', { p_note_id: note!.id, p_action: pending!.action, p_reason: reason }); setPending(null); void qc.invalidateQueries({ queryKey: ['note', note!.id] }); void qc.invalidateQueries({ queryKey: ['notes', streamId] }); }} />
    </>
  );
}
