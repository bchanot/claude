#!/usr/bin/env bash
# lib/tests/orchestrate-steps.test.sh — `orchestration.sh steps`: the step
# table of /orchestrate against the live skills, then on fixture skills.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
LIB="$ROOT/lib/orchestration.sh"
SKILLS="$ROOT/skills"
TABLE="$SKILLS/orchestrate/references/steps.md"
WORK="$(mktemp -d)" || exit 1; trap 'rm -rf "$WORK"' EXIT
pass=0; fail=0
unset ORCH_SKILLS
check() {
  if [ "$2" = 1 ]; then pass=$((pass+1)); echo "PASS $1"
  else
    fail=$((fail+1)); echo "FAIL $1"
    printf '  rc=%s out:\n%s\n' "${rc:-}" "${out:-}" | tail -8
  fi
}
# run <args>... → $out $rc
run() { out="$(bash "$LIB" steps "$@" 2>&1)"; rc=$?; }
ids() { printf '%s\n' "$out" | cut -f1; }
# unfenced <SKILL.md> → its lines outside fences
unfenced() { awk '/^[ \t]*(```|~~~)/ { f = !f; next } !f' "$1"; }
# headings <SKILL.md> → the STEP headings outside fences, counted
headings() { unfenced "$1" | grep -ciE '^#{2,4}[ \t]+STEP[ \t]'; }

# ── the table against the live skills ─────────────────────────────────────
live=""
for wf in feat bugfix hotfix ship-feature init-project; do
  run "$wf"
  check "rc $wf" "$([ "$rc" = 0 ] && echo 1)"
  live="$live$out
