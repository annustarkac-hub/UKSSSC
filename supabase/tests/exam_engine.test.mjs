import { test, after } from 'node:test';
import assert from 'node:assert/strict';
import { pool, rpc, su, createUser, buildStream, key, expire, as, rejects, fixtureEdit } from './helpers.mjs';

after(() => pool.end());

const start = (uid, streamId, mode = 'MOCK', options = {}, k = key()) =>
  rpc(uid, 'create_exam_attempt', { p_stream_id: streamId, p_mode: mode, p_idempotency_key: k, p_options: options });

test('paper follows section counts and never contains answer keys', async () => {
  const s = await buildStream({ sections: [{ key: 'a', count: 3, pool: 5 }, { key: 'b', count: 2, pool: 4 }], extraUnapproved: 3 });
  const u = await createUser();
  const a = await start(u, s.streamId);
  assert.equal(a.ok, true);
  assert.equal(a.questions.length, 5);
  const bySec = Object.fromEntries(Object.entries(s.sections).map(([k, v]) => [v.id, k]));
  const counts = a.questions.reduce((m, q) => ((m[bySec[q.stream_section_id]] = (m[bySec[q.stream_section_id]] ?? 0) + 1), m), {});
  assert.deepEqual(counts, { a: 3, b: 2 });
  const raw = JSON.stringify(a);
  for (const q of s.questions) assert.ok(!raw.includes(`"correct_option_id":"${q.correct}"`));
  assert.ok(!/correct_option_id|explanation|answer_key/.test(raw.replace(/"practice_explanations":(true|false)/, '')),
    'payload must not expose key/explanation fields');
  // unapproved questions never selected
  const unapproved = new Set(s.questions.filter((q) => !q.approved).map((q) => q.id));
  assert.ok(a.questions.every((q) => !unapproved.has(q.question_id)));
  // positions are 1..n and options are a permutation of the original ids
  assert.deepEqual(a.questions.map((q) => q.position), [1, 2, 3, 4, 5]);
  for (const q of a.questions) {
    const orig = s.questions.find((x) => x.id === q.question_id).options;
    assert.deepEqual([...q.options.map((o) => o.id)].sort(), [...orig].sort());
  }
  assert.ok(a.server_now && a.expires_at && a.remaining_seconds > 590);
});

test('retired, rejected, unverified, overdue-review and stale-topic questions are excluded', async () => {
  const s = await buildStream({ sections: [{ key: 'a', count: 2, pool: 6 }] });
  const ids = s.questions.map((q) => q.id);
  await fixtureEdit(async (c) => {
    await c.query(`update questions set status='RETIRED', verification_state='REVOKED' where id=$1`, [ids[0]]);
    await c.query(`update questions set review_due_at = now() - interval '1 day' where id=$1`, [ids[1]]);
    await c.query(`update questions set valid_until = current_date - 1 where id=$1`, [ids[2]]);
    await c.query(`update questions set status='DRAFT', verification_state='UNVERIFIED', approved_by=null, approved_at=null where id=$1`, [ids[3]]);
  }, { skipTriggers: true });
  const seen = new Set();
  for (let i = 0; i < 6; i++) {
    const u = await createUser();
    const a = await start(u, s.streamId);
    assert.equal(a.ok, true);
    a.questions.forEach((q) => seen.add(q.question_id));
  }
  assert.deepEqual([...seen].sort(), [ids[4], ids[5]].sort());
});

test('insufficient verified pool returns explicit section-level error and logs failure', async () => {
  const s = await buildStream({ sections: [{ key: 'a', count: 5, pool: 3 }], extraUnapproved: 10 });
  const u = await createUser();
  const r = await start(u, s.streamId);
  assert.equal(r.ok, false);
  assert.equal(r.error.code, 'INSUFFICIENT_VERIFIED_POOL');
  assert.deepEqual(
    { required: r.error.details.sections[0].required, available: r.error.details.sections[0].available_verified },
    { required: 5, available: 3 });
  const f = await su(`select count(*)::int n from generation_failures where stream_id=$1`, [s.streamId]);
  assert.equal(f.rows[0].n, 1);
  const n = await su(`select count(*)::int n from exam_attempts where stream_id=$1`, [s.streamId]);
  assert.equal(n.rows[0].n, 0);
});

