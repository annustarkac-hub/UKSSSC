// Prompts and deterministic checks for the AI content pipeline. Everything here
// is pure (no I/O) so it is unit-tested in supabase/functions/tests.

export interface GeneratedQuestion {
  question_hi: string;
  question_en: string;
  options: { hi: string; en: string }[];
  correct_index: number;
  explanation_hi: string;
  explanation_en: string;
  difficulty: number;
  fact_type: string;
}

const DEVANAGARI = /[ऀ-ॿ]/;
const BANNED_OPTIONS =
  /(all of the above|none of the above|both a and b|उपरोक्त सभी|इनमें से कोई नहीं|उपर्युक्त सभी|^\s*(कोई नहीं|दोनों|both|none|neither)\b)/i;

export const norm = (s: string) =>
  s.normalize('NFC').toLowerCase().replace(/[\s ]+/g, ' ').replace(/[“”"'`’‘]/g, '').trim();

function tokens(s: string): Set<string> {
  return new Set(norm(s).split(/[^\p{L}\p{N}]+/u).filter((w) => w.length > 2));
}

/** Jaccard similarity of word sets; used to drop near-duplicate questions. */
export function similarity(a: string, b: string): number {
  const x = tokens(a), y = tokens(b);
  if (x.size === 0 || y.size === 0) return 0;
  let inter = 0;
  for (const t of x) if (y.has(t)) inter++;
  return inter / (x.size + y.size - inter);
}

export function generationPrompt(ctx: {
  examName: string;
  sectionName: string;
  topicName: string;
  count: number;
  avoid: string[];
}): { role: 'system' | 'user'; content: string }[] {
  return [
    {
      role: 'system',
      content:
        'You are an experienced question setter for Uttarakhand Subordinate Service Selection Commission (UKSSSC) ' +
        'Group C competitive exams. You write accurate, unambiguous multiple-choice questions in Hindi (Devanagari) and English. ' +
        'Accuracy matters more than anything: only use well-established facts that do not change over time ' +
        '(no current affairs, no statistics or office-holders that change, nothing after 2023). ' +
        'Each question must have exactly ONE correct option and three plausible but clearly wrong options. ' +
        'Never use "all of the above" / "none of the above". Stay strictly within the given syllabus topic and at the level of a ' +
        'graduate-level state exam (no trivia such as Unicode code points or software internals). For Hindi language/grammar topics ' +
        'write the question and all options in Devanagari in BOTH the hi and en fields (en may add a short English gloss). ' +
        'For grammar (संधि, समास, प्रत्यय, उपसर्ग, पर्यायवाची, विलोम, etc.) use only standard textbook examples whose analysis is ' +
        'undisputed; every word or form you write must be a real, correctly spelled standard Hindi form; never invent rule names. ' +
        'If you are not certain of a fact, do not write that question. Reply with JSON only.',
    },
    {
      role: 'user',
      content: `Exam: ${ctx.examName}\nSection: ${ctx.sectionName}\nSyllabus topic: ${ctx.topicName}\n` +
        `Write ${ctx.count} new MCQs on this topic at UKSSSC Group C level (mix of easy, medium, hard).\n` +
        (ctx.avoid.length
          ? `Do NOT repeat or paraphrase these existing questions:\n- ${ctx.avoid.slice(0, 30).join('\n- ')}\n`
          : '') +
        'Return exactly this JSON shape:\n' +
        '{"questions":[{"question_hi":"...","question_en":"...","options":[{"hi":"...","en":"..."},{"hi":"...","en":"..."},{"hi":"...","en":"..."},{"hi":"...","en":"..."}],' +
        '"correct_index":0,"explanation_hi":"...","explanation_en":"...","difficulty":3,"fact_type":"static"}]}\n' +
        'Set fact_type to "time_sensitive" if the answer could change over time.',
    },
  ];
}

/** Structural and policy checks for one generated question. Returns a reason when rejected. */
export function checkQuestion(
  q: unknown,
  avoid: string[],
): { ok: true; q: GeneratedQuestion } | { ok: false; reason: string } {
  if (!q || typeof q !== 'object') return { ok: false, reason: 'not_object' };
  const x = q as Record<string, unknown>;
  const str = (v: unknown, max: number) => typeof v === 'string' && v.trim().length > 0 && v.length <= max;
  if (!str(x.question_hi, 700) || !str(x.question_en, 700)) return { ok: false, reason: 'question_text' };
  if (!DEVANAGARI.test(String(x.question_hi))) return { ok: false, reason: 'hindi_not_devanagari' };
  if (!Array.isArray(x.options) || x.options.length !== 4) return { ok: false, reason: 'option_count' };
  const opts = x.options as Record<string, unknown>[];
  if (!opts.every((o) => o && str(o.hi, 250) && str(o.en, 250))) return { ok: false, reason: 'option_text' };
  if (
    new Set(opts.map((o) => norm(String(o.en)))).size !== 4 || new Set(opts.map((o) => norm(String(o.hi)))).size !== 4
  ) {
    return { ok: false, reason: 'duplicate_options' };
  }
  if (opts.some((o) => BANNED_OPTIONS.test(String(o.en)) || BANNED_OPTIONS.test(String(o.hi)))) {
    return { ok: false, reason: 'banned_option_pattern' };
  }
  const ci = Number(x.correct_index);
  if (!Number.isInteger(ci) || ci < 0 || ci > 3) return { ok: false, reason: 'correct_index' };
  if (!str(x.explanation_hi, 1500) || !str(x.explanation_en, 1500)) return { ok: false, reason: 'explanation' };
  if (x.fact_type !== 'static') return { ok: false, reason: 'time_sensitive' };
  const stem = String(x.question_en);
  if (avoid.some((a) => similarity(a, stem) >= 0.7)) return { ok: false, reason: 'near_duplicate' };
  return {
    ok: true,
    q: {
      question_hi: String(x.question_hi).trim(),
      question_en: String(x.question_en).trim(),
      options: opts.map((o) => ({ hi: String(o.hi).trim(), en: String(o.en).trim() })),
      correct_index: ci,
      explanation_hi: String(x.explanation_hi).trim(),
      explanation_en: String(x.explanation_en).trim(),
      difficulty: Math.min(5, Math.max(1, Math.round(Number(x.difficulty) || 3))),
      fact_type: 'static',
    },
  };
}

/** Shuffle option order for the blind verifier so position bias cannot leak the answer. */
export function verifierPrompt(q: GeneratedQuestion, order: number[]) {
  const letters = ['A', 'B', 'C', 'D'];
  const lines = order.map((orig, i) => `${letters[i]}. ${q.options[orig].en} / ${q.options[orig].hi}`).join('\n');
  return [
    {
      role: 'system' as const,
      content:
        'You are a strict exam answer checker. Solve the question yourself. Check every option: if more than one option could be ' +
        'defended as correct, if no option is clearly correct, if any option or the question contains a false claim presented ' +
        'as fact, a misspelled or non-existent word, or an invented term, set "ambiguous": true. Reply with JSON only.',
    },
    {
      role: 'user' as const,
      content: `Question (EN): ${q.question_en}\nQuestion (HI): ${q.question_hi}\n${lines}\n` +
        'Return: {"answer":"A|B|C|D","confidence":0.0-1.0,"ambiguous":true|false,"reason":"one sentence"}',
    },
  ];
}

export function shuffledOrder(rand: () => number = Math.random): number[] {
  const a = [0, 1, 2, 3];
  for (let i = a.length - 1; i > 0; i--) {
    const j = Math.floor(rand() * (i + 1));
    [a[i], a[j]] = [a[j], a[i]];
  }
  return a;
}

/** Accept only when the blind verifier picks the generator's answer with high confidence. */
export function verifierAgrees(reply: unknown, order: number[], correctIndex: number, minConfidence = 0.75) {
  if (!reply || typeof reply !== 'object') return { ok: false, reason: 'verifier_no_json' };
  const r = reply as Record<string, unknown>;
  const letter = String(r.answer ?? '').trim().toUpperCase().charAt(0);
  const pos = ['A', 'B', 'C', 'D'].indexOf(letter);
  if (pos < 0) return { ok: false, reason: 'verifier_no_answer' };
  if (r.ambiguous === true) return { ok: false, reason: 'verifier_ambiguous' };
  const conf = Number(r.confidence);
  if (!(conf >= minConfidence)) return { ok: false, reason: 'verifier_low_confidence' };
  if (order[pos] !== correctIndex) return { ok: false, reason: 'verifier_disagrees' };
  return { ok: true, confidence: conf, reason: String(r.reason ?? '').slice(0, 500) };
}

// ---------------------------------------------------------------------------
// Official notification extraction (every value must be quoted from the PDF)
// ---------------------------------------------------------------------------

export function extractionPrompt(pdfText: string) {
  return [
    {
      role: 'system' as const,
      content:
        'You extract exam details from an official UKSSSC recruitment notification. Copy facts exactly; never guess. ' +
        'For every number you report, give an "evidence" quote copied character-for-character from the text (10-200 chars). ' +
        'If a value is not stated in the text, use null. Reply with JSON only.',
    },
    {
      role: 'user' as const,
      content: 'Notification text:\n"""\n' + pdfText.slice(0, 90_000) + '\n"""\n' +
        'Return JSON:\n{"advertisement_number":"..."|null,"notification_date":"YYYY-MM-DD"|null,"recruitment_name":"...","posts":["..."],' +
        '"exam":{"stage_name":"...","duration_minutes":{"value":120,"evidence":"..."},"total_questions":{"value":100,"evidence":"..."},' +
        '"total_marks":{"value":100,"evidence":"..."},"correct_marks":{"value":1,"evidence":"..."},"wrong_penalty":{"value":0.25,"evidence":"..."},' +
        '"sections":[{"name_hi":"...","name_en":"...","question_count":{"value":40,"evidence":"..."},"topics":[{"name_hi":"...","name_en":"..."}]}]}}\n' +
        'wrong_penalty is the positive number of marks deducted per wrong answer (e.g. one-fourth = 0.25); 0 only if the text says there is no negative marking.',
    },
  ];
}

const DIGITS: Record<string, string> = {
  '०': '0',
  '१': '1',
  '२': '2',
  '३': '3',
  '४': '4',
  '५': '5',
  '६': '6',
  '७': '7',
  '८': '8',
  '९': '9',
};
const toAscii = (s: string) => s.replace(/[०-९]/g, (d) => DIGITS[d]);

/** True when the quote appears in the document (whitespace/quote-insensitive). */
export function quoteInText(quote: unknown, docNorm: string): boolean {
  if (typeof quote !== 'string') return false;
  const q = norm(quote);
  return q.length >= 6 && docNorm.includes(q);
}

/** Value backed by a verbatim quote that also contains the number (or a fraction word for penalties). */
export function verifiedNumber(field: unknown, docNorm: string): number | null {
  if (!field || typeof field !== 'object') return null;
  const f = field as Record<string, unknown>;
  const v = Number(f.value);
  if (f.value === null || !Number.isFinite(v) || v < 0) return null;
  if (!quoteInText(f.evidence, docNorm)) return null;
  const quote = toAscii(norm(String(f.evidence)));
  const nums = (quote.match(/\d+(?:\.\d+)?/g) ?? []).map(Number);
  const fractionWords = /(one[- ]fourth|1\/4|एक[- ]?चौथाई|चौथाई|0\.25|one[- ]third|1\/3|एक[- ]?तिहाई)/;
  if (nums.includes(v)) return v;
  if ((v === 0.25 || v === 0.33) && fractionWords.test(quote)) return v;
  if (v === 0 && /(no negative|ऋणात्मक अंकन नहीं|negative marking will not)/.test(quote)) return 0;
  return null;
}

export function slugFor(advt: string | null, sha: string): string {
  const base = (advt ?? '').toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, '').slice(0, 50);
  return `advt-${base || 'notice'}-${sha.slice(0, 8)}`;
}
