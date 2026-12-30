# Install AppInHouse-Agents into a Project

AppInHouse-Agents is a framework (harness) that lets several AI agents and IDEs work on one repo with one shared process. You clone this template **once**, then use it to install the harness into each project. Do not write project code in the template folder.

In this guide, `D:\Tools\AppInHouse-Agents` is where the template lives and `D:\Projects\MyApp` is your project. Replace them with your real paths.

## Requirements

- Git 2.28 or later.
- Windows PowerShell 5.1 (included in Windows 10/11). On macOS/Linux, install PowerShell 7 and replace `powershell -ExecutionPolicy Bypass -File` with `pwsh -File` in every command. The Claude Code hooks in `.claude/settings.json` also call `powershell`, so change that to `pwsh` too.

## Step 1: Clone the Template

```powershell
git clone https://github.com/longvang2312/AppInHouse-Agents.git D:\Tools\AppInHouse-Agents
```

## Step 2: Prepare the Project

**Existing project:** commit or stash all changes, then create a separate branch for the installation.

```powershell
cd D:\Projects\MyApp
git status
git switch -c chore/install-harness
```

**New project:** create a repo and a first commit, so you have a point to go back to.

```powershell
mkdir D:\Projects\MyApp
cd D:\Projects\MyApp
git init -b main
git commit --allow-empty -m "chore: initial commit"
git switch -c chore/install-harness
```

## Step 3: Install

Preview first. This command writes nothing to the project:

```powershell
cd D:\Tools\AppInHouse-Agents
powershell -ExecutionPolicy Bypass -File .harness\scripts\install.ps1 -Target D:\Projects\MyApp -DryRun
```

If it looks right, run it again without `-DryRun`:

```powershell
powershell -ExecutionPolicy Bypass -File .harness\scripts\install.ps1 -Target D:\Projects\MyApp
```

The script asks you to choose the push and merge mode:

| Mode | After you approve a finished task |
| :--- | :--- |
| `ask` (default) | The AI asks before every push and merge |
| `auto` | The AI pushes, opens the PR, and merges when CI passes, without asking again |

To skip the question, add `-Mode ask` or `-Mode auto` to the command. In both modes, the AI must still clarify before it changes anything, and always asks before a force push, a push straight to the main branch, a change to CI files, a production deploy, or deleting data.

`auto` needs CI that runs on GitHub. If CI is not enabled or is paused, the AI still stops to ask you before merging.

The script does not overwrite your existing files (only `.gitignore` gets a few lines at the end) and does not commit.

## Step 4: Merge Files with the Same Name (If Any)

If the project already has a file with the same name, for example `CLAUDE.md`, the script keeps yours and puts the harness version in `CLAUDE.md.harness-new`. For each such file:

1. Copy what you need from the `.harness-new` file into yours. `CLAUDE.md`, `GEMINI.md`, `.windsurfrules`, and `.github/copilot-instructions.md` must mention `AGENTS.md`. Files with the same name in `.claude/agents/`, `.cursor/commands/`, and `.github/prompts/` must follow the harness version, or you rename yours.
2. Delete the `.harness-new` file.

**Existing skills** in `.claude/skills/`, `.agents/skills/`, and `.cursor/skills/` stay as they are. If one has the same name as a harness skill, the script keeps yours and prints `[WARN]`; rename one of the two.

**Old handoffs** in `.harness/state/tasks/` without a YAML part at the top of the file are skipped by the checks. For a task that is still in progress, add the YAML part following `.harness/state/tasks/_TEMPLATE-STANDARD.md`, because a handoff without YAML does not allow code changes.

## Step 5: Configure the Project

From this step on, work in the project folder (`cd D:\Projects\MyApp`).

**`.harness/config.json`**: set the main branch, the push/merge mode (`releaseMode`), the build command, and the test command. Example for .NET:

```json
{
  "mainBranch": "main",
  "releaseMode": "ask",
  "buildCommand": "dotnet build --no-incremental",
  "testCommand": "dotnet test --no-build",
  "enabledRoles": ["@arch", "@be", "@fe", "@qa"],
  "highRiskPaths": []
}
```

**`.github/workflows/ci-pr.yml`**: find `PROJECT TOOLCHAIN` and add the step that installs the tools your build/test commands need, for example `actions/setup-node`. If the main branch is not `main`, also change the `branches:` line in this file and `base_ref` in the two templates in `.harness/state/tasks/`.