test('unseen questions preferred; repeats only when policy allows (and disclosed)', async () => {
  const strict = await buildStream({ sections: [{ key: 'a', count: 3, pool: 4 }] });
  const u = await createUser();
  const a1 = await start(u, strict.streamId);
  await rpc(u, 'submit_exam', { p_attempt_id: a1.attempt_id, p_idempotency_key: key() });
  const a2 = await start(u, strict.streamId);
  assert.equal(a2.ok, false);
  assert.equal(a2.error.code, 'INSUFFICIENT_VERIFIED_POOL');
  assert.equal(a2.error.details.sections[0].available_unseen, 1);

  const lax = await buildStream({ sections: [{ key: 'a', count: 3, pool: 4 }], allowRepeat: true });
  const b1 = await start(u, lax.streamId);
  assert.equal(b1.repeats_used, false);
  await rpc(u, 'submit_exam', { p_attempt_id: b1.attempt_id });
  const b2 = await start(u, lax.streamId);
  assert.equal(b2.ok, true);
  assert.equal(b2.repeats_used, true);
  const first = new Set(b1.questions.map((q) => q.question_id));
  const unseen = lax.questions.map((q) => q.id).filter((id) => !first.has(id));
  assert.ok(b2.questions.some((q) => q.question_id === unseen[0]), 'the only unseen question must be included');
});

test('idempotent creation; one active mock at a time', async () => {
  const s = await buildStream({ sections: [{ key: 'a', count: 2, pool: 10 }] });
  const u = await createUser();
  const k = key();
  const a = await start(u, s.streamId, 'MOCK', {}, k);
  const again = await start(u, s.streamId, 'MOCK', {}, k);
  assert.equal(again.attempt_id, a.attempt_id);
  assert.equal(again.replayed, true);
  assert.deepEqual(again.questions.map((q) => q.question_id), a.questions.map((q) => q.question_id));
  const other = await start(u, s.streamId);
  assert.equal(other.error.code, 'ACTIVE_ATTEMPT_EXISTS');
  assert.equal(other.error.details.attempt_id, a.attempt_id);
});

test('scoring: correct, wrong (fractional penalty), unanswered — exact numeric', async () => {
  const s = await buildStream({ sections: [{ key: 'a', count: 7, pool: 7 }], correct: '1', penalty: '0.25', unanswered: '0' });
  const u = await createUser();
  const a = await start(u, s.streamId);
  const qs = a.questions.map((q) => q.question_id);
  let seq = 1;
  for (const q of qs.slice(0, 3)) await rpc(u, 'save_answer', { p_attempt_id: a.attempt_id, p_question_id: q, p_selected_option_id: s.correctOf(q), p_marked_for_review: false, p_client_sequence: seq++ });
  for (const q of qs.slice(3, 6)) await rpc(u, 'save_answer', { p_attempt_id: a.attempt_id, p_question_id: q, p_selected_option_id: s.wrongOf(q), p_marked_for_review: q === qs[5], p_client_sequence: seq++ });
  // last question: marked for review without an answer -> unanswered
  await rpc(u, 'save_answer', { p_attempt_id: a.attempt_id, p_question_id: qs[6], p_selected_option_id: null, p_marked_for_review: true, p_client_sequence: seq++ });
  const r = await rpc(u, 'submit_exam', { p_attempt_id: a.attempt_id, p_idempotency_key: key() });
  assert.equal(r.status, 'SUBMITTED');
  assert.equal(r.correct_count, 3);
  assert.equal(r.wrong_count, 3);
  assert.equal(r.unanswered_count, 1);
  assert.equal(Number(r.score), 2.25);           // 3*1 - 3*0.25
  assert.equal(r.score, '2.2500');               // exact numeric string, not float
  assert.equal(Number(r.negative_marks), 0.75);
  assert.equal(Number(r.max_score), 7);
  assert.equal(r.review_available, true);
  assert.equal(r.review.length, 7);
});

