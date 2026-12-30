# AppInHouse-Agents — Coding Agent Framework (Enforced Harness & Multi-IDE)

A clean, tool-agnostic **Development Harness** for running multiple AI coding agents / IDEs (Antigravity/Gemini, Claude Code, Cursor, GitHub Copilot, Windsurf, Codex CLI, etc.) on the same repository with **machine-enforced gates**, **commit-bound verification**, **zero rule duplication**, and **zero vendor lock-in**.

> **Installation**: See **[INSTALL.md](INSTALL.md)**.
>
> **Daily use, quick start**: See **[.harness/guide/QUICKSTART.md](.harness/guide/QUICKSTART.md)**.
>
> **Full Step-by-Step Manual**: See **[.harness/guide/USAGE_GUIDE.md](.harness/guide/USAGE_GUIDE.md)** and **[.harness/guide/IDE-ADAPTER-MATRIX.md](.harness/guide/IDE-ADAPTER-MATRIX.md)**.

---

## 3-Layer Architecture: Core Contract + IDE Adapters + Enforcement Layer

```text
AppInHouse-Agents/
├── AGENTS.md                   # [CORE CONTRACT] Start rule, reading list, 8 roles, invariants (max 80 lines)
│
├── docs/                       # [PROJECT RECORDS — WHAT]
│   ├── project-overview.md     # Goal, modules & users of the project
│   ├── tech-stack.md           # Versions, install & start commands
│   ├── inputs/                 # User-owned source docs: users edit freely, agents only read
│   ├── outputs/                # Human-facing deliverables: guides/, reports/ & audits/
│   ├── decisions/              # README.md (ADR table + small decisions), ADR-TEMPLATE.md & accepted ADRs
│   └── runbooks/               # Operations runbooks
│
├── .harness/                   # [HARNESS — HOW & STATE]
│   ├── VERSION                 # Harness version
│   ├── config.json             # Project settings: main branch, releaseMode, enabledRoles, build/test commands, highRiskPaths
│   ├── local.config.example.json # Example for external/temporary skill folders (the copy is gitignored)
│   ├── roles/                  # 8 role files (single source); the SKILL.md files of the AI tools are generated from them
│   ├── rules/                  # core.md (every role), review.md (max 3 rounds → BLOCKED_RESCOPE), contextual/
│   ├── workflows/              # intake.md (ask first) & end-to-end workflow
│   ├── observability/          # failure-log.md: lessons learned in the project
│   ├── state/                  # What is going on
│   │   ├── progress.md         # Auto-generated 1-page task summary (status.ps1 -UpdateProgress)
│   │   ├── tasks/              # Flat T-001-<slug>.md files; _TEMPLATE-STANDARD.md, _TEMPLATE-FAST.md
│   │   ├── plans/              # Wave plans (_TEMPLATE-PLAN.md; plain '-' bullets, no checkboxes)
│   │   └── feature_list.example.json # Copy to feature_list.json (optional, stateless)
│   ├── guide/                  # USAGE_GUIDE, QUICKSTART, QUALITY-TEMPLATE, IDE-ADAPTER-MATRIX
│   ├── hooks/                  # UserPromptSubmit, PreToolUse & Stop guards
│   └── scripts/                # [ENFORCEMENT LAYER — PowerShell 5.1 & pwsh 7+]
│       ├── install.ps1         # Installs or updates the harness in another repository (template repo only)
│       ├── init.ps1            # One-command workspace bootstrap (sync + verify + preflight)
│       ├── verify.ps1          # All checks before a review with one command (-Quick, -E2E, -RequireApproved)
│       ├── preflight.ps1       # Git status + Handoff + Lint/Build/Test/E2E
│       ├── validate-handoff.ps1 # Enforces YAML schema, review_history, commit binding & Git diff owned_paths
│       ├── status.ps1          # Scans YAML frontmatter, prints enabled roles & generates/checks progress.md
│       ├── verify-features.ps1 # Optional stateless feature list: schema, owned_paths, run one feature check
│       ├── spawn-worktree.ps1  # Creates ../<repo>-<task_id> worktree for parallel tasks and syncs adapters
│       ├── sync-adapters.ps1   # Generates SKILL.md files from roles/ (-Sync / -Check; .github/skills/ committed for CI)
│       ├── check-adapters.ps1  # Smoke-tests adapter entrypoints, hooks JSON, rules & skill sync
│       ├── lib/                # Shared helpers (paths, config loading, Git calls)
│       └── tests/              # Regression tests for the gates and the installer
│
└── [MULTI-IDE ADAPTERS — POINTERS TO CORE]
    ├── GEMINI.md               # Antigravity / Gemini
    ├── CLAUDE.md + .claude/    # Claude Code (subagent pointers + PowerShell hooks)
    ├── .cursor/                # Cursor IDE (core .mdc rule + slash commands + local-synced skills)
    ├── .github/                # GitHub Copilot (instructions + prompts + committed skills + PR CI gate)
    └── .windsurfrules          # Windsurf IDE
```

---

## Quick Start (3 Steps)

1. **Install into your repository** (new or existing), from a checkout of this template:
   ```powershell
   powershell -ExecutionPolicy Bypass -File .harness\scripts\install.ps1 -Target D:\Projects\MyApp
   ```
   It asks whether agents may push and merge on their own after you approve a task (`-Mode ask` or `-Mode auto` skips the question). Your existing files are never overwritten. For a brand-new repository you can also click **Use this template** on GitHub.
2. **Fill in project specifics**:
   - `docs/project-overview.md` and `docs/tech-stack.md` (keep `<Project Name>` for now)
   - `buildCommand`, `testCommand` and `mainBranch` in `.harness/config.json`
   - Toolchain setup step in `.github/workflows/ci-pr.yml` (and its `branches:` filter if the main branch is not `main`)
3. **Bootstrap & verify**:
   ```powershell
   powershell -ExecutionPolicy Bypass -File .harness\scripts\init.ps1
   ```
   Before you replace `<Project Name>` and leave Template Mode, go through the 4 readiness points at the end of `docs/tech-stack.md`.

To update a project later, pull this template and run the same install command again.

See **[.harness/guide/USAGE_GUIDE.md](.harness/guide/USAGE_GUIDE.md)** for full daily workflows and prompt templates.

## Advanced Operations (Optional)

- **[Fresh Session Test](.harness/guide/USAGE_GUIDE.md#10-fresh-session-test)**: 5 questions that show whether the repository explains itself.
- **[Feature list](.harness/guide/USAGE_GUIDE.md#11-optional-machine-readable-feature-list)**: `.harness/state/feature_list.json` with one verification command per feature, checked by `.harness/scripts/verify-features.ps1`. It does not replace the review of a task.
- **[Parallel tasks](.harness/guide/USAGE_GUIDE.md#12-parallel-tasks-with-git-worktrees)**: 2–3 tasks at once in separate Git worktrees, never more than you can review.
- **[Goals and scheduled runs](.harness/guide/USAGE_GUIDE.md#13-goal-vs-scheduled-automations)**: which one to use, and 4 risks to check in long-running automation.
