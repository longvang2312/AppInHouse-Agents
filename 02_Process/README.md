# 02_Process — Wave Planning & System-Wide Audits

## Folder Structure
- **`plans/`**: Wave-level roadmaps and execution plans (`PLAN-<wave>.md`) authored by `@arch` from `01_Input/`. Individual tasks are split Just-in-Time into `docs/handoffs/`.
- **`audits/`**: Full-system architecture or security audit reports (not per-task reviews).
- **`features.json`** (optional): machine-readable list of the features of a Wave, checked by `scripts/verify-features.ps1`. Copy `features.example.json` to start one. Its `passing` never replaces `REVIEW_PASSED` or `APPROVED` in a handoff. See Section 11 of `docs/USAGE_GUIDE.md`.

> **Anti-Overlap Rule**: Do NOT store per-task implementation notes (`*-impl-notes.md`) or per-task review reports here. Everything at the task level belongs inside `docs/handoffs/<module>/TASK-xxx.md`.
