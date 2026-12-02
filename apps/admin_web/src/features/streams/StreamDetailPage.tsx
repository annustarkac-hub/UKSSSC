import { useState } from 'react';
import { useParams } from 'react-router-dom';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { supabase } from '../../lib/supabase';
import { q, rpc } from '../../lib/api';
import { useAuth } from '../../lib/auth';
import { can } from '../../lib/roles';
import { both, fmtDate } from '../../lib/i18n';
import { sourceLabel, useSections, useSources } from '../../lib/queries';
import type { ExamSection, Pattern, Stream, StreamStatus } from '../../lib/types';
import { Badge, Button, Card, EmptyState, ErrorState, Field, Loading, PageHeader, ReasonDialog, Select, SyntheticBanner, Table, Td } from '../../components/ui';
import { sectionSumProblem } from './patternValidation';

export function StreamDetailPage() {
  const { id } = useParams<{ id: string }>();
  const stream = useQuery({ queryKey: ['stream', id], queryFn: () => q<Stream>(supabase.from('exam_streams').select('*').eq('id', id!).single()) });
  if (stream.isLoading) return <Loading />;
  if (stream.error || !stream.data) return <ErrorState error={stream.error ?? new Error('Not found')} />;
  const s = stream.data;
  return (
    <>
      <PageHeader title={s.name} description={`${s.recruitment_name} · ${s.post_name} · Notification ${s.notification_number ?? 'NOT SPECIFIED'}${s.notification_date ? ` (${s.notification_date})` : ''}`} />
      <div className="space-y-4">
        <SyntheticBanner show={s.is_synthetic} />
        <StatusCard stream={s} />
        <SectionsCard stream={s} />
        <PatternsCard stream={s} />
        <PoolHealthCard streamId={s.id} />
      </div>
    </>
  );
}

const TRANSITIONS: { to: StreamStatus; label: string; from: StreamStatus[]; cap: 'editContent' | 'review' | 'superAdmin' }[] = [
  { to: 'REVIEW', label: 'Submit for review', from: ['DRAFT'], cap: 'editContent' },
  { to: 'PUBLISHED', label: 'Publish', from: ['REVIEW'], cap: 'review' },
  { to: 'REVIEW', label: 'Unpublish to review', from: ['PUBLISHED'], cap: 'review' },
  { to: 'DRAFT', label: 'Back to draft', from: ['REVIEW'], cap: 'editContent' },
  { to: 'ARCHIVED', label: 'Archive', from: ['DRAFT', 'REVIEW', 'PUBLISHED'], cap: 'superAdmin' },
];

function StatusCard({ stream }: { stream: Stream }) {
  const { roles } = useAuth();
  const qc = useQueryClient();
  const [pending, setPending] = useState<{ to: StreamStatus; label: string } | null>(null);
  const [release, setRelease] = useState(false);
  const problems = useQuery({
    queryKey: ['publish-problems', stream.id],
    enabled: can.readContent(roles) && stream.status !== 'PUBLISHED',
    queryFn: () => rpc<{ code: string }[]>('admin_publish_stream_problems', { p_stream_id: stream.id }),
  });
  const refresh = () => { void qc.invalidateQueries({ queryKey: ['stream', stream.id] }); void qc.invalidateQueries({ queryKey: ['publish-problems', stream.id] }); void qc.invalidateQueries({ queryKey: ['streams'] }); };
  return (
    <Card title={<>Status <Badge>{stream.status}</Badge></>} actions={<>
      {TRANSITIONS.filter((t) => t.from.includes(stream.status) && can[t.cap](roles)).map((t) => (
        <Button key={t.label} variant={t.to === 'ARCHIVED' ? 'danger' : 'secondary'} onClick={() => setPending(t)}>{t.label}</Button>
      ))}
      {can.review(roles) && <Button variant="secondary" onClick={() => setRelease(true)}>Release answer review</Button>}
    </>}>
      <p className="text-sm">Published {fmtDate(stream.published_at)} · Answer review released {fmtDate(stream.review_released_at)}</p>
      {problems.data && problems.data.length > 0 && (
        <div className="mt-3 rounded border border-amber-300 bg-amber-50 p-3 text-sm text-amber-950" role="note">
          <p className="font-medium">Publication blockers (validated by the server):</p>
          <ul className="list-disc pl-5">{problems.data.map((p, i) => <li key={i}>{p.code.replace(/_/g, ' ')}</li>)}</ul>
        </div>
      )}
      {problems.data?.length === 0 && stream.status !== 'PUBLISHED' && <p className="mt-2 text-sm text-green-800">No publication blockers.</p>}
      <ReasonDialog open={!!pending} title={pending?.label ?? ''} onCancel={() => setPending(null)}
        onConfirm={async (reason) => { await rpc('admin_set_stream_status', { p_stream_id: stream.id, p_status: pending!.to, p_reason: reason }); setPending(null); refresh(); }} />
      <ReasonDialog open={release} title="Release answer review to students" onCancel={() => setRelease(false)}
        onConfirm={async (reason) => { await rpc('admin_release_review', { p_stream_id: stream.id, p_reason: reason }); setRelease(false); refresh(); }}>
        <p className="text-sm">Only for patterns using ADMIN_RELEASE. Students will see correct answers and explanations for finalized attempts.</p>
      </ReasonDialog>
    </Card>
  );
}

