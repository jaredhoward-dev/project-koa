---
description: Audit the Terraform under infra/ and the deploy pipeline — OIDC least-privilege, deploy-workflow gates, state backend, S3/CloudFront/Lambda/KMS hardening, secrets discipline, cost + DR guardrails, and drift between the code and the deployment docs
argument-hint: "[iam|network|data|observability] (optional; default: all)"
---

Audit the Terraform under `infra/` and the AWS-facing CI against the architecture documented in `docs/deployment.md` (and `docs/architecture.md`, `infra/README.md`).

## Goal

Two distinct risks, and it matters which one a finding belongs to:

1. **What can reach the account.** A permissive OIDC trust policy on the deploy role turns a fork's PR into account write access — the one finding that makes everything else moot.
2. **What is actually built.** A public bucket, a missing security header, an unbounded log group, a `lifecycle.ignore_changes` that silently lets console drift accumulate. And: `infra/` is often deliberately scoped to part of the target architecture. Don't report an absent module as a misconfiguration — report it as scope, and flag it only if a doc or workflow claims it exists.

The audit keeps code, docs and workflow describing the same reality. Catch the high-cost mistakes before `terraform apply` reaches a real account.

<!-- Adapt: list this repo's stacks/files here (bootstrap, modules, per-env roots, github-oidc, dns). -->

## What to check

