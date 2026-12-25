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
# fixture workflows without a gate word: this suite is about Git
export ORCH_SKILLS="$WORK/skills"
mkdir -p "$ORCH_SKILLS/tiny" "$ORCH_SKILLS/relay"
echo '## STEP 1 — DO' > "$ORCH_SKILLS/tiny/SKILL.md"
printf '## STEP %s\n' '1 — PLAN' '2 — BUILD' \
  > "$ORCH_SKILLS/relay/SKILL.md"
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
# state <row>... → the state file
# a row is "lot|state|after|branch|start|commit|n[|workflow]"; $LEDGER adds
# ledger lines, newline separated
state() {
  local row f="$R/.claude/tasks/orchestration.md"
  mkdir -p "$R/.claude/tasks"
  {
    printf '%s\n' '# ORCHESTRATION: demo' '- status: active' \
      '- updated: 2026-12-24 10:00' '' '## STEPS'
    printf -- '- L%s tiny/1 DO: done x\n' 1 2 3
    [ -z "${LEDGER:-}" ] || printf '%s\n' "$LEDGER"
    printf '\n## LOTS\n'
    printf '| lot | workflow | goal | state | after | branch | start |'
    printf ' commit | worktree | agent | checks | next |\n'
    printf '|---|---|---|---|---|---|---|---|---|---|---|---|\n'
    for row in "$@"; do state_row "$row"; done
  } > "$f"
}
state_row() {                   # <row>
  local l s a b st c n wf
  IFS='|' read -r l s a b st c n wf <<<"$1"
  [ "$n" = - ] || n="$R/.claude/worktrees/agent-$n"
  echo "| $l | ${wf:-tiny} | demo | $s | $a | $b | $st | $c | $n | - | - | - |"
}
orch() { bash "$ORCH" "$@"; }
# check exits 2 on a gap: under pipefail that would turn every `! gaps | grep`
# into a pass
gaps() {
  { orch check 2>/dev/null || true; } \
    | awk '{print $1 ":" $2}' | sort | tr '\n' ' '
}
# named <gap line prefix> → check prints such a line
named() { case $'\n'"$(orch check 2>/dev/null)" in *$'\n'"$1"*) ;;
  *) false ;; esac; }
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
  '[ "$(git merge-base feature/cart develop)" = "$start" ] &&
   [ "$(git merge-base feature/label develop)" = "$start" ]'
chk "the main checkout stayed on develop, clean" \
  '[ "$(git branch --show-current)" = develop ] &&
   [ -z "$(git status --porcelain)" ]'
chk "check: no gap" '[ -z "$(gaps)" ]'

# ── assembly: same content as the merges that follow ──────────────────────
sha="$(bash "$GF" assemble feature/cart feature/label 2>/dev/null)"
git worktree add -q --detach "$R/.claude/worktrees/assembly" "$sha"
chk "the assembly holds both lots" \
  '[ -f .claude/worktrees/assembly/src/cart.txt ] &&
   [ -f .claude/worktrees/assembly/src/label.txt ]'
chk "floor-guard is clean on the assembly" \
  '( cd .claude/worktrees/assembly && bash "$FLOOR" develop ) >/dev/null 2>&1'
chk "develop did not move" '[ "$(tip develop)" = "$start" ]'

# ── progressive integration: one lot, then the other ──────────────────────
echo SECRET=dummy > .claude/worktrees/agent-1/.env
before="$(tip develop)"
integrate 1 feature/cart; rc=$?
chk "first lot merged, back on develop" \
  '[ "$rc" -eq 0 ] && [ "$(git branch --show-current)" = develop ] &&
   [ -f src/cart.txt ]'
chk "check: the merge is seen, the other lot is untouched" \
  'case " $(gaps)" in *" MERGED:L1 "*)
   ! gaps | grep -q "L2" ;; *) false ;; esac'
