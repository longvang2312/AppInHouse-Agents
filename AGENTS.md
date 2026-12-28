# AGENTS.md — Single Source of Truth for All AI Agents & IDEs

This document governs **all AI agents and IDEs** (Antigravity/Gemini, Claude Code, Cursor, GitHub Copilot, Windsurf, Codex CLI, etc.) operating in this repository. All vendor-specific files (`GEMINI.md`, `CLAUDE.md`, `.cursor/rules/`, `.github/copilot-instructions.md`, `.windsurfrules`) are thin adapters pointing here.

---

## 1. The 8 Agent Roles & Prompt Aliases (`@alias`)

When the user invokes any alias below in a prompt, immediately adopt that role and read its corresponding `SKILL.md` under `.agent/skills/`:

| # | Aliases | Core Skill (`.agent/skills/`) | Primary Responsibilities |
| :-: | :--- | :--- | :--- |
| **1** | `@arch`, `@pm` | `01-orchestrator-architect/SKILL.md` | Analyze `01_Input/`, plan Waves (`02_Process/plans/`), author ADRs (`docs/architecture/`), create Task Handoffs (Whitelist + AC), resolve `BLOCKED_RESCOPE`, and sign off `APPROVED`. |
| **2** | `@backend`, `@coder` | `02-implementation-backend/SKILL.md` | Implement business logic, APIs, SDKs, and bug fixes strictly within the Whitelist; write Unit/Integration tests; fill Handoff Section 4. |
| **3** | `@data`, `@db` | `03-data-engineer/SKILL.md` | Design database schemas, ORM/Migrations, indexes, idempotent seeders, and query optimizations. |
| **4** | `@qa`, `@reviewer` | `04-qa-engineer/SKILL.md` | Run independent verification per `docs/roles/CODE_REVIEWER.md`, validate AC & Whitelist, re-run builds/tests, record findings in Handoff Section 5. **NEVER edit source code.** |
| **5** | `@sec` | `05-security-reviewer/SKILL.md` | Audit AuthN/AuthZ, multi-tenant/project isolation, secrets/PII hygiene, Injection/SSRF/XSS/CSRF defenses, and vulnerable dependencies. |
| **6** | `@doc` | `06-documentation-engineer/SKILL.md` | Update `README.md`, `PROGRESS.md`, API docs, ADRs, and `03_Output/` deliverables (**100% truthful to actual codebase**). |
| **7** | `@fe`, `@ui` | `07-frontend-ui-ux/SKILL.md` | Design and implement UI/UX, responsive layouts, accessibility, CSRF/XSS safety, and E2E UI tests. |
| **8** | `@devops`, `@deploy`, `@ops` | `08-devops-deployment/SKILL.md` | Manage Git/PRs, secret scanning, Docker/K8s packaging, CI/CD pipelines, and ops runbooks (`docs/runbooks/`). |

---

## 2. Execution Flow (3-Zone Cowork + Handoff in the Middle)

```text
Step 1: 01_Input/          (Original user docs — READ-ONLY, never modify/delete)
           ▼
Step 2: 02_Process/        (@arch authors Wave plan: plans/PLAN-*.md + ADRs if needed)
           ▼  Split tasks Just-in-Time (one task at a time)
Step 3: docs/handoffs/     (Per-task lifecycle: Spec → Code → QA/Sec Review → APPROVED)
           ▼  After tasks/Wave are APPROVED
Step 4: 03_Output/         (@doc / @pm publishes human-facing deliverables: guides/, reports/)
```

### Two Execution Lanes (Right-Sized Process)
- **Standard Lane** *(Features, Waves, DB Migrations, Security changes, > 3 files)*: Follow Steps 1 → 4 using `docs/handoffs/TASK-TEMPLATE.md`.
- **Fast Lane** *(Small bug fixes, ≤ 3 files, no DB/Auth core changes)*: Skip `01_Input/` and `02_Process/`; create a compact handoff from `docs/handoffs/MINI-TASK-TEMPLATE.md` → `@coder` → `preflight` → `@reviewer` (1 round).

