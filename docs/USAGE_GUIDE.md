# Usage Guide — AppInHouse-Agents (Enforced Harness)

This guide explains how to bootstrap a new project with **AppInHouse-Agents**, run day-to-day workflows across multiple AI IDEs, enforce quality/security gates, and plug in external skills or MCP tools.

> For a short guide to daily work, see [QUICKSTART.md](QUICKSTART.md).

---

## 1. Bootstrapping a New Project (5 Minutes)

1. **Add the harness to your repository** (skip this if it is already there):
   - New or existing repository: run `scripts\install-harness.ps1 -Target <repo>` from a checkout of the template (see [Section 8](#8-installing--updating-the-harness)).
   - New repository on GitHub: click **Use this template**.
2. **Fill in project facts** (keep 100% truthful to your codebase):
   - `.agent/knowledge/01-project-overview.md` — business objective, modules, security boundaries (keep `<Project Name>` for now).
   - `.agent/knowledge/02-tech-stack.md` — exact runtime, frameworks, database, test stack, and how to install and start the project from scratch (Environment & Startup Readiness).
3. **Configure the project** in `harness.config.json`:
   ```json
   {
     "mainBranch": "main",
     "releaseMode": "ask",
     "lintCommand": "dotnet format --verify-no-changes",
     "buildCommand": "dotnet build --no-incremental",
     "testCommand": "dotnet test --no-build",
     "e2eCommand": "npx --no-install playwright test",
     "extraHighRiskPatterns": ["^src/billing/"]
   }
   ```
   - `mainBranch`: default base for diff checks. If it is not `main`, also change `branches:` in `.github/workflows/ci-pr.yml` and `base_ref` in the handoff templates.
   - `releaseMode`: `ask` (default) = agents ask before every push and merge; `auto` = after you approve a task, agents push, open the PR, and merge it once CI passes. The installer sets it (`-Mode ask|auto`); changing it later is this one line. Rules: "Release Mode" in [`00-request-intake.md`](../.agent/workflows/00-request-intake.md).
   - `lintCommand`, `buildCommand`, `testCommand`, `e2eCommand`: what `scripts/preflight.ps1` runs, in this order. Each command passes or fails by its **last** exit code, so use one command, or a script that stops at the first error. Each one runs in its own PowerShell process that starts in the repository root, so a `cd` or a variable set in one does not reach the next, and `exit` is safe; only PowerShell objects printed right before an `exit` can get lost, so add `| Out-Host` to them. The tools they call must already be installed.

     | Layer | Command | Runs | If empty |
     | :--- | :--- | :--- | :--- |
     | 1. Static/Lint | `lintCommand` | Always | Skipped |
     | 2. Build & Test | `buildCommand`, `testCommand` | Build always, tests with `-Test` | **FAIL** (Template Mode: warning) |
     | 3. End-to-End | `e2eCommand` | Only with `-E2E` | **FAIL** with `-E2E` (Template Mode: warning) |

     When lint fails, build and tests still run, so you see all problems at once. End-to-end tests are skipped when any earlier check failed. `lintCommand` and `e2eCommand` are optional: a config without them works as before. CI runs `preflight.ps1 -Test`, so it includes lint but not end-to-end tests; to run those in CI, add `-E2E` to that line in `ci-pr.yml` and install what they need.
   - `extraHighRiskPatterns`: regexes for paths that must use the Standard Lane, added to the built-in list (which cannot be reduced here).
   - In `ci-pr.yml`, fill in the `PROJECT TOOLCHAIN` step with whatever the configured commands need.
4. **Bootstrap, sync & verify baseline health**:
   ```powershell
   powershell -ExecutionPolicy Bypass -File scripts\init.ps1
   ```
   At the end, `[TODO]` lines name what is still open: the knowledge files while `<Project Name>` is there, and an empty `buildCommand` or `testCommand`. They are reminders and do not change the exit code.
   *(Note: While `.agent/knowledge/01-project-overview.md` still contains `<Project Name>`, the repo runs in **Template Mode**, where unconfigured `buildCommand`/`testCommand` and PRs without handoffs emit warnings. Once you replace `<Project Name>`, those checks strictly **FAIL**. The main branch decides: putting the placeholder back on a task branch has no effect.)*
5. **Check readiness before you leave Template Mode**: go through the 4 points at the end of `.agent/knowledge/02-tech-stack.md` (environment runs from scratch, a sample test passes, `PROGRESS.md` and `handoff-status.ps1` work, the first task is clear). Then replace `<Project Name>` in the first task. No script checks this list.

---

## 2. Choosing the Right Execution Lane

Before creating a task, classify it by **risk** (not just file count):

| Change Type | Lane | Template |
| :--- | :--- | :--- |
| Low-risk, isolated fix (CSS, copy, small non-security bug, ≤ 3 files) | **Fast Lane** | `docs/handoffs/MINI-TASK-TEMPLATE.md` |
| New feature, multi-module change, or API contract change | **Standard Lane** | `docs/handoffs/TASK-TEMPLATE.md` |
| **ANY** DB migration/schema, AuthN/AuthZ, Security, Secrets, or Prod CI/CD change *(even 1 file)* | **Standard Lane (Mandatory)** | `docs/handoffs/TASK-TEMPLATE.md` |

> `scripts/validate-handoff.ps1` automatically rejects `lane: FAST` if `risk_level` is `HIGH`/`CRITICAL`, if actual diff exceeds 3 changed files (excluding handoff & `PROGRESS.md`), or if whitelist/actual changed files touch `migration`, `schema`, `auth`, `security`, `secret`, `.github/workflows`, the harness itself (`scripts/`, `.agent/`, IDE adapter files, `AGENTS.md`, handoff templates, `harness.config.json`, `.harness-lock`), or a pattern in `extraHighRiskPatterns`.

---

## 3. Day-to-Day Prompt Playbook

### Step 0 — Just Say What You Want
Type the request in plain words, for example `I want users to be able to export orders to Excel`. The agent reads the repository, asks what is unclear, sends a short summary, and changes nothing until you say yes. After that it runs Steps A–C and stops at `REVIEW_PASSED`, or earlier when it needs a decision. Questions and off-topic messages are answered without touching files, and work on another project or the whole workspace is confirmed by name first. It asks again before deploy, deletion, and final approval, and before push and merge unless `releaseMode` is `auto`. Rules: [`.agent/workflows/00-request-intake.md`](../.agent/workflows/00-request-intake.md).

The prompts below are for running each step yourself.

### Step A — Plan a Wave (Standard Lane)
1. Drop your raw requirements/specs into `01_Input/` *(your folder: edit it whenever you like; agents only read it)*.
2. Prompt `@arch`:
   > `@arch Read PROGRESS.md and 01_Input/<spec>.md. Inspect the live codebase, create a Wave plan at 02_Process/plans/PLAN-wave1.md (plus an ADR in docs/architecture/ if needed), and create the first Task Handoff (TASK-001) in docs/handoffs/<module>/ using TASK-TEMPLATE.md.`

### Step B — Implement the Task
Prompt `@be`, `@db`, or `@fe` (or combine them):
> `@be @db Implement docs/handoffs/<module>/TASK-001-*.md strictly within its YAML whitelist, including any README.md update it lists. Commit your code, run scripts/preflight.ps1 -Test and scripts/validate-handoff.ps1 -CheckGitDiff -CheckCommit, record verification.commit + verification.preflight: PASSED and Section 4 evidence, then commit the handoff and set status: READY_FOR_REVIEW.`

> **Tools**: agents use only what is installed. If something is missing, they stop and ask with the exact install command; what they could not check is reported as `NOT VERIFIED`. In Claude Code, install commands also show a confirmation.
>
> **State**: every status change is its own commit, so any agent can continue from the handoff after a crash or a closed chat. Two tasks in progress cannot change the same file: the one that started first keeps it. Rules: `.agent/rules/07-agent-state-rules.md`.

### Step C — Independent QA & Security Review (Max 3 Rounds)
The reviewer must not be the agent that wrote the code. If the tool has subagents, start the prompt below with `Give this to one new subagent, do not review it yourself:`; the subagent has its own context. If not, open a **new session** or switch IDE (e.g., Gemini reviewing Claude's code) and use the prompt as it is. Support per tool: [`IDE-ADAPTER-MATRIX.md`](compatibility/IDE-ADAPTER-MATRIX.md).
> `@qa @sec Read AGENTS.md, the SKILL.md of both roles and every file in their Read First sections. Independently review docs/handoffs/<module>/TASK-001-*.md per docs/roles/CODE_REVIEWER.md. Stay strictly read-only on source code, re-run preflight and validate-handoff -CheckGitDiff -CheckCommit, append review_history (reviewer != implementer), update review_round, review_verdict, and status in YAML frontmatter, and log findings in Section 5.`

- **Right after each review, before anyone fixes the findings**: check with `git status --short` and `git log --stat` that the commits made after the latest `READY_FOR_REVIEW` commit changed only the handoff file. The validator does not catch every edit by a reviewer (see the matrix above).
- **If `CHANGES_REQUESTED` (Rounds 1–2)**: Send the findings back to `@be` / `@fe` to fix, re-run preflight, and re-submit for review.
- **If Round 3 still has Blocker/Major**: Reviewer sets `status: BLOCKED_RESCOPE`. Stop coding; there is no 4th round. Reconsider the task with `@arch`:
  > `@arch TASK-001 hit BLOCKED_RESCOPE after 3 review rounds. Explain why each round failed, check the requirement and the approach with me, and propose options. After my yes, create a new handoff (supersedes: TASK-001) and close TASK-001 as FAILED, or as CANCELLED if I drop it.`

### Step D — Document, Approve & Release
Once `status: REVIEW_PASSED` (only the handoff and `PROGRESS.md` may change from here, apart from merging the main branch into the task branch; `README.md` belongs in Step B):
> `@doc Update PROGRESS.md truthfully against the codebase.`  
> `@arch Verify all ACs and sign APPROVED in Section 6 (update YAML status: APPROVED).`  
> `@ops Run scripts/preflight.ps1 -Test -RequireCleanWorkingTree and scripts/validate-handoff.ps1 -CheckGitDiff -CheckCommit, verify zero leaked secrets, push the feature branch, and open a PR. Follow releaseMode for push and merge.`

After a full Wave is `APPROVED`, ask `@doc` to publish human-facing guides or summary reports into `03_Output/guides/` or `03_Output/reports/`.

---

## 4. Using Multiple AI Tools / IDEs Together

Every tool reads the **same Core** (`AGENTS.md` + `.agent/` + `docs/`). What a role must read is listed once, in the **Read First** section of its `.agent/skills/<role>/SKILL.md`; the files of each tool only point there, and `scripts/verify-adapters.ps1` (also in CI) fails when one keeps its own list, misses the pointer, or names a missing file (a warning for entry files such as `CLAUDE.md`, which a project may own). No script can make a model read a file: agents record what they read under `Context read` in the handoff, which reviewers can question but no script verifies. The gates check the work itself.

| Tool / IDE | Auto-Discovered Adapter | How to Use |
| :--- | :--- | :--- |
| **Antigravity / Gemini** | `GEMINI.md`, `AGENTS.md`, `.agents/skills/` | Use `@arch`, `@qa`, `@doc`, etc. directly in chat. |
| **Claude Code** | `CLAUDE.md`, `.claude/agents/`, `.claude/skills/`, `.claude/settings.json` | Invoke subagents or `@alias`; `UserPromptSubmit`, `PreToolUse` & `Stop` hooks run locally as an assistant guardrail (**CI `ci-pr.yml` is the authoritative gate**). |
| **Cursor IDE** | `.cursor/rules/*.mdc`, `.cursor/commands/`, `.cursor/skills/` | Use `/plan-wave`, `/implement-task`, `/review-task`, `/release-task` in chat. |
| **GitHub Copilot** | `.github/copilot-instructions.md`, `.github/prompts/`, `.github/skills/` | Trigger prompt files in Copilot Chat; PRs use `.github/PULL_REQUEST_TEMPLATE.md` & `ci-pr.yml`. |
| **Windsurf / Codex CLI** | `.windsurfrules`, `AGENTS.md` | Prompt directly with `@alias`. |

### Adding a New IDE in the Future
Do **not** touch `.agent/` or `AGENTS.md`. Create a single ~10-line adapter file in the new IDE's discovery path that tells the agent to read `AGENTS.md`, then the `.agent/skills/<role>/SKILL.md` of its role and every file in its **Read First** section. `.windsurfrules` is a good example to copy.

---

## 5. Plugging In External Skills & MCP Tools

### External / Temporary Skills (Outside Git)
Keep personal or shared company skills in a separate local folder (e.g., `D:\Shared-Skills`):
1. Copy `.agent/local.config.example.json` to `.agent/local.config.json` *(gitignored)* and list your external skill folders:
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
   powershell -ExecutionPolicy Bypass -File scripts\sync-adapters.ps1
   ```
   Core project skills in `.agent/skills/` always take precedence if names collide. External skills are synced **only** to local gitignored mirrors (`.agents/`, `.claude/`, `.cursor/`), never to `.github/skills/`.

### The Project's Own Skills (Committed)
Skills the project already has in `.agents/skills/`, `.claude/skills/`, `.cursor/skills/` or `.github/skills/` stay as they are: the sync only replaces or removes skills it generated. If a project skill has the same name as a harness or external skill, the sync keeps the project's version and prints `[WARN]`; rename one of the two. In `.github/skills/`, the 8 harness skill names are reserved.

### MCP Tools
- **IDE/Plugin Built-in MCPs** (Antigravity Plugins Manager, Cursor Global MCP, VS Code User Settings, Claude Global) work out of the box — no repo config required.
- **Guardrail**: `@qa` / `@sec` must only use MCP tools in **read-only** mode, and no MCP tool may modify `01_Input/` or expose secrets/PII.

---

## 6. Harness Scripts Reference (PowerShell 5.1 & pwsh 7+)

| Script | Purpose | Key Flags |
| :--- | :--- | :--- |
| `scripts/init.ps1` | One-command bootstrap: syncs adapters, verifies adapters, runs preflight, and reminds of open setup steps | `-ExtraSkillDirs` |
| `scripts/handoff-status.ps1` | Dashboard of all tasks, lanes, AC progress, stale verification, and `review_round/3` alerts | `-Module <name>`, `-Json` |
| `scripts/validate-handoff.ps1` | Enforces YAML schema, `implementer != reviewer`, `@sec` review of high-risk changes, no overly broad whitelist, links between a `FAILED` task and its successor, Fast Lane (≤3 files & risk), State Machine without skipped steps, no file changed by two tasks in progress, Circuit Breaker, ancestor commit-binding, and PR-scoped Whitelist. Skips handoffs without YAML that were already in the base branch | `-Path <file>`, `-BaseRef <ref>`, `-CheckGitDiff`, `-CheckCommit`, `-RequireApproved` (CI) |
| `scripts/preflight.ps1` | Checks Git status, Handoff validity, Lint, Build, Tests, and End-to-End tests | `-Test`, `-E2E`, `-RequireCleanWorkingTree`, `-BaseRef <ref>` |
| `scripts/sync-adapters.ps1` | Validates `SKILL.md` frontmatter and syncs `.agent/skills/` (+ external dirs to local mirrors only); leaves the project's own skills alone | `-Sync`, `-Check`, `-ExtraSkillDirs`, `-Targets` |
| `scripts/tests/run-tests.ps1` | Regression tests for the gates above, run in a temporary Git repo (also in CI) | — |
| `scripts/verify-adapters.ps1` | Smoke-tests adapter entrypoints, Claude hooks JSON, rules, prompts, and skill sync | `-CiOnly`, `-ExtraSkillDirs` |

---

## 7. Harness Acceptance Checklist

Before considering a project's Harness setup production-ready, verify:
- [ ] All active IDEs load `AGENTS.md` and role skills cleanly (`scripts/init.ps1` passes).
- [ ] `scripts/sync-adapters.ps1 -Check` passes, external skills stay out of `.github/skills/`, and drift is detected.
- [ ] `scripts/validate-handoff.ps1 -BaseRef origin/main -CheckGitDiff -CheckCommit -RequireApproved` runs in CI (`ci-pr.yml`) on exact PR head SHA.
- [ ] `verification.commit` is ancestor-verified (committing handoff / `PROGRESS.md` or merging the main branch after preflight passes; editing code after preflight fails).
- [ ] `scripts/tests/run-tests.ps1` passes, and branch protection on the main branch requires the `ci-pr.yml` check.
- [ ] `implementer != review_history[].reviewer` is enforced (declarative Maker–Checker guard).
- [ ] `lane: FAST` fails when diff has > 3 non-handoff/non-PROGRESS files or touches DB/Auth/Security/CI paths.
- [ ] Users can change `01_Input/` freely; in Claude Code, `protect-input-guard.ps1` blocks agent writes to it (`scripts/tests/input-guard-tests.ps1` passes).
- [ ] The 4 readiness points in `.agent/knowledge/02-tech-stack.md` are checked.
- [ ] Outside Template Mode, missing `buildCommand`/`testCommand` or PRs without handoffs fail strictly.
- [ ] All PowerShell scripts execute cleanly on Windows PowerShell 5.1 and `pwsh` 7+.

---

## 8. Installing & Updating the Harness

Run from a clean, up-to-date checkout of the **template repository** (the script is not copied into projects). The same command installs and updates; add `-DryRun` to preview:

```powershell
git pull
powershell -ExecutionPolicy Bypass -File scripts\install-harness.ps1 -Target D:\Projects\MyApp -DryRun
powershell -ExecutionPolicy Bypass -File scripts\install-harness.ps1 -Target D:\Projects\MyApp
```

The target must be a Git repository without uncommitted changes. The script never commits.

| File in the project | On install / update |
| :--- | :--- |
| Harness file, not edited by the project | Added / replaced with the new version |
| Harness file, edited by the project only | Kept |
| Harness file, changed on both sides (or already present at first install) | Kept; the new version is written to `<file>.harness-new`. Merge it, then delete the `.harness-new` file |
| Harness file, deleted by the project | Stays deleted. Note that `verify-adapters.ps1` (run by `init.ps1` and CI) expects the shipped IDE adapters and the 8 role skills to exist |
| Project file: `PROGRESS.md`, `harness.config.json`, `.agent/knowledge/`, `06-lessons-learned.md`, `01_Input/`, `02_Process/`, `03_Output/`, `docs/runbooks/` | Created once, never updated |
| Existing `01_Input/` | Never touched, not even to add a `README.md` |
| `.gitignore` | Missing harness entries are appended |
| `README.md` | Never touched |

`.harness-lock` records the installed version and the original hash of each file. Commit it; do not edit it.

**After an update**: review `git diff`, resolve every `.harness-new` file, run `scripts/init.ps1`, then commit. Once the project is out of Template Mode, the update needs a Standard Lane handoff like any other change, reviewed by `@qa + @sec` because it changes the harness itself, with this whitelist:

```yaml
whitelist:
  - "AGENTS.md"
  - "CLAUDE.md"
  - "GEMINI.md"
  - ".windsurfrules"
  - ".gitignore"
  - ".harness-lock"
  - ".agent/**"
  - ".claude/**"
  - ".cursor/**"
  - ".github/**"
  - "docs/**"
  - "scripts/**"
```

---

## 9. Ongoing Maintenance: Weekly Cleanup & Harness Simplification

Reviews check one task at a time, so small debts between tasks add up. These two routines keep the project and the harness lean. Nothing starts them automatically: the user asks for them, for example with the prompts below.

### Weekly Cleanup Loop

> `@arch Run the weekly cleanup from Section 9 of docs/USAGE_GUIDE.md: only look first, then show me the findings and propose the tasks.`

**1. Look (read-only).** Go through the checklist and report each finding with its path in the chat. Change no file yet:
- [ ] **Dead code**: unused files, functions, dependencies, and feature flags. Also search configuration, reflection, routes, and scripts before calling something unused.
- [ ] **Debug leftovers**: temporary logs, commented-out code, and `TODO`/`FIXME` without an owner or a task. A `TODO` that still matters becomes a task; the rest is deleted.
- [ ] **Flaky tests**: run the full suite several times on the same commit. Fix the cause; never delete, skip, or weaken a test to get a green run.
- [ ] **Doc drift**: compare `README.md`, `PROGRESS.md`, `.agent/knowledge/`, and the runbooks with the code (Rule 05). Check that commands and paths in them still exist.
- [ ] **Repeated review findings**: a mistake found 2 times or more becomes a lint rule or test (Rule 03, item 5).
- [ ] **Quality Document**: propose a new row for each module that changed since its last row, graded as described in [`QUALITY-TEMPLATE.md`](QUALITY-TEMPLATE.md). The rows are written in step 3.

**2. Choose.** Start with the module that has the lowest grade. Take only what fits into the week; the rest stays under `Top Debt / Next Cleanup Action`.

**3. Clean up.** Cleanup is a normal change, so the normal flow applies:
- Summary and the user's yes first, then **a separate branch** (e.g. `chore/cleanup-<module>`) and a handoff. Never clean up inside a feature branch.
- Choose the lane by risk (Section 2): Fast Lane for at most 3 low-risk files, Standard Lane for everything else. Fixes in `.agent/` (also `.agent/knowledge/`) or `harness.config.json` always need the Standard Lane.
- One kind of cleanup per task, with no change in behavior. A bug found on the way gets its own task.
- The first task of the week also writes the rows proposed in step 1 (create `docs/QUALITY.md` from the template if it is missing). They describe the modules **before** the cleanup; the cleaned module is graded again in the next weekly run. If there is nothing to clean up, the rows get a small task of their own.
- `docs/QUALITY.md` is not a planning file: add it to the `whitelist` of that task, edit it before `READY_FOR_REVIEW`, and count it as one of the 3 Fast Lane files.

### Harness Simplification

Every rule costs context in each session, and a rule that helped an older model may only slow down a newer one. Review the harness **about once a month, or when you switch to a new model**.

> `@arch Review the harness for simplification per Section 9 of docs/USAGE_GUIDE.md. Propose at most 3 rules to try without, and change nothing yet.`

1. **Find candidates**: rules that repeat another rule, rules that a script, test, or lint already enforces, lessons in `06-lessons-learned.md` that became a check, and advice the model follows anyway. Look at the Always-On files first, because every role reads them.
2. **Try without one rule at a time**: its own branch and task, with the reason in the commit message. Shorten the text inside a file; do not delete rule files or their entries in a **Read First** section, because `scripts/verify-adapters.ps1` then fails. After changing a `SKILL.md`, run `scripts/sync-adapters.ps1 -Sync` and commit `.github/skills/` too.
3. **Watch the next 3 to 5 tasks**: did review findings, review rounds, or corrections by the user go up?
4. **Decide**: worse → bring the rule back with `git revert <commit that removed it>`, as a task of its own. Not worse → keep it out. Note the result in "Small Project-Wide Decisions" in `PROGRESS.md`, so nobody repeats the trial.

**Never switch off a safety gate, not even as a trial.** When in doubt, a rule is a safety gate. They include:
- asking before any change (Step 0), and before deploying, deleting, signing `APPROVED`, or installing something;
- human approval for production and infrastructure changes;
- push and merge as set by `releaseMode`, which only the user changes, and the cases that ask in both modes ("Release Mode" in [`00-request-intake.md`](../.agent/workflows/00-request-intake.md));
- the protection of `01_Input/`, the whitelist, the status steps, and commit binding;
- the independent review with its 3-round limit, the 5 security gates, and the protection of secrets and personal data;
- honest evidence (`NOT VERIFIED`).

**Keep in mind**:
- Treat every harness file as high-risk: Standard Lane and a review by `@qa + @sec`. The validator enforces this for most of them, but not for documents such as `docs/roles/CODE_REVIEWER.md`.
- A harness file you edited is no longer updated automatically (Section 8). If a simplification helps every project, propose it for the template repository instead.
