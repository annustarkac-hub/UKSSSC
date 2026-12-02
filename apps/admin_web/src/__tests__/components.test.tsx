import { describe, expect, it, vi } from 'vitest';
import { render, screen } from '@testing-library/react';
import { MemoryRouter, Route, Routes } from 'react-router-dom';
import type { AdminRole } from '../lib/roles';

let authState: { session: unknown; roles: AdminRole[]; loading: boolean } = { session: null, roles: [], loading: false };
vi.mock('../lib/auth', () => ({ useAuth: () => ({ ...authState, error: null, refreshRoles: vi.fn(), signOut: vi.fn() }) }));
vi.mock('../lib/supabase', () => ({ supabase: {} }));

import { RequireAdmin } from '../app/guards';
import { Layout } from '../app/Layout';
import { DashboardBody, type Metrics } from '../features/dashboard/DashboardPage';

const guarded = () => render(
  <MemoryRouter initialEntries={['/']}>
    <Routes>
      <Route path="/login" element={<p>login page</p>} />
      <Route path="/" element={<RequireAdmin><p>secret admin</p></RequireAdmin>} />
    </Routes>
  </MemoryRouter>,
);

describe('route guards', () => {
  it('redirects anonymous users to login', () => {
    authState = { session: null, roles: [], loading: false };
    guarded();
    expect(screen.getByText('login page')).toBeInTheDocument();
  });
  it('blocks signed-in users without an admin role', () => {
    authState = { session: { user: {} }, roles: [], loading: false };
    guarded();
    expect(screen.getByRole('alert')).toHaveTextContent('Not authorized');
    expect(screen.queryByText('secret admin')).toBeNull();
  });
  it('allows admins', () => {
    authState = { session: { user: {} }, roles: ['REVIEWER'], loading: false };
    guarded();
    expect(screen.getByText('secret admin')).toBeInTheDocument();
  });
});

describe('navigation by role', () => {
  it('support admins do not see content or super-admin areas', () => {
    authState = { session: { user: { email: 'x' } }, roles: ['SUPPORT_ADMIN'], loading: false };
    render(<MemoryRouter><Layout /></MemoryRouter>);
    expect(screen.getByRole('link', { name: 'Student Management' })).toBeInTheDocument();
    expect(screen.queryByRole('link', { name: 'Question Bank' })).toBeNull();
    expect(screen.queryByRole('link', { name: 'Audit Log' })).toBeNull();
    expect(screen.queryByRole('link', { name: 'Bulk Import' })).toBeNull();
  });
  it('content admins see import but not roles', () => {
    authState = { session: { user: { email: 'x' } }, roles: ['CONTENT_ADMIN'], loading: false };
    render(<MemoryRouter><Layout /></MemoryRouter>);
    expect(screen.getByRole('link', { name: 'Bulk Import' })).toBeInTheDocument();
    expect(screen.queryByRole('link', { name: 'Settings & Roles' })).toBeNull();
  });
});

describe('dashboard', () => {
  it('shows real zeros and explicit empty states, never sample data', () => {
    const m: Metrics = {
      range: { from: '2026-11-01T00:00:00Z', to: '2026-12-01T00:00:00Z' }, refreshed_at: '2026-12-01T10:00:00Z',
      registered_students: 0, active_students: 0, attempts_by_stream: [], verified_questions: [],
      needs_review: { questions_in_review: 0 }, open_reports: 0, generation_failures: 0,
    };
    render(<DashboardBody m={m} />);
    expect(screen.getByText('No attempts in this range.')).toBeInTheDocument();
    expect(screen.getByText('No verified content available.')).toBeInTheDocument();
    expect(screen.getAllByText('0').length).toBeGreaterThanOrEqual(4);
    expect(screen.getByText(/refreshed/)).toBeInTheDocument();
  });
});
