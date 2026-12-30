# IDE Adapter Compatibility Matrix

This matrix documents how each supported IDE/coding agent loads the **Core Contract** (`AGENTS.md` + `.harness/`), which artifacts are **committed to Git** vs. **synced locally**, and how each adapter is verified.

> **Policy**: Never assume two IDEs load instructions or skills identically. Only mark an adapter as `VERIFIED` after passing `.harness/scripts/check-adapters.ps1` **and** a live smoke test in the target IDE version.

---

## 1. Compatibility & Sync Strategy Matrix

| Adapter / IDE | Instruction Entrypoints | Skill Mirror Path | Git Strategy | Workflow / Hook Mechanism | Smoke-Test Status | Subagent for Independent Review |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **Antigravity / Gemini** | `AGENTS.md` + `GEMINI.md` | `.agents/skills/` | Local-sync (gitignored); generated via `.harness/scripts/init.ps1`. Without it, Antigravity sees no skills and only reads `.harness/roles/` through `GEMINI.md` | `@alias` + workspace rules | `NOT VERIFIED` *(2.x was checked with skills in `.agent/skills/`, which 3.0 no longer has)* | Created on request; definition files in `.agents/agents/` (none shipped). `NOT VERIFIED` |
| **GitHub Copilot (Local & Cloud/CI)** | `.github/copilot-instructions.md` | `.github/skills/` | **COMMITTED to Git** *(CI enforces zero drift via `sync-adapters.ps1 -Check -Targets github`)* | `.github/prompts/*.prompt.md` + `.github/workflows/ci-pr.yml` | `STRUCTURAL_PASS` *(verify per client)* | VS Code: reads `.claude/agents/`, `NOT VERIFIED`. Cloud and Copilot CLI: not checked |
| **Claude Code** | `CLAUDE.md` + `.claude/agents/*.md` | `.claude/skills/` | Local-sync (gitignored); generated via `.harness/scripts/init.ps1` | `.claude/settings.json` (`UserPromptSubmit` reminder to ask before editing, `PreToolUse` guards for `docs/inputs/` and for push/merge per `releaseMode`, `Stop` check that a turn which changed code has a valid handoff and independent review — local assistant guardrail only; CI is the authoritative gate) | `STRUCTURAL_PASS` *(verify local CLI)* | `qa-agent`, `security-reviewer` in `.claude/agents/` |
| **Cursor IDE** | `.cursor/rules/00-harness.mdc` | `.cursor/skills/` | Local-sync (gitignored); generated via `.harness/scripts/init.ps1` | `.cursor/commands/*.md` slash commands | `STRUCTURAL_PASS` *(verify IDE version)* | Reads `.claude/agents/`. `NOT VERIFIED` |
| **Windsurf IDE** | `.windsurfrules` | *(Reads `.harness/roles/` via reference)* | Committed (thin pointer) | Workspace rules | `STRUCTURAL_PASS` *(verify IDE version)* | Windsurf documentation now redirects to Devin (`NOT VERIFIED` in the tools). Devin CLI: definition files in `.devin/agents/` or `.agents/agents/`, experimental (none shipped), `NOT VERIFIED`. Editor: not checked |

**One reading list for all**: `AGENTS.md` Section 2 for every role, plus the **Read First** section of `.harness/roles/<role>.md`. Adapters point to it and hold no list or copy of rules of their own; `.harness/scripts/check-adapters.ps1` fails when a shipped agent, command or prompt breaks this, and warns for entry files such as `CLAUDE.md`.

### Subagents for the Independent Review

`.claude/agents/` is the only set of agent files in this repository. Do not copy it for another tool: for a tool that does not read it, the review prompt in [`USAGE_GUIDE.md`](USAGE_GUIDE.md) (Step C) is meant to work with any subagent. Codex CLI reads `AGENTS.md` and has no row above; its subagent support was not checked. If a tool has no subagents or you are not sure, review in a new session.

The subagent column comes from the vendor documentation read on 2026-12-29: [Cursor](https://cursor.com/docs/subagents) *(search excerpt only)*, [VS Code](https://code.visualstudio.com/docs/agent-customization/custom-agents) *(search excerpt only)*, [Antigravity](https://antigravity.google/docs/subagents.md), [Devin](https://docs.devin.ai/cli/subagents.md). Except for Claude Code, no subagent was run in these tools: `NOT VERIFIED`.

Being read-only is an instruction, not a lock. `tools:` in `.claude/agents/` uses the tool names of Claude Code, and other tools may map or ignore them; even in Claude Code the reviewer keeps `Edit` and `Bash` to write Section 5 and run tests. `.harness/scripts/validate-handoff.ps1 -CheckGitDiff -CheckCommit` catches only a part: with status `READY_FOR_REVIEW`, `REVIEW_PASSED` or `APPROVED`, code changed after `verification.commit` fails. It does **not** catch a reviewer who also moves the recorded commits to the new one, or who edits code and sets `CHANGES_REQUESTED`. Right after each review, check with `git status --short` and `git log --stat` that the commits made after the latest `READY_FOR_REVIEW` commit changed only the handoff file and `.harness/state/progress.md`.

---

## 2. Why `.github/skills/` Is Committed While Local Mirrors Are Ignored

- **Local IDEs** (Claude Code, Cursor, Antigravity local) run on developer machines where `.harness/scripts/init.ps1` (or `.harness/scripts/sync-adapters.ps1 -Sync`) runs during onboarding. Keeping `.agents/skills/`, `.claude/skills/`, and `.cursor/skills/` copies out of Git prevents noisy duplicate diffs in PRs. The sync script writes a `.gitignore` inside each folder that lists only the generated skills, so skills the project adds there itself can still be committed.
- **GitHub Copilot Cloud / Remote Agents** execute directly from the checked-out Git repository without running local developer scripts. Committing `.github/skills/` guarantees remote Copilot agents always have up-to-date core skills (external skills are never synced into `.github/skills/`), while `.github/workflows/ci-pr.yml` runs `.harness/scripts/sync-adapters.ps1 -Check -Targets github` to fail any PR where `.harness/roles/` changed without syncing `.github/skills/`.

---

## 3. Per-IDE Smoke Test Checklist

Before marking an adapter `VERIFIED` for a specific tool version:

1. **Automated Structural Verification**: Run `powershell -ExecutionPolicy Bypass -File .harness\scripts\check-adapters.ps1` (exit code `0`).
2. **Core Contract Loaded**: Start a fresh session in the target IDE and ask *"What are the rules for `docs/inputs/` and the 3-round review limit?"* — confirm it answers accurately from `AGENTS.md`.
3. **Skill Discovery**: Invoke `@arch` or `@qa` and confirm the agent reads the corresponding file in `.harness/roles/`.
4. **Workflow / Command Trigger**: Trigger a workflow command (e.g., `/plan-wave` in Cursor, prompt file in Copilot, subagent in Claude Code).
5. **Enforcement Check**: Verify `.harness/scripts/preflight.ps1` and `.harness/scripts/validate-handoff.ps1 -CheckGitDiff -CheckCommit` block unauthorized edits even if the model ignores prompt rules.
