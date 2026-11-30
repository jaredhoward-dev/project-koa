---
description: Polish the UI/UX of a single page, screen, or component to the project's quality bar (docs/design/ or the agent's design language). Delegates to the `ui-polisher` agent (`.claude/agents/design/`); `/polish-ui review <target|diff>` runs the read-only `ui-reviewer` instead, when the project has one.
argument-hint: "[review] <route, screen, component path, or 'diff'>"
---

Polish the UI/UX of `$ARGUMENTS` using the `ui-polisher` agent.

The design agents live in `.claude/agents/design/`. `ui-polisher` edits; `ui-reviewer` (if this project has it) only reports. A project with more than one UI platform may split the polisher per platform (e.g. a web polisher and a mobile polisher) — the dispatch rules below cover that.

<!-- Adapt: name the project's design-language doc (e.g. docs/design/ui-playbook.md) and its platforms in the table below. -->

## Review mode

If `$ARGUMENTS` starts with `review`, don't polish. Resolve the rest of the argument with the rules below (or, for `review diff` / bare `review`, use the working diff; `review <branch>` → that branch against `origin/main`), spawn `ui-reviewer` with "review: <resolved path or 'the working diff'>. Output the format from your spec.", relay its report verbatim (findings ranked by impact), and stop — nothing is edited, nothing to commit. Offer to run the polisher on the Critical findings. Run `/polish-ui review diff` before landing any UI change.

If the project has no `ui-reviewer`, say so and offer `/check` instead.

## Scope by platform

| Platform | Path prefix | Agent | Verification |
| --- | --- | --- | --- |
| Web | `<web-app>/` | `ui-polisher` | type-check + screenshot + affected e2e |
| Mobile (if any) | `<mobile-app>/` | `ui-polisher` (or a mobile polisher) | analyzer + widget / golden test |

Anything else (backend, workers, infra, docs) is out of scope — polish is for user-facing surfaces only. If the project keeps a generated or mirrored copy of a UI tree (a byte-identical twin app, a generated client), **edit the source side only** and let the mirroring agent copy it across in the same commit.

## When to use this command

**Right fit:**

- A page where the hierarchy is muddled — the most important thing isn't at the top, or chrome / boilerplate competes with content for the first viewport; a dashboard that scrolls when it shouldn't.
- An index / list screen that doesn't use the available real estate, where alignment drifts row-to-row, or whose archetype doesn't match its data (a flat list when the data has workflow state → filter-chip buckets; a card grid when it should be a dense table; flat prose where a `<dl>` would surface structure; no master/detail when each item has rich inspection).
- A screen that crowds out its results as data grows, runs out of colours, or doesn't stack on a phone (touch targets ≥ 44px).
- A screen leaking raw ISO dates / `toString()` output, hard-coded colours or spacing instead of design tokens, redundant titles, inline forms that should be modals / sheets, missing search / pagination / refresh on a list that can grow.
- A shared component used in multiple places where consistency across surfaces matters.

**Wrong fit — tell the user and stop:**

- A one-line CSS tweak or a 5-pixel padding change — just edit it.
- A purely functional settings / login / single-form screen with no real-estate or scanability problem, or a detail screen that already has rich UI (worse cost/value than index surfaces).
- A feature request masquerading as polish ("add a chart of volume over time") — plan the content first (a design spec under `docs/design/`).
- A blanket sweep ("polish all the pages") — pick one and tell the user to re-invoke for the next.
- Anything that crosses an invariant — a payment / checkout surface, a paywall or entitlement gate, privacy clipping, an auth or row-level-security path. Those need `/safe-edit`, not polish.

## Resolving the target — and choosing the agent

`$ARGUMENTS` can be:

- A **route slug** (`/settings`, `/reports`) → that route's page file in the web app's router.
- A **file path** → used as-is.
- A **component / widget name** → resolve with `find <app>/ -name "<Name>.<ext>"`.
- A **`mobile:<screen>` shorthand**, if the project has a mobile app → that screen's file.

Dispatch: a resolved path under the web app → the web polisher; under the mobile app → the mobile polisher. A bare name that exists on both platforms → **ask which** with `AskUserQuestion`; don't guess. Empty or "audit" → list one or two candidate index screens per platform with a one-line "why this one matters most right now", and ask the user to pick. Don't blanket-sweep.

## The flow

1. **Pre-flight:**
   - Confirm the target file exists. If not, stop and report.
   - Confirm the type-check passes on the tree before you start — if it already fails, something else is broken; fix that first.
   - For a screenshot-verified platform, confirm the local stack the screenshot needs is reachable (dev server / API health endpoint, seed run at least once). If it isn't, tell the user how to start it and stop. Don't launch a simulator or device yourself; without one, the agent relies on source-level diff and the user's next run.
   - **Pick the screenshot user** before spawning: if the surface is role- or tier-gated (an admin page, a paid-plan feature), use the seeded user whose role/tier unlocks it; otherwise the default seeded user.

2. **Spawn the agent:**

   > "Polish the UI/UX of `<resolved file path>`. Platform: `<web | mobile>`. The user's stated intent was: `<the original argument string>`. (Screenshot user: `<seeded user>`.) Follow your agent spec — audit, plan, edit, verify, report. Do not commit."

   Pass `isolation: "worktree"` when other sessions or agents are working in this checkout. The agent's spec covers the design language, screenshots, type-check and affected test updates. Trust it.

3. **Relay the report.** Surface:
   - The before/after screenshot paths.
   - The files changed (`git diff --stat`, or the worktree branch's commits).
   - Any test / selector updates the agent applied, so the user can sanity-check them.
   - The "nothing lost" check — every control and datum on the old screen still reachable on the new one.
   - The agent's "Notes for the human" section verbatim.

4. **Land it when the user says yes.** Do not pre-stage or pre-commit.
   - Commit path-scoped (`git commit -m "…" -- <paths>`; never `git add -A` — it risks pulling in screenshots or test artifacts) in a worktree cut from `origin/main`, never local `main`. A mirrored twin's files ride in the same commit as their source.
   - Message follows the recent log's style — typically `ui(<scope>): <one-liner>` with a 3–5 line body naming the archetype and patterns applied. No `Co-Authored-By` / generated-by trailer.
   - Push the branch and open a PR; never push `main`.

## Cost reality

This command costs more than a normal edit (a screenshot pass, a full type-check, possibly an affected-test re-run, an agent context). It earns its cost on archetype- or hierarchy-level changes, not padding tweaks.

## What this command does NOT replace

- `/check` for the pre-commit gate (code review + test gaps + doc hygiene).
- `/ux-hunt` and `/a11y-hunt` (interaction and accessibility *defects* found by driving the app), `/persona` (domain users' point of view), `/ux-critique` (a design critique of a flow).
- `/safe-edit` for security-sensitive or invariant-crossing changes.
- `/audit/*` for periodic broad sweeps.

## Tone

Don't narrate the agent's internal steps. The user sees:

- A one-sentence "Resolving target → `<path>` (platform). Spawning the polisher."
- The agent's structured report, relayed.
- A "Want me to land it?" question with the suggested commit message.
