import { assert, assertEquals, assertRejects } from '@std/assert';
import {
  checkQuestion,
  norm,
  quoteInText,
  similarity,
  slugFor,
  verifiedNumber,
  verifierAgrees,
} from '../_shared/ai.ts';
import { chat, parseJsonObject, providers } from '../_shared/llm.ts';
import { type Deps, handle } from '../ai-content-pipeline/handler.ts';

const good = () => ({
  question_hi: 'उत्तराखंड की राजधानी (शीतकालीन) कौन सी है?',
  question_en: 'Which is the winter capital of Uttarakhand?',
  options: [{ hi: 'देहरादून', en: 'Dehradun' }, { hi: 'नैनीताल', en: 'Nainital' }, { hi: 'हरिद्वार', en: 'Haridwar' }, {
    hi: 'अल्मोड़ा',
    en: 'Almora',
  }],
  correct_index: 0,
  explanation_hi: 'व्याख्या',
  explanation_en: 'Explanation',
  difficulty: 2,
  fact_type: 'static',
});

Deno.test('checkQuestion accepts a well-formed question and rejects policy violations', () => {
  assert(checkQuestion(good(), []).ok);
  const bad = (patch: Record<string, unknown>) => checkQuestion({ ...good(), ...patch }, []);
  assertEquals((bad({ question_hi: 'not hindi' }) as { reason: string }).reason, 'hindi_not_devanagari');
  assertEquals((bad({ options: good().options.slice(0, 3) }) as { reason: string }).reason, 'option_count');
  assertEquals((bad({ correct_index: 4 }) as { reason: string }).reason, 'correct_index');
  assertEquals((bad({ fact_type: 'time_sensitive' }) as { reason: string }).reason, 'time_sensitive');
  const dupOpts = good().options.map(() => ({ hi: 'क', en: 'Same' }));
  assertEquals((bad({ options: dupOpts }) as { reason: string }).reason, 'duplicate_options');
  const allAbove = [...good().options.slice(0, 3), { hi: 'उपरोक्त सभी', en: 'All of the above' }];
  assertEquals((bad({ options: allAbove }) as { reason: string }).reason, 'banned_option_pattern');
  assertEquals(
    (checkQuestion(good(), ['Which is the winter capital of Uttarakhand state?']) as { reason: string }).reason,
    'near_duplicate',
  );
});

Deno.test('verifier must independently pick the same option (after shuffling) with confidence', () => {
  const order = [2, 0, 3, 1]; // displayed A=orig2, B=orig0 ...
  assert(verifierAgrees({ answer: 'B', confidence: 0.9, ambiguous: false }, order, 0).ok);
  assertEquals(verifierAgrees({ answer: 'A', confidence: 0.9 }, order, 0).reason, 'verifier_disagrees');
  assertEquals(verifierAgrees({ answer: 'B', confidence: 0.5 }, order, 0).reason, 'verifier_low_confidence');
  assertEquals(
    verifierAgrees({ answer: 'B', confidence: 0.95, ambiguous: true }, order, 0).reason,
    'verifier_ambiguous',
  );
});

Deno.test('numbers from the PDF are accepted only with a verbatim quote containing them', () => {
  const doc = norm('परीक्षा की अवधि 02 घण्टे (120 मिनट) होगी। कुल 100 प्रश्न होंगे। प्रत्येक गलत उत्तर पर एक चौथाई अंक काटा जायेगा।');
  assertEquals(verifiedNumber({ value: 120, evidence: 'अवधि 02 घण्टे (120 मिनट) होगी' }, doc), 120);
  assertEquals(verifiedNumber({ value: 150, evidence: 'अवधि 02 घण्टे (120 मिनट) होगी' }, doc), null);
  assertEquals(verifiedNumber({ value: 100, evidence: 'made up quote 100 questions' }, doc), null);
  assertEquals(verifiedNumber({ value: 0.25, evidence: 'प्रत्येक गलत उत्तर पर एक चौथाई अंक काटा' }, doc), 0.25);
  assertEquals(verifiedNumber({ value: null, evidence: 'x' }, doc), null);
  assert(quoteInText('कुल 100   प्रश्न', doc));
  assert(similarity('capital of Uttarakhand', 'Uttarakhand capital') > 0.5);
  assertEquals(slugFor('86/UKSSSC/2026', 'abcdef1234'), 'advt-86-uksssc-2026-abcdef12');
});

