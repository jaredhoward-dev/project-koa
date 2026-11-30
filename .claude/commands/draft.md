---
description: Open one draft PR for an ad hoc testing session, fix each issue the operator sends into it (each fix in a background subagent), and mark it ready when they say so. `/draft [topic]` opens, `/draft resume <pr>` picks one up again, `/draft ready` finishes.
argument-hint: "[topic] | resume <pr> | ready"
---

The operator is testing the app by hand and will send issues one at a time. Every fix lands in **one** draft PR; it stays a draft until the operator says it's ready. Mode is `$ARGUMENTS`:

- empty or a topic → **Open**
- `resume <pr>` → **Resume**
- `ready` → **Ready**

## Open

1. Branch in a worktree off a fresh **`origin/main`**, never local `main` or `HEAD` — local `main` accumulates other sessions' commits and can run ahead of `origin`, so a PR built on it would publish work that isn't yours (root `CLAUDE.md`, working alongside other sessions):
   ```
   git fetch origin main
   git worktree add ../<project>-adhoc-<slug> -b fix/adhoc-<slug> origin/main
   ```
   `<slug>` is the topic, or today's date (`YYYY-MM-DD`) when there is none. Use the project's worktree location if it documents one.
2. GitHub won't open a PR without a commit, so start with an empty one, then push, naming the branch:
   ```
   git -C ../<project>-adhoc-<slug> commit --allow-empty -m "chore: open the ad hoc testing fixes branch"
   git -C ../<project>-adhoc-<slug> push -u origin fix/adhoc-<slug>
   ```
3. Open the draft: `gh pr create --draft --base main --title "fix: ad hoc testing fixes (<topic or date>)"` with `.github/pull_request_template.md` as the body: the Summary says it collects fixes from ad hoc testing, Changes starts as `_(none yet)_`, and every checklist row stays, unticked until a fix earns it.
4. **Bootstrap the worktree once, here**, so the fix agents don't race to do it: dependencies don't carry into a new worktree (`node_modules`, a Python `.venv`, Flutter `pub get`). If tests will need the local stack (database, cache, object store), bring it up once; it's shared, so no agent restarts or resets it.
5. Reply with the PR link and the worktree path, then wait for the first issue.

## Resume

`gh pr view <pr> --json headRefName,isDraft,body`. Find its worktree with `git worktree list`, or add one for the branch (`git fetch origin <branch>` then `git worktree add ../<project>-adhoc-<slug> <branch>`) and bootstrap it as **Open** step 4 does. If it fell behind, merge `origin/main` into it — **merge, never rebase** (a rebased pushed branch needs a force-push; the PR lands as a squash anyway). A PR with conflicts runs no `ci.yml` at all and can still show a few green checks, so resolve a conflict first.

## Each issue

The main session stays free to talk: it triages each issue and hands the fix to a **background subagent** (the Agent tool, `run_in_background`), one per issue, then goes back to the operator. It never fixes an issue inline, except a one-line change it has already diagnosed.

For every issue the operator sends, until they say ready:

1. **Triage (main session).** Restate it in one line, naming the surface (web, mobile, backend…). Ask only if two readings would build different things; otherwise pick the reasonable one and say which. Dig only as far as you need to brief the agent: the screen or endpoint, the likely files, what you've ruled out, and whether the same defect likely exists on another platform. Check the known-issues / followups docs first — a known defect gets its diagnosis passed on, not rediscovered.
2. **Dispatch.** Start a background `general-purpose` subagent (or the specialist the area needs — e.g. `flake-doctor` for a flaky e2e spec) with a self-contained brief: the issue in the operator's words (screenshots described, since the agent can't see them), what you've learned, the worktree path and branch, its own scratchpad subdirectory (`<scratchpad>/adhoc-<n>/` — the scratchpad is shared by every subagent of the session), and these rules:
   - **Work only in the PR's worktree**; never touch `main` or the main checkout. Don't pass `isolation: "worktree"` — the fix has to land on this PR's branch, not a fresh one. Never `git stash` (one ref shared by every worktree); put a file back with `git checkout HEAD -- <path>`, never a `.bak` copy.
   - **Reproduce, then fix the root cause** — no widened timeouts, retries, skips or swallowed errors — with a failing test first where one fits. Honour the root `CLAUDE.md` invariants.
   - **Route by what it touches** (as `/issue` does): `/safe-migration` for anything under the migrations directory; `/safe-edit` for auth, tenant isolation, the money path, webhooks, personal data or infra; the project's domain reviewers for their surfaces; `/polish-ui` for a screen's composition; `/ux-hunt` / `/a11y-hunt` rules for an anti-pattern or WCAG defect. Keep mirrored twins and parity pairs in lockstep, and put any new user-facing string into every locale.
   - **Tests and docs in the same commit.** Run **only what the change reaches** — the targeted unit / integration / e2e files plus a grep sweep of the callers of anything shared — never a full suite. A worktree isolates files, not ports or databases: run e2e against this worktree's own stack, never a dev server another checkout left running.
   - **Serialise shared test resources.** Agents in one worktree share its test database and e2e slot; two DB tests or e2e runs at once break each other (missing tables, deadlocks). Take a worktree lock around any DB test or e2e run, and around the commit itself if a pre-commit hook stashes unstaged changes while it runs:
     `until mkdir "$(git rev-parse --git-dir)/draft-test.lock" 2>/dev/null; do sleep 5; done; <command>; rmdir "$(git rev-parse --git-dir)/draft-test.lock"`.
     Unit tests and type-checks don't need it.
   - **One path-scoped commit**: `git commit -m "fix(<area>): <what>" -- <paths>`, then `git push -u origin <branch>` (name the branch). Never `--no-verify` or `--force`. No `Co-Authored-By` or generated-by trailer. If git reports `index.lock`, or the push is rejected because another agent pushed first, wait, `git pull --no-rebase origin <branch>`, and try again.
   - **Don't edit the PR body**; report back the cause, the fix, the commit hash, the files, the platforms touched and the commands run — or why it stopped.
   - If the fix needs a product decision, a compliance sign-off, a real credential, real hardware or an operator action (a Terraform apply, a production data change, a store submission), **stop and report** rather than guess.
3. **Run agents in parallel when their issues touch different areas**; when two would edit the same files (a twin pair, a shared locale file, an append-heavy doc such as the decisions log), queue the second until the first reports — path-scoped commits in a shared worktree would otherwise sweep up each other's edits. Tell the operator in one line what was dispatched, then take the next issue.
4. **When an agent reports (main session):** check its commit is on the branch (`git log origin/<branch>`) and its diff is what was asked, with tests (and any twin) in it. Add one bullet under the PR body's Changes (`gh pr edit <pr> --body-file …` — only the main session edits the body, so updates don't race) and tick the checklist rows the fix now covers. Then tell the operator in two or three lines: the cause, the fix, the commit. Relay a stop or a question as it is.

If an issue turns out too large or risky for this PR (a migration with a backfill, a product call), say so and offer a separate issue (`/issue` can take it later) or PR rather than folding it in. Don't let it drop: a deferral goes to the followups doc or a GitHub issue — confirm before creating one.

Don't watch CI after every push. Glance at `gh pr checks <pr>` between issues (a draft PR runs no `ci.yml`, so expect little there) and dispatch a fix for a red job this PR caused, under `/fix-ci`'s rules.

## Ready

Only when the operator says so:

1. Wait for every dispatched agent to report, then merge `origin/main` if the branch fell behind (as in **Resume**). Append-heavy docs conflict routinely: keep both sides and recompute any counted claims.
2. Run the type / lint gate plus the targeted test files for everything the PR touched. The full suite is CI's.
3. `/check` over the whole branch (`git diff origin/main...HEAD`). Apply the findings you agree with (dispatched like any other fix); say why for the rest in the PR body.
4. Make the title name what the fixes are about, as a conventional commit: `fix(<scope>): <subject>` — lowercase subject, no trailing period, ≤ ~70 characters (`pr-title-lint`). No scope when the fixes span areas.
5. `gh pr ready <pr>`, then drive it to green. The one required check is `CI gate`; confirm `ci.yml` actually started rather than reading a few green checks as CI. A red job goes through `/fix-ci` (`/flake-doctor` for a flaky e2e spec). Read the PR's open code-scanning alerts (`gh api "repos/{owner}/{repo}/code-scanning/alerts?ref=refs/pull/<pr>/merge&state=open"`) and fix or justify each. Resolve every review conversation. Don't merge; that's the operator's call.
6. Report the link, the list of fixes, what the operator should re-check on a device, and anything they need to decide.
