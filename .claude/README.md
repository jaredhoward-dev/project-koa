# .claude/ — Claude Code tooling

Agents, commands, hooks and settings shared by every project started from the `templates` repo's `base` branch. They were derived from real working apps and **generalized with placeholders** (`<payment-processor>`, `<CMS>`, `<email-service>`, `<aws-region>`, `<project>` …).

**They are not accurate for your project out of the box.** Each project re-reads them and replaces placeholder examples with its real services, routes, paths and rules. Treat them as templates of *structure and rigor*. Once adapted, a placeholder or a cited path that doesn't exist is a bug to fix, not a template to fill in.

## How the pieces fit

Work lands one PR at a time, each from its own worktree (`CONTRIBUTING.md` § Git workflow). The tooling follows that lifecycle:

1. **Build**: the session that owns the work does the building, directly or through a workflow command (`/safe-edit`, `/safe-migration`, `/draft`, the hunt loops).
2. **Gate every change**: `/check` runs the engineering agents over the diff before each non-trivial commit.
3. **Sweep periodically**: `/audit/*`, `/persona`, the hunt loops, and `/release-readiness` before a release.

Agents review, audit, or produce one well-defined artefact; there is no hand-off chain between teams. Findings are written to `reviews/` (gitignored), never committed beside code.

## Agents (`agents/`)

Grouped by team, one folder each. Claude Code discovers agents recursively and keys them by the frontmatter `name:`, so the folder is organisation only: an agent is invoked by its `name:`, and two files may never declare the same one. Most are read-only; the exceptions are marked **edits**.

### `engineering/` — the per-change gate

- **`code-reviewer`** — reviews a diff against `CLAUDE.md`, the project invariants and house style. Run by `/check` and `/safe-edit`.
- **`test-gap-checker`** — maps each changed file to the test it should ship with, and the targeted commands to run.
- **`doc-hygiene-checker`** — maps the diff to the docs it invalidated or should create.
- **`migration-coordinator`** — checks one DB migration: numbering against `origin/main`, forward-only, local apply, RLS and grants, build-path parity, types, enum rails, tests, docs. Run by `/safe-migration`.
- **`metrics-reviewer`** — reviews changes to derived numbers: method, units, day boundaries, invariants, parity across ports, honest labelling.
- **`flake-doctor`** — **edits.** Reproduces, classifies and fixes a flaky e2e spec at the source, never by masking it. Run by `/flake-doctor`.

### `design/` — screens

- **`ui-polisher`** — **edits.** Redesigns one screen after reading the project's design-system doc (it carries judgement, not a token list). Run by `/polish-ui`.
- **`ui-reviewer`** — read-only UI review of a diff or screen: nothing lost, money/dates/strings, design system, WCAG 2.2 AA. Run by `/polish-ui review` and `/check` when UI changed.
- **`ux-critic`** — judges one whole surface by walking it as four kinds of user; ten ranked findings. Run by `/ux-critique`.

### `audit/` — periodic sweeps

- **`repo-security-auditor`** — sweep by trust boundary and known bug classes. Its boundary map is rewritten per project. Backs the security audits.
- **`compliance-auditor`** — privacy, data-rights and accessibility, checked against the project's written privacy record (and the record against the code). Backs the privacy and accessibility audits.
- **`infra-auditor`** — Terraform spend and runaway-cost audit with a worst-case monthly table, plus IAM, network, data and observability. Never calls the cloud. Backs `/audit/infra` and `/audit/cost-controls`.
- **`data-architecture-auditor`** — every persistence layer against data-architecture standards (relational schema and client-side stores). Backs `/audit/db-design`, `db-performance`, `migration-locks`.

### `personas/` — bug-hunting points of view

`persona-*` agents (`new-user`, `power-user`, `admin`, `international-user`, `accessibility-user`, `integrator`, `adversary`, `data-subject`), each walking the app as one kind of person and writing a living report to `reviews/<persona>.md`. Stack-agnostic; they discover the app first. Run with `/persona`; the protocol and how to add domain personas are in `personas/README.md`.

