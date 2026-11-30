---
description: Hunt for real performance problems — N+1 queries, missing/unused indexes, O(n²) loops, per-event recompute storms, oversized payloads, render thrash — measure each before and after, fix the root cause, and guard with a test where it fits. Commits scoped; lands through a PR, never pushes `main`.
argument-hint: "[optional scope — a route, query, layer, or page, e.g. a list endpoint, a hot ingestion path, a data-heavy page; omit to profile the hot paths]"
---

Find performance problems that **actually bite at realistic scale** and fix them at the root. The discipline that separates this from premature optimization: **measure before you touch anything, and measure again after** — a fix with no before/after number is a guess, not a perf fix. This is the actionable, fix-and-land counterpart to the read-only `/audit/db-performance`.

`$ARGUMENTS` is an optional scope (a route, query, layer, or page). If empty, profile the hot paths (step 1).

## Operating rules (non-negotiable — root `CLAUDE.md` guard rails)

- **Measure first, measure after.** Quantify the cost before changing anything (`EXPLAIN (ANALYZE, BUFFERS)` for SQL, row-count-scaled timing for loops, payload bytes, a browser trace / `performance` marks for the frontend) and report the before→after delta. No measurement, no claim.
- **Correctness is not negotiable for speed.** A faster path must return identical results and preserve every invariant — especially any access-control or tenancy scoping. Never drop a scoped query for a bare unscoped one to save a hop, never widen a query past its authorization boundary, never cache across tenants/users. (Rails 5, 11.)
- **Fix the root cause, not the symptom.** Add the missing index / batch the N+1 / hoist the invariant work out of the loop — don't paper over a slow path with a cache that then needs invalidation, unless caching genuinely is the right answer (and then invalidation is part of the fix).
- **Prove the scale matters.** A microsecond on a 10-row dev table is noise. Reason about (or seed) realistic row counts; state the n at which the problem bites. Skip changes that only help at sizes the product never reaches.
- **Docs-as-code; commit scoped, on a PR branch.** A new index ships in a migration (`/safe-migration` discipline — `IF NOT EXISTS`, access-control unaffected, type-sync as applicable; `/audit/migration-locks` if the table is large or hot); doc any changed perf-relevant convention. Fix and any test as separate path-scoped commits, in a worktree cut from `origin/main`; push the branch and open a PR, never push `main`. (Rails 12; git workflow.)

**Wrong fit:** *wrong output* (not just slow) → `/bug-hunt` — this loop assumes behaviour is already correct. A DB indexing question you only want *reported* → `/audit/db-performance`. A new capability → `/improve-round`; a perf fix changes *how fast*, not *what it does*.

## What counts as a perf defect (the triage bar)

A finding is worth fixing when **both** hold:
1. There's a **plausible real-world input** at which it bites — a long session, a big history, a hot per-event path, a populated prod table. "Could be slow with a billion rows" is not a finding; "rebuilds the whole list on every incoming event" is.
2. The fix is **net-positive**, not a micro-optimisation that trades clarity for nanoseconds. Readability is a feature; don't inline a helper or hand-unroll a loop for an unmeasurable win.

Rank survivors by **impact = how often the path runs × how much it costs × how it grows with data.** Frequency matters: a per-navigation cost rarely justifies a fix; a per-event / per-tick / per-keystroke one almost always does. Premature optimisation is itself the anti-pattern — if you can't name the input that makes it hurt, leave it with a note.

## Known perf contracts (read before hunting)

Many codebases already pin past perf wins as source-level guards or tests (an architecture-guard test asserting "no full re-render in the per-event handler", "heavy parsing runs off the UI thread", "the store keeps its windowed read"; trigger-maintained caches with a rebuild path). Read them — and the `reason:` they carry — before hunting, so you recognise an intentional optimisation vs a regression. A fix is held to the same bar: faster **and** guarded.

<!-- Adapt: list this project's perf contracts and their guard tests here. -->

## Where the cost usually lives

- **N+1 in route handlers.** A list endpoint that loops and fires a per-row query (or a per-row subquery that re-scans). Look for correlated subqueries in `SELECT` lists and `for (const row …) await query(…)`.
- **Per-event recompute storms.** A live/streaming path that recomputes aggregate stats on every single event with `SELECT COUNT(*)` over all sibling rows — O(n²) over the parent's children. Quantify at a realistic child count before deciding it's worth batching/deferring.
- **Missing, redundant, or unused indexes.** A `WHERE`/`JOIN`/`ORDER BY` column with no supporting index (seq scan at scale); a composite index with the wrong column order; duplicate indexes; indexes nothing queries. (A DB-performance audit, if the project has one, enumerates the catalog — reuse its findings.)
- **Oversized payloads.** An endpoint returning unbounded rows or fat columns (large JSON blobs, log/history arrays, binary attachments) the caller doesn't need; a list that ships detail-level data. Cap, paginate, or project.
- **Frontend render thrash.** A derived value / effect recomputing a big sort/filter on every keystroke; an un-keyed list re-rendering a long collection; client-side filtering of a server-paginated set that silently hides rows (a correctness *and* perf smell).
- **Repeated invariant work in a loop** — recompiling a regex, re-parsing, re-fetching config per iteration instead of once.
- **Growth with data.** Full-history reads where a window would do, unbounded in-memory accumulation over a long session / large list, a list re-sorted on every change.
- **Redundancy.** Duplicate fetches of the same resource, requests not de-duped or throttled, work repeated per event that could be cached (with its invalidation).

