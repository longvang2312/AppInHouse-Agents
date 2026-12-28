# Rule 05 — 100% Codebase Truth for Documentation

1. **Zero Fabrication**: NEVER document endpoints, database tables, classes, configuration flags, or file paths in `README.md`, `ADR-*.md`, `PROGRESS.md`, or `03_Output/` unless they genuinely exist in the codebase.
2. **Direct Verification Required**: Inspect the actual source code before writing or updating any documentation.
3. **Label Future Plans Clearly**: Unimplemented designs belong in `02_Process/plans/` and must be explicitly marked as *(Planned / Not Yet Implemented)*.
