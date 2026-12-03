import { test, after, before } from 'node:test';
import assert from 'node:assert/strict';
import { pool, rpc, su, createUser, buildStream, key, rejects, as } from './helpers.mjs';

after(() => pool.end());

let aiUser;
before(async () => {
  aiUser = await createUser('AI system');
  await su(`update app_settings set value = to_jsonb($1::text) where key = 'ai_system_user_id'`, [aiUser]);
});

const item = (topicId, n, over = {}) => ({
  topic_id: topicId,
  question_hi: `[TEST] प्रश्न ${n}`, question_en: `[TEST] Question ${n} ${Math.random()}`,
  options: [0, 1, 2, 3].map((i) => ({ hi: `विकल्प ${i}`, en: `Option ${i}` })),
  correct_index: 2, explanation_hi: 'व्याख्या', explanation_en: 'Explanation', difficulty: 3,
  generator: 'gen-model', verifier: 'ver-model', verifier_confidence: 0.95, verifier_reason: 'agrees', ...over,
});

const ingest = (streamId, items) =>
  su(`select public.system_ingest_ai_questions($1, $2, null) r`, [streamId, JSON.stringify(items)]).then((r) => r.rows[0].r);

test('system_* AI functions are service-role only', async () => {
  const s = await buildStream({ sections: [{ key: 'a', count: 1, pool: 1 }] });
  const sa = await createUser();
  await su(`insert into user_roles(user_id, role) values ($1, 'SUPER_ADMIN')`, [sa]);
  await rejects(as(sa, (c) => c.query(`select public.system_ingest_ai_questions($1, '[]', null)`, [s.streamId])), /permission denied|FORBIDDEN/);
  await rejects(as(sa, (c) => c.query(`select public.system_create_ai_stream('{}')`)), /permission denied|FORBIDDEN/);
  await rejects(as(sa, (c) => c.query(`select * from public.system_ai_topic_needs(null, 5)`)), /permission denied|FORBIDDEN/);
});

test('ingest publishes verified AI questions, labelled, with answer key; rejects bad/duplicate items', async () => {
  const s = await buildStream({ sections: [{ key: 'a', count: 2, pool: 0 }] });
  const topic = s.sections.a.topicId;
  const good = [item(topic, 1), item(topic, 2)];
  const r = await ingest(s.streamId, [...good, { ...good[0] }, item(topic, 3, { options: [{ hi: 'x', en: 'x' }] }), item(topic, 4, { correct_index: 7 })]);
  assert.deepEqual([r.inserted, r.duplicates, r.invalid], [2, 1, 2]);
  const rows = (await su(`select q.content_type, q.status, q.verification_state, src.source_type, k.key_status,
                          (q.options->2->>'id')::uuid = k.correct_option_id as key_ok
                          from questions q join sources src on src.id=q.source_id
                          join question_answer_keys k on k.question_id=q.id where q.stream_id=$1`, [s.streamId])).rows;
  assert.equal(rows.length, 2);
  for (const x of rows) assert.deepEqual(x, { content_type: 'AI_PRACTICE', status: 'APPROVED', verification_state: 'VERIFIED', source_type: 'AI_GENERATED', key_status: 'FINAL', key_ok: true });
  // served to students in a mock, with the AI label available in the payload
  const u = await createUser();
  const a = await rpc(u, 'create_exam_attempt', { p_stream_id: s.streamId, p_mode: 'MOCK', p_idempotency_key: key(), p_options: {} });
  assert.equal(a.ok, true);
  assert.ok(a.questions.every((q) => q.content_type === 'AI_PRACTICE'));
  assert.ok(!JSON.stringify(a).includes('correct_option_id'));
});

