---
description: Hunt for interaction/UX defects in the app — dead-ends, broken back/forward + URL-state, missing empty/loading/error states, stale selection, filter/sort inconsistency, keyboard traps. Fixes the objective bugs (with an e2e test), reports the judgment calls. Commits scoped; lands through a PR, never pushes `main`.
argument-hint: "[optional scope — a route or feature, e.g. a list view, a compare/detail flow, a master/detail pane; omit to sweep the main app routes]"
---

Drive the app like a real user and hunt for **interaction defects** — flows that technically render but dead-end, lie, lose state, or strand the user. This is the behaviour-correctness cousin of `/polish-ui` (which redesigns layout to the visual quality bar) and `/persona` (which audits read-only from a role's POV). `/ux-hunt` **lands fixes** for the objective defects and writes up the subjective calls.

`$ARGUMENTS` is an optional scope (a route or feature). If empty, sweep the project's main app routes.

## What counts as a UX *bug* (objective — fix these)

These are the classes that ship broken most often (measured across the estate, destructive-action guards and swallowed failures are the top two):

- **Dead-ends.** A control leaves the user somewhere with no way forward — e.g. a selection card whose dropdowns never populated because the entry path didn't fetch the data, or a modal with no working close.
- **Broken navigation state.** Back/forward, reload, and new-tab must preserve the view. URL-state must round-trip: every filter/sort/selection written to the URL is **restored on load** (and vice-versa), deep-links open the right thing, and a `replaceState` doesn't leave the visible state and the URL disagreeing.
- **State-coercion no-ops.** A "Clear" / "All" / reset that a downstream handler silently coerces back to a default (the control appears to do nothing). The default-vs-truthiness trap: `if (v && v !== def)` drops a legitimate empty selection.
- **Missing or wrong empty / loading / error states.** A list with no rows shows a blank pane instead of an empty state; a filtered-to-zero result shows the global empty instead of a "no matches" state; a failed fetch shows a stuck "Loading…"; a master/detail split leaves a **stale** or **blank-while-results-exist** detail pane when the selection is filtered out.
- **Filter / sort / count inconsistency.** A summary count that disagrees with the rendered rows; a "showing N of M" where M is the paginated count not the full set; an active-tab class that doesn't match the actual filter.
- **Keyboard / focus traps.** A modal that doesn't trap focus or close on Escape; a row-as-button with no keyboard activation; focus lost after an action.
- **Destructive-action surprises.** A delete / remove / leave / discard / disconnect that fires on one tap with **neither** a confirm nor an undo — by far the most common finding, usually on every platform at once. The mirror image counts too: an action carrying **both** a confirm and an undo, or an "undo" that can't actually reverse what was done. The rule is **one guard, chosen by whether the action is honestly reversible**: undoable → defer the server mutation for the undo window (Undo cancels a timer instead of compensating for a completed delete, so it cannot fail), no confirm; not undoable (cascades something the user can't reconstruct, or deletes an authored reusable artefact) → a confirm from the shared dialog component. Also: a click target that does two things at once (row navigates *and* the delete button inside it fires navigation).
- **Swallowed / indistinguishable failures.** An empty `catch`, a `catch` that only logs on a **primary** action, or a data-layer helper that returns `[]` / `null` on error so the UI shows "empty" instead of "failed" with no retry. Root-cause fix: if the helper has one caller, make it throw and let the caller render the error state. *Not a finding:* auxiliary effects (analytics pings, TTS, third-party widgets, platform channels) that are caught and logged on purpose so they can't take down the primary flow — only flag a swallowed error on the user's primary action.
- **Double-submit.** An async action button (save / create / post / join / invite / upload / import / sync) with no in-flight guard and no disabled state → duplicates or a crash. Fix: an early-return while busy + `disabled` on the button.
- **Invalid state transitions offered as controls.** A button that offers a state change the backend's state machine can't make (an "Approve" on an already-paid record, a "Send" on a voided one). The affordance must match what the authoritative transition table allows.
- **Invariant leaks visible in the UI.** A view that renders without auth, shows another tenant's or user's data, displays money float-rounded, or puts PII / account numbers in a URL. If you can see it from the front end it's an objective defect — fix it and flag it to `code-reviewer` / the operator.
- **Hardcoded user-facing strings** that bypass the project's i18n system, and user-supplied strings (names, handles) with no truncation that overflow their container.

## What is NOT in scope (hand off, don't fix here)

