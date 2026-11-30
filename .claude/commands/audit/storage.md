---
description: Audit object-storage access — bucket policies that must match row-level intent, path guessability, signed-URL TTL and persistence, upload validation
---

Audit the object-storage layer (S3, Supabase Storage, GCS, R2…) for access rules that don't match the row-level intent of the data they back, plus path patterns that make object URLs guessable.

## Goal

If a database row is private but the file it points at is readable by anyone with the URL, the row-level guarantee is moot. Verify every bucket's read / write rules match the access intent of the table or feature that owns its objects.

## What to check

1. **Bucket inventory.** Every bucket, from IaC (`aws_s3_bucket`, …), migrations (`storage.create_bucket`, `insert into storage.buckets`), and platform config — plus what each holds and which table backs it.
2. **Per-bucket access rules.** Classify every policy / bucket policy / ACL:
   - **Public read** (anyone with the URL can GET) — only for content the app already treats as public.
   - **Owner read + write** — the canonical pattern (e.g. Supabase `auth.uid()::text = (storage.foldername(name))[1]`; S3 access only via short-lived presigned URLs minted after an ownership check).
   - **Any authenticated user** — flag and confirm it's deliberate.
   - **Tenant-scoped** — the object key's tenant segment is checked against the caller's tenant on every read, with the same 404 for wrong-tenant and missing (no prefix enumeration).
3. **Path discipline.** Uploads follow a scoped convention (`{tenant_or_user_id}/{resource_id}.ext`). A flat namespace, a `tmp/` prefix, or sequential ids make guessing easier. A user-supplied filename joined into a key must be normalised (no `../`, no leading `/`, no key the user chooses wholesale).
4. **Visibility flips.** When a row goes public → private, can the object still be fetched? Storage doesn't follow table changes: either the bucket rule reads through to the row's visibility, or the app moves / deletes / re-keys the object on the flip. Cached CDN copies count too.
5. **Signed URLs.** TTL short (≤ 1 h for sensitive content); never persisted somewhere public (a DB column served to others, a server-rendered share page, a log line — see `/audit/pii-in-logs`). Minted only after an ownership check.
6. **Upload validation.** Size limits enforced server-side (bucket limit or presign condition); content type validated, with SVG / HTML either rejected or served with `Content-Disposition: attachment` / a non-executable type (stored XSS — see `/audit/xss`); uploads of executable types blocked.
7. **Encryption and lifecycle.** Server-side encryption on, public-access blocks on S3-style buckets (see `/audit/infra`), lifecycle rules for temporary uploads and non-current versions.
8. **Deletion reach.** Objects keyed to a user are reachable by the account-deletion walker (see `/audit/account-deletion-completeness`).

## Report

- **High** — a private resource reachable through storage despite the row being gated; a cross-tenant read; a user-controlled key that escapes its prefix.
- **Medium** — a bucket broader than needed with no concrete leak today (authenticated-read where owner-read would do); a visibility flip that leaves the object readable; a signed URL persisted somewhere shared; executable content types served inline.
- **Low** — TTL longer than needed; undocumented intent; missing lifecycle rule.

For each: `file:line` and a concrete reproduction path (a `curl` with the public / anon key, or the steps to construct the URL).

## Useful starting points

- IaC bucket definitions and bucket policies; storage migrations / platform config
- The upload and download helpers on web, mobile and server
- The doc that describes the storage layout

## Delegate to

Use the `repo-security-auditor` agent: `"Audit object-storage access — bucket rules vs row-level intent, tenant scoping, path guessability, visibility flips, signed-URL hygiene and upload validation."`

Read-only. Don't change bucket policies without explicit instruction.

## Output → `reviews/`

Persist the findings to `reviews/audit-storage.md` (gitignored working notes — see `reviews/README.md`), not only to chat: one finding per entry with a `[ ]` status box, grouped by severity. If the file already exists from a prior run, update it in place — `[x]` resolved (with the fix commit), `[~]` deferred (with the reason) — rather than overwriting. The audit is otherwise read-only on the codebase; writing this one findings file is the allowed exception.
