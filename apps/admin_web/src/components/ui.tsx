import { useEffect, useId, useRef, useState, type ButtonHTMLAttributes, type ReactNode, type InputHTMLAttributes, type SelectHTMLAttributes, type TextareaHTMLAttributes } from 'react';
import { ApiError, humanize } from '../lib/api';

const btnBase = 'inline-flex items-center justify-center gap-2 rounded-md px-3 py-2 text-sm font-medium focus:outline-none focus-visible:ring-2 focus-visible:ring-offset-2 disabled:opacity-50 disabled:cursor-not-allowed';
const btnVariants = {
  primary: 'bg-indigo-700 text-white hover:bg-indigo-800 focus-visible:ring-indigo-600',
  secondary: 'border border-slate-300 bg-white text-slate-800 hover:bg-slate-100 dark:bg-slate-900 dark:text-slate-100 dark:border-slate-700',
  danger: 'bg-red-700 text-white hover:bg-red-800 focus-visible:ring-red-600',
  ghost: 'text-indigo-700 hover:underline dark:text-indigo-300',
};

export function Button({ variant = 'primary', busy, children, ...rest }: ButtonHTMLAttributes<HTMLButtonElement> & { variant?: keyof typeof btnVariants; busy?: boolean }) {
  return (
    <button type="button" {...rest} disabled={rest.disabled || busy} aria-busy={busy || undefined} className={`${btnBase} ${btnVariants[variant]} ${rest.className ?? ''}`}>
      {busy && <span className="h-3 w-3 animate-spin rounded-full border-2 border-current border-t-transparent" aria-hidden />}
      {children}
    </button>
  );
}

const inputCls = 'mt-1 block w-full rounded-md border border-slate-300 bg-white px-3 py-2 text-sm shadow-sm focus:border-indigo-600 focus:outline-none focus:ring-1 focus:ring-indigo-600 dark:bg-slate-900 dark:border-slate-700';

export function Field({ label, hint, error, ...rest }: InputHTMLAttributes<HTMLInputElement> & { label: string; hint?: string; error?: string }) {
  const id = useId();
  return (
    <div>
      <label htmlFor={id} className="block text-sm font-medium">{label}{rest.required && <span aria-hidden className="text-red-700"> *</span>}</label>
      <input id={id} {...rest} className={inputCls} aria-invalid={!!error || undefined} aria-describedby={hint || error ? `${id}-h` : undefined} />
      {(hint || error) && <p id={`${id}-h`} className={`mt-1 text-xs ${error ? 'text-red-700' : 'text-slate-500'}`}>{error ?? hint}</p>}
    </div>
  );
}

export function TextArea({ label, hint, ...rest }: TextareaHTMLAttributes<HTMLTextAreaElement> & { label: string; hint?: string }) {
  const id = useId();
  return (
    <div>
      <label htmlFor={id} className="block text-sm font-medium">{label}{rest.required && <span aria-hidden className="text-red-700"> *</span>}</label>
      <textarea id={id} rows={3} {...rest} className={inputCls} aria-describedby={hint ? `${id}-h` : undefined} />
      {hint && <p id={`${id}-h`} className="mt-1 text-xs text-slate-500">{hint}</p>}
    </div>
  );
}

export function Select({ label, options, placeholder, ...rest }: SelectHTMLAttributes<HTMLSelectElement> & { label: string; options: { value: string; label: string }[]; placeholder?: string }) {
  const id = useId();
  return (
    <div>
      <label htmlFor={id} className="block text-sm font-medium">{label}{rest.required && <span aria-hidden className="text-red-700"> *</span>}</label>
      <select id={id} {...rest} className={inputCls}>
        {placeholder !== undefined && <option value="">{placeholder}</option>}
        {options.map((o) => <option key={o.value} value={o.value}>{o.label}</option>)}
      </select>
    </div>
  );
}

export function Card({ title, actions, children }: { title?: ReactNode; actions?: ReactNode; children: ReactNode }) {
  return (
    <section className="rounded-lg border border-slate-200 bg-white p-4 shadow-sm dark:border-slate-800 dark:bg-slate-900">
      {(title || actions) && (
        <div className="mb-3 flex flex-wrap items-center justify-between gap-2">
          {title && <h2 className="text-base font-semibold">{title}</h2>}
          {actions && <div className="flex flex-wrap gap-2">{actions}</div>}
        </div>
      )}
      {children}
    </section>
  );
}

export function PageHeader({ title, description, actions }: { title: string; description?: string; actions?: ReactNode }) {
  return (
    <header className="mb-4 flex flex-wrap items-end justify-between gap-3">
      <div>
        <h1 className="text-xl font-semibold">{title}</h1>
        {description && <p className="mt-1 max-w-3xl text-sm text-slate-600 dark:text-slate-400">{description}</p>}
      </div>
      {actions && <div className="flex flex-wrap gap-2">{actions}</div>}
    </header>
  );
}

