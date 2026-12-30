---
mode: "agent"
description: "Update docs, sign APPROVED, and prepare PR release (@doc + @arch + @ops)"
---
Confirm the target Handoff is `REVIEW_PASSED`. For each role below, read `AGENTS.md`, then its skill and every file in its **Read First** section:
1. `@doc` (`.agent/skills/06-documentation-engineer/SKILL.md`): Update `.harness/state/progress.md` truthfully against the codebase (no other file may change after review).
2. `@arch` (`.agent/skills/01-orchestrator-architect/SKILL.md`): Once the user agrees, sign `APPROVED` in Section 6 and commit it.
3. `@ops` (`.agent/skills/08-devops-deployment/SKILL.md`): Run `.harness/scripts/preflight.ps1 -Test -CleanExit`, verify zero leaked secrets, then push the feature branch, open a PR using `.github/PULL_REQUEST_TEMPLATE.md`, and merge as allowed by `releaseMode` ("Release Mode" in `.agent/workflows/00-request-intake.md`).
