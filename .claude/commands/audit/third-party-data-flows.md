---
description: Map every outbound personal-data hop from the code into a sub-processor table — or, when a register already exists, diff the code against it (GDPR Art 28/30 drift check)
---

Audit every outbound flow of personal (or financial) data to a third party. The output feeds the GDPR Art 30 Record of Processing Activities, the Privacy Policy's sub-processor list, and (for a B2B processor) the customer DPA's sub-processor schedule.

## Goal

A regulator's first ask in any incident is "show me your sub-processor list"; a user's most-clicked Privacy Policy section is "who does my data go to?". Both need one artefact: provider × data × purpose × region × DPA / transfer mechanism × opt-out.

**If the project has no register yet** (`docs/sub-processors.md` or equivalent), this audit produces it by walking the code. **If it has one, the job is drift, not rediscovery**: a register that was accurate six months ago and silently isn't now is a written statement to users or customers that has become false — worse than none.

Label each provider **active** (configured in a deployed environment) or **latent** (code exists, no credential configured). In a local-first design where every adapter fails closed without a credential, a latent adapter with no row is a **pre-activation blocker**, not a live transfer.

<!-- Adapt: name the register file and where adapters / integrations live. -->

## What to check

1. **Enumerate outbound hops from the filesystem, not from memory.**
   - Adapter / integration directories and their registered providers (grep the registration decorators or factory maps).
   - Every outbound HTTP client call (`fetch(`, `httpx.`, `requests.`, `axios`, `http.Client`, SDK constructors like `boto3.client(`) and every hardcoded `https://` host, across server, worker, web client and mobile code — then subtract what's already accounted for. A direct call that bypasses the adapter pattern is both a register gap and an architectural finding.
   - IaC for the cloud services actually used (storage, CDN, functions, KMS, logs, email).
2. **Per-flow analysis.** For each: what personal data leaves (email, IP, location, health metrics, payment intent, prompt text, error stack, uploaded documents); from where (web client, backend, worker, mobile native); to which region; DPA / SCC / UK IDTA reference; opt-out path (disconnect the integration, disable error reporting); legal basis.
3. **Read the payload, not the docstring.** Verify each row's data categories against what the code actually sends — categories drift when a field is added (a notification that gains a line-item description has moved from PII-free to containing PII).
4. **Flows people forget:**
   - **Map tiles** — the provider logs the requester's IP and viewport coordinates on every render.
   - **LLM prompts** — a prompt built from the user's records is that data sent to the model provider (health data, if the records are health data). Confirm the call is gated to the owner's data, the endpoint's region, and the provider's retention statement (and any fallback provider's).
   - **Error monitoring** — pseudonymous ids, URL paths, stack traces, breadcrumbs; session replay sees the DOM (must be off by default, opt-in).
   - **Email** — the transactional provider sees recipients and bodies.
   - **Log / audit shipping** — audit rows streamed to a log service or archive bucket.
   - **OAuth handoffs** — ID tokens presented to the auth provider expose email, uid and profile fields; the validation path must not log the token.
   - **Inbound webhooks that trigger fetches** — the data flows *in*, but creates a retention obligation mirroring the upstream source.
   - **Structured-document networks** (e-invoicing access points, payment rails) — transfers even though they don't look like a vendor integration.
5. **Customer-directed transfers.** A feature that lets a user or customer nominate an arbitrary destination (outbound webhooks, scheduled report emails, exports to a URL) is a transfer **they** direct, not a sub-processor of yours — describe it as such, and confirm its SSRF guard (no private / link-local targets by default) is still on.
6. **Region and DPA columns.** A row still reading "to be confirmed" for a provider that's now **active** is High — an active transfer with no recorded mechanism. Cross-check any residency claim (a US-hosted provider serving an EU-pinned tenant).
7. **Sub-sub-processors.** Cloud providers have their own (CDN edges by region); point to their published list rather than enumerating it.
8. **Opt-outs honoured.** A flow that still fires after the user turned it off in settings.

## Report

Two artefacts:

### (A) Sub-processor table

| Provider | Service | Data categories | Processing region | Purpose | Active / latent | DPA / transfer mechanism | Opt-out |
|---|---|---|---|---|---|---|---|

One row per flow, ready to paste into the Privacy Policy / register. When a register exists, mark additions, corrections and deletions against it (and note the correction in the register's maintenance section).

### (B) Findings

- **Critical** — an active sub-processor that isn't disclosed anywhere.
- **High** — an active transfer with no register row, or a row whose data categories understate what's sent; a flow that bypasses a user's opt-out; "to be confirmed" region/DPA on an active provider.
- **Medium** — a latent adapter with no row (pre-activation blocker); missing region or retention detail.
- **Low** — wording drift; an undocumented sub-sub-processor chain; a region that has since narrowed.

End with a **clean** section: outbound endpoints confirmed to carry no personal data.

## Delegate to

Use the `compliance-auditor` agent: `"Map every outbound personal-data flow from the code — adapters, direct HTTP calls, IaC services, and the commonly forgotten flows — into a sub-processor table, diffed against the existing register if there is one."`

Read-only. Output the table + findings; don't edit the register without confirmation. Drafting the Privacy Policy itself is a legal-doc reviewer's job (`.claude/agents/legal/`) once the operator has a draft.

## Output → `reviews/`

Persist the findings to `reviews/audit-third-party-data-flows.md` (gitignored working notes — see `reviews/README.md`), not only to chat: one finding per entry with a `[ ]` status box, grouped by severity. If the file already exists from a prior run, update it in place — `[x]` resolved (with the fix commit), `[~]` deferred (with the reason) — rather than overwriting. The audit is otherwise read-only on the codebase; writing this one findings file is the allowed exception.
