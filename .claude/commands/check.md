---
description: Pre-commit gate — runs code-reviewer + test-gap-checker + doc-hygiene-checker in parallel against the working diff, plus migration-coordinator, ui-reviewer and any project domain reviewer when the diff reaches their surface. Advisory output. Cheaper than /safe-edit; use it before every non-trivial commit.
---

Run a parallel multi-agent audit on the working diff, aggregate findings, and report. Advisory only — you don't apply fixes here, the user decides which to land.

## When to use this command

**Right fit:**
- Right before committing a non-trivial change.
- After a bug fix lands, to confirm a regression test went with it.
- After a feature change, to confirm coverage and docs went with it.

**Wrong fit — refuse:**
- Trivial diffs (typos, comment edits, dep-version bumps with no source change). The agents skip these, and running the command burns ~30s of agent time for nothing.
- Empty `git status` — there's nothing to audit. Tell the user.

## What this command does NOT do

- It does NOT apply any fixes. Each agent is read-only by design. The output is a list of gaps; the user picks what to fix.
- It does NOT replace `/safe-edit`'s coder ↔ reviewer loop. `/safe-edit` is for security-sensitive, migration, or money-path changes that warrant the 2-3x cost of a fix-and-re-review cycle. `/check` is the lighter pre-commit gate.

## Procedure

### 1. Sanity-check the diff exists

Run `git status`. If both staged and unstaged are empty, abort: tell the user there's nothing to audit.

### 2. Confirm it's not trivial

If the diff is trivial (typo, comment, single-line dep bump, generated-file regen only), abort with a one-line "trivial — skipping `/check`" message. The agents would each independently bail on the same diff.

### 3. Spawn the agents in parallel

Send a single message with one Agent tool call per agent. Always the three engineering gates (`.claude/agents/engineering/`):

- `code-reviewer` — prompt: "Review the working diff against this project's documented conventions. Output the strict format from your spec."
- `test-gap-checker` — prompt: "Audit the working diff for missing unit / integration / e2e test surface per the root CLAUDE.md tests-and-docs rule. Output the format from your spec."
- `doc-hygiene-checker` — prompt: "Audit the working diff against the root CLAUDE.md doc-update rule. Output which docs need updating."

Plus, only when the diff reaches their surface (`git diff --name-only` + `git diff --staged --name-only`):

| Agent | Spawn when the diff touches |
|---|---|
| `migration-coordinator` (engineering) | anything under the migrations directory — name the file in the prompt |
| `ui-reviewer` (design), if the project has it | a screen or component's markup or styles (not only its logic) |
| a project domain reviewer (e.g. a money-path or derived-numbers reviewer), if the project has one | the surface its spec names — list the paths here when you adapt this command |

Prompt each conditional agent with "Review the working diff. Output the format from your spec." Skip an agent whose surface the diff doesn't reach — it bails on an irrelevant diff anyway.

If the change is already committed on a branch rather than sitting in the working tree, say so in every prompt ("the diff is `git diff origin/main...HEAD`"), or the agents will see an empty working diff.

Parallel because they're independent — every agent only reads the diff and the files around it.

**Per-lane scratchpad.** Every lane of this fan-out inherits ONE scratchpad path from the session, and `isolation: "worktree"` does not separate it — a bare filename written by one lane is read back by another. Name each lane's own `<scratchpad>/<lane-slug>/` in its prompt and tell it to keep every temporary file there, never in the scratchpad root or `/tmp`. A lane that mutates a file to test something restores it with `git checkout HEAD -- <path>`, never a `.bak` copy (root CLAUDE.md, working alongside other sessions).

### 4. Aggregate

When every agent returns, build a single short report:

```
## /check report

**Change:** <one-sentence summary, take from whichever agent said it best>

### Code review (`code-reviewer`)
Status: <CLEAN | NEEDS_CHANGES>
<verbatim findings list, or "no concrete findings">

### Test gaps (`test-gap-checker`)
<verbatim verdicts list, or "test surface is consistent">

### Doc gaps (`doc-hygiene-checker`)
<verbatim verdicts list, or "doc set is clean">

### Migration (`migration-coordinator`) / UI (`ui-reviewer`) / <domain reviewer>
<one section per conditional agent that ran, verbatim; omit the ones that didn't>

### Recommendation
<one of:>
- Every agent came back clean — ready to commit.
- Code review and docs are clean; <N> test gap(s) — the user should decide whether to land tests now or in a follow-up.
- <N> code-review finding(s) — apply or push back before committing.
- Multiple gaps across review / tests / docs — list and let the user pick.
```

### 5. Hand off

Ask the user how they want to proceed. **Do not** apply any fixes automatically. Do not commit.

## Tone

Don't narrate the parallel-agent fan-out in user-facing text. The user sees:
- A one-line "Running review + test-gap + doc-hygiene checks…" (naming any conditional reviewer that also runs)
- The aggregated report.
- A short "Want me to apply the test gaps? Land it as-is? Add a follow-up task?" question at the end.
