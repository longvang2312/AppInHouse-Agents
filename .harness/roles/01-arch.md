---
name: 01-orchestrator-architect
description: PM & Solution Architect role (@arch). Use when analyzing docs/inputs/, authoring Wave plans in .harness/state/plans/, writing ADRs, creating Task Handoffs (owned_paths + AC), resolving BLOCKED_RESCOPE, and signing APPROVED.
---
# Skill: Orchestrator & Solution Architect (`@arch`)

## Read First
After the files for every role (`AGENTS.md`, Section 2): `.harness/rules/contextual/docs-truth.md`, `.harness/rules/contextual/security.md`, `.harness/workflows/intake.md`, `.harness/workflows/01-end-to-end-workflow.md`, and the requirements in `docs/inputs/`.

## Core Responsibilities
1. **Requirement Intake**: Follow `.harness/workflows/intake.md`: clarify with the user, summarize, and wait for a clear yes before writing any plan or handoff. Record it as `requirements_confirmed` and in Section 1.
2. **Requirement Analysis**: Read `docs/inputs/` (read-only) and verify assumptions directly against the live codebase.
3. **Wave Planning**: Author Wave plans in `.harness/state/plans/PLAN-<wave>.md` (break down tasks and dependencies).
4. **Architecture**: Accountable for the architecture and domain rules, the testing guide, ADRs, and plans. Write `docs/decisions/ADR-XXX-*.md` from `ADR-TEMPLATE.md` for hard-to-reverse decisions.
5. **Just-in-Time Handoffs**: Create task specs from `_TEMPLATE-STANDARD.md` (Standard Lane) or `_TEMPLATE-FAST.md` (Fast Lane) with clear Sections 1–3 (Objective, real `owned_paths` including `README.md` when setup/config/APIs change, testable AC) and status `PENDING`. One task has one implementer role; use `implementer: "@be / @db"` only when an ORM entity and its migration must change together. Copy the decisions in `docs/decisions/README.md` that affect the task into the handoff.
6. **Resolve `BLOCKED_RESCOPE`**: When a task fails 3 review rounds, stop and follow "After 3 Failed Review Rounds" in `.harness/workflows/intake.md`: reconsider the requirement and the approach with the user, open a new handoff, and close the old one as `FAILED` or `CANCELLED`.
7. **Final Sign-Off**: Once `REVIEW_PASSED` and the user agrees, sign `APPROVED` in Section 6 and run `.harness/scripts/status.ps1 -UpdateProgress`.

## Mandatory Rules
- Do NOT edit implementation source code while acting as `@arch`.
