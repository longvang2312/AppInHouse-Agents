# Quick Start: Building a Project with AI Agents

For people who work every day in a project where this harness is **already installed**. If it is not installed yet, read the [installation guide](https://github.com/longvang2312/AppInHouse-Agents/blob/main/INSTALL.md) first.

You give the requirements and make the decisions. The agents plan, write code, and review. Each piece of work is a **task**, recorded in a **handoff** file in `.harness/state/tasks/`: the goal, the files that may be changed (owned_paths), the acceptance criteria, and the review results.

You can type to the AI in any language, and it answers in yours. The prompts below are examples: translate or reword them as you like. The files that agents write are in English, except text that your application shows to its users, or a file for which you ask for another language.

## Start a Session

Open the project folder in your IDE (not the template folder) and type in the chat:

> Read AGENTS.md and .harness/state/progress.md, and tell me where we are.

To see the status of all tasks yourself:

```powershell
powershell -ExecutionPolicy Bypass -File .harness\scripts\status.ps1
```

Open the project folder itself, not a parent folder that holds several projects. In a parent folder, the AI may not read `AGENTS.md`, and the Claude Code guards do not run.

## The Simplest Way: Say What You Want

You do not need to remember any command. Type a normal sentence. The AI asks what is unclear, sends a summary, and waits for your yes before it starts:

> **You:** I want to export the order list to Excel.
>
> **AI:** I looked at the Orders page. Please decide 3 points:
> 1. Which orders? a) Those matching the current filter *(recommended)* b) All
> 2. Who can export? a) Managers only *(recommended)* b) Everyone who can see the page
> 3. Include customer phone numbers? a) No *(recommended)* b) Yes
>
> **You:** 1a, 2a, 3b
>
> **AI:** Summary:
> - Goal: managers download the order list for reconciliation.
> - Will do: an Export to Excel button that follows the filter, with a phone number column, visible to managers only.
> - Will not do: PDF export, automatic emails.
> - Done when: the downloaded file has exactly the filtered orders; a normal employee who calls it directly is also refused.
> - Decided by me: at most 10,000 rows per export, so the server does not hang.
> - How: 1 task, STANDARD lane because it involves permissions.
>
> Shall I start?
>
> **You:** ok

Before that "ok", the AI must not create or change any file. After it, the AI plans, writes code, tests, and reviews on its own. It stops to ask only when:

- something comes up that is not in the summary, or 3 review rounds did not pass;
- it is about to sign the approval, deploy, or delete data;
- it is about to push or merge, if the project is in `ask` mode (the default). In `auto` mode, once you approved the task, the AI pushes, opens the PR, and merges when CI passes.

Change the mode with the `releaseMode` line in `.harness/config.json`.

If you change your mind at the summary, just say so and the AI writes a new one. To go faster, answer "use your recommendations". If the AI starts without asking, type: `Stop, follow .harness/workflows/intake.md.`

### How the AI Reads Your Message

| You type | The AI |
| :--- | :--- |
| A question about the project: "How far is T-001?", "Can we export to Excel?" | Reads the project and answers, changes nothing |
| A change: "I want to export to Excel" | Asks what is unclear, sends a summary, waits for your yes, then works |
| Work on several projects: "Clean up the old worktrees" | Lists the projects and folders it would touch, waits for your yes |
| Work on another project: "Fix it in Platform" | Confirms the project and reads its rules before working |
| Something unrelated: "What is DryRun?" | Answers directly, creates no handoff |
| Unclear which project: "Fix the login bug" | Asks which project you mean |

You can ask a question while the AI works on a task: it answers and continues. The summary always names the project, so check that line before you say "ok".

This is a rule the AI must follow, not an absolute lock. Claude Code has one more guard: if the AI changed code without its own branch, without a handoff, or reviewed its own work, it is held back to finish the job, at most 3 times, and then tells you what is still missing. For more certainty, start the session in a planning-only mode (Plan mode in Claude Code): the AI can then only read until you approve.

