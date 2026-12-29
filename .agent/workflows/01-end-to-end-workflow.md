# Workflow 01 — End-to-End Execution Flow (Cowork + Handoff + Circuit Breaker)

```mermaid
flowchart TD
    Q["0. Request Intake\nClarify with the user → summary → user says yes\nNo file changes before that"] --> I
    I["1. 01_Input/ (Read-Only for agents)\nOriginal User Docs"] --> P["2. 02_Process/plans/\n@arch creates PLAN-wave & ADRs"]
    P --> H["3. docs/handoffs/TASK-xxx.md\n@arch creates Handoff (PENDING)\nSections 1-3: Spec + Whitelist + AC"]
    H --> C["4. Implementation (IN_PROGRESS)\n@be / @db / @fe\nCode + README (if whitelisted) + Preflight + Full Tests → Section 4"]
    C --> R{"5. Independent Review (READY_FOR_REVIEW)\n@qa + @sec (read-only)\nPer docs/roles/CODE_REVIEWER.md"}
    R -- "0 Blocker, 0 Major, no grade below B" --> PASS["REVIEW_PASSED"]
    R -- "Blocker/Major (Rounds 1..2)" --> FIX["CHANGES_REQUESTED"]
    FIX --> C
    R -- "Round 3 still fails" --> BLOCK["BLOCKED_RESCOPE\nStop → reconsider requirement & approach with the user"]
    BLOCK -- "New approach: old task FAILED,\nnew handoff, rounds from 0" --> Q
    BLOCK -- "Dropped" --> CANCEL["CANCELLED"]
    PASS --> DOC["6. @doc updates PROGRESS.md\n@arch signs APPROVED (Section 6)\n@ops runs Preflight -CleanExit & opens PR"]
    DOC --> OUT["7. 03_Output/\nPublish human-facing deliverables (guides/, reports/)"]
```

> For small tasks (≤ 3 files, no DB/Auth changes), use the **Fast Lane**: skip Steps 1–2 (**never Step 0**, see `00-request-intake.md`) and create a compact handoff directly from `docs/handoffs/MINI-TASK-TEMPLATE.md`.
