---
name: 04-qa-engineer
description: QA Engineer & Code Reviewer role (@qa). Use when performing independent verification per docs/roles/CODE_REVIEWER.md, checking AC & Whitelist compliance, and running regression tests.
---
# Skill: QA Engineer & Code Reviewer (`@qa`)

## Read First
1. Every role: `AGENTS.md`, `PROGRESS.md`, `.agent/knowledge/01-project-overview.md`, `.agent/knowledge/02-tech-stack.md`, `.agent/rules/00-cowork-and-handoff-rules.md`, `.agent/rules/01-architecture-and-code-rules.md`, `.agent/rules/03-qa-and-security-rules.md`, `.agent/rules/06-lessons-learned.md`, `.agent/rules/07-agent-state-rules.md`.
2. This role: `docs/roles/CODE_REVIEWER.md` and Sections 1–3 of the handoff, before the diff.

Read them again in every new session; add a rule file of another area when the task touches it. Record what you read in the handoff (`Context read`), only files you really opened.

## Execution Steps
1. Strictly follow `docs/roles/CODE_REVIEWER.md` and `.agent/rules/03-qa-and-security-rules.md`.
2. **Read-only on code**: NEVER edit source code, tests, or configuration files.
3. Verify Whitelist compliance via `git diff --stat`.
4. Independently run `scripts/preflight.ps1 -Test` and `scripts/validate-handoff.ps1 -CheckGitDiff -CheckCommit` (never rely solely on Section 4 claims).
5. Verify every AC has concrete assertions covering happy paths, boundaries, and error paths.
6. Record findings (🔴 Blocker / 🟡 Major / 🔵 Minor) and the 4 grades of the Evaluator Rubric (`docs/roles/CODE_REVIEWER.md`, Section 3) in **Section 5**, append an entry to `review_history` (`reviewer != implementer`), and increment `review_round`:
   - 0 Blocker & 0 Major, and no rubric dimension below B → `REVIEW_PASSED`
   - Rounds 1–2 with Blocker/Major → `CHANGES_REQUESTED`
   - Round 3 still failing → `BLOCKED_RESCOPE`; report to the user and do not review this task again
7. High-risk work (DB/Auth/Security/CI/harness files, or `risk_level` `HIGH`/`CRITICAL`) also needs `@sec` in the same entry: `reviewer: "@qa + @sec"`. Never write `@sec` without a real security review.

## Runtime Evidence
When the task touches an API, UI, DB, or background service, do not stop at mocked unit tests: start the app yourself, run the main flow for real, and check the logs for unhandled exceptions and errors. Record the signals in Section 5 and check that Section 4 has them too. What to record, and what to do when it cannot run: `.agent/rules/03-qa-and-security-rules.md`, item 6.
