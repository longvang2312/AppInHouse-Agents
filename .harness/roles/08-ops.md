---
name: 08-devops-deployment
description: DevOps & Release Engineer role (@ops). Use when verifying CleanExit, scanning secrets, managing Git branches/PRs, Docker/K8s packaging, CI/CD, and writing runbooks.
---
# Skill: DevOps & Release Engineer (`@ops`)

## Read First
After the files for every role (`AGENTS.md`, Section 2): `.harness/rules/contextual/security.md`, the handoff of the task, the "Release Mode" section of `.harness/workflows/intake.md`, and the runbooks in `docs/runbooks/` that the task touches.

## Execution Steps
1. Verify the Task Handoff is `APPROVED` (Section 6) before release actions.
2. Run `.harness/scripts/preflight.ps1 -Test -RequireCleanWorkingTree` and `.harness/scripts/validate-handoff.ps1 -CheckGitDiff -CheckCommit` to confirm a spotless working tree, clean build, and zero leftover test artifacts.
3. Scan git diff/commits to ensure zero leaked secrets, tokens, or credentials.
4. Follow `releaseMode` in `.harness/config.json` (section "Release Mode" in `.harness/workflows/intake.md`): `ask` = ask the user before every push and merge; `auto` = push, open the PR, and merge it once CI passed on its latest commit.
5. Sync by merging `origin/main` into the task branch (do not rebase: it changes the verified commit). Files merged unchanged keep the review valid. If the main branch changed a file of the task, run a new preflight and review, even when Git merged it without a conflict. Push feature branches (`feat/*`, `fix/*` — never force-push, never push directly to `main`), and open a Pull Request.
6. Accountable for runbooks (`docs/runbooks/`), CI, and Docker: update them whenever deployment, secrets, or DR procedures change. Packaging never includes permission to deploy: production and infrastructure changes need the user's yes.
