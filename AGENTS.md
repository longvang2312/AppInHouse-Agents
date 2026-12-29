# AGENTS.md — Single Source of Truth for All AI Agents & IDEs (Enforced Harness)

This document governs **all AI agents and IDEs** (Antigravity/Gemini, Claude Code, Cursor, GitHub Copilot, Windsurf, Codex CLI, etc.) operating in this repository. All vendor-specific files (`GEMINI.md`, `CLAUDE.md`, `.cursor/`, `.github/`, `.windsurfrules`) are thin adapters pointing here.

---

## 1. Three-Layer Architecture

1. **Core Contract** (`AGENTS.md`, `.agent/`, `docs/`): Tool-agnostic rules, roles, state machine, templates, and ownership boundaries.
2. **IDE Adapters** (`GEMINI.md`, `CLAUDE.md`, `.claude/`, `.cursor/`, `.github/`, `.windsurfrules`): Tool-specific instruction loaders, skill mirrors, commands, and hooks. See [`docs/compatibility/IDE-ADAPTER-MATRIX.md`](docs/compatibility/IDE-ADAPTER-MATRIX.md) for verified support per IDE.
3. **Enforcement Layer** (`harness.config.json`, `scripts/`, `scripts/hooks/`, `.github/workflows/ci-pr.yml`): Machine-enforced validation, Git diff/whitelist gating, the agent write guard for `01_Input/`, and CI drift detection.

---

## 2. The 8 Agent Roles & Alias Governance (`@alias`)

When invoked with any alias below, adopt that role, read its `SKILL.md` under `.agent/skills/`, and read every file in its **Read First** section before acting. That section is the only reading list of the role; adapters of the AI tools only point to it:

| # | Primary Role | Alias | Core Skill (`.agent/skills/`) | Primary Responsibilities |
| :-: | :--- | :--- | :--- | :--- |
| **1** | **Architect** | `@arch` | `01-orchestrator-architect/SKILL.md` | Analyze `01_Input/`, plan Waves (`02_Process/plans/`), author ADRs (`docs/architecture/`), create Task Handoffs (YAML frontmatter + Whitelist + AC), resolve `BLOCKED_RESCOPE`, and sign off `APPROVED`. |
| **2** | **Backend Implementer** | `@be` | `02-implementation-backend/SKILL.md` | Implement business logic, APIs, SDKs, and fixes strictly within the Whitelist; write Unit/Integration tests; record commit-bound Verification Evidence in Section 4. |
| **3** | **Data Engineer** | `@db` | `03-data-engineer/SKILL.md` | Design database schemas, ORM/Migrations, indexes, idempotent seeders, and query optimizations. |
| **4** | **QA / Independent Reviewer** | `@qa` | `04-qa-engineer/SKILL.md` | Run independent verification per `docs/roles/CODE_REVIEWER.md`, validate AC & Whitelist, re-run builds/tests, record `review_history` & findings in Section 5. **NEVER edit source code.** |
| **5** | **Security Reviewer** | `@sec` | `05-security-reviewer/SKILL.md` | Audit AuthN/AuthZ, multi-tenant/project isolation, secrets/PII hygiene, Injection/SSRF/XSS/CSRF defenses, and vulnerable dependencies. |
| **6** | **Documentation Engineer** | `@doc` | `06-documentation-engineer/SKILL.md` | Update `README.md`, `PROGRESS.md`, API docs, ADRs, and `03_Output/` deliverables (**100% truthful to actual codebase**). |
| **7** | **Frontend / UI-UX** | `@fe` | `07-frontend-ui-ux/SKILL.md` | Design and implement UI/UX, responsive layouts, accessibility, CSRF/XSS safety, and E2E UI tests. |
| **8** | **DevOps / Release** | `@ops` | `08-devops-deployment/SKILL.md` | Manage Git/PRs, secret scanning, Docker/K8s packaging, CI/CD pipelines, and ops runbooks (`docs/runbooks/`). |

### Alias & Separation-of-Duties Rules
- **Alias Rule**: Each role has exactly one alias. When permissions diverge inside a role, separate the authority explicitly:
  - **`@qa` (Maker–Checker)**: A developer/agent who wrote code or tests for a task MUST NOT act as `@qa` to sign `REVIEW_PASSED` on that same task. `@qa` is strictly read-only on source code. `validate-handoff.ps1` enforces `implementer != review_history[].reviewer`, also when the reviewer is written with a pre-standard alias of the same role *(declarative check only — does not cryptographically prove identity)*.
  - **Independent review**: a tool that can start subagents gives the review to a **new** subagent with its own context, acting as `@qa` (and `@sec`) and reading `AGENTS.md`, the `SKILL.md` of each role, and its **Read First** files. A tool without subagents stops at `READY_FOR_REVIEW`; the user then starts a new session or another AI tool. Support per tool: [`IDE-ADAPTER-MATRIX.md`](docs/compatibility/IDE-ADAPTER-MATRIX.md).
  - **`@arch`**: `@arch` owns scope, technical architecture, ADRs, whitelist design, Wave prioritization, AC acceptance, and final `APPROVED` sign-off.
  - **`@ops`**: Local/CI packaging (`@ops`) must not implicitly grant production deployment or infrastructure mutation without explicit human approval.