const statusColors: Record<string, string> = {
  PUBLISHED: 'bg-green-100 text-green-900', APPROVED: 'bg-green-100 text-green-900', ACTIVE: 'bg-green-100 text-green-900', VERIFIED: 'bg-green-100 text-green-900',
  DRAFT: 'bg-slate-200 text-slate-800', RESEARCH_DRAFT: 'bg-slate-200 text-slate-800', UNVERIFIED: 'bg-slate-200 text-slate-800', OPEN: 'bg-amber-100 text-amber-900',
  IN_REVIEW: 'bg-amber-100 text-amber-900', REVIEW: 'bg-amber-100 text-amber-900', INVESTIGATING: 'bg-amber-100 text-amber-900', IN_PROGRESS: 'bg-blue-100 text-blue-900',
  REJECTED: 'bg-red-100 text-red-900', RETIRED: 'bg-red-100 text-red-900', RETRACTED: 'bg-red-100 text-red-900', REVOKED: 'bg-red-100 text-red-900', VOIDED: 'bg-red-100 text-red-900',
  ARCHIVED: 'bg-slate-300 text-slate-800', SYNTHETIC: 'bg-fuchsia-100 text-fuchsia-900',
};
export function Badge({ children }: { children: string }) {
  return <span className={`inline-block rounded px-2 py-0.5 text-xs font-semibold ${statusColors[children] ?? 'bg-slate-100 text-slate-800'}`}>{children.replace(/_/g, ' ')}</span>;
}

export function Loading({ label = 'Loading…' }: { label?: string }) {
  return <p role="status" className="py-6 text-sm text-slate-500">{label}</p>;
}

export function ErrorState({ error, onRetry }: { error: unknown; onRetry?: () => void }) {
  const e = error as Error;
  return (
    <div role="alert" className="rounded-md border border-red-300 bg-red-50 p-3 text-sm text-red-900">
      <p className="font-medium">{e instanceof ApiError ? humanize(e.code) : e?.message ?? 'Something went wrong'}</p>
      {e instanceof ApiError && !!e.details && Object.keys(e.details as object).length > 0 && (
        <pre className="mt-2 max-h-48 overflow-auto whitespace-pre-wrap text-xs">{JSON.stringify(e.details, null, 2)}</pre>
      )}
      {onRetry && <Button variant="secondary" className="mt-2" onClick={onRetry}>Retry</Button>}
    </div>
  );
}

export function EmptyState({ title, children }: { title: string; children?: ReactNode }) {
  return (
    <div className="rounded-md border border-dashed border-slate-300 p-6 text-center text-sm text-slate-600 dark:border-slate-700 dark:text-slate-400">
      <p className="font-medium">{title}</p>
      {children && <div className="mt-1">{children}</div>}
    </div>
  );
}

export function Table({ caption, head, children }: { caption: string; head: string[]; children: ReactNode }) {
  return (
    <div className="overflow-x-auto">
      <table className="min-w-full divide-y divide-slate-200 text-sm dark:divide-slate-800">
        <caption className="sr-only">{caption}</caption>
        <thead><tr>{head.map((h) => <th key={h} scope="col" className="px-2 py-2 text-left font-semibold">{h}</th>)}</tr></thead>
        <tbody className="divide-y divide-slate-100 dark:divide-slate-800">{children}</tbody>
      </table>
    </div>
  );
}
export const Td = ({ children, className = '' }: { children?: ReactNode; className?: string }) => <td className={`px-2 py-2 align-top ${className}`}>{children}</td>;

/** Modal using the native <dialog> element (focus trap + Esc handled by the browser). */
export function Dialog({ open, title, onClose, children }: { open: boolean; title: string; onClose: () => void; children: ReactNode }) {
  const ref = useRef<HTMLDialogElement>(null);
  useEffect(() => {
    const d = ref.current;
    if (!d) return;
    if (open && !d.open) d.showModal?.();
    if (!open && d.open) d.close?.();
  }, [open]);
  return (
    <dialog ref={ref} onClose={onClose} aria-labelledby="dlg-title" className="w-full max-w-lg rounded-lg p-0 backdrop:bg-black/40 dark:bg-slate-900 dark:text-slate-100">
      {open && (
        <div className="p-5">
          <h2 id="dlg-title" className="mb-3 text-lg font-semibold">{title}</h2>
          {children}
        </div>
      )}
    </dialog>
  );
}

/** Every privileged action asks for a reason, which the server stores in the audit log. */
export function ReasonDialog({ open, title, confirmLabel = 'Confirm', danger, onCancel, onConfirm, children }: {
  open: boolean; title: string; confirmLabel?: string; danger?: boolean; children?: ReactNode;
  onCancel: () => void; onConfirm: (reason: string) => Promise<unknown>;
}) {
  const [reason, setReason] = useState('');
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState<unknown>(null);
  useEffect(() => { if (open) { setReason(''); setErr(null); } }, [open]);
  return (
    <Dialog open={open} title={title} onClose={onCancel}>
      <form className="space-y-3" onSubmit={async (e) => {
        e.preventDefault(); setBusy(true); setErr(null);
        try { await onConfirm(reason.trim()); } catch (x) { setErr(x); } finally { setBusy(false); }
      }}>
        {children}
        <TextArea label="Reason (stored in audit log)" required minLength={5} value={reason} onChange={(e) => setReason(e.target.value)} />
        {err != null && <ErrorState error={err} />}
        <div className="flex justify-end gap-2">
          <Button variant="secondary" onClick={onCancel}>Cancel</Button>
          <Button type="submit" variant={danger ? 'danger' : 'primary'} busy={busy} disabled={reason.trim().length < 5}>{confirmLabel}</Button>
        </div>
      </form>
    </Dialog>
  );
}

export function SyntheticBanner({ show }: { show: boolean }) {
  if (!show) return null;
  return <p role="note" className="rounded bg-fuchsia-100 px-3 py-2 text-sm text-fuchsia-900">SYNTHETIC test fixture — not real exam content.</p>;
}
