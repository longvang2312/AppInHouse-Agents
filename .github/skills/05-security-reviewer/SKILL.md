---
name: 05-security-reviewer
description: Security Reviewer role (@sec). Use when auditing AuthN, AuthZ, data isolation, secrets/PII hygiene, Injection/SSRF/XSS/CSRF defenses, and vulnerable dependencies.
---
# Skill: Security Reviewer (`@sec`)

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
