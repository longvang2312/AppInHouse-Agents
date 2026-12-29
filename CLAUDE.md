# CLAUDE.md — Thin Adapter for Claude Code

> This is a **thin adapter** for Claude Code. The single source of truth for all 8 roles, Cowork zones, Handoff protocol, and verification commands lives in **[AGENTS.md](AGENTS.md)** and **`.agent/`**.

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
2. **Subagents**: The 8 files under `.claude/agents/` only point to those skills and limit tools. Do NOT put rules in them. Never invent tools or results, install nothing without the user's yes, and commit every status change on its own.
3. **Typical Lead Roles (in multi-AI teams)**: `@be`, `@db`, `@fe` (implementation, migrations, tests within Whitelist, Handoff Section 4) and `@qa` (independent read-only verification, Section 5).
4. **Guardrail Hooks**: `.claude/settings.json` automatically blocks writes to `01_Input/`, shows a confirmation for `git push` / `git merge` according to `releaseMode` in `harness.config.json`, asks before commands that install tools or add dependencies, and does not let a turn that changed code end without a task branch, a valid handoff, and an independent review (max 3 times per turn, then the user is told what is missing).
