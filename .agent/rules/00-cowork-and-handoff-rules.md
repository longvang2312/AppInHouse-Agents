# Rule 00 — 3-Zone Cowork & Handoff Rules

1. **`01_Input/` belongs to the user and is strictly READ-ONLY for agents**: NEVER create, modify, overwrite, or delete files in `01_Input/`. Users may change it at any time, so re-read the source file instead of relying on an earlier copy.
2. **`02_Process/` holds only Wave-level plans (`plans/`), system-wide audits (`audits/`), and the optional feature list (`features.json`)**: Do NOT store per-task implementation notes here.
3. **`docs/handoffs/` is the Single Source of Truth per Task**: Spec, Whitelist, AC, Implementation Report (Section 4), QA/Security Review (Section 5), and Sign-Off (Section 6) live in one file.
4. **`03_Output/` holds only verified human-facing deliverables**: Publish here only after the task/Wave is `APPROVED`.
5. **Clarify and Confirm Before Changing Anything**: Follow `.agent/workflows/00-request-intake.md`. No file, branch, or commit is created or changed for a new request until the user has confirmed the summary; anything outside it needs a new confirmation.
6. **3-Round Review Circuit Breaker**: If Round 3 still fails review → set status to `BLOCKED_RESCOPE` and stop. `@arch` reconsiders the requirement and the approach with the user, then continues in a **new handoff** and closes the old one as `FAILED`, or closes it as `CANCELLED`. Never add a 4th round or reset the count in the same handoff.
7. **Agent State & Tools**: Status changes follow ACID, and only real, approved tools are used. See `.agent/rules/07-agent-state-rules.md`.
8. **Rule Hygiene**: Every new rule in `.agent/rules/` states (1) why it exists, (2) when it applies, and (3) when it can be removed, in a few words each. Keep new rules out of `AGENTS.md`: it stays the routing map that points to them. (Why: agents load these files in every session, so stale rules cost context. Remove when a script checks it.)
