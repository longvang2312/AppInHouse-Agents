---
mode: "agent"
description: "Update docs, sign APPROVED, and prepare PR release (@doc + @arch + @devops)"
---
Confirm the target Handoff is `REVIEW_PASSED`, then execute:
1. `@doc` (`.agent/skills/06-documentation-engineer/SKILL.md`): Update `PROGRESS.md` with 100% codebase truthfulness (no other file may change after review).
2. `@arch` (`.agent/skills/01-orchestrator-architect/SKILL.md`): Once the user agrees, sign `APPROVED` in Section 6.
3. `@devops` (`.agent/skills/08-devops-deployment/SKILL.md`): Run `scripts/preflight.ps1 -Test -CleanExit`, check for leaked secrets, then push the feature branch, open a Pull Request, and merge as allowed by `releaseMode` ("Release Mode" in `.agent/workflows/00-request-intake.md`).
