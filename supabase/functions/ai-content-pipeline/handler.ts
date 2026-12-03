// deno-lint-ignore-file no-explicit-any -- model JSON is validated field by field below
// AI content pipeline (owner-approved "human-less" mode, docs/AI_CONTENT_POLICY.md).
// POST { action: "generate" | "import_notification" | "discover" | "ping", ... }
// Auth: x-cron-secret (Supabase Cron) or a signed-in SUPER_ADMIN / CONTENT_ADMIN.
import { extractText, getDocumentProxy } from 'unpdf';
import {
  checkQuestion,
  extractionPrompt,
  generationPrompt,
  norm,
  quoteInText,
  shuffledOrder,
  slugFor,
  verifiedNumber,
  verifierAgrees,
  verifierPrompt,
} from '../_shared/ai.ts';
import { chat, type ChatResult, LlmUnavailable, parseJsonObject, type Provider, providers } from '../_shared/llm.ts';
import { corsHeaders, error, json, log, requestIdOf } from '../_shared/http.ts';

export interface Db {
  rpc(fn: string, args?: Record<string, unknown>): PromiseLike<{ data: unknown; error: { message: string } | null }>;
  from(table: string): {
    insert(
      row: Record<string, unknown>,
    ): { select(cols: string): { single(): PromiseLike<{ data: { id: string } | null; error: unknown }> } };
    update(row: Record<string, unknown>): { eq(col: string, v: string): PromiseLike<{ error: unknown }> };
    select(cols: string): {
      eq(col: string, v: string): { limit(n: number): PromiseLike<{ data: { id: string }[] | null; error: unknown }> };
    };
  };
}

export interface Deps {
  env: { get(name: string): string | undefined };
  service: Db;
  userRoles(req: Request): Promise<string[]>;
  chat: typeof chat;
  fetcher: typeof fetch;
  waitUntil(p: Promise<unknown>): void;
  now(): number;
}

const OFFICIAL_HOSTS = new Set(['sssc.uk.gov.in', 'www.sssc.uk.gov.in', 'uk.gov.in']);
// The commission's documents are served from the NIC S3WaaS CDN under this site's bucket.
const CDN_HOST = 'cdnbbsr.s3waas.gov.in';
const CDN_PREFIX = '/s34ffd0e19d2069412274bd3025b0e176c/';
export const isOfficialUrl = (u: URL) =>
  u.protocol === 'https:' &&
  (OFFICIAL_HOSTS.has(u.hostname) || (u.hostname === CDN_HOST && u.pathname.startsWith(CDN_PREFIX)));
const MAX_PDF_BYTES = 20 * 1024 * 1024;

async function sha256Hex(buf: ArrayBuffer): Promise<string> {
  const d = await crypto.subtle.digest('SHA-256', buf);
  return [...new Uint8Array(d)].map((b) => b.toString(16).padStart(2, '0')).join('');
}

class Job {
  stats: Record<string, number> = {};
  lines: string[] = [];
  constructor(private db: Db, public id: string | null) {}
  static async start(db: Db, kind: string, triggeredBy: string, input: unknown): Promise<Job> {
    const { data } = await db.from('ai_jobs').insert({ kind, triggered_by: triggeredBy, input }).select('id').single();
    return new Job(db, data?.id ?? null);
  }
  add(k: string, n = 1) {
    this.stats[k] = (this.stats[k] ?? 0) + n;
  }
  note(s: string) {
    if (this.lines.length < 200) this.lines.push(s.slice(0, 300));
  }
  /** Persist progress so a run cut off by the platform time limit still leaves a trace. */
  async flush() {
    if (!this.id) return;
    await this.db.from('ai_jobs').update({ stats: this.stats, log: this.lines }).eq('id', this.id);
  }
  async finish(status: string, err?: string, streamId?: string) {
    if (!this.id) return;
    await this.db.from('ai_jobs').update({
      status,
      stats: this.stats,
      log: this.lines,
      error: err ?? null,
      finished_at: new Date().toISOString(),
      ...(streamId ? { stream_id: streamId } : {}),
    }).eq('id', this.id);
  }
}

// ---------------------------------------------------------------------------
// generate
// ---------------------------------------------------------------------------
interface Need {
  stream_id: string;
  stream_name: string;
  topic_id: string;
  topic_name: Record<string, string>;
  section_name: Record<string, string>;
  eligible: number;
  target: number;
  recent_stems: string[];
}