Deno.test('chat falls back to the next provider and skips the excluded family; JSON parsing tolerates <think>', async () => {
  const calls: string[] = [];
  const fetcher = (url: string) => {
    calls.push(url);
    if (url.includes('groq')) return Promise.resolve(new Response('rate', { status: 429 }));
    return Promise.resolve(Response.json({ choices: [{ message: { content: '<think>x</think>{"a":1}' } }] }));
  };
  const env = new Map([['GROQ_API_KEY', 'g'], ['NVIDIA_API_KEY_1', 'n1']]);
  const list = providers({ get: (k) => env.get(k) }, 'generator', 0);
  const r = await chat(list, [{ role: 'user', content: 'hi' }], { fetcher });
  assertEquals(r.provider, 'nvidia-1');
  assertEquals(parseJsonObject(r.text), { a: 1 });
  // the verifier list excludes the generator's family
  const v = providers({ get: (k) => env.get(k) }, 'verifier', 0);
  await chat(v, [{ role: 'user', content: 'hi' }], {
    fetcher: () => Promise.resolve(new Response('x', { status: 500 })),
    excludeFamily: 'nemotron',
  })
    .catch((e) => assert(!String(e.message).includes('nvidia'), 'nemotron providers were skipped'));
});

function fakeDeps(over: Partial<Deps> & { replies?: string[] } = {}) {
  const rpcCalls: { fn: string; args: unknown }[] = [];
  const jobs: Record<string, unknown>[] = [];
  const replies = [...(over.replies ?? [])];
  const deps: Deps = {
    env: {
      get: (k: string) =>
        ({ AI_CRON_SECRET: 'cron-secret', GROQ_API_KEY: 'g', NVIDIA_API_KEY_1: 'n' } as Record<string, string>)[k],
    },
    service: {
      rpc: (fn: string, args?: Record<string, unknown>) => {
        rpcCalls.push({ fn, args });
        if (fn === 'system_get_ai_mode') {
          return Promise.resolve({ data: { enabled: true, batch_size: 3, max_batches_per_run: 1 }, error: null });
        }
        if (fn === 'system_ai_topic_needs') {
          return Promise.resolve({
            data: [{
              stream_id: 's1',
              stream_name: 'Patwari',
              topic_id: 't1',
              topic_name: { en: 'Geography' },
              section_name: { en: 'GK' },
              eligible: 0,
              target: 40,
              recent_stems: [],
            }],
            error: null,
          });
        }
        if (fn === 'system_ingest_ai_questions') {
          return Promise.resolve({
            data: { inserted: (args!.p_items as unknown[]).length, duplicates: 0, invalid: 0 },
            error: null,
          });
        }
        return Promise.resolve({ data: null, error: null });
      },
      from: () => ({
        insert: (row: Record<string, unknown>) => ({
          select: () => ({
            single: () => {
              jobs.push(row);
              return Promise.resolve({ data: { id: 'job-1' }, error: null });
            },
          }),
        }),
        update: (row: Record<string, unknown>) => ({
          eq: () => {
            jobs.push(row);
            return Promise.resolve({ error: null });
          },
        }),
        select: () => ({ eq: () => ({ limit: () => Promise.resolve({ data: [], error: null }) }) }),
      }),
    },
    userRoles: () => Promise.resolve([]),
    chat: (list, _m, opts) => {
      const text = replies.shift() ?? '{}';
      const p = list.find((x) => x.family !== opts?.excludeFamily)!;
      return Promise.resolve({ text, provider: p.name, model: p.model, family: p.family });
    },
    fetcher: fetch,
    waitUntil: () => {},
    now: () => 0,
    ...over,
  };
  return { deps, rpcCalls, jobs };
}

Deno.test('auth: unauthenticated callers are refused; cron secret is accepted', async () => {
  const { deps } = fakeDeps();
  const req = (h: Record<string, string>) =>
    new Request('http://x', { method: 'POST', headers: h, body: '{"action":"nope"}' });
  assertEquals((await handle(req({}), deps)).status, 403);
  assertEquals((await handle(req({ 'x-cron-secret': 'wrong' }), deps)).status, 403);
  assertEquals((await handle(req({ 'x-cron-secret': 'cron-secret' }), deps)).status, 400);
});

