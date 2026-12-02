import { useState } from 'react';
import { Navigate } from 'react-router-dom';
import { supabase } from '../../lib/supabase';
import { useAuth } from '../../lib/auth';
import { Button, Field } from '../../components/ui';

export function LoginPage() {
  const { session } = useAuth();
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [busy, setBusy] = useState(false);
  const [msg, setMsg] = useState<{ kind: 'error' | 'info'; text: string } | null>(null);
  if (session) return <Navigate to="/" replace />;

  return (
    <main className="mx-auto mt-16 max-w-sm rounded-lg border border-slate-200 bg-white p-6 shadow-sm dark:border-slate-800 dark:bg-slate-900">
      <h1 className="text-lg font-semibold">Admin sign in</h1>
      <p className="mt-1 text-sm text-slate-600 dark:text-slate-400">Access requires an admin role granted by a super admin.</p>
      <Button className="mt-4 w-full" busy={busy} onClick={async () => {
        setBusy(true); setMsg(null);
        const { error } = await supabase.auth.signInWithOAuth({ provider: 'google', options: { redirectTo: window.location.origin, queryParams: { prompt: 'select_account' } } });
        if (error) { setBusy(false); setMsg({ kind: 'error', text: 'Google sign-in could not be started.' }); }
      }}>Continue with Google</Button>
      <p className="mt-2 text-xs text-slate-500">Signing in does not grant admin access; a super admin must assign a role.</p>
      <div className="my-4 border-t border-slate-200 dark:border-slate-800" />
      <form className="space-y-3" onSubmit={async (e) => {
        e.preventDefault(); setBusy(true); setMsg(null);
        const { error } = await supabase.auth.signInWithPassword({ email, password });
        setBusy(false);
        if (error) setMsg({ kind: 'error', text: 'Sign-in failed. Check your email and password.' });
      }}>
        <Field label="Email" type="email" autoComplete="username" required value={email} onChange={(e) => setEmail(e.target.value)} />
        <Field label="Password" type="password" autoComplete="current-password" required value={password} onChange={(e) => setPassword(e.target.value)} />
        <Button type="submit" busy={busy} className="w-full">Sign in</Button>
        <Button variant="ghost" className="w-full" disabled={!email || busy} onClick={async () => {
          setBusy(true);
          const { error } = await supabase.auth.signInWithOtp({ email, options: { shouldCreateUser: false, emailRedirectTo: window.location.origin } });
          setBusy(false);
          setMsg(error ? { kind: 'error', text: 'Could not send the sign-in link.' } : { kind: 'info', text: 'If this account exists, a sign-in link has been emailed.' });
        }}>Email me a sign-in link instead</Button>
      </form>
      {msg && <p role={msg.kind === 'error' ? 'alert' : 'status'} className={`mt-3 text-sm ${msg.kind === 'error' ? 'text-red-700' : 'text-slate-700'}`}>{msg.text}</p>}
    </main>
  );
}
