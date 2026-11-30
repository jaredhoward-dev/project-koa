# Contributing

How to work in this repo. The rules are stated briefly in the root `CLAUDE.md`; this file is the detail and the reasons behind them, kept out of `CLAUDE.md` because that file loads into every Claude session. Stack-specific dev setup is in `docs/STACK.md`.

## Before you start

- Open an issue (or comment on an existing one) describing what you want to change. For non-trivial changes, get rough agreement on the approach first: it's easier to redirect a sentence than a 500-line diff.
- Look at recent commits in the area you're touching for style cues.

## Git workflow

More than one Claude session (or person) may work this repo at the same time. In one checkout they share a single working tree *and* a single git index, so a careless `git add` + `git commit` sweeps up another session's in-flight work. `.claude/hooks/git-scope-guard.py`, a PreToolUse hook, enforces most of the rules below; if it denies a command, its message names the scoped alternative. Follow it; don't work around it. Its tests: `python3 .claude/hooks/git-scope-guard.test.py`.

### Every change is a PR from its own worktree

`origin/main` is protected: a PR is required (for admins too), the single required status check is **`CI gate`**, history is linear, conversations must be resolved, and force-pushes and branch deletion are refused. No human approval is required; a green `CI gate` is the merge gate and review is a quality practice.

For each piece of work:

```bash
git fetch origin
git worktree add ../<slug> -b <type>/<slug> origin/main   # never from local main
# ... edit, then commit path-scoped, one logical piece per commit:
git -C ../<slug> commit -m "<type>(<scope>): <subject>" -- <paths>
git -C ../<slug> push -u origin <type>/<slug>
gh pr create --title "<type>(<scope>): <subject>" --body "…"
```

- **Cut the branch from `origin/main`, never local `main`.** Local `main` accumulates other sessions' commits and lags `origin/main`; in one estate project it was 10 ahead and 17 behind at the end of a session, and only 2 of those commits belonged to the session shipping. Pushing it would have bundled three unrelated workstreams into one PR. If your commits already landed on local `main`, cut a fresh worktree from `origin/main` and `cherry-pick` them by SHA.
- **`claude --worktree <name>`** gives a session its own checkout under `.claude/worktrees/<name>/`, branched from `origin/<default>` (`worktree.baseRef: "fresh"` in `.claude/settings.json`). Subagents doing parallel file edits pass `isolation: "worktree"`; merge their branches into your PR branch, not into `main`. The scope guard is path-granular, not hunk-granular, so two sessions editing the *same file* in one checkout capture each other's edits; a worktree is the only real fix.
- **A worktree isolates files, not services.** It still shares the one local database, and the same ports: a test runner that reuses an existing server will happily test the *primary* checkout's dev server, green, against code you never changed. Give a second session its own ports or database when it runs a stack.
- **Gitignored files don't travel.** Committed `.env.development` defaults do; personal overrides (`.env`, `.env.local`) are copied only if listed in `.worktreeinclude`. Dependency directories (`node_modules`, virtualenvs with absolute paths) don't carry over; reinstall inside the worktree before building or testing there.
- **Remove a worktree once its PR merges** (`git worktree remove ../<slug>`), and keep the main checkout on `main`, only ever fast-forwarded (`git pull --ff-only`). Retiring a worktree pushes nothing and opens no PR, so open the PR first. The SessionStart hook `.claude/hooks/unmerged-worktree-check.sh` is the backstop: it lists branches holding work not on `origin/main` (filtering squash-merged ones, which ancestry alone reports as unmerged forever); when it fires, surface it and offer to open the missing PR.

### PR titles

Conventional commits: `<type>(<scope>): <subject>`, scope optional. The type is one of `feat fix chore docs refactor test perf ci build revert`; there is **no `style`** (retitle a formatting-only PR `chore:` or `refactor:`). The subject starts lowercase, doesn't end with a period, and stays under ~70 characters. `.github/workflows/pr-title-lint.yml` fails anything else, and the guard refuses a `gh pr create/edit --title` that would fail it; with `--fill` the title is the first commit's subject, so write that one the same way. The most common failure is the scope in the type's place (`web: …` instead of `fix(web): …`). A PR spanning many areas picks the dominant type and a representative scope.

### Commit cadence

- **Commit each discrete piece as you finish it**, path-scoped (`git commit -m "…" -- <paths>`). A new module and its tests are one commit; a bug fix and its pinning test are one commit; a refactor is separate from the feature that motivated it; a docs sweep follows the code commit it documents. "I'll commit everything at the end" is a smell: a session-sized lump defeats review, `git bisect` and revert.
- Path-scoped commits record only the named paths and ignore anything else staged. Bare `git commit`, `git add -u/-A/.`, `git commit -a` and `git commit --amend` *with staged changes* are blocked because they snapshot the shared index.
- Asking for a piece of work authorizes its commits, the push and the PR. It doesn't authorize committing speculative work, ad-hoc local tweaks or an abandoned attempt.
- No `Co-Authored-By` or "Generated with" trailer in commits or PR bodies.

