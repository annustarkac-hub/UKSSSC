import { useState } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { supabase } from '../../lib/supabase';
import { q, rpc } from '../../lib/api';
import { useAuth } from '../../lib/auth';
import { can } from '../../lib/roles';
import { both, fmtDate } from '../../lib/i18n';
import { sourceLabel, useSources, useTopics } from '../../lib/queries';
import type { ResearchDraft } from '../../lib/types';
import { Badge, Button, Card, EmptyState, ErrorState, Field, Loading, PageHeader, ReasonDialog, Select, Table, TextArea, Td } from '../../components/ui';
import { StreamPicker, useStreamParam } from '../../components/StreamPicker';

export function ResearchPage() {
  const { roles } = useAuth();
  const qc = useQueryClient();
  const [streamId, setStreamId] = useStreamParam();
  const topics = useTopics(streamId || undefined);
  const sources = useSources();
  const drafts = useQuery({ queryKey: ['research', streamId], enabled: !!streamId,
    queryFn: () => q<ResearchDraft[]>(supabase.from('research_drafts').select('*').eq('stream_id', streamId).order('created_at', { ascending: false })) });
  const [f, setF] = useState({ topic_id: '', source_id: '', source_locator: '', evidence_excerpt: '', extraction_method: 'MANUAL', claim: '', question_en: '', question_hi: '' });
  const create = useMutation({
    mutationFn: () => q(supabase.from('research_drafts').insert({
      stream_id: streamId, topic_id: f.topic_id || null, source_id: f.source_id, source_locator: f.source_locator, evidence_excerpt: f.evidence_excerpt || null,
      extraction_method: f.extraction_method,
      draft_payload: { claim: f.claim, ...(f.question_en || f.question_hi ? { question_text: Object.fromEntries(Object.entries({ hi: f.question_hi, en: f.question_en }).filter(([, v]) => v)), options: [] } : {}) },
    })),
    onSuccess: () => { setF({ ...f, claim: '', evidence_excerpt: '', question_en: '', question_hi: '' }); void qc.invalidateQueries({ queryKey: ['research', streamId] }); },
  });
  const [review, setReview] = useState<{ d: ResearchDraft; decision: 'PROMOTE' | 'REJECT' } | null>(null);
  const [confirmed, setConfirmed] = useState(false);
  return (
    <>
      <PageHeader title="Research Drafts" description="Candidate claims/questions found during research. Each needs a primary source and locator. Promotion creates a DRAFT question that still goes through full review — nothing here is ever published automatically." />
      <StreamPicker value={streamId} onChange={setStreamId} />
      {streamId && (
        <div className="mt-4 space-y-4">
          {can.editContent(roles) && (
            <Card title="New research draft">
              <form className="grid gap-3 sm:grid-cols-2" onSubmit={(e) => { e.preventDefault(); create.mutate(); }}>
                <Select label="Topic" value={f.topic_id} onChange={(e) => setF({ ...f, topic_id: e.target.value })} placeholder="— select —" options={(topics.data ?? []).map((t) => ({ value: t.id, label: both(t.name) }))} />
                <Select label="Primary source" required value={f.source_id} onChange={(e) => setF({ ...f, source_id: e.target.value })} placeholder="— select —" options={(sources.data ?? []).map((s) => ({ value: s.id, label: sourceLabel(s) }))} />
                <Field label="Locator" required value={f.source_locator} onChange={(e) => setF({ ...f, source_locator: e.target.value })} />
                <Select label="Extraction method" value={f.extraction_method} onChange={(e) => setF({ ...f, extraction_method: e.target.value })} options={['MANUAL', 'OCR', 'ASSISTED_DRAFT'].map((m) => ({ value: m, label: m }))} />
                <div className="sm:col-span-2"><TextArea label="Extracted claim / statement" required value={f.claim} onChange={(e) => setF({ ...f, claim: e.target.value })} /></div>
                <div className="sm:col-span-2"><TextArea label="Evidence excerpt" value={f.evidence_excerpt} onChange={(e) => setF({ ...f, evidence_excerpt: e.target.value })} /></div>
                <div className="sm:col-span-2"><Button type="submit" busy={create.isPending}>Save research draft</Button></div>
                {create.error && <div className="sm:col-span-2"><ErrorState error={create.error} /></div>}
              </form>
            </Card>
          )}
          <Card title="Drafts">
            {drafts.isLoading && <Loading />}
            {drafts.error && <ErrorState error={drafts.error} />}
            {drafts.data?.length === 0 && <EmptyState title="No research drafts." />}
            {!!drafts.data?.length && (
              <Table caption="Research drafts" head={['Claim', 'Method', 'Locator', 'Status', 'Created', '']}>
                {drafts.data.map((d) => (
                  <tr key={d.id}>
                    <Td>{String(d.draft_payload.claim ?? '') || JSON.stringify(d.draft_payload).slice(0, 120)}</Td><Td>{d.extraction_method}</Td><Td>{d.source_locator}</Td>
                    <Td><Badge>{d.status}</Badge>{d.promoted_question_id && <a className="ml-1 text-xs underline" href={`/questions/${d.promoted_question_id}?stream=${streamId}`}>question</a>}</Td>
                    <Td>{fmtDate(d.created_at)}</Td>
                    <Td>{(can.review(roles) || can.editContent(roles)) && ['RESEARCH_DRAFT', 'IN_REVIEW'].includes(d.status) && <>
                      <Button variant="ghost" onClick={() => { setConfirmed(false); setReview({ d, decision: 'PROMOTE' }); }}>Promote</Button>
                      <Button variant="ghost" onClick={() => setReview({ d, decision: 'REJECT' })}>Reject</Button></>}</Td>
                  </tr>
                ))}
              </Table>
            )}
          </Card>
        </div>
      )}
      <ReasonDialog open={!!review} title={review?.decision === 'PROMOTE' ? 'Promote to question draft' : 'Reject research draft'} danger={review?.decision === 'REJECT'}
        onCancel={() => setReview(null)}
        onConfirm={async (reason) => {
          await rpc('admin_review_research_draft', { p_draft_id: review!.d.id, p_decision: review!.decision, p_reason: reason, p_checklist: { claim_matches_primary_source: confirmed } });
          setReview(null); void qc.invalidateQueries({ queryKey: ['research', streamId] });
        }}>
        {review?.decision === 'PROMOTE' && <label className="flex gap-2 text-sm"><input type="checkbox" checked={confirmed} onChange={(e) => setConfirmed(e.target.checked)} /> I verified the claim against the primary source at the stated locator.</label>}
      </ReasonDialog>
    </>
  );
}
