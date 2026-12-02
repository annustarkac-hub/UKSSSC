import type { ReactNode } from 'react';
import { Navigate, useLocation } from 'react-router-dom';
import { useAuth } from '../lib/auth';
import { can, type Capability } from '../lib/roles';
import { Loading } from '../components/ui';

/** Route guard. Convenience only: the database enforces every permission. */
export function RequireAdmin({ children }: { children: ReactNode }) {
  const { session, roles, loading } = useAuth();
  const loc = useLocation();
  if (loading) return <Loading label="Checking session…" />;
  if (!session) return <Navigate to="/login" replace state={{ from: loc.pathname }} />;
  if (!can.anyAdmin(roles)) return <NotAuthorized />;
  return <>{children}</>;
}

export function RequireCap({ cap, children }: { cap: Capability; children: ReactNode }) {
  const { roles } = useAuth();
  if (!can[cap](roles)) return <NotAuthorized />;
  return <>{children}</>;
}

export function NotAuthorized() {
  const { signOut } = useAuth();
  return (
    <div role="alert" className="mx-auto mt-16 max-w-md rounded-lg border border-amber-300 bg-amber-50 p-6 text-amber-950">
      <h1 className="text-lg font-semibold">Not authorized</h1>
      <p className="mt-2 text-sm">Your account has no admin role for this area. Roles are granted by a super admin and checked by the server.</p>
      <button className="mt-4 text-sm underline" onClick={() => void signOut()}>Sign out</button>
    </div>
  );
}
