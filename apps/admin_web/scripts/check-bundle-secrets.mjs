// Fails the build if anything that looks like a server secret ends up in dist/.
import { readdirSync, readFileSync, statSync } from 'node:fs';
import { join } from 'node:path';

const banned = [/service_role/i, /SUPABASE_SERVICE_ROLE_KEY/, /sb_secret_/];
const files = [];
const walk = (d) => readdirSync(d).forEach((f) => { const p = join(d, f); statSync(p).isDirectory() ? walk(p) : files.push(p); });
walk('dist');
let bad = 0;
for (const f of files) {
  const text = readFileSync(f, 'utf8');
  for (const re of banned) if (re.test(text)) { console.error(`secret-like token ${re} in ${f}`); bad++; }
  // JWTs whose payload declares the service_role
  for (const m of text.matchAll(/eyJ[\w-]+\.([\w-]+)\.[\w-]+/g)) {
    try { if (Buffer.from(m[1], 'base64url').toString().includes('service_role')) { console.error(`service-role JWT in ${f}`); bad++; } } catch { /* not a jwt */ }
  }
}
if (bad) process.exit(1);
console.log(`checked ${files.length} files: no server secrets found`);