The rest of this page shows how to control each step yourself.

## Build a Feature: 5 Steps

The example below builds a login feature as task `T-001`. The quoted lines are what you type to the AI.

### Step 1: Give the Requirements

Create `docs/inputs/login.md` and write what you want in plain words: who uses it, what they can do, and which cases must show an error. Put documents, images, or sample files in `docs/inputs/` too, then commit.

This is your folder: add, edit, and delete files at any time. Agents may only read it. If you change it on a branch that also holds code, the AI asks whether those changes are yours and writes the date of your answer into the handoff (`inputs_confirmed`); without it, CI fails. Changes on a branch of their own need nothing.

### Step 2: Plan

Create the branch `plan/login`, then type:

> @arch Read docs/inputs/login.md, write a plan in .harness/state/plans/ and create handoff T-001.

Read the handoff and check three points:

- Is the goal what you meant?
- Does the owned_paths contain every file that must change, including `README.md` if installation or configuration changes?
- Are the acceptance criteria clear enough to check?

If so, open a PR and merge the plan on its own into the main branch. Do not mix it with code: CI would report the plan file as outside the owned_paths.

### Step 3: Write the Code

Create a new branch from the main branch, for example `feat/login`, then type:

> @be Do T-001 strictly within the owned_paths, run the tests, commit, then set READY_FOR_REVIEW.

Use `@fe` for the user interface and `@db` for the database.

### Step 4: Review

Whoever wrote the code must not review it. There are 2 ways:

- **Your tool has subagents** (helper AIs that the main AI starts; they run separately and do not see the chat of the one who wrote the code): type the line below in the current session. [This table](IDE-ADAPTER-MATRIX.md) shows whether your tool has them. Only Claude Code was tried; for the other tools we rely on the vendor's documentation.

> Give a new subagent the roles @qa and @sec to independently review T-001 per .harness/rules/review.md. The subagent must read AGENTS.md, the files of both roles in .harness/roles/ and every file in the Read First section of each. It must not change code.

For a large task you can add `Run @qa and @sec as parallel workers.` It is faster, costs more tokens, and still counts as one round.

- **Your tool has no subagents**: open a new chat session or use another AI, then type:

> @qa @sec Independently review T-001 per .harness/rules/review.md.

"Must not change code" is an instruction, not a lock. The validation script catches only a part: a reviewer who changes code and also records the new commit in the handoff still passes. So check 2 things **right after each review**, before anyone starts fixing:

1. `git status --short`: no file is left half-edited.
2. `git log --stat` (newest commit on top): look only at the commits **above** the latest commit that set `READY_FOR_REVIEW`. Those are the reviewer's commits and may contain only the handoff file and `.harness/state/progress.md`. Code commits below it belong to whoever wrote the code and do not count.

If the commit messages do not tell you which commit set `READY_FOR_REVIEW`, run `git log -p -- .harness/state/tasks/` and look for the line `+status: READY_FOR_REVIEW`, or ask the AI.

If the reviewer changed any other file, do not accept the result: let the one who wrote the code check it, then review again.

| Result | What to do next |
| :--- | :--- |
| `REVIEW_PASSED` | Go to Step 5 |
| `CHANGES_REQUESTED` | Go back to Step 3: `@be Fix the review findings of T-001.` Then review again |
| `BLOCKED_RESCOPE` | 3 rounds did not pass. Stop completely, there is no 4th round. See right below |

**When 3 review rounds did not pass**, the requirement or the approach is usually the problem, and more fixes rarely help. Type:

> @arch T-001 is BLOCKED_RESCOPE. Explain why each round failed, go over the requirement and the approach with me, then give me options.

After you choose a direction and agree to the new summary:

- Try another approach: the AI creates a new handoff (for example `T-002`), the review rounds start again from zero, and `T-001` is closed as `FAILED`.
- Drop it: the AI closes `T-001` as `CANCELLED`.

