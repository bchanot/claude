#!/usr/bin/env bash
# lib/tests/orchestrate-flow.test.sh — the git side of an orchestration, end
# to end, with real `finish` runs on throwaway repos: three lots in linked
# worktrees, the assembly test, a progressive integration, the release of a
# dependent lot, the cleanup, and a classic project beside it. The commands
# are the ones skills/orchestrate/references/integrate.md gives.
# shellcheck disable=SC2016,SC2034
# (chk evals its second argument: single quotes and "unused" names are meant.)
set -uo pipefail
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
GF="$ROOT/lib/gitflow.sh"
ORCH="$ROOT/lib/orchestration.sh"
FLOOR="$ROOT/lib/floor-guard.sh"
WORK="$(mktemp -d)" || exit 1; trap 'rm -rf "$WORK"' EXIT
pass=0; fail=0
chk() {
  if eval "$2"; then pass=$((pass+1)); echo "PASS $1"
  else fail=$((fail+1)); echo "FAIL $1 [ $2 ]"; fi
}

# mkrepo <name> → main + develop, a bare origin, develop checked out
mkrepo() {
  R="$WORK/$1"
  git init -q --bare -b main "$R.git"; git init -q -b main "$R"
  cd "$R" || exit 1
  git config user.email t@t; git config user.name t
  git config core.hooksPath /dev/null
  mkdir -p src test
  echo base > src/base.txt; echo 'expect(1).toBe(1);' > test/base.test.js
  printf '.env\nnode_modules/\n' > .gitignore
  git add -A; git commit -q -m base; git remote add origin "$R.git"
  git branch develop; git push -q -u origin main develop
  git checkout -q develop
}
# lot <id> <slug> <start> → worktree $R/.claude/worktrees/agent-<id> standing
# on an unrelated branch, as the harness gives it, then the lot's own branch
lot() {
  local wt="$R/.claude/worktrees/agent-$1"
  git worktree add -q -b "worktree-agent-$1" "$wt" main
  ( cd "$wt" && bash "$GF" start feature "$2" --at "$3" ) >/dev/null 2>&1
}
# work <id> <file> <text> → one commit in the lot's worktree, pushed
work() {
  ( cd "$R/.claude/worktrees/agent-$1" && mkdir -p "$(dirname "$2")" \
      && echo "$3" > "$2" && git add "$2" && git commit -q -m "$1: $2" \
      && git push -q origin HEAD )
}
tip() { git rev-parse "$1"; }
# state <row>... → the state file; a row is "lot|state|after|branch|start|commit|n"
state() {
  local row l s a b st c n f="$R/.claude/tasks/orchestration.md"
  mkdir -p "$R/.claude/tasks"
  {
    printf '%s\n' '# ORCHESTRATION: demo' '- status: active' \
      '- updated: 2026-12-24 10:00' '' '## LOTS' \
      '| lot | goal | state | after | branch | start | commit | worktree | agent | checks | next |' \
      '|---|---|---|---|---|---|---|---|---|---|---|'
    for row in "$@"; do
      IFS='|' read -r l s a b st c n <<<"$row"
      [ "$n" = - ] || n="$R/.claude/worktrees/agent-$n"
      echo "| $l | demo | $s | $a | $b | $st | $c | $n | - | - | - |"
    done
  } > "$f"
}
orch() { bash "$ORCH" "$@"; }
gaps() { orch check 2>/dev/null | awk '{print $1 ":" $2}' | sort | tr '\n' ' '; }
# integrate <id> <branch> → what the skill runs, one lot, main checkout
integrate() {
  git -C "$R/.claude/worktrees/agent-$1" switch -q --detach \
    && git checkout -q "$2" && bash "$GF" finish >/dev/null 2>&1
}

# ── three lots, the third depends on the first ────────────────────────────
mkrepo shop
CLAUDE_PID=$$ orch claim >/dev/null 2>&1
start="$(tip develop)"
lot 1 cart "$start"; lot 2 label "$start"
work 1 src/cart.txt cart; work 1 test/cart.test.js 'expect(2).toBe(2);'
work 2 src/label.txt label
a="$(tip feature/cart)"; b="$(tip feature/label)"
state "L1|ready|-|feature/cart|$start|$a|1" \
      "L2|ready|-|feature/label|$start|$b|2" \
      "L3|waiting-lot|L1|feature/discount|-|-|-"
chk "start commit is the expected one, twice" \
  '[ "$(git merge-base feature/cart develop)" = "$start" ] && [ "$(git merge-base feature/label develop)" = "$start" ]'
chk "the main checkout stayed on develop, clean" \
  '[ "$(git branch --show-current)" = develop ] && [ -z "$(git status --porcelain)" ]'
chk "check: no gap" '[ -z "$(gaps)" ]'

# ── assembly: same content as the merges that follow ──────────────────────
sha="$(bash "$GF" assemble feature/cart feature/label 2>/dev/null)"
git worktree add -q --detach "$R/.claude/worktrees/assembly" "$sha"
chk "the assembly holds both lots" \
  '[ -f .claude/worktrees/assembly/src/cart.txt ] && [ -f .claude/worktrees/assembly/src/label.txt ]'
chk "floor-guard is clean on the assembly" \
  '( cd .claude/worktrees/assembly && bash "$FLOOR" develop ) >/dev/null 2>&1'
chk "develop did not move" '[ "$(tip develop)" = "$start" ]'

# ── progressive integration: one lot, then the other ──────────────────────
echo SECRET=dummy > .claude/worktrees/agent-1/.env
before="$(tip develop)"
integrate 1 feature/cart; rc=$?
chk "first lot merged, back on develop" \
  '[ "$rc" -eq 0 ] && [ "$(git branch --show-current)" = develop ] && [ -f src/cart.txt ]'
