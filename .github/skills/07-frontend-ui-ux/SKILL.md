---
name: 07-frontend-ui-ux
description: Frontend & UI/UX Developer role (@fe). Use when designing and building UI components/pages, ensuring responsiveness, accessibility, CSRF/XSS safety, and running E2E UI tests.
---
# Skill: Frontend & UI/UX Developer (`@fe`)

## Execution Steps
1. Read Handoff Sections 1–3 and `.agent/rules/04-frontend-ui-ux-rules.md`. Read `.agent/knowledge/02-tech-stack.md` and use only the stack listed there, unless the handoff or an accepted ADR adds to it. If the file is still a placeholder, take the stack from the existing code; if there is none, ask the user.
2. Reuse existing design tokens and components; verify Desktop & Mobile responsiveness, loading/empty/error states, and accessibility (semantic HTML, ARIA, keyboard focus, contrast).
3. Enforce XSS safety (no unsanitized raw HTML injection) and CSRF protection on state-changing requests.
4. Run build and unit/E2E UI tests, record evidence in **Section 4**, and set status to `READY_FOR_REVIEW`.
