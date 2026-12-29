# GitHub Copilot Adapter — Pointer to Tool-Agnostic Core

## STOP Before You Edit

Applies to every message, even a small, precise, or obvious bug fix:
- Changing files needs a yes from the user to YOUR summary in this chat. The request itself ("fix X", "I want Y") is not that yes.
- So your first reply to a change request contains NO edits: read the code, ask what is unclear, or, if nothing is unclear, state in the user's language the project, the files, the change, and the steps that follow ("handoff → code and tests → commit → independent review"), then ask whether to start.
- Several projects open and the message does not name one: ask which project. Never change more than one to be safe.
- Another project than this one: confirm its name and path, and read its AGENTS.md first.
- Questions and off-topic messages: just answer. No edits, no handoff, no list of follow-up questions.
- After the yes, do NOT just edit the file and stop. Run the whole flow without asking again: task branch → handoff in `docs/handoffs/` (`MINI-TASK-TEMPLATE.md` for a small change) with `requirements_confirmed` → code and tests → commit → independent review by a subagent → `REVIEW_PASSED`. If a step cannot run, say which one and why.

Details: `.agent/workflows/00-request-intake.md`

## Core Layer

When working in this repository, you MUST follow the single source of truth:
- `AGENTS.md` (8 `@alias` roles, 3-zone Cowork flow, Handoff protocol & 3-round circuit breaker)
- `PROGRESS.md` (current project state)
- `.agent/rules/` and `.agent/skills/<role>/SKILL.md` (role-specific rules & templates)
- `docs/roles/CODE_REVIEWER.md` (when performing independent `@qa` / `@sec` checks)

Hard constraints: NEVER modify or delete `01_Input/`; strictly follow Handoff file Whitelists; NEVER fabricate undocumented or unimplemented features. Never invent tools or results, install nothing without the user's yes, and commit every status change on its own: `.agent/rules/07-agent-state-rules.md`.