test('per-section marks override and configured unanswered marks', async () => {
  const s = await buildStream({
    sections: [{ key: 'a', count: 1, pool: 1, marks: '2', penalty: '0.6667' }, { key: 'b', count: 2, pool: 2 }],
    correct: '1', penalty: '0.3333', unanswered: '0.1',
  });
  const u = await createUser();
  const a = await start(u, s.streamId);
  const secA = a.questions.find((q) => q.stream_section_id === s.sections.a.id).question_id;
  const secB = a.questions.filter((q) => q.stream_section_id === s.sections.b.id).map((q) => q.question_id);
  await rpc(u, 'save_answer', { p_attempt_id: a.attempt_id, p_question_id: secA, p_selected_option_id: s.wrongOf(secA), p_marked_for_review: false, p_client_sequence: 1 });
  await rpc(u, 'save_answer', { p_attempt_id: a.attempt_id, p_question_id: secB[0], p_selected_option_id: s.correctOf(secB[0]), p_marked_for_review: false, p_client_sequence: 2 });
  const r = await rpc(u, 'submit_exam', { p_attempt_id: a.attempt_id });
  // -0.6667 + 1 + 0.1 = 0.4333
  assert.equal(r.score, '0.4333');
  const secs = Object.fromEntries(r.sections.map((x) => [x.key, x]));
  assert.equal(Number(secs.a.score), -0.6667);
  assert.equal(Number(secs.b.score), 1.1);
});

test('duplicate submit does not change the score', async () => {
  const s = await buildStream({ sections: [{ key: 'a', count: 2, pool: 2 }] });
  const u = await createUser();
  const a = await start(u, s.streamId);
  const q = a.questions[0].question_id;
  await rpc(u, 'save_answer', { p_attempt_id: a.attempt_id, p_question_id: q, p_selected_option_id: s.correctOf(q), p_marked_for_review: false, p_client_sequence: 1 });
  const [r1, r2] = await Promise.all([
    rpc(u, 'submit_exam', { p_attempt_id: a.attempt_id, p_idempotency_key: 'submit-1-aaaa' }),
    rpc(u, 'submit_exam', { p_attempt_id: a.attempt_id, p_idempotency_key: 'submit-2-bbbb' }),
  ]);
  assert.equal(r1.score, r2.score);
  assert.ok(r1.replayed || r2.replayed, 'one of the concurrent submits is a replay');
  // tamper attempt: change a response after submit is rejected
  const late = await rpc(u, 'save_answer', { p_attempt_id: a.attempt_id, p_question_id: a.questions[1].question_id, p_selected_option_id: s.correctOf(a.questions[1].question_id), p_marked_for_review: false, p_client_sequence: 9 });
  assert.equal(late.error.code, 'ATTEMPT_NOT_ACTIVE');
  const r3 = await rpc(u, 'submit_exam', { p_attempt_id: a.attempt_id });
  assert.equal(r3.score, r1.score);
  assert.equal(r3.correct_count, 1);
});