"
done
bad=""; rows=0
while IFS='|' read -r _ cell how _; do
  read -r key text <<<"$cell"; how="${how// /}"
  case "$key" in */*) ;; *) continue ;; esac
  rows=$((rows+1))
  case "$how" in once|central|adapted) ;; *) bad="$bad $key:$how" ;; esac
  # a row holds the whole live title, whatever number the step carries
  printf '%s' "$live" \
    | awk -F '\t' -v w="${key%/*}/" -v t="$text" -v h="$how" \
        't != "" && index($1, w) == 1 && $2 == t {
           n++; if ($3 == h) same++ }
         END { exit !(n == 1 && same == 1) }' || bad="$bad $key($text)"
done < "$TABLE"
out="$bad"
check "every row equals exactly one live title" \
  "$([ -z "$bad" ] && [ "$rows" -gt 0 ] && echo 1)"
out="$(printf '%s' "$live" | grep "$(printf '\tmoved$')")"
check "no moved step in the live workflows" "$([ -z "$out" ] && echo 1)"

# A new section of a live workflow is a STEP, or is listed here on purpose.
other='REQUEST|RULES|MODEL GATE|PROGRESS PROTOCOL|FAILURE PATHS|FINAL OUTPUT'
for wf in feat bugfix hotfix ship-feature init-project; do
  out="$(unfenced "$SKILLS/$wf/SKILL.md" | grep '^## ' \
    | grep -vE "^## (STEP |($other)( \(|\$))")"
  check "$wf: every section is a STEP or listed (name it STEP so that a lot\
 owes it, or add it to this list)" "$([ -z "$out" ] && echo 1)"
done

# the floor moves only when a workflow loses a step on purpose
for pair in feat:12 bugfix:12 hotfix:9 ship-feature:16; do
  wf="${pair%:*}"; run "$wf"
  n="$(ids | grep -c "^$wf/")"
  check "$wf prints at least ${pair#*:} steps" \
    "$([ "$n" -ge "${pair#*:}" ] && echo 1)"
  check "$wf prints every heading" \
    "$([ "$n" = "$(headings "$SKILLS/$wf/SKILL.md")" ] && echo 1)"
done
run; all="$(ids | cut -d/ -f1 | uniq | tr '\n' ' ')"
check "no argument: the four lot workflows in order" \
  "$([ "$all" = "feat bugfix hotfix ship-feature " ] && echo 1)"

# ── fixtures ──────────────────────────────────────────────────────────────
export ORCH_SKILLS="$WORK/skills"
mkdir -p "$ORCH_SKILLS/demo" "$ORCH_SKILLS/bare" \
  "$ORCH_SKILLS/orchestrate/references"
printf '%s\n' '# demo' '## STEP 0 — SCOPE' '```' '# STEP 7 — FENCED' '```' \
  '## STEP 0.5 — GATE' '## STEP 1b — AGAIN' '## STEP 1: COLON' \
  '## Other' > "$ORCH_SKILLS/demo/SKILL.md"
printf '%s\n' '| Step | In a lot | What changes |' '|---|---|---|' \
  '| demo/0 SCOPE | once | one |' \
  > "$ORCH_SKILLS/orchestrate/references/steps.md"
echo '## Nothing' > "$ORCH_SKILLS/bare/SKILL.md"
run demo
want="$(printf 'demo/%s\t%s\t%s\n' 0 SCOPE once 0.5 GATE kept \
  1b AGAIN kept 1 COLON kept)"
check "shapes, fence, table and default" \
  "$([ "$out" = "$want" ] && [ "$rc" = 0 ] && echo 1)"
echo '## STEP 2 — ADDED' >> "$ORCH_SKILLS/demo/SKILL.md"
run demo
check "a new step is printed kept with no other edit" \
  "$(printf '%s\n' "$out" | grep -qx "$(printf 'demo/2\tADDED\tkept')" \
     && echo 1)"
# heading_is <name> <heading line> <id> <title>
heading_is() {
  printf '%s\n' "$2" > "$ORCH_SKILLS/bare/SKILL.md"
  run bare
  check "heading: $1" \
    "$([ "$out" = "$(printf 'bare/%s\t%s\tkept' "$3" "$4")" ] && echo 1)"
}
heading_is "em dash" '## STEP 4 — X' 4 X
heading_is "en dash" '## STEP 4 – X' 4 X
heading_is "hyphen" '## STEP 4 - X' 4 X
heading_is "colon" '## STEP 4: X' 4 X
heading_is "dot" '## STEP 4. X' 4 X
heading_is "paren" '## STEP 4) X' 4 X
heading_is "no separator" '## STEP 4 X' 4 X
heading_is "one separator only" '## STEP 4 - - X' 4 '- X'
heading_is "level 3" '### STEP 4 — X' 4 X
heading_is "level 4" '#### STEP 4 — X' 4 X
heading_is "any case" '## Step 4 — X' 4 X
heading_is "several blanks" '##  step   4   —   X' 4 X
heading_is "id 4b" '## STEP 4b — X' 4b X
heading_is "id 1.5" '## STEP 1.5 — X' 1.5 X
heading_is "id 10c" '## STEP 10c — X' 10c X
heading_is "id 0-B" '## STEP 0-B — X' 0-B X
heading_is "letter id" '## STEP A — X' A X
heading_is "letter and digits" '## STEP B2: X' B2 X
heading_is "no id" '## STEP — X' '?' X
heading_is "a word is no id" '## STEP final check' '?' 'final check'
heading_is "empty title" '## STEP 4' 4 ''
heading_is "trailing blanks" '## STEP 4 — X   ' 4 X
# fences: closed by their own character, at least as long, nothing after it.
# A marker taken for the closing one would leave a later step inside a block.
printf '%s\n' '## STEP 1 — A' '````' '```' 'x' '````' '## STEP 2 — B' \
  '```' '~~~' '````' '## STEP 3 — C' > "$ORCH_SKILLS/bare/SKILL.md"
run bare
check "a fence closes on its own marker only" \
  "$([ "$(ids | tr '\n' ' ')" = 'bare/1 bare/2 bare/3 ' ] && echo 1)"
printf '%s\n' '## STEP 1 — A' '````markdown' '```bash' 'x' '```' '````' \
  '~~~' '```bash' '~~~' '```bash' '## Not a step' '```' '## STEP 2 — B' \
  > "$ORCH_SKILLS/bare/SKILL.md"
run bare
check "normal, tilde and four-backtick blocks are fine" \
  "$([ "$rc" = 0 ] && [ "$(ids | tr '\n' ' ')" = 'bare/1 bare/2 ' ] && echo 1)"
# unclosed <name> <line>... → rc 4, and the block is named
unclosed() {
  local name="$1"; shift
  printf '%s\n' "$@" > "$ORCH_SKILLS/bare/SKILL.md"
  run bare
  check "$name" "$([ "$rc" = 4 ] && case "$out" in
    *"a code block is not closed, or holds a STEP heading, in workflow bare"*)
      echo 1 ;; esac)"
}
unclosed "a fence left open" '## STEP 1 — A' '````' '```' 'x'
unclosed "a step heading inside a block that a later line closes" \
  '## STEP 1 — A' '```' '## STEP 2 — B' '```' '## STEP 3 — C'
unclosed "an opening line with a language inside a block" \
  '## STEP 1 — A' '```bash' '```bash' 'x' '```' '## STEP 2 — B'
unclosed "a fenced step heading" '## STEP 1 — A' '~~~' '### STEP 4 — X' '~~~'
printf '%s\n' '## STEPS' '##### STEP 1 — X' '# STEP 2 — X' '## STEPPE 3' \
  > "$ORCH_SKILLS/bare/SKILL.md"
run bare; check "not a step heading" "$([ "$rc" = 4 ] && case "$out" in
  *"no STEP heading"*) echo 1 ;; esac)"
printf '%s\n' '## STEP 2 — A' '### STEP 2 — B' '## STEP 2: C' '## STEP — D' \
  '## STEP — E' > "$ORCH_SKILLS/bare/SKILL.md"
run bare
check "a repeated id is numbered" \
  "$([ "$(ids | tr '\n' ' ')" = 'bare/2 bare/2#2 bare/2#3 bare/? bare/?#2 ' ] \
     && echo 1)"

# a row belongs to a step with its whole title, not to a number
# rows <row>... → a table holding those rows only
rows() {
  printf '%s\n' '| Step | In a lot | What changes |' '|---|---|---|' "$@" \
    > "$ORCH_SKILLS/orchestrate/references/steps.md"
}
# treats <name> <headings file lines> = <id> <title> <treatment>...
treats() {
  local name="$1"; shift
  : > "$ORCH_SKILLS/bare/SKILL.md"
  while [ "$1" != = ]; do
    printf '## STEP %s\n' "$1" >> "$ORCH_SKILLS/bare/SKILL.md"; shift
  done
  shift; run bare
  check "$name" \
    "$([ "$out" = "$(printf 'bare/%s\t%s\t%s\n' "$@")" ] && echo 1)"
}
rows '| bare/2 DOC SYNC | central | x |' '| bare/3 PLAN | once | x |' \
  '| bare/4 | once | x |'
treats "another title, a longer one, no title in the row: moved" \
  '2 — COMMIT' '3 — PLAN (and more)' '4 — ANY' = \
  2 COMMIT moved 3 'PLAN (and more)' moved 4 ANY moved
rows '| bare/5 COMMIT | adapted | x |' '| bare/6 DOC | once | x |' \
  '| bare/7 DOC SYNC (auto) | central | x |' '| other/1 PLAN | once | x |'
treats "only the whole title takes a row, under any number" \
  '1 — COMMIT + LICENCE' '2 — COMMITTEE REVIEW' '3 — DOC SYNC (auto)' \
  '4 — PLAN' '5 — OTHER' '6 — DOC' '8 — THE DOC' = \
  1 'COMMIT + LICENCE' moved 2 'COMMITTEE REVIEW' moved \
  3 'DOC SYNC (auto)' central 4 PLAN kept 5 OTHER moved 6 DOC once \
  8 'THE DOC' kept
odd="A.B* [x] (y)? \\d \$z & {1} ^+ — ★"
rows "| bare/1 $odd | once | x |"
treats "a title is compared as text" "1 — $odd" '2 — AXB' = \
  1 "$odd" once 2 AXB kept
rows '| bare/2 SYNC | central | x |'
treats "a title twice: the row applies to none, its own id included" \
  '1 — SYNC' '2 — SYNC' '3 — SYNC' = \
  1 SYNC moved 2 SYNC moved 3 SYNC moved
treats "a title twice, neither with the id: both moved" \
  '4 — SYNC' '5 — SYNC' = 4 SYNC moved 5 SYNC moved
treats "a title once takes its row under any number" '9 — SYNC' = \
  9 SYNC central
echo '## Nothing' > "$ORCH_SKILLS/bare/SKILL.md"

run nothing; check "unknown workflow" "$([ "$rc" = 3 ] && echo 1)"
check "unknown workflow is named" \
  "$(case "$out" in *"unknown workflow"*) echo 1 ;; esac)"
run bare; check "no STEP heading" "$([ "$rc" = 4 ] && echo 1)"
check "no STEP heading is named" \
  "$(case "$out" in *"no STEP heading"*) echo 1 ;; esac)"
mkdir -p "$WORK/out"; echo '## STEP 1 — X' > "$WORK/out/SKILL.md"
for name in ../out .. demo/../demo; do
  run "$name"
  check "refused name: $name" "$([ "$rc" = 3 ] && echo 1)"
done

# ── a workflow that gains a step ──────────────────────────────────────────
# Copies of the real lot workflows, one ready lot whose proofs are complete.
export GIT_CEILING_DIRECTORIES="$WORK"
export ORCH_SKILLS="$WORK/live/skills"
REPO="$WORK/repo"
git init -q -b develop "$REPO"
git -C "$REPO" config user.email t@t
git -C "$REPO" config user.name t
git -C "$REPO" config core.hooksPath /dev/null
git -C "$REPO" commit -q --allow-empty -m base
base="$(git -C "$REPO" rev-parse HEAD)"
tip="$(git -C "$REPO" commit-tree -m work -p "$base" "$base^{tree}")"
git -C "$REPO" update-ref refs/heads/feature/a "$tip"
mkdir -p "$REPO/.claude/tasks" "$WORK/live/lib" \
  "$ORCH_SKILLS/orchestrate/references"
cp "$TABLE" "$ORCH_SKILLS/orchestrate/references/steps.md"
fresh() {                       # <workflow>: unchanged copies
  mkdir -p "$ORCH_SKILLS/$1"
  cp "$SKILLS/$1/SKILL.md" "$ORCH_SKILLS/$1/SKILL.md"
  cp "$ROOT/lib/verify-secure-loop.md" "$WORK/live/lib/"
}
# ledger <workflow> [<id also left central>] → what an unmerged lot can truly
# write for each current step. What waits for the merge is told here by its
# whole title, not by the treatment under test.
LATER='|DOC SYNC|DOC SYNC (automatic)|FINISH|CAPITALIZE (memory registries)'
LATER="$LATER|CAPITALIZE (memory registries, lightweight)|"
ledger() {
  run "$1"
  printf '%s\n' "$out" | awk -F '\t' -v c="$1/${2:-}" -v l="$LATER" \
    '{ later = (index(l, "|" $2 "|") || $1 == c)
       mark = later ? "central later" : "done x"
       print "- L1 " $1 " " $2 ": " mark }'
}
# treated <workflow> → title and treatment, the added step aside
treated() {
  run "$1"
  printf '%s\n' "$out" | cut -f2,3 | grep -v '^LICENCE CHECK'
}
# title <workflow> <id> → the title `steps` prints for it
title() { run "$1"; printf '%s\n' "$out" | awk -F '\t' -v k="$1/$2" \
  '$1 == k { print $2 }'; }
# gap <line> → 1 when the last check prints exactly that line
gap() { printf '%s\n' "$out" | grep -qxF "$1" && echo 1; }
# lot <workflow> <ledger> [<more checks>] → the state file, then `check`
GIVEN="gate0 verifier security review smoke"
lot() {
  local n ck="${3:-}"
  for n in $GIVEN; do
    ck="$ck $n:ok@${tip:0:9}"
  done
  {
    printf '# ORCHESTRATION: x\n- status: active\n\n## STEPS\n%s\n\n' "$2"
    printf '## LOTS\n| lot | workflow | goal | state | after | branch |'
    printf ' start | commit | worktree | agent | checks | next |\n'
    printf '|---|---|---|---|---|---|---|---|---|---|---|---|\n'
    printf '| L1 | %s | g | ready | - | feature/a | %s | %s | - | - |' \
      "$1" "$base" "$tip"
    printf ' %s | - |\n' "$ck"
  } > "$REPO/.claude/tasks/orchestration.md"
  out="$(cd "$REPO" && bash "$LIB" check 2>&1)"; rc=$?
}
# only <gap prefix> → 1 when the last check names that gap and nothing else
only() {
  [ "$rc" = 2 ] && [ "$(printf '%s\n' "$out" | grep -c .)" = 1 ] || return 0
  case "$out" in "$1"*) echo 1 ;; esac
}
silent() { [ "$rc" = 0 ] && [ -z "$out" ] && echo 1; }
# renumbered <SKILL.md> → a new STEP 5, the following ones one number further
renumbered() {
  awk '/^## STEP [0-9]/ && int($3) >= 5 {
      if (!added) { print "## STEP 5 — LICENCE CHECK\n"; added = 1 }
      id = $3; sub(/^[0-9]+/, "", id); $3 = (int($3) + 1) id }
    { print }' "$1"
}

# <workflow>:<id that carries a central row, borne after the renumbering by a
# step that is not central>
for pair in feat:6 bugfix:7 hotfix:5 ship-feature:7; do
  wf="${pair%:*}"; id="${pair#*:}"; skill="$ORCH_SKILLS/$wf/SKILL.md"
  fresh "$wf"; before="$(ledger "$wf")"
  lot "$wf" "$before"; check "$wf unchanged: silent" "$(silent)"
  awk '/^## STEP 5 / && !a { print "## STEP 4z - LICENCE CHECK\n"; a = 1 }
    { print }' "$SKILLS/$wf/SKILL.md" > "$skill"
  lot "$wf" "$before"
  check "$wf: an inserted step is due" "$(only "MISSING_STEP L1 $wf/4z ")"
  lot "$wf" "$before
- L1 $wf/4z LICENCE CHECK: done x"
  check "$wf: the inserted step, settled" "$(silent)"
  renumbered "$SKILLS/$wf/SKILL.md" > "$skill"
  lot "$wf" "$(ledger "$wf" "$id")"
  check "$wf: a renumbered step inherits no central row" \
    "$(only "MISSING_STEP L1 $wf/$id ")"
  fresh "$wf"; old="$(title "$wf" 5)"; renumbered "$SKILLS/$wf/SKILL.md" \
    > "$skill"
  lot "$wf" "$before"
  check "$wf: old proofs do not settle the renumbering's new step" \
    "$(gap "MISSING_STEP L1 $wf/5 LICENCE CHECK (its ledger line names: $old)")"
  lot "$wf" "$(ledger "$wf")"
  check "$wf: renumbered, a truthful ledger with the new ids is enough" \
    "$(silent)"
  now="$(treated "$wf")"; fresh "$wf"; out="$now"
  check "$wf: a renumbered step keeps its treatment" \
    "$([ "$now" = "$(treated "$wf")" ] && echo 1)"
  sed 's/^## STEP 5 .*/## STEP 5 — LICENCE REVIEW/' "$SKILLS/$wf/SKILL.md" \
    > "$skill"
  lot "$wf" "$before"
  check "$wf: a step replaced under its id is due" "$(only \
    "MISSING_STEP L1 $wf/5 LICENCE REVIEW (its ledger line names: $old)")"
  [ "$wf" != hotfix ] || continue
  fresh "$wf"
  echo '## GATE 3 — LICENCE' >> "$WORK/live/lib/verify-secure-loop.md"
  lot "$wf" "$before"
  check "$wf: a gate added to the shared loop is due" \
    "$(only 'MISSING_CHECK L1 gate3: absent')"
  lot "$wf" "$before" "gate3:ok@${tip:0:9}"
  check "$wf: the added gate, given" "$(silent)"
