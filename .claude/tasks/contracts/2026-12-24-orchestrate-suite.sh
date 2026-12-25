#!/usr/bin/env bash
# Oracle of criterion 13: every suite through `make test suite=`, ten at a time.
# A fresh worktree lacks the ignored skills/darwin-skill link (run-reconcile
# T6c) and bun is off the non-login PATH: both are environment, set up here.
set -uo pipefail
cd "$(git rev-parse --show-toplevel)" || exit 1
export PATH="$HOME/.bun/bin:$PATH"
logs="$(mktemp -d)" || exit 1
run_one() {
  make test suite="$1" > "$2/$(basename "$1").log" 2>&1 || echo "RED $1"
}
export -f run_one
reds="$(printf '%s\n' lib/tests/*.test.sh lib/seo-data/*.test.sh \
  lib/gitflow-test.sh lib/tests/run-*.sh \
  skills/prune-memory/tests/run-deterministic.sh |
  xargs -P 10 -I{} bash -c 'run_one "$1" "$2"' _ {} "$logs")"
if [ -n "$reds" ]; then printf '%s\nlogs: %s\n' "$reds" "$logs"; exit 1; fi
echo C13-OK
