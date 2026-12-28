---
mode: "agent"
description: "Implement a Task Handoff strictly within its Whitelist (@backend / @data / @fe)"
---
Act as the assigned Implementer following `.agent/skills/02-implementation-backend/SKILL.md` (or `03-data-engineer` / `07-frontend-ui-ux`) and `AGENTS.md`.
1. Read Sections 1–3 of the target Handoff in `docs/handoffs/` and `.agent/rules/06-lessons-learned.md`.
2. Set status to `IN_PROGRESS` and modify only files inside the Whitelist, including any `README.md` update it lists.
3. Run `scripts/preflight.ps1 -Test`, `scripts/validate-handoff.ps1 -CheckGitDiff -CheckCommit`, and the full test suite (0 warnings, 0 errors, 0 failed).
4. Commit the code, record `verification.commit`, `verification.preflight: PASSED`, and real build/test evidence in Section 4, and set status to `READY_FOR_REVIEW`.
