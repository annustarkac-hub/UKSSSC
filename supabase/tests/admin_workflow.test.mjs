import { test, after } from 'node:test';
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { pool, as, rpc, su, createUser, createAdmin, grantRole, buildStream, key, rejects } from './helpers.mjs';

after(() => pool.end());

const q = (uid, sql, params = []) => as(uid, async (c) => (await c.query(sql, params)).rows);
const one = async (uid, sql, params) => (await q(uid, sql, params))[0];
const CHECKLIST = { source_matches: true, answer_verified: true, explanation_reviewed: true, topic_mapping_correct: true, language_checked: true };
const opts = () => [0, 1, 2, 3].map((i) => ({ id: randomUUID(), text: { hi: `विकल्प ${i}`, en: `Option ${i}` } }));

/** Content admin builds a stream through RLS-protected tables (no superuser). */
async function draftStream(ca) {
  const src = await one(ca, `insert into sources(source_type, title, publisher, url, accessed_at, page_or_locator, rights_status)
    values ('OFFICIAL_NOTIFICATION', 'Test notification (fixture metadata)', 'Test publisher', 'https://example.invalid/n.pdf', now(), 'p.3', 'LINK_ONLY') returning id`);
  const stream = await one(ca, `insert into exam_streams(slug, name, recruitment_name, post_name, notification_number, source_id)
    values ($1, 'Workflow stream', 'Recruitment X', 'Post Y', 'ADV-TEST/1', $2) returning id`, [`wf-${randomUUID().slice(0, 8)}`, src.id]);
  const sec = await one(ca, `insert into stream_sections(stream_id, key, name) values ($1, 'gk', '{"en":"GK","hi":"सामान्य ज्ञान"}') returning id`, [stream.id]);
  const pat = await one(ca, `insert into stream_pattern_versions(stream_id, version, duration_seconds, total_questions, correct_marks, wrong_penalty, source_id, source_locator)
    values ($1, 1, 600, 2, 1, 0.25, $2, 'Annexure 1, p.3') returning id`, [stream.id, src.id]);
  const topic = await one(ca, `insert into syllabus_topics(stream_id, stream_section_id, name, source_id, source_locator)
    values ($1, $2, '{"en":"History"}', $3, 'Annexure 1') returning id`, [stream.id, sec.id, src.id]);
  return { src: src.id, stream: stream.id, sec: sec.id, pat: pat.id, topic: topic.id };
}

async function draftQuestion(ca, d, extra = {}) {
  const o = opts();
  const row = await one(ca, `insert into questions(stream_id, topic_id, stream_section_id, content_type, question_text, options, explanation, source_id, source_locator)
    values ($1,$2,$3,$4,$5,$6,$7,$8,$9) returning id, status, verification_state, fingerprint`,
    [d.stream, d.topic, d.sec, extra.content_type ?? 'ORIGINAL_PRACTICE', { en: `Q ${randomUUID()}` }, JSON.stringify(o),
     { en: 'because' }, extra.source ?? d.src, extra.locator ?? 'p.1 Q1']);
  return { ...row, options: o };
}

