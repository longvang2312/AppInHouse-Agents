---
mode: "agent"
description: "Sign APPROVED and prepare PR release (@arch + @ops)"
---
Confirm the target Handoff is `REVIEW_PASSED`. For each role below, read `AGENTS.md`, then its skill and every file in its **Read First** section:
1. `@arch` (`.harness/roles/01-arch.md`): Once the user agrees, sign `APPROVED` in Section 6, run `.harness/scripts/status.ps1 -UpdateProgress`, and commit both.
2. `@ops` (`.harness/roles/08-ops.md`): Run `.harness/scripts/preflight.ps1 -Test -CleanExit`, verify zero leaked secrets, then push the feature branch, open a PR using `.github/PULL_REQUEST_TEMPLATE.md`, and merge as allowed by `releaseMode` ("Release Mode" in `.harness/workflows/intake.md`).
