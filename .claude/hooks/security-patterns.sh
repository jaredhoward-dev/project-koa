#!/usr/bin/env bash
# .claude/hooks/security-patterns.sh
#
# Cheap, fast grep checks for regressions the project's rules forbid, run as
# a PostToolUse hook on Edit / Write / MultiEdit (.claude/settings.json) so a
# violation surfaces to Claude before the next turn.
#
# It never blocks work: PostToolUse runs after the edit has happened, so
# exit 2 only shows the findings to Claude as feedback. Anything the hook
# can't parse (no jq, no file path, a deleted file) exits 0.
#
# Rules are greps for bug classes with a stable textual shape. Each states
# WHY it exists and the safer alternative. They complement, never replace,
# the real guards (tests, lint, review agents): the hook's job is to catch
# the regression at edit time instead of at test time.
#
# ---------------------------------------------------------------------------
# Base-owned mechanism, project-owned rules
# ---------------------------------------------------------------------------
# This file is owned by the templates repo's `base` branch, and a template
# sync replaces it. Don't add project rules here. Put them in
#
#     .claude/hooks/security-patterns.local.sh
#
# which base never ships, so a sync never touches it. Start from
# security-patterns.local.sh.example beside this file. The local file is
# sourced (bash) after the defaults below are set and may:
#
#   SKIP_GLOBS+=('/path/to/byte-exact-fixtures/*')  # repo-relative, leading /
#   SCAN_GLOBS+=('*.vue')                            # extra file types to scan
#   DISABLE_RULES+=('machine-path')                  # turn off a built-in rule
#   project_rules() { ... }                          # extra rules, see below
#
# Inside project_rules, $REL is the repo-relative path with a leading /
# (e.g. /backend/src/app.ts), $IS_TEST is 1 for test files, and two helpers
# do the work:
#
#   lines '<ERE>'                     line numbers matching, comment lines skipped
#   register <rule> <line> <why> <fix> record a finding (honours noqa)
#
# Bypass one line: append `noqa: <rule_name>` (with a short reason) in a
# comment on that line.
#
# Exit codes: 0 no findings (or file out of scope); 2 findings on stderr.
#
# Test: bash .claude/hooks/security-patterns.test.sh

set -uo pipefail

command -v jq >/dev/null 2>&1 || exit 0

INPUT="$(cat || true)"
FILE="$(printf '%s' "$INPUT" | jq -r '.tool_input.file_path // empty' 2>/dev/null || true)"
[[ -n "$FILE" && "$FILE" != "null" ]] || exit 0

# Repo-relative form for scoping, whether the path came in absolute or not.
ROOT="${CLAUDE_PROJECT_DIR:-$PWD}"
REL="${FILE#"$ROOT"/}"
REL="/${REL#/}"

# ----- Defaults (the local file may extend these) ---------------------------
SKIP_GLOBS=('*/node_modules/*' '*/dist/*' '*/build/*' '*/.svelte-kit/*' '*/coverage/*' '*/.terraform/*')
SCAN_GLOBS=('*.ts' '*.tsx' '*.js' '*.jsx' '*.mjs' '*.cjs' '*.svelte' '*.py' '*.go' '*.rs' '*.dart' '*.sh')
TEST_GLOBS=('*.test.*' '*.spec.*' '*_test.*' '*/__tests__/*' '*/tests/*' '*/fixtures/*')
DISABLE_RULES=()
# Lines whose first non-blank characters match this are comments and skipped.
COMMENT_RE='(//|\*|/\*|#)'

LOCAL_RULES="$ROOT/.claude/hooks/security-patterns.local.sh"
# shellcheck source=/dev/null
[[ -f "$LOCAL_RULES" ]] && source "$LOCAL_RULES"

matches_any() {
  local path="$1" glob; shift
  for glob in "$@"; do
    # shellcheck disable=SC2053
    [[ "$path" == $glob ]] && return 0
  done
  return 1
}

matches_any "$REL" "${SKIP_GLOBS[@]}" && exit 0
matches_any "$REL" "${SCAN_GLOBS[@]}" || exit 0
[[ -f "$FILE" ]] || exit 0

IS_TEST=0
matches_any "$REL" "${TEST_GLOBS[@]}" && IS_TEST=1

FINDINGS=""

rule_enabled() {
  local r
  for r in "${DISABLE_RULES[@]}"; do [[ "$r" == "$1" ]] && return 1; done
  return 0
}

register() {
  local rule="$1" lineno="$2" why="$3" fix="$4" content
  rule_enabled "$rule" || return 0
  content="$(sed -n "${lineno}p" "$FILE" 2>/dev/null || true)"
  if grep -qE "noqa:[[:space:]]*${rule}\b" <<<"$content"; then
    return 0
  fi
  FINDINGS+="  [${rule}] ${REL#/}:${lineno}
    why: ${why}
    fix: ${fix}

"
}

# Line numbers of lines matching $1 that aren't comment lines.
lines() {
  grep -nE "$1" "$FILE" 2>/dev/null | grep -vE "^[0-9]+:[[:space:]]*${COMMENT_RE}" | cut -d: -f1 || true
}

# ===== Built-in rules (generic; disable via DISABLE_RULES) ==================

# Why: a hard-coded path into someone's machine works only there, and is
# how a private file's location (or a fixture copied from it) ends up in
# git. Applies to tests too.
if rule_enabled machine-path; then
  for ln in $(lines "['\"\`](/home/|/Users/|[A-Za-z]:\\\\\\\\Users)"); do
    register "machine-path" "$ln" \
      "Hard-coded path into a user's machine: it works nowhere else and can leak private data locations into git" \
      "Read the location from an env var or config (skip the test when it is unset), or use a synthetic fixture"
  done
fi

# ===== Project rules (.claude/hooks/security-patterns.local.sh) =============
if declare -F project_rules >/dev/null; then
  project_rules
fi

if [[ -n "$FINDINGS" ]]; then
  {
    echo "Pattern hook flagged the change to ${REL#/}:"
    echo
    printf '%s' "$FINDINGS"
    echo "If a rule is wrong here, add 'noqa: <rule_name>' with a short reason in a comment on that line. Rules: .claude/hooks/security-patterns.sh and security-patterns.local.sh"
  } >&2
  exit 2
fi
exit 0
