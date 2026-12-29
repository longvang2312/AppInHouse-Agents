---
task_id: TASK-002
module: harness
lane: STANDARD
risk_level: MEDIUM
status: READY_FOR_REVIEW
implementer: "@be"
base_ref: main
review_round: 0
review_verdict: PENDING
approval_required: true
requirements_confirmed: 2026-12-29
created: 2026-12-29
verification:
  commit: e9eee9b4d25d8f6c2f2f3c2b7b60de6f12553957
  preflight: PASSED
review_history: []
whitelist:
  - ".agent/skills/**"
  - ".agent/workflows/01-end-to-end-workflow.md"
  - ".claude/agents/*.md"
  - ".cursor/commands/*.md"
  - ".cursor/rules/*.mdc"
  - ".github/copilot-instructions.md"
  - ".github/instructions/handoffs.instructions.md"
  - ".github/prompts/*.prompt.md"
  - ".github/skills/**"
  - ".windsurfrules"
  - "AGENTS.md"
  - "CLAUDE.md"
  - "GEMINI.md"
  - "docs/QUICKSTART.vi.md"
  - "docs/USAGE_GUIDE.md"
  - "docs/architecture/ADR-TEMPLATE.md"
  - "docs/compatibility/IDE-ADAPTER-MATRIX.md"
  - "docs/handoffs/MINI-TASK-TEMPLATE.md"
  - "docs/handoffs/TASK-TEMPLATE.md"
  - "docs/handoffs/harness/TASK-002-standardize-aliases.md"
  - "docs/roles/CODE_REVIEWER.md"
  - "docs/runbooks/README.md"
  - "scripts/validate-handoff.ps1"
  - "scripts/tests/run-tests.ps1"
---
# TASK-002: Standardize role aliases to one per role

- **Orchestrator**: `@arch`
- **Implementer**: `@be`
- **Reviewer**: `@qa` + `@sec` (independent from Implementer)
- **Reference**: direct user prompt; the user's own edits to `AGENTS.md` define the standard.

---

## 1. Technical Objective
Every role has exactly one alias, used consistently: `@arch`, `@be`, `@db`, `@qa`, `@sec`, `@doc`, `@fe`, `@ops`.

| Old | Standard |
| :--- | :--- |
| `@pm` | `@arch` |
| `@backend`, `@coder` | `@be` |
| `@data` | `@db` |
| `@reviewer` | `@qa` |
| `@ui` | `@fe` |
| `@devops`, `@deploy` | `@ops` |

**Confirmed with the user**:
- **Will do**: replace old aliases in skills, workflow, IDE adapters, docs, handoff templates, validator and tests; finish the leftovers in `AGENTS.md`.
- **Will not do**: rename files, folders, subagents, the YAML field `reviewer` or `CODE_REVIEWER.md`; edit the historical `TASK-001-release-mode.md`; touch user input documents, `0.26.0` or untracked skill folders.
- **Assumptions**: the validator still understands old aliases and maps them to the new ones, so old handoffs stay valid and maker-checker cannot be bypassed; the user's uncommitted edits to `AGENTS.md`, `CLAUDE.md` and `GEMINI.md` are committed with this task; no version bump.

---

## 2. File Scope & Whitelist
See the YAML `whitelist`. `AGENTS.md` is included because the user asked for it.

---

## 3. Acceptance Criteria (AC)

- [x] **AC1 (One alias per role)**: No old alias remains in tracked files, except the validator's legacy map, its tests, and the `TASK-001` / `TASK-002` handoffs.
- [x] **AC2 (Maker-checker)**: An old alias of the implementer's role (e.g. `@backend`, `@coder` for `@be`) is still rejected as reviewer; `@qa + @sec` passes; `TASK-001` still validates.
- [x] **AC3 (Adapters in sync)**: `.github/skills/` matches `.agent/skills/`.
- [x] **AC4 (100% Test Pass)**: The harness test suites pass (0 fail).

---

## 4. Implementation Report & Structured Verification Evidence (Implementer)

- **Files Changed**: 43 files with alias text, plus this handoff. Code changes are limited to the alias map in `scripts/validate-handoff.ps1` and the maker-checker cases in `scripts/tests/run-tests.ps1`.
- **Git Commit / Base**: `e9eee9b4d25d8f6c2f2f3c2b7b60de6f12553957` (base: `main`)
- **Timestamp (UTC)**: `2026-12-29T07:07:41Z`
- **Commands & Exit Codes**:
  - `scripts/preflight.ps1 -Test` -> `0`, passed with warnings: Build and Test are not configured (Template Mode)
  - `scripts/tests/run-tests.ps1` in a clean clone -> `0` (176 passed, 0 failed; `main`: 175 passed)
  - `scripts/tests/input-guard-tests.ps1` -> `0` (69 passed)
  - `scripts/tests/install-tests.ps1` -> `0` (37 passed)
  - `scripts/validate-handoff.ps1 -CheckGitDiff -CheckCommit` in a clean clone -> `0`
  - `scripts/verify-adapters.ps1 -CiOnly` in a clean clone -> `0`
- **Known limitation**: in the user's working folder `run-tests.ps1` reports 174 passed, 2 failed. The suite copies untracked files, and that folder holds untracked skill mirrors from an older version (`.agents/skills`, `.claude/skills`, `.cursor/skills`). They were left alone as agreed; a clean clone passes.

---

## 5. Independent Code Review (`@qa` + `@sec` — Max 3 Rounds)

- Pending.

### Findings
| # | Round | Severity | File:Line | Issue | Recommendation |
| :-: | :-: | :--- | :--- | :--- | :--- |
| — | — | — | — | — | — |

---

## 6. Final Sign-Off (`@arch`)

- **Decision**: `PENDING`
- **Approved By**: —
- **Date (UTC)**: —