done

# a gate written in the workflow itself; the shared loop only when it is named
fresh hotfix
before="$(ledger hotfix)"
echo '## GATE 3 — LICENCE' >> "$WORK/live/lib/verify-secure-loop.md"
lot hotfix "$before"; check "hotfix does not read the shared loop" "$(silent)"
echo 'Then GATE 2b.' >> "$ORCH_SKILLS/hotfix/SKILL.md"
lot hotfix "$before"
check "a numbered gate of the workflow is due" \
  "$(only 'MISSING_CHECK L1 gate2b: absent')"

# a gate is the capital word GATE with its whole number, nothing else
GIVEN="security smoke"
fresh hotfix; lot hotfix "$before"
check "hotfix asks for no verifier" "$(silent)"
echo 'INVESTIGATE 3, then DELEGATE 4.' >> "$ORCH_SKILLS/hotfix/SKILL.md"
lot hotfix "$before"
check "a word ending in GATE is no gate" "$(silent)"
echo 'GATE 10 follows.' >> "$ORCH_SKILLS/hotfix/SKILL.md"
lot hotfix "$before"
check "GATE 10 is gate10, never the verifier" \
  "$(only 'MISSING_CHECK L1 gate10: absent')"
GIVEN="gate0 verifier security review smoke"

fresh feat; before="$(ledger feat)"
echo 'Then GATE 1.5.' >> "$ORCH_SKILLS/feat/SKILL.md"
lot feat "$before"
check "a decimal gate of the workflow is due" \
  "$(only 'MISSING_CHECK L1 gate1.5: absent')"