### Keeping a PR branch current

- **After the first push, merge `origin/main` into the branch; never rebase and force-push.** Re-publishing a rebased branch needs a force-push, which the guard blocks and `.claude/settings.json` denies in every spelling (`--force`, `-f`, `--force-with-lease`, a `+refspec`). The merge commit never reaches `main`, because the squash merge turns the whole PR into one commit. Rebasing is fine before the first push.
- **Resolve conflicts first, not last.** `ci.yml` runs on `pull_request`, which builds the merge ref; GitHub can't compute one for a conflicting PR, so **no `ci.yml` run is created at all**. The PR still shows the few green checks from `pull_request_target` workflows and reads as healthy. Measured in one estate project: four open PRs showed 3 green checks each while CI had run on none of them, and 57 once the conflicts were resolved. After pushing a resolution, confirm `ci.yml` actually started. The base moving under an unchanged PR is the common cause.
- **A draft PR runs no `ci.yml` jobs, and its `CI gate` is red on purpose** (a skipped required check would count as a pass). Use drafts to park work without spending runner budget; marking the PR ready starts the full run.
- **Append-heavy files conflict routinely** (a decisions log, a follow-ups list, a counted inventory). Keep both sides; for a counted claim, recompute it with its guard rather than picking either side's number.
- **Stacking a PR on another PR's branch works, with two catches.** Retargeting a PR's base starts no run (push a commit or close and reopen to force one). Once the parent is squash-merged, `main` holds its commits under a new SHA while the child still holds the originals, so merge `origin/main` into the child and keep your side.
- Other sessions commit mid-task and `origin/main` moves as PRs merge. Commits you didn't make, and files you didn't change showing as modified, are someone else's work: leave them.

### Parking work and temp files

- **Never `git stash`, not even with `-- <path>`.** `refs/stash` is a single ref shared by every worktree, so a path limits what goes in but not who pops it back out. Concurrent sessions stashing at once interleave on one stack and restore each other's payloads; in one estate project this swapped two agents' in-flight work twice in one round. Park a change as a patch (`git diff -- <path> > <scratchpad>/<task>/x.patch`, later `git apply`), or do the work in a throwaway worktree.
- **Each agent writes temp files under its own subdirectory of the scratchpad.** The harness hands one scratchpad path per session and every subagent inherits it unchanged, including worktree-isolated ones (a worktree separates the tree and the index, not the scratchpad). One project found a single scratchpad holding twenty-odd `.bak` files from lanes that never spoke to each other. Use `<scratchpad>/<task-slug>/` (`mkdir -p` first), never a bare filename in the scratchpad root or in `/tmp`, and name each lane's subdirectory in its prompt when fanning out.
- **Restore a file with `git checkout HEAD -- <path>`, never a `.bak` copy.** A `cp x x.bak` … `cp x.bak x` round trip is what swapped two lanes' work: the `.bak` name collided with a sibling lane's file, an interactive `cp -i` alias silently declined to overwrite, and the restore copied the other lane's file in. git already holds every committed byte.

## Tests + docs are part of the change

Per `CLAUDE.md`, every change that touches code also touches its tests and docs. If something is genuinely untestable (config, pure styling, a one-line constant), say so in the PR description.

**Run what your change reaches; let CI run the rest.** CI runs the whole suite on every PR, usually sharded, so a serial local full run buys a slower copy of an answer you get for free, against a local environment that may be behind. Run the tests covering your diff plus a grep-driven sweep of the callers of anything shared you touched (that sweep is what makes the narrow selection safe). Run a full suite locally only for a change with no bounded caller set, and never run suites one after another.

## Running the checks locally

```
pnpm install               # bootstrap (or the stack's equivalent)
pnpm check                 # typecheck across workspaces
pnpm test                  # unit / integration tests (narrow to what you touched)
pre-commit run --all-files # gitleaks + the other hygiene hooks
```

