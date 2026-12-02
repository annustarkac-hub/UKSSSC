import { useState } from 'react';
import { useMutation, useQueryClient } from '@tanstack/react-query';
import { supabase } from '../../lib/supabase';
import { q, rpc } from '../../lib/api';
import { useAuth } from '../../lib/auth';
import { can } from '../../lib/roles';
import { both } from '../../lib/i18n';
import { sourceLabel, useSections, useSources, useTopics } from '../../lib/queries';
import type { Topic } from '../../lib/types';
import { Badge, Button, Card, EmptyState, ErrorState, Field, Loading, PageHeader, ReasonDialog, Select } from '../../components/ui';
import { StreamPicker, useStreamParam } from '../../components/StreamPicker';

export function buildTree(topics: Topic[]): (Topic & { depth: number })[] {
  const byParent = new Map<string | null, Topic[]>();
  topics.forEach((t) => byParent.set(t.parent_id, [...(byParent.get(t.parent_id) ?? []), t]));
  const out: (Topic & { depth: number })[] = [];
  const visit = (parent: string | null, depth: number) => (byParent.get(parent) ?? []).forEach((t) => { out.push({ ...t, depth }); visit(t.id, depth + 1); });
  visit(null, 0);
  return out;
}

export function SyllabusPage() {
  const [streamId, setStreamId] = useStreamParam();
  const { roles } = useAuth();
  const qc = useQueryClient();
  const topics = useTopics(streamId || undefined);
  const sections = useSections(streamId || undefined);
  const sources = useSources();
  const [f, setF] = useState({ parent_id: '', stream_section_id: '', hi: '', en: '', description: '', source_id: '', source_locator: '' });
  const [pending, setPending] = useState<{ topic: Topic; status: 'ACTIVE' | 'RETIRED' | 'DRAFT' } | null>(null);
  const add = useMutation({
    mutationFn: () => q(supabase.from('syllabus_topics').insert({
      stream_id: streamId, parent_id: f.parent_id || null, stream_section_id: f.stream_section_id || null,
      name: Object.fromEntries(Object.entries({ hi: f.hi, en: f.en }).filter(([, v]) => v)), description: f.description || null,
      source_id: f.source_id || null, source_locator: f.source_locator || null, sort_order: (topics.data?.length ?? 0) + 1,
    })),
    onSuccess: () => { setF({ ...f, hi: '', en: '', description: '' }); void qc.invalidateQueries({ queryKey: ['topics', streamId] }); },
  });
  const tree = buildTree(topics.data ?? []);
  const secName = (id: string | null) => sections.data?.find((s) => s.id === id)?.key ?? '—';

  return (
    <>
      <PageHeader title="Syllabus Builder" description="Topic tree for one stream, built from that recruitment's official syllabus annexure. Topics must cite a source and map to a section before activation." />
      <StreamPicker value={streamId} onChange={setStreamId} />
      {streamId && (
        <div className="mt-4 space-y-4">
          <Card title="Topics">
            {topics.isLoading && <Loading />}
            {topics.error && <ErrorState error={topics.error} />}
            {tree.length === 0 && !topics.isLoading && <EmptyState title="No topics yet." />}
            <ul className="space-y-1">
              {tree.map((t) => (
                <li key={t.id} className="flex flex-wrap items-center gap-2 text-sm" style={{ paddingLeft: `${t.depth * 1.25}rem` }}>
                  <span className="font-medium">{both(t.name)}</span>
                  <span className="text-slate-500">[{secName(t.stream_section_id)}]</span>
                  <Badge>{t.status}</Badge>
                  {!t.source_id && <span className="text-xs text-amber-800">no source</span>}
                  {can.review(roles) && t.status !== 'ACTIVE' && <Button variant="ghost" onClick={() => setPending({ topic: t, status: 'ACTIVE' })}>Activate</Button>}
                  {can.review(roles) && t.status === 'ACTIVE' && <Button variant="ghost" onClick={() => setPending({ topic: t, status: 'RETIRED' })}>Retire</Button>}
                </li>
              ))}
            </ul>
          </Card>
          {can.editContent(roles) && (
            <Card title="Add topic">
              <form className="grid gap-3 sm:grid-cols-2" onSubmit={(e) => { e.preventDefault(); add.mutate(); }}>
                <Select label="Parent topic" value={f.parent_id} onChange={(e) => setF({ ...f, parent_id: e.target.value })} placeholder="— top level —" options={tree.map((t) => ({ value: t.id, label: `${'— '.repeat(t.depth)}${both(t.name)}` }))} />
                <Select label="Section" value={f.stream_section_id} onChange={(e) => setF({ ...f, stream_section_id: e.target.value })} placeholder="— select —" options={(sections.data ?? []).map((s) => ({ value: s.id, label: `${s.key} — ${both(s.name)}` }))} />
                <Field label="Name (Hindi)" value={f.hi} onChange={(e) => setF({ ...f, hi: e.target.value })} />
                <Field label="Name (English)" value={f.en} onChange={(e) => setF({ ...f, en: e.target.value })} />
                <Select label="Source (official syllabus)" value={f.source_id} onChange={(e) => setF({ ...f, source_id: e.target.value })} placeholder="— select —" options={(sources.data ?? []).map((s) => ({ value: s.id, label: sourceLabel(s) }))} />
                <Field label="Source locator" value={f.source_locator} onChange={(e) => setF({ ...f, source_locator: e.target.value })} hint="page / annexure / line" />
                <Field label="Description" value={f.description} onChange={(e) => setF({ ...f, description: e.target.value })} />
                <div className="flex items-end"><Button type="submit" busy={add.isPending} disabled={!f.hi && !f.en}>Add topic (draft)</Button></div>
                {add.error && <div className="sm:col-span-2"><ErrorState error={add.error} /></div>}
              </form>
            </Card>
          )}
        </div>
      )}
      <ReasonDialog open={!!pending} title={`Set topic to ${pending?.status}`} onCancel={() => setPending(null)}
        onConfirm={async (reason) => { await rpc('admin_set_topic_status', { p_topic_id: pending!.topic.id, p_status: pending!.status, p_reason: reason }); setPending(null); void qc.invalidateQueries({ queryKey: ['topics', streamId] }); }} />
    </>
  );
}
