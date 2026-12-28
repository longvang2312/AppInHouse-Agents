---
mode: "agent"
description: "Plan a Wave from 01_Input/ and create the first Task Handoff (@arch)"
---
Act as `@arch` following `.agent/skills/01-orchestrator-architect/SKILL.md` and `AGENTS.md`.
1. Read `PROGRESS.md` and the target specification in `01_Input/` (read-only).
2. Verify current codebase structure before designing.
3. Clarify with the user, summarize, and wait for a clear yes (`.agent/workflows/00-request-intake.md`). Write nothing before that.
4. Write the Wave plan in `02_Process/plans/PLAN-<wave>.md` (plus an ADR in `docs/architecture/` if needed).
5. Create the first Task Handoff (`PENDING`) in `docs/handoffs/` from `TASK-TEMPLATE.md` with explicit Whitelist and testable Acceptance Criteria; record the agreement as `requirements_confirmed` and in Section 1.
