# /release-task — Document, Sign Off, and Release (`@doc` + `@arch` + `@devops`)

Confirm the target Handoff is `REVIEW_PASSED`:
1. `@doc` (`.agent/skills/06-documentation-engineer/SKILL.md`): Update `README.md` (if needed) and `PROGRESS.md` truthfully against the codebase.
2. `@arch` (`.agent/skills/01-orchestrator-architect/SKILL.md`): Sign `APPROVED` in Section 6.
3. `@devops` (`.agent/skills/08-devops-deployment/SKILL.md`): Run `scripts/preflight.ps1 -Test -CleanExit`, verify zero leaked secrets, push the feature branch, and open a PR using `.github/PULL_REQUEST_TEMPLATE.md`.