function SectionsCard({ stream }: { stream: Stream }) {
  const { roles } = useAuth();
  const qc = useQueryClient();
  const sections = useSections(stream.id);
  const [f, setF] = useState({ key: '', hi: '', en: '' });
  const add = useMutation({
    mutationFn: () => q(supabase.from('stream_sections').insert({ stream_id: stream.id, key: f.key, name: Object.fromEntries(Object.entries({ hi: f.hi, en: f.en }).filter(([, v]) => v)) })),
    onSuccess: () => { setF({ key: '', hi: '', en: '' }); void qc.invalidateQueries({ queryKey: ['sections', stream.id] }); },
  });
  return (
    <Card title="Sections (stable identities)">
      <p className="mb-2 text-sm text-slate-600 dark:text-slate-400">Sections persist across pattern versions; question counts and marks are set per pattern version below.</p>
      {sections.data?.length === 0 && <EmptyState title="No sections defined." />}
      {!!sections.data?.length && (
        <ul className="mb-3 flex flex-wrap gap-2 text-sm">{sections.data.map((s) => <li key={s.id} className="rounded bg-slate-100 px-2 py-1 dark:bg-slate-800"><code>{s.key}</code> — {both(s.name)}</li>)}</ul>
      )}
      {can.editContent(roles) && (
        <form className="grid gap-2 sm:grid-cols-4 sm:items-end" onSubmit={(e) => { e.preventDefault(); add.mutate(); }}>
          <Field label="Key" required pattern="[a-z0-9][a-z0-9-]{0,60}" value={f.key} onChange={(e) => setF({ ...f, key: e.target.value })} />
          <Field label="Name (Hindi)" value={f.hi} onChange={(e) => setF({ ...f, hi: e.target.value })} />
          <Field label="Name (English)" value={f.en} onChange={(e) => setF({ ...f, en: e.target.value })} />
          <Button type="submit" busy={add.isPending} disabled={!f.hi && !f.en}>Add section</Button>
          {add.error && <div className="sm:col-span-4"><ErrorState error={add.error} /></div>}
        </form>
      )}
    </Card>
  );
}

function PatternsCard({ stream }: { stream: Stream }) {
  const { roles } = useAuth();
  const qc = useQueryClient();
  const patterns = useQuery({
    queryKey: ['patterns', stream.id],
    queryFn: () => q<Pattern[]>(supabase.from('stream_pattern_versions').select('*').eq('stream_id', stream.id).order('version', { ascending: false })),
  });
  const [selected, setSelected] = useState<string | null>(null);
  const create = useMutation({
    mutationFn: () => {
      const next = (patterns.data?.[0]?.version ?? 0) + 1;
      const prev = patterns.data?.[0];
      return q<{ id: string }>(supabase.from('stream_pattern_versions').insert({
        stream_id: stream.id, version: next, duration_seconds: prev?.duration_seconds ?? 3600, total_questions: prev?.total_questions ?? 1,
        correct_marks: null, wrong_penalty: null, source_id: stream.source_id,
      }).select('id').single());
    },
    onSuccess: (r) => { void qc.invalidateQueries({ queryKey: ['patterns', stream.id] }); setSelected(r.id); },
  });
  const current = patterns.data?.find((p) => p.id === (selected ?? patterns.data?.[0]?.id));
  return (
    <Card title="Exam pattern versions" actions={can.editContent(roles) && <Button variant="secondary" busy={create.isPending} onClick={() => create.mutate()}>New pattern version</Button>}>
      {create.error && <ErrorState error={create.error} />}
      {patterns.isLoading && <Loading />}
      {patterns.data?.length === 0 && <EmptyState title="Pattern awaiting verification.">Create a version and enter values exactly as stated in the official notification.</EmptyState>}
      {!!patterns.data?.length && (
        <div className="mb-3 flex flex-wrap gap-2" role="tablist" aria-label="Pattern versions">
          {patterns.data.map((p) => (
            <button key={p.id} role="tab" aria-selected={p.id === current?.id} onClick={() => setSelected(p.id)}
              className={`rounded border px-3 py-1 text-sm ${p.id === current?.id ? 'border-indigo-600 bg-indigo-50 dark:bg-indigo-950' : 'border-slate-300'}`}>
              v{p.version} {p.approved_at ? '✓ approved' : 'draft'}{stream.active_pattern_version_id === p.id ? ' · active' : ''}
            </button>
          ))}
        </div>
      )}
      {current && <PatternEditor key={current.id} stream={stream} pattern={current} />}
    </Card>
  );
}

