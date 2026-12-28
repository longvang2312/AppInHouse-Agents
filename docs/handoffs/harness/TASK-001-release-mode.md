---
task_id: TASK-001
module: harness
lane: STANDARD
risk_level: MEDIUM
status: READY_FOR_REVIEW
implementer: "@coder"
base_ref: main
review_round: 0
review_verdict: PENDING
approval_required: true
requirements_confirmed: 2026-12-28
created: 2026-12-28
verification:
  commit: 05fbaf30e2c2ac4b38f5e163ff3b2014ac1b936e
  preflight: PASSED
review_history: []
whitelist:
  - ".agent/skills/08-devops-deployment/SKILL.md"
  - ".agent/workflows/00-request-intake.md"
  - ".claude/settings.json"
  - ".cursor/commands/release-task.md"
  - ".github/prompts/release-task.prompt.md"
  - ".github/skills/08-devops-deployment/SKILL.md"
  - "AGENTS.md"
  - "CLAUDE.md"
  - "INSTALL.md"
  - "README.md"
  - "docs/QUICKSTART.vi.md"
  - "docs/USAGE_GUIDE.md"
  - "docs/compatibility/IDE-ADAPTER-MATRIX.md"
  - "harness.config.json"
  - "scripts/VERSION"
  - "scripts/hooks/release-guard.ps1"
  - "scripts/hooks/request-intake.ps1"
  - "scripts/install-harness.ps1"
  - "scripts/lib/harness-common.ps1"
  - "scripts/tests/install-tests.ps1"
  - "scripts/tests/run-tests.ps1"
  - "docs/handoffs/harness/TASK-001-release-mode.md"
---
# TASK-001: Release Mode Chosen at Install (v2.9.0)

## 1. Technical Objective
Users choose, when installing the harness, whether agents may push and merge on their own.

**Confirmed with the user** (2026-12-28, "ok làm v2.9.0 đi"):
- **Will do**: `-Mode ask|auto` in the installer, a question when it is not given, `releaseMode` in `harness.config.json` that updates never overwrite, matching rules and hook.
- **Will not do**: relax request intake, handoffs, or independent review in either mode; push or merge this branch.
- **Assumptions**: missing `releaseMode` means `ask`. The Claude Code confirmation for push and merge is on in `ask` and off in `auto`. In `auto`, push and open the PR first; merge only after CI passed on its latest commit.

## 2. File Scope
See `whitelist`. `01_Input/` and `.github/workflows/` must not change.

## 3. Acceptance Criteria
- [ ] **AC1**: `-Mode auto` and `-Mode ask` write the value into a new or existing config and keep every other setting; an unknown value is refused.
- [ ] **AC2**: Without `-Mode`, a first install in a console asks; without a console it uses `ask`. An update keeps the project's value.
- [ ] **AC3**: In `ask`, the hook asks for every push and merge. In `auto`, it lets task-branch pushes and PR merges through.
- [ ] **AC4**: In `auto`, it still asks for force pushes, remote deletions, admin merges, and pushing or merging straight into the main branch. Changing `releaseMode` asks in both modes.
- [ ] **AC5**: All instruction files agree on when agents may push and merge.
- [ ] **AC6**: All test suites pass on Windows PowerShell 5.1 and on Linux with pwsh 7.

## 4. Implementation Report
- **Verified commit**: `05fbaf30e2c2ac4b38f5e163ff3b2014ac1b936e` — **Timestamp (UTC)**: `2026-12-28T15:21:14Z`

| Check | Windows PS 5.1 | Linux pwsh 7 (Docker) |
| :--- | :--- | :--- |
| `run-tests.ps1` | 123 passed | 123 passed |
| `install-tests.ps1` | 32 passed | 32 passed |
| `input-guard-tests.ps1` | 69 passed | not rerun, guard unchanged |
| `verify-adapters.ps1` | exit 0 | not run |
| Install question answered 2, Enter, 1 | not run (needs a console) | auto, ask, ask |

- **Known limits**: the hook reads command text only; it cannot see inside scripts and works only in Claude Code. Other IDEs rely on the written rules. Not tried in a live Claude Code session. CI has never run on GitHub.

## 5. Independent Review (`@reviewer` — max 3 rounds)

## 6. Final Sign-Off (`@pm` / `@arch`)
- **Decision**: `PENDING`