test('server expiry: saves rejected after expiry and attempt auto-finalized', async () => {
  const s = await buildStream({ sections: [{ key: 'a', count: 2, pool: 2 }] });
  const u = await createUser();
  const a = await start(u, s.streamId);
  const q = a.questions[0].question_id;
  await rpc(u, 'save_answer', { p_attempt_id: a.attempt_id, p_question_id: q, p_selected_option_id: s.correctOf(q), p_marked_for_review: false, p_client_sequence: 1 });
  await expire(a.attempt_id);
  const late = await rpc(u, 'save_answer', { p_attempt_id: a.attempt_id, p_question_id: a.questions[1].question_id, p_selected_option_id: s.correctOf(a.questions[1].question_id), p_marked_for_review: false, p_client_sequence: 2 });
  assert.equal(late.ok, false);
  assert.equal(late.error.code, 'ATTEMPT_EXPIRED');
  const st = await su(`select status, finalized_reason, correct_count from exam_attempts where id=$1`, [a.attempt_id]);
  assert.deepEqual(st.rows[0], { status: 'EXPIRED', finalized_reason: 'TIME_EXPIRED', correct_count: 1 });
  // after expiry a new mock can be started
  const b = await start(u, s.streamId);
  assert.equal(b.ok, false); // pool exhausted (2 questions, no repeats) -> explicit error, not silent reuse
  assert.equal(b.error.code, 'INSUFFICIENT_VERIFIED_POOL');
});

test('client cannot set or extend timing; get_attempt reports server remaining time', async () => {
  const s = await buildStream({ sections: [{ key: 'a', count: 1, pool: 1 }], duration: 120 });
  const u = await createUser();
  const a = await start(u, s.streamId, 'MOCK', { duration_seconds: 99999 });
  assert.equal(a.duration_seconds, 120);
  await rejects(as(u, (c) => c.query(`update exam_attempts set server_expires_at = now() + interval '1 day' where id=$1`, [a.attempt_id])), /permission denied/);
  const g = await rpc(u, 'get_attempt', { p_attempt_id: a.attempt_id });
  assert.ok(g.remaining_seconds <= 120 && g.remaining_seconds >= 100);
});

test('validation: foreign question/option rejected; out-of-order saves ignored', async () => {
  const s = await buildStream({ sections: [{ key: 'a', count: 2, pool: 3 }] });
  const u = await createUser();
  const a = await start(u, s.streamId);
  const [q1, q2] = a.questions.map((q) => q.question_id);
  const foreignQ = s.questions.map((q) => q.id).find((id) => id !== q1 && id !== q2);
  let r = await rpc(u, 'save_answer', { p_attempt_id: a.attempt_id, p_question_id: foreignQ, p_selected_option_id: s.correctOf(foreignQ), p_marked_for_review: false, p_client_sequence: 1 });
  assert.equal(r.error.code, 'QUESTION_NOT_IN_ATTEMPT');
  r = await rpc(u, 'save_answer', { p_attempt_id: a.attempt_id, p_question_id: q1, p_selected_option_id: s.correctOf(q2), p_marked_for_review: false, p_client_sequence: 1 });
  assert.equal(r.error.code, 'OPTION_NOT_IN_QUESTION');
  r = await rpc(u, 'save_answer', { p_attempt_id: a.attempt_id, p_question_id: q1, p_selected_option_id: s.correctOf(q1), p_marked_for_review: true, p_client_sequence: 5 });
  assert.equal(r.applied, true);
  r = await rpc(u, 'save_answer', { p_attempt_id: a.attempt_id, p_question_id: q1, p_selected_option_id: s.wrongOf(q1), p_marked_for_review: false, p_client_sequence: 3 });
  assert.equal(r.applied, false);
  assert.equal(r.response.selected_option_id, s.correctOf(q1));
  // palette state survives reload
  await rpc(u, 'record_visit', { p_attempt_id: a.attempt_id, p_question_id: q2 });
  const g = await rpc(u, 'get_attempt', { p_attempt_id: a.attempt_id });
  const st = Object.fromEntries(g.questions.map((q) => [q.question_id, q.response]));
  assert.equal(st[q1].marked_for_review, true);
  assert.equal(st[q1].selected_option_id, s.correctOf(q1));
  assert.equal(st[q2].visited, true);
  assert.equal(st[q2].selected_option_id, null);
});