lot feat "$before" "gate1.5:ok@${tip:0:9}"
check "the decimal gate, given" "$(silent)"
lot feat "$before" "gate1.5:skipped@${tip:0:9}"
check "a skipped gate is not ok" \
  "$(only 'MISSING_CHECK L1 gate1.5: not ok')"
fresh feat
echo '## GATE 2.5 — LICENCE' >> "$WORK/live/lib/verify-secure-loop.md"
lot feat "$before"
check "a decimal gate of the shared loop is due" \
  "$(only 'MISSING_CHECK L1 gate2.5: absent')"

# a title reworded under its id takes no old proof
retitled() {                    # <new title of feat STEP 5>
  sed "s/^## STEP 5 .*/## STEP 5 — $1/" "$SKILLS/feat/SKILL.md" \
    > "$ORCH_SKILLS/feat/SKILL.md"
}
# reworded <new title> → the gap it must give
reworded() {
  retitled "$1"; lot feat "$before"
  only "MISSING_STEP L1 feat/5 $1 (its ledger line names: COMMIT)"
}
fresh feat
check "an extended title is due" "$(reworded 'COMMIT + LICENCE CHECK')"
check "a replaced title is due" "$(reworded 'COMMITTEE REVIEW')"
run feat
check "a replaced title takes no row of the old word" \
  "$(printf '%s\n' "$out" \
     | grep -qx "$(printf 'feat/5\tCOMMITTEE REVIEW\tmoved')" && echo 1)"

