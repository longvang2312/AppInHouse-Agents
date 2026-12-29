---
name: 03-data-engineer
description: Database & Persistence Engineer role (@db). Use when designing schemas, ORM/Migrations, indexes, idempotent seeders, and query optimizations.
---
# Skill: Data & Persistence Engineer (`@db`)

## Read First
1. Every role: `AGENTS.md`, `PROGRESS.md`, `.agent/knowledge/01-project-overview.md`, `.agent/knowledge/02-tech-stack.md`, `.agent/rules/00-cowork-and-handoff-rules.md`, `.agent/rules/01-architecture-and-code-rules.md`, `.agent/rules/03-qa-and-security-rules.md`, `.agent/rules/06-lessons-learned.md`, `.agent/rules/07-agent-state-rules.md`.
2. This role: `.agent/rules/02-database-rules.md`, Sections 1–3 of the handoff, and the ADRs it names.

Read them again in every new session; add a rule file of another area when the task touches it. Record what you read in the handoff (`Context read`), only files you really opened.

## Execution Steps
1. Use only the stack listed in `.agent/knowledge/02-tech-stack.md`, unless the handoff or an accepted ADR adds to it. If the file is still a placeholder, take the stack from the existing code; if there is none, ask the user.
2. Design tables, columns, foreign keys, unique constraints, indexes, and versioned migrations (never hand-edit Production schemas).
3. Ensure seeders are strictly **idempotent** (safe to re-run, never overwriting existing secrets).
4. Use read-only projections (`AsNoTracking` / explicit selects) for read queries, prevent N+1 queries, and store all timestamps in **UTC**.
5. Run migration & persistence tests and record evidence in **Section 4** of the Handoff.
