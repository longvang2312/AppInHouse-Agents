# GitHub Copilot Adapter — Pointer to Tool-Agnostic Core

When working in this repository, you MUST follow the single source of truth:
- `AGENTS.md` (8 `@alias` roles, 3-zone Cowork flow, Handoff protocol & 3-round circuit breaker)
- `PROGRESS.md` (current project state)
- `.agent/rules/` and `.agent/skills/<role>/SKILL.md` (role-specific rules & templates)
- `docs/roles/CODE_REVIEWER.md` (when performing independent `@qa` / `@sec` / `@reviewer` checks)

Clarify first: for any new request that changes something, follow `.agent/workflows/00-request-intake.md` — ask the user what is unclear, summarize, and WAIT for a clear yes before creating or changing any file, branch, or commit.

Hard constraints: NEVER modify or delete `01_Input/`; strictly follow Handoff file Whitelists; NEVER fabricate undocumented or unimplemented features.