---

## 3. Rule Loading Tiers (Context Efficiency)

To prevent context bloat as projects grow, `.agent/rules/` are split into 3 tiers:

| Tier | Rules | When to Load |
| :--- | :--- | :--- |
| **Always-On** | `00-cowork-and-handoff-rules.md`, `01-architecture-and-code-rules.md`, `03-qa-and-security-rules.md`, `06-lessons-learned.md`, `07-agent-state-rules.md`, and `.agent/knowledge/` | Every session, every role. |
| **Contextual** | `02-database-rules.md`, `04-frontend-ui-ux-rules.md`, `05-documentation-code-truth-rules.md` | The role's Read First section names it, or the task touches DB, UI, or Docs. |
| **Enforced** | `01_Input/` agent write guard (Claude Code hook), YAML schema, State Machine, Whitelist Diff Gate, Adapter Sync | Always enforced automatically by `scripts/`, hooks, and CI. |

---

## 4. Execution Flow & Risk-Based Lane Gate

> **Step 0 — Clarify and confirm first (mandatory for every request that changes anything):** first classify the message: a question or off-topic message gets a direct answer and no file changes; work on another project or on the whole workspace needs the project named and confirmed; if it is unclear which project is meant, ask. A request such as "I want X" is not permission to edit. Read the repository, ask the user what is still unclear, send a short summary (goal, will do, will not do, done when, assumptions), and **wait for a clear yes** before creating or changing any file, branch, or commit. After the yes, run the flow below to `REVIEW_PASSED` without asking at every step; ask again when the scope changes and before deploy, deletion, and `APPROVED`; push and merge follow `releaseMode` in `harness.config.json` (`ask`, the default: ask every time; `auto`: no extra question once the user approved the task and CI passed). Full procedure: [`.agent/workflows/00-request-intake.md`](.agent/workflows/00-request-intake.md).

```text
Step 0: Chat with user     (Any agent: clarify → summary → user says yes; no file changes before that)
           ▼
Step 1: 01_Input/          (User's own docs — users change them freely; READ-ONLY for agents)
           ▼
Step 2: 02_Process/        (@arch authors Wave plan: plans/PLAN-*.md + ADRs if needed)
           ▼  Split tasks Just-in-Time (one task at a time)
Step 3: docs/handoffs/     (Per-task lifecycle enforced by scripts/validate-handoff.ps1)
           ▼  After tasks/Wave are APPROVED
Step 4: 03_Output/         (@doc / @arch publishes human-facing deliverables: guides/, reports/)
```

### Risk-Based Lane Classification (Do NOT decide by file count alone)

| Risk Profile / Condition | Required Lane | Template |
| :--- | :--- | :--- |
| Low-risk, isolated change (e.g., CSS/copy fix, small non-security bug, ≤ 3 files) | **Fast Lane** | `MINI-TASK-TEMPLATE.md` |
| New feature, multi-module change, or public API contract change | **Standard Lane** | `TASK-TEMPLATE.md` |
| **ANY** DB migration/entity schema, AuthN/AuthZ, Security, Secrets, or Prod CI/CD change *(even 1 file)* | **Standard Lane (Mandatory)** | `TASK-TEMPLATE.md` |
| Unclear scope or unknown blast radius | **Standard Lane** (or clarify with `@arch` first) | `TASK-TEMPLATE.md` |

> Fast Lane skips `01_Input/` and `02_Process/` planning overhead, **NEVER** quality gates (Whitelist, AC, Preflight, commit-bound verification, and independent Review still apply).

---

## 5. Enforced State Machine, History & 3-Round Circuit Breaker

```text
PENDING ──► IN_PROGRESS ──► READY_FOR_REVIEW ──► REVIEW_PASSED ──► APPROVED
                                  ▲      │
                                  │      ▼ (Blocker / Major, rounds 1..2)
                             CHANGES_REQUESTED
                                         │ (Round 3 still fails)
                                         ▼
                                  BLOCKED_RESCOPE ──► Stop; reconsider requirement & approach with the user
                                         │
                                         ├──► FAILED    (replaced by a new handoff, rounds start at 0)
                                         └──► CANCELLED (dropped; possible from any open status)
```

