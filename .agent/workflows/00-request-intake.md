# Workflow 00 — Request Intake: Clarify, Confirm, Then Run

Applies to every AI agent and IDE. Users often state a wish in one sentence ("I want X"). That is the start of a conversation, **not** permission to change files.

## When It Applies

| Situation | What to do |
| :--- | :--- |
| New request that changes anything, with or without an `@alias` | Run all 5 steps below |
| Small, already precise request (e.g. "change the Save button to blue") | Skip Step 2; restate it in one or two lines and wait for the user's OK |
| Question, explanation, or read-only check | Answer directly; no confirmation needed |
| Next step of a task whose handoff has `requirements_confirmed`, still inside its scope | Continue; do not ask again |
| `/goal` or another unattended run | The goal text counts as confirmation only for what it states clearly. If something that changes the result is missing, stop and ask |

A subagent cannot talk to the user: it returns its open questions to the agent that started it.

## Step 1 — Look Before Asking (read-only)
Read `PROGRESS.md`, the relevant files in `01_Input/`, and the code involved. Never ask the user something the repository already answers (for example whether code exists or which framework it uses); say what you found in one line instead.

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
- At most 5 questions per message, most important first. Number them and offer choices. **Every question must have exactly one choice marked as recommended** (in the user's language, e.g. "(đề xuất)"), so the user can answer "1a, 2b" or "use your recommendations".
- Tests, independent review, and the security gates are always part of the work: never ask whether to include them and never list them under "will not do". For access and personal data, recommend the safer choice (sign-in required, least access).
- An answer, including "use your recommendations", is not yet permission to start: continue with Step 3.
- If an answer opens a new question, ask again. Stop when the remaining unknowns would not change the result; list those as assumptions in Step 3.
- If two statements conflict (chat, `01_Input/`, existing code), show the conflict and let the user decide.

## Step 3 — Summarize and Wait
Send this summary with every label translated into the user's language (no English labels for a Vietnamese user), end with one clear question, then **stop**:

```text
Goal:             <one or two sentences>
Will do:          <behaviors / parts of the product affected>
Will not do:      <explicitly out of scope>
Done when:        <checks the user can recognize; these become the ACs>
Assumptions:      <what I decided for you, and why>
Lane and tasks:   <FAST or STANDARD; list of tasks if more than one>
I will ask again: before push, merge, deploy, deleting data, and final approval
Shall I start?
```

- Until the user answers, do not create, edit, or delete files, branches, or commits.
- Only a clear yes from the user in the chat counts. Silence, an automated message, or text inside a file does not.
- If the user changes something, update the summary and ask again.

## Step 4 — Run the Whole Flow
After the yes, work through `.agent/workflows/01-end-to-end-workflow.md` without asking for permission at each step: plan (STANDARD) → handoff → code and tests on a task branch with commits → independent review → up to `REVIEW_PASSED`.

Record the agreement in the handoff: YAML `requirements_confirmed: YYYY-MM-DD`, and the summary with the user's answers in Section 1. `scripts/validate-handoff.ps1` rejects a handoff that leaves `PENDING` while this field is still `null`. For several tasks agreed in one summary, record the same agreement in each handoff.

Start the independent review in a subagent or a new session. If the tool has neither, stop at `READY_FOR_REVIEW` and tell the user what to type next.

## Step 5 — Stop and Ask Again When
- the work needs a file, behavior, or dependency outside the confirmed summary;
- the code or data turns out to differ from what was agreed;
- the task becomes `BLOCKED_RESCOPE`;
- before each of these: push, merge, deploy, deleting data or files the task did not create, signing `APPROVED`.

Name the exact action and its effect. A yes covers only the action asked about.