### `i18n/` and `legal/`

- **`i18n-translator`** — translates a batch of strings for one locale using `i18n/languages/<tag>.md`; returns JSON, never edits catalogues. **`i18n-checker`** — strictly reviews that batch and pre-checks the i18n guard tests. Each project adds its locale guides from `languages/README.md`.
- **`legal-researcher`** — a pre-counsel memo on one legal question from primary sources, with a confidence level and a concrete fix. Never legal advice; jurisdiction-specific reviewers are per project.

## Commands (`commands/`)

### Gate and workflow

- **`check.md`** — `/check`: pre-commit gate. The three engineering reviewers in parallel, plus `migration-coordinator`, `ui-reviewer` or a domain reviewer when the diff touches their surface. Advisory.
- **`draft.md`** — `/draft [topic]`: one draft PR for an ad hoc testing session; each issue the operator sends is fixed into it as its own commit; `/draft ready` runs the gate, sets a conventional title and marks it ready. Never merges.
- **`issue.md`** / **`fix-issues.md`** — `/issue <n>`: one GitHub issue end to end to a PR. `/fix-issues`: the batch version, one isolated lane and one PR per issue, skipping issues that already have a fixing PR.
- **`safe-edit.md`** — `/safe-edit`: coder ↔ reviewer loop (max two review cycles) for security-sensitive or load-bearing changes.
- **`safe-migration.md`** — `/safe-migration`: DB schema change with `migration-coordinator` in the loop.
- **`polish-ui.md`** — `/polish-ui [review]`: `ui-polisher` on one surface, or `ui-reviewer` in review mode.
- **`release-readiness.md`** — `/release-readiness`: read-only go/no-go per release line against `origin/main`.

### Hunt and fix loops

Each fans out read-only hunters, fixes real findings at the root with a pinning test or guard, and lands through a PR from its own worktree; none pushes `main`.

- **`bug-hunt.md`** — correctness bugs, each proven with a probe, siblings swept.
- **`audit-and-fix.md`** — deep audit of one area, then fix.
- **`ux-hunt.md`** — objective interaction defects (dead ends, URL state, empty/loading/error, double submit, swallowed failures).
- **`a11y-hunt.md`** — WCAG 2.2 AA violations, with computed contrast/size claims.
- **`perf-hunt.md`** — problems a realistic input makes hurt; measured before and after, guarded at two sizes.
- **`coverage-hunt.md`** — backfill tests for behaviour that works but isn't tested.
- **`improve-round.md`** — ship one justified improvement, have it audited, fix the findings, open the PR.
- **`fix-ci.md`** — root-cause and fix a failing CI job; no retry/timeout/skip band-aids.
- **`flake-doctor.md`** — `/flake-doctor <spec>`: triage and source-fix a flaky e2e test.

### Sweeps and generators

