import { handle } from './handler.ts';
import { userClient } from '../_shared/supabase.ts';

Deno.serve((req) => handle(req, userClient));
