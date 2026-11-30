# CLAUDE.md

Guidance for Claude Code working in this repository. This file loads into every conversation, so it holds **rules only**, each stated once and briefly. Reference material (catalogues, tables, per-item detail, the reasons behind a rule) lives in `docs/` and `CONTRIBUTING.md`, read on demand; a section that grows past a screenful has turned into reference material, so move it there and leave a pointer.

**Stack overview, dev commands, and first-time setup live in `docs/STACK.md`.** Read it before doing anything else here; this file deliberately stays stack-agnostic.

@docs/STACK.md

## How this repo was bootstrapped

This project started from a template branch in the `templates` repo, whose `base` branch owns the shared scaffolding (`CLAUDE.md`, `.claude/`, security workflows, root config; the list is `CONTRIBUTING.md` § Base-owned files). Stack-specific code, business logic and `docs/STACK.md` are owned here. A rule worth applying to *every* project is proposed for `base`, not forked locally.

## Repo-wide hard rules

- **Secrets never live in this repo**, encrypted or not. Production secrets live in the private estate secrets repo (a sibling checkout; its name is in your user-level CLAUDE.md), at `<secrets-repo>/<slug>/*.sops.yaml`, SOPS-encrypted under the project's own `alias/<slug>-sops` AWS KMS key (access is IAM `kms:Decrypt`, not repo membership; bootstrap a slot with `the private secrets repo/bin/sops-init.sh --project <slug> --region <region>`). Plaintext siblings (`.env`, `terraform.tfvars`) are gitignored and transient. Never `git add -f` a secret, never hardcode a fallback for one, and never add a SOPS recipient other than the project KMS key without discussing.
- **Local-dev env is committed; real secrets never are.** Safe local defaults go in a committed `.env.development` per workspace, loaded by the dev script, so a fresh clone runs with zero setup. "Safe to commit" means **grants access to nothing outside a throwaway local environment** (localhost URLs, default ports, docker-compose default creds, dev-only flags), not "it's only used locally". Anything that authenticates to a real or shared system is a secret. Machine-local tweaks go in the gitignored `.env.development.local` (loaded last), never in the committed file.
- **Local-first.** Every part of the app runs on a dev laptop with no cloud account. A change that adds an external dependency adds, in the *same* change, a local equivalent (docker-compose service, local LLM, webhook sink, mock adapter) *and* a code default that points at it (`STORAGE=local`, feature off until configured). The dev server never requires a real SaaS credential. Every service or long-running process gets a root dev script (format: `CONTRIBUTING.md` § Root package.json scripts).
- **CI authenticates to AWS with GitHub OIDC.** Never introduce static AWS access keys in workflow files or the secrets store.
- **Deploys go through the `production` GitHub environment**, with the operator as a required reviewer, and every deploy job declares `environment: production`. The OIDC deploy role's trust policy pins that environment's `:sub` claim, so the human approval is what makes the role load-bearing. A deploy path that skips the environment, or an environment with no required reviewer, is a bug on par with a missing auth check. Pattern: `.github/workflows/deploy.yml.example`.
- **Compliance and legal sign-offs gate production, not code.** A pending counsel / privacy / security sign-off is not a reason to leave a feature unwritten or half-built. Build the whole code path with tests and docs behind a **fail-closed config gate** (flag default-off, live credential unset) so it cannot reach real users, and record the sign-off as a pre-deploy checklist item, not a "blocked on legal" follow-up. A genuinely missing third-party credential or hardware validation still gates going live; write everything that doesn't depend on it.
- **Pre-commit hooks**: `.pre-commit-config.yaml` runs gitleaks on staged changes. Install once with `pre-commit install`. Never bypass with `--no-verify`.

## Git and PRs

Several Claude sessions may work this repo at once. `.claude/hooks/git-scope-guard.py` enforces the rules marked *(guard)*; when it denies a command, use the alternative its message names. The full workflow, commands and reasons: `CONTRIBUTING.md` § Git workflow.

