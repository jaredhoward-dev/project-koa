---
description: Add or land a database migration with the migration-coordinator agent in the loop. Picks the next slot against origin/main, applies locally, verifies access-control coverage on new tables, surfaces type sync (codegen run or hand edits), proposes tests, flags doc updates.
argument-hint: <migration slug or path>
---

Run the new-migration workflow for `$ARGUMENTS`. Either author + coordinate the migration, or coordinate one the user has already drafted.

## When to use this command

**Right fit:**

- About to add a new file under the migrations directory
- Just finished drafting a migration and want to verify before committing
- Changing a migration that is not yet on `origin/main` and want to re-run the coordination steps

**Wrong fit — refuse:**

- A migration already on `origin/main` — history is never edited; write a new migration
- A one-off data fix with no schema change — that's a script, not a numbered migration

## What this command does

It is **not** the per-change reviewer (`/safe-edit`). It is the per-migration workflow that catches drift the reviewer can't easily see — access-control (e.g. row-level-security) coverage on new tenant tables, drift between the schema and the typed layers above it (generated row types, or hand-synced model / API types when there's no codegen), a model that a fresh database built from models rather than migrations wouldn't match, CHECK-constraint ↔ enum/union lockstep, idempotency markers, and which tests and docs need to grow.

The actual work is done by the `migration-coordinator` agent. This command is the orchestrator: figure out which migration we're talking about, invoke the agent, then prompt the user for the follow-up edits.

## Procedure

### 1. Resolve the migration

If `$ARGUMENTS` is:

- A **path** under the migrations directory → use that file directly.
- A **slug** without a number → find the highest-numbered migration **on `origin/main`** (`git fetch origin && git ls-tree --name-only origin/main <migrations-dir>/ | tail -1`), not in your local tree — local `main` and other open PRs may hold slots that never merge, and two sessions numbering from their own trees collide. Propose the next slot in the existing naming shape (`NNN_<slug>.sql`, `YYYYMMDD_NNN_<slug>.sql`, an Alembic `down_revision` pointing at that head, …). Re-check the slot against a fresh `origin/main` before the PR merges; if a sibling PR took it, renumber. If the file doesn't exist yet, ask the user to draft it first (or draft it from the nearest sibling of the same kind) — do not invent schema on their behalf.
- **Empty** → run `git status` + `ls <migrations-dir>` and identify the new or modified `.sql` file. If there's no candidate, abort with "no migration to coordinate."

### 2. Spawn the migration-coordinator agent

Once you have a concrete file path, invoke the agent with the prompt:

> "Coordinate the migration at `<migrations-dir>/<file>`. Output the format from your spec."

The agent's spec carries the project's apply / regenerate / verify steps, so the prompt doesn't repeat them (repeating them here is how they drift apart).

### 3. Relay the agent's report

The agent's output is the deliverable — relay it verbatim to the user. Do not summarise away the file paths or the proposed field signatures; those are the actionable bits.

### 4. Offer to apply the follow-up edits

After the agent returns, ask the user one focused question:

> "Want me to apply the type-sync edits now? [The agent proposed: ...]"

If yes (or the task already asked for a PR), apply only the proposed changes (no scope creep into adjacent interfaces). If no, end the turn — the user will handle it.

Same offer for the test stubs and doc updates, in that order. Each is opt-in. Model ↔ migration parity fixes, if the agent flags any, come first and are blocking.

### 5. Hand off the commit

When all the follow-up edits the user accepted are applied, hand off:

> "Ready when you are. Suggested commit: `feat(db): <slug>` — want me to stage + commit?"

Commit path-scoped (`git commit -m "…" -- <paths>`) on the PR branch, matching the recent log's style — `feat(db):` for new tables/columns, `fix(db):` for corrective migrations, `chore(db):` for index-only or trigger-only changes. No `Co-Authored-By` or generated-by trailer. Then push the branch and open a PR (its worktree cut from `origin/main`, never local `main`); never push `main`.

## What this command does NOT replace

- `/audit/schema-drift` — codebase-wide sweep that generated / hand-synced types match every migration on the tree. `/safe-migration` is per-migration.
- `/audit/migration-locks` — lock-level review of DDL against live table sizes. Run it for a migration that touches a large or hot table.
- `/audit/auth` (and `repo-security-auditor`) — broad sweeps over every access policy, not just the new table's.
- `/check` — pre-commit gate that runs once you're ready to commit. Use it after `/safe-migration` if you want the doc-hygiene + test-gap pass on the working diff.
- `/safe-edit` — coder ↔ reviewer loop for non-migration changes. The two are complementary; for a migration that also touches routes (e.g. new endpoint backed by the new table), run `/safe-migration` first, then `/safe-edit` on the route work.

## Tone

User-facing text:

- A one-line "Coordinating migration `<file>`…"
- The agent's verbatim report.
- The opt-in follow-up questions, one at a time.
- The commit handoff.

Don't narrate the agent fan-out or repeat the agent's findings in your own words.
