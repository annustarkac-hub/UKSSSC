// Shared helpers for database tests. Tests run against TEST_DATABASE_URL, a
// database prepared by scripts/db/reset.sh (shim + migrations, no seed).
// All fixture content created here is synthetic and lives only in the test DB.
import pg from 'pg';
import { randomUUID } from 'node:crypto';

pg.types.setTypeParser(1700, (v) => v); // keep numeric as exact strings

const url = process.env.TEST_DATABASE_URL;
if (!url) throw new Error('TEST_DATABASE_URL is not set (run scripts/test-db.sh)');
export const pool = new pg.Pool({ connectionString: url, max: 4 });

/** Run `fn(client)` inside a transaction as the given role/user (RLS applies). */
export async function as(userId, fn, { role = 'authenticated' } = {}) {
  const client = await pool.connect();
  try {
    await client.query('begin');
    await client.query(`select set_config('request.jwt.claims', $1, true)`, [
      JSON.stringify(userId ? { sub: userId, role } : { role }),
    ]);
    await client.query(`set local role ${role}`);
    const out = await fn(client);
    await client.query('commit');
    return out;
  } catch (e) {
    await client.query('rollback').catch(() => {});
    throw e;
  } finally {
    client.release();
  }
}

/** Superuser query (fixture setup / time travel only). */
export async function su(sql, params = []) {
  return pool.query(sql, params);
}

/** Call a JSON-returning RPC as a user. */
export async function rpc(userId, fn, args = {}) {
  const names = Object.keys(args);
  const sql = `select public.${fn}(${names.map((n, i) => `${n} => $${i + 1}`).join(', ')}) as r`;
  return as(userId, async (c) => (await c.query(sql, Object.values(args))).rows[0].r);
}

/** Expect a promise to reject with a Postgres error whose message matches. */
export async function rejects(promise, pattern) {
  try {
    await promise;
  } catch (e) {
    if (pattern && !(pattern instanceof RegExp ? pattern.test(e.message) : e.message.includes(pattern))) {
      throw new Error(`expected error ${pattern}, got: ${e.message}`);
    }
    return e;
  }
  throw new Error(`expected rejection ${pattern ?? ''}`);
}

export async function createUser(name = 'Test user') {
  const id = randomUUID();
  await su(`insert into auth.users(id, email, raw_user_meta_data) values ($1, $2, $3)`, [
    id, `${id}@example.invalid`, { display_name: name },
  ]);
  return id;
}

export async function grantRole(userId, role) {
  await su(`insert into public.user_roles(user_id, role) values ($1, $2)`, [userId, role]);
}

export async function createAdmin(role) {
  const id = await createUser(`${role} test`);
  await grantRole(id, role);
  return id;
}

const opt = (label) => ({ id: randomUUID(), text: { hi: `${label} (हि)`, en: label } });

/**
 * Build a published synthetic stream directly (superuser + workflow flag).
 * sections: [{ key, count, pool }] — `pool` approved questions per section.
 */
