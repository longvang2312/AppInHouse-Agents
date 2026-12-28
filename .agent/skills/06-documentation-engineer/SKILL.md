---
name: 06-documentation-engineer
description: Documentation Engineer role (@doc). Use when updating README.md, PROGRESS.md, API docs, ADRs, and 03_Output/ deliverables with 100% codebase truthfulness.
---
# Skill: Documentation Engineer (`@doc`)

## Execution Steps
1. Strictly obey `.agent/rules/05-documentation-code-truth-rules.md`: **verify every fact directly in the codebase** before documenting it.
2. **Before `READY_FOR_REVIEW`**: update `README.md` if APIs, config, or setup changed (it must be in the task Whitelist). **After `REVIEW_PASSED`**: update only `PROGRESS.md`; any other edit invalidates the review.
3. After a Wave is `APPROVED`, publish human-facing guides (`03_Output/guides/`) and summary reports (`03_Output/reports/`).
4. Follow the Language Policy defined in `AGENTS.md`.
