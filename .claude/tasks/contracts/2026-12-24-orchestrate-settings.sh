#!/usr/bin/env bash
# Oracle of criterion 10: settings.json minus the two additions is the base's.
set -uo pipefail
cd "$(git rev-parse --show-toplevel)" || exit 1
base="$(git show 3bfbc08:settings.json | jq -S .)" || exit 1
now="$(jq -S 'del(.worktree) | .hooks.PreToolUse |= map(select(
  [.hooks[].command] != ["bash ~/.claude/hooks/worktree-guard.sh"]))' \
  settings.json)" || exit 1
[ "$base" = "$now" ] || { echo "settings.json differs elsewhere"; exit 1; }
[ "$(jq -r .worktree.baseRef settings.json)" = head ] || exit 1
grep -q 'worktree-guard.sh' settings.json || exit 1
git diff --quiet 3bfbc08 -- CLAUDE.global.md || exit 1
echo C10-OK
