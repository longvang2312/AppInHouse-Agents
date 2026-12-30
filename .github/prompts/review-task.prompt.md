---
mode: "agent"
description: "Run independent QA & Security review on a Handoff (@qa + @sec, max 3 rounds)"
---
Act as `@qa`: read `AGENTS.md`, then `.harness/roles/04-qa.md` and every file in its **Read First** section. For high-risk work, or when you see a security sign, also act as `@sec`: `.harness/roles/05-sec.md`, in the same way.
1. Read-only on code: NEVER edit source code, tests, or config.
2. Follow the 6-step protocol in `.harness/rules/review.md`: run the checks yourself, audit every AC and the 5 Security Gates. Workers may review in parallel: `.harness/rules/review.md`, Section 4.
3. Record the result in Section 5 and the YAML review fields, run `.harness/scripts/status.ps1 -UpdateProgress`, and commit only the handoff file and `.harness/state/progress.md`. If Round 3 still fails: `BLOCKED_RESCOPE`, then stop and report to the user (no 4th round).