- Pure visual layout / spacing / archetype redesign → `/polish-ui`.
- Subjective wording / IA / "should this flow exist" → write it up; don't unilaterally redesign.
- Accessibility conformance depth (contrast ratios, ARIA semantics, tap-target sizes) → `/a11y-hunt` + `/audit/accessibility` + `persona-accessibility-user`.

## Operating rules (non-negotiable — root `CLAUDE.md` guard rails)

- **Reproduce in the running app first.** Confirm the defect against the live stack (bring it up + seed) or a browser-driver snippet before fixing — a UX bug you can't demonstrate is a hypothesis. The fix is proven by an **e2e test that fails on the old behaviour**.
- **Fix the root cause — never mask** (no arbitrary waits/retries to paper over a race; fix the readiness signal). (Rails 5–6.)
- **Reusable components.** Build UI from the project's shared component library and its idioms; don't copy-paste markup. (Rail 9.)
- **Be honest about non-findings.** A sound flow + a new e2e test that locks the good behaviour is a success. (Rail 3.)
- **Docs-as-code; commit scoped, on a PR branch.** (Rails 12; git workflow — fix and test as separate path-scoped commits in a worktree cut from `origin/main`; push the branch and open a PR, never push `main`.)

## Procedure

1. **Resolve scope** → concrete routes/components. Bring the stack up if it isn't (and seed once).
2. **Optionally fan out read-only hunters** for a broad sweep — one `general-purpose` agent per platform / app (web, mobile, …) in a single message, each given the checklist above, told to verify every finding in the code, give exact `file:line`, rank by severity × ease-of-fix-with-test, and **skip areas already fixed in earlier rounds** (list them so they don't re-report), returning the top ~10. Give each lane its own `<scratchpad>/<lane-slug>/` for temp files and have it restore mutated files with `git checkout HEAD -- <path>`, never `.bak` copies. On a multi-platform project, triage into **cross-platform pairs**: before assuming a finding is one-sided, grep the other platform for the sibling and fix both as a matched pair (same UX contract, platform-idiomatic implementation).
3. **Walk the flows like a user.** For each route in scope, exercise: first load (empty + populated), every filter/sort/search (incl. filtered-to-zero), selection + deep-link, back/forward/reload/new-tab, every button/affordance, and the keyboard path. Read the page source to confirm the mechanism behind anything that smells wrong (URL read/write parity, derived count sources, change-handler coercion).
4. **Probe each candidate** with a browser-driver snippet that asserts the broken behaviour — that's your repro and your soon-to-be regression test.
5. **Fix the objective defects** at the root, in shared components where the markup repeats (the shared confirm dialog, not a hand-rolled one). A new user-facing string goes into **every** locale the i18n system carries — read the locale directory, don't assume a count.
6. **Lock with a test** — e2e for a web path (intercept the request and fulfil it with a 500 to force a failure path; assert cancel-keeps / confirm-removes for a confirm), a widget/component test for a mobile one. Read-only assertions where possible so they're parallel-safe; wait on real signals, never sleeps. The test must fail on the old behaviour, and cover the case that *was* broken (the failure path, the second rapid tap, the empty state), not just the happy path. Every defect fixed in the round gets its test, including ones found incidentally. **When you add a confirm to an action, the existing tests that assumed an immediate delete will break** — update them to step through the dialog in the same commit.
7. **Verify:** the frontend type/lint gate + the new specs + the nearby existing specs for that route (report counts). For load-bearing flows (auth walls, tenant/access scoping, gate signals surfaced in UI) run the `code-reviewer` agent.
8. **Commit** fix + tests scoped; push the branch and open a PR, **never push `main`**. Write up the subjective/out-of-scope findings for the operator.

## Report

```
## /ux-hunt — <scope>

**Flows walked:** <routes/features exercised>

**Defects fixed:**
- <route> — <what stranded/confused the user> → <fix> | repro+test: <spec (e2e)>
- … (or "none objective; behaviour was sound")

**Reported (judgment calls / out of scope):** <subjective findings + where they belong (/polish-ui, /a11y-hunt, /persona) — or "none">

**Verification:** <frontend gate; new specs N/N; nearby specs N/N; review verdict if run>

**Commits:** <hash + subject>

**PR:** <url>
```

## Tone

Lead with what was broken for the user and how it's fixed. Don't redesign on a whim — fix the defects, route the opinions to the operator.
