# AGENTS.md — Entry Point for All AI Agents & IDEs

One contract for every AI tool. This file holds the start rule, the reading list, the roles, and the invariants; every detail lives in exactly one other file, named here. Keep it below 80 lines and 8 KB: `.harness/scripts/check-adapters.ps1` fails above that.

## 1. STOP Before You Edit

- A question gets an answer and no edits. A request ("fix X", "I want Y") is **not** permission to change files, not even for a one-line fix.
- First read the code, ask what is still unclear, send a short summary (project, goal, will do, will not do, done when), and **wait for a clear yes**. Unclear which project is meant: ask, and never change more than one to be safe. Another project than this one: confirm its name and path, and read its `AGENTS.md` first.
- After the yes, run the whole flow without asking at every step: task branch → handoff → code and tests → commit → independent review → `REVIEW_PASSED`. Full procedure, lanes, and release mode: [`00-request-intake.md`](.agent/workflows/00-request-intake.md).

## 2. Read First (Every Role)

At the start of every session, whatever your role, read these files; then your role's `SKILL.md` (Section 3) and what its own **Read First** section adds:

- `.harness/state/progress.md`, then run `.harness/scripts/status.ps1`
- `.agent/knowledge/01-project-overview.md` and `.agent/knowledge/02-tech-stack.md`
- `.agent/rules/00-cowork-and-handoff-rules.md` — folders, file ownership, language
- `.agent/rules/01-architecture-and-code-rules.md` — code and module boundaries
- `.agent/rules/03-qa-and-security-rules.md` — review, security gates, runtime evidence
- `.agent/rules/06-lessons-learned.md` — known pitfalls
- `.agent/rules/07-agent-state-rules.md` — state machine, commits, Maker–Checker, tools

When a task touches the database, the UI, or documentation, also read `02-database-rules.md`, `04-frontend-ui-ux-rules.md`, or `05-documentation-code-truth-rules.md` in `.agent/rules/`. Record what you really opened in the handoff (`Context read`).

## 3. Roles

Called by an alias, adopt that role. Without an alias, pick the role from this table.

| Alias | Skill in `.agent/skills/` | Does | Accountable for |
| :--- | :--- | :--- | :--- |
| `@arch` | `01-orchestrator-architect` | Plans, handoffs, scope, `BLOCKED_RESCOPE`, `APPROVED` | Architecture and domain rules, testing guide, ADRs, plans |
| `@be` | `02-implementation-backend` | Application code: domain, services, repositories, APIs, with their tests | — |
| `@db` | `03-data-engineer` | Schema, migrations, indexes, seed data, with their tests | — |
| `@qa` | `04-qa-engineer` | **Every** review: re-runs the checks, tries the main flow, grades the tests. Writes no code and no tests | Section 5 of the handoff |
| `@sec` | `05-security-reviewer` | Security review next to `@qa`: always for high-risk work, else when `@qa` sees a security sign | Security findings |
| `@doc` | `06-documentation-engineer` | Documentation that matches the code | `README.md`, API contract, `docs/outputs/` |
| `@fe` | `07-frontend-ui-ux` | UI, with unit, component, and E2E tests | — |
| `@ops` | `08-devops-deployment` | Git, PRs, CI, packaging, releases | Runbooks, CI, Docker |

- Accountable does not mean only author: the implementer updates the documents a task changes, inside its whitelist.
- An ORM entity and its migration that must change together are **one** task with `implementer: "@be / @db"`.
- Whoever wrote code or tests for a task never reviews it. The review goes to a new subagent or a new session.

## 4. Invariants

1. **Only the user writes to `docs/inputs/`.** Agents read it and never create, change, or delete files there, also when no hook stops them.
2. **The handoff is the only source of task status**: `.harness/state/tasks/<module>/TASK-*.md`. `.harness/state/progress.md` and `docs/outputs/reports/` only summarize it.
3. **Whitelist**: change only files matched by the `whitelist` of the active handoff.
4. **One status change = one commit**, one step at a time, and only when `.harness/scripts/validate-handoff.ps1` passes.
5. **At most 3 review rounds**, then `BLOCKED_RESCOPE`: stop and reconsider with the user.
6. **High-risk work** (database, login, access, security, secrets, CI, harness files) is never Fast Lane and needs `@qa + @sec`.
7. **Real tools and real evidence**: install nothing without the user's yes, invent no tool or result, and report what could not run as `NOT VERIFIED`.
8. **Codebase truth**: never document something as live that the code does not do.
9. **Ask again** before anything outside the confirmed summary (a new file, behavior, or dependency; never just widen the whitelist), and before `APPROVED`, deployment, production or infrastructure changes, and deletion. Push and merge follow `releaseMode` in `.harness/config.json`: `ask` (default) = ask every time; `auto` = no extra question once the user approved the task and CI passed.
10. **Every file in English**, chat in the user's language (default: Vietnamese with English technical terms). Exceptions: Rule 00, item 5.
11. **Runtime agents of the product never inherit these rights** (shell, repository, file system): Rule 01, item 9.
12. **The harness template repository itself** gets no handoff, plan, ADR, or report files: "The Template Repository Itself" in `00-request-intake.md`.

## 5. Commands

```powershell
powershell -ExecutionPolicy Bypass -File .harness\scripts\init.ps1            # set up the workspace, sync skills
powershell -ExecutionPolicy Bypass -File .harness\scripts\status.ps1          # status of all tasks
powershell -ExecutionPolicy Bypass -File .harness\scripts\verify.ps1          # all checks before a review
powershell -ExecutionPolicy Bypass -File .harness\scripts\verify.ps1 -Quick   # handoff, whitelist and commits only
```

Every script and its options: `.harness/guide/USAGE_GUIDE.md`, Section 6. How each AI tool loads this contract: `.harness/guide/IDE-ADAPTER-MATRIX.md`.