test('stream builder → pattern approval → publish validation (full role flow)', async () => {
  const ca = await createAdmin('CONTENT_ADMIN'); const rev = await createAdmin('REVIEWER');
  const d = await draftStream(ca);
  // student-facing: draft stream invisible
  const student = await createUser();
  assert.equal((await q(student, `select * from exam_streams where id=$1`, [d.stream])).length, 0);

  // pattern with no sections fails approval with explicit problem list
  let e = await rejects(rpc(rev, 'admin_approve_pattern', { p_pattern_id: d.pat, p_reason: 'checked notification' }), 'PATTERN_INCOMPLETE');
  assert.match(e.detail, /SECTION_COUNT_MISMATCH/);
  await q(ca, `insert into exam_sections(pattern_version_id, stream_section_id, question_count) values ($1,$2,2)`, [d.pat, d.sec]);
  await rpc(rev, 'admin_approve_pattern', { p_pattern_id: d.pat, p_reason: 'checked against notification p.3' });
  // approved pattern is immutable
  await rejects(q(ca, `update stream_pattern_versions set wrong_penalty = 0 where id=$1`, [d.pat]), 'PATTERN_LOCKED');
  await rejects(q(ca, `insert into exam_sections(pattern_version_id, stream_section_id, question_count) values ($1,$2,1)`, [d.pat, d.sec]), /PATTERN_LOCKED|duplicate/);
  // content admin cannot set status directly
  await rejects(q(ca, `update exam_streams set status='PUBLISHED' where id=$1`, [d.stream]), /permission denied/);

  let problems = await rpc(ca, 'admin_publish_stream_problems', { p_stream_id: d.stream });
  assert.deepEqual(problems.map((p) => p.code).sort(), ['NO_ACTIVE_PATTERN']);
  await rpc(rev, 'admin_activate_pattern', { p_pattern_id: d.pat, p_reason: 'activate v1 pattern' });
  problems = await rpc(ca, 'admin_publish_stream_problems', { p_stream_id: d.stream });
  assert.deepEqual(problems.map((p) => p.code), ['SECTION_WITHOUT_ACTIVE_TOPIC']);
  await rpc(rev, 'admin_set_topic_status', { p_topic_id: d.topic, p_status: 'ACTIVE', p_reason: 'syllabus verified' });
  await rpc(rev, 'admin_set_stream_status', { p_stream_id: d.stream, p_status: 'PUBLISHED', p_reason: 'all checks passed' });
  assert.equal((await q(student, `select * from exam_streams where id=$1`, [d.stream])).length, 1);
  // published + no questions -> explicit pool error, not an empty paper
  const r = await rpc(student, 'create_exam_attempt', { p_stream_id: d.stream, p_mode: 'MOCK', p_idempotency_key: key(), p_options: {} });
  assert.equal(r.error.code, 'INSUFFICIENT_VERIFIED_POOL');
  // published stream locked against casual edits
  await rejects(q(ca, `update exam_streams set name='changed' where id=$1`, [d.stream]), 'STREAM_LOCKED');
  // audit trail exists for each transition
  const sa = await createAdmin('SUPER_ADMIN');
  const logs = await q(sa, `select reason from audit_logs where entity_type='exam_streams' and entity_id=$1 and reason is not null`, [d.stream]);
  assert.ok(logs.some((l) => l.reason === 'all checks passed'));
});

test('pattern missing marking values cannot be approved (NOT_SPECIFIED stays NULL)', async () => {
  const ca = await createAdmin('CONTENT_ADMIN'); const rev = await createAdmin('REVIEWER');
  const d = await draftStream(ca);
  await q(ca, `update stream_pattern_versions set wrong_penalty = null where id=$1`, [d.pat]);
  await q(ca, `insert into exam_sections(pattern_version_id, stream_section_id, question_count) values ($1,$2,2)`, [d.pat, d.sec]);
  const e = await rejects(rpc(rev, 'admin_approve_pattern', { p_pattern_id: d.pat, p_reason: 'checking pattern' }), 'PATTERN_INCOMPLETE');
  assert.match(e.detail, /WRONG_PENALTY_NOT_SPECIFIED/);
});

