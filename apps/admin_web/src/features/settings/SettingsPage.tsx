import { useState } from 'react';
import { useQuery } from '@tanstack/react-query';
import { supabase } from '../../lib/supabase';
import { q, rpc } from '../../lib/api';
import { fmtDate } from '../../lib/i18n';
import type { AdminRole } from '../../lib/roles';
import { Button, Card, EmptyState, ErrorState, Field, Loading, PageHeader, ReasonDialog, Select, Table, Td } from '../../components/ui';

interface Grant { id: string; user_id: string; role: AdminRole; granted_at: string; granted_by: string | null; revoked_at: string | null; reason: string | null }
interface Setting { key: string; value: unknown; description: string | null; updated_at: string }
const ROLES: AdminRole[] = ['SUPER_ADMIN', 'CONTENT_ADMIN', 'REVIEWER', 'SUPPORT_ADMIN'];

export function SettingsPage() {
  const grants = useQuery({ queryKey: ['grants'], queryFn: () => q<Grant[]>(supabase.from('user_roles').select('*').order('granted_at', { ascending: false })) });
  const settings = useQuery({ queryKey: ['settings'], queryFn: () => q<Setting[]>(supabase.from('app_settings').select('*').order('key')) });
  const [grant, setGrant] = useState({ user_id: '', role: 'REVIEWER' as AdminRole });
  const [pending, setPending] = useState<null | { kind: 'grant' } | { kind: 'revoke'; g: Grant } | { kind: 'setting'; key: string; value: string }>(null);
  return (
    <>
      <PageHeader title="Settings & Admin Roles" description="Only super admins can grant or revoke roles. Users must first sign up; grant roles by their internal user ID." />
      <div className="space-y-4">
        <Card title="Grant a role">
          <form className="grid gap-3 sm:grid-cols-3 sm:items-end" onSubmit={(e) => { e.preventDefault(); setPending({ kind: 'grant' }); }}>
            <Field label="User ID" required pattern="[0-9a-fA-F-]{36}" value={grant.user_id} onChange={(e) => setGrant({ ...grant, user_id: e.target.value })} />
            <Select label="Role" value={grant.role} onChange={(e) => setGrant({ ...grant, role: e.target.value as AdminRole })} options={ROLES.map((r) => ({ value: r, label: r }))} />
            <Button type="submit">Grant…</Button>
          </form>
        </Card>
        <Card title="Role grants">
          {grants.isLoading && <Loading />}
          {grants.error && <ErrorState error={grants.error} />}
          {grants.data?.length === 0 && <EmptyState title="No grants." />}
          {!!grants.data?.length && (
            <Table caption="Role grants" head={['User', 'Role', 'Granted', 'Revoked', 'Reason', '']}>
              {grants.data.map((g) => (
                <tr key={g.id}><Td className="font-mono text-xs">{g.user_id}</Td><Td>{g.role}</Td><Td>{fmtDate(g.granted_at)}</Td><Td>{fmtDate(g.revoked_at)}</Td><Td>{g.reason}</Td>
                  <Td>{!g.revoked_at && <Button variant="ghost" onClick={() => setPending({ kind: 'revoke', g })}>Revoke</Button>}</Td></tr>
              ))}
            </Table>
          )}
        </Card>
        <Card title="Platform settings">
          {settings.data?.map((s) => <SettingRow key={s.key} s={s} onSave={(value) => setPending({ kind: 'setting', key: s.key, value })} />)}
        </Card>
      </div>
      <ReasonDialog open={!!pending} title={pending?.kind === 'grant' ? `Grant ${grant.role}` : pending?.kind === 'revoke' ? `Revoke ${pending.g.role}` : 'Change setting'} danger={pending?.kind === 'revoke'}
        onCancel={() => setPending(null)}
        onConfirm={async (reason) => {
          if (pending?.kind === 'grant') await rpc('admin_grant_role', { p_user_id: grant.user_id, p_role: grant.role, p_reason: reason });
          if (pending?.kind === 'revoke') await rpc('admin_revoke_role', { p_user_id: pending.g.user_id, p_role: pending.g.role, p_reason: reason });
          if (pending?.kind === 'setting') await rpc('admin_set_setting', { p_key: pending.key, p_value: JSON.parse(pending.value), p_reason: reason });
          setPending(null); void grants.refetch(); void settings.refetch();
        }} />
    </>
  );
}

function SettingRow({ s, onSave }: { s: Setting; onSave: (v: string) => void }) {
  const [v, setV] = useState(JSON.stringify(s.value));
  let valid = true; try { JSON.parse(v); } catch { valid = false; }
  return (
    <form className="mb-3 grid gap-2 sm:grid-cols-[1fr_auto] sm:items-end" onSubmit={(e) => { e.preventDefault(); onSave(v); }}>
      <Field label={s.key} hint={s.description ?? undefined} value={v} onChange={(e) => setV(e.target.value)} error={valid ? undefined : 'Invalid JSON'} />
      <Button type="submit" variant="secondary" disabled={!valid || v === JSON.stringify(s.value)}>Save…</Button>
    </form>
  );
}
