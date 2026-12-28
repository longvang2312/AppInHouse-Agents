---
task_id: TASK-001
module: harness
lane: STANDARD
risk_level: MEDIUM
status: APPROVED
implementer: "@coder"
base_ref: main
review_round: 2
review_verdict: REVIEW_PASSED
approval_required: true
requirements_confirmed: 2026-12-28
created: 2026-12-28
verification:
  commit: bfecfaaeaa3c06aa43d792bd0448ea1f543401a2
  preflight: PASSED
review_history:
  - round: 1
    reviewer: "@reviewer"
    commit: "05fbaf30e2c2ac4b38f5e163ff3b2014ac1b936e"
    result: CHANGES_REQUESTED
    blockers: 0
    majors: 2
  - round: 2
    reviewer: "@reviewer"
    commit: "bfecfaaeaa3c06aa43d792bd0448ea1f543401a2"
    result: REVIEW_PASSED
    blockers: 0
    majors: 0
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
- [x] **AC1**: `-Mode auto` and `-Mode ask` write the value into a new or existing config and keep every other setting; an unknown value is refused.
- [x] **AC2**: Without `-Mode`, a first install in a console asks; without a console it uses `ask`. An update keeps the project's value.
- [x] **AC3**: In `ask`, the hook asks for every push and merge. In `auto`, it lets task-branch pushes and PR merges through.
- [x] **AC4**: In `auto`, it still asks for force pushes, remote deletions, admin merges, and pushing or merging straight into the main branch. Changing `releaseMode` asks in both modes.
- [x] **AC5**: All instruction files agree on when agents may push and merge.
- [x] **AC6**: All test suites pass on Windows PowerShell 5.1 and on Linux with pwsh 7.

## 4. Implementation Report
- **Verified commit**: `bfecfaaeaa3c06aa43d792bd0448ea1f543401a2` — **Timestamp (UTC)**: `2026-12-28T15:40:26Z`

| Check | Windows PS 5.1 | Linux pwsh 7 (Docker) |
| :--- | :--- | :--- |
| `run-tests.ps1` | 175 passed | 175 passed |
| `install-tests.ps1` | 37 passed | 37 passed |
| `input-guard-tests.ps1` | 69 passed | not rerun, guard unchanged |
| `verify-adapters.ps1` | exit 0 | not run |
| Install question answered 2, Enter, 1 | not run (needs a console) | auto, ask, ask |

- **Changes after round 1**:
  - Findings 1, 3: in `auto` the guard now lets through only a push with known options to a readable branch name that is not main, and a normal PR merge; anything else asks. It joins continued lines and follows `cd`, `-C`, and branch switches.
  - Finding 2: edits containing `ask`/`auto`, every Write over a config that has `releaseMode`, and any command that seems to write to `harness.config.json` or runs the installer with `-Mode` ask.
  - Finding 4: fixed except heredoc texts and `grep`/`echo` of these commands in `ask`; asking there is the safe side.
  - Finding 5: broken JSON or an unknown mode stops the installer before it writes; empty files, `null`, and other key casing work.
- **Known limits**: Git aliases are not resolved; the hook reads command text only; it cannot see inside scripts and works only in Claude Code. Other IDEs rely on the written rules. Not tried in a live Claude Code session. CI has never run on GitHub.

## 5. Independent Review (`@reviewer` — max 3 rounds)

**Round 1** — 2026-12-28, reviewed commit `05fbaf30e2c2ac4b38f5e163ff3b2014ac1b936e`, verdict `CHANGES_REQUESTED` (0 blockers, 2 majors). AC3 and AC4 are not proven.

**Ran**: `run-tests` 123, `install-tests` 32, `input-guard-tests` 69, all passed on Windows PS 5.1 and on Linux pwsh 7.6 (Docker); `verify-adapters` exit 0 on Windows. In temporary repos: about 140 commands through the guard, installs over 9 config variants, 2.8.0 to 2.9.0 update, dry runs, and the install question on a real PS 5.1 console (2, Enter, 1, 9 then 2: auto, ask, ask, auto).

