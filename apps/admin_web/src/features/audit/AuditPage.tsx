import { useState } from 'react';
import { useQuery } from '@tanstack/react-query';
import { supabase } from '../../lib/supabase';
import { q } from '../../lib/api';
import { fmtDate } from '../../lib/i18n';
import { Button, Card, EmptyState, ErrorState, Field, Loading, PageHeader, Table, Td } from '../../components/ui';

interface Log { id: number; actor_id: string | null; action: string; entity_type: string; entity_id: string | null; before: unknown; after: unknown; reason: string | null; created_at: string }

export function AuditPage() {
  const [entity, setEntity] = useState('');
  const [entityId, setEntityId] = useState('');
  const [page, setPage] = useState(0);
  const logs = useQuery({ queryKey: ['audit', entity, entityId, page], queryFn: () => {
    let b = supabase.from('audit_logs').select('*').order('id', { ascending: false }).range(page * 100, page * 100 + 99);
    if (entity.trim()) b = b.eq('entity_type', entity.trim());
    if (entityId.trim()) b = b.eq('entity_id', entityId.trim());
    return q<Log[]>(b);
  } });
  return (
    <>
      <PageHeader title="Audit Log" description="Append-only record of every privileged change (actor, entity, before/after, reason). Answer-key values are redacted from log payloads." />
      <div className="mb-3 grid max-w-2xl gap-3 sm:grid-cols-2">
        <Field label="Entity type" value={entity} onChange={(e) => { setEntity(e.target.value); setPage(0); }} hint="e.g. questions, exam_streams, user_roles" />
        <Field label="Entity ID" value={entityId} onChange={(e) => { setEntityId(e.target.value); setPage(0); }} />
      </div>
      <Card actions={<><Button variant="secondary" disabled={page === 0} onClick={() => setPage(page - 1)}>Newer</Button><Button variant="secondary" disabled={(logs.data?.length ?? 0) < 100} onClick={() => setPage(page + 1)}>Older</Button></>}>
        {logs.isLoading && <Loading />}
        {logs.error && <ErrorState error={logs.error} />}
        {logs.data?.length === 0 && <EmptyState title="No audit entries." />}
        {!!logs.data?.length && (
          <Table caption="Audit log" head={['When', 'Actor', 'Action', 'Entity', 'Reason', 'Change']}>
            {logs.data.map((l) => (
              <tr key={l.id}>
                <Td>{fmtDate(l.created_at)}</Td><Td className="font-mono text-xs">{l.actor_id?.slice(0, 8) ?? 'system'}</Td><Td>{l.action}</Td>
                <Td>{l.entity_type}<br /><span className="font-mono text-xs">{l.entity_id?.slice(0, 12)}</span></Td><Td>{l.reason}</Td>
                <Td><details><summary className="cursor-pointer text-xs">diff</summary><pre className="max-h-64 max-w-md overflow-auto whitespace-pre-wrap text-xs">{JSON.stringify({ before: l.before, after: l.after }, null, 1)}</pre></details></Td>
              </tr>
            ))}
          </Table>
        )}
      </Card>
    </>
  );
}
