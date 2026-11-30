---
description: Verify the cookie / third-party-script consent posture (ePrivacy Art 5(3) + GDPR) — nothing non-essential loads before consent, a banner gates exactly what it claims, or the documented "no banner needed" position still holds
---

Audit the web app's cookie and third-party-script consent posture. Every non-essential cookie, storage key or third-party load must be gated on affirmative consent for EU / UK users.

## Goal

ePrivacy Art 5(3) (still in force independently of GDPR) plus GDPR's consent standard require: no non-essential cookie or third-party script before affirmative consent; granular categories rather than all-or-nothing; a "Reject all" as prominent as "Accept all" (UK ICO and CNIL have fined dark patterns); and a withdrawal path no harder to reach than the original opt-in.

**First, establish which posture the project is in — the findings differ:**

1. **"No banner needed."** Only strictly necessary cookies (session, CSRF, the consent record itself), no analytics, no third-party origins — recorded in the privacy doc. Then a finding is *anything that changes that*: a new cookie, a stored key that identifies a person, a third-party script, font or image.
2. **A banner exists.** Then check it gates what it claims. Common findings: a banner that **over-claims** (toggles for categories with nothing behind them — its own misrepresentation), a newly added third-party embed that bypasses it, or consent state that doesn't follow the user.
3. **No banner, but third-party loads exist.** Then the job is to enumerate every load that would need gating, so the operator knows the scope before shipping one.

## What to check

1. **Page-load chain.** Walk the entry HTML, the root layout, the server hooks / middleware, and every page / layout loader for anything that fires on mount or in SSR top level and reaches a non-first-party origin. Grep the frontend source and static assets for `<script src="http`, `fonts.googleapis`, `fonts.gstatic`, `cdn.`, `googletagmanager`, `analytics`, and absolute URLs in `link` / `img` / `iframe`. Each hit is either essential (justify it) or must be consent-gated. Cross-check against the CSP: an origin the CSP allows is an origin something loads.
2. **Fonts and assets.** A self-hosted font needs no consent; a Google Fonts request leaks the visitor's IP to a third party at page load (a German court has ruled on exactly that).
3. **Error monitoring.** Web and mobile error-monitor SDKs must not initialise before consent (`enabled: false` / deferred `init`), and **session replay** must be off by default everywhere — it captures the DOM and is the highest-risk feature. Default breadcrumbs that record console output or URLs are the same sink one hop later (see `/audit/pii-in-logs`).
4. **Third-party SDKs on import.** Subscription / billing, OAuth provider buttons, chat widgets, analytics: nothing fires before the user acts. A provider SDK that phones home on import is a pre-consent load.
5. **Map tiles and similar functional fetches.** Tile requests log the requester's IP. They're plausibly "strictly necessary" for an essential feature (showing a map the user opened) — defensible if disclosed in the cookie notice; say which position the project takes.
6. **User-initiated calls.** An LLM / assistant endpoint called when the user taps it is implicit-consent-defensible; a *pre-warm* on first page load is not.
7. **Server-side external APIs** — never called from the unauthenticated landing page on the visitor's behalf.
8. **Cookies and storage that actually exist.** Every `Set-Cookie` the backend sends, and every `document.cookie`, `localStorage`, `sessionStorage`, `indexedDB` key the frontend writes. Session / auth storage and the consent record are strictly necessary. Anything else — a tracking id, a remembered filter, a dismissed-hint flag — is a judgement call worth stating, not silently exempting. The cookie notice's list must match reality.
9. **Dark patterns (if there's a banner).** Reject as prominent as accept (same visual weight, not a text link beside a filled button); nothing pre-checked; the page usable without a choice, or the choice genuinely blocking — not a fake blocker a keyboard user can tab past.
10. **Withdrawal.** A reachable control to change or withdraw consent later, no deeper than the original prompt. None is Medium regardless of how little is tracked.
11. **Persistence and scope.** Where the choice lives (per browser vs on the user record), and whether it's coherent across a user's devices and across subdomains (tenant subdomains, an external portal for a different kind of data subject).
12. **White-label rendering.** If tenants brand the UI, they mustn't be able to theme the banner into invisibility (contrast, z-index). A banner nobody can read isn't consent.
13. **Banner accessibility.** It's the first interactive element a visitor meets: keyboard-reachable, announced, focus-handled. Cross-reference `/audit/accessibility`.

## Report

- **Critical** — a third-party SDK that captures PII (session replay, analytics, ads) fires before consent and is on by default.
- **High** — a non-essential third-party load fires on the unauthenticated landing page; a "no banner needed" position contradicted by the code.
- **Medium** — a load gated only on auth (an anonymous EU visitor still hits it on `/`, `/login`, `/privacy`); a banner category with nothing behind it; no withdrawal path.
- **Low** — a plausibly essential load (map tiles, a self-hosted font) not yet disclosed in the cookie notice; a judgement-call storage key not stated.

For each: `file:line`, the third party or storage key, what data it carries, whether it fires before consent, and the fix (deferred init, conditional load, self-host). List each cookie and storage key with its purpose and whether it's strictly necessary. Say explicitly where the honest answer is "the app tracks less than the banner implies" — over-claiming is the finding there.

End with a **clean** section: loads that fire only after a user-initiated action and are therefore implicit-consent-defensible.

## Delegate to

Use the `compliance-auditor` agent: `"Audit cookie + third-party-script consent per ePrivacy Art 5(3) + GDPR — which posture the app is in, the page-load chain for third-party origins, cookies and storage actually used, what a banner claims versus gates, dark patterns, withdrawal, and persistence across subdomains."`

Read-only. Findings only.

## Output → `reviews/`

Persist the findings to `reviews/audit-cookie-consent.md` (gitignored working notes — see `reviews/README.md`), not only to chat: one finding per entry with a `[ ]` status box, grouped by severity. If the file already exists from a prior run, update it in place — `[x]` resolved (with the fix commit), `[~]` deferred (with the reason) — rather than overwriting. The audit is otherwise read-only on the codebase; writing this one findings file is the allowed exception.