1. **State backend.** Every stack has `backend "s3"` with `encrypt = true` and locking. Prefer S3-native locking (`use_lockfile = true`, Terraform ≥ 1.10); a legacy `dynamodb_table = …` lock is a Low with the migration noted (drop the table alongside). The state bucket has versioning, a Public Access Block, SSE, and no `force_destroy = true` — it pre-exists Terraform, so verify via the bootstrap path (an estate-bootstrapped account's tfstate bucket comes from `new-project-account.sh`), not the plan.

2. **OIDC trust policy (highest blast radius).** The deploy role's trust policy pins **both** `token.actions.githubusercontent.com:aud = "sts.amazonaws.com"` **and** a specific `:sub`:
   - environment-scoped — `repo:<owner>/<repo>:environment:production` (works for release-tag deploys, where a `ref:refs/heads/main` subject would reject the real event), **or**
   - ref-scoped to exactly the intended ref (`ref:refs/tags/<component>@*` for prod, `ref:refs/heads/main` for preview).
   A `StringLike` wildcard on `:sub`, or the condition missing, is **Critical**. The OIDC provider is one per account — if another stack created it, this one imports it rather than duplicating.

3. **Deploy-role permissions.** Per-resource ARNs only: S3 actions on the project's bucket ARNs, Lambda actions on the project's function ARNs, CloudFront limited to `CreateInvalidation` on its distribution. **No `iam:*`, `sts:AssumeRole`, `secretsmanager:*`, or account-wide `kms:*`.**

4. **The deploy workflow's gates.** Every AWS-touching job declares `environment: production` (and the environment has a required reviewer — say so if you can't confirm it); a kill switch, if used, is a **repository** variable in a job-level `if` (an environment-scoped variable doesn't resolve in `if`); a `concurrency` group with `cancel-in-progress: false` so a deploy is never killed half-applied; every action pinned by SHA.

5. **S3 buckets.** Every bucket: `aws_s3_bucket_public_access_block` with all four flags `true`; versioning enabled; SSE configured (against a customer-managed KMS key if the project claims one — not `AES256`); a bucket policy with a concrete principal (`Service = "cloudfront.amazonaws.com"` + `AWS:SourceArn`, or a specific role) — never `Principal: "*"`; no legacy `aws_s3_bucket_acl`; a lifecycle rule expiring non-current versions (version sprawl is an unbounded bill).

6. **Controls the project asserts — verify end to end.** If docs claim a control to customers or auditors (Object Lock / WORM on an audit-log bucket, KMS rotation, encryption at rest, a retention period), confirm the resource implements it **at least as strongly as the doc claims**: Object Lock enabled *at bucket creation* (it can't be added later), retention mode and period matching the doc, governance vs compliance mode chosen deliberately (governance can be bypassed with a privileged permission). A mismatch is High — it's a control you assert.

7. **CloudFront.** Every behavior: `viewer_protocol_policy` `redirect-to-https` / `https-only`; `minimum_protocol_version` `TLSv1.2_2021` or stricter; `origin_access_control_id` on S3 origins (not legacy OAI); `origin_protocol_policy = "https-only"` on function origins; a `response_headers_policy_id` on **both** default and ordered behaviors, with HSTS (≥ 1 year, `include_subdomains`, `preload`), `nosniff`, `strict-origin-when-cross-origin`, `frame_options = "DENY"`, and a `content_security_policy` (`default-src 'self'` plus listed origins is the floor; a deliberate omission must be documented in a comment and is only defensible on a site with no user-generated content). `price_class` `PriceClass_100` / `_200` unless `PriceClass_All` is justified. An SPA fallback (`custom_error_response`) that rewrites 403/404 → 200 must not swallow responses a function answers itself (e.g. a share-page 404 carrying `noindex`).

8. **Lambda / functions.** A supported runtime (flag one within a quarter of deprecation); `arm64` unless a dependency forbids it; sane `memory_size` / `timeout`; the execution role has only `AWSLambdaBasicExecutionRole` unless extra permissions are documented; a log group with `retention_in_days` set (default is forever); a function URL with `authorization_type = "NONE"` only when fronted by CloudFront, with CORS `allow_origins` restricted to the site; an alias (`live`) that the URL/integration targets rather than `$LATEST`, so rollback is `update-alias`; `reserved_concurrent_executions` set where a runaway would cost money.

9. **API Gateway (if any).** HTTP API unless REST features are needed; CORS origins are the production domain(s) — no `*`, no localhost in prod; `$default` route throttling (`throttling_burst_limit` / `throttling_rate_limit`) set as the global cap on top of any per-IP app limits.

10. **KMS.** `enable_key_rotation = true`; `deletion_window_in_days ≥ 7`; one key per environment (not shared between prod and preview); an `aws_kms_alias` beside each key; a key policy with no `Principal: "*"` / root-plus-wildcard-action shape. The **sops key** (`alias/<project>-sops`) is created by the estate account bootstrap and used only by the private `infra-secrets` repo — no `.tf` here may manage it, and app keys use a distinct alias.

11. **Secrets discipline.** No ciphertext and no plaintext secret in this repo: production secrets are sops files in `../infra-secrets/<project>/`. Confirm no `*.sops.yaml` / `secrets.enc.yaml` / decrypted `terraform.tfvars` / `*.tfstate*` / `*.tfplan` is tracked; `infra/.gitignore` covers them; an `infra/.sops.yaml`, if present, declares **no** `creation_rules` (so `sops --encrypt` under `infra/` fails closed); the tracked `terraform.tfvars.example` holds placeholders only; secret variables and outputs are `sensitive = true`. Any tracked ciphertext is a finding even though encrypted — if the repo is public, history is exposure.

12. **Provider + Terraform pinning.** `required_version` and pinned `required_providers` (`~> X.Y` or exact) in every stack; `.terraform.lock.hcl` committed for every initialised stack, **multi-platform** (an `h1:` hash per provider for `linux_amd64`, `darwin_arm64`, `darwin_amd64`) so a teammate on another OS doesn't rewrite it.

13. **Cross-region wiring.** CloudFront ACM certificates live in `us-east-1`: a module declaring `configuration_aliases = [aws.us_east_1]`, the cert using `provider = aws.us_east_1`, and every caller passing it. Wrong wiring surfaces as a cert-validation hang.

14. **Drift hygiene.** List every `lifecycle { ignore_changes = [...] }` and confirm each field is there because CI legitimately mutates it (`filename`, `source_code_hash`, a function `version`, an alias's `function_version`) and the list is minimal — `ignore_changes = [tags]` silently lets console changes accumulate.

15. **Naming and tagging.** Per-env stacks name every resource with an env suffix (`local.resource_prefix = "<project>-${var.env}"`) — a global name collides between prod and preview. Every taggable resource carries at least `project`, `env`, `managed_by = "terraform"` (via `default_tags` or a passed-through `var.tags`).

16. **Cost + DR guardrails.** Budgets and alarms are **not** in the estate account baseline — each project's own infra owns them. So: is there an `aws_budgets_budget` (with `ACTUAL > 50%`, `ACTUAL > 100%`, `FORECASTED > 100%` notifications and non-empty subscribers) and alarm coverage here, and if not, does a doc own the gap? Cross-check the stated RTO/RPO in the DR doc against what the resources provide — versioning + lifecycle is not a tested restore; flag any restore procedure the code can't support.

17. **Code ↔ docs drift.** `infra/README.md`'s layout table against `ls infra/`; `docs/deployment.md`'s architecture against the resources. A file listed but absent (or present but undocumented) is a Low that predicts a bigger one — it's how a stale claim about a control survives an audit.

## Areas (optional argument)

For a large stack, split by `$ARGUMENTS` and spawn one agent per area in parallel: `iam` (2–4, 10), `network` (7, 9, 13), `data` (5, 6, 11, 16-DR), `observability` (8 log groups, 16 alarms). Spend has its own command, `/audit/cost-controls`. Merge the reports; where two areas report the same root cause, list it once.

## Report

- **Critical** — an OIDC trust policy a fork can satisfy; a bucket reachable publicly; a deploy role with account-wide IAM / KMS / secrets actions; a real credential or decrypted tfvars tracked in the repo.
- **High** — an asserted control the code doesn't implement (or implements more weakly than the doc claims); a deploy job missing `environment: production`; bucket versioning off or PAB missing; CloudFront serving non-HTTPS; a deprecated runtime; role permissions on `*` instead of specific ARNs; `terraform.tfvars` not gitignored; no budget anywhere.
- **Medium** — infinite log retention; missing security headers or an undocumented missing CSP; missing tags; a drift-prone resource; unpinned action or provider; `PriceClass_All` without justification; no alarm ownership.
- **Low** — README drift; a recommended modernisation (S3-native locking); loose version pin; undocumented `lifecycle` choice; missing `sensitive = true` on a borderline value; missing KMS alias.

For each finding: `file:line`, the resource, the exact attribute to change, and — for a doc/code mismatch — which side you judge right and why.

## Useful starting points

- `infra/README.md` — the apply-order walkthrough and stack list
- The `github-oidc` stack / file — the highest blast-radius surface
- The bootstrap stack (state bucket) and per-env roots
- `.github/workflows/deploy*.yml`, `terraform.yml`
- `docs/deployment.md`, `docs/architecture.md`, the DR / backup doc — finding deltas against them IS a finding
- `docs/security.md` — risk register

## Delegate to

Use the `infra-auditor` agent with `"Audit area - all"` (or one area — `iam`, `network`, `data`, `observability` — per agent on a large stack), plus `repo-security-auditor` for the OIDC trust policy and deploy-workflow gates: `"Audit the Terraform under infra/ plus the AWS deploy workflow — OIDC trust-policy least-privilege, deploy-workflow gates, state backend, S3/CloudFront/Lambda/KMS hardening, asserted controls vs code, secrets discipline, cost + DR guardrails, and drift between the docs and the actual files."`

Read-only. Findings only. Don't run `terraform plan` or `terraform apply` — those reach AWS. A `terraform validate` / test run with mocked providers and no credentials is fine.

## Output → `reviews/`

Persist the findings to `reviews/audit-infra.md` (gitignored working notes — see `reviews/README.md`), not only to chat: one finding per entry with a `[ ]` status box, grouped by severity. If the file already exists from a prior run, update it in place — `[x]` resolved (with the fix commit), `[~]` deferred (with the reason) — rather than overwriting. The audit is otherwise read-only on the codebase; writing this one findings file is the allowed exception.
