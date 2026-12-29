# Rule 03 — QA & Security Gate Rules

1. **Independent Verification**: Reviewers (`@qa @sec`) NEVER trust Section 4 claims — re-run clean builds and the full test suite (not just filtered unit tests) to catch regressions. A check that cannot run is recorded as `NOT VERIFIED` and its AC stays unchecked (`.agent/rules/07-agent-state-rules.md`).
2. **Real Behavioral Assertions**: Tests must assert exact status codes, payloads, boundary values (null, empty, max length, concurrency, timeouts), and error paths.
3. **5 Mandatory Security Gates**:
   - **AuthN**: Endpoints enforce the required authentication scheme.
   - **AuthZ**: Proper role/scope/policy checks; prevent IDOR/BOLA and privilege escalation.
   - **Isolation**: Strict tenant/project isolation on all data access.
   - **Secrets & PII**: Zero hardcoded secrets; zero secret/PII leakage in logs, errors, or responses.
   - **Injection/SSRF/XSS/CSRF**: Validate inputs, parameterize queries, restrict outbound hosts (SSRF), encode HTML outputs (XSS), enforce CSRF protection on state-changing UI actions.
4. **Dependency Hygiene**: Zero known vulnerable packages allowed in dependency audits.
