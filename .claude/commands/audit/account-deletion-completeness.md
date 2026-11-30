---
description: Verify GDPR Art 17 erasure — every personal-data row, free-text mention, cache key, credential, stored object and third-party copy is cleared by account deletion, while what must survive is minimal, non-PII and documented
---

Audit the account-deletion / erasure path for completeness. After it runs, nothing personal about the subject should remain — **except** what a legal obligation requires keeping, and that exception must be deliberate, minimal and documented.

## Goal

GDPR Art 17 (right to erasure) requires erasing personal data on request. Apple and Google both *mandate* an in-app account-deletion route for any app that supports account creation — its absence is a store-rejection blocker. The internal risk is orphans: a child row pointing at a deleted user id, a stored object that survived because the prefix walker missed a sub-prefix (`thumbs/`, `exports/`), an OAuth token still queueing webhook events for a user who no longer exists, a session token that still works after the row is gone.

This is the mirror of `/audit/data-export-completeness` and shares its personal-data map, with two extra dimensions: erasure must reach data **outside the primary database** (caches, object storage, third parties already handed a copy), and it has a hard boundary the export doesn't — append-only audit logs and WORM copies **can't** be deleted and mustn't be. So the question is not only "did we delete everything?" but "*is everything that survives genuinely non-PII and genuinely required?*"

<!-- Adapt: name the deletion handler, the personal-data map (compliance-auditor.md or docs/security.md § Personal information), and the stores. -->

## What to check

1. **Read the handler.** Map every step to an asset class: DB row (deleted / nulled / tombstoned / pseudonymised), cache key, storage prefix, third-party call.
2. **Diff against the exporter.** The export walker and the eraser must cover the same surface. A field the exporter returns but the eraser doesn't clear is a guaranteed finding — **run that diff explicitly**; it's the highest-yield check here.
3. **Foreign keys.** Every reference to the user table needs `ON DELETE CASCADE`, `SET NULL`, or an explicit delete in the handler; a `RESTRICT` needs a documented operator step. The strongest form is a **catalogue test** that enumerates every FK to the user table with its expected delete behaviour and fails when a new one appears unclassified — flag its absence as Medium.
4. **Every personal-data table drains**, from the personal-data map — including the user as *owner* (groups, events, content they created) and as *actor* (notifications they triggered).
5. **Two-sided relations.** Follows / friendships / blocks drop both directions; reactions and comments drop both the ones the user authored and the ones on the user's content; membership rows drop both sides.
6. **Free text is the classic miss.** Clearing `email` while the person's name and address are quoted in a chat message body, a `notes` field, a description, or an audit `details` JSON erases nothing in practice. A **survivor sweep** test — create a user with a unique marker string, delete them, then grep every text / JSON column for the marker — catches this; flag its absence.
7. **Live access is revoked, not just rows.** Session / JWT blocklist entries, refresh tokens, pending MFA enrolment secrets, WebAuthn challenges, API keys the user minted (revoke, don't orphan), rate-limit keys derived from an identifier. A subject whose row is gone but whose token still works is **High**.
8. **Credentials and second factors** — password hash, TOTP secret, WebAuthn credentials — cleared.
9. **Object storage.** Every prefix keyed to the user, walked **recursively** (a flat listing misses nested prefixes): uploads, photos and their thumbnails, avatars, attachments, and any **earlier data-export bundle** — a full PII archive sitting in a bucket, and the one people forget.
10. **Third-party copies.** Revoke or request deletion at each *configured* provider that received the subject's data: OAuth integrations (call the provider's deauthorize endpoint *before* deleting the token row, or the next webhook still maps to the deleted user), the subscription / billing provider's customer record, push tokens (and tell the push service the token is dead), the error monitor's user record (purge, or document that it retains pseudonymised metadata under its DPA), an ERP / CRM record pushed earlier, chat-app posts already delivered. LLM providers usually offer no deletion API — document their retention window instead. Where deletion is impossible, the privacy policy / DPA must say so.
11. **What survives, and whether it should.** Enumerate every row that deliberately persists — audit log and its WORM copy, financial / invoice records under statutory retention, the record of the erasure request itself. For each, read an **actual row** (don't assume) and confirm it holds an actor id, action and entity id, not a name, email or bank detail. A name that leaked into an audit `details` payload is now in an undeletable store — **Critical**.
12. **Order and idempotency.** The auth identity is deleted **last** (delete it first and every later owner-scoped query fails row-level security). Ordering never strands a child whose parent is gone before it's redacted; across databases, the dependent leg commits first. A re-run returns a no-op, not an error and not a second partial pass.
13. **Backups.** Restoring a pre-erasure backup silently resurrects the subject. Is there a re-application procedure, or a documented backup retention window? Absence is Medium — and a question every DPO asks.
14. **Confirmation UX.** Deletion requires re-typing the email or password; Apple flags one-tap deletion. Check web and every mobile surface that has account state.
15. **Re-signup.** The same email signing up later gets a fresh account, never a recovered one.
16. **Test coverage.** An end-to-end test creates a user, populates every personal-data table and store, deletes, and asserts every one is empty (plus the catalogue and survivor-sweep tests above).

## Report

Per gap: the store (table / column / cache key / bucket prefix / third party), what survives, who's affected, and the exact change. Distinguish:

- **Critical** — a personal-data table neither drained nor cascaded (trivially reproducible orphan); PII inside an undeletable audit / WORM store.
- **High** — a storage prefix not walked; a third-party link not revoked; a token that still works after deletion; PII that survives by legal obligation but is undocumented (doc fix).
- **Medium** — wrong order (auth deleted too early); no end-to-end, catalogue or survivor-sweep test; no backup re-application story; a non-idempotent re-run.
- **Low** — confirmation too easy; re-signup recovers instead of starting fresh.

End with a **clean** list of tables / prefixes / third-party links confirmed covered, so the next run can diff against it.

## Delegate to

Use the `compliance-auditor` agent: `"Audit account-deletion completeness per GDPR Art 17 and the Apple / Play deletion mandates — diff the eraser against the exporter and the schema, then check free text, live access, credentials, object storage, third-party copies, what deliberately survives, order / idempotency, and backups."`

Read-only. Findings only. Offer fixes, one path-scoped commit per finding on a PR branch.

## Output → `reviews/`

Persist the findings to `reviews/audit-account-deletion-completeness.md` (gitignored working notes — see `reviews/README.md`), not only to chat: one finding per entry with a `[ ]` status box, grouped by severity. If the file already exists from a prior run, update it in place — `[x]` resolved (with the fix commit), `[~]` deferred (with the reason) — rather than overwriting. The audit is otherwise read-only on the codebase; writing this one findings file is the allowed exception.
