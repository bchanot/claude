#!/usr/bin/env bash
# lib/tests/mods.test.sh — every mods/<name>/ plugin: the manifest name
# equals the folder, skills/<name> is the relative loading symlink
# ../mods/<name>, and (when the CLI offers `claude plugin test`) the mod
# passes `claude plugin validate --strict` (per-file warnings are errors; the
# advisory plugin-directory section does not change the exit code) and
# `claude plugin test`.
# MODS_ROOT overrides the repo root (fixture controls). Fails when no mod
# is found, so it can never pass vacuously.
set -u
ROOT="${MODS_ROOT:-$(cd "$(dirname "$0")/../.." && pwd)}"
CLI_TIMEOUT=120
pass=0; fail=0
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
ok() { pass=$((pass+1)); echo "PASS $1"; }
ko() { fail=$((fail+1)); echo "FAIL $1"; }
check() { if [ "$2" = "$3" ]; then ok "$1"; else ko "$1: got[$2] want[$3]"; fi; }

# bounded CMD...: stdout+stderr on stdout, rc 124 on timeout.
# stdin from /dev/null: a CLI touching an inherited tty from timeout's
# background group gets SIGTTOU, which stops timeout too.
bounded() {
  local t
  t=$(command -v timeout || command -v gtimeout || true)
  if [ -n "$t" ]; then "$t" "$CLI_TIMEOUT" "$@" </dev/null 2>&1; return; fi
  local out rc=0 pid i=0
  out=$(mktemp) || return 1
  "$@" </dev/null >"$out" 2>&1 & pid=$!
  while kill -0 "$pid" 2>/dev/null && [ "$i" -lt "$CLI_TIMEOUT" ]; do
    sleep 1; i=$((i+1))
  done
  if kill -0 "$pid" 2>/dev/null; then kill "$pid" 2>/dev/null; rc=124
  else wait "$pid" || rc=$?; fi
  cat "$out"; rm -f "$out"; return "$rc"
}

# validate_strict DIR: output in STRICT_OUT, rc of the CLI (124 = timeout).
validate_strict() {
  STRICT_OUT=$(bounded claude plugin validate --strict "$1")
}

manifest_name() {
  python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("name",""))' \
    "$1" 2>/dev/null
}

# cli_unavailable: prints the reason and returns 0 when the capability is missing.
cli_unavailable() {
  command -v claude >/dev/null 2>&1 || { echo "claude not found"; return 0; }
  local rc=0 out
  out=$(bounded claude plugin test --help) || rc=$?
  [ "$rc" -eq 124 ] && { echo "probe timed out after ${CLI_TIMEOUT}s"; return 0; }
  # An unknown subcommand prints the generic `claude plugin` usage with rc 0:
  # only the command's own usage line proves it exists.
  if [ "$rc" -ne 0 ] || ! printf '%s' "$out" | grep -q 'claude plugin test'; then
    echo "no 'claude plugin test' command"; return 0
  fi
  return 1
}

# failed_names OUTPUT: one line per `(fail) <name> [<time>]` of plugin test,
# then its "slow:" figures when the next line holds them.
failed_names() {
  printf '%s\n' "$1" | awk '
    /^\(fail\) / {
      sub(/^\(fail\) /, ""); sub(/ \[[^]]*\]$/, "")
      print "  failed: " $0; named = 1; next
    }
    named && /^ *(Error: )?slow: / {
      sub(/^ *(Error: )?/, ""); print "    " $0
    }
    { named = 0 }'
}

# observed_times OUTPUT: each TIME test with the duration plugin test prints
# beside it (the whole test, as observed).
observed_times() {
  printf '%s\n' "$1" | sed -nE \
    's/^\((pass|fail)\) (TIME.*) \[([0-9.]+m?s)\]$/  time: \3 \2 (\1)/p'
}

check_cli() {
  local name="$1" dir="$2" out rc=0
  validate_strict "$dir" || rc=$?
  if [ "$rc" -eq 124 ]; then ko "$name: validate timed out after ${CLI_TIMEOUT}s"
  elif [ "$rc" -ne 0 ]; then
    local detail
    detail=$(printf '%s' "$STRICT_OUT" | grep -E '^(✘|error:|⚠ Found)' \
      | head -2 | tr '\n' ' ')
    detail="$detail (rerun: claude plugin validate --strict $dir)"
    ko "$name: validate --strict rc=$rc: $detail"
  else ok "$name: validate --strict passed"; fi
  rc=0
  out=$(bounded claude plugin test "$dir") || rc=$?
  if [ "$rc" -eq 124 ]; then ko "$name: plugin test timed out after ${CLI_TIMEOUT}s"
  elif [ "$rc" -ne 0 ]; then
    ko "$name: plugin test rc=$rc: $(printf '%s' "$out" | tail -3 | tr '\n' ' ')"
    failed_names "$out"
    observed_times "$out"
  else ok "$name: plugin test passed"; observed_times "$out"; fi
}

