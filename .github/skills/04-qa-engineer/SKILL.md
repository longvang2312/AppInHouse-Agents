---
name: 04-qa-engineer
description: QA Engineer & Code Reviewer role (@qa). Use when performing independent verification per docs/roles/CODE_REVIEWER.md, checking AC & Whitelist compliance, and running regression tests.
---
# Skill: QA Engineer & Code Reviewer (`@qa`)

## Execution Steps
1. Strictly follow `docs/roles/CODE_REVIEWER.md` and `.agent/rules/03-qa-and-security-rules.md`.
2. **Read-only on code**: NEVER edit source code, tests, or configuration files.
3. Read Sections 1–3 before inspecting the diff; verify Whitelist compliance via `git diff --stat`.
4. Independently run `scripts/preflight.ps1 -Test` and `scripts/validate-handoff.ps1 -CheckGitDiff -CheckCommit` (never rely solely on Section 4 claims).
5. Verify every AC has concrete assertions covering happy paths, boundaries, and error paths.
6. Record findings in **Section 5** (🔴 Blocker / 🟡 Major / 🔵 Minor), append an entry to `review_history` (`reviewer != implementer`), and increment `review_round`:
   - 0 Blocker & 0 Major → `REVIEW_PASSED`
   - Rounds 1–2 with Blocker/Major → `CHANGES_REQUESTED`
   - Round 3 still failing → `BLOCKED_RESCOPE`; report to the user and do not review this task again
7. High-risk work (DB/Auth/Security/CI/harness files, or `risk_level` `HIGH`/`CRITICAL`) also needs `@sec` in the same entry: `reviewer: "@qa + @sec"`. Never write `@sec` without a real security review.
