# Rule 02 — Database & Persistence Rules

1. **Safe, Repeatable Migrations**: All schema changes must go through versioned migrations; never manually alter Production schemas.
2. **Idempotent Seeding**: Re-running seeders must never create duplicate records or overwrite existing secrets.
3. **Query Performance**: Use read-only projections (`AsNoTracking` / explicit projections) for read paths; avoid N+1 queries; index foreign keys and hot filter columns.
4. **Data Integrity & Isolation**: Enforce tenant/project isolation keys and query filters on all scoped tables.
5. **UTC Everywhere**: Store and compare all timestamps exclusively in **UTC**.
