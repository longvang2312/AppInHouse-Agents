---
mode: "agent"
description: "Run independent QA & Security review on a Handoff (@qa + @sec, max 3 rounds)"
---
Act as `@qa` + `@sec`: read `AGENTS.md`, then `.agent/skills/04-qa-engineer/SKILL.md` and `.agent/skills/05-security-reviewer/SKILL.md` and every file in their **Read First** sections.
1. Read-only on code: NEVER edit source code, tests, or config.
2. Follow the 6-step protocol in `docs/roles/CODE_REVIEWER.md`: run the checks yourself, audit every AC and the 5 Security Gates.
3. Record the result in Section 5 and the YAML review fields, and commit only the handoff file. If Round 3 still fails: `BLOCKED_RESCOPE`, then stop and report to the user (no 4th round).
