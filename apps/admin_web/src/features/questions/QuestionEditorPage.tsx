import { useEffect, useState } from 'react';
import { useNavigate, useParams, useSearchParams } from 'react-router-dom';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { supabase } from '../../lib/supabase';
import { q, rpc } from '../../lib/api';
import { useAuth } from '../../lib/auth';
import { can } from '../../lib/roles';
import { both, fmtDate, lt } from '../../lib/i18n';
import { sourceLabel, useSections, useSources, useTopics } from '../../lib/queries';
import { CONTENT_TYPES, type AnswerKey, type ContentType, type QOption, type Question } from '../../lib/types';
import { Badge, Button, Card, Dialog, EmptyState, ErrorState, Field, Loading, PageHeader, ReasonDialog, Select, SyntheticBanner, Table, TextArea, Td } from '../../components/ui';
import { emptyDraft, draftToRow, questionToDraft, validateDraft, type Draft } from './draft';

export function QuestionEditorPage() {
  const { id } = useParams<{ id: string }>();
  const [params] = useSearchParams();
  const isNew = id === 'new';
  const question = useQuery({
    queryKey: ['question', id], enabled: !isNew,
    queryFn: () => q<Question>(supabase.from('questions').select('*').eq('id', id!).single()),
  });
  const streamId = isNew ? params.get('stream') ?? '' : question.data?.stream_id ?? '';
  if (!isNew && question.isLoading) return <Loading />;
  if (!isNew && (question.error || !question.data)) return <ErrorState error={question.error ?? new Error('Not found')} />;
  if (!streamId) return <EmptyState title="Open the editor from a stream in the Question Bank." />;
  return <Editor key={id} streamId={streamId} question={question.data ?? null} />;
}

