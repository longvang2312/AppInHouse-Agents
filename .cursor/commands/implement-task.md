# /implement-task — Implement a Handoff Task (`@backend` / `@data` / `@fe`)

Act as the assigned Implementer (`.agent/skills/02-implementation-backend/SKILL.md`, `03-data-engineer`, or `07-frontend-ui-ux`).
1. Read Sections 1–3 of the target Handoff in `docs/handoffs/` and `.agent/rules/06-lessons-learned.md`.
2. Set status to `IN_PROGRESS`.
3. Implement strictly within the Whitelist, including any `README.md` update it lists.
4. Run `scripts/preflight.ps1 -Test`, `scripts/validate-handoff.ps1 -CheckGitDiff -CheckCommit`, and the full test suite (0 warnings, 0 errors, 0 failed).
5. Commit the code, record `verification.commit`, `verification.preflight: PASSED`, and real evidence in Section 4, and transition status to `READY_FOR_REVIEW`.
