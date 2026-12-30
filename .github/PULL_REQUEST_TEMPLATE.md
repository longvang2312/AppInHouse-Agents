## Summary
- **Handoff Task**: `.harness/state/tasks/T-xxx-*.md`
- **Lane**: `Standard Lane` / `Fast Lane`
- **What Changed**: <1–3 concise bullet points>

## Mandatory Gates
- [ ] All modified files are strictly within the Handoff owned_paths (Section 2).
- [ ] No agent changed `docs/inputs/` (when the user changed it on a task branch, they confirmed that and the handoff has `inputs_confirmed`).
- [ ] Local `.harness/scripts/preflight.ps1 -Test -CleanExit` passed (0 warnings, 0 errors, 100% tests pass).
- [ ] Independent `@qa` review (`@qa + @sec` for high-risk work) completed in Section 5 (`REVIEW_PASSED`, 0 Blocker, 0 Major, no rubric grade below B).
- [ ] `README.md` updated before review (if applicable), `.harness/state/progress.md` updated, and `@arch` signed `APPROVED` in Section 6.
- [ ] Zero hardcoded secrets or PII leakage verified.