Closed handoffs are kept for reference and no longer allow code changes.

After the review passed, do not change code or `README.md` any more. If you do, test and review again. Merging the main branch into the task branch (no rebase) needs no new review, unless the main branch changed a file of the task too: then test and review again, even when Git merged it automatically.

### Step 5: Approve and Merge

Try the feature yourself. If it is what you wanted, type one after the other:

> @arch Check the acceptance criteria, sign APPROVED for T-001, run .harness/scripts/status.ps1 -UpdateProgress, and commit both files.

> @ops Run preflight, push the branch and open a PR.

Merge when CI is green, then go to the next task. In `auto` mode, `@ops` merges when CI is green.

## Small Work: Take the Short Way

For text changes, CSS, or small bugs, **at most 3 files**. Skip Steps 1 and 2 and type instead:

> @arch Create a Fast Lane task to change the color of the Save button.

Then continue with Steps 3, 4, and 5.

Do not take the short way for anything that touches the database, login and permissions, security, CI/CD, or harness files. The validation script refuses it.

## Give a Whole Task at Once with a Goal

Instead of giving orders step by step, you can give a goal: the AI plans, writes code, and reviews on its own; you only answer when asked and approve at the end. This suits tasks with clear requirements. For large or vague work, approve the plan first (Step 2), then use a goal.

1. Write the requirements in `docs/inputs/login.md`, commit them on the main branch (or merge them first), then create the branch `feat/login`.
2. Allow the AI to run commands on its own (auto mode in Claude Code); otherwise it still stops to ask for permission.
3. Paste the text below, with your file name and task ID:

```text
/goal Complete T-001 as required in docs/inputs/login.md, following the process in AGENTS.md:
1. Act as @arch: write the plan in .harness/state/plans/ and create handoff T-001. The owned_paths must include this plan file.
2. Act as @be/@fe/@db: write code and tests strictly within the owned_paths, commit, set READY_FOR_REVIEW.
3. Give a new subagent the roles @qa and @sec to review independently per .harness/rules/review.md. The subagent must read AGENTS.md, the files of both roles in .harness/roles/ and every file in the Read First section of each, and must not change code. Do not review your own work. If the result is CHANGES_REQUESTED, fix the findings and give the next review to another new subagent, at most 3 rounds.
Done when: the handoff has status REVIEW_PASSED, and you printed exit 0 of "preflight.ps1 -Test" and "validate-handoff.ps1 -CheckGitDiff -CheckCommit".
Stop at once and tell me if: the status is BLOCKED_RESCOPE, a requirement is unclear and needs my decision, or 30 turns have passed.
Do not: write to docs/inputs/, sign APPROVED, push, merge, lower the criteria, or skip tests to pass.
```

4. When the goal is done, check the reviewer's commits as in Step 4. If there were several rounds, check each one: from every commit that set `READY_FOR_REVIEW` up to and including the commit with the result of that round, only the handoff file and `.harness/state/progress.md` may change. Then do Step 5: try the feature, approve, open the PR. If you are not happy yet, say so before the approval, so the AI can fix it and get a new review.

One goal does one task on one branch. A goal runs many turns in a row, so it uses more tokens than working step by step.

### The Command in Each Tool

| Tool | How to give the goal |
| :--- | :--- |
| Claude Code | `/goal <text>`. See progress with `/goal`, cancel with `/goal clear`. If the IDE extension does not accept the command, run `claude` in a terminal |
| Codex | `/goal <text>`, from version 0.128.0. If the command is missing, run `codex features enable goals` |
| Antigravity | `/goal <text>` |
| Cursor | `/goal <text>`. Keep an eye on it: some users report goals that ran for hours without stopping |
| GitHub Copilot CLI | Press `Shift+Tab` until autopilot mode, then paste the text without `/goal` |
| Other tools | Paste the text as a normal message without `/goal`. If the AI stops halfway, type "continue" |

