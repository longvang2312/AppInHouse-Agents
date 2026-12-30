---
task_id: T-XXX
module: core
feature: null # Feature ID from .harness/state/feature_list.json, or null
lane: STANDARD
risk_level: MEDIUM
status: PENDING
implementer: "@be" # Self-declared role (does not cryptographically prove identity); must differ from review_history[].reviewer
base_ref: main
review_round: 0
review_verdict: PENDING
approval_required: true
requirements_confirmed: null # YYYY-MM-DD the user said yes to the summary; required to leave PENDING
inputs_confirmed: null # YYYY-MM-DD the user confirmed docs/inputs/ changes on this branch; never set without asking
supersedes: null # task_id of the FAILED/CANCELLED task this one replaces
superseded_by: null # FAILED only: task_id of the new handoff
closed_reason: null # FAILED/CANCELLED only: why, in one line
created: YYYY-MM-DD
verification:
  commit: null
  preflight: NOT_RUN
review_history: []
# Append an entry on each review round (do NOT overwrite previous rounds):
# review_history:
#   - round: 1
#     reviewer: "@qa"
#     commit: "<commit-sha>"
#     result: CHANGES_REQUESTED
#     blockers: 1
#     majors: 0
owned_paths:
  - "src/<module>/**"
  - "tests/<module>/**"
  - ".harness/state/tasks/T-XXX-*.md"
  # - "README.md" # add when setup, config, or public APIs change; edit it before READY_FOR_REVIEW
---
# T-XXX: <Clear, Concise Task Title>

- **Orchestrator**: `@arch`
- **Implementer**: `@be`, `@db`, or `@fe` *(`@be / @db` only when an ORM entity and its migration change together)*
- **Reviewer**: `@qa`, for high-risk work `@qa + @sec` (independent from Implementer)
- **Reference**: `.harness/state/plans/PLAN-<wave>.md` *(or direct user prompt)*

> **Machine-Readable Metadata**: Validated by `.harness/scripts/validate-handoff.ps1` and scanned by `.harness/scripts/status.ps1`.
> - Valid `status`: `PENDING`, `IN_PROGRESS`, `READY_FOR_REVIEW`, `CHANGES_REQUESTED`, `BLOCKED_RESCOPE`, `REVIEW_PASSED`, `APPROVED`, `FAILED` (not passed after 3 rounds, replaced by a new handoff), `CANCELLED` (dropped).
> - Valid `lane`: `STANDARD`, `FAST` (DB/Auth/Security/Prod CI MUST be `STANDARD`; Fast Lane max 3 changed files excluding handoff & `.harness/state/progress.md`).
> - `implementer`: Self-declared implementer alias (must not match any `review_history[].reviewer`; declarative check only, does not prove identity).
> - Valid `verification.preflight`: `NOT_RUN`, `PASSED`, `FAILED`. `verification.commit` MUST be `HEAD` or an ancestor of `HEAD` with all subsequent changes (committed or uncommitted) restricted strictly to this handoff file, `.harness/state/progress.md`, unverified handoffs of other tasks, or files merged unchanged from the base branch.
> - Commit every status change on its own, one step at a time (`.harness/rules/core.md`). From `IN_PROGRESS` until `APPROVED` this task holds the files of its `owned_paths`, so keep the patterns narrow.
> - `review_round` MUST equal the number of entries in `review_history`.

---

## 1. Technical Objective
Define the business goal, API/DB/UI contracts, security constraints, and edge-case semantics.

**Confirmed with the user** (from `.harness/workflows/intake.md`):
- **Will do / will not do**: ...
- **Questions and answers**: ...
- **Assumptions**: ...

---

## 2. File Scope (`owned_paths`)

> **Hard Constraint**: The Implementer is **ONLY** allowed to create, modify, rename, or delete files matching the `owned_paths` patterns in the YAML frontmatter above. Enforced across staged, unstaged, untracked (`-uall`), renamed, and branch-committed diffs (`base_ref...HEAD`) via `.harness/scripts/validate-handoff.ps1 -CheckGitDiff`.

**Explicitly Forbidden**: `docs/inputs/**`, `AGENTS.md`, `docs/decisions/**`, `<unrelated modules>`.

---

## 3. Acceptance Criteria (AC)

