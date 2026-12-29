---
applyTo: "docs/handoffs/**"
---
# Handoff & Review Standard

Follow `AGENTS.md` and `docs/roles/CODE_REVIEWER.md`:
- Valid statuses: `PENDING`, `IN_PROGRESS`, `READY_FOR_REVIEW`, `CHANGES_REQUESTED`, `BLOCKED_RESCOPE`, `REVIEW_PASSED`, `APPROVED`, `FAILED`, `CANCELLED`.
- Reviewers (`@qa` / `@sec`) MUST remain read-only on source code and write only Section 5 and the YAML review fields (`review_history`, `review_round`, `review_verdict`, `status`).
- Enforce the 3-round review circuit breaker: if Round 3 still fails with Blocker/Major, set `BLOCKED_RESCOPE` and stop. Reconsider the requirement and approach with the user, continue in a new handoff, and close the old one as `FAILED` or `CANCELLED` ("After 3 Failed Review Rounds" in `.agent/workflows/00-request-intake.md`).
