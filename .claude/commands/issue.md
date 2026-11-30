---
description: Work one GitHub issue end to end — read it, branch in a worktree, route the work to the right workflow and agents, gate it with the project's check/test commands and /check, then land it the way CLAUDE.md says and report back on the issue. The default entry point for a session driven by an issue.
argument-hint: <issue number or URL>
---

Take issue `$ARGUMENTS` from "open" to "done, tested, reviewed and reported
on the issue". One issue per session, unless the issue itself splits into
independent parts (then one branch per part, each naming the issue).

**Adapt per project.** § 3's routing table and § 6's landing flow are the
two parts a project rewrites: add rows for its own agents and domain rules,
and make § 6 match how its work lands (base default: never push, the
operator publishes; other projects open a PR, or commit straight to `main`
for a while). Keep this file in step with `CLAUDE.md` § Working alongside
other Claude sessions.

## 1. Read the issue

`gh issue view <n> --comments`. Take in the body, every comment, the labels,
and any linked issues or docs. Then, in two or three lines, state the goal,
what "done" looks like, and anything the issue leaves open. If a fork
changes what gets built (two readings of the ask, a product, legal or
domain decision), ask before building; if it's a detail, pick the
reasonable default, say which, and carry on.

Check it isn't already done or in flight: `git log --oneline main --grep
'#<n>'`, and `git worktree list` / `git branch --list '*<n>*'` for a branch
another session started.

## 2. Branch in a worktree

```
git worktree add ../<repo>-<n>-<slug> -b <type>/<n>-<slug> main
```

`<type>` is `fix`, `feat`, `docs`, `chore` or `test`. If the session was
given a branch or worktree, use that instead. Work only in the worktree
(`CLAUDE.md` § Working alongside other Claude sessions), and install
dependencies there first (`docs/STACK.md` § Commands).

## 3. Route the work

Read the docs for the area first (`docs/STACK.md` § Where to look, and any
spec under `docs/`). Then pick the workflow by what the issue touches; more
than one can apply.

| The issue touches | Use |
|---|---|
| A bug | Reproduce it first (a failing test is best), fix the cause, keep the test (`CLAUDE.md` § Fix bugs at the source) |
| Auth, payments, a token, CORS, `infra/`, a workflow, anything load-bearing | `/safe-edit` (coder, reviewer, fix, re-review) |
| A DB schema change | `/safe-migration` |
| A screen's layout or polish | `/polish-ui` |
| A recorded decision (`docs/decisions.md` or equivalent) | Change the decision record first, with the operator's say-so where it needs one, then the code |
| Anything else | build it directly |

Keep the diff to what the issue asks. A real problem you find on the way is
either fixed here (small, same area) or opened as its own issue; never left
as a passing remark (`CLAUDE.md` § Fix the root cause).

## 4. Test while you work

Run the tests for the workspace you touched (`docs/STACK.md` § Commands).
If a test skips for want of local data or credentials, say so in the report.

## 5. Gate

1. The project's full check and test commands in the worktree (e.g.
   `pnpm check && pnpm test`).
2. `/check` on the diff, plus any project-specific reviewer agent the
   routing table named. Apply the findings you agree with; for the ones you
   don't, say why in your report.
3. Docs and tests changed with the code, or the report says why not
   (`CLAUDE.md` § Every code change updates tests + docs).

## 6. Commit, land, report

- Commit path-scoped, one logical unit per commit:
  `git commit -m "<type>(<area>): <what>" -- <paths>`. No `Co-Authored-By`
  or generated-by trailer.
- **A sub-agent stops here** and reports its branch, commits, files and
  test results; the orchestrating session lands the work.
- **The orchestrating session** lands it as `CLAUDE.md` says. Base default:
  merge the branch into `main` locally (`git merge --no-ff <branch>`),
  rerun the gate on `main`, and **don't push**; tell the operator what is
  ready. Projects that use PRs: push the branch, open a PR with
  `.github/pull_request_template.md` whose Summary ends `Closes #<n>`,
  drive it to green, and leave the merge to the operator. Never force-push.
- Comment on the issue with what landed (commit hashes, what's left), and
  close it only if it is fully done and the work is on `main`:
  `gh issue comment <n> --body-file …`, `gh issue close <n>`. Don't close
  tracker issues.

## 7. Clean up

`git worktree remove ../<repo>-<n>-<slug>` and delete the merged branch
(`git branch -d <branch>`).