test('question lifecycle: evidence, key, checklist, maker-checker, lock, reopen, retire', async () => {
  const ca = await createAdmin('CONTENT_ADMIN'); const rev = await createAdmin('REVIEWER');
  const d = await draftStream(ca);
  await rpc(rev, 'admin_set_topic_status', { p_topic_id: d.topic, p_status: 'ACTIVE', p_reason: 'syllabus verified' });
  const qn = await draftQuestion(ca, d);
  assert.deepEqual([qn.status, qn.verification_state], ['DRAFT', 'UNVERIFIED']);
  assert.match(qn.fingerprint, /^[0-9a-f]{32}$/);
  // duplicate fingerprint rejected
  await rejects(q(ca, `insert into questions(stream_id, topic_id, stream_section_id, content_type, question_text, options, explanation, source_id, source_locator)
    select stream_id, topic_id, stream_section_id, content_type, question_text, options, explanation, source_id, source_locator from questions where id=$1`, [qn.id]), /duplicate key/);
  // cannot self-insert an approved question
  await rejects(q(ca, `insert into questions(stream_id, content_type, question_text, options, source_id, source_locator, status)
    values ($1,'ORIGINAL_PRACTICE','{"en":"x"}', $2, $3, 'l', 'APPROVED')`, [d.stream, JSON.stringify(opts()), d.src]), /permission denied/);

  let e = await rejects(rpc(ca, 'admin_submit_question', { p_question_id: qn.id }), 'QUESTION_INCOMPLETE');
  assert.match(e.detail, /ANSWER_KEY_MISSING/);
  await rejects(rpc(ca, 'admin_set_answer_key', { p_question_id: qn.id, p_correct_option_id: randomUUID(), p_key_status: 'PROVISIONAL', p_key_source_id: null, p_reason: 'initial key' }), 'OPTION_NOT_IN_QUESTION');
  await rpc(ca, 'admin_set_answer_key', { p_question_id: qn.id, p_correct_option_id: qn.options[1].id, p_key_status: 'FINAL', p_key_source_id: d.src, p_reason: 'initial key' });
  await rpc(ca, 'admin_submit_question', { p_question_id: qn.id });
  // editing while in review is blocked
  await rejects(q(ca, `update questions set explanation='{"en":"new"}' where id=$1`, [qn.id]), 'QUESTION_LOCKED');

  e = await rejects(rpc(rev, 'admin_review_question', { p_question_id: qn.id, p_decision: 'APPROVE', p_reason: 'verified vs source', p_checklist: { source_matches: true } }), 'CHECKLIST_INCOMPLETE');
  assert.match(e.detail, /answer_verified/);
  // maker-checker: an admin with both roles cannot approve own question
  const both = await createAdmin('CONTENT_ADMIN'); await grantRole(both, 'REVIEWER');
  const own = await draftQuestion(both, d);
  await rpc(both, 'admin_set_answer_key', { p_question_id: own.id, p_correct_option_id: own.options[0].id, p_key_status: 'FINAL', p_key_source_id: d.src, p_reason: 'initial key' });
  await rpc(both, 'admin_submit_question', { p_question_id: own.id });
  await rejects(rpc(both, 'admin_review_question', { p_question_id: own.id, p_decision: 'APPROVE', p_reason: 'self approve', p_checklist: CHECKLIST }), 'SELF_APPROVAL_NOT_ALLOWED');

  await rpc(rev, 'admin_review_question', { p_question_id: qn.id, p_decision: 'APPROVE', p_reason: 'verified vs source p.1', p_checklist: CHECKLIST });
  let row = await one(rev, `select status, verification_state, approved_by from questions where id=$1`, [qn.id]);
  assert.deepEqual(row, { status: 'APPROVED', verification_state: 'VERIFIED', approved_by: rev });
  await rejects(q(ca, `update questions set question_text='{"en":"sneaky"}' where id=$1`, [qn.id]), 'QUESTION_LOCKED');
  // content admin alone cannot unpublish; reviewer can reopen
  await rejects(rpc(ca, 'admin_reopen_question', { p_question_id: qn.id, p_reason: 'fix typo please' }), 'FORBIDDEN');
  await rpc(rev, 'admin_reopen_question', { p_question_id: qn.id, p_reason: 'fix typo please' });
  await q(ca, `update questions set question_text='{"en":"fixed"}' where id=$1`, [qn.id]);
  row = await one(rev, `select status, content_version from questions where id=$1`, [qn.id]);
  assert.deepEqual(row, { status: 'DRAFT', content_version: 2 });
  await rpc(rev, 'admin_retire_question', { p_question_id: qn.id, p_reason: 'superseded content' });
  const events = await q(rev, `select event_type from question_review_events where question_id=$1 order by created_at`, [qn.id]);
  assert.deepEqual(events.map((x) => x.event_type), ['ANSWER_KEY_VERSION', 'SUBMITTED', 'APPROVE', 'REOPENED', 'RETIRED']);
});