# strict_discriminates: --strict must fail per-file warnings, pass a clean one.
strict_discriminates() {
  local rc
  mkdir -p "$WORK/warnfix/.claude-plugin" "$WORK/cleanfix/.claude-plugin"
  echo '{"name":"warnfix"}' > "$WORK/warnfix/.claude-plugin/plugin.json"
  echo '{"name":"cleanfix","version":"0.1.0","description":"d",'\
'"author":{"name":"x"}}' > "$WORK/cleanfix/.claude-plugin/plugin.json"
  rc=0; validate_strict "$WORK/cleanfix" || rc=$?
  if [ "$rc" -eq 124 ]; then ko "strict control: validate timed out"
  else check "strict control: clean fixture passes --strict" "$rc" 0; fi
  rc=0; validate_strict "$WORK/warnfix" || rc=$?
  if [ "$rc" -eq 124 ]; then ko "strict control: validate timed out"
  else check "strict control: per-file warnings fail --strict" "$rc" 1; fi
}

# fixture_run NAME TEST...: check_cli over a throwaway mod holding TEST lines.
# The caller takes it in a subshell: the fixture's FAIL is not ours.
fixture_run() {
  local name="$1" dir="$WORK/$1"; shift
  mkdir -p "$dir/.claude-plugin" "$dir/hooks"
  echo "{\"name\":\"$name\"}" > "$dir/.claude-plugin/plugin.json"
  echo '{"modules":["./register.ts"]}' > "$dir/hooks/hooks.json"
  echo 'export default function register() {}' > "$dir/hooks/register.ts"
  printf '%s\n' "import { test, expect } from 'claude-code/testing'" "$@" \
    > "$dir/hooks/register.test.ts"
  check_cli "$name" "$dir"
}

# shown PREFIX OUTPUT: the lines starting with PREFIX, durations blanked.
shown() {
  printf '%s\n' "$2" | grep "^$1" | sed -E 's/: [0-9.]+m?s /: N /'
}

# failures_are_reported: a failing test is named, with its "slow:" figures;
# every TIME test shows its duration, on a red run and on a green one.
failures_are_reported() {
  local out
  out=$(fixture_run failfix \
    "test('fixture passes', () => { expect(1).toBe(1) })" \
    "test('fixture fails on purpose', () => { expect(1).toBe(2) })" \
    "test('TIME over', () => { throw new Error('slow: least work 9 ms') })")
  check "failing control: the failing test is named" \
    "$(shown '  failed: ' "$out")" \
    $'  failed: fixture fails on purpose\n  failed: TIME over'
  check "failing control: the slow figures follow the name" \
    "$(shown '    slow: ' "$out")" "    slow: least work 9 ms"
  check "failing control: a red run shows the durations" \
    "$(shown '  time: ' "$out")" "  time: N TIME over (fail)"
  out=$(fixture_run timefix \
    "test('plain', () => { expect(1).toBe(1) })" \
    "test('TIME quick', () => { expect(1).toBe(1) })")
  check "passing control: a green run shows the durations" \
    "$(shown '  time: ' "$out")" "  time: N TIME quick (pass)"
}

manifests=()
for m in "$ROOT"/mods/*/.claude-plugin/plugin.json; do
  [ -f "$m" ] && manifests+=("$m")
done
if [ "${#manifests[@]}" -eq 0 ]; then ko "no mod found under $ROOT/mods"; fi

use_cli=1
if reason=$(cli_unavailable); then
  use_cli=0
  echo "SKIP: claude plugin test unavailable ($reason) — validate/test not run"
fi
if [ "$use_cli" -eq 1 ]; then strict_discriminates; failures_are_reported; fi

for m in ${manifests[@]+"${manifests[@]}"}; do
  dir="$(dirname "$(dirname "$m")")"; name="$(basename "$dir")"
  check "$name: manifest name matches folder" "$(manifest_name "$m")" "$name"
  link="$ROOT/skills/$name"
  if [ -L "$link" ]; then
    check "$name: loading link target" "$(readlink "$link")" "../mods/$name"
  else ko "$name: skills/$name is not a symlink"; fi
  [ "$use_cli" -eq 1 ] && check_cli "$name" "$dir"
done

echo "mods: $pass pass, $fail fail"
[ "$fail" -eq 0 ]
