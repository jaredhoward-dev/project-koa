---
description: Audit README, CLAUDE.md, docs/STACK.md and docs/* against what the code, package.json scripts, workflows and Terraform actually do, and the docs' cross-references against each other
---

Survey the project's docs for stale claims after a change to commands,
workspaces, the public surface, the API, workflows or infra.

**Adapt per project.** Item 7 is where a project adds its own spec and
decision-record checks (ID schemes, cross-doc anchors, what a public entry
point should export). The rest is generic.

## Goal

A reader, or a future agent that loads `CLAUDE.md` and `docs/STACK.md` to
bootstrap, acts on the doc; the doc lies; bug. Projects here start from a
template, so template text that no longer matches the project is the
likeliest drift. Sweep the docs against current reality and report each
delta.

## What to check

1. **`docs/STACK.md` and `docs/architecture.md`** (both loaded early, so
   the costliest to get wrong). Cross-reference:
   - the stack lines (framework versions, runtime `engines`) against each
     workspace's manifest (`package.json`, `pyproject.toml`, `Cargo.toml`,
     …);
   - the workspace list and repo-layout tree against the workspace config
     (`pnpm-workspace.yaml` or equivalent) and the actual tree;
   - "Commands" against the root scripts, name by name;
   - "Tests live in …" against where test files actually are;
   - template leftovers: "find-and-replace the project name", stale
     paths (a checkout root the estate doesn't use), features this
     project doesn't have (accounts, a CMS, a database, payments).

2. **Root `package.json` comment keys** (if any). Each `//-- <group> --`
   line's description against the scripts beneath it (ports,
   prerequisites, which workspaces run).

3. **`docs/run-locally.md` and `docs/deployment.md`.** Env vars against
   what the code reads (`grep -rn 'process.env\|import.meta.env\|\$env/'`
   or the stack's equivalent) and the committed `.env.development` files;
   deploy steps against `.github/workflows/deploy-*.yml` and `infra/`.

4. **`infra/README.md`** against `infra/*.tf`: resources listed, variable
   names and defaults, region (say if a doc and `variables.tf` disagree).

5. **Workflows.** `CLAUDE.md` § Where to look and `docs/STACK.md` § Where
   to look list workflows: each exists in `.github/workflows/`, and each
   workflow there is listed.

6. **`.claude/README.md` and `CLAUDE.md` § Available Claude tooling**
   against `.claude/agents/`, `.claude/commands/`, `.claude/hooks/` and
   `.claude/settings.json`: every listed item exists, every item that
   exists is listed, and template placeholders (`<payment-processor>`,
   `<CMS>`, `<email-service>`) are flagged where a tool the project uses
   relies on them.

7. **Specs and decisions** (project-specific; fill in or delete). IDs
   cited in code comments and docs resolve in the decision record
   (`docs/decisions.md` or equivalent); section links between docs resolve
   (anchors included); what the specs say a public entry point offers
   matches what it exports.

8. **Tracker status.** Work a tracker issue marks done but a doc still
   calls pending, or the reverse (`gh issue view <n> --comments` for the
   project's tracker issues, if it has any).

9. **`README.md`** (root): what it tells a visitor to run and read still
   works.

## Report

- **High**: a doc names a command, script, env var, file or workflow that
  doesn't exist (a reader following it fails), or a decision ID that
  doesn't resolve.
- **Medium**: template text describing a feature or path this project
  doesn't have; a version or region that disagrees with the code; a tool
  that exists but isn't listed.
- **Low**: wording drift; a broken anchor; a stale commit hash.

For each: doc file + line, the reality (file:line or command output), and
the change to apply.

## Useful starting points

- `README.md`, `CLAUDE.md`, `docs/STACK.md`, `docs/architecture.md`,
  `docs/run-locally.md`, `docs/deployment.md`, `docs/security.md`,
  `infra/README.md`, `.claude/README.md`
- root and workspace manifests, the workspace config
- `git log --oneline -50`: recent commits hint at what drifted

## Delegate to

The `Explore` agent (read-only, broad scan). Pass this file as the prompt;
its job is to compare each claim in the docs against the code. `Explore`
can't write files, so it returns the full delta report as its final
message and **the invoking session writes it to `reviews/docs-drift.md`**
(overwrite if present). Findings only; no doc edits.
