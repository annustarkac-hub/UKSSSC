import { useState } from 'react';
import { useQuery } from '@tanstack/react-query';
import { supabase } from '../../lib/supabase';
import { callFunction, q } from '../../lib/api';
import { fmtDate } from '../../lib/i18n';
import { Badge, Button, Card, EmptyState, ErrorState, Field, Loading, PageHeader, ReasonDialog, Table, Td } from '../../components/ui';

interface StudentRow { id: string; display_name: string; district: string | null; suspended_at: string | null; created_at: string; stream_count: number; attempt_count: number; last_attempt_at: string | null }

export function StudentsPage() {
  const [term, setTerm] = useState('');
  const [query, setQuery] = useState('');
  const list = useQuery({ queryKey: ['students', query], queryFn: () => q<StudentRow[]>(supabase.rpc('admin_search_students', { p_query: query, p_limit: 100 })) });
  const [action, setAction] = useState<{ s: StudentRow; action: 'SUSPEND' | 'REACTIVATE' | 'REVOKE_SESSIONS' } | null>(null);
  return (
    <>
      <PageHeader title="Student Management" description="Search by name or internal ID. Email and phone are intentionally not shown. Every action requires a reason and is audited." />
      <form className="mb-4 flex max-w-lg items-end gap-2" onSubmit={(e) => { e.preventDefault(); setQuery(term.trim()); }}>
        <div className="flex-1"><Field label="Name or internal ID" type="search" value={term} onChange={(e) => setTerm(e.target.value)} /></div>
        <Button type="submit">Search</Button>
      </form>
      <Card>
        {list.isLoading && <Loading />}
        {list.error && <ErrorState error={list.error} />}
        {list.data?.length === 0 && <EmptyState title="No students found." />}
        {!!list.data?.length && (
          <Table caption="Students" head={['Name', 'Internal ID', 'District', 'Streams', 'Attempts', 'Last attempt', 'Status', 'Actions']}>
            {list.data.map((s) => (
              <tr key={s.id}>
                <Td>{s.display_name}</Td><Td className="font-mono text-xs">{s.id}</Td><Td>{s.district ?? '—'}</Td><Td>{s.stream_count}</Td><Td>{s.attempt_count}</Td><Td>{fmtDate(s.last_attempt_at)}</Td>
                <Td>{s.suspended_at ? <Badge>VOIDED</Badge> : 'active'}</Td>
                <Td>
                  {s.suspended_at ? <Button variant="ghost" onClick={() => setAction({ s, action: 'REACTIVATE' })}>Reactivate</Button>
                    : <Button variant="ghost" onClick={() => setAction({ s, action: 'SUSPEND' })}>Suspend</Button>}
                  <Button variant="ghost" onClick={() => setAction({ s, action: 'REVOKE_SESSIONS' })}>Sign out everywhere</Button>
                </Td>
              </tr>
            ))}
          </Table>
        )}
      </Card>
      <ReasonDialog open={!!action} danger={action?.action === 'SUSPEND'} title={`${action?.action.replace('_', ' ').toLowerCase()} — ${action?.s.display_name}`}
        onCancel={() => setAction(null)}
        onConfirm={async (reason) => { await callFunction('admin-manage-student', { student_id: action!.s.id, action: action!.action, reason }); setAction(null); void list.refetch(); }}>
        {action?.action === 'SUSPEND' && <p className="text-sm">Voids any running attempt, bans sign-in and revokes sessions.</p>}
      </ReasonDialog>
    </>
  );
}
