---
mode: "agent"
description: "Implement a Task Handoff strictly within its owned_paths (@be / @db / @fe)"
---
Act as the implementer named in the handoff: read `AGENTS.md`, then its skill (`.harness/roles/02-be.md`, `.harness/roles/03-db.md`, or `.harness/roles/07-fe.md`) and every file in its **Read First** section.
1. Set the status `IN_PROGRESS`, run `.harness/scripts/status.ps1 -UpdateProgress`, and commit both files. Then implement strictly within the owned_paths, including any `README.md` update it lists.
2. Run `.harness/scripts/preflight.ps1 -Test`, `.harness/scripts/validate-handoff.ps1 -CheckGitDiff -CheckCommit`, and the full test suite (0 warnings, 0 errors, 0 failed).
3. Commit the code. Then record `verification.commit`, `verification.preflight: PASSED`, and real evidence in Section 4, set `READY_FOR_REVIEW`, run `.harness/scripts/status.ps1 -UpdateProgress`, and commit the handoff and `.harness/state/progress.md`.