---

## 3. Handoff Lifecycle & 3-Round Circuit Breaker

```text
PENDING ──► IN_PROGRESS ──► READY_FOR_REVIEW ──► REVIEW_PASSED ──► APPROVED
                                  ▲      │
                                  │      ▼ (Blocker / Major, rounds 1..2)
                             CHANGES_REQUESTED
                                         │ (Round 3 still fails)
                                         ▼
                                  BLOCKED_RESCOPE ──► Stop; return to @arch to re-scope/split task
```

- **Non-Negotiable Gates**:
  - Reviewers (`@qa @sec`) are **read-only** on code — they NEVER edit source code, tests, or config.
  - `REVIEW_PASSED` requires **0 🔴 Blocker**, **0 🟡 Major**, 100% AC verified with real evidence, strict Whitelist compliance, clean build, and 100% passing tests.
  - **Max 3 review rounds**: If Round 3 still has any Blocker or Major, transition to `BLOCKED_RESCOPE` and return to `@arch` to revise the spec or split the task.

---

## 4. Hard Constraints for All Agents

1. **Session Start**: Read `PROGRESS.md` and run `scripts/handoff-status.ps1` before planning or coding.
2. **`01_Input/` is Read-Only**: NEVER create, modify, overwrite, or delete files in `01_Input/`.
3. **100% Codebase Truth** (`.agent/rules/05-documentation-code-truth-rules.md`): NEVER document endpoints, tables, classes, env vars, or file paths that do not exist in the codebase.
4. **Lessons Learned**: Read `.agent/rules/06-lessons-learned.md` before coding and append real pitfalls encountered.
5. **Language Policy**: Keep source code, DB schemas, git commits, and agent system files in **English**. Communicate with the user in the user's preferred language (default: **Vietnamese** with standard English technical terms, or **English** when prompted in English).

---

## 5. Standard Verification Commands

> Configure project-specific build/test commands in `scripts/preflight.ps1` when initializing a new project.

```powershell
# Check all Handoff statuses, AC progress, and review-round circuit-breaker alerts
powershell -ExecutionPolicy Bypass -File scripts\handoff-status.ps1

# Run local preflight (Git status + clean build + tests + CleanExit)
powershell -ExecutionPolicy Bypass -File scripts\preflight.ps1
powershell -ExecutionPolicy Bypass -File scripts\preflight.ps1 -Test -CleanExit

# One-way sync .agent/skills/ (and optional external skill folders) to IDE auto-discovery folders
powershell -ExecutionPolicy Bypass -File scripts\sync-adapters.ps1
powershell -ExecutionPolicy Bypass -File scripts\sync-adapters.ps1 -ExtraSkillDirs "D:\Shared-Skills"
```

---

## 6. External Skills & MCP Tool Policy

- **External / Temporary Skills**: Do NOT copy personal or temporary skills into the Git repo. Pass `-ExtraSkillDirs` to `scripts/sync-adapters.ps1` or configure paths in `.agent/local.config.json` (gitignored; copy from `.agent/local.config.example.json`). Core skills in `.agent/skills/` always take precedence on name collisions.
- **MCP Tool Sources (3-Tier Precedence)**:
  1. **IDE / Plugin Built-in MCP** *(Antigravity Plugins Manager, Cursor Global MCP, VS Code User Settings, Claude Global)*: Use directly without duplicating config in the repo.
  2. **External / Local MCP** *(personal machine or temporary folder)*: Keep outside Git (e.g., `.agent/mcp.local.json`).
  3. **Project Shared MCP** *(optional)*: Must reference secrets strictly via environment variables (`${ENV_VAR}`) — NEVER hardcode credentials.
- **Universal MCP Guardrails**: Regardless of MCP source, `@reviewer` (`@qa` / `@sec`) MUST only invoke MCP tools in **read-only** mode, and NO MCP tool may modify `01_Input/` or exfiltrate secrets/PII.
