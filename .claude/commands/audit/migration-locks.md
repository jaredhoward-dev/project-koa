---
description: Audit production-safety of migration DDL — which statements take blocking locks or rewrite a table and would cause downtime when applied to the populated prod database
---

Audit the migrations for online-DDL safety: classify every DDL statement by the lock it takes and the work it does, and flag the ones that would block writes (or rewrite a table) when applied to the live, populated production database — not the empty local or CI database where everything is instant.

Written for Postgres; the same questions apply to MySQL (`ALGORITHM=INPLACE` / `LOCK=NONE`, gh-ost / pt-osc) with different syntax.

## Goal

Migrations run in dev and CI against databases small enough that a table rewrite or an `ACCESS EXCLUSIVE` lock is invisible. Against prod, the high-volume tables (event / ping streams, notifications, job queues, audit logs, anything append-heavy) are large and continuously read and written by the app, workers and cron jobs. A migration that holds `ACCESS EXCLUSIVE` or rewrites one of them blocks every reader and writer for the duration — that's downtime. This audit reads the migrations as a DBA would before a prod apply, judging **lock impact and online-safety**, nothing else.

Distinct from `/audit/schema-drift` (types vs migrations), `/audit/auth` (policies), and `/audit/db-design` (whether an index / constraint *should* exist). **Don't re-report** those — here the question is narrower: *given this DDL runs, what does it lock, for how long, against a big table?*

<!-- Adapt: name the migrations directory, the apply command (e.g. `supabase db push`, `alembic upgrade head`, a migrate Lambda), and the large / hot tables. -->

## What to check

Read every migration in version order (pending ones first) and classify each DDL statement:

1. **`ADD COLUMN` with a default — constant vs volatile.** Since PG11, a *constant* default is metadata-only (brief lock, no rewrite) — note these as the safe baseline. A *volatile* default (`now()`, `gen_random_uuid()`, a function call, a subquery) on `ALTER TABLE … ADD COLUMN` against a populated table forces a full rewrite under `ACCESS EXCLUSIVE`. (`DEFAULT now()` inside a brand-new `CREATE TABLE` is fine — no rows.)
2. **Add → backfill → `SET NOT NULL`.** `SET NOT NULL` scans the whole table under `ACCESS EXCLUSIVE`, and an unbatched backfill `UPDATE` holds row locks on everything. Recommend the online form: add `CHECK (col IS NOT NULL) NOT VALID`, `VALIDATE CONSTRAINT` (weaker `SHARE UPDATE EXCLUSIVE`), then `SET NOT NULL` (PG12+ trusts the validated constraint and skips the scan).
3. **`ALTER COLUMN … TYPE`.** Rewrites the table and rebuilds every dependent index under `ACCESS EXCLUSIVE` (a few binary-compatible changes excepted, e.g. widening `varchar(n)`). Recommend add-new-column + batched backfill + swap.
4. **`ADD CONSTRAINT` / FK / `CHECK` without `NOT VALID`.** One-step adds scan every row under a strong lock. Use `ADD CONSTRAINT … NOT VALID` (instant) then `VALIDATE CONSTRAINT`. Watch the recurring instance: an enum-style allowlist widened by `DROP CONSTRAINT …; ADD CONSTRAINT … CHECK (kind IN (…))` every time a new value ships, with no `NOT VALID`, on a high-write table. (FKs declared inline in `CREATE TABLE` are fine.)
5. **`CREATE INDEX` vs `CREATE INDEX CONCURRENTLY`.** A plain build blocks writes for its whole duration; `CREATE UNIQUE INDEX` additionally blocks while checking for duplicates. Flag every plain index build on a large table.
6. **`CONCURRENTLY` can't run inside a transaction block.** `CREATE / DROP / REINDEX … CONCURRENTLY` error inside a wrapping transaction — and many migration runners wrap each file (or the whole batch) in one. **Verify how this repo's apply path handles transactions before asserting either way.** Then: a `CONCURRENTLY` statement in an ordinary migration likely needs to be alone in its own non-transactional migration, or applied out-of-band. Work deferred into a scheduled job (e.g. `REFRESH MATERIALIZED VIEW CONCURRENTLY` inside a cron body) runs later, outside the apply transaction — the safe pattern to imitate. And the footgun: a failed concurrent build leaves an `INVALID` index that `IF NOT EXISTS` will then *not* rebuild — it needs a manual `DROP INDEX` and retry.
7. **Long data backfills inside a migration.** An unbounded `UPDATE` / `DELETE` over a big table takes row locks on every touched row, bloats it, and holds them for the statement. Recommend batching (`WHERE id BETWEEN $lo AND $hi`, looped, or a separate backfill job). Backfills on small, bounded tables are no concern — say so rather than flagging.
8. **Function / view rebuilds.** `CREATE OR REPLACE FUNCTION` and view changes are cheap metadata changes — only flag one that forces an `ACCESS EXCLUSIVE` rebuild of a dependent materialized view on a big table. (A replaced function body that silently drops an earlier migration's guard is a correctness concern for review, not a lock concern.)
9. **Several strong locks in one migration.** Taking `ACCESS EXCLUSIVE` on several tables in sequence widens the blocking window and the deadlock surface against live traffic. Suggest splitting, or a maintenance window. A `lock_timeout` (e.g. `SET lock_timeout = '5s'`) at the top of risky migrations makes a blocked apply fail fast instead of queueing every query behind it — flag its absence on migrations that touch hot tables.

## Report

Severity is blast radius against a populated prod table, not correctness:

- **High** — rewrites a table or holds `ACCESS EXCLUSIVE` on a large / hot table for the apply: `ALTER COLUMN … TYPE`, `ADD COLUMN` with a volatile default, a `SET NOT NULL` scan, a one-step constraint / FK add, a plain index build on a big table, an unbatched whole-table `UPDATE` / `DELETE`, or a `CONCURRENTLY` statement that will error inside the wrapped apply transaction.
- **Medium** — a real but brief strong lock, or one on a moderate / bounded table, avoidable with the online form; the failed-concurrent-build `INVALID`-index footgun; no `lock_timeout` on a hot-table migration.
- **Low** — style: a plain index on a table that is and will stay small; a multi-object migration that *could* be split.

For each: the migration `file:line`, the exact statement, the lock and the table, what happens against a populated prod table, and the **safe rewrite** (`NOT VALID` + `VALIDATE`; `CONCURRENTLY` in its own non-transactional migration; a batched backfill loop; add-column-then-swap). Schemas only move forward — fixes are **new** migrations, never edits to applied files; for an already-shipped risky migration the deliverable is the safe *procedure* (maintenance window, manual `CONCURRENTLY` step), not a code edit.

## Useful starting points

- The migrations directory (pending migrations first, then the ones touching hot tables)
- The apply path's docs / config — confirm transaction-wrapping behaviour here before judging `CONCURRENTLY`
- Any scheduled-job migrations (the deferred-concurrent-work baseline)
- Table-size information if available (`pg_total_relation_size`, row-count estimates) — mark claims that depend on prod sizes "confirm against prod stats"

## Delegate to

Use the `data-architecture-auditor` agent (`.claude/agents/audit/`) with this file as the prompt body: `"Audit migration lock impact and online-DDL safety — classify each statement by lock and table-rewrite cost against a populated prod table, and flag anything that would block prod, with the safe rewrite."` Cross-reference `/safe-migration` and the `migration-coordinator` agent for landing the forward fixes.

Read-only on the codebase — the deliverable is the findings report with a safe rewrite per finding.

## Output → `reviews/`

Persist the findings to `reviews/audit-migration-locks.md` (gitignored working notes — see `reviews/README.md`), not only to chat: one finding per entry with a `[ ]` status box, grouped by severity. If the file already exists from a prior run, update it in place — `[x]` resolved (with the fix commit), `[~]` deferred (with the reason) — rather than overwriting. The audit is otherwise read-only on the codebase; writing this one findings file is the allowed exception.