### Mandatory Transition Guards (Enforced by `scripts/validate-handoff.ps1`)
- **Every change (ACID, `.agent/rules/07-agent-state-rules.md`)**: one status change per commit, only along the arrows, committed only when the validator passes. A jump such as `PENDING → APPROVED` is rejected; go back to the last valid status and take each step. `REVIEW_PASSED` and `APPROVED` may go back to `IN_PROGRESS` or `READY_FOR_REVIEW` when the verification became stale and a review round is left.
- **File conflicts**: from `IN_PROGRESS` until `APPROVED` or closed, a task holds the files of its whitelist. A task that started later and changes one of them fails, also when it is already `APPROVED` or in CI, and when the other task is on another branch known to this clone.
- **`PENDING → any other status`**: `requirements_confirmed` holds the date the user confirmed the summary from Step 0 *(self-declared; handoffs already in the base branch without this field are still accepted)*.
- **`IN_PROGRESS → READY_FOR_REVIEW`**: `verification.preflight == PASSED`, `verification.commit` is `HEAD` or an ancestor of `HEAD` with all subsequent changes (committed or uncommitted) restricted strictly to the active handoff file, `PROGRESS.md`, unverified handoffs of other tasks, or files merged unchanged from the base branch (any other edit after preflight invalidates old verification; merge the base branch into the task branch, do not rebase), structured evidence recorded in Section 4, and all diff changes stay strictly within active handoff `whitelist` (for `FAST` lane: max 3 changed files excluding handoff & `PROGRESS.md`, and no high-risk paths).
- **`READY_FOR_REVIEW → REVIEW_PASSED / CHANGES_REQUESTED / BLOCKED_RESCOPE`**: Only `@qa` / `@sec` append a new entry to `review_history` (incrementing `review_round` to match `review_history.Count`, with `reviewer != implementer`) bound to the reviewed `commit`. The last review must include `@sec` when `risk_level` is `HIGH`/`CRITICAL` or the task changed a high-risk path (DB/Auth/Security/CI/harness), written as `reviewer: "@qa + @sec"`.
  - `REVIEW_PASSED` requires `0` blockers, `0` majors, all ACs checked `[x]`, and `review_history[-1].commit == verification.commit`.
- **`REVIEW_PASSED → APPROVED`**: Only `@arch` may sign `APPROVED` after `review_verdict == REVIEW_PASSED`, `verification.preflight == PASSED`, and commit-bound integrity passes. Recorded commits are commit IDs, never branch names or `HEAD~1`. Any file that must change with the task (including `README.md`) is whitelisted and edited **before** `READY_FOR_REVIEW`; afterwards only the files listed for `READY_FOR_REVIEW` and the user's `01_Input/` may change.
- **Merge gate (CI, `-RequireApproved`)**: only `APPROVED` handoffs authorize changes. A PR containing only planning/reporting files (`PROGRESS.md`, `docs/handoffs/`, `docs/architecture/`, `02_Process/`, `03_Output/`) needs no approved handoff; changing a handoff template does.
- **`CHANGES_REQUESTED → BLOCKED_RESCOPE`**: Mandatory when `review_round >= 3` and the latest review is not `REVIEW_PASSED`. There is no 4th round, and the rounds cannot be reset in the same handoff (checked against the base branch and the commits of the task branch).
- **`BLOCKED_RESCOPE → FAILED`**: Needs `closed_reason` and `superseded_by` (the `task_id` of the new handoff, which names this task in `supersedes`). The new handoff needs its own `requirements_confirmed`, and cannot leave `PENDING` before the old task is closed.
- **`any open status → CANCELLED`**: The user drops the task; needs `closed_reason`. No `requirements_confirmed` needed. `FAILED` and `CANCELLED` are final and never authorize changes. Procedure: "After 3 Failed Review Rounds" in [`00-request-intake.md`](.agent/workflows/00-request-intake.md).
- **Whitelist**: every pattern starts with a complete folder or file name; `**`, `*`, `**/*.cs` and `s*/**` are rejected.

---

## 6. Development Harness vs. Runtime Harness Boundary

This repository defines the **Development Harness** (for coding agents modifying code, running builds/tests, and opening PRs).
- **Development Harness** permissions: repository files (within Whitelist), local build/test tools, Git branches.
- **Runtime Harness** *(for production/application AI agents serving end users)*: scoped business APIs, RAG, and ACL-controlled MCP tools.
- **Hard Boundary**: Runtime application agents MUST NEVER inherit Development Harness shell access, repository write permissions, or unguarded host filesystem access.

---

## 7. Hard Constraints & Ownership

1. **Session Start**: Read `PROGRESS.md` and run `scripts/handoff-status.ps1`. For a new request, start with Step 0 in Section 4. While working on the harness template repository itself, create no handoff, plan, ADR, or report files ("The Template Repository Itself" in `00-request-intake.md`).
2. **Data Ownership (Anti-Drift)**:
   - `docs/handoffs/<module>/TASK-*.md` (YAML frontmatter) is the **only** authoritative source of task status.
   - `PROGRESS.md` is a 1-page session summary synced from Handoffs & Git.
   - `03_Output/reports/` summarizes completed Waves; it never overrides task status.
