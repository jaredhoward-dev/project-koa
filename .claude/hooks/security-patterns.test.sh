#!/usr/bin/env bash
# Tests for security-patterns.sh's mechanism: the built-in rule fires on a
# sample, stays quiet on clean code and comments, honours `noqa`, never
# fails on input it can't use, and a project's security-patterns.local.sh
# can add skip globs, scan globs, rules, and disable a built-in rule.
#
# Each case runs against a throwaway repo root, so the project's own local
# rules are never loaded here; test those in security-patterns.local.test.sh.
#
# Run: bash .claude/hooks/security-patterns.test.sh
set -uo pipefail

HOOK="$(cd "$(dirname "$0")" && pwd)/security-patterns.sh"
ROOT="$(mktemp -d)"
trap 'rm -rf "$ROOT"' EXIT
fail=0

# write <repo-relative path> <content>
write() { mkdir -p "$ROOT/$(dirname "$1")"; printf '%s\n' "$2" > "$ROOT/$1"; }

# expect <exit code> <rule or -> <repo-relative path> [raw stdin]
expect() {
  local want="$1" rule="$2" rel="$3" input out code
  input="${4:-$(printf '{"tool_name":"Edit","tool_input":{"file_path":"%s"}}' "$ROOT/$rel")}"
  out="$(printf '%s' "$input" | CLAUDE_PROJECT_DIR="$ROOT" bash "$HOOK" 2>&1)"; code=$?
  if [[ "$code" != "$want" ]] || { [[ "$rule" != - ]] && ! grep -q "\[$rule\]" <<<"$out"; }; then
    echo "FAIL: $rel expected exit $want [$rule], got $code"; echo "$out" | sed 's/^/    /'; fail=1
  else
    echo "ok: $rel -> $code $rule"
  fi
}

# --- Built-in rule, no local file ------------------------------------------
write src/a.ts "const dir = '/home/someone/data';"
expect 2 machine-path src/a.ts
write src/a.test.ts "const dir = '/Users/someone/data';"
expect 2 machine-path src/a.test.ts
write src/b.py "path = \"/home/someone/data\""
expect 2 machine-path src/b.py
write src/c.ts "const dir = process.env.DATA_DIR;"
expect 0 - src/c.ts
write src/d.ts "// e.g. '/home/someone/data' in prose"
expect 0 - src/d.ts
write src/e.ts "const dir = '/home/ci/fixed'; // noqa: machine-path CI image layout"
expect 0 - src/e.ts
write node_modules/x/f.js "const dir = '/home/someone';"
expect 0 - node_modules/x/f.js
write README.md "'/home/someone' in prose"
expect 0 - README.md
expect 0 - src/gone.ts
expect 0 - - 'not json'
expect 0 - - '{"tool_input":{}}'

# --- A project's local rules -----------------------------------------------
write .claude/hooks/security-patterns.local.sh "$(cat <<'LOCAL'
SKIP_GLOBS+=('/fixtures-exact/*')
SCAN_GLOBS+=('*.vue')
DISABLE_RULES+=('machine-path')
project_rules() {
  if [[ "$REL" == /core/* && $IS_TEST -eq 0 ]]; then
    for ln in $(lines "Math\.random\("); do
      register "core-nondeterminism" "$ln" "chance in the core" "pass randomness in"
    done
  fi
}
LOCAL
)"
write core/g.ts "const r = Math.random();"
expect 2 core-nondeterminism core/g.ts
write core/g.test.ts "const r = Math.random();"
expect 0 - core/g.test.ts
write core/h.ts "const r = Math.random(); // noqa: core-nondeterminism seeded elsewhere"
expect 0 - core/h.ts
write core/i.vue "const r = Math.random();"
expect 2 core-nondeterminism core/i.vue
write fixtures-exact/core/j.ts "const r = Math.random();"
expect 0 - fixtures-exact/core/j.ts
# machine-path is disabled by the local file.
expect 0 - src/a.ts

exit $fail