export async function runGenerate(deps: Deps, job: Job, opts: { streamId?: string; budgetMs?: number }) {
  const started = deps.now();
  const budget = opts.budgetMs ?? 110_000;
  await deps.service.rpc('system_ai_sweep_stale_jobs');
  const { data: setting } = await deps.service.rpc('system_get_ai_mode');
  const mode = (setting ?? {}) as { enabled?: boolean; batch_size?: number; max_batches_per_run?: number };
  if (mode.enabled === false) {
    job.note('AI mode disabled in settings');
    return job.finish('SUCCEEDED');
  }
  const { data, error: e } = await deps.service.rpc('system_ai_topic_needs', {
    p_stream_id: opts.streamId ?? null,
    p_limit: 20,
  });
  if (e) return job.finish('FAILED', e.message);
  const needs = ((data ?? []) as Need[]).filter((n) => Number(n.eligible) < Number(n.target));
  if (needs.length === 0) {
    job.note('No published stream topics need questions');
    return job.finish('SUCCEEDED');
  }
  const gens = providers(deps.env, 'generator', deps.now());
  const vers = providers(deps.env, 'verifier', deps.now());
  const maxBatches = mode.max_batches_per_run ?? 4;
  const batchSize = mode.batch_size ?? 6;
  let batches = 0;
  for (const need of needs) {
    if (batches >= maxBatches || deps.now() - started > budget) break;
    batches++;
    const accepted: Record<string, unknown>[] = [];
    let gen: ChatResult;
    try {
      gen = await deps.chat(
        gens,
        generationPrompt({
          examName: need.stream_name,
          sectionName: `${need.section_name.hi ?? ''} / ${need.section_name.en ?? ''}`,
          topicName: `${need.topic_name.hi ?? ''} / ${need.topic_name.en ?? ''}`,
          count: batchSize,
          avoid: need.recent_stems ?? [],
        }),
        { maxTokens: 5000, temperature: 0.6, timeoutMs: 45_000, deadline: Date.now() + 55_000 },
      );
      job.note(`generated by ${gen.provider}:${gen.model}`);
      await job.flush();
    } catch (err) {
      job.add('generator_unavailable');
      job.note(err instanceof LlmUnavailable ? err.message : 'generator error');
      continue;
    }
    let items: unknown[] = [];
    try {
      items = ((parseJsonObject(gen.text) as { questions?: unknown[] }).questions ?? []).slice(0, batchSize);
    } catch {
      job.add('generator_bad_json');
      continue;
    }
    const avoid = [...(need.recent_stems ?? [])];
    const candidates: NonNullable<Extract<ReturnType<typeof checkQuestion>, { ok: true }>['q']>[] = [];
    for (const raw of items) {
      job.add('generated');
      const c = checkQuestion(raw, avoid);
      if (!c.ok) {
        job.add(`rejected_${c.reason}`);
        continue;
      }
      avoid.push(c.q.question_en);
      candidates.push(c.q);
    }
    // Every candidate is solved blind by one model from EACH other model family (at most two),
    // all in parallel; a question is published only if every one of them agrees with the key.
    // verification must end ~115s after the run started (platform limit is ~150s)
    const verifyDeadline = Date.now() + Math.max(20_000, 115_000 - (deps.now() - started));
    let unavailableNoted = false;
    const families = [...new Set(vers.map((p) => p.family))].filter((f) => f !== gen.family).slice(0, 2);
    const verdicts = await Promise.all(candidates.map(async (q, i) => {
      if (families.length < 2) {
        return {
          q,
          ver: null,
          verdict: { ok: false, reason: 'verifier_unavailable' } as ReturnType<typeof verifierAgrees>,
        };
      }
      const checks = await Promise.all(families.map(async (fam, j) => {
        const order = shuffledOrder();
        try {
          const list = providers(deps.env, 'verifier', deps.now() + (i * 2 + j) * 1000).filter((p) => p.family === fam);
          const ver = await deps.chat(list, verifierPrompt(q, order), {
            maxTokens: 1500,
            temperature: 0,
            timeoutMs: 35_000,
            deadline: verifyDeadline,
          });
          try {
            return { ver, verdict: verifierAgrees(parseJsonObject(ver.text), order, q.correct_index) };
          } catch {
            return { ver, verdict: { ok: false, reason: 'verifier_no_json' } as ReturnType<typeof verifierAgrees> };
          }
        } catch (err) {
          if (err instanceof LlmUnavailable && !unavailableNoted) {
            unavailableNoted = true;
            job.note(`verifier ${fam}: ${err.attempts.slice(-3).join('; ')}`.slice(0, 300));
          }
          return {
            ver: null,
            verdict: { ok: false, reason: 'verifier_unavailable' } as ReturnType<typeof verifierAgrees>,
          };
        }
      }));
      const bad = checks.find((c) => !c.verdict.ok || !c.ver);
      if (bad) return { q, ver: null, verdict: bad.verdict };
      const minConf = Math.min(...checks.map((c) => ('confidence' in c.verdict ? c.verdict.confidence as number : 0)));
      return {
        q,
        ver: {
          provider: checks.map((c) => c.ver!.provider).join('+'),
          model: checks.map((c) => c.ver!.model).join('+'),
        },
        verdict: {
          ok: true,
          confidence: minConf,
          reason: checks.map((c) => 'reason' in c.verdict ? c.verdict.reason : '').join(' | ').slice(0, 500),
        } as ReturnType<typeof verifierAgrees>,
      };
    }));
    for (const { q, ver, verdict } of verdicts) {
      if (!verdict.ok || !ver) {
        job.add(`rejected_${verdict.reason}`);
        continue;
      }
      accepted.push({
        ...q,
        topic_id: need.topic_id,
        generator: `${gen.provider}:${gen.model}`,
        verifier: `${ver.provider}:${ver.model}`,
        verifier_confidence: 'confidence' in verdict ? verdict.confidence : null,
        verifier_reason: 'reason' in verdict ? verdict.reason : null,
      });
    }
    if (accepted.length) {
      const { data: r, error: ie } = await deps.service.rpc('system_ingest_ai_questions', {
        p_stream_id: need.stream_id,
        p_items: accepted,
        p_job_id: job.id,
      });
      if (ie) {
        job.add('ingest_error');
        job.note(`ingest: ${ie.message}`);
      } else {
        const res = r as { inserted: number; duplicates: number; invalid: number };
        job.add('published', res.inserted);
        job.add('duplicates', res.duplicates);
      }
    }
    job.note(
      `${need.topic_name.en ?? need.topic_name.hi}: ${accepted.length}/${items.length} accepted (${gen.provider})`,
    );
  }
  await job.finish((job.stats.published ?? 0) > 0 ? 'SUCCEEDED' : 'PARTIAL');
}

