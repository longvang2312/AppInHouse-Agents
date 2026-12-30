# Progress — 1-Page Project Progress Tracker (Read in 30s at Session Start)

> **Rule**: Read this file at the start of every session and update it before ending a session or after merging a major PR. Detailed per-task state lives in `.harness/state/tasks/` (run `.harness/scripts/status.ps1`).

- **Project**: `<Project Name>`
- **Main Branch**: `main` (Latest commit: `<not initialized>`)
- **Current Wave**: `Wave 1 — Foundation Setup`
- **Last Updated**: `YYYY-MM-DD`

---

## 1. Current Module Status

| Module | Last `APPROVED` Task | Active / Next Task | Notes / Risks |
| :--- | :--- | :--- | :--- |
| `<core>` | — | `TASK-001` *(not yet created)* | Initial project & environment setup |

---

## 2. Accepted Architecture Decision Records (ADRs)

| ADR ID | Title | Status |
| :--- | :--- | :--- |
| — | *(None yet — create from `docs/decisions/ADR-TEMPLATE.md` for major architectural decisions)* | — |

### Small Project-Wide Decisions
> One line each, max 15 rows. Use an ADR if it is costly to reverse or affects several modules.
> `@arch` copies the decisions that affect a task into its handoff.
> When full: delete superseded rows and move coding conventions to `.agent/rules/` (as its own task, not after `REVIEW_PASSED`).

| Date | Decision | Why |
| :--- | :--- | :--- |
| — | *(None yet)* | — |

---

## 3. Next Actions

1. Place original requirements/specs into `docs/inputs/`.
2. Fill in `.agent/knowledge/01-project-overview.md` and `.agent/knowledge/02-tech-stack.md`.
3. Invoke `@arch` to author `.harness/state/plans/PLAN-wave1.md` and create the first Handoff (`TASK-001`).
