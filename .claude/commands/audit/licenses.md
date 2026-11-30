---
description: Inventory dependency licences across the workspace and any third-party data or copied code the project redistributes or displays, and flag copyleft / unknown / attribution-missing licences that create risk for what the project ships (repo, frontend bundle, server bundle, data)
---

Walk the dependency tree, collect each package's declared licence, walk any
third-party data and copied code the project uses, and flag what creates
legal risk for **this** project's distribution model.

**Adapt per project.** Fill in "Facts that shape the risk model" below once
(repo visibility and licence, what ships where, the data the project uses)
and delete the bullets that don't apply. The checks are generic; the
severities depend on those facts.

## Goal

`/audit/deps` answers "is anything vulnerable or out of date". This audit
answers "are we clear to ship and redistribute every byte of this, with the
attribution each licence requires". **Do not re-report CVEs, version drift
or Actions pinning here**; those belong to `/audit/deps`. The deliverable is
a licence *inventory* plus a flagged risk list.

Facts that shape the risk model (confirm each at HEAD):

- **The repo's visibility and licence** (`LICENSE`). In a public repo,
  everything committed is redistributed.
- **The frontend bundle ships to every visitor** (if there is one). Its
  runtime `dependencies` are redistributed in minified form, so their
  notices must travel with it (a licences page or a `THIRD_PARTY_NOTICES`
  file the site links to).
- **A server bundle** (e.g. an esbuild Lambda bundle) runs on the
  project's own infrastructure: bundled, but not distributed to users.
  AGPL/SSPL still bite (network use); GPL generally does not.
- **Published packages**: whether any workspace is published (npm, PyPI,
  crates.io). If all are `private`, packaging-licence fields are hygiene.
- **Copied code**: files copied from other repos should keep a header
  naming their origin and licence. Check the headers exist.
- **Data**: datasets the project serves, displays, stores or exports, and
  where their licences and attribution requirements are recorded (e.g.
  `docs/data.md`). Data with unconfirmed terms must not be in git.

## What to check

1. **Run the licence tooling and keep the raw output.** For pnpm, at the
   repo root: `pnpm licenses list` and `pnpm licenses list --json` (walks
   every workspace in `pnpm-workspace.yaml`), then per workspace with
   `--prod` (`pnpm --filter <workspace> licenses list --prod`) to separate
   what ships from build-only tooling. Use the stack's equivalent elsewhere
   (`pip-licenses`, `cargo about` / `cargo deny check licenses`,
   `go-licenses`, `flutter pub deps` + `pana`). Put the histograms in the
   report so the inventory is reproducible.

2. **Copyleft and network copyleft (High).** Flag every `GPL-*`, `AGPL-*`,
   `LGPL-*`, `MPL-*`, `EUPL`, `CDDL`, `SSPL`, `OSL`, `CC-BY-SA` and
   `ODbL` *on code* (a dual licence that includes a permissive option is
   fine). For each, say which tree it's in:
   - frontend / client runtime (shipped to every user) → High;
   - server runtime (hosted; AGPL/SSPL network clauses) → High for
     AGPL/SSPL, Medium otherwise;
   - `devDependencies` / build-only → Low, saying why it doesn't reach the
     output.

3. **UNLICENSED / UNKNOWN / blank (Medium).** No grant to redistribute
   until clarified. List each with its dependency path.

4. **Attribution for permissive code licences.** MIT, BSD, ISC, Apache-2.0
   need their notices kept; Apache-2.0 also its NOTICE file. If a shipped
   client bundle has no licences page or notices file, that's a Medium;
   recommend generating one from the licence tool's `--json --prod` output
   and where to link it.

5. **Data attribution and redistribution** (skip if the project uses no
   third-party data). For each dataset the project serves, displays,
   stores or writes into an export:
   - the licence and its version, and the attribution text it requires
     (e.g. CC BY 4.0's citation, ODbL's "© OpenStreetMap contributors",
     a font's SIL OFL notice);
   - **where the attribution shows** in the app (a map attribution
     control, an about or sources page) and in exported files where the
     data shaped a value;
   - **whether it is committed to git.** Any dataset with unconfirmed or
     non-redistributable terms in the repo, a fixture or a committed
     screenshot is High: committing is publishing.

6. **Copied code and clean-room rules.** Every copied file carries its
   origin and licence header, and the origin's licence permits the copy.
   If the project has a clean-room or "no derived code" rule in
   `CLAUDE.md`, check nothing in the repo breaches it; a hit is High and
   goes to the operator.

7. **The repo's own licence.** `LICENSE` is present and matches what the
   README and package manifests claim; a missing `license` field on a
   `private` package is hygiene only, Low.

8. **Per finding, recommend one of:** *replace* (name a candidate),
   *pin*, *add attribution* (the text and where), *remove from git*, or
   *legal review* (the operator, or a project legal-research agent if one
   exists).

## Report

- **High**: copyleft in a shipped path; unconfirmed-terms data in git; a
  clean-room breach.
- **Medium**: UNKNOWN/UNLICENSED anywhere; missing attribution for shipped
  code or for displayed data.
- **Low**: uncommon permissive licences worth recording (`0BSD`,
  `BlueOak`, `Unlicense`, `Zlib`, `Python-2.0`, `CC0-1.0` on code);
  build-only copyleft (with the no-infect reasoning); hygiene.

For each: the package and version (or dataset), the tree or place it lives,
the declared licence, the dependency path, whether it ships, and the
recommended action. Lead with the raw histograms.

## Delegate to

The `general-purpose` agent with this file as the prompt body. It writes the
full report to `reviews/licenses.md` (overwrite if present) and returns a
short summary. Read-only otherwise: it changes no dependency, licence or
attribution; those are the operator's calls, surfaced as recommendations.
