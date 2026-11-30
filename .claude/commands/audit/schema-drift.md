---
description: Verify the typed layers above the database match the migrations — generated row types / clients regenerate clean, hand-synced models agree, and CHECK-constraint ↔ client enum/union pairs are in lockstep
---

Audit drift between the migrations and every typed layer built on top of them.

## Goal

A migration that lands without the matching type change is a latent runtime bug: a client writes a value the database rejects (Postgres `23514 check_violation`), reads a column its type doesn't know, or offers a dropdown missing a value the column now admits. CI usually catches part of this; this audit sweeps the whole tree. It's the codebase-wide counterpart to the per-migration `/safe-migration`.

<!-- Adapt: name the generators, their output files, the hand-synced layers, and any CHECK ↔ union guard script. -->

## What to check

1. **Generated types regenerate clean.** Run every generator (e.g. Supabase `gen types`, a Prisma / Drizzle / sqlc generate, an OpenAPI client generator, a custom script emitting Dart / Kotlin / Swift rows) and confirm `git diff --quiet` on their output. Any diff means a migration landed without a regen. If a generator needs a running database, say so and mark it **manual** with the exact command rather than starting a stack.
2. **Generator scope gaps.** Hand-written generators often understand only `CREATE TABLE`, `ADD COLUMN`, `DROP COLUMN`. Look for recent migrations using other forms (`ALTER COLUMN … TYPE`, `RENAME COLUMN`, a column added inside a function or `DO $$ … $$` block, a new enum type) that the generator silently ignores.
3. **Hand-synced layers (no codegen).** Where request / response or model types are kept in sync by hand — backend models / schemas, the frontend API types, mobile models — diff each against the current schema: missing fields, wrong nullability, stale names, money typed as float.
4. **CHECK ↔ client vocabularies.** Every set-shaped `CHECK (col IN (…))` column (and every Postgres enum) against **every** client declaration that enumerates it (TS unions, Dart / Kotlin / Swift enums, dropdown option lists). The strongest form is a guard script with a registry keyed on `<table>.<column>` plus a **coverage test** asserting the registry equals the live set of such columns — so a migration that adds one without registering it fails CI. Flag its absence; if it exists, run it and its tests. Never "fix" a coverage failure by deleting a registry entry for a column that still exists.
5. **Untyped JSON columns.** Keys inside `jsonb` / JSON columns have no type-level protection. Confirm there's a documented key registry (and, ideally, a diff-time check) and that recent writes use registered keys.
6. **Models used to build fresh databases.** If fresh databases (new tenants, test fixtures) are created from ORM models rather than by replaying migrations, a migration-only index, constraint or default never reaches them. Diff models against migrations for exactly that.

## Report

- **High** — generated types out of date (the breakage CI catches); a fresh-database path that silently misses a migration's index or constraint.
- **Medium** — CHECK ↔ client mismatch on a real column; a hand-synced type with a missing or wrong-nullability field; no coverage test on the CHECK registry.
- **Low** — an undocumented JSON key; a generator scope gap with no current victim.

For each: the migration `file:line` that introduced the drift, the stale generated / hand-written `file:line`, and the command or edit that fixes it.

## How to fix (only on request)

Re-run the generators, `git diff --stat` to confirm only generated files changed, and commit them with the migration. The `migration-coordinator` agent automates this for an in-progress migration — recommend `/safe-migration` when the drift comes from a migration not yet on `origin/main`.

## Useful starting points

- The schema / codegen workflow doc and the area `CLAUDE.md` that names the generators
- The CHECK ↔ union guard script and its tests, if present
- `.claude/agents/engineering/migration-coordinator.md` — the diff-time agent

## Delegate to

Use a `general-purpose` agent with this file as the prompt body — the work is running generators and guard scripts and diffing their output.

Read-only on the codebase (regenerating into the working tree to diff is fine; restore with `git checkout HEAD -- <path>` afterwards, never `.bak` copies).

## Output → `reviews/`

Persist the findings to `reviews/audit-schema-drift.md` (gitignored working notes — see `reviews/README.md`), not only to chat: one finding per entry with a `[ ]` status box, grouped by severity. If the file already exists from a prior run, update it in place — `[x]` resolved (with the fix commit), `[~]` deferred (with the reason) — rather than overwriting. The audit is otherwise read-only on the codebase; writing this one findings file is the allowed exception.