The full command list is in `docs/STACK.md`. If Claude Code is available, `/check` runs the review, test-gap and doc-hygiene agents over your diff (advisory; it doesn't run the commands above).

## Opening a PR

- Title: the conventional format above.
- Description: fill in `.github/pull_request_template.md`; ticking each box is a prompt to think the item through.
- Issues: name them in the description's `## Issues` section. `Fixes #N` when the PR finishes an issue; `Part of #N` and the exact checkbox lines it completes when it does part of one. `.github/workflows/issue-progress.yml` labels a `Part of` issue `in-flight` while the PR is open and ticks those boxes when it merges; a line that matches no checkbox is reported on the issue, not ticked.
- Open it as a **draft** to park unfinished work; mark it ready when you want CI and review.

## Before merge

Besides a green `CI gate`:

- **Every review conversation is resolved**, including the code-scanning bot's.
- **No open code-scanning alert on the PR.** CodeQL posts alerts as review comments, and a code-scanning ruleset can refuse the merge on them even though the required check is only `CI gate`, so a red CodeQL row reads like advisory noise until the merge button refuses. List them with `gh api "repos/{owner}/{repo}/code-scanning/alerts?ref=refs/pull/<pr>/merge&state=open"`. Fix real alerts at the source; a false positive is dismissed by the operator with its reason. Never commit CodeQL's suggested change unchecked.
- PRs are squash-merged. Merging is the operator's call.

## Reviewing a PR

- Pull the branch, run the tests for the area, exercise the change if it's user-visible.
- The `code-reviewer` agent (`.claude/agents/engineering/`) produces a first-pass review: a starting point, not a substitute for human eyes.

## Code organization

- **Group `src/lib` (and equivalents) by topic, not by type.** Once more than a handful of modules pile up at the root, move them into topical subfolders (`auth/`, `billing/`, `<domain>/`). Keep only generated/shared type files at the root. Co-locate each module's test beside it; cross-cutting guard tests may stay at the root.
- **No preemptive abstraction.** Extract a shared helper or component on the *third* caller, not the second. Three similar lines beat a premature wrapper, and a bug-fix PR doesn't smuggle in a refactor.
- **Consolidating duplicated UI is a refactor, so pin it first**: add an e2e test that pins the rendered behaviour *before* the extraction, so before and after are provably identical.
- **Group `.claude/commands/` and `docs/` into topical subfolders** once each grows past a flat handful. `.claude/agents/` is already grouped by team.
- A structure guard (a test asserting "no loose modules at the lib root", "the unit-test glob recurses") is what stops the organization eroding; keep it green. It's stack-specific, so write it against your own setup.

## Root package.json scripts — one format, estate-wide

When the repo has a root `package.json`, its `scripts` block is the single entry point for every recurring task:

- **Group scripts with comment keys**: a `"//-- <group> --": "<one-line description>"` divider above each cluster. The description carries the load-bearing facts (ports, prerequisites, doc pointers), not filler.
- **Namespaced, verb-first, colon-separated names**: `setup[:*]` (one-time bootstrap), `dev:*` (orchestrators like `dev:core` / `dev:full`, then `dev:db:*`, `dev:run:<app>`, per-service groups), `build:<surface>`, `check:<surface>`, `test:<surface>[:unit|:e2e]`, `gen:<what>`. Long-running services reuse the lifecycle verbs `up` / `down` / `status` / `logs`.
- **JSON holds one-liners only.** Anything longer delegates to a script under `bin/` or `scripts/`; workspace delegation goes through `pnpm -C apps/<x> <script>`.
- **New scripts join an existing group** (or add a `//--` divider in the right place), never appended ungrouped at the bottom.
- **Keep a `test:scripts` guard** that validates the root script targets (referenced files exist, delegated workspace scripts resolve). It's layout-specific, so write it against your own tree.

A scripts block that drifts from this format is a structure-guard violation: fix the format in the same change that touches it.

## Base-owned files

These come from the `templates` repo's `base` branch and are kept in sync from there; propose changes to them there, not here.

- `CLAUDE.md`, `CONTRIBUTING.md`, `.claude/` (agents, commands, hooks, `settings.json`). The agents and commands ship with placeholders and are adapted per project (`.claude/README.md`).
- `.github/workflows/secret-scan.yml` — secret scanning (TruffleHog)
- `.github/workflows/audit.yml` — weekly dependency audit + auto-issue
- `.github/workflows/security.yml` — CodeQL static analysis + container scanning; reads an optional project-owned `.github/codeql/codeql-config.yml` (start from the `.example`)
- `.github/workflows/coverage.yml` + `scripts/coverage-report/` — weekly coverage report, never a gate; needs a root `test:coverage` script
- `.github/workflows/terraform.yml` — `infra/` fmt + validate + test + Trivy, credential-free; needs `infra/.terraform-version`
- `.github/workflows/scorecard.yml` — OSSF Scorecard
- `.github/workflows/supply-chain-scan.yml` — advisory zizmor + osv-scanner
- `.github/workflows/pr-title-lint.yml` — conventional PR titles
- `.github/workflows/claude.yml` — Claude Code automation on PRs/issues
- `.github/workflows/dependabot-auto-merge.yml` — auto-merges minor/patch Dependabot PRs
- `.github/workflows/dependabot-lockfile.yml` — re-syncs the lockfile on Dependabot PRs
- `.github/dependabot.yml` — dependency update PRs
- `.pre-commit-config.yaml`, `.editorconfig`, `.gitattributes`, `.gitignore`
- `SECURITY.md` — vulnerability reporting policy
- `docs/practices/` — estate practices for UI / UX, frontend, backend and testing, read by Claude and by the review agents

## Security findings

If you discover a vulnerability, **do not** open a public issue or PR. Report it privately as described in `SECURITY.md`.
