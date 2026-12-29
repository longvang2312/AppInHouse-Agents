# Rule 01 — Architecture & Coding Rules

1. **Strict Whitelist Compliance**: Only create or modify files listed in Section 2 of the active Handoff.
2. **Clean Layer Boundaries**: Maintain clear separation between Presentation (API/UI), Application (Use Cases), Domain (Entities/Rules), and Infrastructure (DB/External APIs).
3. **No Unnecessary Abstractions**: Keep code simple, readable, and consistent with surrounding conventions; avoid unrequested refactors outside task scope.
4. **Fail-Closed & Error Handling**: Fail fast/closed when critical Production configuration or secrets are missing; never swallow exceptions silently; return consistent error contracts (`ProblemDetails` or standard schema).
5. **Zero-Warning Builds**: Always achieve **0 warnings, 0 errors** before handing off for review.
6. **Actionable Error Messages**: The error message of every custom lint rule, test, or check should state 3 things: **what** is wrong (file, value, or rule), **why** it is not allowed, and **how to fix it** (a concrete step or command). Example: `src/api/orders.cs calls the database directly. The API layer must go through a use case (Rule 01.2). Move the query to the Application layer.`
7. **Review Feedback Promotion**: A mistake that reviews found 2 times or more becomes an automated lint rule or test. See Rule 03, item 5.
