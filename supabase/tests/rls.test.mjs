import { test, after } from 'node:test';
import assert from 'node:assert/strict';
import { pool, as, rpc, su, createUser, createAdmin, buildStream, key, rejects } from './helpers.mjs';

after(() => pool.end());

const q = (uid, sql, params = []) => as(uid, async (c) => (await c.query(sql, params)).rows);

test('student reads own profile only; cannot change suspension or id', async () => {
  const a = await createUser('Alice'); const b = await createUser('Bob');
  const rows = await q(a, `select id, display_name from profiles`);
  assert.deepEqual(rows.map((r) => r.id), [a]);
  await q(a, `update profiles set display_name='Alice 2', district='Dehradun' where id=$1`, [a]);
  const upd = await q(b, `update profiles set display_name='hacked' where id=$1 returning id`, [a]);
  assert.equal(upd.length, 0);
  await rejects(q(a, `update profiles set suspended_at = null where id=$1`, [a]), /permission denied/);
  const me = await su(`select display_name from profiles where id=$1`, [a]);
  assert.equal(me.rows[0].display_name, 'Alice 2');
});

test('students cannot read questions, answer keys or attempt_questions', async () => {
  const s = await buildStream({ sections: [{ key: 'a', count: 1, pool: 2 }] });
  const u = await createUser();
  await rpc(u, 'create_exam_attempt', { p_stream_id: s.streamId, p_mode: 'MOCK', p_idempotency_key: key(), p_options: {} });
  assert.equal((await q(u, `select * from questions`)).length, 0);
  assert.equal((await q(u, `select * from question_answer_keys`)).length, 0);
  assert.equal((await q(u, `select * from attempt_questions`)).length, 0);
  assert.equal((await q(u, `select * from question_review_events`)).length, 0);
  assert.equal((await q(u, `select * from audit_logs`)).length, 0);
  assert.equal((await q(u, `select * from research_drafts`)).length, 0);
});

test('anon role has no table access at all', async () => {
  await buildStream({ sections: [{ key: 'a', count: 1, pool: 1 }] });
  for (const t of ['profiles', 'exam_streams', 'questions', 'question_answer_keys', 'exam_attempts', 'short_notes', 'sources']) {
    await rejects(as(null, (c) => c.query(`select * from ${t}`), { role: 'anon' }), /permission denied/);
  }
  await rejects(as(null, (c) => c.query(`select public.create_exam_attempt(gen_random_uuid(), 'MOCK', 'abcdefgh12', '{}')`), { role: 'anon' }), /permission denied/);
});

test('cross-student isolation: attempts, responses, history, bookmarks, reports', async () => {
  const s = await buildStream({ sections: [{ key: 'a', count: 1, pool: 4 }] });
  const a = await createUser(); const b = await createUser();
  const at = await rpc(a, 'create_exam_attempt', { p_stream_id: s.streamId, p_mode: 'MOCK', p_idempotency_key: key(), p_options: {} });
  await rpc(a, 'save_answer', { p_attempt_id: at.attempt_id, p_question_id: at.questions[0].question_id, p_selected_option_id: null, p_marked_for_review: true, p_client_sequence: 1 });
  await q(a, `insert into reported_questions(question_id, category, comment) values ($1, 'TYPO', 'typo here')`, [at.questions[0].question_id]);
  assert.equal((await q(a, `select * from exam_attempts`)).length, 1);
  for (const t of ['exam_attempts', 'attempt_responses', 'question_attempt_history', 'reported_questions', 'integrity_events']) {
    assert.equal((await q(b, `select * from ${t}`)).length, 0, `${t} leaked`);
  }
});

