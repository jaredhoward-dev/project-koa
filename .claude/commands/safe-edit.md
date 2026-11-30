---
description: Implement a non-trivial change with a code-reviewer agent loop — coder → review → fix → review → ready-to-commit. Costs ~2-3x a normal edit; use when the change warrants the extra rigor.
argument-hint: <task description>
---

Implement the task `$ARGUMENTS` with a project-specific code-reviewer agent in the loop.

## When to use this command

**Right fit:**
- Access and trust boundaries — auth / session handling, route gating, a new role or gate, a change to which routes are public, tokens, CSRF / CORS, rate limits.
- Tenant-isolation changes — new query helpers, new row-level-security or scoping policies, anything that affects which rows a tenant can see.
- Money-path changes — anything that initiates, reverses or confirms a payment, posts an invoice, or moves an amount.
- Migrations and anything that crosses the schema-to-types boundary (run `/safe-migration` for the SQL itself).
- Webhook handler additions or changes (signature verification, replay window, dedup).
- Personal data — export, account deletion / pseudonymisation, mail to end users.
- Storage / upload paths — anywhere a user-supplied filename joins into an object key.
- Infra — OIDC trust policies, deploy-environment gates, bucket policies, security headers, function permissions.
- Cross-workspace refactors that touch several apps or packages at once.
- Anything you want a second pair of eyes on before commit.

<!-- Adapt: name this project's real load-bearing files next to each bullet. -->

**Wrong fit — refuse and tell the user to edit directly:**
- Typos and one-line doc corrections.
- Comment edits.
- Single-property style changes.
- Dependency-version bumps that don't change source.
- Anything where the diff is going to be < ~10 lines and touches no project invariant.

The cost of this loop is real (~2-3x tokens, ~30-60s extra latency, one or two `code-reviewer` agent runs). Don't burn it on changes that don't warrant it. **If the task is trivial, abort and tell the user to just edit it normally.**

## The loop

1. **Coder pass.** Implement the task as you normally would. Use TaskCreate to track multi-step work. Do NOT commit yet.

2. **Round 1 review.** Spawn the `code-reviewer` agent with the prompt:
   > "Review the working diff against this project's documented conventions. The task being implemented is: `$ARGUMENTS`. Output the strict format from your spec."

   **If the task reaches a domain reviewer's surface** (the conditional agents listed in `/check` § 3 — e.g. `ui-reviewer` for screens, a money-path reviewer for payment code), spawn that reviewer in the same message with the same prompt and treat its findings exactly like `code-reviewer`'s through steps 3–4. The loop is CLEAN only when every reviewer is.

   The reviewer reads `git diff`, cross-references project rules, and outputs:
   - `Status: CLEAN` → go to step 5.
   - `Status: NEEDS_CHANGES` with a numbered list of concrete file:line changes → go to step 3.

3. **Apply fixes.** Read the reviewer's findings. For each Critical / Improvement item:
   - If the finding is correct, apply the suggested change.
   - If the finding is wrong (the reviewer misread, missed context, or cited a rule that doesn't apply here), state explicitly *why* you're not applying it. Do NOT silently skip — the user needs to see the disagreement.
   - If the finding is borderline, apply it; the reviewer is configured to be willing to retract on the next round, so over-applying is safe.

4. **Round 2 review.** Spawn `code-reviewer` (and any domain reviewer from Round 1) again with the same prompt. Three branches:
   - `Status: CLEAN` → go to step 5.
   - `Status: NEEDS_CHANGES` again → **stop the loop**. Surface the remaining findings to the user along with what you tried in Round 1. Do not auto-cycle to Round 3 — at this point either the reviewer is being pedantic, the coder is missing something, or the change needs more thought than a tight loop can give. The user decides.
   - Reviewer retracts Round 1 findings → also `CLEAN`; go to step 5.

5. **Ready-to-commit handoff.** Tell the user:
   - What was changed (one-line summary, not a recap of the diff).
   - Which review round produced the clean status.
   - Any Notes or Out-of-scope observations the reviewer surfaced (worth knowing, not blocking).
   - Ask whether to commit, unless the task already asked for a PR.

6. **On user "yes":** commit path-scoped in the PR branch's worktree (`git commit -m "…" -- <paths>`; never `git add -A` — it sweeps up other sessions' files and stray plaintext secrets), in the conventional-commit style of the recent log, with no `Co-Authored-By` or generated-by trailer. If you're not already on one, the branch comes from a worktree cut off `origin/main` (`git worktree add ../<slug> -b <type>/<slug> origin/main`), never local `main`. Push the branch and open a PR; never push `main`, and don't merge your own PR unless asked.

## Loop-termination guarantees

- Hard cap: 2 review cycles. Round 3 is forbidden.
- The reviewer cannot trigger a re-cycle with abstract concerns alone — its spec requires concrete numbered file:line diff changes for `NEEDS_CHANGES`. If it tries to cycle on vague "consider X" findings, treat as `CLEAN` and surface the comments to the user.
- The reviewer's `Out-of-scope observations` are informational only and never trigger a cycle, no matter how many.
- If the coder disagrees with a Round 1 finding and doesn't apply it, that disagreement must be visible in the Round 2 prompt context — quote the disagreement so the reviewer can re-evaluate.

## What this command does NOT replace

- `/check` is the lighter pre-commit gate — review + test-gap + doc-hygiene, single pass, advisory. Use it for everyday changes that don't warrant `/safe-edit`'s 2-3x cost. The two are complementary.
- Any diff-time agents the project runs during the coder pass (migration coordinator, twin mirrors, key keepers) still fire. The reviewer is on top of them, not instead.
- Type-check / lint / the targeted tests for the area you changed still run when you'd normally run them. The full suite is CI's job.
- `/audit/*` is still the right tool for periodic broad sweeps. `/safe-edit` is per-change.

## Tone

Don't narrate the loop step-by-step in user-facing text. The user sees:
- Your normal coder updates (one sentence per significant step).
- A short "Round 1 review found N findings: [list]; applied them" or "Round 1 review came back clean."
- A short "Round 2 review came back clean — ready to commit. Want me to?" handoff.
- Or, if the loop terminates without consensus: a clear summary of what's still contested and a request for the user's call.
