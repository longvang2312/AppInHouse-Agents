# GEMINI.md — Thin Adapter for Antigravity (Gemini)

> This is a **thin adapter** for Antigravity/Gemini. The single source of truth for all 8 roles, Cowork zones, Handoff protocol, and verification commands lives in **[AGENTS.md](AGENTS.md)** and **`.agent/`**.

## Activation Rules
1. **Session Start**: Read `AGENTS.md` and `PROGRESS.md`; run `scripts/handoff-status.ps1`.
2. **Clarify First**: for any new request that changes something, follow `.agent/workflows/00-request-intake.md` — ask the user what is unclear, summarize, and WAIT for a clear yes before creating or changing any file, branch, or commit.
3. **On `@alias`**: Read the matching `.agent/skills/<role>/SKILL.md` and relevant `.agent/rules/` files.
4. **Typical Lead Roles (in multi-AI teams)**: `@arch` / `@pm` (Wave plans, ADRs, Handoffs, `BLOCKED_RESCOPE`, `APPROVED`), `@qa` / `@sec` (independent review per `docs/roles/CODE_REVIEWER.md`), and `@doc`.
5. **Hard Constraints**: Never modify/delete `01_Input/`; never edit code while acting as `@reviewer`; verify all facts directly against the codebase.
