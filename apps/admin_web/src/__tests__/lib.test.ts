import { describe, expect, it, vi } from 'vitest';

const rpcMock = vi.fn();
vi.mock('../lib/supabase', () => ({ supabase: { rpc: (...a: unknown[]) => rpcMock(...a) } }));

import { ApiError, problemsOf, rpc, toApiError } from '../lib/api';
import { sectionSumProblem } from '../features/streams/patternValidation';
import { draftToRow, emptyDraft, validateDraft } from '../features/questions/draft';
import { buildTree } from '../features/syllabus/SyllabusPage';
import { can } from '../lib/roles';
import { lt } from '../lib/i18n';

describe('api error mapping', () => {
  it('maps stable server codes and JSON details', () => {
    const e = toApiError({ message: 'QUESTION_INCOMPLETE', details: '{"problems":[{"code":"ANSWER_KEY_MISSING"}]}' });
    expect(e.code).toBe('QUESTION_INCOMPLETE');
    expect(problemsOf(e)).toEqual([{ code: 'ANSWER_KEY_MISSING' }]);
  });
  it('maps permission errors to FORBIDDEN and keeps unknown messages', () => {
    expect(toApiError({ message: 'permission denied for table questions', code: '42501' }).code).toBe('FORBIDDEN');
    expect(toApiError({ message: 'weird failure' }).code).toBe('DATABASE_ERROR');
  });
  it('rpc throws on {ok:false} envelopes', async () => {
    rpcMock.mockResolvedValueOnce({ data: { ok: false, error: { code: 'INSUFFICIENT_VERIFIED_POOL', message: 'x', details: { sections: [] } } }, error: null });
    await expect(rpc('create_exam_attempt')).rejects.toMatchObject({ code: 'INSUFFICIENT_VERIFIED_POOL' });
    rpcMock.mockResolvedValueOnce({ data: null, error: { message: 'FORBIDDEN', details: null } });
    await expect(rpc('admin_grant_role')).rejects.toBeInstanceOf(ApiError);
    rpcMock.mockResolvedValueOnce({ data: { ok: true, n: 1 }, error: null });
    await expect(rpc('x')).resolves.toEqual({ ok: true, n: 1 });
  });
});

describe('pattern section validation', () => {
  it('flags sums that differ from the pattern total', () => {
    expect(sectionSumProblem(100, [{ question_count: 60 }, { question_count: 40 }])).toBeNull();
    expect(sectionSumProblem(100, [{ question_count: 60 }])).toMatch(/add up to 60/);
    expect(sectionSumProblem(100, [])).toBeNull();
  });
});

describe('question draft', () => {
  it('requires text, per-language options, source and locator', () => {
    const d = emptyDraft();
    const errs = validateDraft(d);
    expect(errs).toContain('Question text is required in at least one language.');
    expect(errs).toContain('Select a source.');
    d.question_text = { hi: 'प्रश्न' };
    d.options = d.options.slice(0, 2).map((o) => ({ ...o, text: { hi: 'क' } }));
    d.source_id = 's'; d.source_locator = 'p.1';
    expect(validateDraft(d)).toEqual([]);
    d.content_type = 'OFFICIAL_PYQ';
    expect(validateDraft(d)).toContain('PYQ requires paper year and question number.');
  });
  it('never sends status or verification columns', () => {
    const row = draftToRow({ ...emptyDraft(), source_id: 's', source_locator: ' p.1 ' });
    expect(Object.keys(row)).not.toContain('status');
    expect(Object.keys(row)).not.toContain('verification_state');
    expect(row.source_locator).toBe('p.1');
  });
});

describe('misc', () => {
  it('builds a topic tree in depth-first order', () => {
    const t = (id: string, parent: string | null) => ({ id, parent_id: parent, stream_id: 's', stream_section_id: null, name: { en: id }, description: null, source_id: null, source_locator: null, sort_order: 0, status: 'DRAFT' as const });
    expect(buildTree([t('c', 'a'), t('a', null), t('b', null)]).map((x) => `${x.id}${x.depth}`)).toEqual(['a0', 'c1', 'b0']);
  });
  it('role helpers (UI only)', () => {
    expect(can.review(['SUPER_ADMIN'])).toBe(true);
    expect(can.editContent(['SUPPORT_ADMIN'])).toBe(false);
    expect(can.readContent(['SUPPORT_ADMIN'])).toBe(false);
  });
  it('localized text prefers Hindi', () => {
    expect(lt({ hi: 'हिन्दी', en: 'English' })).toBe('हिन्दी');
    expect(lt({ en: 'English' })).toBe('English');
    expect(lt(null)).toBe('');
  });
});
