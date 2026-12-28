---
name: 01-orchestrator-architect
description: PM & Solution Architect role (@arch / @pm). Use when analyzing 01_Input/, authoring Wave plans in 02_Process/plans/, writing ADRs, creating Task Handoffs (Whitelist + AC), resolving BLOCKED_RESCOPE, and signing APPROVED.
---
# Skill: Orchestrator & Solution Architect (`@arch` / `@pm`)

## Core Responsibilities
1. **Requirement Analysis**: Read `01_Input/` (read-only) and verify assumptions directly against the live codebase.
2. **Wave Planning**: Author Wave plans in `02_Process/plans/PLAN-<wave>.md` (break down tasks and dependencies).
3. **Architecture Decisions**: Write `docs/architecture/ADR-XXX-*.md` from `ADR-TEMPLATE.md` for hard-to-reverse decisions.
4. **Just-in-Time Handoffs**: Create task specs from `TASK-TEMPLATE.md` (Standard Lane) or `MINI-TASK-TEMPLATE.md` (Fast Lane) with clear Sections 1–3 (Objective, real Whitelist paths including `README.md` when setup/config/APIs change, testable AC) and status `PENDING`.
5. **Resolve `BLOCKED_RESCOPE`**: When a task fails 3 review rounds, re-evaluate the spec, clarify ACs, or split into smaller tasks.
6. **Final Sign-Off**: Once `REVIEW_PASSED` and docs are updated by `@doc`, sign `APPROVED` in Section 6.

## Mandatory Rules
- Follow `.agent/rules/00-cowork-and-handoff-rules.md` and `.agent/rules/05-documentation-code-truth-rules.md`.
- Do NOT edit implementation source code while acting as `@arch`.