test('PYQ rules: identity required; official paper + reproduction rights required to approve', async () => {
  const ca = await createAdmin('CONTENT_ADMIN'); const rev = await createAdmin('REVIEWER');
  const d = await draftStream(ca);
  await rpc(rev, 'admin_set_topic_status', { p_topic_id: d.topic, p_status: 'ACTIVE', p_reason: 'syllabus verified' });
  await rejects(draftQuestion(ca, d, { content_type: 'OFFICIAL_PYQ' }), /questions_pyq_identity/);
  const paper = await one(ca, `insert into sources(source_type, title, publisher, url, rights_status) values ('OFFICIAL_QUESTION_PAPER','Paper','Commission','https://example.invalid/p.pdf','LINK_ONLY') returning id`);
  const o = opts();
  const qn = await one(ca, `insert into questions(stream_id, topic_id, stream_section_id, content_type, question_text, options, explanation, source_id, source_locator, paper_year, shift, question_number)
    values ($1,$2,$3,'OFFICIAL_PYQ','{"en":"pyq"}',$4,'{"en":"e"}',$5,'Q.12',2021,'Morning',12) returning id`, [d.stream, d.topic, d.sec, JSON.stringify(o), paper.id]);
  await rejects(rpc(ca, 'admin_set_answer_key', { p_question_id: qn.id, p_correct_option_id: o[0].id, p_key_status: 'FINAL', p_key_source_id: null, p_reason: 'key from memory' }), 'PYQ_KEY_SOURCE_REQUIRED');
  await rpc(ca, 'admin_set_answer_key', { p_question_id: qn.id, p_correct_option_id: o[0].id, p_key_status: 'PROVISIONAL', p_key_source_id: null, p_reason: 'provisional key' });
  const e = await rejects(rpc(ca, 'admin_submit_question', { p_question_id: qn.id }), 'QUESTION_INCOMPLETE');
  assert.match(e.detail, /PYQ_REPRODUCTION_RIGHTS_UNCLEAR/);
});

test('sources are immutable evidence; synthetic sources cannot be created via API', async () => {
  const ca = await createAdmin('CONTENT_ADMIN');
  const s = await one(ca, `insert into sources(source_type, title, publisher, url) values ('GAZETTE','Gazette X','Govt','https://example.invalid/g') returning id`);
  await rejects(q(ca, `update sources set title='other' where id=$1`, [s.id]), /permission denied/);
  await q(ca, `update sources set notes='checked mirror' where id=$1`, [s.id]);
  await rejects(q(ca, `delete from sources where id=$1`, [s.id]), /permission denied/);
  await rejects(q(ca, `insert into sources(source_type, title, publisher, url) values ('SYNTHETIC_TEST_FIXTURE','x fixture','yy','https://example.invalid')`), /sources_synthetic_flag|permission denied/);
  await rejects(q(ca, `insert into sources(source_type, title, publisher) values ('GAZETTE','No locator','Govt')`), /sources_locatable/);
});

