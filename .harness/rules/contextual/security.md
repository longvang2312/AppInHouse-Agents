# Security Rules — 5 Gates & Dependencies

For whoever plans, writes, releases, or reviews code. `@qa` and `@sec` check them in every review they take part in.

1. **5 Mandatory Security Gates**:
   - **AuthN**: Endpoints enforce the required authentication scheme.
   - **AuthZ**: Proper role/scope/policy checks; prevent IDOR/BOLA and privilege escalation.
   - **Isolation**: Strict tenant/project isolation on all data access. Where the data has a `TenantId` / `ProjectCode`, every query is scoped by it.
   - **Secrets & PII**: Zero hardcoded secrets; zero secret/PII leakage in logs, errors, or responses.
   - **Injection/SSRF/XSS/CSRF**: Validate inputs, parameterize queries, restrict outbound hosts (SSRF), encode HTML outputs (XSS), enforce CSRF protection on state-changing UI actions.
2. **Dependency Hygiene**: Zero known vulnerable packages allowed in dependency audits.
