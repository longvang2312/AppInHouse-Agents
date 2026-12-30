---
mode: "agent"
description: "Implement a Task Handoff strictly within its Whitelist (@be / @db / @fe)"
---
Act as the implementer named in the handoff: read `AGENTS.md`, then its skill (`.agent/skills/02-implementation-backend/SKILL.md`, `.agent/skills/03-data-engineer/SKILL.md`, or `.agent/skills/07-frontend-ui-ux/SKILL.md`) and every file in its **Read First** section.
1. Commit the status `IN_PROGRESS`, then implement strictly within the Whitelist, including any `README.md` update it lists.
2. Run `.harness/scripts/preflight.ps1 -Test`, `.harness/scripts/validate-handoff.ps1 -CheckGitDiff -CheckCommit`, and the full test suite (0 warnings, 0 errors, 0 failed).
3. Commit the code. Then record `verification.commit`, `verification.preflight: PASSED`, and real evidence in Section 4, set `READY_FOR_REVIEW`, and commit the handoff.