function Editor({ streamId, question }: { streamId: string; question: Question | null }) {
  const { roles } = useAuth();
  const nav = useNavigate();
  const qc = useQueryClient();
  const sections = useSections(streamId);
  const topics = useTopics(streamId);
  const sources = useSources();
  const [d, setD] = useState<Draft>(() => (question ? questionToDraft(question) : emptyDraft()));
  const editable = can.editContent(roles) && (!question || ['DRAFT', 'REJECTED'].includes(question.status));
  const errors = validateDraft(d);
  const save = useMutation({
    mutationFn: async () => {
      const row = draftToRow(d);
      if (question) {
        await q(supabase.from('questions').update(row).eq('id', question.id));
        return question.id;
      }
      const created = await q<{ id: string }>(supabase.from('questions').insert({ ...row, stream_id: streamId }).select('id').single());
      return created.id;
    },
    onSuccess: (newId) => { void qc.invalidateQueries({ queryKey: ['question', newId] }); void qc.invalidateQueries({ queryKey: ['questions'] }); if (!question) nav(`/questions/${newId}?stream=${streamId}`, { replace: true }); },
  });
  const setOpt = (i: number, lang: 'hi' | 'en', v: string) => setD({ ...d, options: d.options.map((o, j) => (j === i ? { ...o, text: { ...o.text, [lang]: v } } : o)) });
  const filteredTopics = (topics.data ?? []).filter((t) => !d.stream_section_id || t.stream_section_id === d.stream_section_id);

  return (
    <>
      <PageHeader title={question ? 'Edit question' : 'New question (draft)'} description={question ? `Status ${question.status} · ${question.verification_state} · content v${question.content_version} · updated ${fmtDate(question.updated_at)}` : 'Drafts are invisible to students until a reviewer approves them.'} />
      <div className="grid gap-4 xl:grid-cols-3">
        <div className="space-y-4 xl:col-span-2">
          {question && <SyntheticBanner show={question.is_synthetic} />}
          <Card title="Content">
            <form className="space-y-3" onSubmit={(e) => { e.preventDefault(); if (errors.length === 0) save.mutate(); }}>
              <fieldset disabled={!editable} className="space-y-3">
                <div className="grid gap-3 sm:grid-cols-3">
                  <Select label="Section" required value={d.stream_section_id} onChange={(e) => setD({ ...d, stream_section_id: e.target.value, topic_id: '' })} placeholder="— select —" options={(sections.data ?? []).map((s) => ({ value: s.id, label: s.key }))} />
                  <Select label="Syllabus topic" required value={d.topic_id} onChange={(e) => setD({ ...d, topic_id: e.target.value })} placeholder="— select —" options={filteredTopics.map((t) => ({ value: t.id, label: `${both(t.name)} (${t.status})` }))} />
                  <Select label="Content type" value={d.content_type} onChange={(e) => setD({ ...d, content_type: e.target.value as ContentType })} options={CONTENT_TYPES.map((c) => ({ value: c, label: c }))} />
                </div>
                <TextArea label="Question (Hindi)" lang="hi" value={d.question_text.hi ?? ''} onChange={(e) => setD({ ...d, question_text: { ...d.question_text, hi: e.target.value } })} />
                <TextArea label="Question (English)" lang="en" value={d.question_text.en ?? ''} onChange={(e) => setD({ ...d, question_text: { ...d.question_text, en: e.target.value } })} />
                <fieldset className="space-y-2">
                  <legend className="text-sm font-medium">Options (2–6). The answer key is set separately and versioned.</legend>
                  {d.options.map((o, i) => (
                    <div key={o.id} className="grid gap-2 sm:grid-cols-[2rem_1fr_1fr_auto] sm:items-end">
                      <span className="pb-2 font-semibold">{String.fromCharCode(65 + i)}</span>
                      <Field label={`Option ${String.fromCharCode(65 + i)} (Hindi)`} lang="hi" value={o.text?.hi ?? ''} onChange={(e) => setOpt(i, 'hi', e.target.value)} />
                      <Field label={`Option ${String.fromCharCode(65 + i)} (English)`} lang="en" value={o.text?.en ?? ''} onChange={(e) => setOpt(i, 'en', e.target.value)} />
                      <Button variant="ghost" disabled={d.options.length <= 2} onClick={() => setD({ ...d, options: d.options.filter((_, j) => j !== i) })}>Remove</Button>
                    </div>
                  ))}
                  <Button variant="secondary" disabled={d.options.length >= 6} onClick={() => setD({ ...d, options: [...d.options, { id: crypto.randomUUID(), text: {} }] })}>Add option</Button>
                </fieldset>
                <TextArea label="Explanation (Hindi)" lang="hi" value={d.explanation.hi ?? ''} onChange={(e) => setD({ ...d, explanation: { ...d.explanation, hi: e.target.value } })} />
                <TextArea label="Explanation (English)" lang="en" value={d.explanation.en ?? ''} onChange={(e) => setD({ ...d, explanation: { ...d.explanation, en: e.target.value } })} />
                <div className="grid gap-3 sm:grid-cols-2">
                  <Select label="Source" required value={d.source_id} onChange={(e) => setD({ ...d, source_id: e.target.value })} placeholder="— select —" options={(sources.data ?? []).map((s) => ({ value: s.id, label: sourceLabel(s) }))} />
                  <Field label="Exact locator (page / Q no.)" required value={d.source_locator} onChange={(e) => setD({ ...d, source_locator: e.target.value })} />
                </div>
                <TextArea label="Evidence excerpt" value={d.evidence_excerpt} onChange={(e) => setD({ ...d, evidence_excerpt: e.target.value })} hint="Short excerpt from the primary source supporting the answer." />
                <div className="grid gap-3 sm:grid-cols-4">
                  <Field label="Paper year" type="number" value={d.paper_year} onChange={(e) => setD({ ...d, paper_year: e.target.value })} />
                  <Field label="Shift" value={d.shift} onChange={(e) => setD({ ...d, shift: e.target.value })} />
                  <Field label="Question number" type="number" value={d.question_number} onChange={(e) => setD({ ...d, question_number: e.target.value })} />
                  <Select label="Difficulty (reviewed only)" value={d.difficulty} onChange={(e) => setD({ ...d, difficulty: e.target.value })} placeholder="not reviewed" options={[1, 2, 3, 4, 5].map((n) => ({ value: String(n), label: String(n) }))} />
                  <Field label="Valid from" type="date" value={d.valid_from} onChange={(e) => setD({ ...d, valid_from: e.target.value })} />
                  <Field label="Valid until" type="date" value={d.valid_until} onChange={(e) => setD({ ...d, valid_until: e.target.value })} />
                  <Field label="Review due" type="date" value={d.review_due_at} onChange={(e) => setD({ ...d, review_due_at: e.target.value })} hint="required for current affairs" />
                </div>
              </fieldset>
              {errors.length > 0 && editable && <ul className="list-disc pl-5 text-sm text-amber-800" aria-live="polite">{errors.map((x) => <li key={x}>{x}</li>)}</ul>}
              {save.error && <ErrorState error={save.error} />}
              {editable && <Button type="submit" busy={save.isPending} disabled={errors.length > 0}>{question ? 'Save draft' : 'Create draft'}</Button>}
              {!editable && question && <p className="text-sm text-slate-600">Locked while {question.status}. {can.review(roles) && 'Reopen to edit.'}</p>}
            </form>
          </Card>
          <Card title="Student preview"><Preview d={d} /></Card>
        </div>
        <div className="space-y-4">
          {question && <WorkflowCard question={question} />}
          {question && <AnswerKeyCard question={question} />}
          {question && <HistoryCard questionId={question.id} />}
        </div>
      </div>
    </>
  );
}