- **Every change reaches `main` through a PR**; `origin/main` is protected (see § Merging & branch protection for its required checks). Never push or commit to `main` *(guard)*. PRs are squash-merged; don't merge your own unless the operator asks.
- **One worktree per PR branch, cut from `origin/main`**, never from local `main` (it accumulates other sessions' commits): `git fetch origin && git worktree add ../<slug> -b <type>/<slug> origin/main`.
- **PR titles are conventional commits**: `<type>(<scope>): <subject>`, type one of feat, fix, chore, docs, refactor, test, perf, ci, build, revert (no `style`); subject lowercase, no trailing period. `pr-title-lint` fails anything else, and so does the guard on `gh pr create/edit --title`. The common mistake is putting the scope where the type goes (`web: …`).
- **Commit each logical piece as you finish it, path-scoped**: `git commit -m "…" -- <paths>`. A piece and its tests are one commit. Bare `git commit`, `git add -A/-u/.`, `git commit -a` and `--amend` with staged changes are blocked *(guard)*.
- **Finish asked-for work by opening its PR**: push the branch and `gh pr create` without waiting to be asked again. Don't commit or push speculative work or abandoned attempts.
- **After the first push, update a branch by merging `origin/main` into it**; never rebase and force-push *(guard, and denied in settings)*. Resolve conflicts first: a draft PR or a conflicting PR runs no `ci.yml`, so its gate is red or absent and its few green checks are not CI. Read the PR's code-scanning alerts before calling it done.
- **Only touch what your task owns; never whole-tree.** No `git add .`, `checkout/restore .`, `reset --hard`, `git rm .`, `git clean -f` *(guard)*. Commits you didn't make and files you didn't change are other sessions' work; leave them.
- **Never `git stash`, not even with `-- <path>`** *(guard)*. `refs/stash` is one stack shared by every worktree; concurrent sessions have popped each other's work. Park changes as a patch file or in a throwaway worktree.
- **Temp files go under your own subdirectory of the scratchpad** (`<scratchpad>/<task-slug>/`): every subagent, worktree-isolated or not, inherits the same scratchpad path. Restore a file with `git checkout HEAD -- <path>`, never a `.bak` copy.
- **No AI attribution** (`Co-Authored-By`, "Generated with …") in commits or PR bodies; write them as a human would.

## Merging & branch protection

`main` follows the estate "sealed main + CI gate" standard: every change reaches `origin/main` through a PR — **no direct pushes** (enforced on admins, including the owner). There are **0 required approvals**. Force-pushes, branch deletion, and unresolved conversations are blocked; history is linear. This repo has no functional test/build CI on PRs yet, so there is no required **`CI gate`** status check — when CI lands, add an aggregator job named `CI gate` (that `needs:` the CI jobs) to each functional workflow to make it the merge gate. Commit locally per-piece, but land via a PR.

## Tests, docs and verification

- **Every code change updates its tests and docs in the same change.** Tests for the workspace you touched; the relevant `docs/` file if architecture, commands, env vars, deployment or features changed (a one-line doc edit is still an edit). If something is genuinely untestable, say so; don't skip silently. "Code changed, tests and docs unchanged" is an incomplete task.
- **Test the area you changed; the full suite is CI's job.** Run the tests covering your diff, plus the callers of anything shared you touched. Don't run full slow suites locally, never run them back-to-back, and give parallel agents targeted test commands, not full-suite ones. Reach for a full local run only for a change with no bounded caller set (a shared fixture, a base model), and say so.
- **Don't start the dev server to eyeball UI changes.** The stack's check + test commands (`docs/STACK.md`) are sufficient; the operator reviews visuals. Run it only when asked.

## Fix bugs at the source — never adjust the test to hide them

When a test fails, the only acceptable resolutions are: **(1) the test is broken** (wrong fixture, missing field, typo, setup race, seed-data collision), so fix the test; or **(2) the app has a real bug or a missing primitive**, so fix the app. If a test needs a deterministic signal to wait on (a `data-ready` attribute backed by real readiness, an exposed status), add it to the app: it's a real API, not scaffolding.

There is no third option. Forbidden, because they ship the bug behind a green check:

- inflating a timeout to absorb a flake (`5_000` → `30_000`); a sleep (`waitForTimeout(N)`) between two actions instead of waiting on a real signal;
- bumping retries to mask a race;
- `skip` / `fixme` / `xfail` against a real bug without an open follow-up naming what's broken and when it gets fixed;
- loosening a strict assertion to "absorb variance" (`toHaveText('Saved')` → `toContainText(/save|done/i)`); the variance is the bug.

## Root cause, the durable fix, and no dangling findings

- **Fix the root cause, not the symptom**, everywhere, not only in tests: no swallowed errors, blanket retries, sleeps or `try/catch` that hides a failure. If you can't fix it now, surface it explicitly.
- **Lead with the long-term solution.** When a quick patch and the durable fix diverge, recommend the durable one even when it's more work, and name the trade-off of any shortcut. Ship a shortcut only when the operator chooses it after seeing both, or for an urgent hotfix with the follow-up recorded.
- **No dangling "deferred" / "out-of-scope" findings.** A real issue you surface (in a review, audit, comment or your own analysis) is driven to resolution: fix it the same session when it's bounded and diagnosed. Defer only when it's genuinely too large or risky, and then as a tracked follow-up (an issue; confirm before creating) naming what's broken, the durable fix, and the trigger to do it.

## Code organization

- Group `src/lib` (and equivalents), `.claude/commands/` and `docs/` by topic once each passes a flat handful; co-locate each test beside its module. Keep any structure guard green.
- No preemptive abstraction: extract on the *third* caller, not the second. A bug-fix PR doesn't smuggle in a refactor. Pin rendered behaviour with an e2e test *before* folding duplicated UI into a shared component.
- The root `package.json` `scripts` block follows the estate format (grouped `//--` dividers, `verb:surface` names, one-liners only) with a `test:scripts` guard: `CONTRIBUTING.md` § Root package.json scripts.

## Claude tooling

Agents live in `.claude/agents/` by team (`engineering/`, `audit/`, `design/`, `personas/`, `i18n/`, `legal/`); commands in `.claude/commands/`; the index is `.claude/README.md`. They ship with placeholders and need per-project adaptation. The ones to reach for:

- `/check` — pre-commit gate over the diff: code review, test gaps, doc gaps, in parallel (advisory).
- `/issue <n>`, `/fix-issues` — work GitHub issues end to end, one worktree and one PR each.
- `/draft` — ad hoc testing session in one draft PR; each issue the operator sends is fixed into it; `/draft ready` finishes it.
- `/safe-edit` — coder ↔ reviewer loop for security-sensitive or load-bearing changes. `/safe-migration` — any DB schema change.
- `/polish-ui` — typography / layout polish on one frontend surface.
- `/bug-hunt`, `/ux-hunt`, `/perf-hunt`, `/a11y-hunt`, `/flake-doctor` — hunt-and-fix loops that land through PRs.
- `/audit/all`, `/audit/<area>`, `/persona`, `/release-readiness` — periodic sweeps and the pre-release gate. Findings go to `reviews/` (gitignored), never committed beside code.
- Hook: `.claude/hooks/security-patterns.sh` (PostToolUse, never blocks) flags grep-shaped regressions after each edit. Built in: hard-coded machine paths. Project rules go in `.claude/hooks/security-patterns.local.sh` (project-owned; start from the `.example`).

## Where to look

`docs/STACK.md` first, then the rest of `docs/`. Before building or reviewing, read the practices for what you're touching in `docs/practices/` (`ui-ux.md`, `frontend.md`, `backend.md`, `testing.md`); the engineering and design agents read them too, and the project's own docs win where they deviate in writing. Git workflow, root scripts format and the base-owned file list: `CONTRIBUTING.md`. Claude tooling: `.claude/README.md`.