function PatternEditor({ stream, pattern }: { stream: Stream; pattern: Pattern }) {
  const { roles } = useAuth();
  const qc = useQueryClient();
  const sources = useSources();
  const sections = useSections(stream.id);
  const locked = !!pattern.approved_at;
  const editable = !locked && can.editContent(roles);
  const [f, setF] = useState({
    stage_name: pattern.stage_name, duration_minutes: String(pattern.duration_seconds / 60), total_questions: String(pattern.total_questions),
    total_marks: pattern.total_marks ?? '', correct_marks: pattern.correct_marks ?? '', wrong_penalty: pattern.wrong_penalty ?? '',
    unanswered_marks: pattern.unanswered_marks, languages: (pattern.language_config.languages ?? ['hi']).join(','),
    allow_repeat_questions: pattern.allow_repeat_questions, integrity_auto_submit_after: pattern.integrity_auto_submit_after?.toString() ?? '',
    practice_explanations: pattern.practice_explanations, review_release: pattern.review_release,
    source_id: pattern.source_id ?? '', source_locator: pattern.source_locator ?? '', effective_from: pattern.effective_from ?? '',
    qualifying_rule: pattern.qualifying_rule ? JSON.stringify(pattern.qualifying_rule) : '',
  });
  const examSections = useQuery({
    queryKey: ['exam-sections', pattern.id],
    queryFn: () => q<ExamSection[]>(supabase.from('exam_sections').select('*').eq('pattern_version_id', pattern.id).order('display_order')),
  });
  const invalidate = () => { void qc.invalidateQueries({ queryKey: ['patterns', stream.id] }); void qc.invalidateQueries({ queryKey: ['exam-sections', pattern.id] }); void qc.invalidateQueries({ queryKey: ['publish-problems', stream.id] }); void qc.invalidateQueries({ queryKey: ['stream', stream.id] }); };
  const save = useMutation({
    mutationFn: () => {
      let qualifying: unknown = null;
      if (f.qualifying_rule.trim()) qualifying = JSON.parse(f.qualifying_rule);
      return q(supabase.from('stream_pattern_versions').update({
        stage_name: f.stage_name, duration_seconds: Math.round(Number(f.duration_minutes) * 60), total_questions: Number(f.total_questions),
        total_marks: f.total_marks || null, correct_marks: f.correct_marks === '' ? null : f.correct_marks,
        wrong_penalty: f.wrong_penalty === '' ? null : f.wrong_penalty, unanswered_marks: f.unanswered_marks || '0',
        language_config: { languages: f.languages.split(',').map((x) => x.trim()).filter(Boolean) },
        allow_repeat_questions: f.allow_repeat_questions, integrity_auto_submit_after: f.integrity_auto_submit_after ? Number(f.integrity_auto_submit_after) : null,
        practice_explanations: f.practice_explanations, review_release: f.review_release, source_id: f.source_id || null,
        source_locator: f.source_locator || null, effective_from: f.effective_from || null, qualifying_rule: qualifying,
      }).eq('id', pattern.id));
    },
    onSuccess: invalidate,
  });
  const [action, setAction] = useState<'approve' | 'activate' | null>(null);
  const sumProblem = sectionSumProblem(Number(f.total_questions), examSections.data ?? []);
  const set = (k: keyof typeof f) => (e: { target: { value: string } }) => setF({ ...f, [k]: e.target.value });

  return (
    <div className="space-y-4">
      <p className="text-sm">{locked ? `Approved ${fmtDate(pattern.approved_at)} — immutable. Create a new version for any change.` : 'Draft. Leave marking fields empty when the notification does not specify them (NOT SPECIFIED); approval is then blocked.'}</p>
      <form className="grid gap-3 sm:grid-cols-3" onSubmit={(e) => { e.preventDefault(); save.mutate(); }}>
        <fieldset disabled={!editable} className="contents">
          <Field label="Stage name" value={f.stage_name} onChange={set('stage_name')} />
          <Field label="Duration (minutes)" type="number" min={1} step="any" required value={f.duration_minutes} onChange={set('duration_minutes')} />
          <Field label="Total questions" type="number" min={1} required value={f.total_questions} onChange={set('total_questions')} />
          <Field label="Total marks" type="number" step="any" min={0} value={f.total_marks} onChange={set('total_marks')} />
          <Field label="Marks per correct answer" type="number" step="any" min={0} value={f.correct_marks} onChange={set('correct_marks')} hint="empty = NOT SPECIFIED" />
          <Field label="Penalty per wrong answer (positive)" type="number" step="any" min={0} value={f.wrong_penalty} onChange={set('wrong_penalty')} hint="0 only if the notification states no negative marking" />
          <Field label="Marks for unanswered" type="number" step="any" min={0} value={f.unanswered_marks} onChange={set('unanswered_marks')} />
          <Field label="Languages (comma separated)" value={f.languages} onChange={set('languages')} hint="hi,en" />
          <Field label="Auto-submit after N focus-loss events" type="number" min={1} value={f.integrity_auto_submit_after} onChange={set('integrity_auto_submit_after')} hint="empty = warnings only" />
          <Select label="Answer review release" value={f.review_release} onChange={set('review_release')} options={[{ value: 'AFTER_SUBMIT', label: 'After submission' }, { value: 'ADMIN_RELEASE', label: 'When an admin releases it' }]} />
          <Select label="Pattern source" value={f.source_id} onChange={set('source_id')} placeholder="— select —" options={(sources.data ?? []).map((s) => ({ value: s.id, label: sourceLabel(s) }))} />
          <Field label="Source locator (page/annexure)" value={f.source_locator} onChange={set('source_locator')} />
          <Field label="Effective from" type="date" value={f.effective_from} onChange={set('effective_from')} />
          <Field label='Qualifying rule JSON (only if officially stated)' value={f.qualifying_rule} onChange={set('qualifying_rule')} hint='e.g. {"overall_min_marks": 40}' />
          <label className="flex items-center gap-2 text-sm"><input type="checkbox" checked={f.allow_repeat_questions} onChange={(e) => setF({ ...f, allow_repeat_questions: e.target.checked })} /> Allow previously seen questions when unseen pool is short (disclosed to students)</label>
          <label className="flex items-center gap-2 text-sm"><input type="checkbox" checked={f.practice_explanations} onChange={(e) => setF({ ...f, practice_explanations: e.target.checked })} /> Instant explanations in practice mode</label>
        </fieldset>
        {editable && <div className="sm:col-span-3"><Button type="submit" busy={save.isPending}>Save pattern</Button></div>}
        {save.error && <div className="sm:col-span-3"><ErrorState error={save.error} /></div>}
      </form>

      <SectionAllocation pattern={pattern} editable={editable} sections={sections.data ?? []} rows={examSections.data ?? []} onChange={invalidate} />
      {sumProblem && <p role="alert" className="text-sm text-red-700">{sumProblem}</p>}

      <div className="flex flex-wrap gap-2">
        {!locked && can.review(roles) && <Button onClick={() => setAction('approve')}>Approve pattern</Button>}
        {locked && stream.active_pattern_version_id !== pattern.id && can.review(roles) && <Button variant="secondary" onClick={() => setAction('activate')}>Make active pattern</Button>}
      </div>
      <ReasonDialog open={action !== null} title={action === 'approve' ? 'Approve pattern (verified against notification)' : 'Activate pattern version'}
        onCancel={() => setAction(null)}
        onConfirm={async (reason) => {
          await rpc(action === 'approve' ? 'admin_approve_pattern' : 'admin_activate_pattern', { p_pattern_id: pattern.id, p_reason: reason });
          setAction(null); invalidate();
        }} />
    </div>
  );
}

