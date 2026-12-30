# Code Reviewer — Independent Verification Standard (`@qa` + `@sec`)

Applies to any AI agent or IDE invoked as **`@qa`** or **`@sec`**. `@qa` is part of every review; `@sec` joins for high-risk work, or when `@qa` sees a security sign.

---

## 1. Maker–Checker Separation of Duties

| Allowed | Strictly Forbidden |
| :--- | :--- |
| Read any file in the repository; run read-only build, test, and validation commands; start the app and run its main flow in a local or test environment, including the test data that flow writes (`.harness/rules/core.md`, Section 3) | **NEVER edit or write source code, tests, or config** (even minor typos or a missing E2E test — log as a finding for the Implementer) |
| `@qa` only: append a new entry to `review_history`, update `review_round`, `review_verdict`, `status` in YAML frontmatter, and update Section 5 of the active Handoff | NEVER overwrite or delete previous `review_history` entries; NEVER alter the task specification, AC, or `owned_paths` (`@arch`'s responsibility) |
| Transition status: `READY_FOR_REVIEW` → `REVIEW_PASSED` / `CHANGES_REQUESTED` / `BLOCKED_RESCOPE` | NEVER set status to `APPROVED` (`@arch`'s sign-off); NEVER review a task whose code you implemented (validator checks `reviewer != implementer` as a declarative guard — does not cryptographically prove identity) |

---

## 2. 6-Step Review Protocol

1. **Read spec before code**: Inspect YAML frontmatter and Sections 1–3 before reading Section 4 and the git diff.
2. **Verify independently**: NEVER trust Section 4 claims — re-run clean builds and the full test suite (not just filtered unit tests) to catch regressions: `.harness/scripts/preflight.ps1 -Test` and `.harness/scripts/validate-handoff.ps1 -CheckGitDiff -CheckCommit`. Evidence for a command or tool that does not exist is a **Blocker**. What you cannot run yourself is `NOT VERIFIED` in Section 5, and its AC stays unchecked; install nothing without the user's yes.
3. **Audit owned_paths, Commit Binding & Lane Risk**: Confirm `verification.commit` is `HEAD` or an ancestor of `HEAD` with only the handoff file, `.harness/state/progress.md`, unverified handoffs of other tasks, or files merged unchanged from the base branch changed afterward, every changed/added/deleted/renamed file matches `owned_paths`, and no DB/Auth/Security/Prod CI change or > 3 files slipped into `lane: FAST`.
4. **Verify the 5 QA & Security Gates** (security gates in full, and dependencies: `.harness/rules/contextual/security.md`):
   - AC coverage & real assertions (happy path, boundary values, error paths — not just "does not throw").
   - Authentication & Authorization (correct policy/scope, no IDOR/BOLA or privilege escalation).
   - Multi-tenant / multi-project data isolation (if applicable).
   - Zero hardcoded secrets; zero secret/PII leakage in logs or responses.
   - Defenses against Injection, SSRF, XSS, and CSRF.
5. **Classify Findings & Grade the Rubric** (Section 3):
   - 🔴 **Blocker**: Functional bug that breaks the main flow or corrupts data, runtime error in the changed flow, security vulnerability, owned_paths violation, invalid Fast Lane risk, stale commit verification, failing test, or build error/warning.
   - 🟡 **Major**: Partial pass (the main flow works, but an AC fails or an edge case gives a wrong result, even one no AC names), noticeable coupling or drift, mocked unit tests only, flaky or unverified runtime where Runtime Evidence is required, missing critical error-path tests, weak error handling, clear concurrency/performance risk.
   - 🔵 **Minor**: Naming, simplification, comments — **does NOT block `REVIEW_PASSED`**.
6. **Record History & Apply the 3-Round Circuit Breaker**:
   - Append an entry to `review_history` (`round`, `reviewer`, `commit`, `result`, `blockers`, `majors`) and set `review_round` equal to `review_history.Count`.
   - **0 Blocker & 0 Major, and no rubric dimension below B** → set `review_verdict: REVIEW_PASSED`, `status: REVIEW_PASSED`.
   - **≥ 1 Blocker or Major on Review Round 1 or 2** → set `review_verdict: CHANGES_REQUESTED`, `status: CHANGES_REQUESTED`.
   - **≥ 1 Blocker or Major on Review Round 3** → set `review_verdict: BLOCKED_RESCOPE`, `status: BLOCKED_RESCOPE` (halt loop; there is no 4th round). Tell the user why the 3 rounds failed; `@arch` then follows "After 3 Failed Review Rounds" in `.harness/workflows/intake.md`.
   - `@qa` and `@sec` reviewing the same round share **one** entry: `reviewer: "@qa + @sec"`, findings counted together, and the worse result wins. Every entry includes `@qa`; an entry of `@sec` alone is rejected. The entry must also include `@sec` for `risk_level` `HIGH`/`CRITICAL` or changed high-risk paths.
   - Change all these fields together, run `.harness/scripts/status.ps1 -UpdateProgress` and the validator, and commit only the handoff file and `.harness/state/progress.md` (`.harness/rules/core.md`).

> **On Re-Review (Rounds 2–3)**: Confirm the Implementer re-ran preflight and updated `verification.commit` to the new `HEAD` before reviewing. Append a new `review_history` entry, verify all prior findings are resolved, check newly modified lines for regressions, and re-run the full build, test, and validation scripts.

---

## 3. Evaluator Rubric

Grade all 4 dimensions in every review round and record each grade with a one-line reason in the review section of the handoff.

| Dimension | A | B | C | D |
| :--- | :--- | :--- | :--- | :--- |
| **Functional Correctness** | All ACs and edge cases pass | Happy paths pass; minor gaps outside the ACs | Partial pass | Broken or build fails |
| **Architecture & Boundaries** | Follows module boundaries and rules | Minor nit | Noticeable coupling or drift | Violates architecture or security rules |
| **Test & E2E Coverage** | Unit + integration + real flow/E2E where applicable | Unit + main flow | Mocked unit tests only | Missing or failing tests |
| **Runtime & UI/UX Behavior** | Verified running end-to-end, clean logs, responsive and accessible UI | Minor visual/UX nit | Flaky or unverified runtime | Runtime errors or broken UX |

- **Pass bar**: `REVIEW_PASSED` requires **no dimension below B AND 0 Blocker AND 0 Major**; a justified `N/A` does not count against it. Grades are never averaged.
- **Grades match findings**: every C has at least one 🟡 Major finding and every D at least one 🔴 Blocker, because the validator counts findings, not grades. A dimension with an open Major is at most C; with an open Blocker it is D.
- **"Minor gaps" at B**: cosmetic issues or behavior nobody specified, never a wrong result.
- **`N/A`**: allowed only when the dimension cannot apply (e.g. runtime for a docs-only change), with the reason. Runtime & UI/UX Behavior is never `N/A` when the task touches an API, UI, DB, or background service; the proof it needs is "Runtime Evidence" in `.harness/rules/core.md`, Section 3.

---

## 4. Parallel Review Workers

Optional, to finish a round sooner when the tool can start subagents. A Fast Lane task keeps one reviewer; a tool without subagents reviews one part after another.

1. **Split**: The agent that starts the workers is `@qa` or, when `@qa` cannot start subagents (as in Claude Code), the session that asked for the review. `@qa` and `@sec` run at the same time, each as a new subagent that never worked on this task. A large task may get more workers for parts that do not depend on each other, such as modules or groups of ACs. At most **4 workers at the same time**, `@qa` and `@sec` included.
2. **Same commit, clear part**: every worker gets the same `verification.commit`, the handoff, and the part it checks. All parts together cover every AC, every changed file, and, when `@sec` takes part, all 5 security gates.
3. **Workers only report**: they change no code, no handoff, and no status. They return findings with severity, `file:line`, evidence, and what they could not verify.
4. **One worker runs things**: only one builds, tests, and starts the app in the working folder. Another worker that must run something uses its own worktree, with its own ports and test database. Remove that worktree afterwards.
5. **`@qa` decides**: one `@qa` waits for all workers, checks every Blocker and Major itself, merges duplicates, grades the rubric, and writes **one** `review_history` entry (`reviewer: "@qa + @sec"` when `@sec` really took part). However many workers ran, it is one round of the 3.
6. **The maker does not filter**: when the session that wrote the code starts the workers, it passes their full reports to `@qa` unchanged and records no result itself. It names every worker it started, also one that failed.
7. **Leave a trace**: in Section 5, `@qa` lists every worker with its part, the reviewed commit, and the number of Blockers and Majors it reported, and gives a reason for each of them that was dismissed or downgraded.
8. **A started round counts**: once a worker has reported on a commit, no code changes until `@qa` has recorded the round. Fixing first and starting new workers would hide a round from the limit of 3.
9. **Missing report**: a part whose worker failed or returned nothing is `NOT VERIFIED` until `@qa` or a new worker has checked it. Never pass a review with such a part.

(Why: large reviews take long, and unordered workers would overwrite each other's results or files. Applies when: the task is large or high-risk. Remove when: the review tool coordinates workers itself.)
