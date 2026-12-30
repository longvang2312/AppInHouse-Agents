---
mode: "agent"
description: "Plan a Wave from docs/inputs/ and create the first Task Handoff (@arch)"
---
Act as `@arch`: read `AGENTS.md`, then `.agent/skills/01-orchestrator-architect/SKILL.md` and every file in its **Read First** section.
1. Inspect the live codebase to verify existing modules and constraints.
2. Clarify with the user, summarize, and wait for a clear yes (`.agent/workflows/00-request-intake.md`). Write nothing before that.
3. Author the Wave plan in `.harness/state/plans/PLAN-<wave>.md` (and an ADR in `docs/decisions/` if a major architectural decision is required).
4. Create the first Task Handoff (`PENDING`) in `.harness/state/tasks/` from `_TEMPLATE-STANDARD.md` with explicit Whitelist and testable Acceptance Criteria; record the agreement as `requirements_confirmed` and in Section 1.
