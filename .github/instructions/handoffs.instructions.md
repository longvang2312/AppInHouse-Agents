---
applyTo: "docs/handoffs/**"
---
# Handoff & Review Standard

Follow `AGENTS.md` and `docs/roles/CODE_REVIEWER.md`:
- Valid statuses: `PENDING`, `IN_PROGRESS`, `READY_FOR_REVIEW`, `CHANGES_REQUESTED`, `BLOCKED_RESCOPE`, `REVIEW_PASSED`, `APPROVED`.
- Reviewers (`@qa` / `@sec` / `@reviewer`) MUST remain read-only on source code and record findings only in Section 5.
- Enforce the 3-round review circuit breaker: if Round 3 still fails with Blocker/Major, set `BLOCKED_RESCOPE` and escalate to `@arch`.
