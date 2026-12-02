# UKSSSC Exam Preparation Platform — Claude Code Project Pack

This package is an implementation-ready product and engineering brief for building:
1. A Flutter Android app for students.
2. A React + TypeScript admin web panel.
3. A Supabase-backed backend, database, authentication, storage and server-side exam logic.
4. A verified-content workflow for syllabus, questions, answer keys, PYQs and short notes.

## Critical truth constraints

- **Do not treat the sample syllabus or pattern supplied in the planning conversation as universally official.** UKSSSC recruitment-specific notifications can differ. Every stream must be configured from its own official notification and supporting documents.
- Never fabricate questions, answers, explanations, PYQ papers, dates, cut-offs, exam duration or marking rules.
- Do not label material “official”, “verified” or “PYQ” without a traceable primary source and an admin verification record.
- Search/research results must enter a draft queue. They must never publish directly to student exams.
- “Different paper for every student” means a separately generated, syllabus-weighted attempt with randomized question and option order. Do not promise zero overlap when the verified pool is small; show a pool sufficiency warning instead.
- A 100% free hosting/backend stack is not a permanent guarantee. Free-tier limits, policies and pricing can change. Build with portable services and document limits.
- Android apps cannot reliably detect every possible cheating technique. Implement reasonable platform-supported controls and describe their limits honestly.

## How to use this pack with Claude Code

1. Create a new empty repository.
2. Copy this folder's Markdown files into `docs/`.
3. Open Claude Code at the repository root.
4. Paste `CLAUDE_CODE_MASTER_PROMPT.md` as the initial task.
5. Ask the agent to complete one phase at a time. Require tests and a concise implementation report before moving to the next phase.
6. Do not ask the agent to invent official content. Load only source-backed content that has been reviewed.

## Document index

| File | Purpose |
|---|---|
| `CLAUDE_CODE_MASTER_PROMPT.md` | Main agent instructions and expected final deliverables |
| `PRODUCT_REQUIREMENTS.md` | Product scope, roles, features and acceptance criteria |
| `OFFICIAL_CONTENT_AND_VERIFICATION.md` | Syllabus/PYQ research and anti-fabrication rules |
| `TECHNICAL_ARCHITECTURE.md` | Recommended stack, components and data flow |
| `DATABASE_SCHEMA.md` | Database entities, constraints, RLS and indexes |
| `EXAM_ENGINE_SPEC.md` | Paper generation, timing, autosave, scoring and result rules |
| `SECURITY_AND_INTEGRITY.md` | Threat model, Android controls and limitations |
| `ADMIN_PANEL_SPEC.md` | Admin workflows and permissions |
| `STUDENT_APP_UX.md` | Screens, navigation and design system |
| `ANALYTICS_AND_NOTES.md` | Performance tracking, notes and offline behavior |
| `API_AND_EDGE_FUNCTIONS.md` | Backend endpoints and contracts |
| `TESTING_AND_ACCEPTANCE.md` | QA strategy and release gates |
| `ROADMAP_AND_DELIVERABLES.md` | Phase-by-phase execution plan |
| `ENVIRONMENT_AND_DEPLOYMENT.md` | Local setup, secrets, CI and deployment |
