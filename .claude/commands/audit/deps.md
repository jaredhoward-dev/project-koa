---
description: Cross-ecosystem dependency audit — vulnerability sweep per manifest/lockfile, Dependabot coverage, lockfile-sync, GitHub Actions SHA pinning, runtime-version agreement, base-image digests
---

Sweep dependencies across every ecosystem the repo ships for known CVEs and version drift; verify Dependabot covers every ecosystem, and that CI workflow pins aren't a supply-chain risk.

## What this is

Most repos are several ecosystems, not one — a JS-only sweep misses most of the attack surface. Start by enumerating every manifest + lockfile pair (and where each lockfile actually lives — it isn't always the repo root):

| Ecosystem | Typical manifests / lockfiles | Vulnerability tool |
|---|---|---|
| npm / pnpm / yarn | `package.json` + `pnpm-lock.yaml` / `package-lock.json` | `pnpm audit` / `npm audit` |
| Python | `pyproject.toml` / `requirements*.in` + a compiled lock | `pip-audit -r <lock>` |
| Dart / Flutter | `pubspec.yaml` + `pubspec.lock` | `flutter pub outdated`, `dart pub audit` if available |
| Go | `go.mod` + `go.sum` | `govulncheck ./...`, `go list -m -u all` |
| Rust | `Cargo.toml` + `Cargo.lock` | `cargo audit` |
| Deno | URL / `npm:` imports (often no lockfile) | grep for unpinned imports |
| Native mobile / watch | Gradle, SwiftPM `Package.resolved` | version check |
| Terraform | provider / module blocks | version check vs current releases |
| Docker | `FROM` lines | digest pinning |
| GitHub Actions | `.github/workflows/*.yml` `uses:` | SHA pinning |

<!-- Adapt: replace the table with this repo's real workspaces and lockfile paths. -->

The scheduled `audit.yml` workflow runs the JS audit weekly and files an issue on findings. This command does that sweep on demand **plus** what the scheduled job doesn't cover: the other ecosystems, Dependabot config drift, and workflow pinning.

## What to check

1. **Per-ecosystem vulnerability sweep.** Run the tool for each manifest (moderate and above). For each finding: package, version, CVE, fix version, **which lockfile pins it**, and whether it's on a **runtime** path (the deployed server image, the shipped bundle, the mobile app) or dev-only. A universal / cross-platform lock may pin a package for a platform this deployment never runs — say so rather than inflating severity. Unpinned URL imports (`https://deno.land/x/foo/mod.ts` with no `@x.y.z`) are findings in their own right.

2. **Open audit issue.** `gh issue list --label dependency-audit --state open`. If one exists, surface its title and confirm whether today's findings match — a stale open issue that no longer reproduces is itself a finding.

3. **Dependabot coverage.** Read `.github/dependabot.yml`.
   - Every directory that ships a manifest has an entry for its ecosystem (`npm`, `pip`, `pub`, `gomod`, `cargo`, `gradle`, `docker`, `docker-compose`, `terraform`), plus `github-actions` at `/`. A new workspace or ecosystem added since the last run without an entry is a gap.
   - No entry for a directory whose manifest has nothing to bump (e.g. a root `package.json` that holds only scripts).
   - Weekly schedule; grouping reduces churn without hiding a security bump inside a 30-package group.

4. **Lockfile sync (only where Dependabot can't rewrite the lockfile).** Dependabot updates the lockfile itself in the ordinary case. Where it can't — a pnpm project that isn't a workspace member inside a repo with a root `pnpm-workspace.yaml`; a Python lock compiled from `pyproject.toml` that Dependabot's pip-compile support doesn't recognise — every Dependabot PR lands half-applied and the frozen-lockfile install fails. Check a recent Dependabot PR's changed files: lockfile present → no sync needed, and an unneeded `dependabot-lockfile.yml` is Low. Manifest only → verify:
   - `.github/workflows/dependabot-lockfile.yml` exists and has a regenerate leg per affected lockfile, each in the right working directory (the base template assumes a single root `pnpm-lock.yaml`; a repo with more must extend it).
   - The regenerate job holds **no** secret (`persist-credentials: false`); only the separate push job touches the PAT, and it never checks out the PR head.
   - It uses `DEPENDABOT_LOCKFILE_PAT` from the **Dependabot** secrets store (Dependabot PRs can't read the Actions store), not `GITHUB_TOKEN` (pushes with it don't retrigger CI). An expired or missing PAT silently piles up unmerged PRs — High.
   - A drift guard (a test that fails when the lock is out of sync with its manifest) makes the gap loud rather than silent.

5. **GitHub Actions pinning.** Grep `.github/workflows/` for `uses: <action>@<ref>`.
   - Every third-party action is a full **commit SHA** with the version in a trailing comment (`@<sha> # v4.2.1`); the Scorecard workflow grades exactly this.
   - A floating ref (`@main`, `@v6`) on any workflow that touches `${{ secrets.* }}` or deploys is High (deploy, terraform, release, the lockfile bot, `claude.yml`).
   - Pins must not silently go **backwards**: a sync from the template repo can downgrade a SHA (checkout v5 → v4) while looking like a routine diff.

6. **Version-floor and override hygiene.** For each manual pin, constraint, or package-manager override (`pnpm.overrides`, `resolutions`, Python floors): still needed (has upstream shipped the fix)? Range tight (`^0.7.0`, not `>=0.7.0`)? A comment or commit naming the CVE or bug it exists for?

7. **Runtime versions agree across the repo.** The Node / Python / Dart / Go version in CI (`setup-node`, `setup-python`), the manifest's `engines` / `requires-python` / SDK constraint, the version the lock was compiled for, the Dockerfile base, and the serverless runtime in IaC (e.g. a Lambda `nodejs22.x`, and whether it's near deprecation). A mismatch is how a lock resolves for an interpreter nobody runs.

8. **Base-image digests.** Dockerfiles pin `FROM` by digest, and a Dependabot `docker` entry keeps those digests fresh.

## Report

- **Critical** — a known-exploited CVE on a runtime path.
- **High** — a CVE with a fix available; a floating action ref on a secret-bearing or deploying workflow; an ecosystem with no Dependabot coverage at all; an expired or missing lockfile-sync PAT where the sync is needed.
- **Medium** — overdue drift with no CVE; a loose constraint or override; a runtime-version mismatch between repo, CI, image and IaC.
- **Low** — undocumented pin, floating ref on a low-stakes workflow, grouping that could be tightened, a lockfile-sync workflow the repo doesn't need.

For each finding: package + version + advisory link + the file to change + the exact upgrade or override command.

## Useful starting points

- Every manifest + lockfile from the table above
- `.github/dependabot.yml`, `.github/workflows/{audit,ci,scorecard,dependabot-lockfile}.yml`
- IaC runtime declarations (e.g. `infra/*.tf` Lambda runtimes) and Dockerfiles
- The latest `audit.yml` run for the current findings set
- The area `CLAUDE.md` that documents how each lock is compiled

## Delegate to

Use a `general-purpose` agent — the work is mostly running each tool in turn and reading the output. Pass this file as the prompt body.

Read-only audit. Recommend upgrades; don't apply them without instruction (a major bump is its own conversation).

## Output → `reviews/`

Persist the findings to `reviews/audit-deps.md` (gitignored working notes — see `reviews/README.md`), not only to chat: one finding per entry with a `[ ]` status box, grouped by severity. If the file already exists from a prior run, update it in place — `[x]` resolved (with the fix commit), `[~]` deferred (with the reason) — rather than overwriting. The audit is otherwise read-only on the codebase; writing this one findings file is the allowed exception.
