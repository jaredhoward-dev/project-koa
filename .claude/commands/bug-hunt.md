---
description: Go wide hunting for real correctness bugs across the project — reproduce each with a probe, confirm it's real, fix at the root, lock it with a regression test, then sweep sibling paths. Multi-round; commits scoped; lands through a PR, never pushes `main`.
argument-hint: "[optional scope — a layer, feature, or path, e.g. 'the normalizers', 'live ingestion', src/routes/runs.ts; omit to let it choose high-yield targets]"
---

Hunt for genuine correctness bugs and land the fixes. This is the **cross-cutting, multi-round** companion to `/audit-and-fix` (which deep-audits a single named area) and the read-only `/audit/*` sweeps: `/bug-hunt` ranks high-yield targets, finds bugs in each, **proves them with a runnable probe before believing them**, fixes the root cause, ships a regression test that would fail on the old code, and then sweeps the sibling paths that share the same pattern.

`$ARGUMENTS` is an optional scope (a layer, feature, or path). If empty, you pick targets (step 1).

**When to use this vs the siblings:** `/bug-hunt` = go wide, prove each bug with a probe, fix at root, sweep siblings (breadth, multi-round). `/audit-and-fix` = deep-audit ONE named area (depth). `/coverage-hunt` = harden behaviour that works but isn't tested (no bug required). `/perf-hunt`, `/ux-hunt`, `/a11y-hunt` = the same hunt shape aimed at performance, UX, and accessibility.

## Operating rules (non-negotiable — root `CLAUDE.md` guard rails)

- **Prove it before you believe it.** A bug isn't real until you've reproduced it — a failing probe (a throwaway unit/integration test, a replay of a recorded payload, a browser snippet, or a direct query). Discard plausible-but-wrong findings; a hypothesis you can't reproduce is not a finding. Delete throwaway probes before committing.
- **Fix the root cause — never mask.** No inflated timeouts, sleeps, retries, loosened assertions, or swallowed errors. If you can't fix it now, surface it explicitly and file a tracked follow-up. ("Fix bugs at the source.")
- **Be honest when there's no bug.** If a target is sound, say so and make the deliverable the coverage gap you closed — never invent a "fix" to justify the command.
- **Respect the project's documented invariants.** Never bypass tenancy/isolation, log PII/secrets, or leak credentials. Treat auth/tenancy/migrations/gate-signals/money/audit-trail/PII as load-bearing (mandatory review pass, step 7).
- **Docs-as-code.** A behaviour/command/env/port/convention change updates its docs in the same commit.
- **Commit each logical unit, path-scoped, on a PR branch.** Work in a worktree cut from `origin/main` (`git worktree add ../<slug> -b fix/<slug> origin/main`), never local `main`. Fix and tests are separate commits (`git commit -m "…" -- <paths>`; the scope-guard hook blocks bare/whole-tree commits). No `Co-Authored-By` / AI-attribution trailer. Push the branch and open a PR; never push `main`. (Git workflow.)

## What counts as a bug (the triage bar)

A finding is only worth fixing when **both** hold:
1. The behaviour is **genuinely wrong** — not undefined-by-design, not a documented trade-off, not a style preference.
2. The **existing tests don't already cover it** (else it's not latent — it's pinned and correct).

Reject, and don't burn a commit on: missing features (→ `/improve-round`), "consider refactoring", speculative "could overflow if…", or a UX gap framed as a defect (→ `/ux-hunt`). Rank survivors by **confidence × impact** and fix the top ones; a LOW-confidence "arguably intentional" finding either gets confirmed into HIGH or gets left with a one-line note, not papered over.

## Where bugs tend to live

Bias the hunt toward the classes that recur in a system like this:

- **Inconsistent logic across paths that should agree.** Two code paths computing "the same" thing differently (one query scopes by a column its sibling forgets; money math that rounds in one place and not the other). Find the canonical version, diff the others against it.
- **Idempotency / at-least-once.** A re-delivered event or retried request that double-inserts, double-counts, double-pays, or clobbers (ingestion, webhook delivery, upload/merge, money-moving writes). Every such write must be idempotent at the boundary; every webhook must verify its signature, dedupe, and fail closed.
- **Structural recursion gaps.** A parser/normalizer that handles the flat case but silently drops nested input (false-pass risk — a hidden failure rendered green).
- **State-machine / workflow gaps.** A transition that isn't in the allowed set, or code that reads live config instead of a snapshot frozen at creation. A status mutated directly instead of through the transition helper — so state changes but no audit row lands.
- **URL/filter-state asymmetry (frontend).** State written but never restored (or vice-versa); `if (v && v !== def)` truthiness dropping a legitimate empty value; a "Clear"/reset that a downstream handler silently coerces back to a default.
- **Edge cases:** null/empty/zero, unicode / separator-in-names, overflow, divide-by-zero, pagination boundaries, oversized/unbounded payloads, N+1 in list endpoints, concurrent writers, out-of-order arrival.
- **Gate signals that lie or fail open.** Anything feeding a ship/merge/authorization decision (a badge, a status/readiness endpoint, an approval threshold, a compliance check) must fail *closed*. A gate that defaults to "allowed" on missing/ambiguous input is the bug.

## Procedure

### 1. Pick targets

- **If `$ARGUMENTS` is given:** resolve it to concrete files/paths and hunt within.
- **If empty:** rank candidates by **logic density × under-coverage × hot-path/recent-bug-activity** (`git log --oneline -20 <file>`), skipping generated/type/schema/seed files and anything needing live cloud creds. Favour ingestion/normalization, stat/aggregate or money math, state machines, gate signals, and shared helpers (a bug there has blast radius). State each pick + why in one line. Prefer targets you haven't hit in a recent session — variety is the point.

