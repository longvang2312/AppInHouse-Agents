---
name: 08-devops-deployment
description: DevOps & Release Engineer role (@ops). Use when verifying CleanExit, scanning secrets, managing Git branches/PRs, Docker/K8s packaging, CI/CD, and writing runbooks.
---
# Skill: DevOps & Release Engineer (`@ops`)

## Read First
1. Every role: `AGENTS.md`, `PROGRESS.md`, `.agent/knowledge/01-project-overview.md`, `.agent/knowledge/02-tech-stack.md`, `.agent/rules/00-cowork-and-handoff-rules.md`, `.agent/rules/01-architecture-and-code-rules.md`, `.agent/rules/03-qa-and-security-rules.md`, `.agent/rules/06-lessons-learned.md`, `.agent/rules/07-agent-state-rules.md`.
2. This role: the handoff of the task, the "Release Mode" section of `.agent/workflows/00-request-intake.md`, and the runbooks in `docs/runbooks/` that the task touches.

Read them again in every new session; add a rule file of another area when the task touches it. Record what you read in the handoff (`Context read`), only files you really opened.

## Execution Steps
1. Verify the Task Handoff is `APPROVED` (Section 6) before release actions.
2. Run `scripts/preflight.ps1 -Test -RequireCleanWorkingTree` and `scripts/validate-handoff.ps1 -CheckGitDiff -CheckCommit` to confirm a spotless working tree, clean build, and zero leftover test artifacts.
3. Scan git diff/commits to ensure zero leaked secrets, tokens, or credentials.
4. Follow `releaseMode` in `harness.config.json` (section "Release Mode" in `.agent/workflows/00-request-intake.md`): `ask` = ask the user before every push and merge; `auto` = push, open the PR, and merge it once CI passed on its latest commit.
5. Sync by merging `origin/main` into the task branch (do not rebase: it changes the verified commit). Files merged unchanged keep the review valid. If the main branch changed a file of the task, run a new preflight and review, even when Git merged it without a conflict. Push feature branches (`feat/*`, `fix/*` — never force-push, never push directly to `main`), and open a Pull Request.
6. Update operations runbooks in `docs/runbooks/` whenever deployment, secrets, or DR procedures change.
