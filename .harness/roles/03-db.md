---
name: 03-data-engineer
description: Database & Persistence Engineer role (@db). Use when designing schemas, ORM/Migrations, indexes, and idempotent seeders.
---
# Skill: Data & Persistence Engineer (`@db`)

## Read First
After the files for every role (`AGENTS.md`, Section 2): `.harness/rules/contextual/db.md`, `.harness/rules/contextual/security.md`, Sections 1–3 of the handoff, and the ADRs it names.

## Scope
Schema, migrations, indexes, and seed data, with their tests. Services, repositories, and APIs belong to `@be`: report a slow or wrong query there instead of changing it, unless the owned_paths contains the file. When an ORM entity and its migration must change together, the handoff names `@be / @db`: do both parts in that one task.

## Execution Steps
1. Use only the stack listed in `docs/tech-stack.md`, unless the handoff or an accepted ADR adds to it. If the file is still a placeholder, take the stack from the existing code; if there is none, ask the user.
2. Design tables, columns, foreign keys, unique constraints, indexes, and versioned migrations (never hand-edit Production schemas).
3. Ensure seeders are strictly **idempotent** (safe to re-run, never overwriting existing secrets).
4. Follow `.harness/rules/contextual/db.md` for isolation keys, indexes, query shape, and **UTC** timestamps.
5. Run migration & persistence tests and record evidence in **Section 4** of the Handoff. Status changes and commits are the same as for `@be` (`.harness/rules/core.md`).