// ---------------------------------------------------------------------------
// import official notification PDF
// ---------------------------------------------------------------------------
export async function runImport(deps: Deps, job: Job, pdfUrl: string) {
  let url: URL;
  try {
    url = new URL(pdfUrl);
  } catch {
    return job.finish('FAILED', 'INVALID_URL');
  }
  if (!isOfficialUrl(url)) {
    return job.finish('FAILED', 'URL_NOT_OFFICIAL: only documents of sssc.uk.gov.in (or its NIC CDN) are accepted');
  }
  const { data: existing } = await deps.service.from('sources').select('id').eq('url', url.toString()).limit(1);
  if (existing && existing.length) {
    job.note('already imported');
    return job.finish('SUCCEEDED');
  }
  const res = await deps.fetcher(url.toString(), { redirect: 'follow' });
  if (!res.ok) return job.finish('FAILED', `DOWNLOAD_FAILED: HTTP ${res.status}`);
  const buf = await res.arrayBuffer();
  if (buf.byteLength > MAX_PDF_BYTES) return job.finish('FAILED', 'PDF_TOO_LARGE');
  const sha = await sha256Hex(buf);
  let text = '';
  try {
    const pdf = await getDocumentProxy(new Uint8Array(buf));
    text = String((await extractText(pdf, { mergePages: true })).text ?? '');
  } catch {
    return job.finish('FAILED', 'NOT_A_READABLE_PDF');
  }
  job.add('pdf_chars', text.length);
  const devanagari = (text.match(/[ऀ-ॿ]/g) ?? []).length;
  job.add('devanagari_chars', devanagari);
  if (text.replace(/\s/g, '').length < 800) {
    return job.finish('FAILED', 'PDF_HAS_NO_TEXT: scanned image PDF; OCR needed');
  }
  let ext: ChatResult;
  try {
    ext = await deps.chat(providers(deps.env, 'extractor', deps.now()), extractionPrompt(text), {
      maxTokens: 6000,
      temperature: 0,
      timeoutMs: 100_000,
    });
  } catch (e) {
    return job.finish('FAILED', e instanceof LlmUnavailable ? e.message : 'EXTRACTOR_ERROR');
  }
  let x: Record<string, any>;
  try {
    x = parseJsonObject(ext.text) as Record<string, any>;
  } catch {
    return job.finish('FAILED', 'EXTRACTOR_BAD_JSON');
  }
  const doc = norm(text);
  const exam = x.exam ?? {};
  const sections = (Array.isArray(exam.sections) ? exam.sections : []).map((s: any) => {
    const count = verifiedNumber(s.question_count, doc);
    const nameOk = [s.name_hi, s.name_en].some((n: unknown) =>
      typeof n === 'string' && n.length > 1 && doc.includes(norm(n))
    );
    const topics = (Array.isArray(s.topics) ? s.topics : []).filter((t: any) =>
      [t?.name_hi, t?.name_en].some((n: unknown) => typeof n === 'string' && n.length > 1 && doc.includes(norm(n)))
    );
    if (!topics.length && nameOk) topics.push({ name_hi: s.name_hi, name_en: s.name_en });
    return { name_hi: s.name_hi ?? null, name_en: s.name_en ?? null, question_count: count, topics, nameOk };
  });
  const usable = sections.filter((s: any) => s.question_count && s.nameOk && s.topics.length);
  job.add('sections_found', sections.length);
  job.add('sections_verified', usable.length);
  const pattern = {
    stage_name: typeof exam.stage_name === 'string' ? exam.stage_name : null,
    duration_minutes: verifiedNumber(exam.duration_minutes, doc),
    total_questions: verifiedNumber(exam.total_questions, doc),
    total_marks: verifiedNumber(exam.total_marks, doc),
    correct_marks: verifiedNumber(exam.correct_marks, doc),
    wrong_penalty: verifiedNumber(exam.wrong_penalty, doc),
    evidence: ['duration_minutes', 'total_questions', 'wrong_penalty']
      .map((k) => (quoteInText(exam[k]?.evidence, doc) ? `"${String(exam[k].evidence).slice(0, 150)}"` : null))
      .filter(Boolean).join(' · ') || 'auto-extracted',
    sections: usable.map(({ nameOk: _n, ...s }: any) => s),
  };
  // correct marks are often stated only as total marks == total questions
  if (pattern.correct_marks === null && pattern.total_marks && pattern.total_marks === pattern.total_questions) {
    pattern.correct_marks = 1;
  }
  for (const k of ['duration_minutes', 'total_questions', 'correct_marks', 'wrong_penalty'] as const) {
    if (pattern[k] === null) job.note(`not verified in PDF: ${k}`);
  }
  if (!pattern.duration_minutes || !pattern.total_questions || !usable.length) {
    return job.finish(
      'FAILED',
      'PATTERN_NOT_FOUND_IN_PDF: duration, total questions or sections could not be verified from the text',
    );
  }
  const advt = typeof x.advertisement_number === 'string' ? x.advertisement_number : null;
  const advtOk = advt && doc.includes(norm(advt));
  const posts: string[] = Array.isArray(x.posts) ? x.posts.filter((p: unknown) => typeof p === 'string') : [];
  const payload = {
    slug: slugFor(advtOk ? advt : null, sha),
    name: (posts[0] ? `${posts[0]}` : 'UKSSSC recruitment') + (advtOk ? ` (${advt})` : ''),
    recruitment_name: String(x.recruitment_name ?? 'UKSSSC recruitment').slice(0, 300),
    post_name: posts.slice(0, 5).join(', ').slice(0, 300) || 'See notification',
    notification_number: advtOk ? advt : null,
    notification_date: typeof x.notification_date === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(x.notification_date)
      ? x.notification_date
      : null,
    source: { title: `Official notification ${advtOk ? advt : ''}`.trim(), url: url.toString(), sha256: sha },
    pattern,
    publish: true,
  };
  const { data: created, error: ce } = await deps.service.rpc('system_create_ai_stream', { p: payload });
  if (ce) return job.finish('FAILED', `CREATE_FAILED: ${ce.message}`);
  const r = created as { stream_id: string; status: string; pattern_problems: { code: string }[] };
  job.note(`stream ${r.status}; problems: ${(r.pattern_problems ?? []).map((p) => p.code).join(', ') || 'none'}`);
  await job.finish(r.status === 'PUBLISHED' ? 'SUCCEEDED' : 'PARTIAL', undefined, r.stream_id);
}

