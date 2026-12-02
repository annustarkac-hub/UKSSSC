import { Link } from 'react-router-dom';
import { useQuery } from '@tanstack/react-query';
import { supabase } from '../../lib/supabase';
import { q } from '../../lib/api';
import { useAuth } from '../../lib/auth';
import { can } from '../../lib/roles';
import { fmtDate } from '../../lib/i18n';
import type { Note } from '../../lib/types';
import { Badge, Card, EmptyState, ErrorState, Loading, PageHeader, Table, Td } from '../../components/ui';
import { StreamPicker, useStreamParam } from '../../components/StreamPicker';

export function NotesPage() {
  const { roles } = useAuth();
  const [streamId, setStreamId] = useStreamParam();
  const notes = useQuery({ queryKey: ['notes', streamId], enabled: !!streamId,
    queryFn: () => q<Note[]>(supabase.from('short_notes').select('*').eq('stream_id', streamId).order('updated_at', { ascending: false })) });
  return (
    <>
      <PageHeader title="Short Notes" description="Markdown notes with source citations. Students see only PUBLISHED versions; retracted notes are removed from their offline cache on next sync."
        actions={can.editContent(roles) && streamId && <Link className="rounded-md bg-indigo-700 px-3 py-2 text-sm font-medium text-white" to={`/notes/new?stream=${streamId}`}>New note</Link>} />
      <StreamPicker value={streamId} onChange={setStreamId} />
      <div className="mt-4"><Card>
        {!streamId && <EmptyState title="Select a stream." />}
        {notes.isLoading && <Loading />}
        {notes.error && <ErrorState error={notes.error} />}
        {notes.data?.length === 0 && <EmptyState title="No notes for this stream." />}
        {!!notes.data?.length && (
          <Table caption="Notes" head={['Title', 'Lang', 'Status', 'Version', 'Updated']}>
            {notes.data.map((n) => <tr key={n.id}><Td><Link className="text-indigo-700 underline dark:text-indigo-300" to={`/notes/${n.id}?stream=${streamId}`}>{n.title}</Link>{n.is_synthetic && <> <Badge>SYNTHETIC</Badge></>}</Td><Td>{n.language}</Td><Td><Badge>{n.status}</Badge></Td><Td>v{n.version}</Td><Td>{fmtDate(n.updated_at)}</Td></tr>)}
          </Table>
        )}
      </Card></div>
    </>
  );
}