chk "check: the merge is seen, the other lot is untouched" \
  'case " $(gaps)" in *" MERGED:L1 "*) ! gaps | grep -q "L2" ;; *) false ;; esac'
integrate 2 feature/label; rc=$?
chk "second lot merged on a develop that moved" \
  '[ "$rc" -eq 0 ] && [ -f src/label.txt ]'
chk "the result is the tested assembly" \
  'git diff --quiet "$sha" develop -- . ":(exclude).claude"'
chk "develop and origin/develop agree" \
  '[ "$(tip develop)" = "$(git -C "$R.git" rev-parse develop)" ]'
chk "both lot branches are gone here and on origin" \
  '[ -z "$(git branch --list "feature/*")" ] && [ -z "$(git -C "$R.git" branch --list "feature/*")" ]'
git worktree add -q --detach "$R/.claude/worktrees/after" develop
chk "floor-guard is clean on the merged series" \
  '( cd .claude/worktrees/after && bash "$FLOOR" "$before" ) >/dev/null 2>&1'

# ── the dependent lot starts from the merged result ───────────────────────
now="$(tip develop)"
lot 3 discount "$now"
chk "the dependent lot holds the lot it waited for" \
  '[ -f .claude/worktrees/agent-3/src/cart.txt ] && [ "$(git merge-base feature/discount develop)" = "$now" ]'
state "L1|integrated|-|feature/cart|$start|$a|1" \
      "L2|integrated|-|feature/label|$start|$b|2" \
      "L3|available|L1|feature/discount|$now|-|3"
chk "check: an integrated lot is found in develop, the new one is not merged" \
  '! gaps | grep -qE "NOT_MERGED|MERGED:L3"'

# ── cleanup: what is only there stays there ───────────────────────────────
out="$(bash "$GF" worktree-remove .claude/worktrees/agent-1 2>&1)"; rc=$?
chk "a merged lot whose worktree holds an ignored .env is kept and named" \
  '[ "$rc" -eq 5 ] && [ -f .claude/worktrees/agent-1/.env ] && printf "%s" "$out" | grep -q "\.env"'
chk "its content is never printed" '! printf "%s" "$out" | grep -q dummy'
bash "$GF" worktree-remove .claude/worktrees/agent-2 >/dev/null 2>&1; rc=$?
chk "a merged lot with nothing left is removed" \
  '[ "$rc" -eq 0 ] && [ ! -e .claude/worktrees/agent-2 ]'
bash "$GF" worktree-remove .claude/worktrees/assembly >/dev/null 2>&1; rc=$?
chk "the assembly worktree is removed" \
  '[ "$rc" -eq 0 ] && [ ! -e .claude/worktrees/assembly ]'
bash "$GF" delete worktree-agent-2 >/dev/null 2>&1; rc=$?
chk "the harness branch of a finished agent goes through delete" \
  '[ "$rc" -eq 0 ] && [ -z "$(git branch --list worktree-agent-2)" ]'

# ── a dropped lot keeps its work ──────────────────────────────────────────
work 3 src/discount.txt discount
bash "$GF" worktree-remove .claude/worktrees/agent-3 >/dev/null 2>&1; rc=$?
chk "a pushed lot frees its folder and keeps its branch" \
  '[ "$rc" -eq 0 ] && git show feature/discount:src/discount.txt >/dev/null'
bash "$GF" delete feature/discount >/dev/null 2>&1; rc=$?
chk "an unmerged branch is refused by delete, and stays" \
  '[ "$rc" -eq 5 ] && [ -n "$(git branch --list feature/discount)" ]'

# ── an uncommitted change survives a new agent ────────────────────────────
lot 4 notes "$(tip develop)"
W4="$R/.claude/worktrees/agent-4"
echo edit >> "$W4/src/base.txt"; echo new > "$W4/src/new.txt"
seen="$(git -C "$W4" status --porcelain)"
patch="$(orch snapshot "$W4" L4 2>/dev/null)"
chk "snapshot leaves the worktree as it was" \
  '[ -f "$patch" ] && [ "$(git -C "$W4" status --porcelain)" = "$seen" ]'
orch hold "$W4" L4 >/dev/null 2>&1; rc=$?
chk "hold keeps the harness away" \
  '[ "$rc" -eq 0 ] && git worktree list --porcelain | grep -q "^locked orchestrate L4"'
bash "$GF" worktree-remove "$W4" >/dev/null 2>&1; rc=$?
chk "a worktree with unsaved work is kept, and still held" \
  '[ "$rc" -eq 5 ] && [ -f "$W4/src/new.txt" ] && git worktree list --porcelain | grep -q "^locked orchestrate L4"'

# ── a classic project beside it ───────────────────────────────────────────
mkrepo classic
bash "$GF" start feature solo >/dev/null 2>&1
echo solo > src/solo.txt; git add src/solo.txt; git commit -q -m solo
bash "$GF" finish >/dev/null 2>&1; rc=$?
chk "start and finish work as before" \
  '[ "$rc" -eq 0 ] && [ -f src/solo.txt ] && [ "$(git branch --show-current)" = develop ]'
orch check >/dev/null 2>&1; rc=$?
chk "no state file: check says so and creates nothing" \
  '[ "$rc" -eq 3 ] && [ -z "$(git status --porcelain)" ] && [ ! -e .claude ]'
chk "no state file: no banner line" '[ -z "$(orch banner "$R" 2>&1)" ]'

echo "PASS=$pass FAIL=$fail"
[ "$fail" -eq 0 ]
