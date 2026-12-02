import { useState } from 'react';
import { useMutation, useQueryClient } from '@tanstack/react-query';
import { supabase } from '../../lib/supabase';
import { q } from '../../lib/api';
import { useAuth } from '../../lib/auth';
import { can } from '../../lib/roles';
import { fmtDate } from '../../lib/i18n';
import { useSources } from '../../lib/queries';
import { RIGHTS, SOURCE_TYPES } from '../../lib/types';
import { Badge, Button, Card, EmptyState, ErrorState, Field, Loading, PageHeader, Select, Table, TextArea, Td } from '../../components/ui';

export async function sha256Hex(buf: ArrayBuffer): Promise<string> {
  const d = await crypto.subtle.digest('SHA-256', buf);
  return [...new Uint8Array(d)].map((b) => b.toString(16).padStart(2, '0')).join('');
}

const ALLOWED_MIME = ['application/pdf', 'image/png', 'image/jpeg'];
const MAX_BYTES = 25 * 1024 * 1024;

export function SourcesPage() {
  const { roles } = useAuth();
  const sources = useSources();
  const qc = useQueryClient();
  const [f, setF] = useState({ source_type: 'OFFICIAL_NOTIFICATION', title: '', publisher: '', url: '', published_on: '', page_or_locator: '', rights_status: 'UNKNOWN', notes: '' });
  const [file, setFile] = useState<File | null>(null);
  const set = (k: keyof typeof f) => (e: { target: { value: string } }) => setF({ ...f, [k]: e.target.value });
  const create = useMutation({
    mutationFn: async () => {
      let file_path: string | null = null; let sha256: string | null = null;
      if (file) {
        if (!ALLOWED_MIME.includes(file.type)) throw new Error('Only PDF, PNG or JPEG files are accepted.');
        if (file.size > MAX_BYTES) throw new Error('File exceeds 25 MB.');
        sha256 = await sha256Hex(await file.arrayBuffer());
        file_path = `${sha256}/${file.name.replace(/[^\w.-]+/g, '_')}`;
        const up = await supabase.storage.from('source-documents').upload(file_path, file, { contentType: file.type, upsert: false });
        if (up.error && !/exists/i.test(up.error.message)) throw up.error;
      }
      return q(supabase.from('sources').insert({ ...f, url: f.url || null, published_on: f.published_on || null, page_or_locator: f.page_or_locator || null,
        notes: f.notes || null, accessed_at: new Date().toISOString(), file_path, sha256 }));
    },
    onSuccess: () => { setF({ ...f, title: '', url: '', notes: '', page_or_locator: '' }); setFile(null); void qc.invalidateQueries({ queryKey: ['sources'] }); },
  });
  return (
    <>
      <PageHeader title="Source Registry" description="Immutable evidence records. Primary sources first: official notification, syllabus annexure, official paper and answer keys. Coaching sites or search snippets are not evidence." />
      <div className="space-y-4">
        {can.editContent(roles) && (
          <Card title="Register a source">
            <form className="grid gap-3 sm:grid-cols-2" onSubmit={(e) => { e.preventDefault(); create.mutate(); }}>
              <Select label="Source type" value={f.source_type} onChange={set('source_type')} options={SOURCE_TYPES.map((t) => ({ value: t, label: t }))} />
              <Field label="Title" required minLength={3} value={f.title} onChange={set('title')} />
              <Field label="Publisher" required value={f.publisher} onChange={set('publisher')} />
              <Field label="URL (official)" type="url" value={f.url} onChange={set('url')} hint="URL or uploaded file is required" />
              <Field label="Published on" type="date" value={f.published_on} onChange={set('published_on')} />
              <Field label="Page / locator" value={f.page_or_locator} onChange={set('page_or_locator')} />
              <Select label="Reproduction rights" value={f.rights_status} onChange={set('rights_status')} options={RIGHTS.map((r) => ({ value: r, label: r }))} />
              <div>
                <label htmlFor="src-file" className="block text-sm font-medium">Official file (PDF/PNG/JPEG, ≤25 MB)</label>
                <input id="src-file" type="file" accept=".pdf,.png,.jpg,.jpeg" className="mt-1 text-sm" onChange={(e) => setFile(e.target.files?.[0] ?? null)} />
              </div>
              <div className="sm:col-span-2"><TextArea label="Notes" value={f.notes} onChange={set('notes')} /></div>
              <div className="sm:col-span-2"><Button type="submit" busy={create.isPending} disabled={!f.url && !file}>Register source</Button></div>
              {create.error && <div className="sm:col-span-2"><ErrorState error={create.error} /></div>}
            </form>
          </Card>
        )}
        <Card title="Sources">
          {sources.isLoading && <Loading />}
          {sources.error && <ErrorState error={sources.error} />}
          {sources.data?.length === 0 && <EmptyState title="No sources registered." />}
          {!!sources.data?.length && (
            <Table caption="Registered sources" head={['Title', 'Type', 'Locator', 'Rights', 'Evidence', 'Registered']}>
              {sources.data.map((s) => (
                <tr key={s.id}>
                  <Td><span className="font-medium">{s.title}</span>{s.is_synthetic && <> <Badge>SYNTHETIC</Badge></>}<br /><span className="text-slate-500">{s.publisher}</span></Td>
                  <Td>{s.source_type}</Td><Td>{s.page_or_locator ?? '—'}</Td><Td>{s.rights_status}</Td>
                  <Td>{s.url && <a className="text-indigo-700 underline" href={s.url} target="_blank" rel="noopener noreferrer">link</a>}{s.sha256 && <span className="block font-mono text-xs" title={s.sha256}>sha256 {s.sha256.slice(0, 12)}…</span>}</Td>
                  <Td>{fmtDate(s.created_at)}</Td>
                </tr>
              ))}
            </Table>
          )}
        </Card>
      </div>
    </>
  );
}
