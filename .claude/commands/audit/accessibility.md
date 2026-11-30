---
description: WCAG 2.2 AA + EU EAA + ADA pass on every surface the project ships (web, mobile, watch) — and a check that published conformance claims still hold
---

Audit accessibility across every user-facing surface. EU EAA in force from 2025-06-28 made WCAG 2.2 AA a legal requirement for consumer apps sold in the EU.

## Goal

EAA + ADA + state laws (Colorado Privacy Act §6-1-1305, NY Human Rights Law §296) all converge on WCAG 2.2 AA. The audit's job is to find every place we miss the bar — and, just as importantly, every place a **claim already published** no longer holds. If the project ships a conformance statement, a VPAT / ACR, or a screen-reader checklist, a regression against it outranks a new nice-to-have: that claim is what a procurement reviewer relies on.

**Surfaces.** Audit only the surfaces the project actually ships (drop the sections below that don't apply). Note distinct **audiences** too: an external-user surface (a public signup, a supplier / customer portal people are forced to use) carries more legal weight than an internal staff tool, because those users have no alternative.

## What to check

### Web (SvelteKit)

1. **Semantic HTML.** `<button>` vs `<div onClick>`. Every interactive icon-only button needs `aria-label` or visually-hidden text. Walk the shared component library first — a defect in a shared button, badge, modal or search box ships on every route at once, and so does its fix — then the routes.
2. **Focus management.** Modals trap focus inside the dialog and restore on close — ideally one shared focus-trap owner; flag any dialog that hand-rolls its own. `:focus-visible` ring on every focusable. `tabindex="-1"` on non-interactive elements only.
3. **Colour contrast.** ≥ 4.5:1 on text, ≥ 3:1 on UI components and focus indicators. Resolve CSS custom properties / theme tokens to real values **before** computing, and check dark + light themes both. A token that exists because another failed AA (an `--accent-strong` for text) is a recurring regression site: new call sites reach for the weaker one.
   - **White-label theming is a live contrast risk.** If tenants set brand colours, the API usually validates hex *shape*, not contrast. Report whether anything warns, clamps or documents that — highest severity on external-user surfaces.
4. **Keyboard nav.** Every flow completable without a pointer: bulk selection, drag-to-reorder (needs per-item move controls), tap-to-place on a map or canvas, every table's sort and filter.
5. **Form labels.** Every input has a `<label>` (visible or `aria-labelledby`), and every validation error is programmatically associated with its field (`aria-describedby`), not merely adjacent to it.
6. **Live regions.** Toasts need `role="status"` / `aria-live="polite"`; errors `aria-live="assertive"`. Async completions matter most — a background job finishing, a status transition: a state change nobody announces is invisible to a screen-reader user.
7. **Skip link.** `skip to main content` at top of `+layout.svelte`.
8. **Motion-reduce.** `@media (prefers-reduced-motion: reduce)` honoured by every animation, celebration effect and transition.
9. **Headings.** One `<h1>` per page; descending order without skips.
10. **Maps, charts and figures.** Maps need at minimum a "view as list" alternative. Charts must not carry meaning by colour alone (1.4.1) and need a text or table alternative.
10a. **Reflow + text scale (1.4.4 / 1.4.10).** No loss of content or function at 200% text or 320 CSS px; dense tables scroll in their own container rather than the page scrolling horizontally.

### Mobile (if the project has a mobile target)

11. **Semantics widgets.** Every `IconButton`, gesture detector, custom-painted tappable needs a `Semantics(label: ..., button: true, ...)` wrapper.
12. **Screen-reader labels** on every icon-only action — primary controls, card grids, mode toggles.
13. **Dynamic type.** `MediaQuery.textScaler` respected — text doesn't overflow at 200%.
14. **Colour contrast.** Same bar as web.
15. **Touch targets.** ≥ 44×44 (Apple HIG) / 48×48 dp (Material); the WCAG 2.5.8 floor is 24×24.
16. **Live regions.** `SemanticsService.announce(...)` for state changes the user is waiting for.
17. **Reduce motion.** `MediaQuery.disableAnimations`.

### Wear OS (Compose-for-Wear, if shipped)

18. **TalkBack.** Every action reachable + announced. Compose has `Modifier.semantics` — verify usage.
19. **Glanceability.** Font size, contrast, in cold/wet conditions (white/red/green/blue legibility).
20. **Max-font.** Compliant with the platform user-font-size setting.

### Apple Watch (SwiftUI, if shipped)

21. **VoiceOver.** `.accessibilityLabel`, `.accessibilityHint`, `.accessibilityAddTraits(.isButton)`.
22. **Dynamic Type.** SwiftUI inherits this when using built-in text styles.
23. **Reduce Motion.** `@Environment(\.accessibilityReduceMotion)`.

### The guards

24. Confirm the automated guards still exist and run (an axe-core e2e suite, reflow / focus-trap specs, a mobile accessibility-guideline widget test, contrast-guard tests). A violation one of them should already catch is a **guard** finding — the guard is broken or its assertion was loosened — not a new discovery. Never report "loosen the assertion" as a fix.

## Report

- **Critical** — flow is unreachable without sight or without pointer (image-only signup, modal that traps focus on the close button).
- **High** — WCAG 2.2 AA fail that's clearly testable (computed contrast < 4.5:1, missing accessible name, no keyboard path), **or** a published conformance claim that no longer holds.
- **Medium** — best practice gap (no skip link, headings out of order, missing live region on a toast).
- **Low** — polish (focus ring style, motion-reduce on non-critical animation).

For each: file/line, the success criterion by number and name (e.g. 2.4.7 Focus Visible, 1.4.3 Contrast (Minimum)), the **computed** value versus the threshold — never an eyeballed one — the fix, and which surfaces share the defect.

End with a **clean** list of surfaces you confirmed pass.

## After the report

This command is read-only. `/a11y-hunt` is the fix loop — it re-computes each claim, fixes the root cause at the shared token or component, and lands a guard in the same commit. Hand it the findings rather than patching here.

## Delegate to

Use the `compliance-auditor` agent: `"Audit accessibility across every shipped surface per WCAG 2.2 AA / EU EAA / ADA, including external-user surfaces and any white-label theming path, and check published conformance claims still hold."`

`persona-accessibility-user` is the complementary narrative walkthrough — run it for the human-impact framing rather than the criterion-by-criterion sweep.

Read-only. Findings only.

## Output → `reviews/`

Persist the findings to `reviews/audit-accessibility.md` (gitignored working notes — see `reviews/README.md`), not only to chat: one finding per entry with a `[ ]` status box, grouped by severity. If the file already exists from a prior run, update it in place — `[x]` resolved (with the fix commit), `[~]` deferred (with the reason) — rather than overwriting. The audit is otherwise read-only on the codebase; writing this one findings file is the allowed exception.