export async function buildStream({
  sections = [{ key: 'sec-a', count: 3, pool: 6 }],
  correct = '1', penalty = '0.25', unanswered = '0', duration = 600,
  allowRepeat = false, autoSubmitAfter = null, reviewRelease = 'AFTER_SUBMIT',
  practiceExplanations = true, extraUnapproved = 0,
} = {}) {
  const reviewer = await createAdmin('REVIEWER');
  const c = await pool.connect();
  const slug = `t-${randomUUID().slice(0, 8)}`;
  const out = { reviewer, sections: {}, questions: [], slug };
  try {
    await c.query('begin');
    await c.query(`select set_config('app.workflow','on',true)`);
    const src = (await c.query(
      `insert into sources(source_type,title,publisher,url,rights_status,is_synthetic)
       values ('SYNTHETIC_TEST_FIXTURE','[SYNTHETIC] test source','tests','https://example.invalid/x','OWN_WORK',true) returning id`)).rows[0].id;
    out.sourceId = src;
    const total = sections.reduce((a, s) => a + s.count, 0);
    out.streamId = (await c.query(
      `insert into exam_streams(slug,name,recruitment_name,post_name,source_id,is_synthetic)
       values ($1,'[SYNTHETIC] stream','r','p',$2,true) returning id`, [slug, src])).rows[0].id;
    out.patternId = (await c.query(
      `insert into stream_pattern_versions(stream_id,version,duration_seconds,total_questions,correct_marks,wrong_penalty,
         unanswered_marks,allow_repeat_questions,integrity_auto_submit_after,review_release,practice_explanations,source_id,source_locator)
       values ($1,1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,'fixture') returning id`,
      [out.streamId, duration, total, correct, penalty, unanswered, allowRepeat, autoSubmitAfter, reviewRelease,
       practiceExplanations, src])).rows[0].id;
    let order = 0;
    for (const s of sections) {
      const secId = (await c.query(
        `insert into stream_sections(stream_id,key,name) values ($1,$2,$3) returning id`,
        [out.streamId, s.key, { en: s.key }])).rows[0].id;
      await c.query(`insert into exam_sections(pattern_version_id,stream_section_id,question_count,display_order,marks_per_correct,wrong_penalty)
                     values ($1,$2,$3,$4,$5,$6)`, [out.patternId, secId, s.count, order++, s.marks ?? null, s.penalty ?? null]);
      const topicId = (await c.query(
        `insert into syllabus_topics(stream_id,stream_section_id,name,source_id,source_locator,status)
         values ($1,$2,$3,$4,'fixture','ACTIVE') returning id`, [out.streamId, secId, { en: `topic ${s.key}` }, src])).rows[0].id;
      out.sections[s.key] = { id: secId, topicId };
      for (let i = 0; i < s.pool + extraUnapproved; i++) {
        const approved = i < s.pool;
        const options = [opt('A'), opt('B'), opt('C'), opt('D')];
        const qid = (await c.query(
          `insert into questions(stream_id,topic_id,stream_section_id,content_type,question_text,options,explanation,status,
             verification_state,source_id,source_locator,is_synthetic,approved_by,approved_at,reviewed_by)
           values ($1,$2,$3,'ORIGINAL_PRACTICE',$4,$5,$6,$7,$8,$9,'fixture',true,$10,$11,$10) returning id`,
          [out.streamId, topicId, secId, { en: `[SYNTHETIC] ${s.key} q${i} ${randomUUID()}` }, JSON.stringify(options),
           { en: 'explanation' }, approved ? 'APPROVED' : 'DRAFT', approved ? 'VERIFIED' : 'UNVERIFIED', src,
           approved ? reviewer : null, approved ? new Date() : null])).rows[0].id;
        await c.query(`insert into question_answer_keys(question_id,answer_version,correct_option_id,key_status)
                       values ($1,1,$2,'FINAL')`, [qid, options[0].id]);
        out.questions.push({ id: qid, section: s.key, correct: options[0].id, options: options.map((o) => o.id), approved });
      }
    }
    await c.query(`update stream_pattern_versions set approved_at=now(), approved_by=$2 where id=$1`, [out.patternId, reviewer]);
    await c.query(`update exam_streams set active_pattern_version_id=$2, status='PUBLISHED', published_at=now() where id=$1`,
      [out.streamId, out.patternId]);
    await c.query('commit');
  } catch (e) {
    await c.query('rollback');
    throw e;
  } finally {
    c.release();
  }
  out.correctOf = (qid) => out.questions.find((q) => q.id === qid).correct;
  out.wrongOf = (qid) => out.questions.find((q) => q.id === qid).options[1];
  return out;
}

export const key = () => `k-${randomUUID()}`;

/** Move an attempt's expiry into the past (simulates passage of server time). */
export async function expire(attemptId) {
  await su(`update exam_attempts set server_expires_at = now() - interval '1 second',
            server_started_at = now() - interval '2 hours' where id = $1`, [attemptId]);
}

/** Superuser fixture edit with workflow flag set (bypasses no RLS-relevant logic). */
export async function fixtureEdit(fn, { skipTriggers = false } = {}) {
  const c = await pool.connect();
  try {
    await c.query('begin');
    await c.query(`select set_config('app.workflow','on',true)`);
    if (skipTriggers) await c.query(`set local session_replication_role = replica`);
    await fn(c);
    await c.query('commit');
  } catch (e) {
    await c.query('rollback');
    throw e;
  } finally {
    c.release();
  }
}
