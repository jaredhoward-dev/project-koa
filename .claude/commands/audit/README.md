# Audit commands

Project-curated slash commands for periodic, read-only sweeps — security, data, compliance, invariants, dependency health, infra and spend. Each reports findings; none applies fixes without explicit confirmation.

Invoke from a Claude Code session as `/audit/<name>`.

These ship as **stack-agnostic starting points**. Adapt each to the project (the `<!-- Adapt: … -->` markers say where), delete the ones whose surface the project doesn't have, and add project-specific audits beside them (e.g. row-level-security policies, a money path, webhooks, a paywall, twin-app parity, a metadata-key registry) — write the checklist as `.claude/commands/audit/<area>.md` and give it a `## Delegate to` section.

## Index

### Security (`repo-security-auditor`)

| Command | What it checks |
|---|---|
| [/audit/auth](auth.md) | Route gating and the tested public allowlist, tenant-context discipline, ownership on path-param / file-key handlers, token-verification chokepoint, role gates, webhook signatures |
| [/audit/secrets](secrets.md) | Secrets on the wrong side of the client/server or repo/secret-store boundary, hardcoded fallbacks, git history, workflow credentials |
| [/audit/xss](xss.md) | Untrusted text becoming markup, CSS, a URL, a CSV cell, a chat-app message or an email body |
| [/audit/storage](storage.md) | Object-storage rules vs row-level intent, tenant scoping, path guessability, signed URLs, upload validation |
| [/audit/llm-endpoint](llm-endpoint.md) | Every LLM surface — cost ceilings, prompt injection (incl. from processed documents), tool scoping, PII in prompts |
| [/audit/websocket-hub](websocket-hub.md) | A WebSocket / pub-sub hub — auth per operation, fail-closed defaults, resource bounds, token-in-URL logs |

### Data (`general-purpose`, or a data-architecture auditor if the project has one)

| Command | What it checks |
|---|---|
| [/audit/db-design](db-design.md) | Professional data-architecture standards across the relational backend and any client-side stores |
| [/audit/db-performance](db-performance.md) | Missing / redundant / unused indexes, composite ordering, N+1 shapes, seq-scan-at-scale |
| [/audit/migration-locks](migration-locks.md) | Online-DDL safety — which migrations take blocking locks or rewrite a table against populated prod |
| [/audit/schema-drift](schema-drift.md) | Generated / hand-synced types vs migrations; CHECK ↔ client enum/union lockstep |

### Compliance (`compliance-auditor`)

| Command | What it checks |
|---|---|
| [/audit/gdpr](gdpr.md) | Controller vs processor, lawful basis, consent, DSAR, erasure-vs-immutability, retention, transfers, residency, breach plan |
| [/audit/data-export-completeness](data-export-completeness.md) | The DSAR export reaches every personal-data field across every store — and nothing that's someone else's |
| [/audit/account-deletion-completeness](account-deletion-completeness.md) | Erasure clears every row, free-text mention, session, stored object and third-party copy; what survives is non-PII and documented |
| [/audit/third-party-data-flows](third-party-data-flows.md) | Every outbound personal-data hop as a sub-processor table, or drift against the existing register |
| [/audit/cookie-consent](cookie-consent.md) | Nothing non-essential before consent; a banner gates what it claims, or "no banner needed" still holds |
| [/audit/pii-in-logs](pii-in-logs.md) | PII, location, health data or secrets in logs, error bodies, or an external error sink |
| [/audit/regional-availability](regional-availability.md) | Where the product can honestly be used vs where signup lets people in — payments, providers, regulated features, locale defaults |
| [/audit/accessibility](accessibility.md) | WCAG 2.2 AA / EAA / ADA across every shipped surface; published conformance claims still hold |

### Invariants (`general-purpose`)

| Command | What it checks |
|---|---|
| [/audit/architecture-guards](architecture-guards.md) | Run every source-level guard suite, summarise failures with each guard's reason, list unguarded invariants |
| [/audit/layered-resilience](layered-resilience.md) | An auxiliary-effect failure can never break or freeze the critical flow's core layers |

### Health (`general-purpose`)

| Command | What it checks |
|---|---|
| [/audit/deps](deps.md) | Vulnerabilities per ecosystem, Dependabot coverage, lockfile sync, action SHA pinning, runtime-version agreement, image digests |
| [/audit/infra](infra.md) | Terraform + deploy pipeline — OIDC least-privilege, workflow gates, S3/CloudFront/Lambda/KMS, asserted controls, cost + DR, docs drift |
| [/audit/cost-controls](cost-controls.md) | Worst-case monthly ceiling, per-user and global caps, loops / retry storms / fan-out, provider console caps, budgets |
| [/audit/licenses](licenses.md) | Dependency licence inventory (what ships vs build-only), copyleft / unknown / missing attribution, third-party data terms and attribution, copied-code headers |
| [/audit/docs-drift](docs-drift.md) | `README.md`, `CLAUDE.md`, `docs/STACK.md`, `docs/*`, `.claude/` listings against the code, scripts, workflows and Terraform. Delegates to the read-only `Explore` agent; the invoking session writes the report |

