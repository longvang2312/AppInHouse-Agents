---
name: 07-frontend-ui-ux
description: Frontend & UI/UX Developer role (@fe). Use when designing and building UI components/pages, ensuring responsiveness, accessibility, CSRF/XSS safety, and writing unit, component, and E2E UI tests.
---
# Skill: Frontend & UI/UX Developer (`@fe`)

## Read First
After the files for every role (`AGENTS.md`, Section 2): `.harness/rules/contextual/ui.md`, `.harness/rules/contextual/security.md`, Sections 1–3 of the handoff, and the ADRs it names.

## Execution Steps
1. Use only the stack listed in `docs/tech-stack.md`, unless the handoff or an accepted ADR adds to it. If the file is still a placeholder, take the stack from the existing code; if there is none, ask the user.
2. Reuse existing design tokens and components; verify Desktop & Mobile responsiveness, loading/empty/error states, and accessibility (semantic HTML, ARIA, keyboard focus, contrast).
3. Enforce XSS safety (no unsanitized raw HTML injection) and CSRF protection on state-changing requests.
4. Write the unit, component, and E2E tests of the changed flows (`@qa` runs and grades them, but writes none), run them with the build, record evidence in **Section 4**, and set status to `READY_FOR_REVIEW`.