Deno.test('generate: only questions the blind verifier agrees with are published', async () => {
  const q1 = good();
  const q2 = {
    ...good(),
    question_en: 'Which river flows through Rishikesh?',
    question_hi: 'ऋषिकेश से कौन सी नदी बहती है?',
    options: [{ hi: 'गंगा', en: 'Ganga' }, { hi: 'यमुना', en: 'Yamuna' }, { hi: 'काली', en: 'Kali' }, {
      hi: 'टोंस',
      en: 'Tons',
    }],
  };
  const q3 = { ...good(), question_en: 'A time sensitive one', fact_type: 'time_sensitive' };
  // verifier always answers "A"; agreement depends on the shuffled position -> force order via Math.random
  const realRandom = Math.random;
  Math.random = () => 0.999; // shuffledOrder keeps identity order [0,1,2,3]
  try {
    const { deps, rpcCalls, jobs } = fakeDeps({
      replies: [
        JSON.stringify({ questions: [q1, q2, q3] }),
        '{"answer":"A","confidence":0.95,"ambiguous":false}', // q1, verifier family 1 -> agree
        '{"answer":"A","confidence":0.9,"ambiguous":false}', // q1, verifier family 2 -> agree
        '{"answer":"A","confidence":0.95,"ambiguous":false}', // q2, family 1 agrees
        '{"answer":"B","confidence":0.95,"ambiguous":false}', // q2, family 2 disagrees -> rejected
      ],
    });
    const work: Promise<unknown>[] = [];
    deps.waitUntil = (p) => work.push(p);
    const res = await handle(
      new Request('http://x', {
        method: 'POST',
        headers: { 'x-cron-secret': 'cron-secret' },
        body: '{"action":"generate"}',
      }),
      deps,
    );
    assertEquals(res.status, 202);
    await Promise.all(work);
    const ingest = rpcCalls.find((c) => c.fn === 'system_ingest_ai_questions')!;
    const items = (ingest.args as { p_items: { question_en: string; verifier: string; generator: string }[] }).p_items;
    assertEquals(items.map((i) => i.question_en), [q1.question_en]);
    assert(
      items[0].generator.startsWith('groq') && items[0].verifier.startsWith('nvidia'),
      'verifier from a different family',
    );
    const final = jobs.at(-1) as { status: string; stats: Record<string, number> };
    assertEquals(final.status, 'SUCCEEDED');
    assertEquals(final.stats.published, 1);
    assertEquals(final.stats.rejected_verifier_disagrees, 1);
    assertEquals(final.stats.rejected_time_sensitive, 1);
  } finally {
    Math.random = realRandom;
  }
});

Deno.test('import refuses non-official URLs (SSRF guard)', async () => {
  const { deps, jobs } = fakeDeps();
  const work: Promise<unknown>[] = [];
  deps.waitUntil = (p) => work.push(p);
  await handle(
    new Request('http://x', {
      method: 'POST',
      headers: { 'x-cron-secret': 'cron-secret' },
      body: '{"action":"import_notification","pdf_url":"https://evil.example/a.pdf"}',
    }),
    deps,
  );
  await Promise.all(work);
  assert(String((jobs.at(-1) as { error: string }).error).startsWith('URL_NOT_OFFICIAL'));
});

Deno.test('chat: retries the list after HTTP 429 when a deadline leaves room', async () => {
  let n = 0;
  const fetcher = () => {
    n++;
    return Promise.resolve(
      n === 1
        ? new Response('rate', { status: 429 })
        : new Response(JSON.stringify({ choices: [{ message: { content: '{"ok":1}' } }] }), { status: 200 }),
    );
  };
  const list = providers({ get: (k: string) => (k === 'GROQ_API_KEY' ? 'x' : undefined) }, 'verifier', 0)
    .filter((p) => p.model === 'openai/gpt-oss-120b');
  const r = await chat(list, [{ role: 'user', content: 'hi' }], { fetcher, deadline: Date.now() + 20_000 });
  assertEquals(r.text, '{"ok":1}');
  assertEquals(n, 2);
  // without a deadline there is no retry
  n = 0;
  await assertRejects(() => chat(list, [{ role: 'user', content: 'hi' }], { fetcher }));
});
