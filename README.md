# AppInHouse-Agents — Coding Agent Framework v2.0 (Multi-IDE & Tool-Agnostic)

A clean, reusable framework for running **multiple AI coding agents / IDEs** (Antigravity/Gemini, Claude Code, Cursor, GitHub Copilot, Windsurf, Codex CLI, etc.) on the same repository with **zero rule duplication** and **zero vendor lock-in**.

---

## 2-Layer Architecture: Tool-Agnostic Core + Thin IDE Adapters

```text
AppInHouse-Agents/
├── AGENTS.md                   # [SINGLE CORE] 8 @alias roles, workflow, guardrails, verify commands
├── PROGRESS.md                 # 1-page session summary (read in 30s at session start)
│
├── .agent/                     # [SHARED KWSR BRAIN — SINGLE SOURCE OF TRUTH]
│   ├── knowledge/              # Project overview & tech stack reference
│   ├── rules/                  # 7 hard rule files (00 → 06)
│   ├── skills/                 # 8 role SKILL.md files (single source)
│   └── workflows/              # End-to-end execution workflow
│
├── 01_Input/                   # [READ-ONLY] Original user/PO source documents
├── 02_Process/                 # [WAVE PLANNING] plans/ & audits/
├── 03_Output/                  # [HUMAN-FACING DELIVERABLES] guides/ & reports/
│
├── docs/                       # [ENGINEERING RECORDS IN GIT]
│   ├── architecture/           # ADR-TEMPLATE.md & accepted ADRs
│   ├── handoffs/               # TASK-TEMPLATE.md, MINI-TASK-TEMPLATE.md & per-task handoffs
│   ├── roles/CODE_REVIEWER.md  # Independent review standard (max 3 rounds → BLOCKED_RESCOPE)
│   └── runbooks/               # Operations runbooks
│
├── scripts/                    # [HARNESS AUTOMATION]
│   ├── preflight.ps1           # Git status + clean build/test + CleanExit check
│   ├── handoff-status.ps1      # Scans handoffs for status, AC progress & review-round alerts
│   ├── sync-adapters.ps1       # One-way sync .agent/skills/ → IDE auto-discovery folders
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

## Quick Start for a New Project (3 Steps)

1. **Copy this template** (or click **Use this template** on GitHub) into your new repository.
2. **Fill in project specifics**:
   - `.agent/knowledge/01-project-overview.md`
   - `.agent/knowledge/02-tech-stack.md`
   - Update `$BuildCommand` and `$TestCommand` in `scripts/preflight.ps1` and `AGENTS.md`.
3. **Sync skills to IDE adapters**:
   ```powershell
   powershell -ExecutionPolicy Bypass -File scripts\sync-adapters.ps1
   ```

---

## Adding a New AI Tool / IDE Later

**Do NOT modify the Core layer.** Simply add a single ~10-line adapter file matching the new IDE's auto-discovery convention, pointing it to `AGENTS.md`, `PROGRESS.md`, and `.agent/`.
