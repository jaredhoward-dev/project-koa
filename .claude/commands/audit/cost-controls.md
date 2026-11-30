---
description: Verify spend safeguards across cloud, metered APIs (LLM, email, SMS), the data platform, and clients — compute the worst-case monthly ceiling and confirm no single failure can produce a runaway bill
---

Audit every layer that bounds runaway spend. Realistic cost-vector accidents: a leaked metered-API key (LLM, email, SMS), an unauthenticated function burst from a botnet, a CDN / storage egress flood, a queue or retry loop that never stops, a data-platform quota overrun, a buggy client retry loop multiplied by every install. Each should be capped by **at least two independent ceilings** — one in code / IaC, one at the provider (a console spend cap, a quota) — and none should run unbounded for hours before someone notices. A path with a single ceiling is a finding.

## Goal

The deliverable answers one question: **what is the most this can cost in a month, and how quickly would we know?** Start from the expected baseline in the cost doc (`docs/deployment.md` § Cost, or wherever the projection lives). A finding is anything that lets the bill exceed it by an order of magnitude before any alarm fires.

<!-- Adapt: name the baseline, the metered providers, and the cost doc. -->

## What to check

### 1. Worst-case ceiling table

For every compute unit, compute the ceiling with arithmetic and `file:line`: reserved concurrency × memory × a month of seconds (functions), max tasks × size (containers), max tokens × max requests (metered APIs). Compare the sum with the budget limit. A unit with **no** ceiling (unbounded concurrency, no per-request token cap) is the headline finding.

### 2. Metered endpoints — per-user caps, server-side

The endpoint that spends money per request with no human in the loop (an LLM chat / assistant, an SMS sender, an image generator) is usually the biggest lever:

- A finite **daily / monthly cap per user and per tier**, enforced **in the request handler before** the provider call starts — never only in the UI. Pinned by a test, so removing it or setting it to `Infinity` fails CI.
- A finite **per-request cap** (`max_tokens`, message size) passed on **every** provider call path — grep for any call that omits it. A paid tier with no daily cap still needs a per-request cap.
- A rate-limit function / middleware wired into every function that calls a paid third party.

### 3. Global circuit breakers

Per-user caps fail open when thousands of stolen accounts each spend their quota at once:

- Function **reserved concurrency** set and small on the metered path, in every environment (flag an env that omits it); a sane `timeout`.
- A **throttle alarm** that pages someone — a cap that's hit with nobody noticing means abuse went undetected.
- An edge rate rule (WAF rate-based statement, scope-down filtered to the metered path so it doesn't throttle static assets) attached to the distribution, or a documented reason there isn't one.
- API Gateway `$default` route throttling as the cross-instance cap on top of any in-memory per-IP limiter (in-memory limiters are per instance and don't see a distributed burst).
- **Provider console caps** — a hard monthly spend limit on the production LLM key, a monthly send cap on the email provider. These can't be enforced in code: say whether the operator has confirmed each, and flag an unconfirmed one as High (a key leak bypasses every IaC guard).

### 4. Loops, retries and fan-out

- Every **producer → queue → consumer** cycle (worker ↔ job queue, worker → fetcher → worker, a webhook that enqueues work that calls the same webhook) and what guarantees it terminates.
- **Retry storms**: every queue has a DLQ, a bounded `maxReceiveCount`, a visibility timeout longer than the handler's timeout, and partial-batch failure reporting so one bad message doesn't redrive the whole batch.
- **Server-side fan-out caps**: sweeps, schedules, feeds, recipients-per-notification, auto-runs — each bounded by a constant, not by user data.
- **Schedules**: cron intervals sane (minutely is suspicious); no job that re-enqueues itself without a bound.
- **Cascades**: a downstream outage must not cascade into emails (send the owner notification *after* the write succeeds); a webhook replay must be idempotent, not a duplicate email or charge; a 429 from a metered provider is handled, never auto-retried into a loop.

### 5. Requests that bill even when rejected

A direct hit on a function URL / API endpoint bills an invocation even when auth rejects it. Confirm the public surface sits behind the CDN / gateway caps above, or that the rejection is cheap.

### 6. Growth

- Every log group has `retention_in_days` ≤ 90 (default is forever).
- Buckets expire non-current versions; container registries have a lifecycle policy; database storage autoscaling has a max.
- Fixed costs that creep in (NAT gateways, idle load balancers, provisioned capacity) are deliberate and in the cost doc.
- CDN `price_class` is `PriceClass_100` / `_200` unless `PriceClass_All` is justified by where users actually are.

### 7. Account budget

- An `aws_budgets_budget` (or the cloud's equivalent) exists, **declared once per account** (an account-wide budget declared in both prod and preview stacks double-notifies).
- At least `ACTUAL > 50%`, `ACTUAL > 100%`, **`FORECASTED > 100%`** — forecast is the only one that catches a runaway *during* the month; actual lags by up to 24 h.
- Subscribers non-empty, enforced by a `validation` block on the variable. The limit is sane against the baseline — a multi-thousand limit without explanation defeats the point.
- Data-platform spend alerts (egress, compute) configured in its console — a manual check; say whether it's confirmed.

### 8. Clients — feedback loops

A buggy retry loop on every install is a denial-of-wallet attack:

- Failed uploads / syncs back off (exponential or fixed interval), never retry on every connectivity change — 50 queued items after a day offline should be 50 sequential uploads, not 50 × N.
- A 429 / quota-exhausted response surfaces to the user; it never triggers an automatic resend.
- Background sync intervals are hourly-ish, not minutes × every device.

### 9. Documentation matches reality

The cost doc's projection, the tier limits in the paywall / pricing doc, and the configured values in code and IaC agree. Setup docs don't still tell the operator to configure billing alerts by hand if they're now in Terraform.

## Report

Lead with the worst-case table and the one-paragraph answer to "most per month, and how fast would we know?". Then:

- **Critical** — a metered credential with no provider-side cap *and* no code cap; unbounded concurrency on a metered path in prod; no budget anywhere; an unterminated queue / retry loop.
- **High** — a per-user cap removed, infinite, or UI-only; a provider console cap unconfirmed; budget with no `FORECASTED` notification or no subscribers; no gateway throttling; infinite log retention; `PriceClass_All` without justification.
- **Medium** — WAF rule missing / detached / unscoped; client retry loop without backoff; missing lifecycle on versions or images; data-platform alerts unconfirmed; a fan-out bounded by user data.
- **Low** — doc drift; missing `validation` on budget subscribers; an alarm not subscribed to a real address.

For each finding: `file:line`, the concrete change, and its cost effect.

## Useful starting points

- The metered-endpoint handler and its tier-limit constants + the test that pins them
- The rate-limit middleware / DB function
- IaC: budgets, function concurrency + alarms, CDN + WAF, queues + DLQs, log groups
- Client sync / retry services
- The cost doc and the pricing / paywall doc

## Delegate to

The `infra-auditor` agent (`.claude/agents/audit/`) with this file as the prompt body and `"Audit area - cost"` as the first sentence. For code paths outside `infra/` (LLM calls, job fan-out, retry loops) it reads the application code too.

Read-only. Findings only. The audit must NOT mutate IaC, run `terraform plan` / `apply`, hit cloud or provider APIs, or load-test anything — a load test against a metered endpoint is itself a spend event. Offer fixes, one path-scoped commit per finding on a PR branch, with each fix's cost effect.

## Output → `reviews/`

Persist the findings to `reviews/audit-cost-controls.md` (gitignored working notes — see `reviews/README.md`), not only to chat: one finding per entry with a `[ ]` status box, grouped by severity. If the file already exists from a prior run, update it in place — `[x]` resolved (with the fix commit), `[~]` deferred (with the reason) — rather than overwriting. The audit is otherwise read-only on the codebase; writing this one findings file is the allowed exception.