test('revised answer key does not mutate finalized results; new attempts use new key', async () => {
  const s = await buildStream({ sections: [{ key: 'a', count: 1, pool: 1 }], allowRepeat: true });
  const u = await createUser();
  const a = await start(u, s.streamId);
  const q = a.questions[0].question_id;
  await rpc(u, 'save_answer', { p_attempt_id: a.attempt_id, p_question_id: q, p_selected_option_id: s.correctOf(q), p_marked_for_review: false, p_client_sequence: 1 });
  const r1 = await rpc(u, 'submit_exam', { p_attempt_id: a.attempt_id });
  assert.equal(r1.correct_count, 1);
  // official key revised to option B
  const rev = await rpc(s.reviewer, 'admin_set_answer_key', { p_question_id: q, p_correct_option_id: s.wrongOf(q), p_key_status: 'REVISED_FINAL', p_key_source_id: s.sourceId, p_reason: 'Revised official key (test)' });
  assert.equal(rev.answer_version, 2);
  const again = await rpc(u, 'get_attempt_result', { p_attempt_id: a.attempt_id });
  assert.equal(again.correct_count, 1);
  assert.equal(again.score, r1.score);
  assert.equal(again.review[0].answer_key_version, 1);
  const b = await start(u, s.streamId);
  await rpc(u, 'save_answer', { p_attempt_id: b.attempt_id, p_question_id: q, p_selected_option_id: s.correctOf(q), p_marked_for_review: false, p_client_sequence: 1 });
  const r2 = await rpc(u, 'submit_exam', { p_attempt_id: b.attempt_id });
  assert.equal(r2.wrong_count, 1);
  assert.equal(r2.review[0].answer_key_version, 2);
});

test('question edits after attempt do not change the frozen snapshot', async () => {
  const s = await buildStream({ sections: [{ key: 'a', count: 1, pool: 1 }] });
  const u = await createUser();
  const a = await start(u, s.streamId);
  const q = a.questions[0];
  const c = await pool.connect();
  try {
    await c.query('begin'); await c.query(`select set_config('app.workflow','on',true)`);
    await c.query(`update questions set status='DRAFT', verification_state='UNVERIFIED', approved_by=null, approved_at=null where id=$1`, [q.question_id]);
    await c.query(`update questions set question_text='{"en":"EDITED"}' where id=$1`, [q.question_id]);
    await c.query('commit');
  } finally { c.release(); }
  const g = await rpc(u, 'get_attempt', { p_attempt_id: a.attempt_id });
  assert.deepEqual(g.questions[0].text, q.text);
});

test('review release mode ADMIN_RELEASE hides answers until released', async () => {
  const s = await buildStream({ sections: [{ key: 'a', count: 1, pool: 1 }], reviewRelease: 'ADMIN_RELEASE' });
  const u = await createUser();
  const a = await start(u, s.streamId);
  const r = await rpc(u, 'submit_exam', { p_attempt_id: a.attempt_id });
  assert.equal(r.review_available, false);
  assert.equal(r.review, null);
  await rpc(s.reviewer, 'admin_release_review', { p_stream_id: s.streamId, p_reason: 'Final key published (test)' });
  const r2 = await rpc(u, 'get_attempt_result', { p_attempt_id: a.attempt_id });
  assert.equal(r2.review_available, true);
  assert.equal(r2.review.length, 1);
});

test('result not available before finalization', async () => {
  const s = await buildStream({ sections: [{ key: 'a', count: 1, pool: 1 }] });
  const u = await createUser();
  const a = await start(u, s.streamId);
  const r = await rpc(u, 'get_attempt_result', { p_attempt_id: a.attempt_id });
  assert.equal(r.error.code, 'ATTEMPT_NOT_FINALIZED');
});