integrate 2 feature/label; rc=$?
chk "second lot merged on a develop that moved" \
  '[ "$rc" -eq 0 ] && [ -f src/label.txt ]'
chk "the result is the tested assembly" \
  'git diff --quiet "$sha" develop -- . ":(exclude).claude"'
chk "develop and origin/develop agree" \
  '[ "$(tip develop)" = "$(git -C "$R.git" rev-parse develop)" ]'
chk "both lot branches are gone here and on origin" \
  '[ -z "$(git branch --list "feature/*")" ] &&
   [ -z "$(git -C "$R.git" branch --list "feature/*")" ]'
git worktree add -q --detach "$R/.claude/worktrees/after" develop
chk "floor-guard is clean on the merged series" \
  '( cd .claude/worktrees/after && bash "$FLOOR" "$before" ) >/dev/null 2>&1'

# ── the dependent lot starts from the merged result ───────────────────────
now="$(tip develop)"
lot 3 discount "$now"
chk "the dependent lot holds the lot it waited for" \
  '[ -f .claude/worktrees/agent-3/src/cart.txt ] &&
   [ "$(git merge-base feature/discount develop)" = "$now" ]'
state "L1|integrated|-|feature/cart|$start|$a|1" \
      "L2|integrated|-|feature/label|$start|$b|2" \
      "L3|available|L1|feature/discount|$now|-|3"
chk "check: an integrated lot is found in develop, the new one is not merged" \
  '! gaps | grep -qE "NOT_MERGED|MERGED:L3"'

# ── cleanup: what is only there stays there ───────────────────────────────
out="$(bash "$GF" worktree-remove .claude/worktrees/agent-1 2>&1)"; rc=$?
chk "a merged lot whose worktree holds an ignored .env is kept and named" \
  '[ "$rc" -eq 5 ] && [ -f .claude/worktrees/agent-1/.env ] &&
   printf "%s" "$out" | grep -q "\.env"'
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
  '[ "$rc" -eq 0 ] &&
   git worktree list --porcelain | grep -q "^locked orchestrate L4"'
bash "$GF" worktree-remove "$W4" >/dev/null 2>&1; rc=$?
chk "a worktree with unsaved work is kept, and still held" \
  '[ "$rc" -eq 5 ] && [ -f "$W4/src/new.txt" ] &&
   git worktree list --porcelain | grep -q "^locked orchestrate L4"'

# ── a declined merge ──────────────────────────────────────────────────────
mkrepo declined
start="$(tip develop)"; lot 1 cart "$start"; work 1 src/cart.txt cart
W1="$R/.claude/worktrees/agent-1"
state "L1|ready|-|feature/cart|$start|$(tip feature/cart)|1"
kept="$(tip develop) $(git -C "$R.git" rev-parse develop)"
git -C "$W1" switch -q --detach      # the branch freed, then the user says no
chk "declined: check has no MAIN and no OFF_BRANCH gap" \
  '! gaps | grep -qE "MAIN:|OFF_BRANCH:"'
echo late > "$W1/src/late.txt"
git -C "$W1" add src/late.txt; git -C "$W1" commit -q -m late
chk "declined: a commit on the detached HEAD is named" \
  'case " $(gaps)" in *" OFF_BRANCH:L1 "*) ;; *) false ;; esac'
git -C "$W1" switch -q feature/cart
chk "declined: back on its branch, no OFF_BRANCH left" \
  '! gaps | grep -q "OFF_BRANCH:"'
chk "declined: develop never moved, here and on origin" \
  '[ "$(tip develop) $(git -C "$R.git" rev-parse develop)" = "$kept" ]'

# ── a finish that conflicts ───────────────────────────────────────────────
mkrepo clash
start="$(tip develop)"; lot 1 cart "$start"; work 1 src/base.txt lot
echo dev > src/base.txt; git commit -q -am dev
state "L1|ready|-|feature/cart|$start|$(tip feature/cart)|1"
integrate 1 feature/cart; rc=$?
chk "a conflicting finish fails and leaves the merge open" \
  '[ "$rc" -ne 0 ] && git rev-parse -q --verify MERGE_HEAD >/dev/null'
chk "check: the open merge of the main checkout is named" \
  'case " $(gaps)" in *" IN_OPERATION:MAIN "*) ;; *) false ;; esac'

# ── parts of one lot ──────────────────────────────────────────────────────
mkrepo relay
start="$(tip develop)"
lot 1 p-one "$start"; lot 2 p-two "$start"
work 1 src/one.txt one; work 2 src/two.txt two
WP="$R/.claude/worktrees/agent-3"
git worktree add -q --detach "$WP" "$start"
( cd "$WP" && bash "$GF" start feature p --at "$start" ) >/dev/null 2>&1
rows=("L1|running|-|feature/p|$start|-|3|relay"
      "L2|ready|-|feature/p-one|$start|$(tip feature/p-one)|1|L1/2"
      "L3|ready|-|feature/p-two|$start|$(tip feature/p-two)|2|L1/2")
( cd "$WP" && git merge --no-ff -q -m one feature/p-one )
LEDGER='- L1 relay/2 BUILD: done both parts' state "${rows[@]}"
chk "the part not yet received is stale, the other is not" \
  'named "STALE_PART L1 L3: " && ! named "STALE_PART L1 L2: "'
chk "a part owes neither a step nor a check of its own" \
  '! gaps | grep -qE "(MISSING_STEP|MISSING_CHECK|PENDING):L[23]"'
( cd "$WP" && git merge --no-ff -q -m two feature/p-two )
( cd "$WP" && git push -q origin HEAD )
chk "no stale part once both are in" '! gaps | grep -q STALE_PART'
integrate 3 feature/p; rc=$?
chk "one finish of the parent brings both parts into develop" \
  '[ "$rc" -eq 0 ] && [ -f src/one.txt ] && [ -f src/two.txt ]'
for n in 1 2; do
  bash "$GF" worktree-remove ".claude/worktrees/agent-$n" >/dev/null 2>&1
done
bash "$GF" delete feature/p-one >/dev/null 2>&1; rc=$?
bash "$GF" delete feature/p-two >/dev/null 2>&1; rc2=$?
chk "the part branches go through delete" \
  '[ "$rc$rc2" = 00 ] && [ -z "$(git branch --list "feature/p-*")" ]'

# ── two agents in turn on one branch ──────────────────────────────────────
mkrepo turns
start="$(tip develop)"; lot 1 loop "$start"; work 1 src/loop.txt first
bash "$GF" worktree-remove .claude/worktrees/agent-1 >/dev/null 2>&1; rc=$?
W2="$R/.claude/worktrees/agent-2"
git worktree add -q -b worktree-agent-2 "$W2" main
git -C "$W2" switch -q feature/loop 2>/dev/null; rc2=$?
chk "a clean worktree frees its branch for the next agent" \
  '[ "$rc$rc2" = 00 ] && [ "$(cat "$W2/src/loop.txt")" = first ]'

# ── a classic project beside it ───────────────────────────────────────────
mkrepo classic
bash "$GF" start feature solo >/dev/null 2>&1
echo solo > src/solo.txt; git add src/solo.txt; git commit -q -m solo
bash "$GF" finish >/dev/null 2>&1; rc=$?
chk "start and finish work as before" \
  '[ "$rc" -eq 0 ] && [ -f src/solo.txt ] &&
   [ "$(git branch --show-current)" = develop ]'
orch check >/dev/null 2>&1; rc=$?
chk "no state file: check says so and creates nothing" \
  '[ "$rc" -eq 3 ] && [ -z "$(git status --porcelain)" ] && [ ! -e .claude ]'
chk "no state file: no banner line" '[ -z "$(orch banner "$R" 2>&1)" ]'

echo "PASS=$pass FAIL=$fail"
[ "$fail" -eq 0 ]
