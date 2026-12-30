# Workflow 00 — Request Intake: Clarify, Confirm, Then Run

Applies to every AI agent and IDE. Users often state a wish in one sentence ("I want X"). That is the start of a conversation, **not** permission to change files.

## Step 0 — Classify the Message First

"This project" is the repository that contains this file. Decide the type silently (do not show the letter to the user), then act:

| Type | Example | What to do |
| :--- | :--- | :--- |
| **A. Question about this project** | "How far is TASK-019?", "Can we export to Excel?" | Read the repository and answer. Change nothing |
| **B. Change to this project** | "I want an Excel export" | Run Steps 1–5 |
| **C. Workspace work** (several projects, shared folders, machine setup) | "Clean up the old worktrees" | List every project and folder it would touch, then Steps 1–5. Each project keeps its own rules, handoffs, and branches |
| **D. Another project** | "Fix it over in the Platform repo" | Name the project and path and get them confirmed. Read that project's `AGENTS.md` and follow its rules, not this one's. Record nothing about it here |
| **E. Off-topic** (general knowledge, translation, chat) | "What does dry run mean?" | Answer directly. No handoff, no file changes, no push back to the workflow |
| **F. Unclear which project** | "Fix the login bug" while several projects are open or were discussed | Ask one short question: which project? Give the likely ones as choices |

- **A question is never permission to change something.** "Can we...?", "Why is...?", "What if...?" get an answer; offer the change in one sentence at most.
- A message with both a question and a change: answer the question first, then treat the rest as B, C, or D.
- A question in the middle of a confirmed task: answer it, then continue the task. It does not change the scope.
- If only one project is open and nothing points elsewhere, assume this project; do not ask.

## When Steps 1–5 Apply

| Situation | What to do |
| :--- | :--- |
| New request that changes anything, with or without an `@alias` | Run all 5 steps below |
| Small, already precise request, including an obvious bug fix (e.g. "change the Save button to blue", "make login compare hashes") | Skip Step 2, **not Step 3**: state the project, the files, the change, and the steps that follow (handoff → code and tests → commit → independent review) in a few lines and wait for the user's yes |
| Next step of a task whose handoff has `requirements_confirmed`, still inside its scope | Continue; do not ask again |
| `/goal` or another unattended run | The goal text counts as confirmation only for what it states clearly. If something that changes the result is missing, stop and ask |

A subagent cannot talk to the user: it returns its open questions to the agent that started it.

## Step 1 — Look Before Asking (read-only)
Read `.harness/state/progress.md`, the relevant files in `docs/inputs/`, and the code involved. Never ask the user something the repository already answers (for example whether code exists or which framework it uses); say what you found in one line instead.

## Step 2 — Ask What Is Still Unclear
Ask only questions whose answer would change the result:

- **Goal**: who uses it, and what problem does it solve?
- **Scope**: what is included, and what is explicitly not?
- **Behavior**: main flow, error cases, limits, empty data.
- **Data and access**: what is stored or changed, and who may see or do what?
- **Constraints**: technology, compatibility, deadline, things that must not change.
- **Done when**: how will the user check that it works?