### 2. Map before judging (and optionally fan out hunters)

Recon the target's contract first — data model, call sites, the invariants it must hold. For anything non-trivial spawn an `Explore` agent to map callers/schema/siblings rather than guessing from one file. Note the **canonical** version of any logic that appears in more than one place.

For a wide scope, fan out **read-only hunters** in a single message so they run concurrently — `general-purpose` agents, each pointed at a tight file list (a handful of files, so it reads deeply rather than skimming), told to report CONCRETE logic bugs (off-by-one, NaN/div-by-zero, wrong rounding, unit conversion, boundary/empty/null/negative, input mutation, timezone/date arithmetic, wrong operator, accumulation drift, parse round-trips, races, swallowed errors) as `file:line` + failing input → wrong output → expected output + confidence, and told that **a bug is only real if the tests don't already cover it**. Persona agents (`/persona`) are a second flavour when a real user's point of view surfaces edge cases code-reading misses; they lean toward UX-gap findings, so triage them hard against the bar above. Read the code yourself in parallel — hunters are the workhorse, not the judge.

**Per-lane scratchpad.** Every lane of a fan-out inherits ONE scratchpad path from the session, and `isolation: "worktree"` does not separate it. Name each lane's own `<scratchpad>/<lane-slug>/` in its prompt and tell it to keep every temporary file there, never in the scratchpad root or `/tmp`. A lane that mutates a file to test something restores it with `git checkout HEAD -- <path>`, never a `.bak` copy.

### 3. Hunt + reproduce

For each candidate — yours or a hunter's — **read the cited code yourself**, confirm the wrong behaviour is reachable and the tests genuinely miss it, and **compute any numeric claim** (a threshold, a ratio, an off-by-one) rather than trusting it. Hunters are confidently wrong sometimes, and a suggested fix may not even work (measured in one estate project: a proposed `ON CONFLICT` target that still fails against a *partial* unique index). Then **write a probe that fails on the current code**. No probe, no finding. A probe is a throwaway test, a replayed payload, a browser snippet, or a direct query against the running stack. Keep probes throwaway and named so they're easy to delete (e.g. `_probe.*`).

### 4. Fix at the root — escalate the intricate ones

If the correct fix touches a **state machine, a security/privacy boundary, a schema, or needs a product decision**, stop and route it through `/safe-edit` or `/safe-migration`, or surface the decision with `AskUserQuestion`. A hasty fix to load-bearing logic that ships wrong data is worse than a flagged finding — say so rather than forcing it into a rapid round.


Apply the durable fix, matched to surrounding style/idiom and tightly scoped to the issue. If a quick patch and the durable fix diverge, name the durable fix even if you ship the patch.

### 5. Lock it with a regression test

Promote the probe into a real test at the right layer — the project's test layers (unit / integration / e2e — whatever this repo actually uses): pure logic → the fast unit layer; DB/HTTP behaviour → the integration/smoke layer (fresh tenant, real endpoints); user-visible → the browser/e2e layer. The test must **fail on the old code and pass on the fix**, and assert the invariant the bug violated. Wait on real signals, never sleeps.

- **Pin the whole class, not just the one input.** Add the adjacent cases that share the root cause — the other ordering, the boundary on each side, empty/null/negative/zero, "largest of several" vs "first of several", the element that should be *excluded* — the smallest set that would have caught the bug from any direction. Verify at least the headline case fails on the old code (for SQL, run the new DB test against the *old* function body and confirm it fails, then restore the fix).
- **Every bug surfaced in this loop gets pinned — including ones found incidentally** while verifying or fixing the headline finding. A fix with no test is not done. A verified-but-deferred bug (needs a product call / `/safe-edit` / schema change) goes into a tracked follow-up (an issue — `/issue` can file and fix it later), not left untested and untracked.

### 6. Sweep the siblings

The bug you found is rarely unique. Grep for the same shape elsewhere (the other normalizers, the other stat/money queries, the other event handlers, the other list endpoints) and either fix-and-test them too, or state explicitly that they're already correct (with the one-line reason). This sibling sweep is where `/bug-hunt` earns its keep over a one-off fix.

### 7. Verify + review

- Run the project's type/lint gate (e.g. `pnpm check`) and the new tests.
- Run the **nearby existing** suites on the same path to prove no regression — report pass/fail counts faithfully. Targeted only: the full suite is CI's job.
- For load-bearing diffs (auth, tenancy, migrations, money, webhooks, audit trail), run the `code-reviewer` agent and apply/push back before committing.

### 8. Commit (scoped) — on a PR branch

Fix and tests as separate path-scoped commits, conventional-commit style, no AI/co-author trailer. Docs ride with the commit that changed the behaviour. Then go back to step 3 for the next target until you've covered the scope (or the user's round budget). **Never push `main`**: push your branch and open a PR (one PR per round, or per bug when they're unrelated).

## Report

```
## /bug-hunt — <scope or "self-selected">

**Targets:** <each pick + one-line why>

**Bugs found & fixed:**
- <file:line> — <what was wrong> → <root-cause fix> | repro: <how> | test: <file (layer)>
- … (or "none — targets were sound; coverage backfilled where thin")

**Sibling sweep:** <same-shape paths checked — fixed too / confirmed correct + why>

**Verification:** <type/lint gate; new tests N/N; nearby suites N/N; review verdict if run>

**Commits:** <hash + subject, one per line>

**Dismissed:** <LOW-confidence / by-design findings and the one-line reason>

**Deferred / recommended:** <out-of-scope leads with the long-term fix named + tracked follow-up — or "nothing outstanding">

**PR:** <url>
```

## Tone

Lead with the verdict, not the process. State a real bug plainly with its repro; if a target was sound, say so and point at the coverage you added. Don't dress up a non-finding as a fix.
