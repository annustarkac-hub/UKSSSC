# Admin panel (React + TypeScript + Vite + Tailwind)

```bash
cp .env.example .env.local     # VITE_SUPABASE_URL, VITE_SUPABASE_ANON_KEY
npm ci
npm run dev                    # http://localhost:5173
npm run lint && npm run typecheck && npm test && npm run build && npm run check-bundle-secrets
```

Every page reads/writes through Supabase with the signed-in admin's session; route guards and
hidden buttons are conveniences only — PostgreSQL enforces roles. Privileged actions open a
reason dialog; the reason is stored in the audit log.
