import { supabase } from './supabase';

/** Stable, typed error surfaced to the UI. `code` comes from the server. */
export class ApiError extends Error {
  constructor(public code: string, message: string, public details: unknown = {}) {
    super(message);
    this.name = 'ApiError';
  }
}

interface PgError { message: string; details?: string | null; code?: string; hint?: string | null }

/** Server functions raise `message = STABLE_CODE`, `detail = JSON`. */
export function toApiError(e: PgError): ApiError {
  const code = /^[A-Z][A-Z_]+$/.test(e.message) ? e.message : e.code === '42501' ? 'FORBIDDEN' : 'DATABASE_ERROR';
  let details: unknown = {};
  try { details = e.details ? JSON.parse(e.details) : {}; } catch { details = { raw: e.details }; }
  const msg = code === 'DATABASE_ERROR' ? e.message : humanize(code);
  return new ApiError(code, msg, details);
}

const MESSAGES: Record<string, string> = {
  FORBIDDEN: 'Your role does not permit this action (checked by the server).',
  UNAUTHORIZED: 'Please sign in again.',
  REASON_REQUIRED: 'A reason of at least 5 characters is required for the audit log.',
  SELF_APPROVAL_NOT_ALLOWED: 'Maker-checker rule: you cannot approve content you created or last edited.',
  CHECKLIST_INCOMPLETE: 'Every reviewer checklist item must be confirmed.',
  QUESTION_INCOMPLETE: 'The question is missing required evidence or data.',
  QUESTION_LOCKED: 'This question is locked. Reopen it as a draft before editing.',
  PATTERN_INCOMPLETE: 'The pattern is incomplete or inconsistent.',
  PATTERN_LOCKED: 'Approved patterns are immutable. Create a new version.',
  STREAM_NOT_PUBLISHABLE: 'The stream cannot be published yet.',
  STREAM_LOCKED: 'Published streams are locked. Move to REVIEW first.',
  WORKFLOW_VIOLATION: 'Status changes go through the review workflow.',
  IMMUTABLE_RECORD: 'This record is immutable evidence.',
  INVALID_TRANSITION: 'That status change is not allowed from the current state.',
  NOTE_LOCKED: 'Withdraw the note to draft before editing.',
  PYQ_KEY_SOURCE_REQUIRED: 'FINAL PYQ answer keys must cite an official answer-key source.',
  OPTION_NOT_IN_QUESTION: 'The selected answer is not one of the options.',
  INVALID_OPTIONS: 'Options must be 2–6 non-empty entries with unique ids.',
  LAST_SUPER_ADMIN: 'The last super admin cannot be revoked.',
};

export function humanize(code: string): string {
  return MESSAGES[code] ?? code.replace(/_/g, ' ').toLowerCase().replace(/^\w/, (c) => c.toUpperCase());
}

/** Call a Postgres RPC; maps both raised errors and `{ok:false}` envelopes. */
export async function rpc<T = unknown>(fn: string, args: Record<string, unknown> = {}): Promise<T> {
  const { data, error } = await supabase.rpc(fn, args);
  if (error) throw toApiError(error);
  const env = data as { ok?: boolean; error?: { code: string; message: string; details?: unknown } } | null;
  if (env && typeof env === 'object' && env.ok === false && env.error) {
    throw new ApiError(env.error.code, env.error.message, env.error.details);
  }
  return data as T;
}

/** Unwrap a supabase-js table query result. */
export async function q<T>(p: PromiseLike<{ data: T | null; error: PgError | null }>): Promise<T> {
  const { data, error } = await p;
  if (error) throw toApiError(error);
  return data as T;
}

/** Call an Edge Function with the user's session. */
export async function callFunction<T>(name: string, body: unknown): Promise<T> {
  const { data, error } = await supabase.functions.invoke(name, { body: body as Record<string, unknown> });
  if (error) {
    const ctx = (error as { context?: Response }).context;
    if (ctx && typeof ctx.json === 'function') {
      const b = await ctx.json().catch(() => null) as { error?: { code: string; message: string; details?: unknown } } | null;
      if (b?.error) throw new ApiError(b.error.code, b.error.message, b.error.details);
    }
    throw new ApiError('FUNCTION_ERROR', error.message);
  }
  return data as T;
}

export function problemsOf(e: unknown): { code: string; [k: string]: unknown }[] {
  if (e instanceof ApiError && e.details && typeof e.details === 'object' && 'problems' in e.details) {
    return (e.details as { problems: { code: string }[] }).problems;
  }
  return [];
}