**`docs/project-overview.md` and `docs/tech-stack.md`**: fill in the goal, the modules, and the tech stack of the project. In `tech-stack.md`, also fill in **Environment & Startup Readiness**: version pins, the command that installs dependencies from scratch, and the command that starts the dev server.

> **Keep the text `<Project Name>` in `project-overview.md` until the installation PR is merged.** While it is there, the harness runs in Template Mode and only warns when a PR has no handoff. If you replace it too early, CI blocks the installation PR itself.

## Step 6: Check and Commit

```powershell
powershell -ExecutionPolicy Bypass -File .harness\scripts\init.ps1
git add -A
git status
git commit -m "chore: install AI agent harness"
```

`init.ps1` must end with `Workspace initialization complete.` Lines with `[TODO]` are reminders and normal at this step: one while `<Project Name>` is still there, and one that names `buildCommand` or `testCommand` if it is still empty. Commit the `.harness-lock` file too: later updates need it.

Push the branch, open a PR into the main branch, and merge when CI is green.

## Step 7: Turn On Full Control

1. On GitHub, turn on branch protection for the main branch and require the `Enforced Harness` check. Without it, a PR with red CI can still be merged.
2. Check the 4 readiness points in `docs/tech-stack.md`: the environment runs from scratch, at least one sample test passes, `.harness/state/progress.md` and `status.ps1` work, and the first task is clear. No script checks this list, but once Template Mode is off, a missing build or test command makes CI fail.
3. In the first task, replace `<Project Name>` with the real name. This task must use `_TEMPLATE-STANDARD.md` and have `docs/project-overview.md` and `docs/tech-stack.md` in its whitelist. From then on, every PR that changes code needs an `APPROVED` handoff.

To begin, put your requirement documents in `docs/inputs/`. This is your folder: add, edit, and delete files at any time, while agents may only read it. Then call `@arch` in your IDE. Daily work is described in [.harness/guide/QUICKSTART.md](.harness/guide/QUICKSTART.md).

## When Other Members Clone the Project

They do not need the template. Each person runs this once in the project folder to create the skill folders for the IDEs, because those are not stored in Git:

```powershell
powershell -ExecutionPolicy Bypass -File .harness\scripts\init.ps1
```

## Update the Harness Later

```powershell
cd D:\Tools\AppInHouse-Agents
git pull
powershell -ExecutionPolicy Bypass -File .harness\scripts\install.ps1 -Target D:\Projects\MyApp -DryRun
powershell -ExecutionPolicy Bypass -File .harness\scripts\install.ps1 -Target D:\Projects\MyApp
```

Files you changed are kept. Then do Step 4 and Step 6 again. The update PR needs a handoff; a sample whitelist is in section 8 of [.harness/guide/USAGE_GUIDE.md](.harness/guide/USAGE_GUIDE.md).

An update does not change the `ask`/`auto` mode in use. To change it, edit the `releaseMode` line in `.harness/config.json`, or add `-Mode` to the command above.

**Updating from 2.20.0 or earlier:** `AGENTS.md` and the entry files of the AI tools are short now, and each rule is in one place.

- The state machine and the review rules moved from `AGENTS.md` to `.harness/rules/core.md`, the lanes to `.harness/workflows/intake.md`, and the language rule to `.harness/rules/core.md`.
- If you changed `AGENTS.md` or a role file in `.harness/roles/`, `check-adapters.ps1` reports an error until you merge the new version: files that every role reads are listed only in `AGENTS.md`, which may have at most 80 lines and 8 KB. Put the project's own rules in `docs/`, for example `docs/domain-rules.md`.
- `@qa` is part of every review. A handoff in progress whose review names only `@sec` fails: let `@qa` review it too.

**Updating from 2.17.0 or earlier:** `tech-stack.md` has a new section, **Environment & Startup Readiness**. An update never changes this file, so copy the section from the template if you want it.

**Updating from 2.14.0 or earlier:**

