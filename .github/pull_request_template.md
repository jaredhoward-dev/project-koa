<!-- Title: a conventional commit — `type(scope): subject`, lowercase subject,
     no trailing period (pr-title-lint enforces it; it becomes the squash
     commit). A draft PR or one with merge conflicts runs no ci.yml, so a
     missing or red `CI gate` there is expected — mark it ready / merge
     origin/main in, then confirm CI actually started. -->

## Summary

<!-- 1–3 sentences on what this PR does and why. -->

## Issues

<!-- `Fixes #N` when this PR finishes an issue; GitHub closes it on merge.
     `Part of #N` when it does some of an issue's checklist, followed by the
     exact checkbox lines it completes, one `- ` line each. While the PR is
     open the issue-progress workflow labels the issue `in-flight` and links
     the PR; when it merges, it ticks those boxes and removes the label.
     Example:
       Part of #12
       - Add the export button -->

## Changes

<!-- Bulleted list of the user-visible or developer-visible changes. -->

-
-

## Surface touched

- [ ] Application code (`src/` once it lands)
- [ ] Database migrations
- [ ] Infrastructure (`infra/`)
- [ ] Operator scripts (`bin/`)
- [ ] CI / GitHub Actions (`.github/`)
- [ ] E2E tests (`tests-e2e/`)
- [ ] Claude tooling (`.claude/`, `CLAUDE.md`)
- [ ] Docs only

## Data safety checklist

<!-- Tick what applies. Leave a row unticked if it genuinely doesn't apply,
     but don't delete it, so the next reviewer can see you considered it. -->

- [ ] No new path moves money (or: the new path is idempotent and writes an audit row)
- [ ] No new query reads tenant-scoped data without scoping (or: the scoping helper is used)
- [ ] No new endpoint is mounted before the auth middleware
- [ ] No raw DB error text, token, PII or banking data in a response or a log
- [ ] No secret has a hardcoded fallback (`process.env.X || "..."`, `os.environ.get("X", "...")`)
- [ ] No real customer / client data and no secret in any committed file (fixtures are synthetic)
- [ ] Money columns / variables use a fixed-precision type, not `float`/`number`

## Docs

- [ ] Docs that describe the changed behaviour are updated in this PR (or: none do)
- [ ] A non-obvious trade-off is recorded in the decision log (or: there wasn't one)

## Test plan

<!-- The targeted commands you ran for the area you changed. CI runs the full suite. -->

- [ ] Targeted tests for the changed area pass locally (commands below)
- [ ] Manual walkthrough on the affected surface (describe below)
- [ ] Screenshots attached for UI changes

<!-- Commands run / walkthrough notes: -->