3. **`01_Input/` belongs to the user**: users add, edit, rename, and delete files there freely, at any time, without a handoff. **Agents only read it and MUST NEVER write to it.** The Claude Code hook blocks the usual write and delete commands (listed in `scripts/tests/input-guard-tests.ps1`); a command written in another way may pass, so the rule applies even when the hook is silent; other IDEs rely on this rule, and CI does not check the folder because Git cannot tell a user's change from an agent's.
4. **100% Codebase Truth** (`.agent/rules/05-documentation-code-truth-rules.md`): Never document unimplemented features as live.
5. **Real tools only** (`.agent/rules/07-agent-state-rules.md`): check that a tool exists before using it, install nothing without the user's yes, and report what could not run as `NOT VERIFIED`. Never invent tools, commands, or results.
6. **Language Policy**: Agents write **every file in English**: source code, comments, DB schemas, configuration, documentation, handoffs, plans, `PROGRESS.md`, `03_Output/`, and also commit messages and PR texts. Exceptions: `01_Input/` (the user's own files, any language), text that the application shows to its users (follows the requirement of the project), words quoted from the user or test data that must be in another language, and a file for which the user explicitly asks for another language. A file that already exists in another language keeps that language, also for new text in it, until the user asks to translate it. In chat, communicate with the user in the user's preferred language (default: **Vietnamese** with standard English technical terms, or **English** when prompted in English).

---

## 8. External Skills, Adapter Sync & MCP Tool Policy

- **Committed vs. Local Skill Mirrors**:
  - `.agent/skills/` is the single source of truth.
  - `.github/skills/` is **committed to Git** so GitHub Copilot cloud/CI agents always have skills available without a local sync step; CI enforces zero drift via `scripts/sync-adapters.ps1 -Check -Targets github`.
  - `.agents/skills/`, `.claude/skills/`, and `.cursor/skills/` are **local mirrors** generated by `scripts/init.ps1` or `scripts/sync-adapters.ps1 -Sync`. The script writes a `.gitignore` inside each folder that hides only the generated skills.
  - Skills the project itself keeps in those folders are never changed or removed by the sync, and can be committed. Give them a different name than the harness skills.
- **External / Temporary Skills**: Do NOT commit personal or temporary skills to the repo. Pass `-ExtraSkillDirs` to `scripts/sync-adapters.ps1` or configure `.agent/local.config.json` (gitignored). External skills are synced **only** to local gitignored mirrors (`.agents/`, `.claude/`, `.cursor/`), never to `.github/skills/`. Core skills in `.agent/skills/` take precedence on name collisions.
- **MCP Tool Sources (3-Tier Precedence)**:
  1. **IDE / Plugin Built-in MCP**: Use directly without duplicating config in the repo.
  2. **External / Local MCP**: Keep outside Git (e.g., `.agent/mcp.local.json`).
  3. **Project Shared MCP** *(optional)*: Reference secrets strictly via `${ENV_VAR}` — NEVER hardcode credentials.
- **Universal MCP Guardrails**: `@qa` and `@sec` MUST invoke MCP tools in **read-only** mode only; NO MCP tool may modify `01_Input/` or exfiltrate secrets/PII.

---

## 9. Standard Verification Commands (PowerShell 5.1 & pwsh 7+ Compatible)

```powershell
# Initialize local workspace (sync local IDE adapters + verify adapters + run preflight)
powershell -ExecutionPolicy Bypass -File scripts\init.ps1

# Check all Handoff statuses, AC progress, stale verification & circuit-breaker alerts
powershell -ExecutionPolicy Bypass -File scripts\handoff-status.ps1

# Validate Handoff YAML schema, review_history, commit binding, and full Git diff vs Whitelist
# (diff base: -BaseRef, else the handoff's base_ref with -Path, else mainBranch in harness.config.json)
powershell -ExecutionPolicy Bypass -File scripts\validate-handoff.ps1
powershell -ExecutionPolicy Bypass -File scripts\validate-handoff.ps1 -CheckGitDiff -CheckCommit

# Run local preflight (Git status + Handoff + Build + Test)
powershell -ExecutionPolicy Bypass -File scripts\preflight.ps1 -Test -RequireCleanWorkingTree

# Regression-test the harness itself (run after changing anything in scripts/)
powershell -ExecutionPolicy Bypass -File scripts\tests\run-tests.ps1

# Sync & verify IDE adapters
powershell -ExecutionPolicy Bypass -File scripts\sync-adapters.ps1 -Sync
powershell -ExecutionPolicy Bypass -File scripts\sync-adapters.ps1 -Check
powershell -ExecutionPolicy Bypass -File scripts\verify-adapters.ps1
```