test('CSV staging import validates every rule and only creates drafts', async () => {
  const ca = await createAdmin('CONTENT_ADMIN'); const rev = await createAdmin('REVIEWER');
  const d = await draftStream(ca);
  const base = {
    section_key: 'gk', topic_id: d.topic, content_type: 'ORIGINAL_PRACTICE', question_hi: 'प्रश्न एक', question_en: 'Question one',
    option_a_hi: 'क', option_a_en: 'A', option_b_hi: 'ख', option_b_en: 'B', option_c_hi: 'ग', option_c_en: 'C', option_d_hi: 'घ', option_d_en: 'D',
    correct_option: 'B', explanation_hi: 'व्याख्या', explanation_en: 'Explanation', source_id: d.src, source_locator: 'p.4',
  };
  const rows = [
    { ...base, row_number: 2 },
    { ...base, row_number: 3, question_en: 'Question two', question_hi: 'प्रश्न दो', source_id: '' },
    { ...base, row_number: 4, question_en: 'Question three', question_hi: 'प्रश्न तीन', topic_id: '' },
    { ...base, row_number: 5, question_en: 'Question four', question_hi: 'प्रश्न चार', correct_option: '' },
    { ...base, row_number: 6 }, // duplicate of row 2
    { ...base, row_number: 7, question_en: 'Q5', question_hi: 'प5', option_b_hi: '', option_b_en: '', option_c_hi: '', option_c_en: '', option_d_hi: '', option_d_en: '', correct_option: 'A' },
    { ...base, row_number: 8, question_en: 'Q6', question_hi: 'प6', explanation_hi: '', explanation_en: '' },
    { ...base, row_number: 9, question_en: 'Q7', question_hi: 'प7', verification_state: 'VERIFIED' },
    { ...base, row_number: 10, question_en: 'Q8', question_hi: 'प8', content_type: 'NOT_A_TYPE' },
    { ...base, row_number: 11, question_en: 'Q9', question_hi: 'प9', content_type: 'OFFICIAL_PYQ' },
    { ...base, row_number: 12, question_en: 'Q10 \u0007bell', question_hi: 'प10' },
    { ...base, row_number: 13, question_en: 'Q11', question_hi: 'प11', correct_option: 'E' },
  ];
  const dry = await rpc(ca, 'admin_stage_import', { p_stream_id: d.stream, p_file_name: 't.csv', p_file_sha256: null, p_rows: JSON.stringify(rows), p_dry_run: true });
  assert.equal(dry.accepted_rows, 1);
  const res = await rpc(ca, 'admin_stage_import', { p_stream_id: d.stream, p_file_name: 't.csv', p_file_sha256: null, p_rows: JSON.stringify(rows), p_dry_run: false });
  const byRow = Object.fromEntries(res.row_errors.map((r) => [r.row, r.errors]));
  assert.equal(res.accepted_rows, 1);
  assert.deepEqual(byRow[3], ['SOURCE_REFERENCE_MISSING']);
  assert.deepEqual(byRow[4], ['TOPIC_MAPPING_MISSING']);
  assert.deepEqual(byRow[5], ['CORRECT_ANSWER_MISSING']);
  assert.deepEqual(byRow[6], ['DUPLICATE_IN_FILE']);
  assert.deepEqual(byRow[7], ['INVALID_OPTION_COUNT']);
  assert.deepEqual(byRow[8], ['EXPLANATION_MISSING']);
  assert.deepEqual(byRow[9], ['UNAPPROVED_VERIFICATION_STATE']);
  assert.deepEqual(byRow[10], ['UNSUPPORTED_CONTENT_TYPE']);
  assert.deepEqual(byRow[11], ['PYQ_LOCATOR_INCOMPLETE', 'PYQ_SOURCE_NOT_OFFICIAL_PAPER']);
  assert.deepEqual(byRow[12], ['INVALID_TEXT_ENCODING']);
  assert.deepEqual(byRow[13], ['CORRECT_ANSWER_NOT_AN_OPTION']);
  const staged = await q(rev, `select status, verification_state from questions where stream_id=$1`, [d.stream]);
  assert.deepEqual(staged, [{ status: 'DRAFT', verification_state: 'UNVERIFIED' }]);
  // re-import of the same content is flagged as duplicate
  const again = await rpc(ca, 'admin_stage_import', { p_stream_id: d.stream, p_file_name: 't.csv', p_file_sha256: null, p_rows: JSON.stringify([rows[0]]), p_dry_run: true });
  assert.deepEqual(again.row_errors[0].errors, ['DUPLICATE_FINGERPRINT']);
  await rejects(rpc(rev, 'admin_stage_import', { p_stream_id: d.stream, p_file_name: 't.csv', p_file_sha256: null, p_rows: '[]', p_dry_run: true }), 'FORBIDDEN');
});

