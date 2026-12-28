# AGENTS.md — Single Source of Truth for All AI Agents & IDEs (v2.1 Enforced Harness)

This document governs **all AI agents and IDEs** (Antigravity/Gemini, Claude Code, Cursor, GitHub Copilot, Windsurf, Codex CLI, etc.) operating in this repository. All vendor-specific files (`GEMINI.md`, `CLAUDE.md`, `.cursor/`, `.github/`, `.windsurfrules`) are thin adapters pointing here.

---

## 1. The 8 Agent Roles & Prompt Aliases (`@alias`)

When invoked with any alias below, immediately adopt that role and read its `SKILL.md` under `.agent/skills/`:

| # | Aliases | Core Skill (`.agent/skills/`) | Primary Responsibilities |
| :-: | :--- | :--- | :--- |
| **1** | `@arch`, `@pm` | `01-orchestrator-architect/SKILL.md` | Analyze `01_Input/`, plan Waves (`02_Process/plans/`), author ADRs (`docs/architecture/`), create Task Handoffs (YAML frontmatter + Whitelist + AC), resolve `BLOCKED_RESCOPE`, and sign off `APPROVED`. |
| **2** | `@backend`, `@coder` | `02-implementation-backend/SKILL.md` | Implement business logic, APIs, SDKs, and fixes strictly within the Whitelist; write Unit/Integration tests; record structured Verification Evidence in Section 4. |
| **3** | `@data`, `@db` | `03-data-engineer/SKILL.md` | Design database schemas, ORM/Migrations, indexes, idempotent seeders, and query optimizations. |
| **4** | `@qa`, `@reviewer` | `04-qa-engineer/SKILL.md` | Run independent verification per `docs/roles/CODE_REVIEWER.md`, validate AC & Whitelist, re-run builds/tests, record findings in Section 5. **NEVER edit source code.** |
| **5** | `@sec` | `05-security-reviewer/SKILL.md` | Audit AuthN/AuthZ, multi-tenant/project isolation, secrets/PII hygiene, Injection/SSRF/XSS/CSRF defenses, and vulnerable dependencies. |
| **6** | `@doc` | `06-documentation-engineer/SKILL.md` | Update `README.md`, `PROGRESS.md`, API docs, ADRs, and `03_Output/` deliverables (**100% truthful to actual codebase**). |
| **7** | `@fe`, `@ui` | `07-frontend-ui-ux/SKILL.md` | Design and implement UI/UX, responsive layouts, accessibility, CSRF/XSS safety, and E2E UI tests. |
| **8** | `@devops`, `@deploy`, `@ops` | `08-devops-deployment/SKILL.md` | Manage Git/PRs, secret scanning, Docker/K8s packaging, CI/CD pipelines, and ops runbooks (`docs/runbooks/`). |

---

## 2. Execution Flow & Risk-Based Lane Gate

```text
Step 1: 01_Input/          (Original user docs — READ-ONLY, enforced by Policy + Hook + Preflight + CI)
           ▼
Step 2: 02_Process/        (@arch authors Wave plan: plans/PLAN-*.md + ADRs if needed)
           ▼  Split tasks Just-in-Time (one task at a time)
Step 3: docs/handoffs/     (Per-task lifecycle enforced by scripts/validate-handoff.ps1)
           ▼  After tasks/Wave are APPROVED
Step 4: 03_Output/         (@doc / @pm publishes human-facing deliverables: guides/, reports/)
```

### Risk-Based Lane Classification (Do NOT decide by file count alone)

| Risk Profile / Condition | Required Lane | Template |
| :--- | :--- | :--- |
| Low-risk, isolated change (e.g., CSS/copy fix, small non-security bug, ≤ 3 files) | **Fast Lane** | `MINI-TASK-TEMPLATE.md` |
| New feature, multi-module change, or public API contract change | **Standard Lane** | `TASK-TEMPLATE.md` |
| **ANY** DB migration/entity schema, AuthN/AuthZ, Security, Secrets, or Prod CI/CD change *(even 1 file)* | **Standard Lane (Mandatory)** | `TASK-TEMPLATE.md` |
| Unclear scope or unknown blast radius | **Standard Lane** (or clarify with `@arch` first) | `TASK-TEMPLATE.md` |

> Fast Lane skips `01_Input/` and `02_Process/` planning overhead, **NEVER** quality gates (Whitelist, AC, Preflight, and independent Review still apply).

---

## 3. Enforced State Machine & 3-Round Circuit Breaker

```text
PENDING ──► IN_PROGRESS ──► READY_FOR_REVIEW ──► REVIEW_PASSED ──► APPROVED
                                  ▲      │
                                  │      ▼ (Blocker / Major, rounds 1..2)
                             CHANGES_REQUESTED
                                         │ (Round 3 still fails)
                                         ▼
                                  BLOCKED_RESCOPE ──► Stop; return to @arch to re-scope/split task
```