- **`ux-critique.md`** — `/ux-critique <surface>`: read-only "would someone enjoy using this?" verdict via `ux-critic`.
- **`persona.md`** — `/persona`: one, several or all personas in parallel, consolidated.
- **`endpoint-inventory.md`** — writes a route inventory (with each route's auth scheme) from the router source; feeds `persona-integrator` and `/audit/auth`.
- **`audit/`** — focused read-only audits; each saves findings to `reviews/audit-<name>.md` and updates it on re-run. `/audit/all` runs the core six (`auth`, `secrets`, `xss`, `deps`, `infra`, `cost-controls`) in parallel; name a group or `everything` for more. The index is `audit/README.md`.
  - Security: `auth`, `secrets`, `xss`, plus `storage`, `llm-endpoint`, `websocket-hub` where the surface exists
  - Data: `db-design`, `db-performance`, `migration-locks`, `schema-drift`
  - Compliance: `gdpr`, `data-export-completeness`, `account-deletion-completeness`, `third-party-data-flows`, `cookie-consent`, `pii-in-logs`, `regional-availability`, `accessibility`
  - Invariants: `architecture-guards`, `layered-resilience`
  - Health: `deps`, `infra`, `cost-controls`, `licenses`, `docs-drift`

## Hooks (`hooks/`, wired in `settings.json`)

- **`git-scope-guard.py`** (PreToolUse on Bash) — keeps concurrent sessions from sweeping up each other's work and keeps `main` PR-only. Denies whole-tree git (`git add -A/-u/.`, bare `git commit`, `commit -a`, `--amend` with staged changes, `reset --hard`, `checkout/restore .`, `git rm .`, `git clean -f`), every `git stash` that writes the stash stack, pushes to `main`/`master` (and bare `git push`, `HEAD`, `--all`, `--mirror`), every force-push form, and a `gh pr create/edit --title` that `pr-title-lint` would fail. Each denial names the scoped alternative. Heredoc bodies are data and are never inspected. Tests: `python3 .claude/hooks/git-scope-guard.test.py`.
- **`security-patterns.sh`** (PostToolUse on Edit/Write/MultiEdit) — grep rules for regressions with a stable textual shape; findings reach the next turn, never block. Base owns the mechanism and one generic rule (`machine-path`). **Project rules, skip globs (byte-exact fixtures) and extra file types go in `hooks/security-patterns.local.sh`**, which base never ships, so a sync can't overwrite them; start from `security-patterns.local.sh.example`. Bypass a line with `noqa: <rule>`. Tests: `bash .claude/hooks/security-patterns.test.sh` (mechanism only; test project rules in a `security-patterns.local.test.sh`).
- **`unmerged-worktree-check.sh`** (SessionStart) — warns when a local branch holds work not on `origin/main` (falling back to local `main`), filtering squash-merged branches by content so landed PRs don't report as stranded. Fail-open and silent when there's nothing to report.

## Settings (`settings.json`)

- **`permissions.allow`** pre-approves safe, high-frequency commands (read-only git and `gh`, `pnpm` check/test/lint/build) so routine work doesn't stall on prompts. Projects add their own toolchain (`pytest`, `ruff`, `flutter test` …).
- **`permissions.deny`** hard-blocks what the guard's parsing might miss: `git commit --no-verify`, force-push in every spelling and position, `git reset --hard`, `sudo`, `rm -rf /`, `curl | sh`.
- **`worktree.baseRef: "fresh"`** — `claude --worktree` branches from `origin/<default>`, never local `HEAD`.
- `settings.local.json` (per-user) is gitignored and never committed.

## Adapting these for a new project

1. Rewrite the trust-boundary map in `agents/audit/repo-security-auditor.md` for the stack's real integrations.
2. Update route tables in `commands/audit/cost-controls.md` and `commands/audit/infra.md` to the real routes and infra files.
3. Replace the `<placeholder>` tokens with real service names so agents stop emitting them in reports.
4. Add stack-specific audits and domain agents (an RLS audit, a mobile-twin parity check, a domain reviewer for the money path or the core engine) in the team folder they belong to; remove audits that don't apply (`cost-controls` on a static site).
5. Add domain personas: copy the closest generic one and follow `personas/README.md` § "Domain packs".
6. Add the project's own test and lint commands to `permissions.allow`.
7. Write the project's pattern rules in `hooks/security-patterns.local.sh`, and fill in `/issue`'s routing table and the risk-model facts in `commands/audit/licenses.md`.

## Adding or changing an agent or command

- Put an agent in the team folder it belongs to; a new team gets a folder once it has a member.
- Name real paths, commands and rules, and cite where each rule lives (`CLAUDE.md` § …, `docs/<file>.md` § …). Point at the doc rather than copying a rule's reasoning into the agent, and don't paste inventories (token lists, route lists) that the agent can read from the tree: transcribed inventories rot silently.
- Say whether it is read-only, and what it writes if not.
- Update this file and any command that invokes it. Moving a file changes only its path, so update path references; `subagent_type` references use `name:` and survive the move.
