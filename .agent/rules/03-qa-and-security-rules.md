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
5. **Review Feedback Promotion**: The same kind of mistake found **2 times or more** in reviews (in different rounds or tasks) must not stay a written lesson only: turn it into a lint rule (`lintCommand`) or an automated test.
   - The first time, the implementer records it in `.agent/rules/06-lessons-learned.md`. The second time, the reviewer names the repetition as a finding in Section 5.
   - The implementer writes the lint rule or test, never the reviewer. If the files are outside the whitelist, `@arch` creates a separate task for it.
   - Once the check runs in preflight, replace the entry in Rule 06 with one line that names the check.
   - If it cannot be checked automatically, keep the entry in Rule 06 and write why.
   - Its error message follows "Actionable Error Messages" (Rule 01, item 6).