test('research drafts become DRAFT questions only; never published directly', async () => {
  const ca = await createAdmin('CONTENT_ADMIN'); const rev = await createAdmin('REVIEWER');
  const d = await draftStream(ca);
  const o = opts();
  const draft = await one(ca, `insert into research_drafts(stream_id, topic_id, draft_payload, source_id, source_locator, extraction_method)
    values ($1,$2,$3,$4,'p.9','ASSISTED_DRAFT') returning id`, [d.stream, d.topic,
    { question_text: { en: 'Research Q' }, options: o, explanation: { en: 'x' } }, d.src]);
  await rejects(q(ca, `update research_drafts set status='PROMOTED' where id=$1`, [draft.id]), /permission denied/);
  await rejects(rpc(rev, 'admin_review_research_draft', { p_draft_id: draft.id, p_decision: 'PROMOTE', p_reason: 'looks right', p_checklist: {} }), 'CHECKLIST_INCOMPLETE');
  const r = await rpc(rev, 'admin_review_research_draft', { p_draft_id: draft.id, p_decision: 'PROMOTE', p_reason: 'claim matches p.9', p_checklist: { claim_matches_primary_source: true } });
  const qn = await one(rev, `select status, verification_state from questions where id=$1`, [r.question_id]);
  assert.deepEqual(qn, { status: 'DRAFT', verification_state: 'UNVERIFIED' });
});

test('notes: publish workflow, student visibility, retraction sync', async () => {
  const ca = await createAdmin('CONTENT_ADMIN'); const rev = await createAdmin('REVIEWER');
  const s = await buildStream({ sections: [{ key: 'a', count: 1, pool: 1 }] });
  const u = await createUser();
  const n = await one(ca, `insert into short_notes(stream_id, title, body_markdown, source_id, source_locator) values ($1,'Note','# Body',$2,'p.1') returning id`, [s.streamId, s.sourceId]);
  await rejects(rpc(rev, 'admin_note_transition', { p_note_id: n.id, p_action: 'PUBLISH', p_reason: 'publish now' }), 'INVALID_TRANSITION');
  await rpc(ca, 'admin_note_transition', { p_note_id: n.id, p_action: 'SUBMIT', p_reason: 'ready for review' });
  await rejects(q(ca, `update short_notes set body_markdown='x' where id=$1`, [n.id]), 'NOTE_LOCKED');
  await rpc(rev, 'admin_note_transition', { p_note_id: n.id, p_action: 'PUBLISH', p_reason: 'checked sources' });
  assert.equal((await q(u, `select id, version from short_notes where id=$1`, [n.id]))[0].version, 1);
  let sync = await rpc(u, 'notes_sync', { p_stream_ids: [s.streamId], p_known: {} });
  assert.ok(sync.changed.some((c) => c.id === n.id));
  await q(u, `insert into note_bookmarks(note_id) values ($1)`, [n.id]);
  await rpc(rev, 'admin_note_transition', { p_note_id: n.id, p_action: 'RETRACT', p_reason: 'outdated fact found' });
  assert.equal((await q(u, `select id from short_notes where id=$1`, [n.id])).length, 0);
  sync = await rpc(u, 'notes_sync', { p_stream_ids: [s.streamId], p_known: { [n.id]: 1 } });
  assert.deepEqual(sync.removed, [{ id: n.id, reason: 'RETRACTED', retracted_reason: 'outdated fact found' }]);
});

