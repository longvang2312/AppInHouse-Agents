# Rule 07 — Agent State (ACID) & Real Tools Only

Applies to every agent in every IDE. The state of a task is the YAML frontmatter of its handoff plus the commits on its branch, nothing else.

## 1. State Changes Follow ACID

- **Atomic — all or nothing**: One status change = one commit that contains the new `status` and every field that belongs to it (e.g. `REVIEW_PASSED` + `review_round` + `review_verdict` + `review_history` + checked ACs). Do not mix it with code changes. If something fails halfway, restore the handoff from the last commit (`git restore <handoff>`); never leave half a change behind.
- **Consistent — valid to valid**: Only the changes drawn in `AGENTS.md` Section 5 are allowed, one step at a time. Before committing any status from `IN_PROGRESS` on, run `scripts/validate-handoff.ps1 -CheckGitDiff -CheckCommit` and commit only when it passes. If it fails, stay in the previous status and fix the cause; never edit fields just to make the check pass.
- **Isolated — one task, one branch, its own files**: Commit `IN_PROGRESS` before editing code: from then until `APPROVED`, `FAILED` or `CANCELLED` the task holds the files of its whitelist. A file held by a task that started earlier, also on another branch, is off limits: wait for that task, or agree on other whitelists with the user. Going back to `PENDING` gives the files back; resuming later counts as a new start. Agents working at the same time use separate branches and separate worktrees. Never switch branches, stash, or commit over someone else's unfinished changes.
- **Durable — committed or it did not happen**: Commit the state before you stop, hand over, or start a subagent. A new session continues from the handoff and Git (`scripts/handoff-status.ps1`), never from chat memory. If the chat and the handoff disagree, the handoff counts.

| Who | Commits which status |
| :--- | :--- |
| `@arch` | `PENDING`, `APPROVED`, `FAILED`, `CANCELLED` |
| Implementer | `IN_PROGRESS`, `READY_FOR_REVIEW` |
| `@qa` / `@sec` | `REVIEW_PASSED`, `CHANGES_REQUESTED`, `BLOCKED_RESCOPE` (only the handoff file) |

**Verification became stale after `REVIEW_PASSED` or `APPROVED`**: go back to `READY_FOR_REVIEW` with a new verified commit and get a new review. This needs a free round. If 3 rounds are used, tell the user, close the task as `CANCELLED` (not `FAILED`: it did pass), and continue in a new handoff.

### Mid-Task Pause / Context Reset

When the session is running out of context, or the work must move to a new session while the task is still `IN_PROGRESS`, or `CHANGES_REQUESTED` with fixes under way, the agent MUST leave a checkpoint before it stops, so the next session continues at once instead of exploring from the start again:

1. **Leave the repository clear**: commit the unfinished code on the task branch (whitelisted files only, no secrets), with a message that says it is work in progress. A file that is broken, half-edited, or could not be committed is named in the checkpoint with what is wrong with it; never leave one behind without a note.
2. **Fill all 4 fields of `Session Checkpoint`** in the handoff: `Last commit`, `Completed so far`, `Current blocker / failing check`, `Exact next step`. The status stays as it is. Indent the bullets of `Completed so far`: the scripts count an unindented `- [x] **AC...` line as an extra AC. `Last commit` is the last code commit, not the commit that saves the checkpoint. A Fast Lane handoff has no such block: copy it from `TASK-TEMPLATE.md` to the end of its Section 3.
3. **Commit the handoff on its own**, after the code, and tell the user that the task is paused and what the next step is.

**The next session** reads the checkpoint, compares it with `git status` and `git log`, and starts with `Exact next step`. If they disagree, Git shows what the code really is: correct the checkpoint first. A new pause replaces the old checkpoint; reset the fields before `READY_FOR_REVIEW`, so no outdated note remains.

## 2. Use Only Tools That Exist

- **Check first**: before relying on a tool, command, package, MCP server, or script, confirm it is really there (`Get-Command <name>`, `<name> --version`, or the file itself). Never invent a tool, an option, or its output.
- **Nothing is installed without the user's yes**: this covers programs, global and project packages, IDE extensions, MCP servers, browsers, container images, and install scripts from the web. Stop and tell the user: what is missing, what it is for, the exact command, whether it changes the machine or the project, and what happens without it. A yes covers only what was named. A new project dependency must also be in the confirmed summary and the whitelist.
- **No question needed** for restoring what the project already declares (`dotnet restore`, `npm ci`, `pip install -r requirements.txt`).
- **No replacement in secret**: do not swap a missing tool for a mock, another tool, or a script of your own without saying so.
- **Evidence is real**: record only commands that ran, with their real exit code and result. Anything that could not run is written as `NOT VERIFIED: <what> — <why>` in Section 4 (implementer) or Section 5 (reviewer), and in the message to the user. The AC it belongs to stays unchecked, so the task cannot pass review until it is verified or the user agrees to change that AC.
