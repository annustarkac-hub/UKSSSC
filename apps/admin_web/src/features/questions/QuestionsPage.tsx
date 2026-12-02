import { useState } from 'react';
import { Link } from 'react-router-dom';
import { useQuery } from '@tanstack/react-query';
import { supabase } from '../../lib/supabase';
import { q } from '../../lib/api';
import { useAuth } from '../../lib/auth';
import { can } from '../../lib/roles';
import { lt, fmtDate } from '../../lib/i18n';
import { CONTENT_TYPES, type Question } from '../../lib/types';
import { Badge, Card, EmptyState, ErrorState, Field, Loading, PageHeader, Select, Table, Td } from '../../components/ui';
import { StreamPicker, useStreamParam } from '../../components/StreamPicker';

const STATUSES = ['DRAFT', 'IN_REVIEW', 'APPROVED', 'REJECTED', 'RETIRED'];

export function QuestionsPage({ pyqOnly = false }: { pyqOnly?: boolean }) {
  const { roles } = useAuth();
  const [streamId, setStreamId] = useStreamParam();
  const [status, setStatus] = useState(pyqOnly ? '' : 'IN_REVIEW');
  const [ctype, setCtype] = useState(pyqOnly ? 'OFFICIAL_PYQ' : '');
  const [year, setYear] = useState('');
  const [search, setSearch] = useState('');
  const list = useQuery({
    queryKey: ['questions', streamId, status, ctype, year, search],
    enabled: !!streamId,
    queryFn: () => {
      let b = supabase.from('questions').select('*').eq('stream_id', streamId).order(pyqOnly ? 'paper_year' : 'updated_at', { ascending: false }).limit(200);
      if (status) b = b.eq('status', status);
      if (ctype) b = b.eq('content_type', ctype);
      if (year) b = b.eq('paper_year', Number(year));
      if (search.trim()) b = b.or(`question_text->>hi.ilike.%${search.trim().replace(/[%,()]/g, '')}%,question_text->>en.ilike.%${search.trim().replace(/[%,()]/g, '')}%`);
      return q<Question[]>(b);
    },
  });
  return (
    <>
      <PageHeader title={pyqOnly ? 'PYQ Library' : 'Question Bank'}
        description={pyqOnly ? 'Official previous-year questions only, each tied to an official paper, year, shift and question number. Items with unclear reproduction rights cannot be approved.' : 'Questions are served to students only after reviewer approval with complete evidence.'}
        actions={can.editContent(roles) && streamId && <Link className="rounded-md bg-indigo-700 px-3 py-2 text-sm font-medium text-white" to={`/questions/new?stream=${streamId}`}>New question</Link>} />
      <StreamPicker value={streamId} onChange={setStreamId} />
      {streamId && (
        <div className="mt-3 grid gap-3 sm:grid-cols-4">
          <Select label="Status" value={status} onChange={(e) => setStatus(e.target.value)} placeholder="All" options={STATUSES.map((s) => ({ value: s, label: s }))} />
          {!pyqOnly && <Select label="Content type" value={ctype} onChange={(e) => setCtype(e.target.value)} placeholder="All" options={CONTENT_TYPES.map((s) => ({ value: s, label: s }))} />}
          <Field label="Paper year" type="number" value={year} onChange={(e) => setYear(e.target.value)} />
          <Field label="Search text" type="search" value={search} onChange={(e) => setSearch(e.target.value)} />
        </div>
      )}
      <div className="mt-4">
        <Card>
          {!streamId && <EmptyState title="Select a stream." />}
          {list.isLoading && <Loading />}
          {list.error && <ErrorState error={list.error} />}
          {list.data?.length === 0 && <EmptyState title="No questions match these filters." />}
          {!!list.data?.length && (
            <Table caption="Questions" head={pyqOnly ? ['Year / shift / Q#', 'Question', 'Status', 'Updated'] : ['Question', 'Type', 'Status', 'Version', 'Updated']}>
              {list.data.map((x) => (
                <tr key={x.id}>
                  {pyqOnly && <Td>{x.paper_year} / {x.shift ?? '—'} / {x.question_number}</Td>}
                  <Td><Link className="text-indigo-700 underline dark:text-indigo-300" to={`/questions/${x.id}?stream=${streamId}`}>{lt(x.question_text).slice(0, 140) || '(empty)'}</Link>{x.is_synthetic && <> <Badge>SYNTHETIC</Badge></>}</Td>
                  {!pyqOnly && <Td>{x.content_type}</Td>}
                  <Td><Badge>{x.status}</Badge> <Badge>{x.verification_state}</Badge></Td>
                  {!pyqOnly && <Td>v{x.content_version}</Td>}
                  <Td>{fmtDate(x.updated_at)}</Td>
                </tr>
              ))}
            </Table>
          )}
        </Card>
      </div>
    </>
  );
}