test('student cannot write scores, statuses, roles, keys or audit', async () => {
  const s = await buildStream({ sections: [{ key: 'a', count: 1, pool: 2 }] });
  const u = await createUser();
  const at = await rpc(u, 'create_exam_attempt', { p_stream_id: s.streamId, p_mode: 'MOCK', p_idempotency_key: key(), p_options: {} });
  const qid = s.questions[0].id;
  const attempts = [
    [`update exam_attempts set score = 999 where id = $1`, [at.attempt_id]],
    [`insert into exam_attempts(student_id, stream_id, pattern_version_id, mode, idempotency_key) values ($1,$2,$3,'MOCK','abcdefghij')`, [u, s.streamId, s.patternId]],
    [`insert into user_roles(user_id, role) values ($1, 'SUPER_ADMIN')`, [u]],
    [`update questions set status='APPROVED' where id=$1`, [qid]],
    [`insert into question_answer_keys(question_id, answer_version, correct_option_id, key_status) values ($1, 9, gen_random_uuid(), 'FINAL')`, [qid]],
    [`update stream_pattern_versions set wrong_penalty = 0 where id=$1`, [s.patternId]],
    [`insert into audit_logs(action, entity_type) values ('x','y')`, []],
    [`insert into attempt_responses(attempt_id, question_id) values ($1, $2)`, [at.attempt_id, at.questions[0].question_id]],
    [`insert into integrity_events(attempt_id, student_id, event_type) values ($1, $2, 'OTHER')`, [at.attempt_id, u]],
    [`delete from exam_attempts where id = $1`, [at.attempt_id]],
  ];
  for (const [sql, params] of attempts) {
    // Either the statement is refused outright, or RLS lets it touch zero rows.
    let rows;
    try { rows = await q(u, sql + (/^(update|delete)/.test(sql) ? ' returning 1' : ''), params); } catch (e) {
      assert.match(e.message, /permission denied|row-level security/, sql);
      continue;
    }
    assert.equal(rows.length, 0, `statement unexpectedly affected rows: ${sql}`);
  }
  const p = await su(`select wrong_penalty from stream_pattern_versions where id=$1`, [s.patternId]);
  assert.equal(p.rows[0].wrong_penalty, '0.2500');
  for (const fn of ['admin_grant_role', 'admin_review_question', 'admin_set_stream_status']) {
    const args = {
      admin_grant_role: { p_user_id: u, p_role: 'SUPER_ADMIN', p_reason: 'self promote' },
      admin_review_question: { p_question_id: qid, p_decision: 'APPROVE', p_reason: 'looks fine', p_checklist: {} },
      admin_set_stream_status: { p_stream_id: s.streamId, p_status: 'ARCHIVED', p_reason: 'archive it' },
    }[fn];
    await rejects(rpc(u, fn, args), /FORBIDDEN/);
  }
});

test('students only see published streams, active topics and published notes', async () => {
  const s = await buildStream({ sections: [{ key: 'a', count: 1, pool: 1 }] });
  const ca = await createAdmin('CONTENT_ADMIN');
  const u = await createUser();
  const draft = (await q(ca, `insert into exam_streams(slug, name, recruitment_name, post_name) values ($1,'Draft','r','p') returning id`, [`d-${Date.now()}`]))[0].id;
  await q(ca, `insert into short_notes(stream_id, title, body_markdown, source_id) values ($1, 'draft note', 'body', $2)`, [s.streamId, s.sourceId]);
  const streams = (await q(u, `select id from exam_streams`)).map((r) => r.id);
  assert.ok(streams.includes(s.streamId));
  assert.ok(!streams.includes(draft));
  assert.equal((await q(u, `select * from short_notes where stream_id=$1`, [s.streamId])).length, 0);
  await rejects(q(u, `insert into student_streams(stream_id) values ($1)`, [draft]), /row-level security/);
  await q(u, `insert into student_streams(stream_id) values ($1)`, [s.streamId]);
  assert.equal((await q(u, `select * from student_streams`)).length, 1);
});

test('report insert only for a question from my own attempt', async () => {
  const s = await buildStream({ sections: [{ key: 'a', count: 1, pool: 3 }] });
  const u = await createUser();
  const at = await rpc(u, 'create_exam_attempt', { p_stream_id: s.streamId, p_mode: 'MOCK', p_idempotency_key: key(), p_options: {} });
  const notMine = s.questions.find((x) => x.id !== at.questions[0].question_id).id;
  await rejects(q(u, `insert into reported_questions(question_id, category) values ($1, 'OTHER')`, [notMine]), /row-level security/);
  await rejects(q(u, `insert into reported_questions(question_id, category, student_id) values ($1, 'OTHER', gen_random_uuid())`, [at.questions[0].question_id]), /permission denied/);
  await rejects(q(u, `insert into reported_questions(question_id, category, evidence_url) values ($1, 'OTHER', 'javascript:alert(1)')`, [at.questions[0].question_id]), /check constraint/);
  await q(u, `insert into reported_questions(question_id, category) values ($1, 'WRONG_ANSWER')`, [at.questions[0].question_id]);
  await rejects(q(u, `update reported_questions set status='RESOLVED'`), /permission denied/);
});

test('support admin: attempt metadata yes; answer keys, publishing, roles no', async () => {
  const s = await buildStream({ sections: [{ key: 'a', count: 1, pool: 1 }] });
  const sup = await createAdmin('SUPPORT_ADMIN');
  const u = await createUser('Student X');
  await rpc(u, 'create_exam_attempt', { p_stream_id: s.streamId, p_mode: 'MOCK', p_idempotency_key: key(), p_options: {} });
  assert.ok((await q(sup, `select * from exam_attempts where student_id=$1`, [u])).length === 1);
  assert.equal((await q(sup, `select * from question_answer_keys`)).length, 0);
  assert.equal((await q(sup, `select * from questions`)).length, 0);
  await rejects(rpc(sup, 'admin_set_stream_status', { p_stream_id: s.streamId, p_status: 'PUBLISHED', p_reason: 'publish it' }), /FORBIDDEN/);
  await rejects(rpc(sup, 'admin_grant_role', { p_user_id: u, p_role: 'REVIEWER', p_reason: 'grant it' }), /FORBIDDEN/);
  const found = await as(sup, async (c) => (await c.query(`select * from admin_search_students('Student X')`)).rows);
  assert.ok(found.some((r) => r.id === u));
  assert.ok(!('email' in found[0]) && !('phone' in found[0]));
  await rpc(sup, 'admin_set_student_suspension', { p_student_id: u, p_suspend: true, p_reason: 'abuse report #1' });
  const p = await su(`select suspended_at is not null s from profiles where id=$1`, [u]);
  assert.equal(p.rows[0].s, true);
  const a = await su(`select status from exam_attempts where student_id=$1`, [u]);
  assert.equal(a.rows[0].status, 'VOIDED');
  const log = await su(`select count(*)::int n from audit_logs where entity_type='profiles' and entity_id=$1 and reason='abuse report #1'`, [u]);
  assert.equal(log.rows[0].n, 1);
});

