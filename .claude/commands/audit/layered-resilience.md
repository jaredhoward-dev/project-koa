---
description: Verify the layered-resilience contract on the app's critical flow — a failure in an auxiliary effect (analytics, TTS, haptics, a network ping, a third-party widget) can never break or freeze the core layers beneath it
---

Verify that the product's **critical flow** keeps working when anything optional around it fails.

## What this is

Most products have one flow where "the basics always work" is the contract: recording an activity, taking a payment, saving a draft, capturing a photo, submitting a form offline. Around that core sit auxiliary effects — analytics, text-to-speech, haptics, live-sharing pings, sync triggers, platform channels, map / chart widgets, share-sheet capture — any of which can throw on an unusual device, input or network.

The contract, as a layer table (adapt the layers to the flow):

| Layer | Example | Must survive failure of |
|---|---|---|
| L0 | clock / local state / the user's input | everything above |
| L1 | core measurement or core write (local persistence) | L2–L4 |
| L2 | primary visualisation (map, chart) | L3–L4 |
| L3 | overlays, enrichment | L4 |
| L4 | auxiliary effects (TTS, haptics, analytics, network pings, share) | — |

Each auxiliary effect is wrapped in **its own** `try / catch` that logs. The rules: **never widen to a single outer catch** (one failure then skips every sibling), **never swallow silently** (a permanently-broken effect goes unnoticed), and **never let an auxiliary failure cancel a core state update**.

<!-- Adapt: name the critical flow, its files, and the project's layer table (conventions doc). -->

## What to check

1. **Existing guards first.** Some of this may already be test-enforced (an architecture-guard test asserting the hot handler has no direct re-render, or that effect calls are individually wrapped). Run them; new effects added since may not be covered — see `/audit/architecture-guards`.
2. **Inventory the auxiliary effects** reachable from the critical flow's screen / handler and everything it imports: TTS, haptics, platform-channel calls, network pings (live broadcast, sync triggers, profile updates), analytics events, third-party widgets that can throw on odd input, share / capture.
3. **Per-effect contract.** Each in its own `try { … } catch (e) { log(…) }`. The catch must not swallow silently (`catch (_) {}`), must not re-throw into the core handler, and must not skip the surrounding core update.
4. **The hot path.** In a per-tick / per-event handler (a sensor callback, a stream listener), confirm effects are individually wrapped there too and nothing widens to one outer catch around the whole tick.
5. **Async effects.** A fire-and-forget future / promise with no error handler becomes an unhandled rejection that some runtimes treat as fatal. Each needs its own `.catch` / `catchError`.
6. **Error boundaries.** A rendering failure in an auxiliary widget is contained (an error boundary / `ErrorWidget.builder`) rather than taking down the screen that hosts the core flow.
7. **Web and other platforms.** The same contract on every platform the flow ships on, even if looser.

**Not a finding:** an auxiliary effect caught and logged *by design* — that's the contract working. `/ux-hunt` treats it the same way: only a swallowed error on the user's **primary** action is a defect.

## Report

- **High** — an auxiliary failure can crash, freeze, or cancel a core layer's update.
- **Medium** — a silent swallow that masks a regression (the effect fails every time and nobody would know); a single outer catch spanning several effects.
- **Low** — an effect with no wrap on a path that genuinely can't throw (document why).

For each: the effect's `file:line`, the missing or incorrect wrap, and the layer it could break.

## Useful starting points

- The conventions doc's layered-resilience section and the critical flow's feature doc
- The critical flow's screen / handler and the architecture-guard tests that cover it

## Delegate to

Use a `general-purpose` agent with this file as the prompt body.

Read-only on the codebase.

## Output → `reviews/`

Persist the findings to `reviews/audit-layered-resilience.md` (gitignored working notes — see `reviews/README.md`), not only to chat: one finding per entry with a `[ ]` status box, grouped by severity. If the file already exists from a prior run, update it in place — `[x]` resolved (with the fix commit), `[~]` deferred (with the reason) — rather than overwriting. The audit is otherwise read-only on the codebase; writing this one findings file is the allowed exception.
