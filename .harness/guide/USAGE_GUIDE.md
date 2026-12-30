# Usage Guide — AppInHouse-Agents (Enforced Harness)

This guide explains how to bootstrap a new project with **AppInHouse-Agents**, run day-to-day workflows across multiple AI IDEs, enforce quality/security gates, and plug in external skills or MCP tools.

> For a short guide to daily work, see [QUICKSTART.md](QUICKSTART.md).

---

## 1. Bootstrapping a New Project (5 Minutes)

1. **Add the harness to your repository** (skip this if it is already there):
   - New or existing repository: run `.harness\scripts\install.ps1 -Target <repo>` from a checkout of the template (see [Section 8](#8-installing--updating-the-harness)).
   - New repository on GitHub: click **Use this template**.
2. **Fill in project facts** (keep 100% truthful to your codebase):
   - `docs/project-overview.md` — business objective, modules, security boundaries (keep `<Project Name>` for now).
   - `docs/tech-stack.md` — exact runtime, frameworks, database, test stack, and how to install and start the project from scratch (Environment & Startup Readiness).
3. **Configure the project** in `.harness/config.json`:
   ```json
   {
     "mainBranch": "main",
     "releaseMode": "ask",
     "lintCommand": "dotnet format --verify-no-changes",
     "buildCommand": "dotnet build --no-incremental",
     "testCommand": "dotnet test --no-build",
     "e2eCommand": "npx --no-install playwright test",
     "enabledRoles": ["@arch", "@be", "@fe", "@qa"],
     "highRiskPaths": ["^src/billing/"]
   }
   ```
   - `mainBranch`: default base for diff checks. If it is not `main`, also change `branches:` in `.github/workflows/ci-pr.yml` and `base_ref` in the handoff templates.
   - `releaseMode`: `ask` (default) = agents ask before every push and merge; `auto` = after you approve a task, agents push, open the PR, and merge it once CI passes. The installer sets it (`-Mode ask|auto`); changing it later is this one line. Rules: "Release Mode" in [`intake.md`](../../.harness/workflows/intake.md).
   - `lintCommand`, `buildCommand`, `testCommand`, `e2eCommand`: what `.harness/scripts/preflight.ps1` runs, in this order. Each command passes or fails by its **last** exit code, so use one command, or a script that stops at the first error. Each one runs in its own PowerShell process that starts in the repository root, so a `cd` or a variable set in one does not reach the next, and `exit` is safe; only PowerShell objects printed right before an `exit` can get lost, so add `| Out-Host` to them. The tools they call must already be installed.

     | Layer | Command | Runs | If empty |
     | :--- | :--- | :--- | :--- |
     | 1. Static/Lint | `lintCommand` | Always | Skipped |
     | 2. Build & Test | `buildCommand`, `testCommand` | Build always, tests with `-Test` | **FAIL** (Template Mode: warning) |
     | 3. End-to-End | `e2eCommand` | Only with `-E2E` | **FAIL** with `-E2E` (Template Mode: warning) |

     When lint fails, build and tests still run, so you see all problems at once. End-to-end tests are skipped when any earlier check failed. `lintCommand` and `e2eCommand` are optional: a config without them works as before. CI runs `preflight.ps1 -Test`, so it includes lint but not end-to-end tests; to run those in CI, add `-E2E` to that line in `ci-pr.yml` and install what they need.
   - `enabledRoles`: roles allowed as task `implementer` (default: `@arch`, `@be`, `@fe`, `@qa`; `@arch` and `@qa` cannot be disabled; `@db` and `@sec` auto-activate when needed).
   - `highRiskPaths`: regexes for paths that must use the Standard Lane, added to the built-in list (which cannot be reduced here).
   - In `ci-pr.yml`, fill in the `PROJECT TOOLCHAIN` step with whatever the configured commands need.
4. **Bootstrap, sync & verify baseline health**:
   ```powershell
   powershell -ExecutionPolicy Bypass -File .harness\scripts\init.ps1
   ```
   At the end, `[TODO]` lines name what is still open: the knowledge files while `<Project Name>` is there, and an empty `buildCommand` or `testCommand`. They are reminders and do not change the exit code.
   *(Note: While `docs/project-overview.md` still contains `<Project Name>`, the repo runs in **Template Mode**, where unconfigured `buildCommand`/`testCommand` and PRs without handoffs emit warnings. Once you replace `<Project Name>`, those checks strictly **FAIL**. The main branch decides: putting the placeholder back on a task branch has no effect.)*
5. **Check readiness before you leave Template Mode**: go through the 4 points at the end of `docs/tech-stack.md` (environment runs from scratch, a sample test passes, `.harness/state/progress.md` and `status.ps1` work, the first task is clear). Then replace `<Project Name>` in the first task. No script checks this list.

---

## 2. Choosing the Right Execution Lane

A task runs in the **Fast Lane** (short handoff, no plan) or the **Standard Lane**. Risk decides, not only the number of files: at most 3 low-risk files may be Fast Lane; the database, login, access, security, secrets, and production CI never are. The table agents follow: "Choose the Lane" in [`intake.md`](../../.harness/workflows/intake.md).

> `.harness/scripts/validate-handoff.ps1` automatically rejects `lane: FAST` if `risk_level` is `HIGH`/`CRITICAL`, if actual diff exceeds 3 changed files (excluding handoff & `.harness/state/progress.md`), or if owned_paths/actual changed files touch `migration`, `schema`, `auth`, `security`, `secret`, `.github/workflows`, the harness itself (everything in `.harness/` except tasks, plans, progress and the feature list; IDE adapter files, `AGENTS.md`, `docs/project-overview.md`, `docs/tech-stack.md`, `.harness-lock`), or a pattern in `highRiskPaths`.

---

## 3. Day-to-Day Prompt Playbook

### Step 0 — Just Say What You Want
Type the request in plain words, for example `I want users to be able to export orders to Excel`. The agent reads the repository, asks what is unclear, sends a short summary, and changes nothing until you say yes. After that it runs Steps A–C and stops at `REVIEW_PASSED`, or earlier when it needs a decision. Questions and off-topic messages are answered without touching files, and work on another project or the whole workspace is confirmed by name first. It asks again before deploy, deletion, and final approval, and before push and merge unless `releaseMode` is `auto`. Rules: [`.harness/workflows/intake.md`](../../.harness/workflows/intake.md).

The prompts below are for running each step yourself.

### Step A — Plan a Wave (Standard Lane)
1. Drop your raw requirements/specs into `docs/inputs/` *(your folder: edit it whenever you like; agents only read it)*. When you change it on a task branch, the agent asks whether the changes are yours and records the date as `inputs_confirmed` in the handoff; CI fails without it.
2. Prompt `@arch`:
   > `@arch Read .harness/state/progress.md and docs/inputs/<spec>.md. Inspect the live codebase, create a Wave plan at .harness/state/plans/PLAN-wave1.md (plus an ADR in docs/decisions/ if needed), and create the first Task Handoff (T-001) in .harness/state/tasks/ using _TEMPLATE-STANDARD.md.`

### Step B — Implement the Task
Prompt `@be`, `@db`, or `@fe` (or combine them):
> `@be @db Implement .harness/state/tasks/T-001-*.md strictly within its YAML owned_paths, including any README.md update it lists. Commit your code, run .harness/scripts/preflight.ps1 -Test and .harness/scripts/validate-handoff.ps1 -CheckGitDiff -CheckCommit, record verification.commit + verification.preflight: PASSED and Section 4 evidence, set status: READY_FOR_REVIEW, run .harness/scripts/status.ps1 -UpdateProgress, then commit the handoff and progress.md.`

> **Tools**: agents use only what is installed. If something is missing, they stop and ask with the exact install command; what they could not check is reported as `NOT VERIFIED`. In Claude Code, install commands also show a confirmation.
>
> **State**: every status change is its own commit, so any agent can continue from the handoff after a crash or a closed chat. Two tasks in progress cannot change the same file: the one that started first keeps it. Rules: `.harness/rules/core.md`.

### Step C — Independent QA & Security Review (Max 3 Rounds)
The reviewer must not be the agent that wrote the code. If the tool has subagents, start the prompt below with `Give this to one new subagent, do not review it yourself:`; the subagent has its own context. If not, open a **new session** or switch IDE (e.g., Gemini reviewing Claude's code) and use the prompt as it is. Support per tool: [`IDE-ADAPTER-MATRIX.md`](IDE-ADAPTER-MATRIX.md).
> `@qa @sec Read AGENTS.md, the files of both roles in .harness/roles/ and every file in the Read First section of each. Independently review .harness/state/tasks/T-001-*.md per .harness/rules/review.md. Stay strictly read-only on source code, re-run preflight and validate-handoff -CheckGitDiff -CheckCommit, append review_history (reviewer != implementer), update review_round, review_verdict, and status in YAML frontmatter, and log findings in Section 5.`

`@qa` is part of every review and `@sec` joins for high-risk work, so for a low-risk task you can leave `@sec` out. To review a large task faster, add `Run @qa and @sec as parallel workers`: at most 4 at the same time, still one round, and only `@qa` records the result. Each worker reads the context again, so this costs more tokens. Rules: [`review.md`](../../.harness/rules/review.md), Section 4.

- **Right after each review, before anyone fixes the findings**: check with `git status --short` and `git log --stat` that the commits made after the latest `READY_FOR_REVIEW` commit changed only the handoff file and `.harness/state/progress.md`. The validator does not catch every edit by a reviewer (see the matrix above).
- **If `CHANGES_REQUESTED` (Rounds 1–2)**: Send the findings back to `@be` / `@fe` to fix, re-run preflight, and re-submit for review.
- **If Round 3 still has Blocker/Major**: Reviewer sets `status: BLOCKED_RESCOPE`. Stop coding; there is no 4th round. Reconsider the task with `@arch`:
  > `@arch T-001 hit BLOCKED_RESCOPE after 3 review rounds. Explain why each round failed, check the requirement and the approach with me, and propose options. After my yes, create a new handoff (supersedes: T-001) and close T-001 as FAILED, or as CANCELLED if I drop it.`

### Step D — Document, Approve & Release
Once `status: REVIEW_PASSED` (only the handoff and `.harness/state/progress.md` may change from here, apart from merging the main branch into the task branch; `README.md` belongs in Step B):
> `@arch Verify all ACs, sign APPROVED in Section 6 (update YAML status: APPROVED), and run .harness/scripts/status.ps1 -UpdateProgress.`  
> `@ops Run .harness/scripts/preflight.ps1 -Test -RequireCleanWorkingTree and .harness/scripts/validate-handoff.ps1 -CheckGitDiff -CheckCommit, verify zero leaked secrets, push the feature branch, and open a PR. Follow releaseMode for push and merge.`

After a full Wave is `APPROVED`, ask `@doc` to publish human-facing guides or summary reports into `docs/outputs/guides/` or `docs/outputs/reports/`.

---

## 4. Using Multiple AI Tools / IDEs Together

Every tool reads the **same Core** (`AGENTS.md` + `.harness/` + `docs/`). What every role reads is listed once, in `AGENTS.md` Section 2, and what one role reads on top of that in the **Read First** section of its `.harness/roles/<role>.md`. The files of each tool only point there, and `.harness/scripts/check-adapters.ps1` (also in CI) fails when one keeps its own list, misses the pointer, or names a missing file, and when `AGENTS.md` has more than 80 lines or 8 KB. For entry files such as `CLAUDE.md`, which a project may own, it only warns, also above 10 lines or 2 KB. No script can make a model read a file: agents record what they read under `Context read` in the handoff, which reviewers can question but no script verifies. The gates check the work itself.

| Tool / IDE | Auto-Discovered Adapter | How to Use |
| :--- | :--- | :--- |
| **Antigravity / Gemini** | `GEMINI.md`, `AGENTS.md`, `.agents/skills/` | Use `@arch`, `@qa`, `@doc`, etc. directly in chat. |
| **Claude Code** | `CLAUDE.md`, `.claude/agents/`, `.claude/skills/`, `.claude/settings.json` | Invoke subagents or `@alias`; `UserPromptSubmit`, `PreToolUse` & `Stop` hooks run locally as an assistant guardrail (**CI `ci-pr.yml` is the authoritative gate**). |
| **Cursor IDE** | `.cursor/rules/*.mdc`, `.cursor/commands/`, `.cursor/skills/` | Use `/plan-wave`, `/implement-task`, `/review-task`, `/release-task` in chat. |
| **GitHub Copilot** | `.github/copilot-instructions.md`, `.github/prompts/`, `.github/skills/` | Trigger prompt files in Copilot Chat; PRs use `.github/PULL_REQUEST_TEMPLATE.md` & `ci-pr.yml`. |
| **Windsurf / Codex CLI** | `.windsurfrules`, `AGENTS.md` | Prompt directly with `@alias`. |

### Adding a New IDE in the Future
Do **not** touch `.harness/` or `AGENTS.md`. Create a single ~10-line adapter file in the new IDE's discovery path that tells the agent to read `AGENTS.md`, then the `.harness/roles/<role>.md` of its role and every file in its **Read First** section. `.windsurfrules` is a good example to copy.

---

## 5. Plugging In External Skills & MCP Tools

### External / Temporary Skills (Outside Git)
Keep personal or shared company skills in a separate local folder (e.g., `D:\Shared-Skills`):
1. Copy `.harness/local.config.example.json` to `.harness/local.config.json` *(gitignored)* and list your external skill folders:
   ```json
   {
     "extraSkillDirs": [
       "D:\\Shared-Skills",
       "D:\\Temp-Skills"
     ]
   }
   ```
2. Run:
   ```powershell
   powershell -ExecutionPolicy Bypass -File .harness\scripts\sync-adapters.ps1
   ```
   The skills generated from `.harness/roles/` always take precedence if names collide. External skills are synced **only** to local gitignored mirrors (`.agents/`, `.claude/`, `.cursor/`), never to `.github/skills/`.

### The Project's Own Skills (Committed)
Skills the project already has in `.agents/skills/`, `.claude/skills/`, `.cursor/skills/` or `.github/skills/` stay as they are: the sync only replaces or removes skills it generated. If a project skill has the same name as a harness or external skill, the sync keeps the project's version and prints `[WARN]`; rename one of the two. In `.github/skills/`, the 8 harness skill names are reserved.

### MCP Tools
- **IDE/Plugin Built-in MCPs** (Antigravity Plugins Manager, Cursor Global MCP, VS Code User Settings, Claude Global) work out of the box — no repo config required.
- **Local MCP configuration** stays outside Git, e.g. in `.harness/mcp.local.json`. A configuration shared in the repository names secrets only as `${ENV_VAR}`.
- **Guardrail**: `@qa` / `@sec` must only use MCP tools in **read-only** mode, and no MCP tool may modify `docs/inputs/` or expose secrets/PII.

---

## 6. Harness Scripts Reference (PowerShell 5.1 & pwsh 7+)

| Script | Purpose | Key Flags |
| :--- | :--- | :--- |
| `.harness/scripts/init.ps1` | One-command bootstrap: syncs adapters, verifies adapters, runs preflight, and reminds of open setup steps | `-ExtraSkillDirs` |
| `.harness/scripts/verify.ps1` | All checks before a review with one command: runs `check-adapters`, `verify-features`, `status -CheckProgress`, `validate-handoff` with owned_paths and commit checks, and `preflight -Test`, also when an earlier one failed. `-Quick` runs only `validate-handoff`; the Claude Code Stop hook uses it. CI runs the scripts as separate steps | `-Quick`, `-E2E`, `-BaseRef <ref>`, `-RequireApproved` (same strictness as CI) |
| `.harness/scripts/status.ps1` | Dashboard of all tasks, lanes, AC progress, stale verification, and `review_round/3` alerts. Also generates `.harness/state/progress.md` from the tasks and checks it | `-Module <name>`, `-Json`, `-UpdateProgress`, `-CheckProgress`, `-Strict` (CI) |
| `.harness/scripts/validate-handoff.ps1` | Enforces YAML schema, `implementer != reviewer`, `@qa` in every review, `@sec` review of high-risk changes, no overly broad owned_paths, links between a `FAILED` task and its successor, Fast Lane (≤3 files & risk), State Machine without skipped steps, no file changed by two tasks in progress, Circuit Breaker, ancestor commit-binding, and PR-scoped owned_paths. A file in `.harness/state/tasks/` without YAML is an error | `-Path <file>`, `-BaseRef <ref>`, `-CheckGitDiff`, `-CheckCommit`, `-RequireApproved` (CI) |
| `.harness/scripts/preflight.ps1` | Checks Git status, Handoff validity, Lint, Build, Tests, and End-to-End tests | `-Test`, `-E2E`, `-RequireCleanWorkingTree`, `-BaseRef <ref>` |
| `.harness/scripts/verify-features.ps1` | Checks the optional feature list `.harness/state/feature_list.json` (Section 11), or runs the verification command of one feature and prints the result. Never changes the list | `-Path <file>`, `-FeatureId <id>` |
| `.harness/scripts/spawn-worktree.ps1` | Creates a Git worktree for a parallel task (Section 12); refuses when its owned_paths overlap with an open task. Never removes a worktree | `-Task <id>`, `-BaseRef <ref>` |
| `.harness/scripts/sync-adapters.ps1` | Checks the front matter of `.harness/roles/` and generates `<name>/SKILL.md` from it for each AI tool (+ external dirs to local mirrors only); leaves the project's own skills alone | `-Sync`, `-Check`, `-ExtraSkillDirs`, `-Targets` |
| `.harness/scripts/tests/run-tests.ps1` | Regression tests for the gates above, each group in its own temporary Git repo, several groups at the same time (also in CI) | `-Only <group>`, `-Jobs <n>` (`1`: one after another), `-List` |
| `.harness/scripts/check-adapters.ps1` | Smoke-tests adapter entrypoints, Claude hooks JSON, rules, prompts, reading lists, the length of `AGENTS.md` and the entry files, and skill sync | `-CiOnly`, `-ExtraSkillDirs` |

---

## 7. Harness Acceptance Checklist

Before considering a project's Harness setup production-ready, verify:
- [ ] All active IDEs load `AGENTS.md` and role skills cleanly (`.harness/scripts/init.ps1` passes).
- [ ] `.harness/scripts/sync-adapters.ps1 -Check` passes, external skills stay out of `.github/skills/`, and drift is detected.
- [ ] `.harness/scripts/validate-handoff.ps1 -BaseRef origin/main -CheckGitDiff -CheckCommit -RequireApproved` runs in CI (`ci-pr.yml`) on exact PR head SHA.
- [ ] `verification.commit` is ancestor-verified (committing handoff / `.harness/state/progress.md` or merging the main branch after preflight passes; editing code after preflight fails).
- [ ] `.harness/scripts/tests/run-tests.ps1` passes, and branch protection on the main branch requires the `ci-pr.yml` check.
- [ ] `implementer != review_history[].reviewer` is enforced (declarative Maker–Checker guard).
- [ ] `lane: FAST` fails when diff has > 3 non-handoff/non-PROGRESS files or touches DB/Auth/Security/CI paths.
- [ ] Users can change `docs/inputs/` freely; in Claude Code, `protect-input.ps1` blocks agent writes to it (`.harness/scripts/tests/input-guard-tests.ps1` passes).
- [ ] The 4 readiness points in `docs/tech-stack.md` are checked.
- [ ] Outside Template Mode, missing `buildCommand`/`testCommand` or PRs without handoffs fail strictly.
- [ ] All PowerShell scripts execute cleanly on Windows PowerShell 5.1 and `pwsh` 7+.

---

## 8. Installing & Updating the Harness

Run from a clean, up-to-date checkout of the **template repository** (the script is not copied into projects). The same command installs and updates; add `-DryRun` to preview:

```powershell
git pull
powershell -ExecutionPolicy Bypass -File .harness\scripts\install.ps1 -Target D:\Projects\MyApp -DryRun
powershell -ExecutionPolicy Bypass -File .harness\scripts\install.ps1 -Target D:\Projects\MyApp
```

The target must be a Git repository without uncommitted changes. The script never commits.

| File in the project | On install / update |
| :--- | :--- |
| Harness file, not edited by the project | Added / replaced with the new version |
| Harness file, edited by the project only | Kept |
| Harness file, changed on both sides (or already present at first install) | Kept; the new version is written to `<file>.harness-new`. Merge it, then delete the `.harness-new` file |
| Harness file, deleted by the project | Stays deleted. Note that `check-adapters.ps1` (run by `init.ps1` and CI) expects the shipped IDE adapters and the 8 role files to exist |
| Project file: `.harness/state/progress.md`, `.harness/config.json`, `docs/project-overview.md`, `docs/tech-stack.md`, `failure-log.md`, `docs/inputs/`, the plans, tasks and feature list in `.harness/state/`, `docs/outputs/`, `docs/runbooks/` | Created once, never updated |
| Existing `docs/inputs/` | Never touched, not even to add a `README.md` |
| `.gitignore` | Missing harness entries are appended |
| `README.md` | Never touched |

`.harness-lock` records the installed version and the original hash of each file. Commit it; do not edit it.

**After an update**: review `git diff`, resolve every `.harness-new` file, run `.harness/scripts/init.ps1`, then commit. Once the project is out of Template Mode, the update needs a Standard Lane handoff like any other change, reviewed by `@qa + @sec` because it changes the harness itself, with this owned_paths:

```yaml
owned_paths:
  - "AGENTS.md"
  - "CLAUDE.md"
  - "GEMINI.md"
  - ".windsurfrules"
  - ".gitignore"
  - ".harness-lock"
  - ".claude/**"
  - ".cursor/**"
  - ".github/**"
  - "docs/**"
  - ".harness/**"
```

---

## 9. Ongoing Maintenance: Weekly Cleanup & Harness Simplification

Reviews check one task at a time, so small debts between tasks add up. These two routines keep the project and the harness lean. Nothing starts them automatically: the user asks for them, for example with the prompts below.

### Weekly Cleanup Loop

> `@arch Run the weekly cleanup from Section 9 of .harness/guide/USAGE_GUIDE.md: only look first, then show me the findings and propose the tasks.`

**1. Look (read-only).** Go through the checklist and report each finding with its path in the chat. Change no file yet:
- [ ] **Dead code**: unused files, functions, dependencies, and feature flags. Also search configuration, reflection, routes, and scripts before calling something unused.
- [ ] **Debug leftovers**: temporary logs, commented-out code, and `TODO`/`FIXME` without an owner or a task. A `TODO` that still matters becomes a task; the rest is deleted.
- [ ] **Flaky tests**: run the full suite several times on the same commit. Fix the cause; never delete, skip, or weaken a test to get a green run.
- [ ] **Doc drift**: compare `README.md`, `.harness/state/progress.md`, `docs/project-overview.md`, `docs/tech-stack.md`, and the runbooks with the code (`.harness/rules/contextual/docs-truth.md`). Check that commands and paths in them still exist.
- [ ] **Repeated review findings**: a mistake found 2 times or more becomes a lint rule or test (`.harness/rules/core.md`, Section 2, item 7).
- [ ] **Quality Document**: propose a new row for each module that changed since its last row, graded as described in [`QUALITY-TEMPLATE.md`](QUALITY-TEMPLATE.md). The rows are written in step 3.

**2. Choose.** Start with the module that has the lowest grade. Take only what fits into the week; the rest stays under `Top Debt / Next Cleanup Action`.

**3. Clean up.** Cleanup is a normal change, so the normal flow applies:
- Summary and the user's yes first, then **a separate branch** (e.g. `chore/cleanup-<module>`) and a handoff. Never clean up inside a feature branch.
- Choose the lane by risk (Section 2): Fast Lane for at most 3 low-risk files, Standard Lane for everything else. Fixes in `.harness/` (except tasks, plans, progress and the feature list), `docs/project-overview.md` or `docs/tech-stack.md` always need the Standard Lane.
- One kind of cleanup per task, with no change in behavior. A bug found on the way gets its own task.
- The first task of the week also writes the rows proposed in step 1 (create `docs/QUALITY.md` from the template if it is missing). They describe the modules **before** the cleanup; the cleaned module is graded again in the next weekly run. If there is nothing to clean up, the rows get a small task of their own.
- `docs/QUALITY.md` is not a planning file: add it to the `owned_paths` of that task, edit it before `READY_FOR_REVIEW`, and count it as one of the 3 Fast Lane files.

### Harness Simplification

Every rule costs context in each session, and a rule that helped an older model may only slow down a newer one. Review the harness **about once a month, or when you switch to a new model**.

> `@arch Review the harness for simplification per Section 9 of .harness/guide/USAGE_GUIDE.md. Propose at most 3 rules to try without, and change nothing yet.`

1. **Find candidates**: rules that repeat another rule, rules that a script, test, or lint already enforces, lessons in `failure-log.md` that became a check, and advice the model follows anyway. Look first at the files in `AGENTS.md` Section 2, because every role reads them.
2. **Try without one rule at a time**: its own branch and task, with the reason in the commit message. Shorten the text inside a file; do not delete rule files or their entries in `AGENTS.md` Section 2 or a **Read First** section, because `.harness/scripts/check-adapters.ps1` then fails. After changing a role file, run `.harness/scripts/sync-adapters.ps1 -Sync` and commit `.github/skills/` too.
3. **Watch the next 3 to 5 tasks**: did review findings, review rounds, or corrections by the user go up?
4. **Decide**: worse → bring the rule back with `git revert <commit that removed it>`, as a task of its own. Not worse → keep it out. Note the result in "Small Project-Wide Decisions" in `docs/decisions/README.md`, so nobody repeats the trial.

**Never switch off a safety gate, not even as a trial.** When in doubt, a rule is a safety gate. They include:
- asking before any change (Step 0), and before deploying, deleting, signing `APPROVED`, or installing something;
- human approval for production and infrastructure changes;
- push and merge as set by `releaseMode`, which only the user changes, and the cases that ask in both modes ("Release Mode" in [`intake.md`](../../.harness/workflows/intake.md));
- the protection of `docs/inputs/`, the owned_paths, the status steps, and commit binding;
- the independent review with its 3-round limit, the 5 security gates, and the protection of secrets and personal data;
- honest evidence (`NOT VERIFIED`).

**Keep in mind**:
- Treat every harness file as high-risk: Standard Lane and a review by `@qa + @sec`. The validator enforces this for most of them, but not for documents such as `.harness/rules/review.md`.
- A harness file you edited is no longer updated automatically (Section 8). If a simplification helps every project, propose it for the template repository instead.

---

## 10. Fresh Session Test

Agents know only what is in the repository. This test shows whether that is enough. Run it before you leave Template Mode, after a large change, and when agents keep asking the same things.

Open a **new** agent session in the project folder, explain nothing, and paste:

```text
Answer only from the files in this repository, and name the file behind each answer. Say "not documented" instead of guessing. Change nothing.
1. What is this project?
2. How is the directory structure organized?
3. How do you run it locally?
4. What commands verify changes?
5. What is the current status, and what is the next step?
```

Any question the agent cannot answer from the repo, or answers wrongly, is a documentation gap. Fill it in the file that owns the answer, not in the chat:

| Question | Where the answer belongs |
| :--- | :--- |
| 1 | `docs/project-overview.md`, `README.md` |
| 2 | `README.md`; for a large module, its own `ARCHITECTURE.md` (`.harness/rules/core.md`, Section 2, item 8) |
| 3 | `docs/tech-stack.md` (Environment & Startup Readiness) |
| 4 | `.harness/config.json`, `docs/tech-stack.md` |
| 5 | `.harness/state/progress.md`, handoffs in `.harness/state/tasks/` |

Then repeat the test in another new session: the first one has already seen the answers.

---

## 11. Optional Machine-Readable Feature List

For a Wave with many features, `.harness/state/feature_list.json` lists each one with a command that proves it works. Without the file, nothing changes. To start, copy `.harness/state/feature_list.example.json` to `.harness/state/feature_list.json` and replace the examples.

| Field | Content |
| :--- | :--- |
| `id` | Unique, e.g. `F01` |
| `behavior` | One behavior that can be verified |
| `verification` | Command that proves it. It runs in PowerShell from the repository root and must end with exit code 0 only when the behavior works. Printing `False` is not a failure: write `if (-not (Test-Path x)) { exit 1 }`, not `Test-Path x`. With several commands, the last exit code counts |
| `owned_paths` | Optional list of path prefixes, e.g. `["src/billing/"]`, without wildcards. Two features may share a path: file conflicts are checked per task |

The list holds no status. `state`, `handoff`, and `evidence` are errors: a task names its feature (`feature: F01` in the YAML, `null` when it belongs to none), not the other way round.

```powershell
# Check the list and show it
powershell -ExecutionPolicy Bypass -File .harness\scripts\verify-features.ps1
# Run the verification of one feature and print the result, with UTC time and commit
powershell -ExecutionPolicy Bypass -File .harness\scripts\verify-features.ps1 -FeatureId F01
```

Neither command changes a file. When a verification passes, copy the printed evidence into the handoff of the task; when it fails, the script exits with an error.

### Who Owns Which Data

| Question | Source of truth |
| :--- | :--- |
| Which features exist, and which command proves each one? | `.harness/state/feature_list.json` |
| How far is a feature? | The `status` of the tasks in `.harness/state/tasks/` that name it in `feature`; `.harness/state/progress.md` shows them in one table |
| Did its command pass? | The evidence in the handoff |

A command that passes does **not** replace `REVIEW_PASSED` or `APPROVED`, and no gate reads its result.

### When to Update the File

Change `feature_list.json` in commits that contain only planning files, not on a task branch:
1. **Before the tasks start**: add the features and commit them together with the Wave plan and the `PENDING` handoffs. Create the task branches after that.
2. **During the tasks**: leave the list alone and run `-FeatureId` for the evidence. `validate-handoff.ps1` reports a `File conflict` when two tasks in progress change it, and a change after `verification.commit` makes that verification stale.
3. **When a feature changes or is dropped**: edit or remove its item. A task in progress that names a removed feature fails the validation.

**Read the commands before you run them.** `-FeatureId` executes whatever `verification` contains, and a pull request with only planning files needs no reviewed handoff. Run it only on a list whose changes you have read. Keep secrets out of the commands: they are stored in Git and printed.

---

## 12. Parallel Tasks with Git Worktrees

Two agents in one folder overwrite each other's files and switch each other's branches. A Git worktree gives each task its own folder and branch, with one shared history.

> **Your review time is the bottleneck, not the number of agents.** Do not run more agents in parallel than you can review thoroughly. Two is a good start and three is a lot; if finished tasks wait for you, start fewer.

1. **Plan tasks that do not overlap.** Ask `@arch` for owned_paths without common files.
2. **Commit the plan** and the handoffs, then create one folder per extra task, from the project folder and the commit that holds the plan:
   ```powershell
   powershell -ExecutionPolicy Bypass -File .harness\scripts\spawn-worktree.ps1 -Task T-002
   ```
   This creates `../<project>-T-002` on the branch `feat/<name of the task file>` and the skill copies for each AI tool. It refuses when the owned_paths overlap with another open task, also one that is still `PENDING`, or cannot be read. Do overlapping tasks one after the other, on normal branches. Files in `docs/inputs/` that are not committed are not in the new folder.
3. **Prepare the new folder.** Files that Git ignores are not in it: restore the dependencies and add local settings first, then run `.harness\scripts\init.ps1` there (it checks the setup and runs the build). Two running apps also need different ports and test databases.
4. **Open each folder in its own window** with its own agent session. Each task follows the normal flow with its own handoff and independent review.
5. **Merge one task at a time.** Then merge the main branch into the other task branches and run `.harness\scripts\preflight.ps1 -Test` again.
6. **Clean up** after the merge. Git refuses to remove a folder with uncommitted changes; look at them instead of forcing it:
   ```powershell
   git worktree remove ../<project>-T-002
   ```

Two checks work together:

| Check | Compares | When |
| :--- | :--- | :--- |
| `spawn-worktree.ps1 -Task <id>` | The owned_paths patterns of the task with those of all open tasks, `PENDING` included | Before the work starts |
| `validate-handoff.ps1 -CheckGitDiff` | Files the task changed with the owned_paths of tasks in progress, also on other local and fetched branches. The task that started first keeps the file | During the work, before each status commit |

Both checks see only **committed** handoffs of other branches, so commit `IN_PROGRESS` before editing code. On another computer, push the branch and fetch it here first. Neither check finds tasks that change different files but depend on each other, such as an API and its caller: do those one after the other.

---

## 13. Goal vs. Scheduled Automations

| | One-shot goal | Scheduled run |
| :--- | :--- | :--- |
| **Use for** | One task with a clear end | The same check again and again |
| **Ends** | When the condition is met, or at a limit you set | Usually only when you stop it |
| **Tools** | `/goal` ([prompt and support per tool](QUICKSTART.md#give-a-whole-task-at-once-with-a-goal)) | See below |
| **Examples** | "Complete T-001 up to `REVIEW_PASSED`" | Watch a CI run, nightly tests, weekly search for dead code |
| **Main danger** | It weakens the goal to reach it | Nobody reads the results any more |

| Scheduled with | Good for | Keep in mind |
| :--- | :--- | :--- |
| `/loop` in Claude Code | Watching something for some hours, e.g. a CI run or a deployment | Runs only while that session is open and idle. Recurring runs expire after some days |
| Scheduled tasks in the Claude desktop app | Daily or weekly checks that need your local files | The app must be open and the computer awake. Each run starts a fresh session |
| GitHub Actions `schedule` (cron) | CI hygiene and cleanup reports: nightly tests, dependency audits, flaky test search | Runs without your computer, on the latest commit of the default branch, in UTC unless you set a time zone. Prefer plain scripts; an AI step needs its own credentials and a cost limit |

Rules for both:
- **A schedule is not a yes.** Nobody is there to confirm a summary, so a scheduled run only looks and reports. Changes start as a normal task with the user's yes. For the Weekly Cleanup Loop (Section 9), schedule at most step 1.
- **Set limits**: a done condition that a command can check, a maximum number of turns or minutes, and what it must not do.
- **Changes to `.github/workflows/`** are high-risk: Standard Lane, and always ask before pushing them.
- **Switch it off** when nobody has read its reports for two weeks.

### Self-Check: 4 Risks of Long-Running Automation

Go through this list before you start a long run, and weekly while one is active. If you cannot tick a box, stop the automation and close that gap first.

- [ ] **Verification Debt**: skipping real verification because the output "looks right". *Check*: every finished task has the exit codes of commands that really ran, and nothing marked `NOT VERIFIED` was accepted silently.
- [ ] **Comprehension Rot**: merging faster than the team can understand the codebase. *Check*: someone on the team can explain each change merged this week without asking the AI. The Fresh Session Test (Section 10) shows the same for the documentation.
- [ ] **Cognitive Surrender**: rubber-stamping AI output without critical review. *Check*: you opened the diff and tried the feature before `APPROVED`, and you can remember the last time you rejected something.
- [ ] **Context / Token Bloat**: stretching long sessions instead of resetting cleanly via handoffs. *Check*: each task starts in a new session, and a long one ends with a `Session Checkpoint` in the handoff (`.harness/rules/core.md`, Section 4).
