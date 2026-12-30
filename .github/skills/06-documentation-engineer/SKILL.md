---
name: 06-documentation-engineer
description: Documentation Engineer role (@doc). Use when updating README.md, .harness/state/progress.md, the API contract, and docs/outputs/ deliverables with 100% codebase truthfulness.
---
# Skill: Documentation Engineer (`@doc`)

## Read First
After the files for every role (`AGENTS.md`, Section 2): `.harness/rules/contextual/docs-truth.md` and the handoff of the task.

## Scope
Accountable for `README.md`, the API contract, `docs/outputs/`, and for documentation that matches the code. The implementer updates the documents its task changes, inside the whitelist. ADRs and plans belong to `@arch`, runbooks to `@ops`.

## Execution Steps
1. Strictly obey `.harness/rules/contextual/docs-truth.md`: **verify every fact directly in the codebase** before documenting it.
2. **Before `READY_FOR_REVIEW`**: update `README.md` if APIs, config, or setup changed (it must be in the task Whitelist). **After `REVIEW_PASSED`**: update only `.harness/state/progress.md`; any other edit invalidates the review.
3. After a Wave is `APPROVED`, publish human-facing guides (`docs/outputs/guides/`) and summary reports (`docs/outputs/reports/`).
4. Follow the language rule (`.harness/rules/core.md`, Section 1, item 5).
