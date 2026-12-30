# Rule 07 — Agent State (ACID) & Real Tools Only

Applies to every agent in every IDE. The state of a task is the YAML frontmatter of its handoff plus the commits on its branch, nothing else.

## 1. State Changes Follow ACID

- **Atomic — all or nothing**: One status change = one commit that contains the new `status` and every field that belongs to it (e.g. `REVIEW_PASSED` + `review_round` + `review_verdict` + `review_history` + checked ACs). Do not mix it with code changes. If something fails halfway, restore the handoff from the last commit (`git restore <handoff>`); never leave half a change behind.
- **Consistent — valid to valid**: Only the changes drawn in Section 3 are allowed, one step at a time. Before committing any status from `IN_PROGRESS` on, run `.harness/scripts/validate-handoff.ps1 -CheckGitDiff -CheckCommit` and commit only when it passes. If it fails, stay in the previous status and fix the cause; never edit fields just to make the check pass.
- **Isolated — one task, one branch, its own files**: Commit `IN_PROGRESS` before editing code: from then until `APPROVED`, `FAILED` or `CANCELLED` the task holds the files of its whitelist. A file held by a task that started earlier, also on another branch, is off limits: wait for that task, or agree on other whitelists with the user. Going back to `PENDING` gives the files back; resuming later counts as a new start. Agents working at the same time use separate branches and separate worktrees. Never switch branches, stash, or commit over someone else's unfinished changes.
- **Durable — committed or it did not happen**: Commit the state before you stop, hand over, or start a subagent. A new session continues from the handoff and Git (`.harness/scripts/status.ps1`), never from chat memory. If the chat and the handoff disagree, the handoff counts.

| Who | Commits which status |
| :--- | :--- |
| `@arch` | `PENDING`, `APPROVED`, `FAILED`, `CANCELLED` |
| Implementer | `IN_PROGRESS`, `READY_FOR_REVIEW` |
| `@qa` (one agent that acts as `@qa + @sec` counts as `@qa`) | `REVIEW_PASSED`, `CHANGES_REQUESTED`, `BLOCKED_RESCOPE` (only the handoff file) |

**Verification became stale after `REVIEW_PASSED` or `APPROVED`**: go back to `READY_FOR_REVIEW` with a new verified commit and get a new review. This needs a free round. If 3 rounds are used, tell the user, close the task as `CANCELLED` (not `FAILED`: it did pass), and continue in a new handoff.

### Mid-Task Pause / Context Reset

When the session is running out of context, or the work must move to a new session while the task is still `IN_PROGRESS`, or `CHANGES_REQUESTED` with fixes under way, the agent MUST leave a checkpoint before it stops, so the next session continues at once instead of exploring from the start again:

1. **Leave the repository clear**: commit the unfinished code on the task branch (whitelisted files only, no secrets), with a message that says it is work in progress. A file that is broken, half-edited, or could not be committed is named in the checkpoint with what is wrong with it; never leave one behind without a note.
2. **Fill all 4 fields of `Session Checkpoint`** in the handoff: `Last commit`, `Completed so far`, `Current blocker / failing check`, `Exact next step`. The status stays as it is. Indent the bullets of `Completed so far`: the scripts count an unindented `- [x] **AC...` line as an extra AC. `Last commit` is the last code commit, not the commit that saves the checkpoint. A Fast Lane handoff has no such block: copy it from `_TEMPLATE-STANDARD.md` to the end of its Section 3.
3. **Commit the handoff on its own**, after the code, and tell the user that the task is paused and what the next step is.

**The next session** reads the checkpoint, compares it with `git status` and `git log`, and starts with `Exact next step`. If they disagree, Git shows what the code really is: correct the checkpoint first. A new pause replaces the old checkpoint; reset the fields before `READY_FOR_REVIEW`, so no outdated note remains.

## 2. Use Only Tools That Exist

- **Check first**: before relying on a tool, command, package, MCP server, or script, confirm it is really there (`Get-Command <name>`, `<name> --version`, or the file itself). Never invent a tool, an option, or its output.
- **Nothing is installed without the user's yes**: this covers programs, global and project packages, IDE extensions, MCP servers, browsers, container images, and install scripts from the web. Stop and tell the user: what is missing, what it is for, the exact command, whether it changes the machine or the project, and what happens without it. A yes covers only what was named. A new project dependency must also be in the confirmed summary and the whitelist.
- **No question needed** for restoring what the project already declares (`dotnet restore`, `npm ci`, `pip install -r requirements.txt`).
- **No replacement in secret**: do not swap a missing tool for a mock, another tool, or a script of your own without saying so.
- **Evidence is real**: record only commands that ran, with their real exit code and result. Anything that could not run is written as `NOT VERIFIED: <what> — <why>` in Section 4 (implementer) or Section 5 (reviewer), and in the message to the user. The AC it belongs to stays unchecked, so the task cannot pass review until it is verified or the user agrees to change that AC.
- **MCP tools**: use what the IDE or its plugins already offer. `@qa` and `@sec` call them read-only; no MCP tool may change `docs/inputs/` or send out secrets or PII. A shared MCP configuration names secrets only as `${ENV_VAR}`.

## 3. State Machine and Transition Guards

