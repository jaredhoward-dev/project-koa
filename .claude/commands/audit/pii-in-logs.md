---
description: Sweep every logging, error-response and observability path (server and client) for PII, location, health data, or secrets leaking into log lines, error bodies, or an external log / error sink
---

Audit every log call, error-response path and observability hook for personal data, location, health metrics and secrets that must never be written to stdout/stderr, returned to a client, or shipped to an external log / error sink. Under a SOC 2 / ISO 27001 posture, a token, an email or a home coordinate in a log line is a real finding, not a nit.

## Goal

Logs are the easiest place for regulated data to escape: they're verbose by default, they fan out to places the data model never intended (cloud log groups, function logs, worker-host logs, the error monitor), and they outlive the row they describe. This audit finds where any of that reaches a log line or an error body.

It is distinct from:
- `/audit/secrets` — secrets committed to git or inlined into a *client bundle*. This audit is about data emitted at *runtime*.
- `/audit/third-party-data-flows` — the *intended* sub-processor map. This audit is about *unintended* leakage into a log / observability sink.

**Don't re-report** findings that belong to those — cross-reference instead.

## What this app must never log

<!-- Adapt: list the project's regulated fields. -->

- **Identity**: email, full name, phone, user id *paired with* email, IP address tied to a user.
- **Location**: coordinates, tracks, home / privacy-zone centres, addresses.
- **Health / special-category data**: heart rate, weight, body metrics, anything Art 9-shaped.
- **Financial**: bank details, card data, tax ids.
- **Secrets / tokens**: OAuth access + refresh tokens, JWTs, API keys, webhook signing secrets, any env secret echoed into a log, payment-provider ids and webhook payloads.
- **Bulk dumps**: `console.log(req.body)`, `console.error(err)` where `err` carries a full row or request, `JSON.stringify(user)`, logging an entire DB or provider response.

## What to check

Sweep each tier — the log surface differs per runtime:

1. **Server functions and routes** (`console.*`, `logger.*`, `log.` / `slog.` / `fmt.Print*`, `print`, `logging.*`). Highest-risk handlers are the ones touching regulated data: OAuth / token refresh, data export, account deletion, billing webhooks, notification and safety-contact email senders, LLM prompt builders. Flag any line that interpolates an email, token, coordinate or a whole request / row. Errors should be logged by *kind and id*, not by dumping the payload.

2. **The external error sink (Sentry or equivalent) — worst blast radius.** Anything attached to an event (message, breadcrumb, `extra`, `tags`, request context) leaves for a third-party processor. Verify the captured payload is scrubbed (a `beforeSend` / `beforeBreadcrumb` scrubber), no raw request body, no email / token / coordinate in context. A leak here is **Critical** — it crosses a trust boundary.

3. **Error responses to the client.** A 500 that returns `err.message` or a stack can leak a SQL fragment, a row, or an internal path. Find the error envelope: if there's a shared helper, check it once; if the shape is written inline at each call site (common in function-per-endpoint backends), it has to be checked **per call site** — one handler reaching for `err.message` is invisible to a spot check. A wire-level test of the envelope's statuses is the closest thing to a contract; read it if it exists.

4. **Client logs are not on-device only.** Mobile `debugPrint` / `print` / `Log.*` and web `console.*` survive release builds, and error-monitor SDKs turn them into breadcrumbs by default once reporting is enabled (Flutter's print-breadcrumb integration; the browser SDK's console breadcrumbs, arguments included). A client log line is the error sink of item 2 one hop later. Flag coordinates, health values, tokens, emails, and free text a user-supplied file controls (an imported archive's ids or keys). Prefer a shared "loggable message" helper that blanks quoted values and emails and caps length — check whether the project has one and whether it's used.

5. **Request / access logs.** Tokens in query strings (`?token=` for WebSocket / SSE / signed links) land in CDN, load-balancer and web-server access logs. Confirm those paths redact the parameter or use short-lived single-purpose tokens.

6. **Structured-log fields and metrics labels.** A user email as a metric dimension or a log field indexed by the log service is a leak *and* a cost problem (cardinality).

## Report

- **Critical** — regulated data (email, coordinate, token, health metric, bank detail) reaches an *external* sink, or is returned in a client-facing error body.
- **High** — regulated data written to a server log staff and infra can read; a bulk `req.body` / full-row / `console.error(err)` dump on a path that carries personal data; a token in an access log.
- **Medium** — over-verbose logging that *could* carry personal data depending on input (an arg that's usually an id but can be an email); a client debug log of sensitive data that survives release.
- **Low** — identifiers logged that are pseudonymous (`user_id` alone) where a written redaction policy is still missing.

For each finding: `file:line`, the exact log / return statement, *which* regulated field it exposes, the sink it reaches, and the fix (log an id not the value; scrub the sink payload; return a generic client error; route through the redaction helper). **Never paste a real captured value into the report** — identify the field by name.

## Useful starting points

- The error-monitor init and scrubber (server and client)
- The error envelope helper(s) and any envelope test
- OAuth / token, export, deletion, billing-webhook and notification handlers
- The LLM prompt builder and its logging
- Docs that list where regulated columns live (`docs/security.md` § Personal information)

## Delegate to

Use the `compliance-auditor` agent: `"Audit every server and client logging, error-response and observability path for PII, location, health data, financial data, or secrets leaking into logs, error bodies, or an external sink. Never paste a found value into the report; identify the field by name and location."`

Read-only on the codebase — recommendations only.

## Output → `reviews/`

Persist the findings to `reviews/audit-pii-in-logs.md` (gitignored working notes — see `reviews/README.md`), not only to chat: one finding per entry with a `[ ]` status box, grouped by severity. If the file already exists from a prior run, update it in place — `[x]` resolved (with the fix commit), `[~]` deferred (with the reason) — rather than overwriting. The audit is otherwise read-only on the codebase; writing this one findings file is the allowed exception.
