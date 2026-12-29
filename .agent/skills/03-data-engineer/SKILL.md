---
name: 03-data-engineer
description: Database & Persistence Engineer role (@db). Use when designing schemas, ORM/Migrations, indexes, idempotent seeders, and query optimizations.
---
# Skill: Data & Persistence Engineer (`@db`)

## Execution Steps
1. Read the active Handoff, related ADRs, and `.agent/rules/02-database-rules.md`. Read `.agent/knowledge/02-tech-stack.md` and use only the stack listed there, unless the handoff or an accepted ADR adds to it. If the file is still a placeholder, take the stack from the existing code; if there is none, ask the user.
2. Design tables, columns, foreign keys, unique constraints, indexes, and versioned migrations (never hand-edit Production schemas).
3. Ensure seeders are strictly **idempotent** (safe to re-run, never overwriting existing secrets).
4. Use read-only projections (`AsNoTracking` / explicit selects) for read queries, prevent N+1 queries, and store all timestamps in **UTC**.
5. Run migration & persistence tests and record evidence in **Section 4** of the Handoff.
