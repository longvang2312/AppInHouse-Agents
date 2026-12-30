# .harness/state — Tasks, Plans & Progress

## Folder Structure
- **`tasks/`**: One file per task, created from a `_TEMPLATE-*.md` file. The single source of the status of a task.
- **`plans/`**: Wave-level roadmaps and execution plans (`PLAN-<wave>.md`) authored by `@arch` from `docs/inputs/`. Individual tasks are split Just-in-Time into `tasks/`.
- **`progress.md`**: 1-page summary, read at the start of a session.
- **`feature_list.json`** (optional): machine-readable list of the features of a Wave, checked by `.harness/scripts/verify-features.ps1`. Copy `feature_list.example.json` to start one. It holds no status: a verification command that passes never replaces `REVIEW_PASSED` or `APPROVED` in a handoff. See Section 11 of `.harness/guide/USAGE_GUIDE.md`.

> **Anti-Overlap Rule**: Do NOT store per-task implementation notes (`*-impl-notes.md`) or per-task review reports next to the plans. Everything at the task level belongs inside its file in `tasks/`. System-wide architecture or security audit reports go to `docs/outputs/audits/`.