### Dispatcher

| Command | What it does |
|---|---|
| [/audit/all](all.md) | The core sweep (auth, secrets, xss, deps, infra, cost-controls) in parallel with one consolidated report. Optional arg: `security` / `deps` / `infra` / `cost` / `data` / `compliance` / `invariants` / `everything`. |

### Fix-side counterparts

The audits are read-only reporters. Where a fix loop exists, hand findings to it rather than patching inside the audit:

| Reporter | Fix loop |
|---|---|
| `/audit/accessibility` | [/a11y-hunt](../a11y-hunt.md) — computes each claim, fixes at the shared token, lands a guard in the same commit |
| `/audit/db-performance` | [/perf-hunt](../perf-hunt.md) — measures before and after, fixes the root cause, guards the bounded shape |
| `/audit/migration-locks`, `/audit/schema-drift` | [/safe-migration](../safe-migration.md) — lands the forward migration with `migration-coordinator` in the loop |
| any correctness finding | [/bug-hunt](../bug-hunt.md), [/audit-and-fix](../audit-and-fix.md), [/issue](../issue.md) |

## Conventions

- Every audit is **read-only by default**. The deliverable is a findings report, not a diff.
- Findings are grouped by severity: **Critical / High / Medium / Low**, then a **Clean** list (so the next run can diff against it).
- Each command is a **self-contained prompt** — runnable from a fresh session with no prior context — and names its agent in a `## Delegate to` section. Don't guess the agent.
- Cross-references: findings tie back to the project invariants in the root `CLAUDE.md`, the decisions log, and the risk register in `docs/security.md`.
- **Never paste a secret or a captured personal-data value into a report** — identify by name and location.

## Where findings go

Each audit persists its findings to `reviews/audit-<name>.md` (gitignored working notes — see `reviews/README.md`), not only to chat: one finding per entry with a `[ ]` status box, grouped by severity. A re-run **updates the file in place** — `[x]` for resolved (with the fix commit), `[~]` for deferred (with the reason) — rather than overwriting. When you fix a finding, flip its box in the same commit as the fix. Delete a `reviews/` file once it's spent or stale. Writing that one findings file is each audit's only allowed write.

## Agent delegation

- **`repo-security-auditor`** (`.claude/agents/audit/`) for the security family. It carries the project's trust boundaries and audit-area routing, so a `/audit/<name>` invocation runs without re-reading them.
- **`compliance-auditor`** (`.claude/agents/audit/`) for the compliance family. It carries the personal-data map, the DSAR export / erasure paths and the sub-processor register.
- **`general-purpose`** for the data, invariants and health families — they cross-cut code + IaC + docs and are mostly running tools and reading output. A project that grows a specialist (a data-architecture auditor, an infra auditor) points those commands' `## Delegate to` at it.

Both auditor agents are written against *this* repo once adapted. If one starts describing a stack that isn't here, it has been overwritten by a scaffolding sync — fix the agent, don't work around it.

`/audit/all` spawns one agent per audit in parallel.

## Diff-time enforcement (complementary)

For per-change enforcement, as opposed to periodic broad sweeps:

- [/check](../check.md) — pre-commit gate: `code-reviewer` + `test-gap-checker` + `doc-hygiene-checker` in parallel against the working diff, plus conditional domain reviewers.
- [/safe-edit](../safe-edit.md) — coder ↔ reviewer loop for non-trivial changes (~2-3x cost; security-sensitive, migration or money-path work).
- [/safe-migration](../safe-migration.md) — per-migration workflow with `migration-coordinator`.
- [/release-readiness](../release-readiness.md) — pre-release gate (CI on origin/main, per-component deltas, migrations and order, open audit signals, sign-offs).

## When to run

- **Before a release** — `/audit/all` once, fix Critical / High before tagging. Then `/release-readiness`.
- **Before opening signup to a new country / region** — `/audit/all compliance`; fix every Critical / High first.
- **After adding a route, role or policy** — `/audit/auth`.
- **After a new migration** — `/audit/schema-drift` + `/audit/migration-locks` (before applying to prod); plus `/audit/data-export-completeness` + `/audit/account-deletion-completeness` if it touches personal data; plus `/audit/db-performance` if it adds an index or a hot query path.
- **After adding a third-party SDK or API call** — `/audit/third-party-data-flows` + `/audit/cookie-consent` + `/audit/secrets`.
- **After adding a server route, job handler, or new logging** — `/audit/pii-in-logs`.
- **After touching an LLM prompt, tool or adapter** — `/audit/llm-endpoint`.
- **After adding an upload path or bucket** — `/audit/storage`.
- **After bumping a dependency major or adding a dependency** — `/audit/deps` + `/audit/secrets`.
- **After editing anything under `infra/`** — `/audit/infra` (and `/audit/cost-controls`) before `terraform apply`.
- **After a sweeping refactor** — `/audit/architecture-guards` + `/audit/schema-drift`.
- **Periodically (monthly)** — `/audit/all` to catch slow-moving drift. The scheduled `audit.yml` workflow covers the JS dependency audit weekly; `/audit/all` adds the rest.