// ---------------------------------------------------------------------------
// discover: list notification PDFs linked from the commission's website
// ---------------------------------------------------------------------------
export async function discover(deps: Deps): Promise<{ url: string; text: string }[]> {
  const res = await deps.fetcher('https://sssc.uk.gov.in/', { redirect: 'follow' });
  if (!res.ok) throw new Error(`HTTP ${res.status}`);
  const html = await res.text();
  const out: { url: string; text: string }[] = [];
  for (const m of html.matchAll(/<a[^>]+href="([^"]+\.pdf)"[^>]*>([\s\S]*?)<\/a>/gi)) {
    const text = m[2].replace(/<[^>]+>/g, ' ').replace(/\s+/g, ' ').trim();
    try {
      const u = new URL(m[1], 'https://sssc.uk.gov.in/');
      // advertisements only (विज्ञापन); results, answer keys and notices are skipped
      if (isOfficialUrl(u) && /विज्ञापन/.test(text) && !/उत्तरकुंजी|परिणाम|प्रवेश पत्र|संस्तुति/.test(text)) {
        out.push({ url: u.toString(), text: text.slice(0, 200) });
      }
    } catch { /* ignore */ }
  }
  return out.slice(0, 100);
}

// ---------------------------------------------------------------------------
// HTTP entry
// ---------------------------------------------------------------------------
export async function handle(req: Request, deps: Deps): Promise<Response> {
  const rid = requestIdOf(req);
  if (req.method === 'OPTIONS') return new Response(null, { headers: corsHeaders(req) });
  if (req.method !== 'POST') return error(req, 405, 'METHOD_NOT_ALLOWED', 'Use POST', rid);
  const cronSecret = deps.env.get('AI_CRON_SECRET');
  const isCron = !!cronSecret && req.headers.get('x-cron-secret') === cronSecret;
  let by = 'cron';
  if (!isCron) {
    const roles = await deps.userRoles(req);
    if (!roles.some((r) => r === 'SUPER_ADMIN' || r === 'CONTENT_ADMIN')) {
      return error(req, 403, 'FORBIDDEN', 'Admin role required', rid);
    }
    by = 'admin';
  }
  let body: Record<string, unknown> = {};
  try {
    body = await req.json();
  } catch { /* empty body */ }
  const action = String(body.action ?? '');

  if (action === 'ping') {
    const results: { provider: string; model: string; ok: boolean; detail: string }[] = [];
    const seen = new Set<string>();
    const all: Provider[] = [...providers(deps.env, 'generator', 0), ...providers(deps.env, 'verifier', 0)];
    for (const p of all) {
      const k = `${p.name}|${p.model}`;
      if (seen.has(k)) continue;
      seen.add(k);
      try {
        const r = await deps.chat([p], [{ role: 'user', content: 'Reply with the single word OK.' }], {
          maxTokens: 400,
          timeoutMs: 40_000,
        });
        results.push({
          provider: p.name,
          model: p.model,
          ok: true,
          detail: r.text.replace(/<think>[\s\S]*?<\/think>/g, '').trim().slice(0, 20),
        });
      } catch (e) {
        results.push({
          provider: p.name,
          model: p.model,
          ok: false,
          detail: e instanceof LlmUnavailable ? e.attempts.join(';') : 'error',
        });
      }
    }
    return json(req, 200, { ok: true, results }, rid);
  }

  if (action === 'discover') {
    try {
      return json(req, 200, { ok: true, pdfs: await discover(deps) }, rid);
    } catch (e) {
      return error(req, 502, 'SITE_UNREACHABLE', `Could not read sssc.uk.gov.in (${(e as Error).message})`, rid);
    }
  }

  if (action === 'generate' || action === 'import_notification') {
    const job = await Job.start(deps.service, action === 'generate' ? 'GENERATE' : 'IMPORT_NOTIFICATION', by, {
      ...body,
      trigger: undefined,
    });
    const work = (action === 'generate'
      ? runGenerate(deps, job, { streamId: typeof body.stream_id === 'string' ? body.stream_id : undefined })
      : runImport(deps, job, String(body.pdf_url ?? '')))
      .catch(async (e) => {
        log('error', 'ai_job_failed', { request_id: rid, action });
        await job.finish('FAILED', String((e as Error).message ?? e).slice(0, 300));
      });
    deps.waitUntil(work);
    return json(req, 202, { ok: true, job_id: job.id, note: 'Running in background; see ai_jobs.' }, rid);
  }
  return error(req, 400, 'UNKNOWN_ACTION', 'action must be generate, import_notification, discover or ping', rid);
}
