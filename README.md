# AppInHouse-Agents — Coding Agent Framework v2.1 (Enforced Harness & Multi-IDE)

A clean, tool-agnostic **Development Harness** for running multiple AI coding agents / IDEs (Antigravity/Gemini, Claude Code, Cursor, GitHub Copilot, Windsurf, Codex CLI, etc.) on the same repository with **machine-enforced gates**, **zero rule duplication**, and **zero vendor lock-in**.

> **Full Step-by-Step Manual**: See **[docs/USAGE_GUIDE.md](docs/USAGE_GUIDE.md)** for setup, daily prompt playbooks, multi-IDE usage, external skills, and MCP configuration.

---

## 2-Layer Architecture: Tool-Agnostic Core + Thin IDE Adapters

```text
AppInHouse-Agents/
├── AGENTS.md                   # [SINGLE CORE] 8 @alias roles, risk lanes, state guards, verify cmds
├── PROGRESS.md                 # 1-page session summary (read in 30s at session start)
│
├── .agent/                     # [SHARED KWSR BRAIN — SINGLE SOURCE OF TRUTH]
│   ├── knowledge/              # Project overview & tech stack reference
│   ├── rules/                  # 7 hard rule files (00 → 06)
│   ├── skills/                 # 8 role SKILL.md files (single source, validated)
│   ├── workflows/              # End-to-end execution workflow
│   └── local.config.example.json # Example for external/temporary skill folders (gitignored)
│
├── 01_Input/                   # [READ-ONLY] Original user/PO source docs (3-layer protected)
├── 02_Process/                 # [WAVE PLANNING] plans/ & audits/
├── 03_Output/                  # [HUMAN-FACING DELIVERABLES] guides/ & reports/
│
├── docs/                       # [ENGINEERING RECORDS IN GIT]
│   ├── USAGE_GUIDE.md          # Complete setup & daily prompt playbook
│   ├── architecture/           # ADR-TEMPLATE.md & accepted ADRs
│   ├── handoffs/               # TASK-TEMPLATE.md, MINI-TASK-TEMPLATE.md (YAML frontmatter)
│   ├── roles/CODE_REVIEWER.md  # Independent review standard (max 3 rounds → BLOCKED_RESCOPE)
│   └── runbooks/               # Operations runbooks
│
├── scripts/                    # [ENFORCED HARNESS — PowerShell 5.1 & pwsh 7+]
│   ├── preflight.ps1           # 01_Input guard + Git status + Handoff validation + Build/Test
│   ├── validate-handoff.ps1    # Enforces YAML schema, Risk Lane, State Machine, Circuit Breaker & Whitelist
│   ├── handoff-status.ps1      # Scans YAML frontmatter for status, AC progress & review alerts
│   ├── sync-adapters.ps1       # Validates SKILL.md & syncs to IDEs (-Check for CI drift detection)
│   └── hooks/                  # Guards blocking writes to 01_Input/ & reminding handoff updates
│
└── [THIN MULTI-IDE ADAPTERS — POINTERS TO CORE ONLY]
    ├── GEMINI.md               # Antigravity / Gemini
    ├── CLAUDE.md + .claude/    # Claude Code (thin subagent pointers + hooks)
    ├── .cursor/                # Cursor IDE (scoped .mdc rules + slash commands + synced skills)
    ├── .github/                # GitHub Copilot (instructions + prompts + PR template + CI gate)
    └── .windsurfrules          # Windsurf IDE
```

---

## Quick Start (3 Steps)

1. **Copy this template** (or click **Use this template** on GitHub) into your new repository.
2. **Fill in project specifics**:
   - `.agent/knowledge/01-project-overview.md` and `.agent/knowledge/02-tech-stack.md`
   - `$BuildCommand` and `$TestCommand` in `scripts/preflight.ps1`
3. **Sync & verify**:
   ```powershell
   powershell -ExecutionPolicy Bypass -File scripts\sync-adapters.ps1
   powershell -ExecutionPolicy Bypass -File scripts\sync-adapters.ps1 -Check
   powershell -ExecutionPolicy Bypass -File scripts\preflight.ps1
   ```

See **[docs/USAGE_GUIDE.md](docs/USAGE_GUIDE.md)** for full daily workflows and prompt templates.