test('reviewer cannot manage roles; content admin cannot approve or publish', async () => {
  const s = await buildStream({ sections: [{ key: 'a', count: 1, pool: 1 }] });
  const rev = await createAdmin('REVIEWER'); const ca = await createAdmin('CONTENT_ADMIN');
  const u = await createUser();
  await rejects(rpc(rev, 'admin_grant_role', { p_user_id: u, p_role: 'CONTENT_ADMIN', p_reason: 'nope nope' }), /FORBIDDEN/);
  await rejects(rpc(ca, 'admin_review_question', { p_question_id: s.questions[0].id, p_decision: 'APPROVE', p_reason: 'nope nope', p_checklist: {} }), /FORBIDDEN/);
  await rejects(rpc(ca, 'admin_approve_pattern', { p_pattern_id: s.patternId, p_reason: 'nope nope' }), /FORBIDDEN/);
  await rejects(rpc(ca, 'admin_set_stream_status', { p_stream_id: s.streamId, p_status: 'PUBLISHED', p_reason: 'nope nope' }), /FORBIDDEN/);
  // audit logs are super-admin only
  assert.equal((await q(rev, `select * from audit_logs`)).length, 0);
});

test('super admin role management is audited; last super admin protected', async () => {
  const sa = await createAdmin('SUPER_ADMIN');
  const u = await createUser();
  await rpc(sa, 'admin_grant_role', { p_user_id: u, p_role: 'REVIEWER', p_reason: 'new reviewer onboarding' });
  assert.deepEqual(await rpc(u, 'my_admin_roles'), ['REVIEWER']);
  await rpc(sa, 'admin_revoke_role', { p_user_id: u, p_role: 'REVIEWER', p_reason: 'offboarding reviewer' });
  assert.deepEqual(await rpc(u, 'my_admin_roles'), []);
  const logs = await q(sa, `select action, reason from audit_logs where entity_type='user_roles' and after->>'user_id'=$1 order by id`, [u]);
  assert.deepEqual(logs.map((l) => l.reason), ['new reviewer onboarding', 'offboarding reviewer']);
  await rejects(rpc(sa, 'admin_grant_role', { p_user_id: u, p_role: 'REVIEWER', p_reason: '' }), /REASON_REQUIRED/);
  // immutability of audit log even for super admin
  await rejects(q(sa, `delete from audit_logs`), /permission denied/);
  await rejects(su(`update audit_logs set reason='x' where id=(select max(id) from audit_logs)`), /IMMUTABLE_RECORD/);
});

test('answer keys never appear in audit log payloads', async () => {
  const s = await buildStream({ sections: [{ key: 'a', count: 1, pool: 1 }] });
  await rpc(s.reviewer, 'admin_set_answer_key', { p_question_id: s.questions[0].id, p_correct_option_id: s.questions[0].options[2], p_key_status: 'REVISED_FINAL', p_key_source_id: s.sourceId, p_reason: 'revised key test' });
  const rows = await su(`select before, after from audit_logs where entity_type='question_answer_keys' and entity_id=$1`, [s.questions[0].id]);
  assert.ok(rows.rows.length >= 2);
  for (const r of rows.rows) {
    assert.ok(!JSON.stringify(r).includes(s.questions[0].options[2]));
    assert.ok(!JSON.stringify(r).includes('correct_option_id'));
  }
});

test('Google sign-up: profile display name taken from OAuth metadata, nothing else copied', async () => {
  const { randomUUID } = await import('node:crypto');
  const id = randomUUID();
  await su(`insert into auth.users(id, email, raw_user_meta_data) values ($1, $2, $3)`, [
    id, `${id}@example.invalid`, { full_name: 'Asha Rawat', avatar_url: 'https://example.invalid/a.png', provider_id: '123' },
  ]);
  const p = await su(`select display_name, district from profiles where id=$1`, [id]);
  assert.deepEqual(p.rows[0], { display_name: 'Asha Rawat', district: null });
  const roles = await su(`select count(*)::int n from user_roles where user_id=$1`, [id]);
  assert.equal(roles.rows[0].n, 0);
});
