---
description: Find server-only secrets that may have leaked into a client bundle, git history, GitHub Actions logs, or a public asset — and secrets read with a working hardcoded fallback
---

Audit for secrets / env vars / API keys that should be server-only but are reachable from a client bundle, a public asset, a workflow log, or git history.

## Goal

Two trust boundaries, and a leak crosses one of them:

- **Client vs server.** Anything the frontend reads as a public variable (`PUBLIC_*`, `VITE_*`, `NEXT_PUBLIC_*`, a mobile build constant) ships inside the bundle to every user; everything else must stay server-side. A static frontend has no server-only path to hide a secret in.
- **This repo vs the secret store.** Production secrets live SOPS-encrypted in the **private sibling `infra-secrets` repo** (`infra-secrets/<project>/…`), **not** in this repo. An encrypted `*.sops` payload must not be committed here either: if this repo is (or may become) public, ciphertext in public history is a permanent artefact even after rotation.

Find any key on the wrong side of either boundary.

**Never decrypt, print, or pipe a secret value in this audit** — not to compare it, not to check a key exists. Report by **name and location** only. Where a check genuinely needs a decrypted value (e.g. "is every required key present in the encrypted file?"), write the exact single-line command for the operator to run and say what output to expect; metadata (key names, a CLI's masked preview, file existence) is fine to read.

## What to check

1. **No secret files in THIS repo.**
   - `git ls-files | grep -E '\.sops(\.ya?ml|\.json)?$'` should return nothing, backed by a `.gitignore` guard (`*.sops`, `*.sops.yaml`). A tracked one is **High** on its own; treat every key inside it as needing rotation *if* it was ever a real value.
   - In `../infra-secrets/<project>/` (if checked out), confirm by inspecting the file's **structure only** that it's SOPS-encrypted: per-value `ENC[AES256_GCM,…]` (YAML/JSON) or a single `"data": "ENC[…]"` blob (unstructured `.env` / `.tfvars` input), plus a `sops:` metadata block (`kms` recipient ARNs, `mac`, `version`). Any plaintext top-level value is Critical.
   - A SOPS file edited without `sops <file>` (e.g. `vim` on the blob) loses integrity — the `mac` won't validate. Flag a confirmed direct edit.

2. **Plaintext env files absent from git, now and ever.**
   - The local plaintext files (`backend/.env`, `frontend/.env.local`, `infra/terraform.tfvars`, …) are gitignored.
   - `git log --all --full-history -- <each of those paths>` returns zero commits. Any hit means every value in it is permanently exposed and needs rotation — Critical.

3. **Committed env defaults hold no real secret.**
   - Projects often commit safe local-dev defaults (`.env.development`, `.env.example`: loopback URLs, mock adapters, a deliberately fake `change-me` signing key, public variables). Grep them for anything that looks live — non-loopback hostnames, base64 blobs, real-looking key shapes. A real secret in a committed defaults file is Critical.
   - The deliberately fake key must be **refused** by the deploy preflight in a deployed environment; confirm that guard exists.

4. **Hardcoded fallbacks.** A secret read with a usable default (`os.environ.get("X", "some-key")`, `process.env.X ?? "dev-secret"`, a settings field defaulting to a working credential) is **Critical**: the adapter must fail closed without a credential, never silently substitute one.

5. **Client-bundle leakage.**
   - Know the framework's split (SvelteKit `$env/static/public` vs `$env/static/private`; Vite `import.meta.env.VITE_*`; Next `NEXT_PUBLIC_*`). Grep the frontend source for server-only imports or non-public names. Every hit is a finding; a server-only env import in a static frontend is Critical because it implies an SSR path was added.
   - Raw `process.env` in client code is dead code or a bug.
   - Public variables are baked in **at build time**: a secret baked the same way is unrecoverable without a rebuild and a rotation.

6. **Backend env hygiene.**
   - Settings are declared in one place (a config module), with the env prefix the project uses.
   - If there are separate entry points (local dev server that loads dotenv vs a production / Lambda handler that must not), grep everything reachable from the production entry for `dotenv` — a hit is a finding.
   - Every variable a deployed environment needs has a home in the secret store. Check by **name** against the committed defaults file or the store's key list; never by value.

7. **GitHub Actions workflow secrets.**
   - Every `env:` value is `${{ secrets.X }}` or `${{ vars.X }}`, never a literal.
   - No step `echo`s a secret or runs `set -x` with one in scope.
   - Every cloud-credentialed workflow uses OIDC (`aws-actions/configure-aws-credentials` with `role-to-assume`), never `aws-access-key-id` / `aws-secret-access-key`. A long-lived cloud key in any workflow is Critical.
   - **Jobs that run PR-head code hold no secret** (`persist-credentials: false`, no PAT in scope). A job that checks out a PR's head *and* holds a write token (e.g. a lockfile-regeneration bot merged into its push job) is Critical.
   - Signing material (Android keystore, iOS provisioning profile / App Store key) arrives from `secrets`, never a tracked file.

8. **Public asset / artifact leak.** Search static assets and any committed build output for the key shapes this stack actually uses — e.g. `sk_live_` / `sk_test_` (Stripe), `sk-ant-` (Anthropic), `sk-` (OpenAI), `AKIA` (AWS), `xoxb-` / `hooks.slack.com` (Slack), `Bearer `, hex strings ≥ 32 chars.
   - If the platform mints **its own customer API keys** with a recognisable prefix, give that prefix its own pass across logs, fixtures, test snapshots and docs. One found is Critical and that key must be **revoked**, not just deleted.

9. **Git history pickaxe.**
   - `git log --all -S '<SECRET_VAR_NAME>' -S 'AWS_ACCESS_KEY' -S 'sk-ant-' -S 'sk_live_' --source --pretty=fuller` — list the project's real secret variable names.
   - A single touch on a real value means it's permanently exposed and needs rotation regardless of later removal — Critical: "rotate the underlying credential; the value can be recovered from git history."
   - **Signing keys that mint login-free action tokens** (email "approve" links, chat-app action buttons, magic links, non-repudiation signatures) are worse than ordinary secrets: a leak is a forgery capability. Rotate first, investigate second.

10. **`.gitignore` covers the right paths.** Every local plaintext env file, `infra/*.tfstate*`, `.envrc`, and mobile signing material (`key.properties`, `*.jks`, `*.keystore`, `*.p12`, `*.mobileprovision`). Any missing → Medium.

11. **The scanners.** A leak that the CI secret scanner (TruffleHog) or the pre-commit pattern hook should have caught is also a *scanner* finding — say which rule missed it.

## Report

- **Critical** — a real secret in git history; a plaintext value in the secret store; a server-only env exposed to the client; a long-lived cloud key in a workflow; a secret with a working hardcoded fallback; a PR-head job holding a write token; a leaked action-token signing key; a customer API key anywhere in the tree.
- **High** — server-only env referenced from a non-server frontend path; `dotenv` reachable from a production entry point; a workflow that logs an env var; an OIDC role whose `:sub` condition is missing or wildcarded; any `*.sops` payload committed to this repo.
- **Medium** — a variable a deployed env needs with no home in the secret store; a declared setting with no documented purpose; `.gitignore` missing a path.
- **Low** — undocumented env intent, a missing entry in the defaults file, an overscoped credential (a write-scope token used only for reads).

For each: the literal env-var name and the file:line, what should change. **Never paste a found key value into the report — identify by name + location only.** Pair every Critical with its rotation step (the project's secrets-rotation doc, if it has one).

## Useful starting points

- The config module and the committed env defaults / `.env.example` — declared env shapes and where a hardcoded fallback hides
- The frontend's env-import surface and any `CLAUDE.md` static-only rule
- `.github/workflows/*.yml` — the credential-bearing workflows (deploy, terraform, release, any bot that pushes)
- `.github/workflows/secret-scan.yml`, the gitleaks pre-commit hook and `.claude/hooks/security-patterns*` — the scanners already running
- `../infra-secrets/README.md` and `../infra-secrets/.sops.yaml` — the estate secrets model and per-project KMS creation rules
- `docs/deployment.md § Secrets`, `docs/secrets-rotation.md` (if present) — the fix half of every Critical

## Delegate to

Use the `repo-security-auditor` agent: `"Audit for server-only secrets that may have leaked into a client bundle, public asset, GitHub Actions log, or git history, and for secrets read with a working hardcoded fallback. Never decrypt or print a secret value."`

Read-only. Recommendations only — never paste a found key into the report. Identify by name + location.

## Output → `reviews/`

Persist the findings to `reviews/audit-secrets.md` (gitignored working notes — see `reviews/README.md`), not only to chat: one finding per entry with a `[ ]` status box, grouped by severity. If the file already exists from a prior run, update it in place — `[x]` resolved (with the fix commit), `[~]` deferred (with the reason) — rather than overwriting. The audit is otherwise read-only on the codebase; writing this one findings file is the allowed exception.