function Preview({ d }: { d: Draft }) {
  const [lang, setLang] = useState<'hi' | 'en'>('hi');
  return (
    <div>
      <div className="mb-2 flex gap-2" role="group" aria-label="Preview language">
        {(['hi', 'en'] as const).map((l) => <Button key={l} variant={lang === l ? 'primary' : 'secondary'} onClick={() => setLang(l)}>{l === 'hi' ? 'हिन्दी' : 'English'}</Button>)}
      </div>
      <p lang={lang} className="whitespace-pre-wrap text-base">{lt(d.question_text, lang) || '(no text)'}</p>
      <ol className="mt-2 space-y-1">{d.options.map((o, i) => <li key={o.id} lang={lang} className="rounded border border-slate-200 px-3 py-2 dark:border-slate-700">{String.fromCharCode(65 + i)}. {lt(o.text, lang)}</li>)}</ol>
      <p className="mt-2 text-xs text-slate-500">Students see options in a server-randomized order; the answer key is never sent before finalization.</p>
    </div>
  );
}

const CHECKLIST: [string, string][] = [
  ['source_matches', 'Question text matches the cited primary source and locator'],
  ['answer_verified', 'Correct answer verified against the official key / primary source'],
  ['explanation_reviewed', 'Explanation is accurate and reviewed'],
  ['topic_mapping_correct', 'Section and syllabus topic mapping is correct'],
  ['language_checked', 'Hindi/English wording checked; no ambiguity or meaning change'],
];

