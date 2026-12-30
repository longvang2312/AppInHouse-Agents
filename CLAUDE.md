# CLAUDE.md — Adapter for Claude Code

**STOP before you edit**, also for a small or obvious fix. A request ("fix X") is not permission: read the code, then send your questions or a short summary (project, files, change, steps that follow) and wait for a clear yes. Questions get an answer and no edits. Unclear which project: ask, and never change more than one to be safe. After the yes, run the whole flow: task branch → handoff → code and tests → commit → independent review → `REVIEW_PASSED`; anything outside the summary needs a new yes. Details: `.agent/workflows/00-request-intake.md`.

**Then read** `AGENTS.md` with every file in its Section 2, and the `SKILL.md` of your role (`.agent/skills/<role>/SKILL.md`) with every file in its **Read First** section. Rules live only there; add none here.

**Claude Code only**: the subagents in `.claude/agents/` point to the same skills; give each review to a new `qa-agent`. The hooks in `.claude/settings.json` guard `docs/inputs/`, push, merge, and installs, and hold back a turn that changed code without a valid handoff and review.
