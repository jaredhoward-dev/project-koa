---
description: Judge whether a surface is something people will enjoy using — web, mobile, or both in parallel — via the read-only `ux-critic` agent. Reports a ranked verdict; never edits.
argument-hint: <surface> [web|mobile|both]
---

Critique the UX of `$ARGUMENTS` with the `ux-critic` agent (`.claude/agents/design/ux-critic.md`). **Read-only** — this command reports; it doesn't change code.

Use it when the question is *"is this good to use?"* rather than *"is this screen well laid out?"* or *"does it contain a known anti-pattern?"* A surface can pass `/polish-ui`, `/ux-hunt` and `/a11y-hunt` and still be tiring, because what makes a product enjoyable isn't a property of any single screen — it's the flow across a few of them, the number of decisions asked of the user, how the product talks, and whether it remembers what they just did.

## Which tool for which question

| Question | Tool |
| --- | --- |
| Is **this screen** well composed? | `/polish-ui` |
| Does this surface hold a **known anti-pattern** (dead end, double submit, no confirm)? | `/ux-hunt` |
| Does it clear **WCAG 2.2 AA**, measured? | `/a11y-hunt` |
| How does it look to a **specific kind of user** (admin, new user, integrator)? | `/persona` |
| Would someone **enjoy using** this? | **this command** |

## Resolving the target

`$ARGUMENTS` is a surface plus an optional platform. A surface is a route or screen and what it reaches in a couple of steps — "onboarding", "settings", "/dashboard", "the checkout flow".

Resolve by listing, never by assuming a path exists:

```bash
ls <web-app>/src/routes | grep -i <surface>
ls <mobile-app>/lib/screens | grep -i <surface>
```

A bare concept resolves on every platform that has it. If the surface exists on only one platform, check the parity doc (if the project keeps one) before reporting that as a gap — it may be deliberate, in which case say so and critique the platform it does ship on.

## Picking the platform

The optional second argument is `web`, `mobile`, or `both`. **Default to `both` when the surface resolves on both**, because the highest-value findings are the ones present on each. Glance-first surfaces (watch, widgets, notifications) are out of scope — judging them against a full-app rubric produces noise; say so and offer the matching persona instead.

## Running it

**Spawn one `ux-critic` per platform, in a single message, so they run in parallel.** Each gets one platform and its own surface paths — the method is inhabiting one person on one device, so neither covers both. Tell each agent explicitly:

- the platform and the resolved paths for that platform's surface;
- that it's read-only and writes its findings to `reviews/ux-critic-<platform>-<surface>.md`;
- to flag, per finding, whether it believes the same problem exists on the other platform (or "not checked");
- for a mirrored / twin codebase, which side to read and cite (the source, not the mirror);
- its own scratchpad subdirectory `<scratchpad>/ux-critic-<platform>/` for temp files — the scratchpad is shared by every lane, even worktree-isolated ones.

## Merging the verdicts

When both ran, don't just concatenate. Produce:

1. **One verdict paragraph** for the surface as a product, naming the single thing most in the way.
2. **Cross-platform findings first** — anything both critics reported, or one reported and the other confirmed: one root cause, two surfaces, usually one shared decision behind them.
3. **Then per-platform findings**, each labelled `blocking` / `corrosive` / `polish`.
4. **Divergences worth naming** — where the platforms solve the same problem differently and one is clearly better. The single-platform tools structurally can't see this.
5. **What was deliberately left out**, from both.

Keep the merged list to roughly a dozen. Two ten-item reports concatenated is twenty items nobody acts on.

## After the verdict

You're read-only, so end by offering the route to action rather than taking it:

- a blocking or corrosive finding that's a known anti-pattern → `/ux-hunt <surface>` fixes it with tests;
- a finding that's really composition → `/polish-ui <target>`;
- anything with a number attached (contrast, tap size, text scale) → `/a11y-hunt <surface>`, which computes rather than eyeballs;
- a genuine gap in what the product does → the followups doc or roadmap (or `/improve-round`), not a UX fix.

Don't apply fixes from this command and don't commit. The user decides what's worth acting on.