function WorkflowCard({ question }: { question: Question }) {
  const { roles } = useAuth();
  const qc = useQueryClient();
  const refresh = () => { void qc.invalidateQueries({ queryKey: ['question', question.id] }); void qc.invalidateQueries({ queryKey: ['history', question.id] }); void qc.invalidateQueries({ queryKey: ['questions'] }); };
  const problems = useQuery({ queryKey: ['q-problems', question.id, question.updated_at], queryFn: () => rpc<{ code: string; hint?: string }[]>('admin_question_problems', { p_question_id: question.id }) });
  const [dialog, setDialog] = useState<null | 'submit' | 'review' | 'retire' | 'reopen'>(null);
  const [checks, setChecks] = useState<Record<string, boolean>>({});
  const [decision, setDecision] = useState<'APPROVE' | 'REJECT'>('APPROVE');
  useEffect(() => { if (dialog === 'review') setChecks({}); }, [dialog]);
  return (
    <Card title={<>Review workflow <Badge>{question.status}</Badge></>}>
      {problems.data && problems.data.length > 0 && (
        <div role="note" className="mb-3 rounded border border-amber-300 bg-amber-50 p-2 text-sm text-amber-950">
          <p className="font-medium">Evidence problems (server check):</p>
          <ul className="list-disc pl-5">{problems.data.map((p, i) => <li key={i}>{p.code.replace(/_/g, ' ')}{p.hint ? ` — ${p.hint}` : ''}</li>)}</ul>
        </div>
      )}
      {problems.data?.length === 0 && <p className="mb-3 text-sm text-green-800">All evidence checks pass.</p>}
      <div className="flex flex-wrap gap-2">
        {can.editContent(roles) && ['DRAFT', 'REJECTED'].includes(question.status) && <Button onClick={() => setDialog('submit')}>Submit for review</Button>}
        {can.review(roles) && question.status === 'IN_REVIEW' && <Button onClick={() => setDialog('review')}>Review…</Button>}
        {can.review(roles) && ['APPROVED', 'IN_REVIEW'].includes(question.status) && <Button variant="secondary" onClick={() => setDialog('reopen')}>Reopen as draft</Button>}
        {can.review(roles) && question.status !== 'RETIRED' && <Button variant="danger" onClick={() => setDialog('retire')}>Retire</Button>}
      </div>
      <ReasonDialog open={dialog === 'submit'} title="Submit for review" onCancel={() => setDialog(null)}
        onConfirm={async (r) => { await rpc('admin_submit_question', { p_question_id: question.id, p_reason: r }); setDialog(null); refresh(); }} />
      <ReasonDialog open={dialog === 'reopen'} title="Reopen as draft (removes from future papers)" onCancel={() => setDialog(null)}
        onConfirm={async (r) => { await rpc('admin_reopen_question', { p_question_id: question.id, p_reason: r }); setDialog(null); refresh(); }} />
      <ReasonDialog open={dialog === 'retire'} danger title="Retire question" confirmLabel="Retire" onCancel={() => setDialog(null)}
        onConfirm={async (r) => { await rpc('admin_retire_question', { p_question_id: question.id, p_reason: r }); setDialog(null); refresh(); }}>
        <p className="text-sm">Excluded from all new papers immediately. Finalized attempts keep their snapshot.</p>
      </ReasonDialog>
      <ReasonDialog open={dialog === 'review'} title="Reviewer decision" confirmLabel={decision === 'APPROVE' ? 'Approve' : 'Reject'} danger={decision === 'REJECT'}
        onCancel={() => setDialog(null)}
        onConfirm={async (r) => { await rpc('admin_review_question', { p_question_id: question.id, p_decision: decision, p_reason: r, p_checklist: checks }); setDialog(null); refresh(); }}>
        <fieldset className="space-y-1">
          <legend className="text-sm font-medium">Decision</legend>
          {(['APPROVE', 'REJECT'] as const).map((x) => <label key={x} className="mr-4 text-sm"><input type="radio" name="decision" checked={decision === x} onChange={() => setDecision(x)} /> {x}</label>)}
        </fieldset>
        {decision === 'APPROVE' && (
          <fieldset className="space-y-1">
            <legend className="text-sm font-medium">Checklist (all required)</legend>
            {CHECKLIST.map(([k, label]) => (
              <label key={k} className="flex gap-2 text-sm"><input type="checkbox" checked={!!checks[k]} onChange={(e) => setChecks({ ...checks, [k]: e.target.checked })} /> {label}</label>
            ))}
          </fieldset>
        )}
      </ReasonDialog>
    </Card>
  );
}