test('E2E: report → reviewer retires question → new attempts exclude it; report never alters content', async () => {
  const s = await buildStream({ sections: [{ key: 'a', count: 1, pool: 2 }], allowRepeat: true });
  const u = await createUser();
  const a = await rpc(u, 'create_exam_attempt', { p_stream_id: s.streamId, p_mode: 'MOCK', p_idempotency_key: key(), p_options: {} });
  const bad = a.questions[0].question_id;
  await rpc(u, 'submit_exam', { p_attempt_id: a.attempt_id });
  const rep = await one(u, `insert into reported_questions(question_id, attempt_id, category, comment) values ($1,$2,'WRONG_ANSWER','Key seems wrong') returning id`, [bad, a.attempt_id]);
  const st = await su(`select status from questions where id=$1`, [bad]);
  assert.equal(st.rows[0].status, 'APPROVED');
  await rejects(rpc(s.reviewer, 'admin_update_report', { p_report_id: rep.id, p_status: 'ACCEPTED', p_assigned_to: null, p_resolution_note: '' }), 'REASON_REQUIRED');
  await rpc(s.reviewer, 'admin_update_report', { p_report_id: rep.id, p_status: 'ACCEPTED', p_assigned_to: s.reviewer, p_resolution_note: 'Confirmed against source' });
  await rpc(s.reviewer, 'admin_retire_question', { p_question_id: bad, p_reason: 'Report accepted: wrong key' });
  for (let i = 0; i < 4; i++) {
    const u2 = await createUser();
    const b = await rpc(u2, 'create_exam_attempt', { p_stream_id: s.streamId, p_mode: 'MOCK', p_idempotency_key: key(), p_options: {} });
    assert.notEqual(b.questions[0].question_id, bad);
  }
  const mine = await one(u, `select status from reported_questions where id=$1`, [rep.id]);
  assert.equal(mine.status, 'ACCEPTED');
  // the historic attempt keeps its result and review payload
  const res = await rpc(u, 'get_attempt_result', { p_attempt_id: a.attempt_id });
  assert.equal(res.review[0].question_id, bad);
});

test('dashboard + pool health return real aggregates with timestamps', async () => {
  const s = await buildStream({ sections: [{ key: 'a', count: 2, pool: 5 }] });
  const ca = await createAdmin('CONTENT_ADMIN');
  const m = await rpc(ca, 'admin_dashboard_metrics', { p_from: null, p_to: null });
  assert.ok(m.refreshed_at && m.range.from && Number.isInteger(m.registered_students));
  assert.ok(m.verified_questions.some((v) => v.stream_id === s.streamId && v.count === 5));
  const h = await rpc(ca, 'admin_pool_health', { p_stream_id: s.streamId });
  assert.equal(h.sections[0].eligible_verified, 5);
  assert.equal(h.sections[0].required_per_paper, 2);
  assert.equal(h.sections[0].non_overlapping_papers_possible, 2);
  assert.equal(h.reuse_rate_30d, null);
  const student = await createUser();
  await rejects(rpc(student, 'admin_dashboard_metrics', { p_from: null, p_to: null }), 'FORBIDDEN');
});

test('data export contains only my data', async () => {
  const s = await buildStream({ sections: [{ key: 'a', count: 1, pool: 2 }] });
  const u = await createUser('Exporter'); const other = await createUser();
  await rpc(other, 'create_exam_attempt', { p_stream_id: s.streamId, p_mode: 'MOCK', p_idempotency_key: key(), p_options: {} });
  await rpc(u, 'create_exam_attempt', { p_stream_id: s.streamId, p_mode: 'MOCK', p_idempotency_key: key(), p_options: {} });
  const ex = await rpc(u, 'export_my_data');
  assert.equal(ex.profile.id, u);
  assert.equal(ex.attempts.length, 1);
  assert.ok(!JSON.stringify(ex).includes(other));
  assert.ok(!JSON.stringify(ex).includes('correct_option_id'));
});
