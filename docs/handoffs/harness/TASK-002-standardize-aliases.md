---
task_id: TASK-002
module: harness
lane: STANDARD
risk_level: MEDIUM
status: REVIEW_PASSED
implementer: "@be"
base_ref: main
review_round: 2
review_verdict: REVIEW_PASSED
approval_required: true
requirements_confirmed: 2026-12-29
created: 2026-12-29
verification:
  commit: 59e5ee855c19435c7a621069539c28fc48ef00d2
  preflight: PASSED
review_history:
  - round: 1
    reviewer: "@qa + @sec"
    commit: "e9eee9b4d25d8f6c2f2f3c2b7b60de6f12553957"
    result: REVIEW_PASSED
    blockers: 0
    majors: 0
  - round: 2
    reviewer: "@qa + @sec"
    commit: "59e5ee855c19435c7a621069539c28fc48ef00d2"
    result: REVIEW_PASSED
    blockers: 0
    majors: 0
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


### Round 2 update (user asked to fix all four Minor findings)
- **Git Commit**: `59e5ee855c19435c7a621069539c28fc48ef00d2`; **Timestamp (UTC)**: `2026-12-29T07:22:31Z`
- **Changes**: `@qa` / `@sec` both record reviews and `@arch` owns scope (`AGENTS.md`); review prompts call `@qa @sec` (`USAGE_GUIDE.md`, `QUICKSTART.vi.md`); every old alias is tested as implementer against the standard alias of its role (`run-tests.ps1`). There are 8 old aliases, not 9 as round 1 states.
- **Commands & Exit Codes** (working folder, clean): `run-tests.ps1` -> `0` (184 passed), `input-guard-tests.ps1` -> `0` (69), `install-tests.ps1` -> `0` (37), `preflight.ps1 -Test -RequireCleanWorkingTree` -> `0` (warnings: Build and Test not configured), `verify-adapters.ps1` -> `0`.
- **Known limitation resolved**: the user had the local skill mirrors regenerated and the empty `0.26.0` removed, so the suite also passes in the working folder.

---

## 5. Independent Code Review (`@qa` + `@sec` — Max 3 Rounds)

- **Reviewer**: `@qa` + `@sec`
- **Review Date (UTC)**: `2026-12-29`
- **Reviewed Commit**: `e9eee9b4d25d8f6c2f2f3c2b7b60de6f12553957` (only this handoff changed afterwards)
- **Verdict**: `REVIEW_PASSED` (0 Blocker, 0 Major, 4 Minor)
- **Commands & Exit Codes** (fresh clone at `9a97e5c`, `main` = `f1b5568`):
  - `scripts/tests/run-tests.ps1` -> `0` (176 passed, 0 failed)
  - `scripts/tests/input-guard-tests.ps1` -> `0` (69 passed); `scripts/tests/install-tests.ps1` -> `0` (37 passed)
  - `scripts/validate-handoff.ps1 -CheckGitDiff -CheckCommit` -> `0`
  - `scripts/preflight.ps1 -Test` -> `0`, passed with warnings: Build and Test are not configured (Template Mode)
  - `scripts/verify-adapters.ps1 -CiOnly` -> `0`; `scripts/sync-adapters.ps1 -Check -Targets github` -> `0`
- **AC1**: `git grep` for all 9 old aliases, excluding `docs/handoffs/harness`, matches only the validator's map and comment and the maker-checker test.
- **AC2**: `Get-RoleIdentities` run directly maps all 9 old aliases to the right role. The suite rejects `@be`, `@backend` and `@coder` as reviewers of `@be` and accepts `@qa + @sec`; `TASK-001` (old aliases) validates.
- **AC3 / AC4**: adapter checks and test suites above.
- **Security**: the change to the maker-checker is a remapping only; no new bypass, secret or permission change found.

### Round 2
- **Reviewer**: `@qa` + `@sec`; **Review Date (UTC)**: `2026-12-29`
- **Reviewed Commit**: `59e5ee855c19435c7a621069539c28fc48ef00d2` (only this handoff changed afterwards)
- **Verdict**: `REVIEW_PASSED` (0 Blocker, 0 Major, 1 new Minor)
- **Round 1 findings**: #1, #2, #3 and #4 are resolved. `AGENTS.md:94` names `@qa` / `@sec`; `AGENTS.md:33` includes scope; both guides prompt `@qa @sec`; all 8 old aliases are tested as implementer.
- **Correction to round 1**: there are 8 old aliases, not 9 (and finding #4 should say 6 remaining mappings, not 7). This was the reviewer's counting error; the mapping results are unaffected.
- **Commands & Exit Codes** (fresh clone at `848935e`, `main` = `f1b5568`):
  - `scripts/tests/run-tests.ps1` -> `0` (184 passed, 0 failed)
  - `scripts/tests/input-guard-tests.ps1` -> `0` (69 passed); `scripts/tests/install-tests.ps1` -> `0` (37 passed)
  - `scripts/validate-handoff.ps1 -CheckGitDiff -CheckCommit` -> `0`
  - `scripts/preflight.ps1 -Test -RequireCleanWorkingTree` -> `0`, passed with warnings: Build and Test are not configured (Template Mode)
  - `scripts/verify-adapters.ps1 -CiOnly` -> `0`

### Findings
| # | Round | Severity | File:Line | Issue | Recommendation |
| :-: | :-: | :--- | :--- | :--- | :--- |
| 1 | 1 | Minor | `AGENTS.md:94` | "Only `@qa`" appends to `review_history`, but `docs/roles/CODE_REVIEWER.md:3` gives the reviewer standard to `@qa` or `@sec`, and the templates name `@qa` + `@sec`. The old `@reviewer` covered both. | Say "Only `@qa` / `@sec`", or state that `@sec` reports through `@qa`. |
| 2 | 1 | Minor | `AGENTS.md:33` | Merging `@pm` into `@arch` kept every duty except ownership of "scope". | Add "scope" to the `@arch` list if the omission was not intended. |
| 3 | 1 | Minor | `docs/USAGE_GUIDE.md:70` | The "Independent QA & Security Review" step now calls only `@qa`, while the review commands use `@qa` + `@sec`. Security gates still apply through `CODE_REVIEWER.md`. Same in `docs/QUICKSTART.vi.md:109`. | Use `@qa @sec` in both prompts. |
| 4 | 1 | Minor | `scripts/tests/run-tests.ps1:149` | Only `@backend` and `@coder` are tested, only on the reviewer side. The other 7 mappings and an old alias as `implementer` have no regression test. | Add cases for the remaining pairs and the reversed direction. |
| 5 | 2 | Minor | `AGENTS.md:32` | `@sec` may now record reviews (line 94), but the rules against self-review and editing code here name only `@qa`; `GEMINI.md:21` likewise. `docs/roles/CODE_REVIEWER.md` already binds both, so no authority gap. | Write "`@qa` / `@sec`" in both places. |

---

## 6. Final Sign-Off (`@arch`)

- **Decision**: `PENDING`
- **Approved By**: —
- **Date (UTC)**: —
