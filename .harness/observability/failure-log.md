# Failure Log — Lessons Learned

> Short log of real pitfalls encountered in this repository so every Agent/IDE avoids repeating them. Append only genuine, high-signal lessons, one row each.

## Harness Failure Log

When an agent makes a mistake, fix the layer of the harness that allowed it, not only the result. If several layers fit, choose the earliest one that would have prevented the mistake:

- **Task Spec**: the requirement, scope, or AC was missing, vague, or wrong.
- **Context**: the agent lacked a fact or rule, or read an outdated one.
- **Environment**: a tool, permission, dependency, or setting was missing or broken.
- **Verification**: no test, lint, or review step could catch the mistake.
- **State**: the status, handoff, branch, or commits did not match reality.

| Date | Task | Failure Summary | Root Layer (Task Spec / Context / Environment / Verification / State) | Harness Fix | Promoted to Lint/Test (Y/N) |
| :--- | :--- | :--- | :--- | :--- | :--- |
| — | *(None yet)* | — | — | — | — |

A new row starts with its date (`YYYY-MM-DD`) and `N`. When the mistake repeats, follow `.harness/rules/core.md`, Section 2, item 7. Once the check exists, set `Y`, shorten the row, and name the check in `Harness Fix`; if no automatic check is possible, keep `N` and say why there.