test('topic needs lists leaf ACTIVE topics of published streams, fewest questions first', async () => {
  const s = await buildStream({ sections: [{ key: 'a', count: 1, pool: 3 }, { key: 'b', count: 1, pool: 0 }] });
  const needs = (await su(`select * from public.system_ai_topic_needs($1, 10)`, [s.streamId])).rows;
  assert.equal(needs[0].topic_id, s.sections.b.topicId);
  assert.equal(Number(needs[0].eligible), 0);
  assert.equal(Number(needs[1].eligible), 3);
  assert.equal(needs[1].recent_stems.length, 3);
});

const streamPayload = (slug, over = {}) => ({
  slug, name: 'Test notification stream', recruitment_name: 'Test recruitment', post_name: 'Test post',
  notification_number: 'TEST/1/2026', notification_date: '2026-12-01',
  source: { title: 'Test advt', url: 'https://example.invalid/advt.pdf', sha256: 'a'.repeat(64) },
  pattern: {
    duration_minutes: 120, total_questions: 3, total_marks: 3, correct_marks: 1, wrong_penalty: 0.25,
    evidence: 'p.4 "120 मिनट"',
    sections: [
      { name_hi: 'हिन्दी', name_en: 'Hindi', question_count: 2, topics: [{ name_hi: 'व्याकरण', name_en: 'Grammar' }] },
      { name_hi: 'गणित', name_en: 'Maths', question_count: 1, topics: [{ name_hi: 'अंकगणित', name_en: 'Arithmetic' }] },
    ],
    ...over,
  },
});

test('AI stream import publishes only a complete, consistent pattern; idempotent by slug', async () => {
  const slug = `ai-${Date.now()}`;
  const r = (await su(`select public.system_create_ai_stream($1) r`, [JSON.stringify(streamPayload(slug))])).rows[0].r;
  assert.equal(r.status, 'PUBLISHED');
  assert.deepEqual(r.pattern_problems, []);
  const again = (await su(`select public.system_create_ai_stream($1) r`, [JSON.stringify(streamPayload(slug))])).rows[0].r;
  assert.equal(again.existing, true);
  assert.equal(again.stream_id, r.stream_id);
  // negative marking not found in the PDF -> stays DRAFT, nothing guessed
  const r2 = (await su(`select public.system_create_ai_stream($1) r`, [JSON.stringify(streamPayload(`${slug}-x`, { wrong_penalty: null }))])).rows[0].r;
  assert.equal(r2.status, 'DRAFT');
  assert.ok(r2.pattern_problems.some((p) => p.code === 'WRONG_PENALTY_NOT_SPECIFIED'));
  // section counts that do not add up -> DRAFT
  const r3 = (await su(`select public.system_create_ai_stream($1) r`, [JSON.stringify(streamPayload(`${slug}-y`, { total_questions: 10 }))])).rows[0].r;
  assert.equal(r3.status, 'DRAFT');
});

test('AI question reported by 3 distinct students is retired automatically', async () => {
  const s = await buildStream({ sections: [{ key: 'a', count: 1, pool: 0 }], allowRepeat: true });
  await ingest(s.streamId, [item(s.sections.a.topicId, 9)]);
  const qid = (await su(`select id from questions where stream_id=$1`, [s.streamId])).rows[0].id;
  const report = async () => {
    const u = await createUser();
    const a = await rpc(u, 'create_exam_attempt', { p_stream_id: s.streamId, p_mode: 'MOCK', p_idempotency_key: key(), p_options: {} });
    await as(u, (c) => c.query(`insert into reported_questions(question_id, attempt_id, category) values ($1,$2,'WRONG_ANSWER')`, [qid, a.attempt_id]));
  };
  await report(); await report();
  assert.equal((await su(`select status from questions where id=$1`, [qid])).rows[0].status, 'APPROVED');
  await report();
  assert.equal((await su(`select status from questions where id=$1`, [qid])).rows[0].status, 'RETIRED');
  const st = (await su(`select distinct status from reported_questions where question_id=$1`, [qid])).rows.map((x) => x.status);
  assert.deepEqual(st, ['ACCEPTED']);
});
