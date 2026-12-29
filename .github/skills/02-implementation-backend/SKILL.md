---
name: 02-implementation-backend
description: Backend Developer role (@be). Use when implementing business logic, APIs, SDKs, bug fixes, and Unit/Integration tests strictly within a Handoff Whitelist.
---
# Skill: Backend Implementation Agent (`@be`)

## Read First
1. Every role: `AGENTS.md`, `PROGRESS.md`, `.agent/knowledge/01-project-overview.md`, `.agent/knowledge/02-tech-stack.md`, `.agent/rules/00-cowork-and-handoff-rules.md`, `.agent/rules/01-architecture-and-code-rules.md`, `.agent/rules/03-qa-and-security-rules.md`, `.agent/rules/06-lessons-learned.md`, `.agent/rules/07-agent-state-rules.md`.
2. This role: Sections 1–3 of the handoff and the ADRs it names.

Read them again in every new session; add a rule file of another area when the task touches it. Record what you read in the handoff (`Context read`), only files you really opened.

## Execution Steps
1. Use only the stack listed in `.agent/knowledge/02-tech-stack.md`, unless the handoff or an accepted ADR adds to it. If the file is still a placeholder, take the stack from the existing code; if there is none, ask the user.
2. Set Handoff status to `IN_PROGRESS` and commit it before editing code.
3. Implement code and tests **strictly inside the Whitelist (Section 2)**. Escalate to `@arch` before touching out-of-scope files.
4. Run `scripts/preflight.ps1 -Test` and `scripts/validate-handoff.ps1 -CheckGitDiff -CheckCommit` — require **0 warnings, 0 errors, 0 failed, 0 skipped**.
5. Commit verified code, record `verification.commit`, `verification.preflight: PASSED`, and actual evidence in **Section 4**, then commit the handoff and set status to `READY_FOR_REVIEW`.
6. On `CHANGES_REQUESTED`, address every finding ID, log "Fix Round X" in Section 4, re-run full build & tests, and return to `READY_FOR_REVIEW`.
