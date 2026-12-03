// OpenAI-compatible chat client with provider fallback (Groq, NVIDIA key pool,
// OpenRouter). Keys come only from Edge Function secrets; nothing is logged
// except provider/model names and status codes.

export interface Provider {
  name: string;
  baseUrl: string;
  key: string;
  model: string;
  /** model family: generator and verifier must come from different families */
  family: string;
}

type Env = { get(name: string): string | undefined };

function nvidiaKeys(env: Env): string[] {
  return [1, 2, 3, 4, 5].map((i) => env.get(`NVIDIA_API_KEY_${i}`)).filter((k): k is string => !!k);
}

/** Rotate the NVIDIA key pool so consecutive runs spread load across keys. */
function rotated<T>(xs: T[], seed: number): T[] {
  if (xs.length === 0) return xs;
  const k = seed % xs.length;
  return [...xs.slice(k), ...xs.slice(0, k)];
}

export function providers(env: Env, role: 'generator' | 'verifier' | 'extractor', seed = Date.now()): Provider[] {
  const groq = env.get('GROQ_API_KEY');
  const orKey = env.get('OPENROUTER_API_KEY');
  const nv = rotated(nvidiaKeys(env), Math.floor(seed / 1000));
  const out: Provider[] = [];
  const groqP = (model: string, family: string) =>
    groq && out.push({ name: 'groq', baseUrl: 'https://api.groq.com/openai/v1', key: groq, model, family });
  const nvP = (model: string, family: string) =>
    nv.forEach((key, i) =>
      out.push({ name: `nvidia-${i + 1}`, baseUrl: 'https://integrate.api.nvidia.com/v1', key, model, family })
    );
  const orP = (model: string, family: string) =>
    orKey && out.push({ name: 'openrouter', baseUrl: 'https://openrouter.ai/api/v1', key: orKey, model, family });

  if (role === 'generator') {
    // fast providers first: a slow 550B generation can exceed the Edge Function time limit
    groqP('openai/gpt-oss-120b', 'gpt-oss');
    groqP('qwen/qwen3.8-27b', 'qwen');
    orP('nvidia/nemotron-3-ultra-550b-a55b:free', 'nemotron');
    nvP('nvidia/nemotron-3-ultra-550b-a55b', 'nemotron');
  } else if (role === 'verifier') {
    nvP('nvidia/nemotron-3-ultra-550b-a55b', 'nemotron');
    orP('nvidia/nemotron-3-ultra-550b-a55b:free', 'nemotron');
    groqP('qwen/qwen3.8-27b', 'qwen');
    groqP('openai/gpt-oss-120b', 'gpt-oss');
  } else {
    nvP('nvidia/nemotron-3-ultra-550b-a55b', 'nemotron');
    orP('nvidia/nemotron-3-ultra-550b-a55b:free', 'nemotron');
    groqP('openai/gpt-oss-120b', 'gpt-oss');
  }
  return out;
}

export interface ChatResult {
  text: string;
  provider: string;
  model: string;
  family: string;
}

export class LlmUnavailable extends Error {
  constructor(public attempts: string[]) {
    super(`All AI providers failed: ${attempts.join('; ')}`);
  }
}

export type Fetcher = (input: string, init: RequestInit) => Promise<Response>;

/** Try providers in order until one answers. 429/5xx/401/timeouts fall through. */
export async function chat(
  list: Provider[],
  messages: { role: 'system' | 'user'; content: string }[],
  opts: {
    maxTokens?: number;
    temperature?: number;
    timeoutMs?: number;
    /** absolute epoch ms; no attempt runs past it (keeps runs inside the platform time limit) */
    deadline?: number;
    excludeFamily?: string;
    fetcher?: Fetcher;
  } = {},
): Promise<ChatResult> {
  const attempts: string[] = [];
  const doFetch = opts.fetcher ?? fetch;
  // When every provider was rate-limited (HTTP 429), wait briefly and try the list again
  // (up to 3 rounds, only while a deadline leaves room).
  for (let round = 0; round < 3; round++) {
    if (round > 0) {
      if (!opts.deadline || !attempts.at(-1)?.endsWith('HTTP 429')) break;
      const wait = 2_000 * round + Math.floor(Math.random() * 2_000);
      if (opts.deadline - Date.now() < wait + 5_000) break;
      await new Promise((r) => setTimeout(r, wait));
    }
    for (const p of list) {
      if (opts.excludeFamily && p.family === opts.excludeFamily) continue;
      const left = opts.deadline ? opts.deadline - Date.now() : Infinity;
      if (left < 3_000) {
        attempts.push(`${p.name}/${p.model}: deadline`);
        break;
      }
      const ctl = new AbortController();
      const timer = setTimeout(() => ctl.abort(), Math.min(opts.timeoutMs ?? 60_000, left));
      try {
        const res = await doFetch(`${p.baseUrl}/chat/completions`, {
          method: 'POST',
          signal: ctl.signal,
          headers: {
            'content-type': 'application/json',
            authorization: `Bearer ${p.key}`,
            'user-agent': 'ukexamprep-ai-pipeline/1.0',
          },
          body: JSON.stringify({
            model: p.model,
            messages,
            temperature: opts.temperature ?? 0.4,
            max_tokens: opts.maxTokens ?? 4000,
            // Groq: keep reasoning short (it counts against max_tokens) and force a JSON object reply.
            ...(p.name === 'groq' ? { response_format: { type: 'json_object' } } : {}),
            ...(p.name === 'groq' && p.model.startsWith('openai/gpt-oss') ? { reasoning_effort: 'low' } : {}),
          }),
        });
        if (!res.ok) {
          attempts.push(`${p.name}/${p.model}: HTTP ${res.status}`);
          await res.body?.cancel();
          continue;
        }
        const body = await res.json();
        const text: string = body?.choices?.[0]?.message?.content ?? '';
        if (!text.trim()) {
          attempts.push(`${p.name}/${p.model}: empty`);
          continue;
        }
        return { text, provider: p.name, model: p.model, family: p.family };
      } catch (e) {
        attempts.push(`${p.name}/${p.model}: ${(e as Error).name}`);
      } finally {
        clearTimeout(timer);
      }
    }
  }
  throw new LlmUnavailable(attempts);
}

/** Extract the first JSON object from a model reply (tolerates <think> blocks and code fences). */
export function parseJsonObject(text: string): unknown {
  const cleaned = text.replace(/<think>[\s\S]*?<\/think>/g, '').replace(/```(?:json)?/g, '');
  const start = cleaned.indexOf('{');
  const end = cleaned.lastIndexOf('}');
  if (start < 0 || end <= start) throw new Error('NO_JSON');
  return JSON.parse(cleaned.slice(start, end + 1));
}
