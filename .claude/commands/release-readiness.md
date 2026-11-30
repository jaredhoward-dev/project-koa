---
description: Pre-release go/no-go gate. Checks CI on origin/main, what each component would ship since its last release tag, migrations and release order, project-specific drift gates, open security signals, and (for a first production release) the pre-deploy sign-offs. Reports a green/amber/red checklist. Read-only; never tags or publishes.
argument-hint: "[component] (optional — e.g. backend | web | mobile; all release lines by default)"
---

Run a pre-release readiness audit before publishing a release. Report a green/amber/red checklist; never tag, push, or publish anything. The operator runs the release (`gh release create …` or `git tag …`) after reading the report.

## Why this exists

Releases here are **release-gated**: publishing a GitHub release (or pushing a release tag) fires the deploy workflows, which run in the `production` environment — its required reviewer approves before anything deploys — and may sit behind a repository-variable kill switch (e.g. `DEPLOY_ENABLED`). Many deploys are irreversible (a migration applied, a store upload, a function update). Cutting a release with CI red, or from a commit that isn't on `origin/main`, means the deploy doesn't match what you think it does.

The gates are scattered (CI status, per-component delta, migrations, codegen / mirror drift, open alerts, sign-offs) and the human-eyeball version is unreliable. This command runs them in one shot.

<!-- Adapt: fill in the table below from docs/deployment.md (or wherever the release procedure lives). -->

| Release line | Tag pattern | Workflow | Ships |
|---|---|---|---|
| `<component>` | `<component>@X.Y.Z` (or `vX.Y.Z` for a single release line) | `deploy-<component>.yml` | <what it deploys> |

## When to use

**Right fit:** you're about to cut a release and want a single yes/no.

**Wrong fit — refuse:** an argument that doesn't match a release line in the table above. List the valid ones and ask; don't guess.

## Procedure

Resolve the components from `$ARGUMENTS` (none → every release line). Mark each gate **green** / **amber** / **red** with a one-line reason.

### 1. origin/main and CI

```
git fetch origin main
git log -1 --format='%h %s' origin/main
gh run list --branch main --workflow ci.yml --limit 1 --json status,conclusion,headSha,createdAt
```

Red if the `CI gate` run on `origin/main`'s head isn't `completed/success` ("wait for green or investigate"). Releases target `origin/main` (`gh release create … --target main`), so **the local checkout's state doesn't matter** — `main` is protected and only ever changes through PRs, and local `main` may carry other sessions' unlanded commits. If local `main` has commits that aren't on `origin/main`, say so as amber: they can't be pushed directly; they need a PR that lands green first.

Also check the most recent runs of the other scheduled / security workflows (e.g. `security.yml`, `audit.yml`) — an open failed run is amber (informational; doesn't block).

If `gh` is missing or signed out, mark the gate `⚠ skipped` with how to check by hand (open the Actions tab and confirm green on the head commit), and carry on — don't fail the whole report.

### 2. What each component would ship

Find each component's last release tag:

```
git tag --list '<component>@*' --sort=-v:refname | head -1     # per-component lines
git describe --tags --match 'v[0-9]*' --abbrev=0 origin/main  # single release line
```

With no earlier release, compare against the first commit and say so.

For each component, list the commits since that tag **on `origin/main`**, scoped to the paths the deploy workflow ships (its own tree plus any shared packages it builds from):

```
git log --oneline <last-tag>..origin/main -- <component paths> <shared packages>
git diff --stat <last-tag>..origin/main -- <component paths>
```

- **Commits since:** count + one-line summaries — this is the changelog draft.
- **Will deploy:** `Yes` if any commit touched the paths the workflow's skip-if-unchanged check compares, `No` otherwise.
- Infra (`infra/`) changes since: Terraform is usually applied by hand, not by the release — flag amber if the release depends on an unapplied change.

Red if a requested component has nothing to ship.

### 3. Migrations and release order

For a component that ships migrations:

```
git diff --name-only <last-tag>..origin/main -- <migrations-dir>/
```

- No already-released migration file was edited (forward-only) — an edit is red.
- Each new migration is compatible with the code version still serving while it runs (expand / contract).
- A destructive step (`DROP`, `TRUNCATE`, `REVOKE`, a `NOT NULL` without a default, a type change) is amber with the file and line — "review carefully"; let the operator judge. Run `/audit/migration-locks` on any that touch a large or hot table.

**Order:** if a client release (web / mobile) depends on new server behaviour or a new migration, the server release must go out and finish first. Say which order to release in.

### 4. Project-specific drift gates

Add the gates this project's release workflows would otherwise fail on later, e.g.:

- **Generated code in sync** — re-run the codegen (row types, API client) and `git diff --stat` the output; a diff is red ("commit the regenerated output before tagging"). If the generator needs a running stack, mark it `⚠ manual` with a copy-paste command instead of spinning one up.
- **Mirrored trees identical** — a byte-identical twin app or vendored copy (`diff -rq <source> <mirror>` empty). Check it on every release, not just the mirror's own: a stale twin fails the next release of the other app.
- **Build artifact builds** — a bundled function or worker the deploy builds; build it here as a pre-flight.

<!-- Adapt: list this project's drift gates, or delete this section if it has none. -->

### 5. Open signals (amber, never blocking)

```
gh issue list --label dependency-audit --state open
gh api repos/{owner}/{repo}/code-scanning/alerts --jq '[.[] | select(.state=="open")] | length'
gh api repos/{owner}/{repo}/dependabot/alerts --jq '[.[] | select(.state=="open")] | length'
```

Non-zero → amber with the title / count. The operator should know a CVE issue is open before releasing.

### 6. Pre-deploy sign-offs (first production release, or a newly gated feature)

Compliance and legal sign-offs gate **prod, not code**: the feature's whole code path is already built behind a fail-closed config gate, and the sign-off is a pre-deploy checklist item. Read the project's pre-deploy checklist (e.g. `docs/legal-status.md`, `docs/security.md` § Known gaps) and list every item marked as blocking go-live, or blocking the gate this release flips on. An open one is red **only for the gate it blocks** — the release can ship with that gate still closed.

### 7. Build the report

```
# Release readiness — <component(s)> — <date>

## Gates

| Gate | Status | Detail |
|---|---|---|
| CI gate green on origin/main | ✓ / ✗ | ... |
| Local main vs origin/main | ✓ / ⚠ | ... |
| <component>: commits since <tag> | n | will deploy: yes / no |
| <component>: migrations | ✓ / ⚠ / ✗ | ... |
| Release order | | server first / either |
| <drift gate> | ✓ / ✗ / ⚠ manual | ... |
| Open signals | ⚠ | ... |
| Pre-deploy sign-offs | ✓ / ✗ | ... |

## Changelog draft (commits since `<last-tag>`)

- abcd123 commit subject
- ...

## Verdict

READY — gh release create <component>@X.Y.Z --target main --title "<Component> X.Y.Z" --generate-notes
or
NOT READY — <the red items>
```

### 8. Hand off

End with the release command(s) for the operator to run, in the order from step 3, and:

> I won't run those — this command is read-only, and cutting a release is your call. The deploy will still wait for the `production` reviewer's approval.

**Do not tag, do not push, do not create a release, do not auto-fix any red gate.** This command is read-only.

## Notes

- The whole thing should take under a minute. If a gate hangs (e.g. `gh` on a slow connection), skip it with a `⚠ skipped — <reason>` row rather than blocking the report.
- This command does NOT replace the release procedure doc (`docs/deployment.md`). It's a pre-flight, not the procedure itself.