function SectionAllocation({ pattern, editable, sections, rows, onChange }: {
  pattern: Pattern; editable: boolean; sections: { id: string; key: string; name: unknown }[]; rows: ExamSection[]; onChange: () => void;
}) {
  const [f, setF] = useState({ stream_section_id: '', question_count: '', marks: '', penalty: '' });
  const [err, setErr] = useState<unknown>(null);
  const add = async () => {
    setErr(null);
    try {
      await q(supabase.from('exam_sections').insert({ pattern_version_id: pattern.id, stream_section_id: f.stream_section_id,
        question_count: Number(f.question_count), marks_per_correct: f.marks || null, wrong_penalty: f.penalty || null, display_order: rows.length + 1 }));
      setF({ stream_section_id: '', question_count: '', marks: '', penalty: '' }); onChange();
    } catch (e) { setErr(e); }
  };
  const remove = async (id: string) => { setErr(null); try { await q(supabase.from('exam_sections').delete().eq('id', id)); onChange(); } catch (e) { setErr(e); } };
  const name = (id: string) => { const s = sections.find((x) => x.id === id); return s ? `${s.key} — ${both(s.name)}` : id; };
  return (
    <div>
      <h3 className="mb-2 text-sm font-semibold">Section allocation</h3>
      {rows.length === 0 ? <EmptyState title="No sections allocated to this pattern." /> : (
        <Table caption="Section allocation" head={['Section', 'Questions', 'Marks/correct', 'Penalty', '']}>
          {rows.map((r) => (
            <tr key={r.id}><Td>{name(r.stream_section_id)}</Td><Td>{r.question_count}</Td><Td>{r.marks_per_correct ?? 'pattern default'}</Td><Td>{r.wrong_penalty ?? 'pattern default'}</Td>
              <Td>{editable && <Button variant="ghost" onClick={() => void remove(r.id)}>Remove</Button>}</Td></tr>
          ))}
        </Table>
      )}
      {editable && (
        <form className="mt-2 grid gap-2 sm:grid-cols-5 sm:items-end" onSubmit={(e) => { e.preventDefault(); void add(); }}>
          <Select label="Section" required value={f.stream_section_id} onChange={(e) => setF({ ...f, stream_section_id: e.target.value })} placeholder="— select —"
            options={sections.filter((s) => !rows.some((r) => r.stream_section_id === s.id)).map((s) => ({ value: s.id, label: s.key }))} />
          <Field label="Questions" type="number" min={1} required value={f.question_count} onChange={(e) => setF({ ...f, question_count: e.target.value })} />
          <Field label="Marks override" type="number" step="any" min={0} value={f.marks} onChange={(e) => setF({ ...f, marks: e.target.value })} />
          <Field label="Penalty override" type="number" step="any" min={0} value={f.penalty} onChange={(e) => setF({ ...f, penalty: e.target.value })} />
          <Button type="submit">Add</Button>
        </form>
      )}
      {err != null && <ErrorState error={err} />}
    </div>
  );
}

