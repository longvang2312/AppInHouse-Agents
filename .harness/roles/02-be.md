---
name: 02-implementation-backend
description: Backend Developer role (@be). Use when implementing business logic, APIs, SDKs, bug fixes, and Unit/Integration tests strictly within a Handoff owned_paths.
---
# Skill: Backend Implementation Agent (`@be`)

## Read First
After the files for every role (`AGENTS.md`, Section 2): `.harness/rules/contextual/security.md`, Sections 1–3 of the handoff and the ADRs it names.

## Scope
Application code: domain, services, repositories, APIs, and SDKs, with their unit and integration tests. Schema, migrations, indexes, and seed data belong to `@db`. When an ORM entity and its migration must change together, the handoff names `@be / @db`: do both parts in that one task, and read `.harness/rules/contextual/db.md` too.

## Execution Steps
1. Use only the stack listed in `docs/tech-stack.md`, unless the handoff or an accepted ADR adds to it. If the file is still a placeholder, take the stack from the existing code; if there is none, ask the user.
2. Set Handoff status to `IN_PROGRESS`, run `.harness/scripts/status.ps1 -UpdateProgress`, and commit both files before editing code.
3. Implement code and tests **strictly inside the owned_paths (Section 2)**. Escalate to `@arch` before touching out-of-scope files.
4. Run `.harness/scripts/preflight.ps1 -Test` and `.harness/scripts/validate-handoff.ps1 -CheckGitDiff -CheckCommit` — require **0 warnings, 0 errors, 0 failed, 0 skipped**.
5. Commit verified code, record `verification.commit`, `verification.preflight: PASSED`, and actual evidence in **Section 4**, set status to `READY_FOR_REVIEW`, run `.harness/scripts/status.ps1 -UpdateProgress`, then commit the handoff and `.harness/state/progress.md` together.
6. On `CHANGES_REQUESTED`, address every finding ID, log "Fix Round X" in Section 4, re-run full build & tests, and return to `READY_FOR_REVIEW` as in steps 4 and 5, including `status.ps1 -UpdateProgress`.
