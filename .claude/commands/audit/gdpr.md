---
description: Audit the project's GDPR / UK GDPR posture — controller-vs-processor role, lawful basis, consent, DSAR, erasure-vs-immutability, retention, transfers, residency claims, age gate, breach plan
---

Audit the GDPR / UK GDPR posture of this monorepo. The goal is a punch list the user can fix before opening signup to EU / UK / EEA users.

## Goal

GDPR fines are calibrated to global revenue, not local impact. The headline numbers (€20M or 4% of global turnover) get the press; the actual launch risk is reviewer rejection by Apple / Google Play if no in-app privacy policy + account-deletion + age-gate exist. Find every gap.

**Get the role right first, because it decides who owes what.** A consumer app is the **controller** of its users' data: consent banners, privacy policy, DSAR UI, age gate are on you. A B2B platform is usually the **processor** for each customer (the tenant org is the controller) and every external adapter a tenant switches on is a **sub-processor** — there, the failure mode is less "no consent banner" and more "we promised the controller something in the DPA that the code cannot deliver". Many products are both (controller for their own account holders, processor for the data customers upload). State the role per data category before checking anything.

## What to check

1. **Privacy policy + Terms of Service.** Do `/privacy` and `/terms` routes exist in `the frontend routes directory`? Are they linked from the signup form, the marketing footer, and the iOS / Android in-app surface? Without them, both stores reject.
2. **Lawful basis (Art 6) per data category.** For each personal-data column the user listed in `compliance-auditor.md`, what lawful basis would the user claim? Consent / contract / legitimate interest are the three plausible ones. Health data (HR, <sensitive data categories — list yours>) probably needs Art 9 explicit consent. Flag every column that has no obvious basis.
3. **Consent capture.** No cookie / SDK consent banner today on the web app — confirm. Document what would need to fire only after consent on an EU IP (the error monitor, the map provider, the subscription-SDK, AI streaming endpoint).
4. **DSAR endpoints.**
   - **Export (Art 20)**: `the data-export worker` (primary) and `the data-export backend route` (rollback). Are they wired to a UI surface? Is the output machine-readable JSON or CSV (Art 20 requires "structured, commonly used, machine-readable")?
   - **Erasure (Art 17)**: `the account-deletion backend route`. Does the UI expose it on every platform (web, Android, iOS, watches that have account state)?
   - **Rectification (Art 16)**: edit-profile flow. Verify it.
   - **Access (Art 15)**: same surface as export, usually.
   - **Restriction (Art 18) + objection (Art 21)**: do we honour an "object to processing" flow at all today? Probably not.
5. **Retention.** Are there documented retention periods? Stale session-event tables, abandoned AI-conversation tables, half-finished signups in the user-auth table? Without auto-deletion this is a "keep forever" posture, which is hard to defend.
6. **Cross-border transfers (Chapter V).** each processor's region (data platform, cloud regions, AI provider, etc.)? (third-party providers have their own regions). Every flow from an EU data subject to a non-EU processor needs SCCs or an adequacy decision. List the flows + their required mechanism.
7. **DPO + EU representative (Art 27).** If we have no establishment in the EU and offer goods/services to EU residents, we need an EU rep listed in the Privacy Policy. Do we?
8. **Children (Art 8).** Member-state age of consent ranges from 13 (BE) to 16 (most of EU). The app does not collect age and has no age gate. Apple requires age gating in App Store Connect; Play requires the Data Safety form to declare "targets children?" If we're not children-targeted, we still need to discourage <16 signups for EU.
9. **Breach notification (Art 33/34).** Is there an on-call runbook for a personal-data breach? 72-hour clock to the supervisory authority. Probably not documented anywhere today.
10. **Records of processing (Art 30).** Do we maintain a Record of Processing Activities (the RoPA)? It's a sub-processor list + lawful basis matrix. The output of `/audit/third-party-data-flows` is essentially this — confirm we have a static copy.
11. **Cookie / ePrivacy.** ePrivacy Directive (still in force; the GDPR did not replace it) requires consent for non-essential cookies + scripts. Audit the load order of every third-party SDK on the web entry.
12. **DPIA (Art 35).** Continuous location + biometric data are explicitly named in EDPB guidance as "high-risk processing" requiring a DPIA before launch. Is there one?
13. **Art 28 processor duties (if processor for anyone).** Walk the DPA template: assist with data-subject requests, notify breaches without undue delay, sub-processor notice and objection rights, deletion / return at termination, audit rights. For each commitment, is there code or a runbook that actually performs it? A promise with no mechanism is **High**.
14. **Erasure vs immutability is documented, not just handled.** Append-only audit logs, WORM / Object-Lock buckets, financial records with statutory retention, and backups **cannot** be erased on request. That's defensible (Art 17(3)(b) legal obligation) only if the privacy policy / DPA states what survives erasure and why. Undocumented → **High**: it's the finding a DPO raises first.
15. **Retention is on, not just configurable.** A retention sweep that ships disabled by default, or a per-tenant window nobody sets, doesn't satisfy storage limitation (Art 5(1)(e)). Check for a default window per record class, an operator instruction to enable it, and what happens to object-storage files and backups when a row ages out.
16. **Transfers per configured provider, not per theoretical one.** For each provider actually enabled in this deployment, its processing region and transfer mechanism (SCCs / UK IDTA / adequacy). A latent adapter nobody has configured is a **pre-activation blocker**, not a live violation — say which it is.
17. **Residency claims.** If the product shows a "data residency" setting or marketing claim, does data actually stay there? An advisory region pin that nothing routes on must say so plainly in the UI — "Data Residency: EU" that doesn't move data is a misrepresentation risk. An unknown region must fail safe (unknown), never default to "aligned".
18. **Special categories in uncontrolled containers.** Even with a clean schema, free-text fields, chat messages and uploaded documents can carry Art 9 data. Note the container is uncontrolled.

## Report

- **Critical** — store-rejection blockers (no in-app privacy policy, no account-deletion UI, no age gate where required).
- **High** — required by GDPR for any EU user signup (no consent banner before SDK load, no DSAR UI, no SCCs for US processors).
- **Medium** — best-practice gap (no retention policy, no RoPA, no DPIA on live-location).
- **Low** — defence-in-depth (no admin-access audit log, no per-request data-handling log).

For each: regime cite (GDPR Art X / UK ICO guidance / EDPB op-N), concrete fix scope, and whether the fix is **code, doc, or a business decision** — mixing those three is what makes GDPR punch lists stall. Breach-runbook findings: a runbook that can't answer "which users / tenants were affected?" is Medium at best.

End with a **clean** list of GDPR areas that look fine.

## Delegate to

Use the `compliance-auditor` agent: `"Audit the GDPR / UK GDPR posture of this monorepo — role per data category first, then lawful basis, consent, DSAR, erasure-vs-immutability, retention defaults, transfers for configured providers, residency claims, and breach readiness."`

Read-only. Findings only. Always end legal claims with "ask counsel if unsure" — this is not legal advice.

## Output → `reviews/`

Persist the findings to `reviews/audit-gdpr.md` (gitignored working notes — see `reviews/README.md`), not only to chat: one finding per entry with a `[ ]` status box, grouped by severity. If the file already exists from a prior run, update it in place — `[x]` resolved (with the fix commit), `[~]` deferred (with the reason) — rather than overwriting. The audit is otherwise read-only on the codebase; writing this one findings file is the allowed exception.
