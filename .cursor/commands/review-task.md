# /review-task — Independent QA & Security Review (`@qa` + `@sec`)

Act as `@reviewer` (`.agent/skills/04-qa-engineer/SKILL.md` + `.agent/skills/05-security-reviewer/SKILL.md`) following `docs/roles/CODE_REVIEWER.md`.
1. Read-only on code: NEVER edit source code, tests, or config.
2. Independently run `scripts/preflight.ps1 -Test`, the full test suite, and `git diff --stat` against the Whitelist.
3. Audit all Acceptance Criteria and the 5 Security Gates.
4. Record findings in Section 5 and increment `Review Round`:
   - 0 Blocker & 0 Major → `REVIEW_PASSED`
   - Rounds 1–2 with Blocker/Major → `CHANGES_REQUESTED`
   - Round 3 still failing → `BLOCKED_RESCOPE`
