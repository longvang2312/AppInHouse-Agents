# Rule 01 — Architecture & Coding Rules

1. **Strict Whitelist Compliance**: Only create or modify files listed in Section 2 of the active Handoff.
2. **Clean Layer Boundaries**: Maintain clear separation between Presentation (API/UI), Application (Use Cases), Domain (Entities/Rules), and Infrastructure (DB/External APIs).
3. **No Unnecessary Abstractions**: Keep code simple, readable, and consistent with surrounding conventions; avoid unrequested refactors outside task scope.
4. **Fail-Closed & Error Handling**: Fail fast/closed when critical Production configuration or secrets are missing; never swallow exceptions silently; return consistent error contracts (`ProblemDetails` or standard schema).
5. **Zero-Warning Builds**: Always achieve **0 warnings, 0 errors** before handing off for review.
