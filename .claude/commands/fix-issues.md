---
description: Fix several open GitHub issues in parallel — select actionable ones, skip any that already have a fixing PR, then run one worktree-isolated `/issue` lane per issue and open one PR each. Defaults to 5 issues.
argument-hint: "[count | issue numbers | label filter] [single-pr] — e.g. \"5\", \"#303 #252\", \"label:bug 3\". Omit to fix 5 open issues, one PR each."
---

Fix open GitHub issues using **parallel agents — one per issue**, each following `/issue`'s end-to-end workflow, then open a PR per issue. Scope: `$ARGUMENTS` (if empty, **5** open issues, each in its own PR).

This is the **batch** wrapper around `/issue`: **select → dedupe → confirm → fan out (one worktree per issue) → verify → open PRs → report.** For a single issue, run `/issue <n>` directly.

## Why worktree isolation is mandatory

Several sessions may share this checkout and its index. Parallel agents editing the same tree would clobber each other's files and commits. So **every fixer runs with `isolation: "worktree"`** — its own tree, index and branch. Do not fan file-editing agents out into a shared checkout.

## The origin/main base rule

A worktree may still start from local `HEAD` (a project that overrides base's `worktree.baseRef: "fresh"`, or a worktree created by hand), and local `main` can carry commits that aren't on `origin` — other sessions' work, or the operator's unpushed commits. A PR branched from there would publish them. So **every fixer's first git action** is to re-root onto the remote:

```
git fetch origin && git checkout -B fix/issue-<N>-<slug> origin/main
```

The PR diff must contain **only that issue's fix**. Relatedly, at selection time check `git log origin/main..main --oneline`: if an issue is already fixed by an unpushed local commit, drop it and tell the operator the fix exists and just needs a PR.

## When to use this command

**Right fit:** burning down a backlog of several independent, concrete, code-fixable issues — bugs or small enhancements with an obvious root cause.

**Wrong fit — drop the issue from the batch:**
- It needs a **product decision** first, or a compliance / legal sign-off (build-behind-a-gate rules still apply, but a batch job doesn't ship a gated feature).
- A **discussion, question or duplicate** with no code change.
- A **feature epic** — use `/improve-round` or `/safe-edit` on it directly.

## The loop

### 1. Select (orchestrator, not parallel)

Parse `$ARGUMENTS`: a bare number → how many (default 5); explicit numbers (`#303 #252`) → exactly those; `label:<name>` → restrict the pool; `single-pr` → one consolidated PR (step 5).

```
gh issue list --state open --limit 40 --json number,title,labels,body
```

**Exclude every issue that already has a fixing PR** — mandatory; it's what keeps a re-run, or a run alongside other sessions, from duplicating work. `gh issue list` doesn't show linked PRs; the authoritative signal is GitHub's `closedByPullRequestsReferences` (PRs whose `Fixes / Closes #N` keyword links them), **not** a bare mention:

```
gh api graphql -f query='
query($owner:String!,$repo:String!){
  repository(owner:$owner,name:$repo){
    issues(states:OPEN, first:40, orderBy:{field:CREATED_AT, direction:DESC}){
      nodes{ number
        closedByPullRequestsReferences(first:5, includeClosedPrs:true){ nodes{ number state url } } }
    }
  }
}' -f owner=<OWNER> -f repo=<REPO>
```

(`<OWNER>` / `<REPO>` from `gh repo view --json owner,name`.)

- **Skip** an issue with a linked PR that is `OPEN` (a fix in flight) or `MERGED` (fixed; the issue just wasn't auto-closed).
- **Don't skip** one whose only linked PRs are `CLOSED` (an abandoned attempt) — re-attempt it, and say so.
- **Don't skip** on a bare cross-reference ("related to #N").
- With **explicit numbers**, still run the check and warn before duplicating an issue that's already handled.

From the survivors, choose issues that pass the **actionable bar**: a concrete, bounded fix with a clear root cause, not blocked on a decision or sign-off. Prefer bugs over enhancements when choosing freely. Read each body — skip anything whose "fix" is really "decide what we want". If fewer than requested survive, take what qualifies and say so; don't pad.

### 2. Confirm before spending

Opening PRs is outward-facing. Print the selected numbers + titles + a one-line fix intent each, and the PR strategy, and get a go-ahead. Explicit issue numbers in the invocation count as the go-ahead.

### 3. Fan out — one worktree-isolated `/issue` lane per issue (one message)

Spawn every fixer in a single message: a `general-purpose` agent with `isolation: "worktree"`, scoped to **exactly one issue**, with this contract:

> You are fixing GitHub issue **#N** in an isolated git worktree. Work only on this issue.
>
> 1. **Re-root first:** `git fetch origin && git checkout -B fix/issue-<N>-<slug> origin/main`.
> 2. **Follow `.claude/commands/issue.md`** for #N — read the issue and its comments, route the work to the right workflow and agents (`/safe-migration`, `/safe-edit`, domain reviewers, i18n), reproduce and fix at the root with a test that fails before and passes after, in the same commit as the fix, and update the docs the change touches. Skip its own worktree-creation step (you're already in one) and **stop before pushing or opening the PR** — the orchestrator does that.
> 3. If you can't reproduce, or the fix needs a product decision, stop and report that instead of guessing.
> 4. Commit path-scoped (`git commit -m "…" -- <paths>`), conventional-commit messages, **no AI attribution**. Never `git stash`.
> 5. Run only the targeted checks for what you touched (never a full suite) and report pass/fail honestly.
> 6. Keep temporary files under `<scratchpad>/issue-<N>/` (the scratchpad is shared by every lane, even worktree-isolated ones); restore mutated files with `git checkout HEAD -- <path>`, never `.bak` copies.
> 7. **Report back:** branch name, commits, files touched, test results, and a proposed PR title (`type(scope): subject`, lowercase, ≤ 70 chars, no trailing period) plus a body ending `Fixes #N`.

### 4. Verify each lane before it becomes a PR

Don't trust a "done": confirm the cited root cause is real, the test genuinely fails before and passes after, the diff contains only this issue's fix (nothing from local `main`), and twin / i18n / doc obligations were met. Bounce anything that papered over the bug back to its agent via `SendMessage` (keeping its worktree context) rather than shipping it. For a security-sensitive, schema or state-machine fix, run the `/safe-edit` review loop on it.

### 5. Open the PRs

**Re-check `closedByPullRequestsReferences` for each issue immediately before opening its PR** — the fan-out takes minutes and another session may have opened one meanwhile. If so, don't duplicate; report the collision.

- **Default — one PR per issue** (matches the one-`type(scope)` PR-title rule and keeps unrelated changes independently reviewable and revertable):
  ```
  git -C <lane-worktree> push -u origin <branch>
  gh pr create --head <branch> --base main --title "<conventional title>" --body "<body ending Fixes #N>"
  ```
- **`single-pr`** (only when asked): an integration branch off `origin/main`, merge each lane branch in, resolve conflicts, push, one PR listing `Fixes #N1`, `Fixes #N2`, … with the dominant type and a representative scope in the title.

Never `--force`, never push `main`, never merge the PRs.

### 6. Report

One table: issue → PR URL → test result → CI status (each PR's single required check is `CI gate`). Note every issue dropped and why. Remove finished worktrees (`git worktree remove`) unless a fix is still being iterated.

## Guardrails

- **Never re-fix an issue that already has an open or merged fixing PR** — checked at selection and again before each PR.
- **Fix only what each issue describes.** No drive-by refactors bundled in.
- **A dropped issue is a fine outcome.** "3 of 5 were actionable; 2 need a product decision" beats two guesses.