- [ ] **AC1 (<Short Name>)**: <Specific, testable functional requirement>
- [ ] **AC2 (<Short Name>)**: <Edge cases, error paths, and security isolation>
- [ ] **AC3 (Clean Build & 100% Test Pass)**: Clean build with 0 warnings / 0 errors; full test suite passes (0 fail, 0 skip).

---

## 4. Implementation Report & Structured Verification Evidence (Implementer)

- **Context read** *(files really opened; `AGENTS.md` Section 2 and the Read First list of the role)*: ...
- **Files Changed**: ...
- **Verification Evidence** *(Required before `READY_FOR_REVIEW`; `verification.commit` must be HEAD or ancestor with no subsequent code edits)*:
  - **Git Commit / Base**: `<commit-sha>` (base: `main`)
  - **Timestamp (UTC)**: `YYYY-MM-DDTHH:MM:SSZ`
  - **Commands & Exit Codes**:
    - `.harness/scripts/preflight.ps1 -Test` → Exit Code: `<0>`
    - `<full test command>` → Exit Code: `<0>` (`<X passed, 0 failed, 0 skipped>`)
  - **Runtime Evidence** *(API, UI, DB, or background service touched; otherwise `N/A` + reason; `.harness/rules/core.md`, Section 3)*: `<startup command & ready signal>`; `<main flow & observed result>`; `<log checked, no unhandled exception/error>`
  - **NOT VERIFIED (what & why)**: `None` *(its AC stays unchecked)*
  - **Tools or packages installed (with the user's yes)**: `None`
- **Notes / Lessons Learned (optional)**: ...

### Session Checkpoint (fill only if pausing mid-task while IN_PROGRESS or CHANGES_REQUESTED)
- **Last commit**: `<SHA or working tree note>`
- **Completed so far**: `<bullets, indented under this line; no unindented AC checkboxes, the scripts would count them>`
- **Current blocker / failing check**: `<exact error or none>`
- **Exact next step**: `<first concrete action for the next session>`

---

## 5. Independent Code Review (`@qa`, high-risk: `@qa + @sec` — Max 3 Rounds)

- **Reviewer**: `@qa` or `@qa + @sec`
- **Review Date (UTC)**: `YYYY-MM-DD`
- **Reviewed Commit**: `<must match verification.commit>`
- **Review Round**: *(must match frontmatter `review_round` & `review_history.Count`: 1..3)*
- **Verdict**: *(must match frontmatter `review_verdict`: `REVIEW_PASSED` | `CHANGES_REQUESTED` | `BLOCKED_RESCOPE`)*

### Independent Verification
- Context read: ...
- Parallel workers (`.harness/rules/review.md`, Section 4): `None` or, for each: `<role, part, commit, Blockers / Majors reported>`; `<reason for each one dismissed or downgraded>`
- Re-run `.harness/scripts/preflight.ps1 -Test`: `<exit code & summary>`
- Scope & Commit Check (`.harness/scripts/validate-handoff.ps1 -CheckGitDiff -CheckCommit`): `<PASS / VIOLATION>`
- Runtime Evidence, own run (`.harness/rules/core.md`, Section 3): `<startup command & ready signal>`; `<main flow & observed result>`; `<log checked, no unhandled exception/error>` or `N/A` + reason
- NOT VERIFIED (what & why): `None`

### Evaluator Rubric
*(`.harness/rules/review.md`, Section 3; one row per dimension and round, keep earlier rounds; `REVIEW_PASSED` needs no grade below B, a justified `N/A` is fine)*

| Round | Dimension | Grade (A/B/C/D or N/A) | Reason |
| :-: | :--- | :-: | :--- |
| 1 | Functional Correctness | — | — |
| 1 | Architecture & Boundaries | — | — |
| 1 | Test & E2E Coverage | — | — |
| 1 | Runtime & UI/UX Behavior | — | — |

### Findings
| # | Round | Severity | File:Line | Issue | Recommendation |
| :-: | :-: | :--- | :--- | :--- | :--- |
| — | — | — | — | — | — |

---

## 6. Final Sign-Off (`@arch`)

- **Decision**: `PENDING` *(set to `APPROVED` only when `review_verdict == REVIEW_PASSED` and `verification.preflight == PASSED`)*
- **Context read** (`@arch`, `@doc`, `@ops`): ...
- **Approved By**: `@arch`
- **Date (UTC)**: `YYYY-MM-DD`