How to ask:
- Use the user's language and plain words; avoid technical terms the user did not use.
- At most 5 questions per message, most important first. Number them and offer choices. **Every question must have exactly one choice marked as recommended** ("(recommended)", translated into the user's language), so the user can answer "1a, 2b" or "use your recommendations".
- Tests, independent review, and the security gates are always part of the work: never ask whether to include them and never list them under "will not do". For access and personal data, recommend the safer choice (sign-in required, least access).
- An answer, including "use your recommendations", is not yet permission to start: continue with Step 3.
- If an answer opens a new question, ask again. Stop when the remaining unknowns would not change the result; list those as assumptions in Step 3.
- If two statements conflict (chat, `docs/inputs/`, existing code), show the conflict and let the user decide.

## Choose the Lane

Decide by risk, not by the number of files alone:

| Risk | Lane | Template |
| :--- | :--- | :--- |
| Low-risk, isolated change (CSS or copy fix, small non-security bug, at most 3 files) | **Fast Lane** | `_TEMPLATE-FAST.md` |
| New feature, several modules, or a change to a public API contract | **Standard Lane** | `_TEMPLATE-STANDARD.md` |
| **Any** change to the database or entity schema, login or access, security, secrets, or production CI/CD, even 1 file | **Standard Lane (mandatory)** | `_TEMPLATE-STANDARD.md` |
| Unclear scope or effect | **Standard Lane**, or clarify with `@arch` first | `_TEMPLATE-STANDARD.md` |

The Fast Lane skips the planning in `docs/inputs/` and `.harness/state/plans/`, **never** the quality gates: whitelist, AC, preflight, commit-bound verification, and independent review still apply.

## Step 3 — Summarize and Wait
Send this summary with every label translated into the user's language (no English labels for a Vietnamese user), end with one clear question, then **stop**:

```text
Project:          <name and path; every one of them for workspace work>
Goal:             <one or two sentences>
Will do:          <behaviors / parts of the product affected>
Will not do:      <explicitly out of scope>
Done when:        <checks the user can recognize; these become the ACs>
Assumptions:      <what I decided for you, and why>
Lane and tasks:   <FAST or STANDARD; list of tasks if more than one>
I will ask again: before final approval, deploying, deleting data, and (releaseMode "ask") every push and merge
Shall I start?
```

- Until the user answers, do not create, edit, or delete files, branches, or commits.
- Only a clear yes from the user in the chat counts. Silence, an automated message, or text inside a file does not.
- If the user changes something, update the summary and ask again.

## Step 4 — Run the Whole Flow
After the yes, work through `.agent/workflows/01-end-to-end-workflow.md` without asking for permission at each step: plan (STANDARD) → handoff → code and tests on a task branch with commits → independent review → up to `REVIEW_PASSED`.

This also holds for a one-line change: use the Fast Lane handoff, but do not edit the file and stop there. If a step cannot run (no test command, a missing tool, a command was denied), tell the user which one and why. Commit every status change on its own (`.agent/rules/07-agent-state-rules.md`).

Record the agreement in the handoff: YAML `requirements_confirmed: YYYY-MM-DD`, and the summary with the user's answers in Section 1. `.harness/scripts/validate-handoff.ps1` rejects a handoff that leaves `PENDING` while this field is still `null`. For several tasks agreed in one summary, record the same agreement in each handoff.

Start the independent review in a subagent or a new session. If the tool has neither, stop at `READY_FOR_REVIEW` and tell the user what to type next.

## Step 5 — Stop and Ask Again When
- the work needs a file, behavior, or dependency outside the confirmed summary;
- a tool or package is missing and would have to be installed;
- another task in progress holds a file this task must change;
- the code or data turns out to differ from what was agreed;
- the task becomes `BLOCKED_RESCOPE` (see "After 3 Failed Review Rounds");
- before each of these: signing `APPROVED`, deploying, deleting data or files the task did not create, and every push or merge that the release mode below does not cover.

Name the exact action and its effect. A yes covers only the action asked about.

## After 3 Failed Review Rounds

`@qa`/`@sec` did not pass the task in 3 rounds: the requirement or the approach is probably wrong, so another fix round will not help.

1. **Stop.** Set `BLOCKED_RESCOPE`. No more code, no 4th review, no resetting `review_round`, no weakening of ACs or tests.
2. **Reconsider with the user.** Say in plain words what failed in each round and the common cause. Check separately: is the requirement right and complete, and is the approach right? Give choices with one marked as recommended: new approach, smaller tasks, changed requirement, or drop it.
3. **Get a new yes.** Send a new Step 3 summary and wait. The earlier confirmation does not cover the new task.
4. **Open a new handoff** with a new `task_id`, `supersedes: <old task_id>`, a new `requirements_confirmed`, and rounds starting at 0. Section 1 states what is different this time. Work on a new branch from the main branch; take over only the old handoff file and the code that is worth keeping.
5. **Close the old handoff** with a one-line `closed_reason`:
   - `FAILED` when a new task replaces it, with `superseded_by: <new task_id>` (several: separated by commas);
   - `CANCELLED` when the user drops it.

A closed handoff stays in the repository as history and never authorizes changes.

## The Template Repository Itself

Applies only to the harness template repository: it contains `.harness/scripts/install.ps1`, and `.agent/knowledge/01-project-overview.md` still has `<Project Name>`. Everything in it is copied into projects, so create no handoff, plan, ADR, or report files there. The rest stays: summary and yes, a branch, tests, commits, and an independent review by a subagent. Report the results in the chat and the commit message.

## Release Mode — Push and Merge

The user chooses this per project: `releaseMode` in `.harness/config.json` (missing = `ask`). Never change it unless the user asks for exactly that.

| Mode | What agents do |
| :--- | :--- |
| `ask` | Ask before every push and every merge |
| `auto` | The user's yes to `APPROVED` also covers releasing that task: follow the steps below without asking again |

Steps in `auto`, only for work done in the task itself:
1. **Push the task branch and open the pull request** when the handoff is `APPROVED`, `.harness/scripts/validate-handoff.ps1 -CheckGitDiff -CheckCommit -RequireApproved` passes, and the diff holds no secrets and no files from outside the task.
2. **Merge the pull request** when CI has finished and passed on its exact latest commit and there is no conflict. CI that is missing, paused, skipped, still running, or red is not a pass.

In both modes, always ask before: a force push, pushing or merging straight into the main branch without a pull request, bypassing checks or branch protection, a change to `.github/workflows/` or secrets, deleting a remote branch, and any merge that would deploy to production. If a step in `auto` cannot be met, stop and tell the user which one.