```text
PENDING ──► IN_PROGRESS ──► READY_FOR_REVIEW ──► REVIEW_PASSED ──► APPROVED
                                  ▲      │
                                  │      ▼ (Blocker / Major, rounds 1..2)
                             CHANGES_REQUESTED
                                         │ (Round 3 still fails)
                                         ▼
                                  BLOCKED_RESCOPE ──► Stop; reconsider requirement & approach with the user
                                         │
                                         ├──► FAILED    (replaced by a new handoff, rounds start at 0)
                                         └──► CANCELLED (dropped; possible from any open status)
```

A jump such as `PENDING → APPROVED` is rejected: go back to the last valid status and take each step. `REVIEW_PASSED` and `APPROVED` may go back to `IN_PROGRESS` or `READY_FOR_REVIEW` when the verification became stale and a review round is left. `.harness/scripts/validate-handoff.ps1` enforces the guards below:

- **File conflicts**: from `IN_PROGRESS` until `APPROVED` or closed, a task holds the files of its whitelist. A task that started later and changes one of them fails, also when it is already `APPROVED` or in CI, and when the other task is on another branch known to this clone.
- **`PENDING → any other status`**: `requirements_confirmed` holds the date the user confirmed the summary from Step 0 *(self-declared; handoffs already in the base branch without this field are still accepted)*.
- **`IN_PROGRESS → READY_FOR_REVIEW`**: `verification.preflight == PASSED`, `verification.commit` is `HEAD` or an ancestor of `HEAD` with all subsequent changes (committed or uncommitted) restricted strictly to the active handoff file, `.harness/state/progress.md`, unverified handoffs of other tasks, or files merged unchanged from the base branch (any other edit after preflight invalidates old verification; merge the base branch into the task branch, do not rebase), structured evidence recorded in Section 4, and all diff changes stay strictly within active handoff `whitelist` (for `FAST` lane: max 3 changed files excluding handoff & `.harness/state/progress.md`, and no high-risk paths).
- **`READY_FOR_REVIEW → REVIEW_PASSED / CHANGES_REQUESTED / BLOCKED_RESCOPE`**: The reviewer appends a new entry to `review_history` (incrementing `review_round` to match `review_history.Count`, with `reviewer != implementer`) bound to the reviewed `commit`. Every entry includes `@qa`. The last one also includes `@sec` when `risk_level` is `HIGH`/`CRITICAL` or the task changed a high-risk path (DB/Auth/Security/CI/harness), written as `reviewer: "@qa + @sec"`.
  - `REVIEW_PASSED` requires `0` blockers, `0` majors, all ACs checked `[x]`, and `review_history[-1].commit == verification.commit`.
- **`REVIEW_PASSED → APPROVED`**: Only `@arch` may sign `APPROVED` after `review_verdict == REVIEW_PASSED`, `verification.preflight == PASSED`, and commit-bound integrity passes. Recorded commits are commit IDs, never branch names or `HEAD~1`. Any file that must change with the task (including `README.md`) is whitelisted and edited **before** `READY_FOR_REVIEW`; afterwards only the files listed for `READY_FOR_REVIEW` and the user's `docs/inputs/` may change.
- **Merge gate (CI, `-RequireApproved`)**: only `APPROVED` handoffs authorize changes. A PR containing only planning/reporting files (`.harness/state/progress.md`, `.harness/state/tasks/`, `docs/decisions/`, `.harness/state/plans/`, `.harness/state/feature_list.json`, `docs/outputs/`) needs no approved handoff; changing a handoff template does.
- **`CHANGES_REQUESTED → BLOCKED_RESCOPE`**: Mandatory when `review_round >= 3` and the latest review is not `REVIEW_PASSED`. There is no 4th round, and the rounds cannot be reset in the same handoff (checked against the base branch and the commits of the task branch).
- **`BLOCKED_RESCOPE → FAILED`**: Needs `closed_reason` and `superseded_by` (the `task_id` of the new handoff, which names this task in `supersedes`). The new handoff needs its own `requirements_confirmed`, and cannot leave `PENDING` before the old task is closed.
- **`any open status → CANCELLED`**: The user drops the task; needs `closed_reason`. No `requirements_confirmed` needed. `FAILED` and `CANCELLED` are final and never authorize changes. Procedure: "After 3 Failed Review Rounds" in `.agent/workflows/00-request-intake.md`.
- **Whitelist**: every pattern starts with a complete folder or file name; `**`, `*`, `**/*.cs` and `s*/**` are rejected.

## 4. Maker–Checker

- **Independent**: whoever wrote code or tests for a task never reviews it. The validator compares `implementer` with every `reviewer` in `review_history`, also for older names of the same role. It checks what is declared, not who really did it.
- **Who reviews**: `@qa` in every review; `@qa + @sec` for high-risk work or when `@qa` sees a security sign (`docs/roles/CODE_REVIEWER.md`, Section 1). Both only read the code.
- **Where**: a tool that can start subagents gives the review to a **new** one with its own context, which reads what `AGENTS.md` Section 2 and the skill of each review role name. A tool without subagents stops at `READY_FOR_REVIEW`; the user then starts a new session or another AI tool. Support per tool: `.harness/guide/IDE-ADAPTER-MATRIX.md`.
- **Parallel workers**: allowed within one round; only `@qa` records the result (`docs/roles/CODE_REVIEWER.md`, Section 4).
