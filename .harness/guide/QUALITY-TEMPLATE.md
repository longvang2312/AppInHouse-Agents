# Quality Document: <Project Name>

> **How to start**: copy this file to `docs/QUALITY.md`, fill in the project name, and record grades only there. `docs/QUALITY.md` belongs to the project; harness updates replace only this template.

It shows how the quality of each module changes over time and what to clean up next. It does not track tasks (`.harness/state/tasks/`) or progress (`.harness/state/progress.md`). The weekly routine that fills it is in [`USAGE_GUIDE.md`](USAGE_GUIDE.md), Section 9.

---

## 1. Module Scores

Newest row on top. Add a row when a module is graded; do not rewrite older rows, because the trend is the point. Adding rows changes a file, so it happens in a task with the user's yes, never during the read-only look.

| Date | Module | Grade | Verification Pass | Readability for Agents | Test Stability | Architecture Compliance | Top Debt / Next Cleanup Action |
| :--- | :--- | :-: | :--- | :-: | :-: | :-: | :--- |
| YYYY-MM-DD | `<module>` | `<A-D>` | `<PASS / FAIL / NOT VERIFIED @ commit>` | `<A-D>` | `<A-D>` | `<A-D>` | `<worst problem, with path>` → `<next action>` |

---

## 2. Work on the Lowest Grade First

1. Take the newest row of each module and pick the module with the **lowest grade**. On a tie: `FAIL` first, then the module that changes most often.
2. Turn its `Next Cleanup Action` into **one small task**. Raise the worst column by one grade instead of rewriting the module.
3. Grade the module again in the next weekly run, in a session that did not write the cleanup, and add a new row then.
4. If a module keeps the same C or D for 3 rows, stop patching it: ask `@arch` to plan the fix with the user.

A module that did not change needs no new row. New features in a module with grade D should wait until it is at least C, unless the user decides otherwise.

---

## 3. How to Grade

| Column | A | B | C | D |
| :--- | :--- | :--- | :--- | :--- |
| **Readability for Agents** | A new session finds the right file and understands it without help | Minor naming or size issues | Oversized files, duplicated logic, or misleading names or docs | Behavior can only be guessed |
| **Test Stability** | Main and error paths tested; no flaky or skipped test | Main paths tested; no flaky test | A flaky or skipped test, or main paths tested only with mocks | Failing tests, or no tests |
| **Architecture Compliance** | Follows the layers and rules | Minor nit | Noticeable coupling or drift | Violates architecture or security rules |

- **Verification Pass**: the result of `.harness/scripts/preflight.ps1 -Test` at the named commit. It checks the whole repository: when it fails, write `FAIL` only for the modules that cause it, and fix that before any other cleanup. The other modules get `NOT VERIFIED`, as does every module when it did not run. Never copy an old result.
- **Grade** = the **lowest** of the three graded columns, never an average. `FAIL` makes it D; `NOT VERIFIED` makes it C at best.
- Grade from what was read and run in this session, and name a path for every C or D. The session that wrote the code of a module does not grade it.
- A security problem is not a cleanup item: tell the user at once and open a Standard Lane task.
