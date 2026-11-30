---
description: Run every source-level architecture-guard test suite, summarise failures with the reason each guard exists, and flag invariants that have no guard yet
---

Run every architecture-guard suite in the repo and summarise the results.

## What this is

Projects codify non-obvious invariants as **architecture-guard tests** — fast, source-level (regex / contains / AST) assertions that catch regressions a linter wouldn't: "heavy parsing runs off the UI thread", "the per-event handler never triggers a full re-render", "every public route is on the allowlist", "no raw HTML sink outside the sanitiser", "every workflow action is SHA-pinned", "the store keeps its windowed read". They are how hard-won fixes survive refactors, and several commands (`/perf-hunt`, `/a11y-hunt`, `/bug-hunt`) pin their fixes as new guards.

When one fails, **read its `reason:` (or the comment above it) before touching anything** — the failure means a recent change reversed an invariant the codebase deliberately codified.

<!-- Adapt: list where this project's guard suites live and the command for each. -->

## Where they usually live

- Files named `*architecture_guards*`, `*_guards.test.*`, `*.guard.test.*`, or a `guards/` test directory — grep for them rather than assuming.
- CI-guard scripts (`scripts/ci-guards/`, `scripts/check_*`) that assert repo-wide properties.
- The testing doc and per-app `CLAUDE.md` notes that list the guard groups.

## What to do

1. **Find and run each suite** with the project's own runner (the one CI uses — e.g. `flutter test` rather than `dart test` for a suite that imports Flutter bindings). Collect output.
2. **For each failure:** the test name, its `reason:` / explanatory comment (the WHY), and the assertion message.
3. **For each pass:** just the count per suite.
4. **Coverage gaps.** Skim the invariants the root `CLAUDE.md`, conventions doc and decisions log state as rules. An invariant that has bitten the project before (cited by an incident, a decision entry, or a past fix) but has no guard is worth listing as a candidate — with the one-line assertion that would pin it.
5. **Don't fix without instruction.** Each failure is by design a "stop and think" moment.

## Report

- Guards passing per suite.
- Each failure with its reason block and a one-line recommendation: "this invariant exists because X; the recent change appears to violate it because Y; decide with the operator before fixing — and never by deleting or loosening the guard."
- Candidate guards for unguarded invariants (Low).
- Suites that couldn't run, and why.

## Useful starting points

- The testing doc's section on guard tests
- The conventions doc and decisions log — the rules the guards enforce
- `git log -S '<guard name>'` on a failing guard to find the commit (and incident) that added it

## Delegate to

Use a `general-purpose` agent with this file as the prompt body — the work is running suites and reading their reason blocks.

Read-only on the codebase.

## Output → `reviews/`

Persist the findings to `reviews/audit-architecture-guards.md` (gitignored working notes — see `reviews/README.md`), not only to chat: one finding per entry with a `[ ]` status box, grouped by severity. If the file already exists from a prior run, update it in place — `[x]` resolved (with the fix commit), `[~]` deferred (with the reason) — rather than overwriting. The audit is otherwise read-only on the codebase; writing this one findings file is the allowed exception.
