# Security policy

## Reporting a vulnerability

Please **do not** open a public GitHub issue for security vulnerabilities. Public issues are indexed and disclosed the moment they land.

Report it privately through GitHub's private vulnerability reporting: open
[Report a vulnerability](../../security/advisories/new)
(or the repository's **Security** tab → **Report a vulnerability**). Only the maintainers see the report, and the fix is coordinated in that draft advisory.

Include:

- A description of the vulnerability and its impact
- The component or surface affected
- Steps to reproduce (a minimal PoC if possible)
- The commit SHA or version where you observed it

## What to expect

| Step | Target |
| --- | --- |
| Acknowledgement | 3 business days |
| Severity triage + initial response | 7 days |
| Fix or coordinated-disclosure plan (High / Critical) | 30 days |
| Fix (Medium / Low) | next release |

Issues affecting authentication, authorization, payments or personal data are prioritised over hardening suggestions.

## Disclosure

Coordinated: the advisory is published once a fix is rolled out and, where applicable, affected users have been notified. Reporters are credited in the advisory unless they ask to remain anonymous.

## Supported versions

The latest release from `main` is the only supported version. Older tags are kept for audit but receive no security backports.

## Scope

In scope: anything in this repository. Where an issue spans this repo and an upstream dependency, we coordinate with the upstream maintainer once the impact here is understood.

Out of scope:

- Issues in dependencies alone — please report upstream, then optionally let us know.
- Denial-of-service or load testing against production, credential stuffing, and social engineering.
- Issues that require a malicious maintainer, a compromised developer machine, or physical access to a user's device.
- Demo data and seed credentials used for local development — they are deliberately weak and reach no production data.

## Defensive scaffolding

This repository ships with:

- **Secret scanning** — `.github/workflows/secret-scan.yml` runs TruffleHog on every push and PR, and over the full history weekly; a verified (live) or unverifiable credential fails it. `.pre-commit-config.yaml` runs gitleaks locally before commit, with reviewed false positives in `.gitleaks.toml` / `.gitleaksignore`.
- **Static analysis** — `.github/workflows/security.yml` runs CodeQL (SAST) on the configured languages on every PR + weekly.
- **Supply-chain scoring** — `.github/workflows/scorecard.yml` runs OpenSSF Scorecard weekly; results flow to the Security tab.
- **Automated updates** — `.github/dependabot.yml` opens grouped weekly PRs with a 7-day release cooldown; GitHub Actions are SHA-pinned and their bumps always get a human review.
