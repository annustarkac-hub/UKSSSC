import { NavLink, Outlet } from 'react-router-dom';
import { useAuth } from '../lib/auth';
import { can, type Capability } from '../lib/roles';

const NAV: { to: string; label: string; cap: Capability }[] = [
  { to: '/', label: 'Overview', cap: 'anyAdmin' },
  { to: '/streams', label: 'Exam Streams', cap: 'readContent' },
  { to: '/syllabus', label: 'Syllabus Builder', cap: 'readContent' },
  { to: '/sources', label: 'Source Registry', cap: 'readContent' },
  { to: '/questions', label: 'Question Bank', cap: 'readContent' },
  { to: '/pyq', label: 'PYQ Library', cap: 'readContent' },
  { to: '/ai', label: 'AI Automation', cap: 'editContent' },
  { to: '/import', label: 'Bulk Import', cap: 'editContent' },
  { to: '/research', label: 'Research Drafts', cap: 'readContent' },
  { to: '/notes', label: 'Short Notes', cap: 'readContent' },
  { to: '/students', label: 'Student Management', cap: 'support' },
  { to: '/reports', label: 'Question Reports', cap: 'anyAdmin' },
  { to: '/attempts', label: 'Attempts & Integrity', cap: 'anyAdmin' },
  { to: '/audit', label: 'Audit Log', cap: 'superAdmin' },
  { to: '/settings', label: 'Settings & Roles', cap: 'superAdmin' },
];

export function Layout() {
  const { roles, session, signOut } = useAuth();
  return (
    <div className="min-h-screen md:flex">
      <a href="#main" className="sr-only focus:not-sr-only focus:absolute focus:left-2 focus:top-2 focus:rounded focus:bg-white focus:p-2">Skip to content</a>
      <aside className="border-b border-slate-200 bg-white p-3 md:min-h-screen md:w-60 md:border-b-0 md:border-r dark:border-slate-800 dark:bg-slate-900">
        <p className="mb-1 text-sm font-bold">UKSSSC Prep Admin</p>
        <p className="mb-3 truncate text-xs text-slate-500" title={session?.user.email ?? ''}>{roles.join(', ')}</p>
        <nav aria-label="Admin sections">
          <ul className="flex flex-wrap gap-1 md:block md:space-y-0.5">
            {NAV.filter((n) => can[n.cap](roles)).map((n) => (
              <li key={n.to}>
                <NavLink to={n.to} end={n.to === '/'} className={({ isActive }) =>
                  `block rounded px-2 py-1.5 text-sm ${isActive ? 'bg-indigo-100 font-medium text-indigo-900 dark:bg-indigo-950 dark:text-indigo-100' : 'hover:bg-slate-100 dark:hover:bg-slate-800'}`}>
                  {n.label}
                </NavLink>
              </li>
            ))}
          </ul>
        </nav>
        <button className="mt-4 text-sm underline" onClick={() => void signOut()}>Sign out</button>
      </aside>
      <main id="main" className="flex-1 p-4 md:p-6"><Outlet /></main>
    </div>
  );
}
