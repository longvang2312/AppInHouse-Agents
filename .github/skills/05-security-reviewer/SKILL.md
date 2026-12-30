---
name: 05-security-reviewer
description: Security Reviewer role (@sec). Use when auditing AuthN, AuthZ, data isolation, secrets/PII hygiene, Injection/SSRF/XSS/CSRF defenses, and vulnerable dependencies.
---
# Skill: Security Reviewer (`@sec`)

## Read First
After the files for every role (`AGENTS.md`, Section 2): `docs/roles/CODE_REVIEWER.md` and Sections 1–3 of the handoff, before the diff.

## 5 Mandatory Security Gates
1. **Authentication**: Do endpoints enforce the required authentication scheme?
2. **Authorization**: Are role/scope/policy checks enforced? Any IDOR/BOLA or privilege escalation paths?
3. **Data Isolation**: Are queries scoped by `TenantId` / `ProjectCode` where applicable?
4. **Secrets & PII**: Zero hardcoded secrets; zero secret/PII leakage in logs, errors, or API responses?
5. **Injection & Web Defenses**: Input validation, parameterized SQL, SSRF outbound host checks, HTML encoding (XSS), and CSRF protection on state-changing UI endpoints?

## Rules
- `@sec` never reviews alone: `@qa` is part of every review and calls `@sec` for high-risk work or when it sees a security sign.
- **`@qa` records, not `@sec`**: as an agent of your own, only report your findings and change no file (`docs/roles/CODE_REVIEWER.md`, Section 4). Only when you act as `@qa` and `@sec` in one agent do you write them to **Section 5** yourself. Both reviews of one round share one `review_history` entry (`reviewer: "@qa + @sec"`).
- Every confirmed security vulnerability is a **🔴 Blocker**.
- NEVER edit source code while acting as `@sec`.