# a code block left open hides the steps after it: nothing is settled
fresh feat; echo '```' >> "$ORCH_SKILLS/feat/SKILL.md"
lot feat "$before"
check "an open fence in a lot workflow: NO_WORKFLOW" \
  "$(only 'NO_WORKFLOW L1 ')"

# inserted <workflow> <line> → a copy with <line> printed before STEP 5
inserted() {
  H="$2" awk '/^## STEP 5 / && !a { print ENVIRON["H"] "\n"; a = 1 }
    { print }' "$SKILLS/$1/SKILL.md" > "$ORCH_SKILLS/$1/SKILL.md"
}
# the same when a later block's closing line would close the forgotten one
for wf in feat bugfix hotfix ship-feature; do
  fresh "$wf"; before="$(ledger "$wf")"
  inserted "$wf" "$(printf '## STEP 4c — LICENCE CHECK\n\n```bash')"
  lot "$wf" "$before
- L1 $wf/4c LICENCE CHECK: done x"
  check "$wf: an unclosed block before STEP 5: NO_WORKFLOW" \
    "$(only 'NO_WORKFLOW L1 ')"
done

# a new step that starts like a central one owes its proof before the merge
# sibling <workflow> <id> <title>
sibling() {
  local line
  fresh "$1"; before="$(ledger "$1")"
  inserted "$1" "## STEP $2 — $3"
  run "$1"
  line="$(printf '%s\n' "$out" | grep "^$1/$2$(printf '\t')")"
  check "$1: a new '$3' is not central" \
    "$(case "$line" in *"$3"*central) ;; *"$3"*) echo 1 ;; esac)"
  lot "$1" "$before
- L1 $1/$2 $3: central later"
  check "$1: a central line leaves '$3' due" \
    "$(only "MISSING_STEP L1 $1/$2 $3")"
}
sibling feat 4b 'DOC SYNC AUDIT (before the commit)'
sibling ship-feature 4c 'FINISH CHECKS (before the gates)'
sibling ship-feature 4c 'CAPITALIZE CHECK'

# a central step reworded under its id is central no more
fresh feat; before="$(ledger feat)"
sed 's/^## STEP 6 .*/## STEP 6 — DOC SYNC (on demand)/' \
  "$SKILLS/feat/SKILL.md" > "$ORCH_SKILLS/feat/SKILL.md"
run feat
check "a reworded central step is moved" "$(printf '%s\n' "$out" \
  | grep -qx "$(printf 'feat/6\tDOC SYNC (on demand)\tmoved')" && echo 1)"
lot feat "$before
- L1 feat/6 DOC SYNC (on demand): central later"
check "a reworded central step takes no central line" \
  "$(only 'MISSING_STEP L1 feat/6 DOC SYNC (on demand)')"

echo "PASS=$pass FAIL=$fail"
[ "$fail" -eq 0 ]
