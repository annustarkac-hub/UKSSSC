import { handle } from './handler.ts';
import { chat } from '../_shared/llm.ts';
import { serviceClient, userClient } from '../_shared/supabase.ts';
import type { Db } from './handler.ts';

const runtime = (globalThis as { EdgeRuntime?: { waitUntil(p: Promise<unknown>): void } }).EdgeRuntime;

Deno.serve((req) =>
  handle(req, {
    env: Deno.env,
    service: serviceClient() as unknown as Db,
    userRoles: async (r) => {
      if (!r.headers.get('authorization')) return [];
      const { data } = await userClient(r).rpc('my_admin_roles');
      return Array.isArray(data) ? data.map(String) : [];
    },
    chat,
    fetcher: fetch,
    waitUntil: (p) => (runtime ? runtime.waitUntil(p) : void p),
    now: () => Date.now(),
  })
);
