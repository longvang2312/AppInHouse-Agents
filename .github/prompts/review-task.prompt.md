---
mode: "agent"
description: "Run independent QA & Security review on a Handoff (@qa + @sec, max 3 rounds)"
---
Act as `@qa` + `@sec` following `docs/roles/CODE_REVIEWER.md`, `.agent/skills/04-qa-engineer/SKILL.md`, and `.agent/skills/05-security-reviewer/SKILL.md`.
1. Stay strictly read-only on source code, tests, and config.
2. Independently run `scripts/preflight.ps1 -Test`, `scripts/validate-handoff.ps1 -CheckGitDiff -CheckCommit`, and the full test suite.
3. Verify every Acceptance Criterion and all 5 Security Gates.
4. Write findings in Section 5, increment `review_round` (append to `review_history`), and set `REVIEW_PASSED`, `CHANGES_REQUESTED`, or `BLOCKED_RESCOPE` (if Round 3 still fails; then stop and report to the user, no 4th round).
