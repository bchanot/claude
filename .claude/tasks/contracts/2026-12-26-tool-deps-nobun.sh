#!/usr/bin/env bash
# Oracle of criterion 4: without bun on the PATH, the three suites that need it
# are red and say so. Run from the worktree that holds them.
set -uo pipefail
cd "$(git rev-parse --show-toplevel)" || exit 1
kept=""; rest="$PATH:"
while [ -n "$rest" ]; do
  dir="${rest%%:*}"; rest="${rest#*:}"
  if [ -n "$dir" ] && [ ! -x "$dir/bun" ]; then kept="$kept:$dir"; fi
done
kept="${kept#:}"
if PATH="$kept" command -v bun >/dev/null; then echo "bun still found"; exit 1; fi
bad=0
for suite in lib/tests/memory.test.sh lib/tests/memory-feedback.test.sh \
  skills/prune-memory/tests/run-deterministic.sh; do
  out="$(PATH="$kept" make test suite="$suite" 2>&1)"; rc=$?
  case "$rc/$out" in
    0/*) echo "green without bun: $suite"; bad=1 ;;
    *"bun not on PATH: make doctor"*) echo "red, reason given: $suite" ;;
    *) echo "red, no reason given: $suite"; bad=1 ;;
  esac
done
[ "$bad" -eq 0 ] || exit 1
echo NO-BUN-IS-RED-OK
