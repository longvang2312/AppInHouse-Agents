# docs/outputs — Verified Human-Facing Deliverables

Store **only verified, approved deliverables** intended for human readers (POs, onboarding developers, end users, operations).

## Folder Structure
- **`guides/`**: Step-by-step setup guides, user manuals, onboarding labs.
- **`reports/`**: Phase/Wave completion summaries, approved consolidated backlogs.
- **`audits/`**: Full-system architecture or security audit reports (not per-task reviews).

> **Anti-Overlap Rule**:
> - Source code & automated tests live in the repository's code directories.
> - ADRs live in `docs/decisions/`.
> - Per-task implementation reports & QA/Security reviews live in `.harness/state/tasks/`.
> - Technical operations runbooks live in `docs/runbooks/`.