test('practice mode: filters, instant feedback locks the answer, no key in mock', async () => {
  const s = await buildStream({ sections: [{ key: 'a', count: 1, pool: 3 }, { key: 'b', count: 1, pool: 3 }], allowRepeat: true });
  const u = await createUser();
  const p = await start(u, s.streamId, 'PRACTICE', { stream_section_id: s.sections.b.id, question_count: 10 });
  assert.equal(p.ok, true);
  assert.equal(p.questions.length, 3);
  assert.equal(p.notice.code, 'PRACTICE_POOL_SMALL');
  assert.ok(p.questions.every((q) => q.stream_section_id === s.sections.b.id));
  assert.equal(p.expires_at, null);
  const q = p.questions[0].question_id;
  let r = await rpc(u, 'check_practice_answer', { p_attempt_id: p.attempt_id, p_question_id: q });
  assert.equal(r.error.code, 'NO_ANSWER_SAVED');
  await rpc(u, 'save_answer', { p_attempt_id: p.attempt_id, p_question_id: q, p_selected_option_id: s.wrongOf(q), p_marked_for_review: false, p_client_sequence: 1 });
  r = await rpc(u, 'check_practice_answer', { p_attempt_id: p.attempt_id, p_question_id: q });
  assert.equal(r.is_correct, false);
  assert.equal(r.correct_option_id, s.correctOf(q));
  r = await rpc(u, 'save_answer', { p_attempt_id: p.attempt_id, p_question_id: q, p_selected_option_id: s.correctOf(q), p_marked_for_review: false, p_client_sequence: 2 });
  assert.equal(r.error.code, 'ANSWER_LOCKED');
  // a concurrent mock is allowed alongside practice; mock never reveals keys
  const m = await start(u, s.streamId, 'MOCK');
  assert.equal(m.ok, true);
  const mq = m.questions[0].question_id;
  await rpc(u, 'save_answer', { p_attempt_id: m.attempt_id, p_question_id: mq, p_selected_option_id: s.correctOf(mq), p_marked_for_review: false, p_client_sequence: 1 });
  r = await rpc(u, 'check_practice_answer', { p_attempt_id: m.attempt_id, p_question_id: mq });
  assert.equal(r.error.code, 'NOT_PRACTICE_MODE');
});

test('integrity events: warnings, then policy auto-submit; events are immutable', async () => {
  const s = await buildStream({ sections: [{ key: 'a', count: 1, pool: 1 }], autoSubmitAfter: 3 });
  const u = await createUser();
  const a = await start(u, s.streamId);
  const ev = (t) => rpc(u, 'log_integrity_event', { p_attempt_id: a.attempt_id, p_event_type: t, p_client_timestamp: new Date().toISOString(), p_app_version: '1.0.0', p_metadata: { k: 1 } });
  let r = await ev('APP_PAUSED');
  assert.deepEqual([r.focus_loss_count, r.auto_submitted], [1, false]);
  r = await ev('APP_RESUMED');
  assert.equal(r.focus_loss_count, 1);
  await ev('MULTI_WINDOW');
  r = await ev('APP_PAUSED');
  assert.deepEqual([r.focus_loss_count, r.auto_submitted], [3, true]);
  const st = await su(`select status, finalized_reason from exam_attempts where id=$1`, [a.attempt_id]);
  assert.deepEqual(st.rows[0], { status: 'SUBMITTED', finalized_reason: 'INTEGRITY_POLICY' });
  await rejects(as(u, (c) => c.query(`delete from integrity_events where attempt_id=$1`, [a.attempt_id])), /permission denied/);
  r = await rpc(u, 'log_integrity_event', { p_attempt_id: a.attempt_id, p_event_type: 'NOT_A_TYPE' });
  assert.equal(r.ok, false);
});

test('unpublished stream / unapproved pattern cannot start attempts', async () => {
  const s = await buildStream({ sections: [{ key: 'a', count: 1, pool: 1 }] });
  const u = await createUser();
  const c = await pool.connect();
  try {
    await c.query('begin'); await c.query(`select set_config('app.workflow','on',true)`);
    await c.query(`update exam_streams set status='REVIEW' where id=$1`, [s.streamId]);
    await c.query('commit');
  } finally { c.release(); }
  const r = await start(u, s.streamId);
  assert.equal(r.error.code, 'STREAM_NOT_AVAILABLE');
});

