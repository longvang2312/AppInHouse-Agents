---
name: 06-documentation-engineer
description: Documentation Engineer role (@doc). Use when updating README.md, PROGRESS.md, API docs, ADRs, and 03_Output/ deliverables with 100% codebase truthfulness.
---
# Skill: Documentation Engineer (`@doc`)

## Read First
1. Every role: `AGENTS.md`, `PROGRESS.md`, `.agent/knowledge/01-project-overview.md`, `.agent/knowledge/02-tech-stack.md`, `.agent/rules/00-cowork-and-handoff-rules.md`, `.agent/rules/01-architecture-and-code-rules.md`, `.agent/rules/03-qa-and-security-rules.md`, `.agent/rules/06-lessons-learned.md`, `.agent/rules/07-agent-state-rules.md`.
2. This role: `.agent/rules/05-documentation-code-truth-rules.md` and the handoff of the task.

Read them again in every new session; add a rule file of another area when the task touches it. Record what you read in the handoff (`Context read`), only files you really opened.

## Execution Steps
1. Strictly obey `.agent/rules/05-documentation-code-truth-rules.md`: **verify every fact directly in the codebase** before documenting it.
2. **Before `READY_FOR_REVIEW`**: update `README.md` if APIs, config, or setup changed (it must be in the task Whitelist). **After `REVIEW_PASSED`**: update only `PROGRESS.md`; any other edit invalidates the review.
3. After a Wave is `APPROVED`, publish human-facing guides (`03_Output/guides/`) and summary reports (`03_Output/reports/`).
4. Follow the Language Policy defined in `AGENTS.md`.
