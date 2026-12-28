# CLAUDE.md — Thin Adapter for Claude Code

> This is a **thin adapter** for Claude Code. The single source of truth for all 8 roles, Cowork zones, Handoff protocol, and verification commands lives in **[AGENTS.md](AGENTS.md)** and **`.agent/`**.

## Activation Rules
1. **Session Start**: Read `AGENTS.md`, `PROGRESS.md`, and `.agent/rules/06-lessons-learned.md`.
2. **Clarify First**: for any new request that changes something, follow `.agent/workflows/00-request-intake.md` — ask the user what is unclear, summarize, and WAIT for a clear yes before creating or changing any file, branch, or commit.
3. **Subagents**: All 8 files under `.claude/agents/` are thin pointers to `.agent/skills/<role>/SKILL.md`. Do NOT duplicate rules here.
4. **Typical Lead Roles (in multi-AI teams)**: `@backend`, `@data`, `@fe` (implementation, migrations, tests within Whitelist, Handoff Section 4) and `@reviewer` (independent read-only verification, Section 5).
5. **Guardrail Hooks**: `.claude/settings.json` automatically blocks writes to `01_Input/`, asks before `git push` / `git merge`, and reminds handoff updates on session stop.
