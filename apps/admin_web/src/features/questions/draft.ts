import type { ContentType, QOption, Question } from '../../lib/types';

export interface Draft {
  stream_section_id: string; topic_id: string; content_type: ContentType;
  question_text: { hi?: string; en?: string }; options: QOption[]; explanation: { hi?: string; en?: string };
  source_id: string; source_locator: string; evidence_excerpt: string;
  paper_year: string; shift: string; question_number: string; difficulty: string;
  valid_from: string; valid_until: string; review_due_at: string;
}

const newOption = (): QOption => ({ id: crypto.randomUUID(), text: {} });

export const emptyDraft = (): Draft => ({
  stream_section_id: '', topic_id: '', content_type: 'ORIGINAL_PRACTICE', question_text: {}, options: [newOption(), newOption(), newOption(), newOption()],
  explanation: {}, source_id: '', source_locator: '', evidence_excerpt: '', paper_year: '', shift: '', question_number: '', difficulty: '',
  valid_from: '', valid_until: '', review_due_at: '',
});

export const questionToDraft = (x: Question): Draft => ({
  stream_section_id: x.stream_section_id ?? '', topic_id: x.topic_id ?? '', content_type: x.content_type,
  question_text: { ...(x.question_text ?? {}) }, options: x.options.map((o) => ({ id: o.id, text: { ...(o.text ?? {}) } })),
  explanation: { ...(x.explanation ?? {}) }, source_id: x.source_id, source_locator: x.source_locator, evidence_excerpt: x.evidence_excerpt ?? '',
  paper_year: x.paper_year?.toString() ?? '', shift: x.shift ?? '', question_number: x.question_number?.toString() ?? '',
  difficulty: x.difficulty?.toString() ?? '', valid_from: x.valid_from ?? '', valid_until: x.valid_until ?? '',
  review_due_at: x.review_due_at?.slice(0, 10) ?? '',
});

const clean = (o: { hi?: string; en?: string }) =>
  Object.fromEntries(Object.entries(o).map(([k, v]) => [k, (v ?? '').trim()]).filter(([, v]) => v));

/** Shape a draft into the content columns the API allows (status columns are never sent). */
export function draftToRow(d: Draft) {
  return {
    stream_section_id: d.stream_section_id || null, topic_id: d.topic_id || null, content_type: d.content_type,
    question_text: clean(d.question_text), options: d.options.map((o) => ({ id: o.id, text: clean(o.text ?? {}) })),
    explanation: Object.keys(clean(d.explanation)).length ? clean(d.explanation) : null,
    source_id: d.source_id, source_locator: d.source_locator.trim(), evidence_excerpt: d.evidence_excerpt.trim() || null,
    paper_year: d.paper_year ? Number(d.paper_year) : null, shift: d.shift.trim() || null,
    question_number: d.question_number ? Number(d.question_number) : null, difficulty: d.difficulty ? Number(d.difficulty) : null,
    valid_from: d.valid_from || null, valid_until: d.valid_until || null, review_due_at: d.review_due_at ? `${d.review_due_at}T00:00:00Z` : null,
  };
}

/** Early, friendly checks. The database re-validates everything. */
export function validateDraft(d: Draft): string[] {
  const e: string[] = [];
  const langs = Object.keys(clean(d.question_text));
  if (langs.length === 0) e.push('Question text is required in at least one language.');
  if (d.options.length < 2 || d.options.length > 6) e.push('Provide 2–6 options.');
  d.options.forEach((o, i) => {
    for (const l of langs) if (!(o.text as Record<string, string | undefined>)?.[l]?.trim()) e.push(`Option ${String.fromCharCode(65 + i)} is missing ${l === 'hi' ? 'Hindi' : 'English'} text.`);
  });
  if (!d.source_id) e.push('Select a source.');
  if (!d.source_locator.trim()) e.push('Enter the exact source locator.');
  if (d.content_type === 'OFFICIAL_PYQ' && (!d.paper_year || !d.question_number)) e.push('PYQ requires paper year and question number.');
  if (d.content_type === 'CURRENT_AFFAIRS' && (!d.valid_from || !d.review_due_at)) e.push('Current affairs require a valid-from date and review due date.');
  return e;
}
