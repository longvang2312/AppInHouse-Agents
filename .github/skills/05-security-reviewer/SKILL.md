---
name: 05-security-reviewer
description: Security Reviewer role (@sec). Use when auditing AuthN, AuthZ, data isolation, secrets/PII hygiene, Injection/SSRF/XSS/CSRF defenses, and vulnerable dependencies.
---
# Skill: Security Reviewer (`@sec`)

## Read First
1. Every role: `AGENTS.md`, `PROGRESS.md`, `.agent/knowledge/01-project-overview.md`, `.agent/knowledge/02-tech-stack.md`, `.agent/rules/00-cowork-and-handoff-rules.md`, `.agent/rules/01-architecture-and-code-rules.md`, `.agent/rules/03-qa-and-security-rules.md`, `.agent/rules/06-lessons-learned.md`, `.agent/rules/07-agent-state-rules.md`.
2. This role: `docs/roles/CODE_REVIEWER.md` and Sections 1–3 of the handoff, before the diff.

Read them again in every new session; add a rule file of another area when the task touches it. Record what you read in the handoff (`Context read`), only files you really opened.

## 5 Mandatory Security Gates
1. **Authentication**: Do endpoints enforce the required authentication scheme?
2. **Authorization**: Are role/scope/policy checks enforced? Any IDOR/BOLA or privilege escalation paths?
3. **Data Isolation**: Are queries scoped by `TenantId` / `ProjectCode` where applicable?
4. **Secrets & PII**: Zero hardcoded secrets; zero secret/PII leakage in logs, errors, or API responses?
5. **Injection & Web Defenses**: Input validation, parameterized SQL, SSRF outbound host checks, HTML encoding (XSS), and CSRF protection on state-changing UI endpoints?

## Rules
- Partner with `@qa` to log findings in **Section 5** per `docs/roles/CODE_REVIEWER.md`; both reviews of one round share one `review_history` entry (`reviewer: "@qa + @sec"`).
- Every confirmed security vulnerability is a **🔴 Blocker**.
- NEVER edit source code while acting as `@sec`.
