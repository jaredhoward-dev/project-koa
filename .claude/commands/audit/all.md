---
description: Run the core audit sweep — auth + secrets + xss + deps + infra + cost-controls — in parallel, or a named family (data, compliance, invariants) or everything
argument-hint: "[security|deps|infra|cost|data|compliance|invariants|everything] (optional area filter)"
---

Run the project's audit sweep. By default, runs the **core** set; with an argument, runs the named family.

## Areas

Core (the default — run before every release):

- **security** — `audit/auth`, `audit/secrets`, `audit/xss`
- **deps** — `audit/deps`
- **infra** — `audit/infra`
- **cost** — `audit/cost-controls`

Opt-in families (named explicitly, or all of them via `everything`):

- **data** — `audit/db-design`, `audit/db-performance`, `audit/migration-locks`, `audit/schema-drift`, `audit/storage`
- **compliance** — `audit/gdpr`, `audit/data-export-completeness`, `audit/account-deletion-completeness`, `audit/third-party-data-flows`, `audit/cookie-consent`, `audit/pii-in-logs`, `audit/regional-availability`, `audit/accessibility`
- **invariants** — `audit/architecture-guards`, `audit/layered-resilience`
- Stack-specific audits — `audit/llm-endpoint`, `audit/websocket-hub` — only when the project has that surface; plus any project-added `audit/*.md`.

Discover the live list with `ls .claude/commands/audit/*.md` before dispatching, so a project's own audits (and ones added since this file was written) aren't missed. `everything` is a lot of agents in one burst — prefer a family, or the targeted command, unless this is release prep or a periodic drift check.

## Procedure

1. **Decide which audits to run** from `$ARGUMENTS`: none → the six core audits; `security` / `deps` / `infra` / `cost` → that core subset; `data` / `compliance` / `invariants` → that family; `everything` → every audit that applies to this project's stack.
2. **Spawn one agent per audit, in parallel** — all dispatches in a single message. Use the agent each command's `## Delegate to` section names, and pass that section's quoted sentence as the prompt's first line with the command body as the full instruction:
   - `repo-security-auditor` — auth, secrets, xss, storage, llm-endpoint, websocket-hub (and infra, if the command says so).
   - `compliance-auditor` — the compliance family.
   - `general-purpose` — deps, infra, cost-controls, the data family, the invariants family (or a specialist auditor agent if the project has one).
   Each agent already carries the project's trust boundaries — don't re-explain the stack. Give each its own `<scratchpad>/<audit-name>/` for temp files (the scratchpad is shared by every lane, even worktree-isolated ones).
3. **Consolidate findings** into one report grouped by severity (Critical / High / Medium / Low), then by audit area. For each finding: `file:line`, what's wrong, the audit(s) that found it. Several audits overlap at the edges by design (gdpr names the DSAR machinery the completeness audits walk; llm-endpoint and third-party-data-flows both touch model providers; db-design and db-performance both flag hot-FK indexes) — **deduplicate**: one finding, listing every audit that surfaced it. Put cost-controls' worst-case table at the top, and carry third-party-data-flows' sub-processor table through as a table rather than flattening it into bullets.
4. **Recommend a fix order**, but don't apply fixes without explicit confirmation. Critical / High are "fix before next deploy"; Medium / Low can be batched. Fix-side loops: `/a11y-hunt` for accessibility findings, `/perf-hunt` for db-performance, `/bug-hunt` / `/audit-and-fix` / `/issue` for correctness findings.

## Output shape

```
# Audit report — <date>   areas: <…>

## Critical (N)
- [audit/<area>] file:line — <one-line>
- ...

## High (N)
- ...

## Medium (N)
- ...

## Low (N)
- ...

## Clean (no findings)
- [audit/<area>] no issues

## Recommended order
1. ...
2. ...
```

## Notes

- This is read-only. Each sub-audit is read-only by default; each persists its own findings file under `reviews/` (see the README).
- The report is the deliverable; do not edit code based on findings without asking the user first. Fixes land one path-scoped commit per finding on a PR branch.
- If an audit finds no issues, list it under `## Clean` — easier to spot a regression on the next run.
- For narrow changes (just one route, just the dependencies, just a migration), run the targeted command directly — the full sweep is parallel but still slow, because each sub-audit walks a large surface.
