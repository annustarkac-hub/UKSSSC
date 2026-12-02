export type Localized = Partial<Record<'hi' | 'en', string>> | null | undefined;

/** Display a language-keyed JSON value: Hindi first, then English. */
export function lt(v: Localized | unknown, prefer: 'hi' | 'en' = 'hi'): string {
  if (!v || typeof v !== 'object') return '';
  const o = v as Record<string, string>;
  return o[prefer] ?? o.hi ?? o.en ?? Object.values(o)[0] ?? '';
}

export function both(v: Localized | unknown): string {
  if (!v || typeof v !== 'object') return '';
  const o = v as Record<string, string>;
  return [o.hi, o.en].filter(Boolean).join(' / ');
}

export const fmtDate = (s?: string | null) => (s ? new Date(s).toLocaleString('en-IN') : '—');
