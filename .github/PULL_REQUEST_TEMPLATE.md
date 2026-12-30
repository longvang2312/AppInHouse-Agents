## Summary
- **Handoff Task**: `docs/handoffs/<module>/TASK-XXX-*.md`
- **Lane**: `Standard Lane` / `Fast Lane`
- **What Changed**: <1–3 concise bullet points>

## Mandatory Gates
- [ ] All modified files are strictly within the Handoff Whitelist (Section 2).
- [ ] No agent changed `01_Input/` (changes made by the user are fine).
- [ ] Local `scripts/preflight.ps1 -Test -CleanExit` passed (0 warnings, 0 errors, 100% tests pass).
- [ ] Independent `@qa` review (`@qa + @sec` for high-risk work) completed in Section 5 (`REVIEW_PASSED`, 0 Blocker, 0 Major, no rubric grade below B).
- [ ] `README.md` updated before review (if applicable), `PROGRESS.md` updated, and `@arch` signed `APPROVED` in Section 6.
- [ ] Zero hardcoded secrets or PII leakage verified.