### Mandatory Transition Guards (Enforced by `scripts/validate-handoff.ps1`)
- **`IN_PROGRESS → READY_FOR_REVIEW`**: `verification.preflight == PASSED`, structured evidence recorded in Section 4, and `git diff` stays strictly within `whitelist`.
- **`READY_FOR_REVIEW → REVIEW_PASSED`**: Independent `@reviewer` records `review_verdict: REVIEW_PASSED` with 0 Blocker & 0 Major and all ACs checked `[x]`.
- **`REVIEW_PASSED → APPROVED`**: Only `@pm` / `@arch` may sign `APPROVED` after `review_verdict == REVIEW_PASSED` and `verification.preflight == PASSED`.
- **`CHANGES_REQUESTED → BLOCKED_RESCOPE`**: Mandatory when `review_round >= 3` and task is still not `REVIEW_PASSED`.

---

## 4. Development Harness vs. Runtime Harness Boundary

This repository defines the **Development Harness** (for coding agents modifying code, running builds/tests, and opening PRs).
- **Development Harness** permissions: repository files (within Whitelist), local build/test tools, Git branches.
- **Runtime Harness** *(for production/application AI agents serving end users)*: scoped business APIs, RAG, and ACL-controlled MCP tools.
- **Hard Boundary**: Runtime application agents MUST NEVER inherit Development Harness shell access, repository write permissions, or unguarded host filesystem access.

---

## 5. Hard Constraints & Ownership

1. **Session Start**: Read `PROGRESS.md` and run `scripts/handoff-status.ps1`.
2. **Data Ownership (Anti-Drift)**:
   - `docs/handoffs/<module>/TASK-*.md` (YAML frontmatter) is the **only** authoritative source of task status.
   - `PROGRESS.md` is a 1-page session summary synced from Handoffs & Git.
   - `03_Output/reports/` summarizes completed Waves; it never overrides task status.
3. **`01_Input/` is Read-Only** (3-layer defense: Policy + PreToolUse Hook + Preflight/CI git-diff gate).
4. **100% Codebase Truth** (`.agent/rules/05-documentation-code-truth-rules.md`): Never document unimplemented features as live.
5. **Lessons Learned**: Read `.agent/rules/06-lessons-learned.md` before coding.
6. **Language Policy**: Keep source code, DB schemas, git commits, and agent system files in **English**. Communicate with the user in the user's preferred language (default: **Vietnamese** with standard English technical terms, or **English** when prompted in English).

---

## 6. External Skills & MCP Tool Policy

- **External / Temporary Skills**: Do NOT commit personal or temporary skills to the repo. Pass `-ExtraSkillDirs` to `scripts/sync-adapters.ps1` or configure `.agent/local.config.json` (gitignored; see `.agent/local.config.example.json`). Core skills in `.agent/skills/` take precedence on name collisions.
- **MCP Tool Sources (3-Tier Precedence)**:
  1. **IDE / Plugin Built-in MCP** *(Antigravity Plugins Manager, Cursor Global MCP, VS Code User Settings, Claude Global)*: Use directly without duplicating config in the repo.
  2. **External / Local MCP** *(personal machine / external folder)*: Keep outside Git (e.g., `.agent/mcp.local.json`).
  3. **Project Shared MCP** *(optional)*: Reference secrets strictly via `${ENV_VAR}` — NEVER hardcode credentials.
- **Universal MCP Guardrails**: `@reviewer` (`@qa` / `@sec`) MUST invoke MCP tools in **read-only** mode only; NO MCP tool may modify `01_Input/` or exfiltrate secrets/PII.

---

## 7. Standard Verification Commands (PowerShell 5.1 & pwsh 7+ Compatible)

```powershell
# Check all Handoff statuses, AC progress, and circuit-breaker alerts
powershell -ExecutionPolicy Bypass -File scripts\handoff-status.ps1

# Validate Handoff YAML schema, state transitions, and git diff against Whitelist
powershell -ExecutionPolicy Bypass -File scripts\validate-handoff.ps1
powershell -ExecutionPolicy Bypass -File scripts\validate-handoff.ps1 -CheckGitDiff

# Run local preflight (01_Input guard + Git status + Build + Test + CleanExit)
powershell -ExecutionPolicy Bypass -File scripts\preflight.ps1 -Test -CleanExit

# Validate & sync .agent/skills/ to IDE adapters (use -Check in CI to detect drift)
powershell -ExecutionPolicy Bypass -File scripts\sync-adapters.ps1
powershell -ExecutionPolicy Bypass -File scripts\sync-adapters.ps1 -Check
```
