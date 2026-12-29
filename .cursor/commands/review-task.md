# /review-task — Independent QA & Security Review (`@qa` + `@sec`)

Act as `@qa` + `@sec` (`.agent/skills/04-qa-engineer/SKILL.md` + `.agent/skills/05-security-reviewer/SKILL.md`) following `docs/roles/CODE_REVIEWER.md`.
1. Read-only on code: NEVER edit source code, tests, or config.
2. Independently run `scripts/preflight.ps1 -Test`, `scripts/validate-handoff.ps1 -CheckGitDiff -CheckCommit`, and the full test suite.
3. Audit all Acceptance Criteria and the 5 Security Gates.
4. Record findings in Section 5 and increment `review_round` (append to `review_history`):
   - 0 Blocker & 0 Major → `REVIEW_PASSED`
   - Rounds 1–2 with Blocker/Major → `CHANGES_REQUESTED`
   - Round 3 still failing → `BLOCKED_RESCOPE`, then stop and report to the user (no 4th round)
