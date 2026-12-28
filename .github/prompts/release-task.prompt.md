---
mode: "agent"
description: "Update docs, sign APPROVED, and prepare PR release (@doc + @arch + @devops)"
---
Confirm the target Handoff is `REVIEW_PASSED`, then execute:
1. `@doc` (`.agent/skills/06-documentation-engineer/SKILL.md`): Update `README.md` (if needed) and `PROGRESS.md` with 100% codebase truthfulness.
2. `@arch` (`.agent/skills/01-orchestrator-architect/SKILL.md`): Sign `APPROVED` in Section 6.
3. `@devops` (`.agent/skills/08-devops-deployment/SKILL.md`): Run `scripts/preflight.ps1 -Test -CleanExit`, check for leaked secrets, push the feature branch, and open a Pull Request.
