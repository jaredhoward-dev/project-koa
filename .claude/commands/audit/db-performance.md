---
description: Audit database indexing and query patterns — missing / redundant / unused indexes, composite-column ordering, N+1 query shapes, and queries destined to seq-scan as the data grows (read-only counterpart to /perf-hunt)
---

Audit the schema's indexes and the queries that hit them — application code, server functions, stored procedures / RPCs, and the mobile / client query layer — for optimisation: is every hot path indexed, are there redundant or never-used indexes, are composites column-ordered for the queries that use them, and which query shapes will table-scan as the big tables grow?

## Goal

A **query-performance** audit. It asks what `/audit/db-design` doesn't: given the schema, *do the queries run fast at scale, and is the index set right-sized?* db-design judges whether the schema is well *modelled*; this judges whether it's well *indexed and queried*. One deliberate overlap — "missing index on a hot FK" — so **corroborate, don't duplicate**: reference a db-design finding rather than re-filing it, and spend the budget on what only a query-shape lens catches.

Distinct from `/audit/migration-locks` (whether *adding* an index would block prod) and `/audit/schema-drift` (type sync). `/perf-hunt` is the fix-and-measure loop for what this reports.

<!-- Adapt: name the high-volume tables and the hot read paths (feed, leaderboard, notifications, job queue). -->

## What to check

1. **Hot paths without a covering index.** Trace the high-frequency reads and confirm each has an index whose leading columns match its `WHERE` + `ORDER BY`. Typical hot paths: a feed (owner + visibility, ordered by time desc), leaderboards / rankings, social relations (reactions / comments by parent; follows in **both** directions — a one-direction index leaves the reverse lookup scanning), live / event streams (by session, ordered by time — very high write + tail read), notifications (recipient + unread + time), the job-queue drain (status + scheduled time, polled continuously by workers).
2. **Composite-index column order.** A composite only serves a query using a left prefix of its columns. Flag composites whose order doesn't match their queries (equality columns first, then the range / sort column), and queries filtering on a composite's *second* column without the first.
3. **Redundant indexes.** `(a)` is redundant when `(a, b)` exists. Redundant pairs cost write throughput and bloat for nothing on high-write tables.
4. **Unused / speculative indexes.** Indexes no query targets. Statically, flag those with no matching query; where prod access exists, suggest `pg_stat_user_indexes` (`idx_scan = 0`) as the confirmation step.
5. **N+1 query shapes in application code.** A loop issuing one query per item instead of an `IN (…)` / join — `for (… of …) { await db.query(…) }`, per-row enrichment (fetch items, then each item's owner / counts separately). Feed and group / club surfaces are the usual offenders.
6. **Queries destined to seq-scan at scale.** `ILIKE '%x%'` on an unindexed text column (needs trigram / full-text), `ORDER BY` an unindexed column with `LIMIT` (sorts the whole table first), deep `OFFSET` pagination on a big table (use keyset), JSON-path filters with no expression index. Name the table and the row count at which it stops being free.
7. **Stored-procedure / RPC / trigger cost.** Server-side functions and trigger-maintained caches: their internal queries indexed, and a per-user refresh isn't a whole-table scan.
8. **Materialized views.** Each has a reader at all (an unread matview on a refresh schedule is pure background spend), a sane refresh cadence vs staleness, an indexed base query, and the unique index `REFRESH MATERIALIZED VIEW CONCURRENTLY` requires.

## Report

- **High** — a hot, user-facing path (feed, leaderboard, notifications, job drain) that seq-scans a large table today or will within expected growth; an N+1 on a per-request path; a missing unique index that breaks a concurrent matview refresh.
- **Medium** — a redundant or unused index costing write throughput; a mis-ordered composite; deep-`OFFSET` pagination on a growing table; an unindexed search path that's currently small.
- **Low** — a speculative index that's cheap to keep; a query that's fine and bounded now but worth a note.

For each: the index or query `file:line`, the table and its growth profile, *why* it scans / is redundant / is N+1, and the fix (the exact `CREATE INDEX` with correct column order — `/audit/migration-locks` governs adding it safely; the batched / `IN (…)` rewrite; the index to drop). Where a claim depends on prod row counts or `idx_scan` stats, mark it "confirm against prod stats" rather than asserting.

## Useful starting points

- The performance / index migrations and the stored-function definitions
- Application query call sites (ORM calls, query builders, `.from(...)`) on the hot paths
- The client / mobile query layer and the worker's job-drain query
- The derived-state / cache doc, if the project keeps one
- A prior `/audit/db-design` report — corroborate overlaps

## Delegate to

Use the `data-architecture-auditor` agent (`.claude/agents/audit/`) with this file as the prompt body: `"Audit database indexing and query performance — missing / redundant / unused indexes, composite ordering, N+1 shapes, and seq-scan-at-scale risks across migrations, application queries, stored functions and the job worker. Corroborate, don't duplicate, /audit/db-design."`

Read-only on the codebase — recommendations only.

## Output → `reviews/`

Persist the findings to `reviews/audit-db-performance.md` (gitignored working notes — see `reviews/README.md`), not only to chat: one finding per entry with a `[ ]` status box, grouped by severity. If the file already exists from a prior run, update it in place — `[x]` resolved (with the fix commit), `[~]` deferred (with the reason) — rather than overwriting. The audit is otherwise read-only on the codebase; writing this one findings file is the allowed exception.