interface PoolHealth {
  computed_at: string; reuse_rate_30d: string | number | null; failed_generations_30d: number; note: string;
  sections: { key: string; required_per_paper: number; eligible_verified: number; approved_total: number; stale_or_overdue: number; in_review: number; non_overlapping_papers_possible: number; avg_unseen_per_active_student: number | null }[];
}

function PoolHealthCard({ streamId }: { streamId: string }) {
  const h = useQuery({ queryKey: ['pool-health', streamId], queryFn: () => rpc<PoolHealth>('admin_pool_health', { p_stream_id: streamId }) });
  return (
    <Card title="Question pool health" actions={<Button variant="secondary" onClick={() => void h.refetch()} busy={h.isFetching}>Refresh</Button>}>
      {h.isLoading && <Loading />}
      {h.error && <ErrorState error={h.error} />}
      {h.data && (
        <>
          <p className="mb-2 text-xs text-slate-500">Computed {fmtDate(h.data.computed_at)}. {h.data.note}</p>
          {h.data.sections.length === 0 ? <EmptyState title="No active pattern — pool health unavailable." /> : (
            <Table caption="Pool health by section" head={['Section', 'Needed/paper', 'Eligible verified', 'Approved', 'Stale/overdue', 'In review', 'Non-overlapping papers', 'Avg unseen / active student']}>
              {h.data.sections.map((s) => (
                <tr key={s.key} className={s.eligible_verified < s.required_per_paper ? 'bg-red-50 dark:bg-red-950' : ''}>
                  <Td>{s.key}</Td><Td>{s.required_per_paper}</Td><Td>{s.eligible_verified}{s.eligible_verified < s.required_per_paper && <span className="ml-1 font-semibold text-red-700">insufficient</span>}</Td>
                  <Td>{s.approved_total}</Td><Td>{s.stale_or_overdue}</Td><Td>{s.in_review}</Td><Td>{s.non_overlapping_papers_possible}</Td><Td>{s.avg_unseen_per_active_student ?? '—'}</Td>
                </tr>
              ))}
            </Table>
          )}
          <p className="mt-2 text-sm">Reuse rate (30d): {h.data.reuse_rate_30d ?? 'no attempts'} · Failed generations (30d): {h.data.failed_generations_30d}</p>
        </>
      )}
    </Card>
  );
}