test('suspended student cannot start or continue', async () => {
  const s = await buildStream({ sections: [{ key: 'a', count: 1, pool: 2 }] });
  const u = await createUser();
  const a = await start(u, s.streamId);
  await su(`update profiles set suspended_at = now() where id=$1`, [u]);
  await rejects(start(u, s.streamId), 'ACCOUNT_SUSPENDED');
  await rejects(rpc(u, 'get_attempt', { p_attempt_id: a.attempt_id }), 'ACCOUNT_SUSPENDED');
});

test('another student cannot read or act on my attempt', async () => {
  const s = await buildStream({ sections: [{ key: 'a', count: 1, pool: 2 }] });
  const u1 = await createUser(); const u2 = await createUser();
  const a = await start(u1, s.streamId);
  await rejects(rpc(u2, 'get_attempt', { p_attempt_id: a.attempt_id }), 'NOT_FOUND');
  await rejects(rpc(u2, 'save_answer', { p_attempt_id: a.attempt_id, p_question_id: a.questions[0].question_id, p_selected_option_id: null, p_marked_for_review: false, p_client_sequence: 1 }), 'NOT_FOUND');
  await rejects(rpc(u2, 'submit_exam', { p_attempt_id: a.attempt_id }), 'NOT_FOUND');
});

test('rate limit on attempt creation', async () => {
  const s = await buildStream({ sections: [{ key: 'a', count: 1, pool: 30 }] });
  const u = await createUser();
  await su(`update app_settings set value='3' where key='max_attempts_per_hour'`);
  try {
    for (let i = 0; i < 3; i++) assert.equal((await start(u, s.streamId, 'PRACTICE', { question_count: 1 })).ok, true);
    const r = await start(u, s.streamId, 'PRACTICE', { question_count: 1 });
    assert.equal(r.error.code, 'RATE_LIMITED');
  } finally {
    await su(`update app_settings set value='20' where key='max_attempts_per_hour'`);
  }
});

test('performance analytics derive from finalized attempts only', async () => {
  const s = await buildStream({ sections: [{ key: 'a', count: 2, pool: 6 }] });
  const u = await createUser();
  let perf = await rpc(u, 'my_performance', { p_stream_id: s.streamId });
  assert.equal(perf.mock.attempts, 0);
  assert.equal(perf.mock.accuracy, null);
  const a = await start(u, s.streamId);
  const [q1, q2] = a.questions.map((q) => q.question_id);
  await rpc(u, 'save_answer', { p_attempt_id: a.attempt_id, p_question_id: q1, p_selected_option_id: s.correctOf(q1), p_marked_for_review: false, p_client_sequence: 1 });
  await rpc(u, 'save_answer', { p_attempt_id: a.attempt_id, p_question_id: q2, p_selected_option_id: s.wrongOf(q2), p_marked_for_review: false, p_client_sequence: 2 });
  perf = await rpc(u, 'my_performance', { p_stream_id: s.streamId });
  assert.equal(perf.mock.attempts, 0, 'in-progress attempts are not counted');
  await rpc(u, 'submit_exam', { p_attempt_id: a.attempt_id });
  const p = await start(u, s.streamId, 'PRACTICE', { question_count: 1 });
  await rpc(u, 'submit_exam', { p_attempt_id: p.attempt_id });
  perf = await rpc(u, 'my_performance', { p_stream_id: s.streamId });
  assert.equal(perf.mock.attempts, 1);
  assert.equal(perf.mock.accuracy, '0.5000');
  assert.equal(perf.mock.negative_marks, '0.2500');
  assert.equal(perf.mock.trend.length, 1);
  assert.equal(perf.mock.topics[0].low_sample, true);
  assert.equal(perf.practice.attempts, 1);
  assert.equal(perf.practice.unanswered, 1);
});
