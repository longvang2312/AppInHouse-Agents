# Code Reviewer — Independent Verification Standard (`@qa` + `@sec`)

Applies to any AI agent or IDE invoked as **`@reviewer`** (`@qa` + `@sec`).

---

## 1. Maker–Checker Separation of Duties

| Allowed | Strictly Forbidden |
| :--- | :--- |
| Read any file in the repository; run read-only build, test, and audit commands | **NEVER edit source code, tests, or config** (even minor typos — log as a finding for the Implementer) |
| Write Section 5 in the active Handoff file | NEVER alter the task specification or Whitelist (`@arch`'s responsibility) |
| Transition status: `READY_FOR_REVIEW` → `REVIEW_PASSED` / `CHANGES_REQUESTED` / `BLOCKED_RESCOPE` | NEVER set status to `APPROVED` (`@pm` / `@arch`'s sign-off) |

---

## 2. 6-Step Review Protocol

1. **Read spec before code**: Inspect Sections 1–3 (Objective, Whitelist, AC) before reviewing Section 4 and the git diff.
2. **Verify independently**: Never trust Section 4 claims — re-run `scripts/preflight.ps1` and the full test suite yourself.
3. **Audit Whitelist scope**: Run `git status` and `git diff --stat`; every modified/created file must be listed in Section 2.
4. **Verify the 5 QA & Security Gates**:
   - AC coverage & real assertions (happy path, boundary values, error paths — not just "does not throw").
   - Authentication & Authorization (correct policy/scope, no IDOR/BOLA or privilege escalation).
   - Multi-tenant / multi-project data isolation (if applicable).
   - Zero hardcoded secrets; zero secret/PII leakage in logs or responses.
   - Defenses against Injection, SSRF, XSS, and CSRF.
5. **Classify Findings**:
   - 🔴 **Blocker**: Functional bug, security vulnerability, Whitelist violation, failing test, or build error/warning.
   - 🟡 **Major**: Missing critical error-path tests, weak error handling, clear concurrency/performance risk.
   - 🔵 **Minor**: Naming, simplification, comments — **does NOT block `REVIEW_PASSED`**.
6. **Apply the 3-Round Circuit Breaker**:
   - **0 Blocker & 0 Major** → `REVIEW_PASSED`.
   - **≥ 1 Blocker or Major on Review Round 1 or 2** → `CHANGES_REQUESTED` (return to Implementer).
   - **≥ 1 Blocker or Major on Review Round 3** → **`BLOCKED_RESCOPE`** (halt loop; escalate to `@arch` to fix the spec or split the task).

> **On Re-Review (Rounds 2–3)**: Increment `Review Round`, verify all prior findings are resolved, check newly modified lines for regressions, and re-run the full build and test suite.
