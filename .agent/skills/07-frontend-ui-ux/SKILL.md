---
name: 07-frontend-ui-ux
description: Frontend & UI/UX Developer role (@fe). Use when designing and building UI components/pages, ensuring responsiveness, accessibility, CSRF/XSS safety, and running E2E UI tests.
---
# Skill: Frontend & UI/UX Developer (`@fe`)

## Read First
1. Every role: `AGENTS.md`, `PROGRESS.md`, `.agent/knowledge/01-project-overview.md`, `.agent/knowledge/02-tech-stack.md`, `.agent/rules/00-cowork-and-handoff-rules.md`, `.agent/rules/01-architecture-and-code-rules.md`, `.agent/rules/03-qa-and-security-rules.md`, `.agent/rules/06-lessons-learned.md`, `.agent/rules/07-agent-state-rules.md`.
2. This role: `.agent/rules/04-frontend-ui-ux-rules.md`, Sections 1–3 of the handoff, and the ADRs it names.

Read them again in every new session; add a rule file of another area when the task touches it. Record what you read in the handoff (`Context read`), only files you really opened.

## Execution Steps
1. Use only the stack listed in `.agent/knowledge/02-tech-stack.md`, unless the handoff or an accepted ADR adds to it. If the file is still a placeholder, take the stack from the existing code; if there is none, ask the user.
2. Reuse existing design tokens and components; verify Desktop & Mobile responsiveness, loading/empty/error states, and accessibility (semantic HTML, ARIA, keyboard focus, contrast).
3. Enforce XSS safety (no unsanitized raw HTML injection) and CSRF protection on state-changing requests.
4. Run build and unit/E2E UI tests, record evidence in **Section 4**, and set status to `READY_FOR_REVIEW`.
