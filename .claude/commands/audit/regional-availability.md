---
description: Check the countries / jurisdictions the product lets in against what its payments, providers, regulated features, residency claims and locale defaults actually support — capability versus claim
---

Audit where the product can honestly be sold and used, versus where signup lets someone in.

## Goal

The classic launch bug: a user signs up from a country where the payment provider isn't supported, gets engaged, taps "Upgrade", and hits a wall. Or the LLM provider is geo-blocked there and the assistant 500s forever. Or a B2B customer onboards their whole team and only then discovers the tax / invoicing / payment feature they bought only works in one country. The job is to make the reachable feature surface match the target country list, and the target list match reality (store availability + payment providers + third-party APIs + sanctions + regulated-feature coverage).

Frame every finding as **capability versus claim**. Most fixes here are doc or product changes (say what you support, gate or forewarn), not code — say which.

<!-- Adapt: list the channels, payment providers, regulated features and target markets. -->

## What to check

1. **Who can get in, per channel.** Web signup (usually no country gate); App Store / Play country availability (set in their consoles — ask the operator or read the release docs); watch apps inherit their phone store. If signup accepts everyone, the finding is rarely "add a gate" — it's *does the product tell the truth about what it can do for a user from there before they commit*.
2. **Payment paths.** Direct card processor (merchant-country and buyer-country support lists), in-app purchase via the stores (broader), bank / payment rails (often single-country: ACH, cheque printing, domestic transfer schemes). Confirm a user in a country with no working payment path can't reach a dead end without forewarning — and that a B2B customer sees which rails are reachable *before* configuring banking, not at the first failed run.
3. **Third-party API regions.** LLM providers (check current supported-country lists for every provider and any fallback), map / geocoding, OAuth providers (Sign in with Apple required on iOS alongside third-party sign-in). A feature whose upstream is geo-blocked must degrade gracefully (a clear "not available in your region"), never 500.
4. **Regulated features by jurisdiction.** Tax reporting (e.g. US 1099 vs VAT/GST), e-invoicing (per-country formats; several require **live government clearance** — generating a compliant file is not filing it, and in clearance countries an uncleared invoice isn't valid), data-subject rights wording, age-of-consent. Confirm the UI doesn't present one jurisdiction's surface to a tenant plainly in another, and doesn't imply a regulatory capability it lacks.
5. **Residency versus deployment.** If the product shows a data-residency setting: is it enforced (data actually stored and processed there) or advisory? An advisory pin must say so, and an unknown deployed region must read "cannot attest", never a green tick. Cross-reference `/audit/gdpr`.
6. **Sanctions / export control.** App stores enforce sanctions at the availability layer; a web channel outside the stores needs a signup-time check (OFAC SDN, EU consolidated list, UK OFSI). For B2B, the question is the **customer organisation**, not only its counterparties. Absence is a business finding (it also affects which payment providers will onboard you) — report it as one.
7. **Integrations with regional bias.** An integration present in only some countries shouldn't be promoted to users where it has no presence — or should say "nothing near you".
8. **Locale-dependent defaults.** Distance / measurement units default from the locale (US, UK, Liberia, Myanmar → miles, rest → km); week start (ISO Monday vs en-US Sunday) in calendars and plans; dates, times and numbers via `Intl.*` / platform formatters, never hand-rolled `dd/mm/yyyy`.
9. **Currency.** Prices shown in the user's currency where the payment provider supports it, formatted with `Intl.NumberFormat` — not hard-coded USD.
10. **Locale coverage versus market claims.** Compare shipped UI locales with the jurisdictions the regulated features target. "We speak your language" without "we support your filing" (or the reverse) isn't wrong, but it's worth naming.

## Report

- **Critical** — a user can sign up and use the product fully in a country where they can never pay (no supported processor and no store IAP).
- **High** — the product implies a regulatory capability it doesn't have (filing vs generating a cleared invoice; residency as storage location); a feature 500s instead of degrading where its upstream is geo-blocked.
- **Medium** — a jurisdiction reaches a dead end with no forewarning; locale defaults wrong (UK user defaulted to miles, a Sunday week-start for en-GB).
- **Low** — USD-only prices; locale / feature-coverage mismatch; an undocumented provider region limit.

For each: the file / flow, the country or region, and the proposed gate (block signup / block feature / forewarn / alternate UI), noting whether the fix is code, doc, or product. Check the roadmap before filing an unshipped feature as a gap.

End with a **clean** section: features confirmed to work globally without geo-restriction.

## Delegate to

Use the `compliance-auditor` agent: `"Audit regional availability — who can get in per channel, payment paths, third-party API regions, regulated-feature coverage per jurisdiction, residency claims, sanctions screening, and locale / currency defaults. Frame findings as capability versus claim."`

Read-only. Findings only.

## Output → `reviews/`

Persist the findings to `reviews/audit-regional-availability.md` (gitignored working notes — see `reviews/README.md`), not only to chat: one finding per entry with a `[ ]` status box, grouped by severity. If the file already exists from a prior run, update it in place — `[x]` resolved (with the fix commit), `[~]` deferred (with the reason) — rather than overwriting. The audit is otherwise read-only on the codebase; writing this one findings file is the allowed exception.
