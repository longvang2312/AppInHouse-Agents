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
   - **First time**: the lesson goes to `.agent/rules/06-lessons-learned.md`.
   - **Second time**: the reviewer names the repetition as a finding in Section 5. The implementer, never the reviewer, writes the lint rule or test, and the entry in Rule 06 becomes one line that names the check. If it cannot be checked automatically, the entry stays and says why.
   - **Whitelist**: change Rule 06, the lint configuration, or the tests in the current task only if they are in its whitelist and it is not yet `READY_FOR_REVIEW`. Otherwise note it in the handoff (implementer in Section 4, reviewer in Section 5), and `@arch` creates a separate task for it. The missing check itself is then a Minor finding; the mistake keeps its own severity.
   - Its error message follows "Actionable Error Messages" (Rule 01, item 6).
6. **Runtime Evidence**: When a task touches an API, UI, DB, or background service, mocked unit tests alone are not enough. The implementer (Section 4) and the reviewer, with a run of their own (Section 5), each record real runtime signals (Fast Lane handoff: Sections 3 and 4):
   - **Startup**: the app or service starts; record the command and the ready signal (e.g. health check, listening port).
   - **Main flow**: the changed flow really runs against the running app and its real local or test dependencies; record the request or UI steps and the observed result (status code, screen, stored row, processed job).
   - **Logs**: no unhandled exception or unexpected error during that run; name the log that was checked.
   - **Safety**: use a local or test environment, never production, and keep secrets and PII out of the evidence.
   - **Cannot run**: record `NOT VERIFIED: <what> — <why>`. The implementer tells the user what is missing **before** setting `READY_FOR_REVIEW`, so no review round is wasted. The AC of the affected flow stays unchecked and Runtime & UI/UX Behavior is graded C at best (`docs/roles/CODE_REVIEWER.md`, Section 3), so the task cannot pass review until the flow is verified. Changing the AC with the user's yes (Rule 07, Section 2) helps only if the task then no longer touches that flow: its code leaves the diff too. Agreeing to skip the check is not enough.
