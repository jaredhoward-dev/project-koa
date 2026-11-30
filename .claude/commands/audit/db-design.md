---
description: Audit every persistence layer against professional data-architecture standards — the relational backend (normalisation, integrity, constraints, retention) plus any client-side stores (crash-safe writes, schema versioning, sync convergence, encryption at rest)
argument-hint: "[backend|client|all] (optional scope, default all)"
---

Audit whether the project's data is **professionally designed and follows industry standards** — across every place it's persisted, not just the backend database.

## The layers this covers

Each layer is judged by its own rubric. Client-side stores aren't relational databases, so they're held to offline-first / constrained-device standards instead of normalisation and foreign keys. Drop the layers the project doesn't have.

| Scope arg | Layer | Typical tech | Judged against |
|---|---|---|---|
| `backend` | Relational DB | Postgres / MySQL | normalisation, FK integrity, constraint coverage, enum modelling, naming, JSON-column discipline, retention, migration hygiene |
| `client` | Mobile / desktop / watch local stores | JSON files, SQLite, DataStore, UserDefaults, IndexedDB | on-disk schema versioning, atomic / crash-safe writes, corruption tolerance, sync convergence, server-schema parity, storage ceilings, at-rest encryption |
| `all` (default) | every layer | — | each against its own rubric, one consolidated report |

<!-- Adapt: list the project's actual stores and their files. -->

## Goal

A **design-quality** audit, distinct from the security and invariant sweeps:
- Not "is there an auth hole" — that's `/audit/auth`.
- Not "do the types match the migrations" — that's `/audit/schema-drift`.
- Not "is this query fast" — that's `/audit/db-performance`.
- Not "will this DDL lock prod" — that's `/audit/migration-locks`.

It asks: would a professional data architect sign off on this schema and these stores?

## What to check

### Backend (relational)

- Tables below 3NF without a documented reason; duplicated data that can drift; near-duplicate tables serving the same purpose.
- Queried or constrained keys trapped inside a JSON column instead of being real columns.
- Inconsistent `ON DELETE` behaviour across similar relationships; FKs missing where a relationship clearly exists.
- Missing `CHECK` / `UNIQUE` / `NOT NULL` where the domain requires them (a provider-name column with no constraint; a natural key with no unique index).
- Enum modelling inconsistent (text + `CHECK` in some places, real enums in others, free text elsewhere).
- Missing indexes on hot FKs (corroborate with `/audit/db-performance`).
- Naming drift — timestamps (`created_at` vs `createdAt` vs `inserted`), owner columns (`user_id` vs `owner_id` vs `author_id`), boolean prefixes.
- High-write tables (pings, events, rate-limit counters, webhook logs, notifications) with **no retention plan** — unbounded growth.
- Trigger-maintained caches / derived columns: each has an authoritative recompute path and is documented.
- Money stored as an exact decimal type, never float; timestamps with time zone.

### Client stores

- No version stamp or forward migration in the persisted format — the next app update can't read old data.
- Non-atomic writes (write straight over the file instead of write-temp-then-rename) — a crash or battery death mid-write loses the file. The in-progress / recording-state file is the highest stakes.
- A directory walk that parses every file with no per-file corruption isolation — one bad file breaks the whole list.
- Merge / sync rules (newer-wins, last-writer-wins) applied inconsistently across stores, or with an ambiguous clock source.
- Fields dropped on deserialise (no server-schema parity) — round-tripping through the client loses data.
- Unbounded bookkeeping files (synced-id sets, pending-delete queues) or caches with no ceiling.
- Hot-path writes that rewrite a growing value (full-file rewrite amplification), and checkpoint cadence vs the acceptable data-loss window on a long session.
- Phone ↔ watch / client ↔ server payload shapes that disagree.
- Sensitive data (location, health, tokens) in plaintext at rest beyond the platform sandbox's guarantees; durability behaviour that diverges between sibling stores.

## Report

Group by layer, then severity — **Critical** = guaranteed data loss or corruption under a normal event (a crash, an app update, a concurrent edit); **High** = integrity that depends on application discipline alone, or unbounded growth on a hot table; **Medium** = design inconsistency that will cause bugs; **Low** = naming and documentation. Each finding: `[layer] file:line`, the standard violated, the concrete failure mode, and the fix scope (note when a fix doubles across mirrored apps). Read-only — report only.

## Useful starting points

- The migrations directory and seed data — the relational schema
- Each client store implementation and its tests
- The architecture decisions log and the area `CLAUDE.md` migration-hygiene notes
- Any prior data-model review in `reviews/` — corroborate overlaps, don't duplicate

## Delegate to

Use the `data-architecture-auditor` agent (`.claude/agents/audit/`) with this file as the prompt body, passing the scope as the first sentence: `all` → `"Audit every persistence layer against professional data-architecture standards."`; `backend` → `"Audit the relational schema."`; `client` → `"Audit the client-side local stores."` For `all`, spawn one agent per layer in parallel and consolidate.

Read-only on the codebase.

## Output → `reviews/`

Persist the findings to `reviews/audit-db-design.md` (gitignored working notes — see `reviews/README.md`), not only to chat: one finding per entry with a `[ ]` status box, grouped by severity. If the file already exists from a prior run, update it in place — `[x]` resolved (with the fix commit), `[~]` deferred (with the reason) — rather than overwriting. The audit is otherwise read-only on the codebase; writing this one findings file is the allowed exception.