## Procedure

1. **Pick + measure the target.** If `$ARGUMENTS` is given, profile it. For a wide surface, fan out read-only `general-purpose` hunters in one message (client render churn / data shape — N+1, over-fetch, client-side filter that should be a `WHERE` / growth with data / redundancy), each on a tight file list, each reporting `file:line` + **the input that makes it hurt** + the cost and how it scales + confidence. Give each its own `<scratchpad>/<lane-slug>/` for temp files (the scratchpad is shared by every lane, even worktree-isolated ones) and have it restore mutated files with `git checkout HEAD -- <path>`, never `.bak` copies. If empty, rank the hot paths (ingest/write path, the busiest list endpoints, detail views, dashboard/aggregate stats, any live/streaming path) by call frequency × data volume. For the top pick, capture a **baseline number** the way that path is actually exercised: `EXPLAIN (ANALYZE, BUFFERS)` against a realistically-sized table (seed enough rows that the planner doesn't pick a seq scan just because the table is tiny), a timed loop at scale, payload byte size, or a frontend trace. Report it.
2. **Find the root cause.** Map the query plan / the loop's complexity / the payload shape. Confirm it's the actual bottleneck, not an assumption — the slow line is rarely the one you'd guess.
3. **Escalate the risky ones.** A fix that touches a query feeding an access-control policy, a schema/index migration, a security boundary, or a state machine goes through `/safe-migration` (DDL) or `/safe-edit`, not a rapid commit — an index that changes a plan on the populated prod table, or a cache that drifts from its source, is exactly where a careless perf fix becomes a correctness bug.
4. **Fix at the root.** Add the index (in a migration), batch the N+1 into a single set-based query, hoist invariant work, project/paginate the payload, memoize the frontend derivation. Keep the result byte-for-byte identical (diff before/after output on the same input).
5. **Re-measure.** Same workload, same method. Report before→after (plan node, ms, bytes, rows scanned). If the delta is noise at realistic scale, **revert** — a non-improving change is not a fix.
6. **Guard it** where a test fits: a smoke test asserting the result is unchanged and (where meaningful) that the query issues one round-trip not N; a migration's index is covered by the schema. Prefer a **source-level guard** in the project's existing style (an architecture-guard test) — that's how perf wins survive refactors. Otherwise assert the bounded shape at **two input sizes** (the one that hurt, plus a larger one proving the bound holds). Don't write a flaky wall-clock assertion — assert the structural win (one query, bounded rows, O(limit) not O(history)), not a raw millisecond threshold. Every hot spot fixed in the round gets its guard, including ones found incidentally; a verified-but-deferred one goes to a tracked follow-up.
7. **Verify + review.** Type gate; new/nearby tests pass (report counts; targeted only — the full suite is CI's job). Index migrations: apply locally and confirm via `/safe-migration` discipline. For anything touching access-control/tenancy or a gate signal, run the `code-reviewer` agent.
8. **Commit** scoped (migration, fix, test as separate commits as applicable); push the branch and open a PR, **never push `main`**.

## Report

```
## /perf-hunt — <scope>

**Target + baseline:** <path> — <how measured> → <before number (plan/ms/bytes/rows)>

**Problem:** <root cause: N+1 / seq scan / O(n²) / fat payload / render thrash> — bites at n ≈ <scale>

**Fix:** <index / batched query / hoist / paginate / memoize> — result identical (verified)

**After:** <same measurement → after number> | **delta:** <e.g. 1200ms → 40ms, seq scan → index scan, 30 queries → 1>

**Guard:** <test/migration that locks it — or "structural; covered by <x>">

**Verification:** <type gate; tests N/N; migration applied>

**Commits:** <hash + subject>

**Dismissed as premature:** <findings + the reason (no input makes it hurt / negligible at realistic scale)>

**Deferred / recommended:** <bigger wins out of scope, with the approach named — or "nothing outstanding">

**PR:** <url>
```

## Tone

Numbers or it didn't happen. Lead with before→after, and say whether you measured the win or estimated it. If the suspected hot path turned out fine at realistic scale, say so and move on — don't ship an optimization that doesn't move a measured number.
