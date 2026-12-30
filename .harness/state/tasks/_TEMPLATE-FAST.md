---
task_id: T-XXX
module: core
feature: null # Feature ID from .harness/state/feature_list.json, or null
lane: FAST
risk_level: LOW
status: PENDING
implementer: "@be" # Self-declared role (does not prove identity); must differ from review_history[].reviewer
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
owned_paths:
  - "path/to/file1"
  - "path/to/test1"
  - ".harness/state/tasks/T-XXX-*.md"
---
# T-XXX: <Low-Risk Fix / Minor Change Title>

> **Fast Lane Eligibility Gate**: Allowed ONLY for low-risk, isolated changes (≤ 3 changed files excluding this handoff & `.harness/state/progress.md`, **NO** DB migrations/schema, **NO** AuthN/AuthZ, **NO** Security/Secrets, **NO** Prod CI/CD — enforced on both `owned_paths` and actual diff). Otherwise MUST use `_TEMPLATE-STANDARD.md` (`lane: STANDARD`).

## 1. Objective
<Short description of the fix or change, as confirmed with the user>

## 2. Acceptance Criteria
- [ ] **AC1**: <Expected behavior after change>
- [ ] **AC2**: Clean build (0 warnings / 0 errors) and 100% test pass.

## 3. Implementation & Verification Evidence (`@be`)
- **Context read** *(files really opened)*: ...
- **Commit / Timestamp (UTC)**: `<sha> / YYYY-MM-DDTHH:MM:SSZ`
- **Preflight & Test Exit Codes**: `preflight.ps1 -Test` → Exit Code `0` (`<summary>`)
- **Runtime Evidence** *(API, UI, DB, or background service touched; otherwise `N/A` + reason; `.harness/rules/core.md`, Section 3)*: `<startup command & ready signal>`; `<main flow & observed result>`; `<log checked, no unhandled exception/error>`
- **NOT VERIFIED (what & why)**: `None` *(its AC stays unchecked)*

## 4. Independent Review (`@qa` — 1 round typical, max 3)
- **Review Date (UTC)**: `YYYY-MM-DD`
- **Reviewed Commit**: `<must match verification.commit>`
- **Context read**: ...
- **Independent Build/Test & Scope Check**: ...
- **Runtime Evidence, own run**: ... or `N/A` + reason
- **Evaluator Rubric** *(A/B/C/D or `N/A`, each with a one-line reason; `.harness/rules/review.md`, Section 3; one line per round; pass needs no grade below B)*: Functional `<grade: reason>` · Architecture `<grade: reason>` · Tests `<grade: reason>` · Runtime & UI/UX `<grade: reason>`
- **Findings**: None / ...

## 5. Final Sign-Off (`@arch`)
- **Decision**: `PENDING`
