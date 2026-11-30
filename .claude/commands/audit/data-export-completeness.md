---
description: Verify the data-export (DSAR) bundle reaches every personal-data field across every database tier plus object storage — GDPR Art 15/20, CCPA right-to-know — and nothing that belongs to someone else
---

Audit the data-export endpoint for completeness. Every field of personal data this project holds about a subject must be reachable through the subject's export.

## Goal

GDPR Art 15 / 20 and the CCPA right-to-know require a **complete, machine-readable** answer. The realistic failure is **silent drift**: someone adds a table or column holding personal data, forgets the exporter, and months later a DSAR is answered with a partial archive — itself a compliance incident (and, for a processor, one *you* caused for your customer).

Structural traps: personal data often lives in **more than one store** — a control-plane database plus per-tenant databases, a primary DB plus object storage, plus caches — and an exporter that walks only one is incomplete by construction. And there may be **several subject types** (account holders, external portal users, contacts held about people who never signed up), each needing its own bundle shape.

<!-- Adapt: name the export handler(s), the personal-data map, the subject types and the stores. -->

## What to check

1. **Read the walker.** The primary export path (and any rollback / legacy path — both must agree). List every table and column it pulls, per store and per subject type, and compare with the documented bundle shape.
2. **Diff against the schema.** Walk every model or migration (`create table`, `add column`). For each, decide whether it can hold data about a subject type, then check the exporter covers it. Be systematic — the ones that drift are the **newest**: list migrations / models newer than the exporter's last change first.
3. **Every store.** Each database tier, and each subject type against each tier. A subject type that deliberately reads only one tier says so in the doc — an unstated omission is indistinguishable from a bug.
4. **Object storage.** Uploaded bytes are personal data: photos, documents, receipts, attachments, tax forms. The bundle enumerates the subject's objects **recursively** (sub-prefixes like thumbnails). If it exports keys rather than content, the keys must be resolvable by the requester — a key nobody can redeem isn't portability.
5. **Linked third-party state.** The *fact* of an integration (the integration row, minus the encrypted token), the subscription tier and billing-customer id, external athlete / member numbers. Assistant / chat histories are often the largest under-the-radar PII pile.
6. **Free text.** Chat bodies, notes, descriptions — anything a human typed — in scope for the subject who authored it.
7. **Derived and inferred data.** Art 15 covers inferences, not just what the subject supplied: risk scores, screening results, computed statistics, personal records, fitness / usage curves. Export them, or document the deliberate exclusion.
8. **Masked vs absent.** Sensitive fields (bank details, tax ids) the subject is entitled to: exporting a masked form is defensible; exporting nothing silently is not. The doc and the bundle must agree.
9. **Two-sided relations — and other people's data.** Comments, reactions, follows, memberships: the subject's own rows in both directions. Be explicit about the line: the subject's comment on someone else's post is theirs; the other person's name, notes about the subject written by staff, or another user's content are **not** to be shipped. Over-export is a finding too.
10. **Format and fidelity.** Machine-readable JSON / CSV (NDJSON for very large tables), bundled; UTC ISO-8601 timestamps; explicit units; a `schema_version` stamp; money as an **exact decimal string**, never a float.
11. **Authentication.** The subject comes from the verified session / token, never a caller-supplied `user_id`.
12. **Scale.** The largest realistic account (years of data, tens of thousands of rows, large media) must export without timing out or exhausting memory — async job + signed-URL pickup, streaming or pagination; not a bigger timeout.
13. **Auditability.** The export writes an audit row recording who asked and for whom, without embedding the exported PII.
14. **Tests.** A test asserts each part of the bundle, so adding a personal-data column without extending the export fails CI — name the test case that would have caught each gap.

## Report

- **Critical** — a personal-data table not exported at all; another person's data in the bundle.
- **High** — a column missing on an exported table; a whole store or subject type missed (a right promised but not delivered).
- **Medium** — a storage prefix not walked or walked non-recursively; an export that fails at realistic scale; inferences excluded without documentation.
- **Low** — format issues (timestamps without tz, ambiguous units, no `schema_version`).

For each: the `<table>.<column>` or `<bucket>/<prefix>`, which subject type and store, and the exact addition to the exporter.

End with a **clean** list of tables / prefixes / third-party state confirmed covered or legitimately out of scope, so the next run can diff against it.

## Delegate to

Use the `compliance-auditor` agent: `"Audit data-export completeness per GDPR Art 15/20 and CCPA right-to-know — diff the exporter against every model in every store plus object storage, per subject type, and check free text, inferences, other people's data, format, and scale."`

Read-only. Findings only. Offer fixes, one path-scoped commit per finding on a PR branch.

## Output → `reviews/`

Persist the findings to `reviews/audit-data-export-completeness.md` (gitignored working notes — see `reviews/README.md`), not only to chat: one finding per entry with a `[ ]` status box, grouped by severity. If the file already exists from a prior run, update it in place — `[x]` resolved (with the fix commit), `[~]` deferred (with the reason) — rather than overwriting. The audit is otherwise read-only on the codebase; writing this one findings file is the allowed exception.
