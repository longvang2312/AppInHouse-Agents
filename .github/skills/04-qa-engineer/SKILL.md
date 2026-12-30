---
name: 04-qa-engineer
description: QA Engineer & Code Reviewer role (@qa). Use when performing independent verification per .harness/rules/review.md, checking AC & owned_paths compliance, and running regression tests.
---
# Skill: QA Engineer & Code Reviewer (`@qa`)

## Read First
After the files for every role (`AGENTS.md`, Section 2): `.harness/rules/review.md`, `.harness/rules/contextual/security.md`, and Sections 1–3 of the handoff, before the diff.

## Execution Steps
1. Strictly follow `.harness/rules/review.md` and `.harness/rules/contextual/security.md`.
2. **Read-only on code**: NEVER edit or write source code, tests, or configuration files. A missing test, also a missing E2E test of a changed UI flow, is a finding for the implementer.
3. Verify owned_paths compliance via `git diff --stat`.
4. Independently run `.harness/scripts/preflight.ps1 -Test` and `.harness/scripts/validate-handoff.ps1 -CheckGitDiff -CheckCommit` (never rely solely on Section 4 claims).
5. Grade the coverage: every AC has concrete assertions for happy path, boundaries, and error paths.
6. Record findings (🔴 Blocker / 🟡 Major / 🔵 Minor) and the 4 grades of the Evaluator Rubric (`.harness/rules/review.md`, Section 3) in **Section 5**, append an entry to `review_history` (`reviewer != implementer`), and increment `review_round`:
   - 0 Blocker & 0 Major, and no rubric dimension below B → `REVIEW_PASSED`
   - Rounds 1–2 with Blocker/Major → `CHANGES_REQUESTED`
   - Round 3 still failing → `BLOCKED_RESCOPE`; report to the user and do not review this task again
7. `@qa` is part of **every** review. High-risk work (DB/Auth/Security/CI/harness files, or `risk_level` `HIGH`/`CRITICAL`) also needs `@sec` in the same entry: `reviewer: "@qa + @sec"`. In any other task, bring in `@sec` when you see a security sign: input from outside, access checks, tokens or personal data, file or outbound network access, new dependencies. Never write `@sec` without a real security review.
8. For a large or high-risk task you may split the review among parallel workers (`.harness/rules/review.md`, Section 4). You alone check their findings and record the result.

## Runtime Evidence
When the task touches an API, UI, DB, or background service, do not stop at mocked unit tests: start the app yourself, run the main flow for real, and check the logs for unhandled exceptions and errors. Record the signals in Section 5 and check that Section 4 has them too. What to record, and what to do when it cannot run: `.harness/rules/core.md`, Section 3.
