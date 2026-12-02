import { createContext, useContext, useEffect, useState, type ReactNode } from 'react';
import type { Session } from '@supabase/supabase-js';
import { supabase } from './supabase';
import type { AdminRole } from './roles';

interface AuthState {
  session: Session | null;
  roles: AdminRole[];
  loading: boolean;
  error: string | null;
  refreshRoles: () => Promise<void>;
  signOut: () => Promise<void>;
}

const Ctx = createContext<AuthState | null>(null);

export function AuthProvider({ children }: { children: ReactNode }) {
  const [session, setSession] = useState<Session | null>(null);
  const [roles, setRoles] = useState<AdminRole[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  async function loadRoles(s: Session | null) {
    if (!s) { setRoles([]); return; }
    // Display-only: the database re-checks roles on every request.
    const { data, error: e } = await supabase.rpc('my_admin_roles');
    if (e) { setError(e.message); setRoles([]); } else { setError(null); setRoles((data ?? []) as AdminRole[]); }
  }

  useEffect(() => {
    let active = true;
    supabase.auth.getSession().then(async ({ data }) => {
      if (!active) return;
      setSession(data.session);
      await loadRoles(data.session);
      setLoading(false);
    });
    const { data: sub } = supabase.auth.onAuthStateChange((_e, s) => {
      setSession(s);
      void loadRoles(s);
    });
    return () => { active = false; sub.subscription.unsubscribe(); };
  }, []);

  const value: AuthState = {
    session, roles, loading, error,
    refreshRoles: () => loadRoles(session),
    signOut: async () => { await supabase.auth.signOut(); setRoles([]); },
  };
  return <Ctx.Provider value={value}>{children}</Ctx.Provider>;
}

export function useAuth(): AuthState {
  const v = useContext(Ctx);
  if (!v) throw new Error('useAuth outside AuthProvider');
  return v;
}
