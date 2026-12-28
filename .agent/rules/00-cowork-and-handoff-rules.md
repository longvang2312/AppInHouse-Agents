# Rule 00 — 3-Zone Cowork & Handoff Rules

1. **`01_Input/` is unrestricted**: users and agents may add, edit, and delete source documents there at any time. Re-read the source file instead of relying on an earlier copy.
2. **`02_Process/` holds only Wave-level plans (`plans/`) and system-wide audits (`audits/`)**: Do NOT store per-task implementation notes here.
3. **`docs/handoffs/` is the Single Source of Truth per Task**: Spec, Whitelist, AC, Implementation Report (Section 4), QA/Security Review (Section 5), and Sign-Off (Section 6) live in one file.
4. **`03_Output/` holds only verified human-facing deliverables**: Publish here only after the task/Wave is `APPROVED`.
5. **3-Round Review Circuit Breaker**: If Round 3 still fails review → set status to `BLOCKED_RESCOPE` and escalate to `@arch` to re-scope or split the task.