function AnswerKeyCard({ question }: { question: Question }) {
  const { roles } = useAuth();
  const qc = useQueryClient();
  const sources = useSources();
  const keys = useQuery({ queryKey: ['keys', question.id], queryFn: () => q<AnswerKey[]>(supabase.from('question_answer_keys').select('*').eq('question_id', question.id).order('answer_version', { ascending: false })) });
  const [open, setOpen] = useState(false);
  const [f, setF] = useState({ correct: '', status: 'PROVISIONAL', source: '' });
  const label = (oid: string) => { const i = question.options.findIndex((o: QOption) => o.id === oid); return i < 0 ? '(not an option)' : `${String.fromCharCode(65 + i)}. ${lt(question.options[i]?.text)}`; };
  const allowed = can.editContent(roles) && question.status !== 'APPROVED' || can.review(roles);
  return (
    <Card title="Answer key (versioned)" actions={allowed && <Button variant="secondary" onClick={() => setOpen(true)}>New key version</Button>}>
      {keys.data?.length === 0 && <EmptyState title="No answer key yet." />}
      <ul className="space-y-2 text-sm">
        {keys.data?.map((k) => (
          <li key={k.answer_version} className={k.superseded_at ? 'text-slate-500' : ''}>
            <span className="font-semibold">v{k.answer_version}</span> {k.key_status} — {label(k.correct_option_id)}
            <br /><span className="text-xs">{k.superseded_at ? `superseded ${fmtDate(k.superseded_at)}` : 'current'} · {k.reason}</span>
          </li>
        ))}
      </ul>
      <ReasonDialog open={open} title="Record answer key version" onCancel={() => setOpen(false)}
        onConfirm={async (r) => {
          await rpc('admin_set_answer_key', { p_question_id: question.id, p_correct_option_id: f.correct, p_key_status: f.status, p_key_source_id: f.source || null, p_reason: r });
          setOpen(false); void qc.invalidateQueries({ queryKey: ['keys', question.id] }); void qc.invalidateQueries({ queryKey: ['history', question.id] }); void qc.invalidateQueries({ queryKey: ['question', question.id] });
        }}>
        <Select label="Correct option" required value={f.correct} onChange={(e) => setF({ ...f, correct: e.target.value })} placeholder="— select —" options={question.options.map((o, i) => ({ value: o.id, label: `${String.fromCharCode(65 + i)}. ${lt(o.text)}` }))} />
        <Select label="Key status" value={f.status} onChange={(e) => setF({ ...f, status: e.target.value })} options={['PROVISIONAL', 'FINAL', 'REVISED_FINAL'].map((s) => ({ value: s, label: s }))} />
        <Select label="Key source (official answer key)" value={f.source} onChange={(e) => setF({ ...f, source: e.target.value })} placeholder="— none —" options={(sources.data ?? []).map((s) => ({ value: s.id, label: sourceLabel(s) }))} />
        <p className="text-xs text-slate-600">Finalized results keep the key version they were scored with.</p>
      </ReasonDialog>
    </Card>
  );
}

function HistoryCard({ questionId }: { questionId: string }) {
  const h = useQuery({ queryKey: ['history', questionId], queryFn: () => q<{ id: string; event_type: string; reason: string | null; created_at: string; actor_id: string | null }[]>(supabase.from('question_review_events').select('*').eq('question_id', questionId).order('created_at', { ascending: false })) });
  const [open, setOpen] = useState(false);
  return (
    <Card title="History" actions={<Button variant="ghost" onClick={() => setOpen(true)}>Full table</Button>}>
      {h.data?.length === 0 && <EmptyState title="No events yet." />}
      <ol className="space-y-1 text-sm">{h.data?.slice(0, 6).map((e) => <li key={e.id}><span className="font-medium">{e.event_type}</span> · {fmtDate(e.created_at)}<br /><span className="text-xs text-slate-600">{e.reason}</span></li>)}</ol>
      <Dialog open={open} title="Review history" onClose={() => setOpen(false)}>
        <Table caption="Review history" head={['When', 'Event', 'Actor', 'Reason']}>
          {h.data?.map((e) => <tr key={e.id}><Td>{fmtDate(e.created_at)}</Td><Td>{e.event_type}</Td><Td className="font-mono text-xs">{e.actor_id?.slice(0, 8)}</Td><Td>{e.reason}</Td></tr>)}
        </Table>
        <div className="mt-3 text-right"><Button variant="secondary" onClick={() => setOpen(false)}>Close</Button></div>
      </Dialog>
    </Card>
  );
}
