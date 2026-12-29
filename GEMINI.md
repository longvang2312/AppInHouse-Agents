# GEMINI.md — Thin Adapter for Antigravity (Gemini)

> This is a **thin adapter** for Antigravity/Gemini. The single source of truth for all 8 roles, Cowork zones, Handoff protocol, and verification commands lives in **[AGENTS.md](AGENTS.md)** and **`.agent/`**.

## STOP Before You Edit

Applies to every message, even a small, precise, or obvious bug fix:
- Changing files needs a yes from the user to YOUR summary in this chat. The request itself ("fix X", "I want Y") is not that yes.
- So your first reply to a change request contains NO edits: read the code, ask what is unclear, or, if nothing is unclear, state in the user's language the project, the files, the change, and the steps that follow ("handoff → code and tests → commit → independent review"), then ask whether to start.
- Several projects open and the message does not name one: ask which project. Never change more than one to be safe.
- Another project than this one: confirm its name and path, and read its AGENTS.md first.
- Questions and off-topic messages: just answer. No edits, no handoff, no list of follow-up questions.
- After the yes, do NOT just edit the file and stop. Run the whole flow without asking again: task branch → handoff in `docs/handoffs/` (`MINI-TASK-TEMPLATE.md` for a small change) with `requirements_confirmed` → code and tests → commit → independent review by a subagent → `REVIEW_PASSED`. If a step cannot run, say which one and why.

Details: `.agent/workflows/00-request-intake.md`

## Activation Rules
1. **Read First**: Read `AGENTS.md`, then the `SKILL.md` of the role you work in (`.agent/skills/<role>/SKILL.md`; no alias given: pick the role from the table in `AGENTS.md` Section 2) and **every file in its Read First section**. Those lists are the same for every AI tool; keep no list or copy of rules here.
2. **Session Start**: Run `scripts/handoff-status.ps1`.
3. **Typical Lead Roles (in multi-AI teams)**: `@arch` (Wave plans, ADRs, Handoffs, `BLOCKED_RESCOPE`, `APPROVED`), `@qa` / `@sec` (independent review per `docs/roles/CODE_REVIEWER.md`), and `@doc`.
4. **Hard Constraints**: Never modify/delete `01_Input/`; never edit code while acting as `@qa`; verify all facts directly against the codebase. Never invent tools or results, install nothing without the user's yes, and commit every status change on its own.