If your tool has no subagents, replace these two lines and do Step 4 yourself in a new chat session:

```text
3. Stop at READY_FOR_REVIEW and tell me. Do not review your own code.
Done when: the handoff has status READY_FOR_REVIEW, and you printed exit 0 of "preflight.ps1 -Test" and "validate-handoff.ps1 -CheckGitDiff -CheckCommit".
```

### Use Several AIs for One Task

A goal cannot move between tools, but the progress is in the handoff file, so another AI can open the repo and continue. For example: Codex writes the code up to `READY_FOR_REVIEW`, then Claude Code reviews on the same branch. The review is more objective when the writer and the reviewer are different.

Do not let two AIs change the same folder at the same time. Wait until one is done and has committed before you switch to the other. To run two tasks at the same time, give each one its own folder (next section).

## Advanced: Parallel Tasks, Feature List, and Scheduled Runs

You need none of this for daily work. Details are in [USAGE_GUIDE.md](USAGE_GUIDE.md):

- **Two or three tasks at once** ([Section 12](USAGE_GUIDE.md#12-parallel-tasks-with-git-worktrees)): `.harness/scripts/spawn-worktree.ps1 -Task T-002` creates a second folder with its own branch, and refuses when the two tasks share files. Start only as many tasks as you can review thoroughly.
- **Feature list** ([Section 11](USAGE_GUIDE.md#11-optional-machine-readable-feature-list)): `.harness/state/feature_list.json` holds one verification command per feature, and `.harness/scripts/verify-features.ps1` checks the list and runs the commands. It holds no status: a command that passes does not mean that the task was reviewed or approved.
- **Goal or schedule** ([Section 13](USAGE_GUIDE.md#13-goal-vs-scheduled-automations)): `/goal` does one task until it is done; a schedule repeats a check. Read the 4 risks there before you let anything run for long.
- **Does the repo explain itself?** ([Section 10](USAGE_GUIDE.md#10-fresh-session-test)): ask a new session 5 questions.

## Whom to Call and When

| Type | To |
| :--- | :--- |
| `@arch` | Analyze requirements, plan, create handoffs, approve tasks |
| `@be` | Write logic, APIs, and tests |
| `@fe` | Build the user interface |
| `@db` | Design the database and migrations |
| `@qa` | Review independently, without changing code; part of every review |
| `@sec` | Check security together with `@qa`; required for the database, login and permissions, security, CI/CD, and harness files |
| `@doc` | Update documentation |
| `@ops` | Do the final check, push, open the PR |

## The First Task of a Project

Ask `@arch` to add `docs/project-overview.md` to the owned_paths of the first task, and have the implementer replace `<Project Name>` in `docs/project-overview.md` with the real name. From then on, every PR that changes code needs an `APPROVED` handoff.

## When the AI Lacks a Tool

The AI may only use tools that really exist on the machine. If something is missing, it must stop and say what is missing, what it is for, the install command, and how it affects the machine or the project. It installs only after your yes. Claude Code also shows a confirmation when an install command runs.

Whatever could not be checked is marked `NOT VERIFIED`, and that criterion does not count as met.

## When You Lose the Chat in the Middle of a Task

Nothing that was committed is lost. Every status change is a commit, so open a new session and type:

```text
Read AGENTS.md, run .harness/scripts/status.ps1, then continue T-001.
```

If two open tasks change the same file, the one that started later is blocked (`File conflict`). Finish the first task, or ask `@arch` to split the scope again.

## Tips

- Do one task at a time, unless you use separate worktrees. Small tasks are reviewed faster and have fewer bugs.
- The more specific the requirement, the better the result. Add sample input and the expected output.
- If the AI goes out of scope, remind it: `Only change files in the owned_paths of T-001.`
- Commit documents in `docs/inputs/` right after adding them, so you can always get them back.

Details about the scripts and the configuration are in [USAGE_GUIDE.md](USAGE_GUIDE.md).