- `buildCommand` and `testCommand` each run in their own PowerShell process, like lint and end-to-end tests. If `testCommand` relied on a `cd` or a variable set in `buildCommand`, repeat it in `testCommand`. Commands that used variables of `preflight.ps1` itself, such as `$repoRoot`, no longer see them; they start in the repository root.
- In a handoff in progress, every open box in the Acceptance Criteria section blocks `REVIEW_PASSED`, also when it is indented, not bold, or inside a code block or comment. Open means empty, a symbol such as `[~]`, or any text other than `x` directly before `**AC`, such as `[TODO] **AC2**`. Boxes in table cells are not seen. Keep the numbered headings of the template: the section ends at the next numbered heading.
- `sync-adapters.ps1 -Check` compares all files of a skill, not only `SKILL.md`. If it reports drift, run it with `-Sync` and commit `.github/skills/`.
- Claude Code asks before it edits `.claude/settings.json` or `.claude/settings.local.json`, or runs one of the usual commands that write or delete them.

**Updating from 2.12.0 or earlier:** all harness documents are now in English.

- `docs/QUICKSTART.vi.md` is replaced by `.harness/guide/QUICKSTART.md`. The old file is removed unless you changed it; update your own links to it.
- Agents now write files in English, including handoffs, plans, and reports. Text that your application shows to its users is not affected, and files that already exist in another language keep it. The full rule is `.harness/rules/core.md`, Section 1, item 5.

**Updating from 2.11.0 or earlier:** the list of files each role must read is now in one place, the **Read First** section of `.harness/roles/<role>.md`.

- 6 duplicated rule files in `.cursor/rules/` (01 to 03) and `.github/instructions/` are removed, except those you changed.
- If you changed a role file in `.harness/roles/`, the 8 files in `.claude/agents/`, the Cursor commands, or the Copilot prompts, `check-adapters.ps1` reports an error until you merge the new version: these files only point to the role files and hold no reading list of their own. For entry files such as `CLAUDE.md` and `GEMINI.md` it only warns. Put the project's own rules in `docs/`, for example `docs/domain-rules.md`.

**Updating from 2.10.0 or earlier:** there are two more checks on handoffs in progress:

- **No skipped statuses:** every status change is a commit. If you see `Status jump`, set the status back to the one named in the message, commit, then go on step by step.
- **Two open tasks do not change the same file:** if you see `File conflict` with a task that was dropped long ago, set that task to `CANCELLED` (with `closed_reason`) and commit on its branch. Old handoffs that were merged while still `REVIEW_PASSED` hold no files, so they need no change.

**Updating from 2.9.0 or earlier:** the checks are stricter, so handoffs in progress may report errors:

- Whitelist patterns such as `**` or `**/*.cs`: name the folder, for example `src/orders/**`.
- High-risk tasks (database, login, security, CI, harness files) must be reviewed by `@sec`: `reviewer: "@qa + @sec"`. The harness update PR is one of them.
- The reviewer can only be `@qa` or `@sec`.
- New handoffs without the `requirements_confirmed` line: add the date you agreed.

Handoffs that are finished and merged are not affected.

**Updating from 2.8.0 or earlier:** a project without a `releaseMode` line counts as `ask`. If you changed `.claude/settings.json`, remove the 4 `git push` / `git merge` lines from `permissions.ask` when you merge and add the `release-guard.ps1` hook; if you keep those 4 lines, Claude Code still asks even in `auto` mode.

**Updating from 2.6.1 or earlier:** the project's `.gitignore` still has the three lines `.agents/skills/`, `.claude/skills/`, and `.cursor/skills/`. To commit your own skills in these folders, run `init.ps1` and then delete those three lines.

## Undo

**Not committed yet:**

```powershell
cd D:\Projects\MyApp
git restore .
git clean -nd
git clean -fd
```

`git clean -nd` lists the files that would be deleted. Read the list carefully before you run `git clean -fd`, because that command permanently deletes every new file that is not committed, including files you created.

**Already committed:** find the commit ID with `git log --oneline`, then run `git revert <commit-id>`.

## Common Errors

| Message | What to do |
| :--- | :--- |
| `The target repository has uncommitted changes` | Commit or stash the changes in the project, then run again |
| `The template repository has uncommitted changes` | A file in the template folder was changed. Discard or commit that change |
| `Target is not the root of a Git repository` | Point `-Target` to the root folder of the repo, or run `git init` there |
| `Target already has harness ..., newer than this checkout` | Your template is out of date, run `git pull` in the template folder |
| `does not reference expected contract pattern 'AGENTS\.md'` | The named file does not mention `AGENTS.md` yet, see Step 4 |
| `buildCommand is not configured` | Fill in `buildCommand` in `.harness/config.json` |
| `Diff has ... changed file(s) without any added or modified handoff` | The PR has no handoff. If this is the installation PR, see the note about `<Project Name>` in Step 5 |
