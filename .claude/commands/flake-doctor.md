---
description: Triage and source-fix a flaky or failing e2e test. Resolves the target (spec path, CI run, or the currently red e2e job), brings up the stack the suite needs, then delegates to the `flake-doctor` agent — which finds the root cause, fixes the app (or the test, if the test is the bug), and verifies. Never masks a flake with sleeps, retries or inflated timeouts.
argument-hint: "[spec path[:line] | CI run URL | 'red e2e'] — empty = the currently failing e2e on the latest CI run, else the working tree"
---

Triage `$ARGUMENTS` with the `flake-doctor` agent (`.claude/agents/engineering/flake-doctor.md`) and fix it at the source.

## Usage

- `/flake-doctor <e2e-dir>/<area>/<name>.spec.ts` — a specific spec.
- `/flake-doctor <e2e-dir>/<area>/<name>.spec.ts:42` — one test by line.
- `/flake-doctor https://github.com/<owner>/<repo>/actions/runs/<id>` — the failing test(s) from a CI run.
- `/flake-doctor` — auto-detect: the latest CI run's red e2e job, falling back to the working tree if CI is green.

## Procedure

1. **Resolve the target.**
   - **A spec path** (optionally `:line`) — used as-is; `ls` the e2e directory to disambiguate a bare name.
   - **A run URL** — `gh run view <id> --log-failed` to extract the failing spec(s) and the assertion that blew up. Several reds → list them and confirm which first; don't fan out silently. For a sharded suite, note the shard.
   - **Empty / `red e2e`** — `gh run list --workflow=ci.yml -L 5`, take the latest run whose e2e job is red, then `--log-failed`. If CI is green, use whatever's failing locally.
   - If the failure isn't an e2e test (a lint, a unit test, an infra step), this is the wrong command — use `/fix-ci`.

2. **Bring up what the suite needs.** Usually the browser runner manages only the frontend dev server (its `webServer` block, with `reuseExistingServer` locally) — let it, and don't double-bind its port. The backend, database, cache, object store and seed data are **not** managed by it and must be up first; follow the testing doc for this project. Confirm any saved auth state (`storageState`) the authenticated specs need exists, or run the auth-setup project once. A worktree isolates files, not ports: never point the run at a dev server another checkout left running.

3. **Delegate to the `flake-doctor` agent**, with the resolved target as the **first sentence** of the prompt:

   > "Triage `<spec>` (failing assertion: `<the assertion / error from the CI log or local run>`). Find the root cause, fix it at the source per your spec, then verify. The stack is up (<what's running>); the runner owns the frontend. Keep temporary files under `<scratchpad>/flake-<scope>/`. Do not commit."

   The agent reproduces the failure, isolates the cause — an app bug, a missing readiness signal, or a genuinely broken test / fixture — applies the **source** fix, writes its findings to `reviews/flake-<scope>.md`, and re-runs to confirm green (several times, for a flake). Trust its spec; don't narrate its steps.

4. **Verify locally** with the same single-spec command the agent used, so the operator can re-run it (e.g. `pnpm exec playwright test --config=<config> <spec> --project=chromium`; append `:line` or `-g "<title>"` for one test). Targeted only — the full suite is CI's job.

5. **Relay the report**: the root-cause one-liner, the files changed (`git diff --stat`), the path to `reviews/flake-<scope>.md`, and the verifying run's result. Then ask whether to land it.

## Landing it

The agent doesn't commit. When the operator says yes: commit path-scoped (`git commit -m "fix(<area>): …" -- <paths>` for an app fix, `test(<area>): …` for a test-only fix) in a worktree cut from `origin/main` — or on the PR branch whose CI went red — with no `Co-Authored-By` / generated-by trailer. Push the branch and open (or update) the PR; never push `main`.

## Notes

- **Fix at the source, never mask** (root `CLAUDE.md`, "fix bugs at the source"). Forbidden: inflating an `expect` / visibility timeout to absorb a flake, a fixed sleep (`waitForTimeout(N)`) between actions, bumping `retries`, loosening a strict assertion (`toHaveText` → `toContainText(/.*/)`), or `skip` / `fixme` / `fail` against a real bug without a named follow-up. If the page is slow or the signal unreliable, fix *that* — add a real readiness affordance in the app (a `data-ready` attribute backed by actual state, an exposed status, a network response to await), not test scaffolding.
- **Shared-state pollution.** Flakes that vanish on a fresh seed but recur in CI are often cross-spec state: a worker's shared tenant / account mutated by another spec, a test that reads global counts ("Showing all N", a KPI total) another spec changes, a seed that isn't deterministic. Confirm the test scopes to its own worker's data and doesn't depend on ordering; re-run against a freshly seeded database to show the fix isn't papering over pollution.
- **Status markers** in `reviews/flake-<scope>.md`: `[ ]` open / `[x]` fixed / `[~]` deferred.
- **Project invariants still bind the fix.** A source fix that touches auth, tenancy, money, a status transition or a webhook keeps every invariant; a changed behaviour, command, env var or port updates its doc in the same change.
- This is not `/check` or an audit sweep — it's one red test, end to end. `/fix-ci` is the general CI-failure loop and hands e2e flakes here.
