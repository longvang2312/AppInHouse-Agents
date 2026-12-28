# TASK-XXX: <Clear, Concise Task Title>

- **Orchestrator**: `@arch` / `@pm`
- **Implementer**: `@backend` / `@data` / `@fe`
- **Reviewer**: `@qa` + `@sec` (`@reviewer`)
- **Status**: `PENDING` <!-- PENDING | IN_PROGRESS | READY_FOR_REVIEW | CHANGES_REQUESTED | BLOCKED_RESCOPE | REVIEW_PASSED | APPROVED -->
- **Created**: `YYYY-MM-DD`
- **Lane**: `Standard Lane`
- **Reference**: `02_Process/plans/PLAN-<wave>.md` *(or direct user prompt)*

---

## 1. Technical Objective
Define the business goal, API/DB/UI contracts, security constraints, and edge-case semantics.

---

## 2. File Scope & Whitelist

> **Hard Constraint**: The Implementer is **ONLY** allowed to create or modify files listed below. If an out-of-scope file must be changed, notify `@arch` first.

- [ ] `src/<module>/**`
- [ ] `tests/<module>/**`
- [ ] `docs/handoffs/<module>/TASK-XXX-*.md` *(update Section 4 & Section 5)*

**Explicitly Forbidden**: `01_Input/**`, `AGENTS.md`, `docs/architecture/**`, `<unrelated modules>`.

---

## 3. Acceptance Criteria (AC)

- [ ] **AC1 (<Short Name>)**: <Specific, testable functional requirement>
- [ ] **AC2 (<Short Name>)**: <Edge cases, error paths, and security isolation>
- [ ] **AC3 (Clean Build & 100% Test Pass)**: Clean build with 0 warnings / 0 errors; full test suite passes (0 fail, 0 skip).

---

## 4. Implementation Report (Filled by Implementer)

- **Files Changed**: ...
- **Verification Evidence**:
  ```powershell
  # Paste actual build & test output
  ```
- **Notes / Lessons Learned (optional)**: ...

---

## 5. Independent Code Review (`@qa` + `@sec` — Max 3 Rounds)

- **Verdict**: `PENDING` <!-- REVIEW_PASSED | CHANGES_REQUESTED | BLOCKED_RESCOPE -->
- **Review Date**: `YYYY-MM-DD` — **Review Round**: `0` *(Max 3; if Round 3 still has Blocker/Major → `BLOCKED_RESCOPE`)*

### Independent Verification
- Build & Test: ...
- Whitelist Check (`git diff --stat`): ...

### Findings
| # | Severity | File:Line | Issue | Recommendation |
| :-: | :--- | :--- | :--- | :--- |
| — | — | — | — | — |

---

## 6. Final Sign-Off (`@pm` / `@arch`)

- **Decision**: `PENDING` <!-- APPROVED | RESCOPED -->
- **Date**: `YYYY-MM-DD`
- **Notes**: ...