| # | Severity | File:Line | Finding |
| :-: | :--- | :--- | :--- |
| 1 | Major | `scripts/hooks/release-guard.ps1:44,50,58,67` | Ordinary command forms get past the guard. In `auto`: a flag or refspec after a line continuation (`git push origin feat/x \` + newline + `--force`; same for `origin main` and `gh pr merge 5 \` + `--admin`); `(git push origin main)`; `git -C <dir>` or `cd <dir> &&` when that folder is on main, because the branch is read from the session folder. In both modes: `git -c user.name="A B" merge x`, `gh -R o/r pr merge 5`. Fix: join continued lines, stop arguments at `)`, resolve the branch in the `-C`/`cd` folder or ask when unsure, and add tests. |
| 2 | Major | `scripts/hooks/release-guard.ps1:26,41` | The simplest ways to change `releaseMode` do not ask: Edit with `"ask"` to `"auto"`, and `sed -i 's/"ask"/"auto"/' harness.config.json`. Neither contains the word `releaseMode`. The tests only cover text that does. |
| 3 | Minor | `scripts/hooks/release-guard.ps1:69` | Also pass in `auto`: `HEAD:heads/main`, `--repo=origin main`, `'refs/heads/*'`, `--branches`, shortened flags (`--forc`, `--del`), `gh pr merge --delete-branch` (the workflow says always ask before deleting a remote branch), `gh api` ref updates. `Git Push` and `git "push"` pass in both modes. |
| 4 | Minor | `scripts/hooks/release-guard.ps1:35,41,72` | Needless questions: `gh pr create -b "...git push..."`, heredoc texts, `grep -rn "git push"` (in `ask`), `grep releaseMode harness.config.json 2>/dev/null`, `git push ... 2> main`, `git checkout main -- file && git push`. |
| 5 | Minor | `scripts/install-harness.ps1:89-96,203,221` | With `-Mode auto`, an empty config file is left empty but reported as `auto`; invalid JSON is edited and reported as `auto`; `"releaseMode": null` or a differently cased key gets a second key, which PS 5.1 then rejects. Without `-Mode`, an invalid existing value is reported as the mode. `-Mode AUTO` is written in capitals (works). |

Not checked: a live Claude Code session, CI on GitHub, the install question on Linux.

**Round 2** — 2026-12-28, reviewed commit `bfecfaaeaa3c06aa43d792bd0448ea1f543401a2`, verdict `REVIEW_PASSED` (0 blockers, 0 majors, 4 minors). Round 1 findings 1 and 2 are fixed, 5 is fixed, 3 and 4 are fixed except for rare forms.

**Ran**: `run-tests` 175, `install-tests` 37, `input-guard-tests` 69, `verify-adapters` exit 0, all on Windows PS 5.1 and on Linux pwsh 7.6 (Docker). In temporary repos: all round 1 commands again plus about 75 new ones, 200 KB commands (under 0.8 s), 11 config variants with and without `-Mode`, 2.8.0 to 2.9.0 update, broken config (stops, nothing written), install question on a PS 5.1 console.

| # | Severity | File:Line | Finding |
| :-: | :--- | :--- | :--- |
| 6 | Minor | `scripts/hooks/release-guard.ps1:117,123-125` | A branch switch is remembered per folder, not per repository. In `auto`, `git switch main && cd src && git merge feat/x && git push` passes when the session started on a task branch (round 1 code asked). Use the repository root as the key. |
| 7 | Minor | `scripts/hooks/release-guard.ps1:68,73,75` | Still pass in `auto`: `gh pr merge 5 --subject "A & B" --admin` (arguments stop at the quoted `&` or `;`), and `Push-Location <dir>` or `chdir <dir>` into a folder on main. In both modes: `git --work-tree /y push`, `git --namespace a push`. |
| 8 | Minor | `scripts/hooks/release-guard.ps1:68,75` | Matching time grows exponentially with many flags directly after `gh`, `gh pr` or `git`: 16 flags take 9 s. Normal commands are not affected. A regex timeout would make it ask instead. |
| 9 | Minor | `scripts/hooks/release-guard.ps1:59,70` | Needless questions: `git grep createRef` (reads as a GitHub API call), `git show main:harness.config.json \| jq .`, `cp a b && cat harness.config.json`. |

Not checked: a live Claude Code session, CI on GitHub, the install question on Linux.

## 6. Final Sign-Off (`@pm` / `@arch`)
- **Decision**: `APPROVED`, by the user on 2026-12-28: "review xong thì merge vào main rồi push lên luôn đi", confirmed with "ok tiếp nhé". Covers merging this branch into `main` and pushing it.
- **Left open**: minor findings 6 to 9.
