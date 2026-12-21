#!/usr/bin/env bash
# lib/tests/memory.test.sh — lib/memory.sh (add / status / journal / index /
# check / upgrade) and the shared status parser. Hermetic fixtures under one
# mktemp dir with its own git repo; flip-tests first (LRN-096), then the
# real check on this repo's registries.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
MEM="$ROOT/lib/memory.sh"
pass=0; fail=0
check() { if [ "$2" = "$3" ]; then pass=$((pass+1)); else fail=$((fail+1));
  printf 'FAIL %s: got[%s] want[%s]\n' "$1" "$2" "$3"; fi; }
FIX=$(mktemp -d) || exit 1
trap 'chmod 700 "$FIX/ix20b/.claude/memory" 2>/dev/null; rm -rf "$FIX"' EXIT
cd "$FIX" || exit 1
git init -q . && git config user.email t@t && git config user.name t
export MEMORY_DATE=2026-10-27
export MEMORY_WEEKLY_DIR="$FIX/weekly"
mkdir -p .claude/memory
reg() {  # <file> <type> <PREFIX> <title> → a v2 registry with no entry
  printf -- '---\nformat: 2\ntype: %s\nentry_prefix: %s\n---\n\n# %s\n' \
    "$2" "$3" "$4" > ".claude/memory/$1"
}
reg decisions.md decisions_registry BDR 'Decisions registry (BDR)'
reg learnings.md learnings_registry LRN 'Learnings registry (LRN)'
reg blockers.md blockers_registry BLK 'Blockers registry (BLK)'
reg evals.md evals_registry EVAL 'Evals registry (EVAL)'
printf -- '---\ntype: journal\n---\n\n# Journal\n\n## 2026-10-26\n- old\n' \
  > .claude/memory/journal.md
B=.claude/memory/blockers.md
printf -- "- **Friction**: \`make\` red\n- **Cause**: x\n\n" > body.md

# T1 add: next ID from headings, canonical heading, ID alone on stdout
out=$(bash "$MEM" add blocker --title 'make red' --body-file body.md \
  --status open)
check T1-first-id "$out" BLK-001
check T1b-heading "$(grep -c '^## BLK-001 — make red \[open\] (2026-10-27)$' "$B")" 1
check T1c-body-trimmed "$(tail -1 "$B")" '- **Cause**: x'
check T1d-second-id "$(bash "$MEM" add blocker --title 'two' --body-file body.md)" BLK-002
check T1e-check-green "$(bash "$MEM" check; echo $?)" 0
check T1f-index-row "$(bash "$MEM" index blocker | grep -c '^| BLK-001 | 2026-10-27 | make red | open |$')" 1

# T1g index healthy: rc 0 and a byte-identical full table (pre-fix capture)
want_ix=$(printf '%s\n' \
  '.claude/memory/decisions.md' '' '| ID | Date | Title | Status |' \
  '|---|---|---|---|' '' '.claude/memory/learnings.md' '' \
  '| ID | Date | Title | Status |' '|---|---|---|---|' '' \
  '.claude/memory/blockers.md' '' '| ID | Date | Title | Status |' \
  '|---|---|---|---|' \
  '| BLK-001 | 2026-10-27 | make red | open |' \
  '| BLK-002 | 2026-10-27 | two |  |' '' \
  '.claude/memory/evals.md' '' '| ID | Date | Title | Status |' \
  '|---|---|---|---|' '')
check T1g-index-bytes "$(bash "$MEM" index)" "$want_ix"
bash "$MEM" index blocker >/dev/null 2>&1
check T1h-index-kind-rc "$?" 0
bash "$MEM" index >/dev/null 2>&1
check T1i-index-all-rc "$?" 0

# T2 add refuses, rc 2, registry unchanged
sum=$(cksum < "$B")
refused() {  # <name> <add args…> → the add is rc 2
  local name="$1"; shift
  bash "$MEM" add "$@" >/dev/null 2>&1
  check "T2-$name" "$?" 2
}
refused kind unknown --title t --body-file body.md
refused bracket blocker --title 'a[b]' --body-file body.md
refused pipe blocker --title 'a|b' --body-file body.md
refused no-body blocker --title t --body-file missing.md
refused status-bracket blocker --title t --body-file body.md --status 'a]'
refused cross-prefix blocker --title t --body-file body.md --supersedes LRN-001
refused unknown-sup blocker --title t --body-file body.md --supersedes BLK-099
refused no-value blocker --title t --body-file
refused bad-option blocker --title t --body-file body.md --bogus x
printf 'no backtick here\n' > plain.md
bash "$MEM" add blocker --title t --body-file plain.md 2>/dev/null
check T2b-blocker-needs-backtick "$?" 2
check T2c-unchanged "$(cksum < "$B")" "$sum"
bash "$MEM" add learning --title t --body-file plain.md >/dev/null
check T2d-learning-without-backtick "$?" 0
printf 'x\n```\nopen fence\n' > fence.md
bash "$MEM" add learning --title f --body-file fence.md 2>/dev/null
check T2e-open-fence-body "$?" 2

# T3 status: a dated line ends the entry, before the next heading's blank
bash "$MEM" status BLK-001 'resolved abc1234'
check T3-rc "$?" 0
check T3b-placed "$(awk '/^## BLK-001/{on=1} on && /^- \*\*Status/{print; exit}' "$B")" \
  '- **Status (2026-10-27)**: resolved abc1234'
check T3c-before-next "$(awk '/Status \(2026-10-27\)/{getline n; print n; exit}' "$B")" ''
bash "$MEM" status BLK-002 'upstream, open'
check T3d-at-eof "$(tail -1 "$B")" '- **Status (2026-10-27)**: upstream, open'
bash "$MEM" status BLK-404 x 2>/dev/null
check T3e-unknown-id "$?" 2
bash "$MEM" status BLK-001 "$(printf 'a\nb')" 2>/dev/null
check T3f-multi-line "$?" 2
bash "$MEM" status BLK-001 'reopened by abc' 2>/dev/null
check T3g-needs-status-word "$?" 2
bash "$MEM" status BLK-002 'open \b \n \| kept'
check T3h-backslash-verbatim "$(tail -1 "$B")" \
  '- **Status (2026-10-27)**: open \b \n \| kept'

# T4 journal: appended under today, heading created once, old date untouched
J=.claude/memory/journal.md
bash "$MEM" journal 'first'
bash "$MEM" journal '- second'
check T4-heading-once "$(grep -c '^## 2026-10-27$' "$J")" 1
check T4b-order "$(tail -2 "$J" | tr '\n' '|')" '- first|- second|'
check T4c-old-kept "$(sed -n '/^## 2026-10-26$/,/^$/p' "$J" | grep -c '^- old$')" 1
bash "$MEM" journal "$(printf 'a\nb')" 2>/dev/null
check T4d-multi-line "$?" 2
bash "$MEM" journal 'grep \bword\b w/ \n'
check T4e-backslash-verbatim "$(tail -1 "$J")" '- grep \bword\b w/ \n'

# T5 --supersedes: forward link on the new entry, status line on the old one
L=.claude/memory/learnings.md
new=$(bash "$MEM" add learning --title 'better' --body-file plain.md \
  --supersedes LRN-001)
check T5-id "$new" LRN-002
check T5b-forward "$(tail -1 "$L")" 'Supersedes [[LRN-001]].'
word() {  # <file> <ID> → the entry's status word, through the lib
  # shellcheck source=/dev/null
  (. "$MEM"; memory_status_word "$(memory_entry_status "$1" "$2")")
}
check T5c-old-status "$(word "$L" LRN-001)" superseded
check T5d-index "$(bash "$MEM" index learning | grep -c '^| LRN-001 | 2026-10-27 | t | superseded |$')" 1

# T6 lock: a held lock refuses, a stale one is stolen, concurrent adds get
# distinct IDs
lock="$(git rev-parse --git-common-dir)/memory.lock"
date +%s > "$lock"
sum=$(cksum < .claude/memory/evals.md)
MEM_LOCK_TRIES=2 bash "$MEM" add eval --title t --body-file plain.md 2>/dev/null
check T6-held-rc "$?" 2
check T6b-held-unchanged "$(cksum < .claude/memory/evals.md)" "$sum"
echo $(( $(date +%s) - 60 )) > "$lock"
check T6c-stale-stolen "$(bash "$MEM" add eval --title t --body-file plain.md)" EVAL-001
check T6d-lock-released "$([ -e "$lock" ] && echo held || echo free)" free
for i in 1 2 3 4 5; do
  bash "$MEM" add decision --title "d$i" --body-file plain.md > "out$i" &
done
wait
check T6e-distinct "$(cat out1 out2 out3 out4 out5 | sort -u | wc -l | tr -d ' ')" 5
check T6f-max "$(cat out1 out2 out3 out4 out5 | sort | tail -1)" BDR-005
check T6g-check-green "$(bash "$MEM" check; echo $?)" 0

# T7 check: shape, duplicate, Index in v2 are rc 2; v1 is named, not failed
cp .claude/memory/decisions.md d.bak
printf '\n## BDR-005 — again\nx\n' >> .claude/memory/decisions.md
err=$(bash "$MEM" check 2>&1 >/dev/null); rc=$?
check T7-duplicate-rc "$rc" 2
check T7b-duplicate-named "$(printf '%s\n' "$err" | grep -c 'duplicate BDR-005')" 1
cat d.bak > .claude/memory/decisions.md
printf '\n## BDR-7 — short\nx\n' >> .claude/memory/decisions.md
bash "$MEM" check 2>/dev/null
check T7c-shape-rc "$?" 2
cat d.bak > .claude/memory/decisions.md
printf '\n## Index\n' >> .claude/memory/decisions.md
bash "$MEM" check 2>/dev/null
check T7d-index-in-v2-rc "$?" 2
cat d.bak > .claude/memory/decisions.md
mkdir v1 && printf '# Decisions\n\n## BDR-001 - legacy\n' > v1/decisions.md
err=$(bash "$MEM" check v1 2>&1 >/dev/null); rc=$?
check T7e-v1-rc "$rc" 0
check T7f-v1-named "$(printf '%s\n' "$err" | grep -c '^memory: v1: v1/decisions.md$')" 1
printf '\n## BDR-006 — fenced\n```\nx\n' >> .claude/memory/decisions.md
err=$(bash "$MEM" check 2>&1 >/dev/null); rc=$?
check T7g-open-fence-rc "$rc" 2
check T7h-open-fence-named "$(printf '%s\n' "$err" | grep -c 'fence open at end')" 1
cat d.bak > .claude/memory/decisions.md
# a duplicate a merge left behind blocks neither add nor a staged append
printf '\n## BDR-005 — merged twice (2026-10-27)\nx\n' >> .claude/memory/decisions.md
check T7i-dup-still-adds "$(bash "$MEM" add decision --title after --body-file plain.md)" BDR-006
check T7j-dup-still-reported "$(bash "$MEM" check >/dev/null 2>&1; echo $?)" 2
git add -A && git commit -qm dup
bash "$MEM" add decision --title later --body-file plain.md >/dev/null
git add .claude/memory/decisions.md
check T7k-dup-staged-append "$(bash "$MEM" check --staged >/dev/null 2>&1; echo $?)" 0
git reset -q
cat d.bak > .claude/memory/decisions.md

# T8 check --staged: an append passes, a removed entry line is rc 2
git add -A && git commit -qm base
bash "$MEM" add blocker --title three --body-file body.md >/dev/null
git add "$B"
check T8-append-staged "$(bash "$MEM" check --staged; echo $?)" 0
git commit -qm three
sed 's/^## BLK-001 — make red/## BLK-001 — make RED/' "$B" > b.tmp \
  && cat b.tmp > "$B"
git add "$B"
err=$(bash "$MEM" check --staged 2>&1 >/dev/null); rc=$?
check T8b-removed-line-rc "$rc" 2
check T8c-named "$(printf '%s\n' "$err" | grep -c 'removed inside an entry')" 1
git checkout -q HEAD -- "$B"
cp "$B" b.keep
sed '/^format: 2$/d' b.keep > "$B" && git add "$B"
check T8d-downgrade-refused "$(bash "$MEM" check --staged >/dev/null 2>&1; echo $?)" 2
git rm -q --cached "$B"
check T8e-deletion-refused "$(bash "$MEM" check --staged >/dev/null 2>&1; echo $?)" 2
git reset -q && cat b.keep > "$B"

# T8f.. next free ID: new `## ` entries must replay `add` (max + 1)
bash "$MEM" add blocker --title four --body-file body.md >/dev/null
bash "$MEM" add blocker --title five --body-file body.md >/dev/null
git add "$B"
check T8f-two-adds-pass "$(bash "$MEM" check --staged >/dev/null 2>&1; echo $?)" 0
git reset -q && cat b.keep > "$B"
printf '\n## BLK-005 — skip (2026-10-27)\nx\n' >> "$B"
git add "$B"
err=$(bash "$MEM" check --staged 2>&1 >/dev/null); rc=$?
check T8g-skip-refused-rc "$rc" 2
check T8g-skip-named "$(printf '%s\n' "$err" | grep -c 'not the next free ID BLK-004')" 1
git reset -q && cat b.keep > "$B"
printf '\n## BLK-002 — again (2026-10-27)\nx\n' >> "$B"
git add "$B"
err=$(bash "$MEM" check --staged 2>&1 >/dev/null); rc=$?
check T8h-reuse-rc "$rc" 2
check T8h-reuse-dup "$(printf '%s\n' "$err" | grep -c 'duplicate BLK-002')" 1
check T8h-reuse-not-seq "$(printf '%s\n' "$err" | grep -c 'next free ID')" 0
git reset -q && cat b.keep > "$B"
printf -- '- **Friction**: x\n\n### BLK-099 note\n\n```\n## BLK-001 — quoted\n```\n' > body2.md
bash "$MEM" add blocker --title quoting --body-file body2.md >/dev/null
bash "$MEM" add blocker --title after --body-file body.md >/dev/null
git add "$B"
check T8i-body-ids-pass "$(bash "$MEM" check --staged >/dev/null 2>&1; echo $?)" 0
check T8i-second-is-100 "$(grep -c '^## BLK-100 — after' "$B")" 1
git reset -q && cat b.keep > "$B"

# T8j.. each in its own repo: never reg from $FIX (it rewrites the fixture)
seq=$FIX/seq; mkdir -p "$seq/.claude/memory"
(
  pass=0; fail=0
  cd "$seq" && git init -q . && git config user.email t@t \
    && git config user.name t || exit 1
  reg blockers.md blockers_registry BLK 'Blockers registry (BLK)'
  printf '\n## BLK-001 — a (2026-10-27)\nx\n\n## BLK-003 — c (2026-10-27)\nx\n' \
    >> "$B"
  git add -A
  bash "$MEM" check --staged >/dev/null 2>&1
  check T8j-first-commit-holes-pass "$?" 0
  git commit -qm holes
  printf '\n## BLK-002 — fill (2026-10-27)\nx\n' >> "$B"
  git add -A
  err=$(bash "$MEM" check --staged 2>&1 >/dev/null); rc=$?
  check T8k-gap-fill-rc "$rc" 2
  check T8k-gap-fill-named "$(printf '%s\n' "$err" | grep -c 'not the next free ID BLK-004')" 1
  git reset -q && git checkout -- .
  printf '\n- see\n\n### BLK-010 note\n' >> "$B"
  git add -A && git commit -qm body
  printf '\n## BLK-010 — x (2026-10-27)\nx\n' >> "$B"
  git add -A
  err=$(bash "$MEM" check --staged 2>&1 >/dev/null); rc=$?
  check T8l-body-only-reuse-rc "$rc" 2
  check T8l-body-only-reuse-named "$(printf '%s\n' "$err" | grep -c 'not the next free ID BLK-011')" 1
  # T8m: a v1 HEAD upgraded in place keeps its IDs, nothing is new
  mkdir -p "$FIX/upg/.claude/memory" && cd "$FIX/upg" && git init -q . \
    && git config user.email t@t && git config user.name t || exit 1
  printf -- '---\ntype: blockers_registry\nentry_prefix: BLK\n---\n\n# Blockers\n\n### BLK-001 - a\nx\n\n## BLK-002 — b\nx\n' > "$B"
  git add -A && git commit -qm v1
  bash "$MEM" upgrade >/dev/null 2>&1
  git add -A
  check T8m-upgrade-rewrote "$(grep -c '^## BLK-00[12] — ' "$B")" 2
  bash "$MEM" check --staged >/dev/null 2>&1
  check T8m-upgrade-pass "$?" 0
  # T8n: import onto a committed template with ID holes
  mkdir -p "$FIX/tpl/.claude/memory" && cd "$FIX/tpl" && git init -q . \
    && git config user.email t@t && git config user.name t || exit 1
  reg blockers.md blockers_registry BLK 'Blockers registry (BLK)'
  git add -A && git commit -qm tpl
  printf '\n## BLK-001 — a (2026-10-27)\nx\n\n## BLK-005 — b (2026-10-27)\nx\n' >> "$B"
  git add -A
  bash "$MEM" check --staged >/dev/null 2>&1
  check T8n-template-import-pass "$?" 0
  # T8o: a HEAD left in an open fence skips the sequence rule
  mkdir -p "$FIX/fen/.claude/memory" && cd "$FIX/fen" && git init -q . \
    && git config user.email t@t && git config user.name t || exit 1
  reg blockers.md blockers_registry BLK 'Blockers registry (BLK)'
  printf '\n## BLK-001 — a (2026-10-27)\n```\nx\n' >> "$B"
  git add -A && git commit -qm fence
  printf '```\n\n## BLK-005 — skip (2026-10-27)\nx\n' >> "$B"
  git add -A
  err=$(bash "$MEM" check --staged 2>&1 >/dev/null)
  check T8o-open-fence-head-skips "$(printf '%s\n' "$err" | grep -c 'not the next free ID')" 0
  printf '%s\n' "$pass $fail" > "$FIX/seq.counts"
)
# the subshell counted on its own copy of the counters: fold them back
read -r sp sf < "$FIX/seq.counts"; pass=$((pass+sp)); fail=$((fail+sf))

# T9 upgrade: Index-only dates and statuses become body lines, the marker
# lands, the Index goes, headings untouched; idempotent; refusals keep the file
mkdir -p up/.claude/memory && cd up || exit 1
cat > .claude/memory/decisions.md <<'EOF'
---
type: decisions_registry
entry_prefix: BDR
---

# Decisions registry (BDR)

## Index

| ID | Date | Title | Status |
|----|------|-------|--------|
| BDR-001 | 2026-01-01 | kept | accepted |
| BDR-002 | 2026-01-02 | stale index | accepted |
| BDR-003 | 2026-01-03 | gone | superseded by BDR-004 |
| BDR-004 | 2026-01-04 | no status | accepted |
| BDR-005 | 2026-01-05 | suffix date | accepted |

---

## BDR-001 — kept (2026-01-01)
- **Status**: accepted

## BDR-002 — stale index
- **Date**: 2026-01-02
- **Status**: shipped

## BDR-003 — gone
- **Status**: accepted

## BDR-004 — no status
body

## BDR-005 — suffix date — 2026-01-05
- **Status**: accepted
EOF
cat > .claude/memory/learnings.md <<'EOF'
---
type: learnings_registry
entry_prefix: LRN
---

# Learnings registry (LRN)

## Index

| ID | Date | Pattern | Applies to |
|----|------|---------|------------|
| LRN-001 | 2026-02-01 | old | superseded by LRN-002 |
| LRN-002 | 2026-02-02 | new | any shell |

## LRN-001 — old
x

## LRN-002 — new
y
EOF
D=.claude/memory/decisions.md
heads=$(grep '^## BDR-' "$D")
err=$(bash "$MEM" upgrade 2>&1 >/dev/null); rc=$?
check T9-rc "$rc" 0
check T9n-dropped-named "$(printf '%s\n' "$err" | grep -c '^memory: BDR-002: kept body shipped, dropped Index accepted$')" 1
check T9b-marker "$(sed -n 2p "$D")" 'format: 2'
check T9c-no-index "$(grep -c '^## Index$\|^| BDR-' "$D")" 0
check T9d-headings-same "$(grep '^## BDR-' "$D")" "$heads"
check T9e-index-out "$(bash "$MEM" index decision | sed -n '5,8p' | tr '\n' '#')" \
  '| BDR-001 | 2026-01-01 | kept | accepted |#| BDR-002 | 2026-01-02 | stale index | shipped |#| BDR-003 | 2026-01-03 | gone | superseded |#| BDR-004 | 2026-01-04 | no status | accepted |#'
for loc in C en_US.UTF-8; do
  check "T9r-suffix-date-$loc" "$(LC_ALL=$loc bash "$MEM" index decision | grep -c '^| BDR-005 | 2026-01-05 | suffix date | accepted |$')" 1
done
check T9f-lrn-superseded "$(bash "$MEM" index learning | grep -c '^| LRN-001 | 2026-02-01 | old | superseded |$')" 1
check T9g-lrn-applies-dropped "$(grep -c 'any shell' .claude/memory/learnings.md)" 0
check T9h-check-green "$(bash "$MEM" check; echo $?)" 0
sum=$(cksum < "$D")
bash "$MEM" upgrade >/dev/null 2>&1
check T9i-idempotent "$(cksum < "$D")" "$sum"
cat > .claude/memory/blockers.md <<'EOF'
---
type: blockers_registry
entry_prefix: BLK
---

## Index

| ID | Date | Friction | Status |
|----|------|----------|--------|
| BLK-001 | 2026-03-01 | dup | open |

## BLK-001 — dup
- **Status**: open

## BLK-001 — dup again
EOF
sum=$(cksum < .claude/memory/blockers.md)
bash "$MEM" upgrade >/dev/null 2>&1
check T9j-oracle-refuses "$?" 2
check T9k-refused-untouched "$(cksum < .claude/memory/blockers.md)" "$sum"
printf '# Evals\n\n## EVAL-001 | 2026 | pipe dialect\n' > .claude/memory/evals.md
bash "$MEM" upgrade >/dev/null 2>&1
check T9l-no-frontmatter-v2 "$(sed -n 2p .claude/memory/evals.md)" 'format: 2'
check T9m-pipe-heading "$(grep -c '^## EVAL-001 — pipe dialect (2026)$' .claude/memory/evals.md)" 1
printf -- '---\ntype: evals_registry\nentry_prefix: EVAL\n---\n\n## Index\n\n| ID | Date | Output | Action |\n|----|------|--------|--------|\n\n## EVAL-001 - hyphen dialect\nx\n' \
  > .claude/memory/evals.md
bash "$MEM" upgrade >/dev/null 2>&1
check T9o-hyphen-upgraded "$(grep -c '^## EVAL-001 — hyphen dialect$' .claude/memory/evals.md)" 1
printf -- '---\ntype: evals_registry\nentry_prefix: EVAL\n---\n\n## Index\n\n| ID | Date | Output | Action |\n|----|------|--------|--------|\n\n## EVAL-001 — empty index (2026-04-01)\nx\n' \
  > .claude/memory/evals.md
bash "$MEM" upgrade >/dev/null 2>&1
check T9p-empty-index-upgraded "$(sed -n 2p .claude/memory/evals.md)" 'format: 2'
check T9q-empty-index-heading "$(grep -c '^## EVAL-001 — empty index' .claude/memory/evals.md)" 1
printf -- '---\ntype: evals_registry\nentry_prefix: EVAL\n---\n\n## Index\n\n| ID | Date | Output | Action |\n|----|------|--------|--------|\n| EVAL-001 | 2026-04-01 | a | correct |\n| EVAL-002 | 2026-04-02 | b | correct |\n\n## EVAL-001 — prose action\n- **Action**: fix the prompt next round\n\n## EVAL-002 — body wins\n- **Action**: keep it\n' \
  > .claude/memory/evals.md
bash "$MEM" upgrade >/dev/null 2>&1
check T9s-eval-index-action-kept "$(sed -n '/^## EVAL-001/,/^## EVAL-002/p' .claude/memory/evals.md | grep -c 'upgrade)\*\*: correct$')" 1
check T9t-eval-body-wins "$(sed -n '/^## EVAL-002/,$p' .claude/memory/evals.md | grep -c 'upgrade)')" 0
cd "$FIX" || exit 1

# T10 parser: header tag and labelled lines only, last wins, open ranks last
cp "$ROOT/lib/tests/fixtures/blockers-v2-status.md" st.md
check T10-header-tag "$(word st.md BLK-032)" resolved
check T10b-prose-open-ignored "$(word st.md BLK-033)" resolved
check T10c-fail-open-ignored "$(word st.md BLK-034)" resolved
check T10d-final-wins "$(word st.md BLK-008)" resolved
check T10e-accepted-before-open "$(word st.md BLK-040)" accepted
check T10f-mid-title-bracket "$(word st.md BLK-041)" open
check T10h-title-prose-ignored "$(word st.md BLK-043)" open
check T10i-dated-lead-word "$(word st.md BLK-044)" open
# shellcheck source=/dev/null
check T10j-tag-only "$(. "$MEM"; memory_entry_status st.md BLK-043)" '[open]'
closed() {  # <word> → yes when memory_closed accepts it
  # shellcheck source=/dev/null
  (. "$MEM"; memory_closed "$1") && echo yes || echo no; }
check T10k-closed "$(closed resolved)$(closed superseded)$(closed deprecated)" yesyesyes
check T10l-not-closed "$(closed accepted)$(closed open)$(closed upstream)" nonono
mkdir -p v1h/.claude/memory
printf '# Blockers\n\n## BLK-001 - hyphen\n- **Status**: resolved\n\n## BLK-002 | 2026-05-18 | pipe\nStatus: open\n' \
  > v1h/.claude/memory/blockers.md
check T10m-hyphen-dialect "$(word v1h/.claude/memory/blockers.md BLK-001)" resolved
check T10n-pipe-dialect "$(word v1h/.claude/memory/blockers.md BLK-002)" open
bash "$MEM" -C v1h status BLK-002 'resolved by abc' 2>/dev/null
check T10o-status-on-v1-pipe "$(word v1h/.claude/memory/blockers.md BLK-002)" resolved
# shellcheck source=/dev/null
(. "$MEM"; memory_entry_status st.md BLK-042) >/dev/null
check T10g-no-candidate-rc "$?" 1

# T11 -C runs from elsewhere
check T11-dash-C "$(cd / && bash "$MEM" -C "$FIX" index blocker | grep -c '^| BLK-00')" 3
bash "$MEM" -C /nonexistent check 2>/dev/null
check T11b-bad-dir "$?" 2
bash "$MEM" frobnicate 2>/dev/null
check T11c-usage "$?" 2

# T14 r3: any-level ID allocation, open fence refused, v1 status as a body
# line, token lock, empty-lock steal, journal exact key, --staged dir
cd "$FIX" || exit 1
mkdir -p h3/.claude/memory && cd h3 || exit 1
printf '# Decisions\n\n### BDR-001 — a\nx\n\n### BDR-007 — b\ny\n' \
  > .claude/memory/decisions.md
check T14-h3-next "$(bash "$MEM" add decision --title c --body-file "$FIX/plain.md" 2>/dev/null)" BDR-008
printf '# Blockers\n\n## BLK-001 - legacy\n- Status: open\n' \
  > .claude/memory/blockers.md
bash "$MEM" add blocker --title fixed --body-file "$FIX/body.md" \
  --status resolved >/dev/null 2>&1
check T14b-v1-no-tag "$(grep -c '^## BLK-002 — fixed (2026-10-27)$' .claude/memory/blockers.md)" 1
check T14c-v1-status-line "$(sed -n '/^## BLK-002/{n;p;}' .claude/memory/blockers.md)" '- **Status**: resolved'
bash "$MEM" add blocker --title t --body-file "$FIX/body.md" --status fixed 2>/dev/null
check T14d-status-word-required "$?" 2
cd "$FIX" || exit 1
cp .claude/memory/evals.md e.bak
printf '\n```\nunclosed\n' >> .claude/memory/evals.md
sum=$(cksum < .claude/memory/evals.md)
bash "$MEM" add eval --title t --body-file plain.md >/dev/null 2>&1
check T14e-open-fence-refused "$?" 2
check T14f-open-fence-untouched "$(cksum < .claude/memory/evals.md)" "$sum"
cat e.bak > .claude/memory/evals.md
lock="$(git rev-parse --git-common-dir)/memory.lock"
echo "$(date +%s) someone.1" > "$lock"
# shellcheck source=/dev/null
(. "$MEM"; _mem_unlock "$lock" me.2)
check T14g-foreign-token-kept "$(cut -d' ' -f2 "$lock")" someone.1
: > "$lock"
check T14h-empty-lock-stolen "$(bash "$MEM" add eval --title e --body-file plain.md)" EVAL-002
echo "$(( $(date +%s) - 60 )) dead.1" > "$lock"
for i in 1 2 3 4 5 6 7 8 9 10 11 12; do
  bash "$MEM" add learning --title "r$i" --body-file plain.md > "lr$i" &
done
wait
check T14i-twelve-distinct "$(cat lr1 lr2 lr3 lr4 lr5 lr6 lr7 lr8 lr9 lr10 lr11 lr12 | sort -u | wc -l | tr -d ' ')" 12
check T14j-no-lock-left "$([ -e "$lock" ] || [ -e "$lock.steal" ] && echo left || echo none)" none
check T14k-check-green "$(bash "$MEM" check; echo $?)" 0
J=.claude/memory/journal.md
printf '\n## 2026-10-28 (cont. 1) — legacy\n- kept\n' >> "$J"
MEMORY_DATE=2026-10-28 bash "$MEM" journal 'new day'
check T14l-cont-not-matched "$(grep -c '^## 2026-10-28$' "$J")" 1
check T14m-cont-untouched "$(sed -n '/(cont. 1)/{n;p;}' "$J")" '- kept'
# one blank line before a new heading whatever the file's last bytes are
# (none, a newline, a blank line); `tail -c1` is the final-newline probe
gap() {  # <name> <printf format of the file> → blank lines before the heading
  local f="j14/$1/.claude/memory/journal.md"
  mkdir -p "$(dirname "$f")"; printf '%b' "$2" > "$f"
  bash "$MEM" -C "j14/$1" journal x >/dev/null 2>&1
  check "T14l-gap-$1-last" "$(tail -n1 "$f")" '- x'
  check "T14l-gap-$1" "$(awk '/^## 2026-10-27$/ { print NR - p - 1 } NF { p = NR }' "$f")" 1; }
gap nofinal '# J\n\n## 2026-10-20\n- a'
gap newline '# J\n\n## 2026-10-20\n- a\n'
gap blank '# J\n\n## 2026-10-20\n- a\n\n'
bash "$MEM" check --staged /abs 2>/dev/null
check T14n-staged-absolute "$?" 2
bash "$MEM" status BLK-404 'open' 2>&1 >/dev/null | grep -c restored > rs
check T14o-no-restore-noise "$(tr -d ' ' < rs)" 0

# T15 upgrade migrates every measured v1 dialect; the oracle refuses what it
# cannot prove. Blockers fixtures: the open set (reconcile's reader) before
# and after must be the same, the check green, a second run a no-op
v1blk() {  # <dir> <body…> → <dir>/blockers.md with a v1 frontmatter
  mkdir -p "$1"; { printf -- '---\ntype: blockers_registry\n'
    printf 'entry_prefix: BLK\n---\n\n# Blockers\n'; shift; printf '%s\n' "$@"
  } > "$(dirname "$1/x")/blockers.md"; }
memory_word_of() {  # <file> <ID> → the strict reader's status word
  bash -c '. "$1"; memory_status_word "$(memory_entry_status "$2" "$3")"' \
    _ "$MEM" "$1" "$2"; }
openset() { bash -c '. "$1/lib/reconcile.sh"; reconcile_blk_open "$2"' _ \
  "$ROOT" "$1" | cut -f1 | tr '\n' ' '; }
dialect() {  # <name> <heading regex expected> — fixture already in d15/<name>
  local f="d15/$1/blockers.md" before
  before=$(openset "$f")
  bash "$MEM" upgrade "d15/$1" >/dev/null 2>"d15/$1/err"
  check "T15-$1-rc" "$?" 0
  check "T15-$1-v2" "$(sed -n 2p "$f")" 'format: 2'
  check "T15-$1-heading" "$(grep -c "$2" "$f")" 1
  check "T15-$1-check" "$(bash "$MEM" check "d15/$1" 2>&1; echo $?)" 0
  # a ### file: reconcile's v1 reader never saw its entries (asserted below)
  [ "${3:-}" = unseen ] && before=$(openset "$f")
  check "T15-$1-verdicts" "$(openset "$f")" "$before"
  sum=$(cksum < "$f"); bash "$MEM" upgrade "d15/$1" >/dev/null 2>&1
  check "T15-$1-idempotent" "$(cksum < "$f")" "$sum"; }
v1blk d15/hyphen '## BLK-001 - hyphen, resolved' 'Status: resolved' '' \
  '## BLK-002 - hyphen, open' 'Status: open'
dialect hyphen '^## BLK-001 — hyphen, resolved$'
v1blk d15/pipe '## BLK-001 | 2026-05-18 | pipe, resolved' 'Status: resolved' '' \
  '## BLK-002 | 2026-05-19 | pipe, open' 'Status: open'
dialect pipe '^## BLK-001 — pipe, resolved (2026-05-18)$'
v1blk d15/hashes '### BLK-001 — three hashes, resolved' 'Status: resolved' '' \
  '### BLK-002 — three hashes, open' 'Status: open'
dialect hashes '^## BLK-001 — three hashes, resolved$' unseen
# ### entries were never in the v1 reader's set: no repair line, strict read
check T15-hashes-no-repair "$(grep -c 'upgrade)' d15/hashes/blockers.md)" 0
check T15-hashes-1-resolved "$(memory_word_of d15/hashes/blockers.md BLK-001)" resolved
check T15-hashes-2-open "$(memory_word_of d15/hashes/blockers.md BLK-002)" open
# probe d: a ### entry after a ## one must not leak its status into it
v1blk d15/probed '## BLK-003 — three, open' 'Status: open' '' \
  '### BLK-001 — x' 'Status: resolved'
check T15-probed-openset "$(openset d15/probed/blockers.md)" 'BLK-003 '
bash "$MEM" upgrade d15/probed >/dev/null 2>&1
check T15-probed-no-repair "$(grep -c 'upgrade)' d15/probed/blockers.md)" 0
check T15-probed-open "$(memory_word_of d15/probed/blockers.md BLK-003)" open
# a heading line quoted inside a ``` fence does not end the entry's range
v1blk d15/fenced '## BLK-003 — three' 'Status: resolved' '```' \
  '### BLK-001 — quoted' '```' 'Status: open'
bash "$MEM" upgrade d15/fenced >/dev/null 2>&1
check T15-fenced-no-repair "$(grep -c 'upgrade)' d15/fenced/blockers.md)" 0
check T15-fenced-open "$(memory_word_of d15/fenced/blockers.md BLK-003)" open
# status words inside a ``` fence are not the entry's status
v1blk d15/fstat-a '## BLK-003 — three' 'Status: open' '```' 'Status: resolved' '```'
bash "$MEM" upgrade d15/fstat-a >/dev/null 2>&1
check T15-fenced-status-a-no-repair "$(grep -c 'upgrade)' d15/fstat-a/blockers.md)" 0
check T15-fenced-status-a "$(memory_word_of d15/fstat-a/blockers.md BLK-003)" open
v1blk d15/fstat-b '## BLK-003 — three' 'Status: open' '```' \
  '## BLK-009 — quoted' 'Status: resolved' '```'
bash "$MEM" upgrade d15/fstat-b >/dev/null 2>&1
check T15-fenced-status-b-no-repair "$(grep -c 'upgrade)' d15/fstat-b/blockers.md)" 0
check T15-fenced-status-b "$(memory_word_of d15/fstat-b/blockers.md BLK-003)" open
# `## ID—x` (no space) is no v1-visible heading: no silent flip
v1blk d15/nospace '## BLK-001—x' 'Status: resolved' '' \
  '## BLK-002 — y' 'Status: open'
sum=$(cksum < d15/nospace/blockers.md)
bash "$MEM" upgrade d15/nospace >/dev/null 2>&1
check T15-nospace-refused "$?" 2
check T15-nospace-untouched "$(cksum < d15/nospace/blockers.md)" "$sum"
check T15-nospace-no-repair "$(grep -c 'upgrade)' d15/nospace/blockers.md)" 0
# RECONCILE_GREP reaches reconcile's v1 pipeline
v1blk d15/v1only '## BLK-001 — v1 file' 'Status: resolved'
printf '#!/bin/sh\necho STUB >&2\nexec /usr/bin/grep "$@"\n' > gstub
chmod +x gstub
stubbed=$(RECONCILE_GREP="$PWD/gstub" bash -c \
  '. "$1/lib/reconcile.sh"; reconcile_blk_open "$2"' \
  _ "$ROOT" d15/v1only/blockers.md 2>&1 >/dev/null | grep -c STUB)
check T15-reconcile-grep "$([ "$stubbed" -gt 0 ] && echo reached || echo missed)" reached
v1blk d15/suffix '## BLK-001 — suffix — RESOLVED' 'Status: resolved in repo' \
  '' '## BLK-002 — suffix, open' 'Status: open'
dialect suffix '^## BLK-001 — suffix — RESOLVED$'
v1blk d15/datestatus '## BLK-001 — one line' \
  'date: 2026-06-02 · status: RESOLVED 2026-06-04' '' \
  '## BLK-002 — one line open' 'date: 2026-06-02 · status: open'
dialect datestatus '^- \*\*Status ([0-9-]*, upgrade)\*\*: resolved$'
check T15-datestatus-one-line "$(grep -c 'upgrade)' d15/datestatus/blockers.md)" 1
check T15-datestatus-word "$(memory_word_of d15/datestatus/blockers.md BLK-001)" resolved
check T15-datestatus-wrote "$(grep -c 'BLK-001: wrote upgrade status resolved' d15/datestatus/err)" 1
v1blk d15/statut '## BLK-001 — fr' '- **Statut** : resolved' '' \
  '## BLK-002 — fr open' '- **Statut** : open'
dialect statut '^- \*\*Status ([0-9-]*, upgrade)\*\*: resolved$'
check T15-statut-wrote "$(grep -c 'BLK-001: wrote upgrade status resolved' d15/statut/err)" 1
mkdir -p d15/nofm
printf '# Blockers\n\n## BLK-001 | 2026-05-18 | no frontmatter\n%s\n' \
  '- **Statut** : resolved' > d15/nofm/blockers.md
dialect nofm '^## BLK-001 — no frontmatter (2026-05-18)$'
check T15-nofm-template "$(sed -n 1,3p d15/nofm/blockers.md | tr '\n' '#')" \
  '---#format: 2#type: blockers_registry#'
check T15-nofm-body "$(grep -c '^# Blockers$' d15/nofm/blockers.md)" 1
# a relative lib path plus -C from another cwd still finds the templates
mkdir -p d15/relpath/.claude/memory
printf '# Blockers\n\n## BLK-001 | 2026-05-18 | no frontmatter\n%s\n' \
  '- **Statut** : resolved' > d15/relpath/.claude/memory/blockers.md
(cd "$ROOT" && bash lib/memory.sh -C "$FIX/d15/relpath" upgrade >/dev/null 2>&1)
check T15-relpath-rc "$?" 0
check T15-relpath-format "$(grep -c '^format: 2$' d15/relpath/.claude/memory/blockers.md)" 1
# an em-dash heading stays byte-identical, a dated one included
v1blk d15/keep '## BLK-001 — keep — 2026-05-18' 'Status: open'
bash "$MEM" upgrade d15/keep >/dev/null 2>&1
check T15-keep-heading "$(grep -c '^## BLK-001 — keep — 2026-05-18$' d15/keep/blockers.md)" 1
# v1 open, strict reader closed: kept and named (BLK-032..034)
v1blk d15/fix '## BLK-001 — prose' 'Status: Resolved'
err=$(bash "$MEM" upgrade d15/fix 2>&1 >/dev/null)
check T15-fix-named "$(printf '%s\n' "$err" | grep -c 'BLK-001: v1 reader open, strict reader closed')" 1
# tampered: no status line lands, the oracle refuses, the file is untouched
v1blk d15/tamper '## BLK-001 | 2026-05-18 | lost closure' \
  'date: 2026-06-02 · status: RESOLVED'
sum=$(cksum < d15/tamper/blockers.md)
err=$(bash -c '. "$1"; _mem_upgrade_repair() { :; }; memory_upgrade "$2"' \
  _ "$MEM" d15/tamper 2>&1 >/dev/null)
check T15-tamper-rc "$?" 2
check T15-tamper-culprit "$(printf '%s\n' "$err" | grep -c 'moved a verdict: BLK-001')" 1
check T15-tamper-untouched "$(cksum < d15/tamper/blockers.md)" "$sum"

# v1 closed by prose or a mixed label: refused and named, never guessed
refused() {  # <name> <ID> → rc 2, file untouched, ID and remedy on stderr
  local f="d15/$1/blockers.md" before err rc
  before=$(cksum < "$f")
  err=$(bash "$MEM" upgrade "d15/$1" 2>&1 >/dev/null); rc=$?
  check "$3-rc" "$rc" 2
  check "$3-untouched" "$(cksum < "$f")" "$before"
  check "$3-named" "$(printf '%s\n' "$err" | grep -c "memory: $2: v1 closed")" 1
  check "$3-remedy" "$(printf '%s\n' "$err" | grep -c "memory.sh status $2 ")" 1; }
v1blk d15/prose '## BLK-001 — x' 'date: 2026-09-20 · status: open' \
  'prose: another tab already resolved it'
refused prose BLK-001 T15-prose-refused
v1blk d15/mixdate '## BLK-001 — x' \
  'date: 2026-10-17 | status: code resolved (abc) · SMTP open'
refused mixdate BLK-001 T15-mixed-date-refused
v1blk d15/mixstatut '## BLK-001 — x' '- **Statut** : resolved (x), open (y)'
refused mixstatut BLK-001 T15-mixed-statut-refused
# boundary: a strict candidate both readers close is no repair
v1blk d15/mixbound '## BLK-001 — x' 'status: code resolved (abc) · SMTP open'
bash "$MEM" upgrade d15/mixbound >/dev/null 2>&1
check T15-mixed-strict-boundary "$?/$(grep -c 'upgrade)' d15/mixbound/blockers.md)" 0/0
# a same-ID sub-heading neither doubles the repair nor hides a reopening
v1blk d15/sub '## BLK-008 — x' 'date: 2026-07-20 · status: RESOLVED 2026-07-20' \
  '### BLK-008 UPDATE 2026-07-20 (y)' 'body'
bash "$MEM" upgrade d15/sub >/dev/null 2>&1
check T15-subhead-one-repair "$?/$(grep -c 'upgrade)' d15/sub/blockers.md)" 0/1
v1blk d15/subre '## BLK-008 — x' 'date: 2026-07-20 · status: RESOLVED' \
  '### BLK-008 UPDATE 2026-07-20 (y)' 'Status: open, reopened'
bash "$MEM" upgrade d15/subre >/dev/null 2>&1
check T15-subhead-reopened "$?/$(grep -c 'upgrade)' d15/subre/blockers.md)/$(memory_word_of d15/subre/blockers.md BLK-008)" 0/0/open
# the remedy converges, a "resolved" in its own text included
remedy() {  # <name> <body…> → the project d15/<name> with a v1 blockers file
  mkdir -p "d15/$1/.claude/memory"; local n="$1"; shift
  v1blk "d15/$n/.claude/memory" "$@"; }
remedy e '## BLK-001 — x' 'date: 2026-09-20 · status: open' \
  'prose: another tab already resolved it'
bash "$MEM" -C d15/e status BLK-001 'upstream, SMTP OVH; code resolved (x)' >/dev/null 2>&1
E=d15/e/.claude/memory/blockers.md
bash "$MEM" -C d15/e upgrade >/dev/null 2>d15/e/err
check T15-remedy-roundtrip "$?/$(grep -c 'upgrade)' $E)/$(memory_word_of $E BLK-001)" 0/0/upstream
check T15-remedy-roundtrip-kept "$(grep -c 'BLK-001: dated status line kept' d15/e/err)" 1
remedy e2 '## BLK-001 — x' 'date: 2026-09-20 · status: open' \
  '### BLK-001 UPDATE 2026-10-01 (y)' 'prose: another tab already resolved it'
bash "$MEM" -C d15/e2 status BLK-001 'upstream, SMTP OVH; code resolved (x)' >/dev/null 2>&1
E=d15/e2/.claude/memory/blockers.md
bash "$MEM" -C d15/e2 upgrade >/dev/null 2>&1
check T15-remedy-subhead "$?/$(grep -c 'upgrade)' $E)/$(memory_word_of $E BLK-001)" 0/0/upstream
# a dated line then a later prose closure: the v1 line is the prose, refused
v1blk d15/dated '## BLK-001 — x' 'date: x · status: open' \
  '- **Status (2026-10-30)**: open, waiting' 'later prose: fixed, resolved in abc'
refused dated BLK-001 T15-dated-then-prose-refused
# the v1 range continues past a same-ID sub-heading (fails if it stops there)
v1blk d15/range '## BLK-001 — x' 'prose: fixed, resolved in abc' \
  '### BLK-001 UPDATE 2026-10-01 (y)' 'Status: open, reopened'
bash "$MEM" upgrade d15/range >/dev/null 2>&1
check T15-range-continues "$?/$(grep -c 'upgrade)' d15/range/blockers.md)" 0/0
# the oracle refuses two upgrade lines under one entry
v1blk d15/dup '## BLK-001 | 2026-05-18 | dup' 'date: 2026-06-02 · status: RESOLVED'
err=$(bash -c '. "$1"; _mem_upgrade_repair() { local l
  l="- **Status (2026-10-30, upgrade)**: resolved"
  _mem_insert "$2" BLK-001 "$l"; _mem_insert "$2" BLK-001 "$l"; }
  memory_upgrade "$2"' _ "$MEM" d15/dup 2>&1 >/dev/null)
check T15-oracle-dup-refused "$?/$(printf '%s\n' "$err" | grep -c 'BLK-001:dup')" 2/1

# T15 the body label beats a stale Index cell, by writing its word as the
# dated upgrade line (BDR-129); one effective status for flush, Index-stated
# and the oracle. Index-bearing v1 fixtures, one entry under a one-row Index
idxreg() {  # <file name> <PREFIX> <dir> <ID> <cell> <body…>
  local n="$1" p="$2" d="$3" id="$4" cell="$5"; shift 5
  mkdir -p "$d"; { printf -- '---\ntype: registry\nentry_prefix: %s\n---\n\n' "$p"
    printf '# R\n\n## Index\n\n| ID | Date | Title | Status |\n|---|---|---|---|\n'
    printf '| %s | 2026-05-01 | x | %s |\n\n## %s — x\n' "$id" "$cell" "$id"
    printf '%s\n' "$@"; } > "$d/$n.md"; }
idxrun() {  # <dir> → stderr in <dir>/err, rc in <dir>/rc
  bash "$MEM" upgrade "$1" >/dev/null 2>"$1/err"; echo $? > "$1/rc"; }
idxreg blockers BLK d15/ix1 BLK-001 open '- **Statut** : resolved'
idxrun d15/ix1
check T15-statut-beats-index "$(cat d15/ix1/rc)/$(memory_word_of d15/ix1/blockers.md BLK-001)" 0/resolved
check T15-statut-dropped-index "$(grep -c 'BLK-001: kept body resolved, dropped Index open' d15/ix1/err)" 1
idxreg blockers BLK d15/ix2 BLK-001 resolved '- **Statut** : resolved'
idxrun d15/ix2
check T15-statut-agrees "$(cat d15/ix2/rc)/$(memory_word_of d15/ix2/blockers.md BLK-001)/$(grep -c 'dropped Index' d15/ix2/err)" 0/resolved/0
idxreg decisions BDR d15/ix3 BDR-001 accepted '**Statut** : proposed'
idxrun d15/ix3
check T15-bdr-statut-beats-index "$(cat d15/ix3/rc)/$(memory_word_of d15/ix3/decisions.md BDR-001)" 0/proposed
check T15-bdr-dropped-index "$(grep -c 'BDR-001: kept body proposed, dropped Index accepted' d15/ix3/err)" 1
idxreg blockers BLK d15/ix4 BLK-001 open '- **Statut** : resolved (x), open (y)'
refused ix4 BLK-001 T15-idx-mixed-statut-refused
idxreg decisions BDR d15/ix5 BDR-001 'superseded by BDR-004' '**Statut** : accepted'
idxrun d15/ix5
check T15-bdr-superseded-index-wins "$(cat d15/ix5/rc)/$(memory_word_of d15/ix5/decisions.md BDR-001)" 0/superseded
idxreg decisions BDR d15/ix6 BDR-001 accepted '**Statut** : accepted (x), proposed (y)'
idxrun d15/ix6
check T15-bdr-mixed-keeps-index "$(cat d15/ix6/rc)/$(memory_word_of d15/ix6/decisions.md BDR-001)" 0/accepted
idxreg blockers BLK d15/ix7 BLK-001 resolved '- **Status**: closed'
idxrun d15/ix7
check T15-unknown-word-keeps-index "$(cat d15/ix7/rc)/$(memory_word_of d15/ix7/blockers.md BLK-001)" 0/resolved
# control bytes of a foreign registry never reach the terminal: the v1 line
# on the refusal, the Index cell on the flush echo and the written line
esc=$(printf '\033')
v1blk d15/ctl '## BLK-001 — x' "prose: ${esc}[31m already resolved"
err=$(bash "$MEM" upgrade d15/ctl 2>&1 >/dev/null)
check T15-ctl-v1-line-no-esc "$(printf '%s\n' "$err" | grep -c "$esc")" 0
check T15-ctl-v1-line-qmark "$(printf '%s\n' "$err" | grep -c 'prose: ?\[31m already')" 1
idxreg blockers BLK d15/ctl2 BLK-001 "${esc}[31m resolved" 'prose'
idxrun d15/ctl2
check T15-ctl-index-no-esc "$(cat d15/ctl2/rc)/$(grep -c "$esc" d15/ctl2/blockers.md)" 0/0
check T15-ctl-index-qmark "$(grep -c 'upgrade)\*\*: ?\[31m resolved' d15/ctl2/blockers.md)" 1
# the lexical range stops at a trailing ## Index and ignores the environment
# (MEM_LEGACY_RE once widened every reader of `upgrade`)
printf -- '---\ntype: d\nentry_prefix: BDR\n---\n\n## BDR-001 — a\n%s\n\n## BDR-002 — b\n%s\n\n## Index\n\n%s\n' \
  '**Statut** : accepted' 'no label here' 'status: resolved row' > d15/dec.md
legacy() { bash -c '. "$1"; memory_legacy_status "$2" "$3" "$_MEM_LEGACY_BDR_RE"' _ "$MEM" d15/dec.md "$1"; }
check T15-trailing-index-not-read "$(legacy BDR-002)" ''
check T15-first-entry-read "$(legacy BDR-001)" '**Statut** : accepted'
check T15-env-selector-ignored "$(MEM_LEGACY_RE=open legacy BDR-001)" '**Statut** : accepted'

# T16 final-review fixes
# lock dir not writable: bounded, named, rc 2 (never a spin)
chmod a-w .git
out=$(timeout 10 bash "$MEM" journal x 2>&1); rc=$?
chmod u+w .git
check T16-lock-rc "$rc" 2
check T16-lock-named "$(printf '%s\n' "$out" | grep -c 'memory: cannot create lock: ')" 1
# a bare prefix is not an entry ID
sum=$(cksum < "$B")
bash "$MEM" status BLK "resolved abc" >/dev/null 2>&1
check T16-bare-prefix-rc "$?" 2
check T16-bare-prefix-untouched "$(cksum < "$B")" "$sum"
# a bullet Index is refused, byte-identical
mkdir -p t16/bul
printf -- '---\ntype: blockers_registry\nentry_prefix: BLK\n---\n\n# B\n\n' \
  > t16/bul/blockers.md
printf '## Index\n\n- BLK-001 — x (resolved 2026-08-03)\n\n---\n\n' \
  >> t16/bul/blockers.md
printf '## BLK-001 — x\n- **Status**: resolved\n' >> t16/bul/blockers.md
sum=$(cksum < t16/bul/blockers.md)
err=$(bash "$MEM" upgrade t16/bul 2>&1 >/dev/null); rc=$?
check T16-bullet-index-rc "$rc" 2
check T16-bullet-index-named "$(printf '%s\n' "$err" | grep -c 'blockers.md: ## Index is not a table, not upgraded')" 1
check T16-bullet-index-untouched "$(cksum < t16/bul/blockers.md)" "$sum"
# check refuses nothing-to-check
bash "$MEM" check --stagd >/dev/null 2>&1
check T16-check-flag "$?" 2
err=$(bash "$MEM" check /no/such/dir 2>&1); rc=$?
check T16-check-nodir-rc "$rc" 2
check T16-check-nodir-named "$(printf '%s\n' "$err" | grep -c 'memory: no memory dir: /no/such/dir')" 1
# a `- **Date** :` body gets no second Date line
mkdir -p t16/dt
printf -- '---\ntype: blockers_registry\nentry_prefix: BLK\n---\n\n# B\n\n' \
  > t16/dt/blockers.md
{ printf '## Index\n\n| ID | Date | Title | Status |\n|---|---|---|---|\n'
  printf '| BLK-001 | 2026-05-01 | x | open |\n\n---\n\n'
  printf '## BLK-001 — x\n- **Date** : 2026-05-01\n- **Status**: open\n'
} >> t16/dt/blockers.md
bash "$MEM" upgrade t16/dt >/dev/null 2>&1
check T16-date-spacing "$(grep -c '^- \*\*Date\*\*' t16/dt/blockers.md)" 1

# T17 parked minors: dead empty steal file, negated status, body heading,
# blob read errors
# an empty steal file (stealer killed before its date write) is dead after
# 60 s; a fresh one is a live stealer (over-reach guard: `-mmin +0` fails it)
echo $(( $(date +%s) - 60 )) dead.1 > "$lock"
: > "$lock.steal"; touch -t 202001010000 "$lock.steal"
out=$(bash "$MEM" add learning --title steal --body-file plain.md 2>&1); rc=$?
check T17-steal-empty-dead "$rc/$([ -e "$lock.steal" ] && echo kept || echo gone)/$([ -e "$lock" ] && echo held || echo free)" 0/gone/free
echo $(( $(date +%s) - 60 )) dead.1 > "$lock"
: > "$lock.steal"
sum=$(cksum < .claude/memory/learnings.md)
out=$(MEM_LOCK_TRIES=3 bash "$MEM" add learning --title steal \
  --body-file plain.md 2>&1); rc=$?
check T17-steal-empty-fresh "$rc/$([ -e "$lock.steal" ] && echo kept || echo gone)/$(printf '%s\n' "$out" | grep -c 'lock busy')/$(cksum < .claude/memory/learnings.md)" "2/kept/1/$sum"
rm -f "$lock" "$lock.steal"
# a status word negated in its clause is no status word
negword() {  # <status text> → the entry's status word, empty when none
  printf -- '---\nformat: 2\n---\n\n## BLK-001 — x\n- **Status**: %s\n' "$1" \
    > neg.md
  word neg.md BLK-001; }
negcases() {  # <label> → the negation cases under the current awk
  check "$1-not-resolved" "$(negword 'not resolved yet')" ''
  check "$1-open-then-not" "$(negword 'open, not resolved yet')" open
  check "$1-never" "$(negword 'never superseded')" ''
  check "$1-closed-not-open" "$(negword 'resolved, not open')" resolved
  check "$1-no-comma" "$(negword 'no repro, resolved')" resolved
  check "$1-not-yet" "$(negword 'not yet resolved')" ''
  check "$1-arrow" "$(negword '(JS off -> no dialog), accepted')" accepted
  check "$1-two-between" "$(negword 'not reproduced but resolved')" resolved
  check "$1-arrow-bare" "$(negword 'not reproducible -> resolved')" resolved
  check "$1-semicolon" "$(negword 'not; resolved')" resolved
  check "$1-unicode-arrow" "$(negword 'not → resolved')" resolved
  check "$1-em-dash" "$(negword 'never — superseded')" superseded
  check "$1-plain" "$(negword 'resolved')" resolved; }
negcases T17-negated-status
if [ -x /usr/bin/mawk ]; then
  mkdir -p t17/mawk && ln -sf /usr/bin/mawk t17/mawk/awk
  OLDPATH=$PATH; PATH="$FIX/t17/mawk:$PATH"
  negcases T17-negated-status-mawk
  PATH=$OLDPATH
else echo "SKIP mawk absent"; fi
# a v1 line the lexical reader closes but only by a negated word is refused
v1blk d15/negated '## BLK-001 — x' 'Status: not resolved yet'
refused negated BLK-001 T17-upgrade-negated-refused
check T17-upgrade-negated-none "$(grep -c 'upgrade)' d15/negated/blockers.md)" 0
# a body `## ` line would split the entry: refused; fenced it is text
printf 'first\n## Sub\nsecond\n' > sub.md
sum=$(cksum < .claude/memory/learnings.md)
err=$(bash "$MEM" add learning --title sub --body-file sub.md 2>&1); rc=$?
check T17-add-body-heading-refused "$rc/$(cksum < .claude/memory/learnings.md)/$(printf '%s\n' "$err" | grep -c 'body line 2 starts with "## "')" "2/$sum/1"
printf 'first\n```\n## Sub\n```\nsecond\n' > subf.md
out=$(bash "$MEM" add learning --title subf --body-file subf.md 2>&1); rc=$?
check T17-add-body-heading-fenced "$rc/$(grep -c '^## Sub$' .claude/memory/learnings.md)" 0/1
# _mem_blob: absent = rc 1 and an empty out file; unreadable = rc 2
echo stale > blob.out
(. "$MEM"; _mem_blob HEAD:./no/such blob.out); rc=$?
check T17-blob-absent "$rc/$(wc -c < blob.out | tr -d ' ')" 1/0
mkdir -p t17/ro/.claude/memory t17/shim
reg decisions.md decisions_registry BDR 'Decisions registry (BDR)'
cat .claude/memory/decisions.md > t17/ro/.claude/memory/decisions.md
printf '#!/bin/sh\n[ "$1" = cat-file ] && [ "$2" = blob ] && exit 128\n' \
  > t17/shim/git
printf 'exec %s "$@"\n' "$(command -v git)" >> t17/shim/git
chmod +x t17/shim/git
(cd t17/ro && git init -q . && git config user.email t@t \
  && git config user.name t && git add -A && git commit -qm base)
(cd t17/ro && bash "$MEM" check --staged >/dev/null 2>&1)
check T17-blob-readable-baseline "$?" 0
err=$(cd t17/ro && PATH="$FIX/t17/shim:$PATH" bash "$MEM" check --staged 2>&1)
check T17-blob-read-error "$?/$(printf '%s\n' "$err" | grep -c 'cannot read the HEAD or the staged blob')" 2/1

# T12 this repo's registries pass the check
check T12-live-check "$(bash "$MEM" -C "$ROOT" check >/dev/null 2>&1; echo $?)" 0

# T13 templates are born v2; the session banner names a v1 project only
for t in decisions learnings blockers evals; do
  check "T13-template-$t-v2" "$(sed -n 2p "$ROOT/templates/memory/$t.md")" 'format: 2'
  check "T13b-template-$t-no-index" "$(grep -c '^## Index$' "$ROOT/templates/memory/$t.md")" 0
done
# Stub work dir outside $FIX: the fixture repo's `git add -A` must not
# commit the stub. Installed here so earlier cases see the repo unceilinged.
# shellcheck source=lib/tests/claude-stub.sh
. "$ROOT/lib/tests/claude-stub.sh" || exit 1
CSW=$(mktemp -d) || exit 1
trap 'chmod 700 "$FIX/ix20b/.claude/memory" 2>/dev/null
  rm -rf "$FIX" "$CSW"' EXIT
claude_stub_install "$CSW"
banner() { (cd "$1" && SESSION_START_OFFLINE=1 bash "$ROOT/hooks/session-start.sh" \
  </dev/null 2>/dev/null) | grep -c "${2:-registry v1}"; }
check T13c-banner-v1-v2 "$(banner "$FIX/v1h" 'registry v1: 1 file(s) (memory.sh check)')/$(banner "$FIX")" 1/0
cp "$FIX/v1h/.claude/memory/blockers.md" v1h.bak
printf -- '---\nformat: 2\n---\n' > "$FIX/v1h/.claude/memory/blockers.md"
check T13d-banner-flips-off "$(banner "$FIX/v1h")" 0
cat v1h.bak > "$FIX/v1h/.claude/memory/blockers.md"
# T18 the mod's entriesOf reads the same IDs as memory.sh index on this repo's
# registries (parseIndex lists no EVAL row); FAILS when they are absent
if command -v bun >/dev/null 2>&1; then
parity=$(R="$ROOT" OUT="$(bash "$MEM" -C "$ROOT" index 2>/dev/null)" \
  bun -e '
import { readFileSync } from "node:fs"
const { entriesOf, parseIndex } =
  await import(`${process.env.R}/mods/memory/hooks/register.ts`)
const read = n => readFileSync(`${process.env.R}/.claude/memory/${n}.md`, "utf8")
const a = new Set(["decisions", "learnings", "blockers"]
  .flatMap(n => entriesOf(read(n)).map(e => e.id)))
const b = new Set(parseIndex(process.env.OUT ?? "").keys())
const diff = [...a].filter(x => !b.has(x)).concat([...b].filter(x => !a.has(x)))
console.log(a.size > 0 && diff.length === 0 ? "same" : `differ ${diff}`)
' 2>&1)
check T18-entriesOf-vs-index-ids "$parity" same
else
  echo "SKIP T18-entriesOf-vs-index-ids (bun not on PATH)"
fi
# T19 a path that looks like an awk assignment (x=1.md) is a file, not stdin
printf 'x\n## sneaky\n' > 'x=1.md'
sum=$(cksum < .claude/memory/learnings.md)
bash "$MEM" add learning --title eq --body-file x=1.md </dev/null >/dev/null 2>&1
check T19-assign-body-heading-rc "$?/$(cksum < .claude/memory/learnings.md)" "2/$sum"
printf 'clean-eq-body\n' > 'x=1.md'
bash "$MEM" add learning --title eq --body-file x=1.md </dev/null >/dev/null 2>&1
check T19b-assign-body-written "$(grep -c '^clean-eq-body$' .claude/memory/learnings.md)" 1
mkdir 'a=b'
printf -- '---\nformat: 2\ntype: decisions_registry\nentry_prefix: BDR\n---\n\n# D\n\n## BDR-001 - bad\n' > 'a=b/decisions.md'
err=$(bash "$MEM" check 'a=b' 2>&1 >/dev/null </dev/null)
check T19c-assign-dir-read "$(printf '%s\n' "$err" | grep -c '^memory: ./a=b/decisions.md:9: heading shape: ## BDR-001 - bad$')" 1

# T20 index fails closed (BDR-125 A3): own subtree, shared $FIX untouched
cd "$FIX" || exit 1
mkdir -p ix20/.claude/memory
reg20() {  # <file> <type> <PREFIX> <entry heading>
  printf -- '---\nformat: 2\ntype: %s\nentry_prefix: %s\n---\n\n%s\n' \
    "$2" "$3" "$4" > "ix20/.claude/memory/$1"; }
reg20 learnings.md learnings_registry LRN '## LRN-001 — kept (2026-10-27)'
mkdir ix20/.claude/memory/blockers.md
err=$(bash "$MEM" -C ix20 index blocker 2>&1 >/dev/null); rc=$?
check T20-dir-strict-rc "$rc" 2
check T20-dir-strict-names "$(printf '%s\n' "$err" | grep -c 'blockers.md')" 1
out=$(bash "$MEM" -C ix20 index 2>ix20/err); rc=$?
check T20b-dir-lax-rc "$rc" 0
check T20b-dir-lax-warns "$(grep -c 'blockers.md' ix20/err)" 1
check T20b-dir-lax-keeps-lrn "$(printf '%s\n' "$out" | grep -c '^| LRN-001 |')" 1
rmdir ix20/.claude/memory/blockers.md
mkfifo ix20/.claude/memory/blockers.md
timeout 5 bash "$MEM" -C ix20 index blocker >/dev/null 2>&1 </dev/null
check T20c-fifo-strict-rc "$?" 2
rm ix20/.claude/memory/blockers.md
ln -s "$FIX/nowhere" ix20/.claude/memory/blockers.md
bash "$MEM" -C ix20 index blocker >/dev/null 2>&1
check T20d-dangling-strict-rc "$?" 2
rm ix20/.claude/memory/blockers.md
reg20 blockers.md blockers_registry BLK '## BLK-001 — mode (2026-10-27) [open]'
chmod 000 ix20/.claude/memory/blockers.md
if [ -r ix20/.claude/memory/blockers.md ]; then
  echo "SKIP T20e-unreadable (chmod 000 ineffective for this user)"
else
  out=$(bash "$MEM" -C ix20 index blocker 2>/dev/null); rc=$?
  check T20e-unreadable-strict-rc "$rc" 2
  check T20e-no-partial-table "$(printf '%s' "$out" | grep -c .)" 0
fi
chmod 600 ix20/.claude/memory/blockers.md
mkdir -p ix20b/.claude/memory
chmod 600 ix20b/.claude/memory
if [ -x ix20b/.claude/memory ]; then
  echo "SKIP T20f-unsearchable (chmod 600 ineffective for this user)"
else
  bash "$MEM" -C ix20b index blocker >/dev/null 2>&1
  check T20f-unsearchable-strict-rc "$?" 2
  bash "$MEM" -C ix20b index >/dev/null 2>&1
  check T20f-unsearchable-lax-rc "$?" 0
fi
chmod 700 ix20b/.claude/memory

# T-weekly: every journal line also lands in the ISO week file (default dir
# ~/.claude/weekly, MEMORY_WEEKLY_DIR overrides, empty disables)
WK="$FIX/weekly"; REPO=${PWD##*/}
MEMORY_DATE=2026-12-03 bash "$MEM" journal a
W="$WK/2026-W49.md"
check T-weekly-heading "$(head -n1 "$W")" '# 2026-W49'
check T-weekly-line "$(grep -c -F -- "- 2026-12-03 [$REPO] a" "$W")" 1
MEMORY_DATE=2026-12-03 bash "$MEM" journal b
check T-weekly-two-entries "$(grep -c '^- ' "$W")" 2
check T-weekly-one-heading "$(grep -c '^# ' "$W")" 1
MEMORY_DATE=2026-12-31 bash "$MEM" journal x
MEMORY_DATE=2027-01-01 bash "$MEM" journal y
MEMORY_DATE=2027-01-04 bash "$MEM" journal z
check T-weekly-w53 "$(grep -c '^- ' "$WK/2026-W53.md")" 2
check T-weekly-w01 "$(grep -c '^- ' "$WK/2027-W01.md")" 1
MEMORY_DATE=2026-12-04 bash "$MEM" journal 'p %s 100% a\b'
check T-weekly-verbatim "$(grep -c -F -- "- 2026-12-04 [$REPO] p %s 100% a\\b" "$W")" 1
# empty MEMORY_WEEKLY_DIR: silent, nothing written anywhere
sum_before=$(find "$WK" -type f | sort | xargs cat | cksum)
err=$(MEMORY_WEEKLY_DIR= HOME="$FIX/home-empty" bash "$MEM" journal e 2>&1 >/dev/null)
check T-weekly-empty-rc "$?" 0
check T-weekly-empty-stderr "$(printf '%s' "$err" | grep -c weekly)" 0
check T-weekly-empty-no-home "$([ -e "$FIX/home-empty/.claude/weekly" ] && echo yes || echo no)" no
check T-weekly-empty-unchanged "$(find "$WK" -type f | sort | xargs cat | cksum)" "$sum_before"
# unwritable dir (parent is a regular file): one stderr line, journal intact
: > "$FIX/afile"
err=$(MEMORY_WEEKLY_DIR="$FIX/afile/sub" bash "$MEM" journal uw 2>&1 >/dev/null)
check T-weekly-unwritable-rc "$?" 0
check T-weekly-unwritable-stderr "$(printf '%s\n' "$err" | grep -c 'weekly line not written')" 1
check T-weekly-unwritable-lines "$(printf '%s\n' "$err" | wc -l | tr -d ' ')" 1
check T-weekly-unwritable-journal "$(grep -c -x -- '- uw' .claude/memory/journal.md)" 1
# bad date: the journal takes any MEMORY_DATE; the weekly line complains once
err=$(MEMORY_DATE=garbage bash "$MEM" journal bd 2>&1 >/dev/null)
check T-weekly-baddate-rc "$?" 0
check T-weekly-baddate-stderr "$(printf '%s\n' "$err" | grep -c 'weekly line not written')" 1
# forged date (newline + junk): refused, one stderr line, nothing forged
err=$(MEMORY_DATE=$'2026-12-03\n- forged' bash "$MEM" journal fg 2>&1 >/dev/null)
check T-weekly-forged-rc "$?" 0
check T-weekly-forged-stderr "$(printf '%s\n' "$err" | wc -l | tr -d ' ')" 1
check T-weekly-forged-none "$(grep -r -c forged "$WK" | grep -vc ':0$')" 0
# default path: MEMORY_WEEKLY_DIR unset → $HOME/.claude/weekly
mkdir -p "$FIX/home"
(unset MEMORY_WEEKLY_DIR; HOME="$FIX/home" MEMORY_DATE=2026-12-03 \
  bash "$MEM" journal d)
check T-weekly-default-path "$(grep -c -F -- "[$REPO] d" \
  "$FIX/home/.claude/weekly/2026-W49.md")" 1
# T21-T24 read verbs (show / find / since): own subtree `rd`, entries written
# by hand so dates and statuses are fixed; `rdx` has no registry
mkdir -p rd/.claude/memory rdx/.claude/memory
(cd rd && reg decisions.md decisions_registry BDR R \
  && reg learnings.md learnings_registry LRN R \
  && reg blockers.md blockers_registry BLK R \
  && reg evals.md evals_registry EVAL R)
cat >> rd/.claude/memory/decisions.md <<'EOF'

## BDR-001 — Cache layer uses redis [accepted] (2026-10-01)

- **Decision**: redis for the cache, never memcached.
- **Why**: persistence needed.

## BDR-002 — Old cache choice [superseded] (2026-09-01)

- **Decision**: memcached cache cache cache.

## BDR-003 — Queue stays in postgres (2026-10-03)

- **Decision**: no broker.

```
## BDR-999 — fenced heading, not an entry
```
- **Why**: one cache less to run.
EOF
cat >> rd/.claude/memory/learnings.md <<'EOF'

## LRN-001 — redis eviction policy bites the cache (2026-10-02)

Pattern: set maxmemory-policy before load tests.

## LRN-002 — shell pipe | in a title (2026-10-02)

Pattern: quote it.
EOF
cat >> rd/.claude/memory/blockers.md <<'EOF'

## BLK-001 — cache stampede on deploy [resolved] (2026-10-04)

- **Cause**: all keys expire together.
- **Solution**: jitter on the TTL.

## BLK-002 — undated blocker [open]

- **Friction**: no date here.
EOF
cat >> rd/.claude/memory/evals.md <<'EOF'

## EVAL-001 — cache hit rate check (2026-10-05)

- **Method**: counted hits.
EOF
cat > rd/.claude/memory/journal.md <<'EOF'
---
type: journal
---

# Journal

## 2026-10-01
- cache decision taken

## 2026-10-04
- stampede fixed
- second line

## 2026-10-09
- out of window
### a sub-heading
- under it
EOF
rd() { bash "$MEM" -C rd "$@"; }
rcof() { "$@" >/dev/null 2>&1; echo "$?"; }  # <command…> → its rc alone

# T21 show: whole entry (a fenced `## ` line stays inside it), argument
# order, duplicates once, unknown ID rc 1, bad shape rc 2, capped output
want=$(cat <<'EOF'
## BDR-003 — Queue stays in postgres (2026-10-03)

- **Decision**: no broker.

```
## BDR-999 — fenced heading, not an entry
```
- **Why**: one cache less to run.
EOF
)
check T21-whole-entry "$(rd show BDR-003)" "$want"
check T21b-order-dedup \
  "$(rd show BLK-001 BDR-001 BLK-001 | grep '^## ' | cut -c4-10 | tr '\n' ' ')" \
  'BLK-001 BDR-001 '
out=$(rd show BDR-001 BDR-777 2>show.err); rc=$?
check T21c-unknown-rc "$rc" 1
check T21c-unknown-rest "$(printf '%s\n' "$out" | grep -c '^## BDR-001 ')" 1
check T21c-unknown-msg "$(cat show.err)" 'memory: BDR-777: no such entry'
check T21d-bad-id-rc "$(rcof rd show cache)" 2
check T21d-bad-id-prints-nothing "$(rd show BDR-001 cache 2>/dev/null)" ''
check T21e-no-arg "$(rcof rd show)" 2
check T21f-cap-rerun \
  "$(MEM_OUT_MAX=1800 bash "$MEM" -C rd show BDR-001 BDR-003 BLK-001 | tail -1)" \
  'show: output cap reached, rerun: memory.sh show BDR-003 BLK-001'
check T21f-cap-first-kept \
  "$(MEM_OUT_MAX=1800 bash "$MEM" -C rd show BDR-001 BDR-003 | grep -c '^## ')" 1
check T21g-one-entry-over-cap \
  "$(MEM_OUT_MAX=1700 bash "$MEM" -C rd show BDR-001 | tail -1)" \
  'show: BDR-001 cut at the output cap, full text in .claude/memory/decisions.md'
check T21g-cut-on-a-line \
  "$(MEM_OUT_MAX=1700 bash "$MEM" -C rd show BDR-001 | sed -n 1p)" \
  '## BDR-001 — Cache layer uses redis [accepted] (2026-10-01)'
check T21h-absent-registry \
  "$(bash "$MEM" -C rdx show EVAL-001 2>&1; echo "rc=$?")" \
  "$(printf 'memory: EVAL-001: no such entry\nrc=1')"
out=$(MEM_OUT_MAX=1800 bash "$MEM" -C rd show BDR-001 BDR-003 \
  $(seq -f 'BDR-%g' 100 400) | tail -1)
check T21i-rerun-bounded-head "${out:0:56}" \
  'show: output cap reached, rerun: memory.sh show BDR-003 '
check T21i-rerun-bounded-tail "${out: -21}" 'more IDs after these)'
check T21i-rerun-bounded-len "$([ ${#out} -le 1500 ] && echo ok)" ok
# T21j-m the show / MEM_OUT_MAX follow-ups: a 1600-character reserve for the
# last lines, the rerun IDs in argument order, 5 locals, a validated cap
mkdir -p rdc/.claude/memory
(cd rdc && reg decisions.md decisions_registry BDR R)
{ printf '\n## BDR-001 — big one (2026-10-01)\n\n- **Decision**: %s\n' \
    "$(printf 'x%.0s' $(seq 1 1500))"
  printf '\n## BDR-002 — small one (2026-10-02)\n\n- **Decision**: %s\n' \
    "$(printf 'y%.0s' $(seq 1 300))"; } >> rdc/.claude/memory/decisions.md
fakes=$(seq -f 'BDR-%g' 100 400)
# cap 3400: BDR-001 (about 1550 characters) fits the 1800 of room, BDR-002
# does not, and the 302 IDs left make a full rerun line
out=$(MEM_OUT_MAX=3400 bash "$MEM" -C rdc show BDR-001 BDR-002 $fakes \
  2>/dev/null)
check T21j-reserve-fits "$([ ${#out} -le 3400 ] && echo ok)" ok
line=$(printf '%s\n' "$out" | tail -1)
check T21j-reserve-rerun "${line:0:56}" \
  'show: output cap reached, rerun: memory.sh show BDR-002 '
# cap 1800, the repro: before the reserve, BDR-001 whole plus the rerun
# line printed about 3000 characters
out=$(MEM_OUT_MAX=1800 bash "$MEM" -C rdc show BDR-001 BDR-002 $fakes \
  2>/dev/null)
check T21j-cut-and-rerun-fit "$([ ${#out} -le 1800 ] && echo ok)" ok
check T21j-no-room "$(MEM_OUT_MAX=1600 bash "$MEM" -C rd show BDR-001 BDR-003)" \
  "$(printf '%s\n' \
    'show: BDR-001 cut at the output cap, full text in .claude/memory/decisions.md' \
    'show: output cap reached, rerun: memory.sh show BDR-003')"
# BDR-003 and 92 long IDs fit the 1400 characters (8 + 92 x 15 = 1388);
# BDR-999 is shorter and comes later: counted, never appended
out=$(MEM_OUT_MAX=1800 bash "$MEM" -C rd show BDR-001 BDR-003 \
  $(seq -f 'BDR-1%09g' 1 200) BDR-999 2>/dev/null | tail -1)
check T21k-rerun-order "${out: -42}" \
  'BDR-1000000092 (+109 more IDs after these)'
# spec item 3: every local of memory_show, on any number of `local` lines
check T21l-five-locals "$(awk '/^memory_show\(\)/ { on = 1 }
  on && $1 == "local" { n += NF - 1 }
  on && /^}/ { print n + 0; exit }' "$MEM")" 5
capmsg='memory: MEM_OUT_MAX must be a whole number of 1 to 7 digits, no leading zero'
for bad in 28k -5 0 007 12345678 '1 2'; do
  check "T21m-show-$bad" \
    "$(MEM_OUT_MAX=$bad bash "$MEM" -C rd show BDR-001 2>&1; echo "rc=$?")" \
    "$(printf '%s\nrc=2' "$capmsg")"
done
check T21m-find \
  "$(MEM_OUT_MAX=28k bash "$MEM" -C rd find cache 2>&1; echo "rc=$?")" \
  "$(printf '%s\nrc=2' "$capmsg")"
check T21m-since \
  "$(MEM_OUT_MAX=28k bash "$MEM" -C rd since 2026-10-01 2>&1; echo "rc=$?")" \
  "$(printf '%s\nrc=2' "$capmsg")"
check T21m-empty-is-default \
  "$(MEM_OUT_MAX='' bash "$MEM" -C rd show BDR-003)" "$(rd show BDR-003)"
check T21m-index-ignores \
  "$(MEM_OUT_MAX=28k bash "$MEM" -C rd index blocker >/dev/null 2>&1; echo $?)" 0
mkdir -p rdw/.claude/memory
printf -- '---\ntype: journal\n---\n\n# Journal\n\n## 2026-10-26\n- old\n' \
  > rdw/.claude/memory/journal.md
check T21m-write-ignores \
  "$(MEM_OUT_MAX=28k bash "$MEM" -C rdw journal 'cap ignored' >/dev/null 2>&1; echo $?)" 0
# T22 find: BM25 over the live entries (title twice + body), OR between
# words, superseded skipped, resolved blockers and evals kept, coverage line
ids() { grep '^| ' | cut -d' ' -f2 | tr '\n' ' '; }  # rows → "ID ID "
check T22-rank-live-only "$(rd find cache | ids)" \
  'BDR-001 EVAL-001 BLK-001 LRN-001 BDR-003 '
check T22b-row-shape "$(rd find cache | grep -cE \
  '^\| BDR-001 \| 2026-10-01 \| Cache layer uses redis \| accepted \| [0-9]+\.[0-9][0-9] \|$')" 1
check T22c-coverage "$(rd find cache | tail -1)" \
  'scored 7/7 live (1 closed skipped), 5 matched, top 5 shown'
check T22d-case "$(rd find CACHE | ids)" \
  'BDR-001 EVAL-001 BLK-001 LRN-001 BDR-003 '
check T22e-or-limit "$(rd find redis stampede --limit 2 | ids)" \
  'BLK-001 BDR-001 '
check T22e-option-first "$(rd find --limit 2 redis stampede | tail -1)" \
  'scored 7/7 live (1 closed skipped), 3 matched, top 2 shown'
check T22f-kind "$(rd find cache --kind blocker | ids)" 'BLK-001 '
check T22f-kind-coverage "$(rd find cache --kind blocker | tail -1)" \
  'scored 2/2 live (0 closed skipped), 1 matched, top 1 shown'
check T22g-eval-included "$(rd find hit rate | ids)" 'EVAL-001 '
check T22h-pipe-title "$(rd find pipe | grep -c \
  '^| LRN-002 | 2026-10-02 | shell pipe / in a title |  | ')" 1
check T22i-no-hit "$(rd find memcached zzz | tail -1)" \
  'no hit for: zzz (entries are English: try other words, or since <date>)'
check T22i-hit-kept "$(rd find memcached zzz | ids)" 'BDR-001 '
want=$(printf '%s\n' \
  'scored 7/7 live (1 closed skipped), 0 matched, top 0 shown' \
  'no hit for: zzz réécriture (entries are English: try other words, or since <date>)')
check T22j-none-non-ascii "$(rd find zzz réécriture)" "$want"
check T22j-none-rc "$(rcof rd find zzz)" 0
check T22k-metachar "$(rd find '.*' 'cache[' | ids)" \
  'BDR-001 EVAL-001 BLK-001 LRN-001 BDR-003 '
check T22l-cap "$(MEM_OUT_MAX=420 bash "$MEM" -C rd find cache | tail -1)" \
  'scored 7/7 live (1 closed skipped), 5 matched, top 1 shown (output cap)'
check T22m-empty-project "$(bash "$MEM" -C rdx find cache | sed -n 1p)" \
  'scored 0/0 live (0 closed skipped), 0 matched, top 0 shown'
check T22n-no-word "$(rcof rd find)" 2
check T22n-punct "$(rcof rd find '!!' '-')" 2
check T22n-limit-0 "$(rcof rd find cache --limit 0)" 2
check T22n-limit-101 "$(rcof rd find cache --limit 101)" 2
check T22n-limit-text "$(rcof rd find cache --limit abc)" 2
check T22n-kind-unknown "$(rcof rd find cache --kind nope)" 2
check T22n-option-unknown "$(rcof rd find cache --bogus)" 2
check T22n-option-no-value "$(rcof rd find cache --kind)" 2
# a registry that cannot be read follows `index`: rc 2 with its kind, named
# on stderr and skipped without
mkdir rdx/.claude/memory/blockers.md
check T22o-unreadable-kind "$(rcof bash "$MEM" -C rdx find cache --kind blocker)" 2
check T22o-unreadable-lax-rc "$(rcof bash "$MEM" -C rdx find cache)" 0
check T22o-unreadable-named \
  "$(bash "$MEM" -C rdx find cache 2>&1 >/dev/null | grep -c 'blockers.md: not a readable regular file')" 1
rmdir rdx/.claude/memory/blockers.md
# T22p one awk run reads every registry: nothing leaks from a file into the
# next. rdf/decisions.md holds a duplicate ID (v1 tolerates one) and ends
# inside an open fence; rdf/learnings.md opens with a prose preamble
mkdir -p rdf/.claude/memory
(cd rdf && reg decisions.md decisions_registry BDR R \
  && reg learnings.md learnings_registry LRN R)
cat >> rdf/.claude/memory/decisions.md <<'EOF'

## BDR-001 — Stray fence entry (2026-10-01)

- **Decision**: first copy.

## BDR-001 — Stray fence entry again (2026-10-01)

```
an opened fence that never closes
EOF
cat >> rdf/.claude/memory/learnings.md <<'EOF'

Zebra conventions live in this preamble, before any entry.

## LRN-001 — Quokka pattern (2026-10-02)

Pattern: one line.
EOF
rdf() { bash "$MEM" -C rdf "$@"; }
check T22p-fence-reset-per-file "$(rdf find quokka | ids)" 'LRN-001 '
check T22p-preamble-not-scored "$(rdf find zebra | sed -n 1p)" \
  'scored 2/2 live (0 closed skipped), 0 matched, top 0 shown'
check T22p-duplicate-id-one-row "$(rdf find stray | grep -c '^| ')" 1
out=$(rd find $(seq -f 'zq%g' 1 200) | grep '^no hit for:')
check T22q-no-hit-bounded-len "$([ ${#out} -le 400 ] && echo ok)" ok
check T22q-no-hit-bounded-count "$(grep -c 'more) (entries are English' \
  <<< "$out")" 1

# T23 since: the window day by day (journal lines, dated rows of any
# status, first-parent merges of develop and main), both bounds included
gitd() {  # <dir> <date> <git args…>: both dates at noon UTC that day
  local dir=$1 d=$2; shift 2
  (cd "$dir" && GIT_AUTHOR_DATE="${d}T12:00:00Z" \
     GIT_COMMITTER_DATE="${d}T12:00:00Z" git "$@")
}
gitnew() {  # <dir> <branch> → a repo whose first branch is <branch>
  mkdir -p "$1" && (cd "$1" && git init -q . \
    && git symbolic-ref HEAD "refs/heads/$2" \
    && git config user.email t@t && git config user.name t)
}
gitnew rd develop
gitd rd 2026-09-30 commit -q --allow-empty -m base
gitd rd 2026-10-02 checkout -q -b feature/a
gitd rd 2026-10-02 commit -q --allow-empty -m work-a
gitd rd 2026-10-04 checkout -q develop
gitd rd 2026-10-04 merge -q --no-ff -m 'Merge feature/a into develop' feature/a
gitd rd 2026-10-05 checkout -q -b feature/b
gitd rd 2026-10-05 commit -q --allow-empty -m work-b
gitd rd 2026-10-05 checkout -q develop
gitd rd 2026-10-05 commit -q --allow-empty -m dev-direct
gitd rd 2026-10-05 checkout -q feature/b
gitd rd 2026-10-05 merge -q --no-ff -m 'Merge develop into feature/b' develop
gitd rd 2026-10-06 checkout -q develop
gitd rd 2026-10-06 merge -q --no-ff -m 'Merge feature/b into develop' feature/b
gitd rd 2026-10-20 checkout -q -b feature/c
gitd rd 2026-10-20 commit -q --allow-empty -m work-c
gitd rd 2026-10-20 checkout -q develop
gitd rd 2026-10-20 merge -q --no-ff -m 'Merge feature/c into develop' feature/c
gitnew rd2 trunk
gitd rd2 2026-10-02 commit -q --allow-empty -m base
gitd rd2 2026-10-03 checkout -q -b side
gitd rd2 2026-10-03 commit -q --allow-empty -m work
gitd rd2 2026-10-03 checkout -q trunk
gitd rd2 2026-10-03 merge -q --no-ff -m 'Merge side into trunk' side
mkdir -p rd3/.claude/memory
printf '## 2026-10-02\n- lone line\n' > rd3/.claude/memory/journal.md
since() { local d=$1; shift; TZ=UTC bash "$MEM" -C "$d" since "$@"; }
sha() { sed -E 's/^merge [0-9a-f]+ /merge SHA /'; }
want=$(cat <<'EOF'
## 2026-10-01
- cache decision taken
| BDR-001 | 2026-10-01 | Cache layer uses redis | accepted |

## 2026-10-02
| LRN-001 | 2026-10-02 | redis eviction policy bites the cache |  |
| LRN-002 | 2026-10-02 | shell pipe / in a title |  |

## 2026-10-03
| BDR-003 | 2026-10-03 | Queue stays in postgres |  |

## 2026-10-04
- stampede fixed
- second line
| BLK-001 | 2026-10-04 | cache stampede on deploy | resolved |
merge SHA Merge feature/a into develop

## 2026-10-05
| EVAL-001 | 2026-10-05 | cache hit rate check |  |

## 2026-10-06
merge SHA Merge feature/b into develop

since 2026-10-01..2026-10-06: 3 journal lines, 6 entries, 2 merges on develop; 1 undated entries not placed
EOF
)
check T23-window "$(since rd 2026-10-01 --until 2026-10-06 | sha)" "$want"
check T23b-sync-merge-left-out \
  "$(since rd 2026-10-01 --until 2026-10-06 | grep -c 'into feature/b')" 0
want=$(printf '%s\n' '## 2026-10-20' \
  'merge SHA Merge feature/c into develop' '' \
  'since 2026-10-20..2026-10-27: 0 journal lines, 0 entries, 1 merges on develop; 1 undated entries not placed')
check T23c-until-defaults-to-today \
  "$(MEMORY_DATE=2026-10-27 TZ=UTC bash "$MEM" -C rd since 2026-10-20 | sha)" \
  "$want"
check T23d-any-status "$(since rd 2026-09-01 --until 2026-09-01 | sed -n 2p)" \
  '| BDR-002 | 2026-09-01 | Old cache choice | superseded |'
check T23e-empty-window "$(since rd 2026-11-01 --until 2026-11-02)" \
  'since 2026-11-01..2026-11-02: 0 journal lines, 0 entries, 0 merges on develop; 1 undated entries not placed'
# a `###` sub-heading is a line of its day, it does not close the day
want=$(printf '%s\n' '## 2026-10-09' '- out of window' '### a sub-heading' \
  '- under it' '' \
  'since 2026-10-09..2026-10-09: 3 journal lines, 0 entries, 0 merges on develop; 1 undated entries not placed')
check T23h-sub-heading-kept "$(since rd 2026-10-09 --until 2026-10-09)" "$want"
check T23-head-fallback \
  "$(since rd2 2026-10-01 --until 2026-10-06 | sha | sed -n 2p)" \
  'merge SHA Merge side into trunk'
check T23-head-fallback-named \
  "$(since rd2 2026-10-01 --until 2026-10-06 | tail -1)" \
  'since 2026-10-01..2026-10-06: 0 journal lines, 0 entries, 1 merges on HEAD; 0 undated entries not placed'
# rd3 sits inside this suite's own repo: a git that answers "not a
# repository" (rc 128) stands for a directory outside git, and for no git
mkdir -p nogit
printf '#!/bin/sh\nexit 128\n' > nogit/git
chmod +x nogit/git
want=$(printf '%s\n' '## 2026-10-02' '- lone line' '' \
  'since 2026-10-01..2026-10-06: 1 journal lines, 0 entries, merges unavailable (not a git repository); 0 undated entries not placed')
check T23-no-git \
  "$(PATH="$PWD/nogit:$PATH" TZ=UTC bash "$MEM" -C rd3 since 2026-10-01 --until 2026-10-06)" \
  "$want"
# a real repository whose `git log` fails: the failure reaches stderr
mkdir -p logfail
cat > logfail/git <<EOF
#!/bin/sh
[ "\$1" = log ] && exit 128
exec $(command -v git) "\$@"
EOF
chmod +x logfail/git
check T23-git-log-error \
  "$(PATH="$PWD/logfail:$PATH" TZ=UTC bash "$MEM" -C rd since 2026-10-01 --until 2026-10-06 2>&1 >/dev/null)" \
  'memory: since: git log failed on develop, merges not listed'
check T23f-cap-rerun \
  "$(MEM_OUT_MAX=560 TZ=UTC bash "$MEM" -C rd since 2026-10-01 --until 2026-10-06 | tail -1)" \
  'since 2026-10-01..2026-10-06: 3 journal lines, 6 entries, 2 merges on develop; 1 undated entries not placed; cut before 2026-10-02, rerun: memory.sh since 2026-10-02 --until 2026-10-06'
check T23f-cap-whole-days \
  "$(MEM_OUT_MAX=560 TZ=UTC bash "$MEM" -C rd since 2026-10-01 --until 2026-10-06 | grep -c '^## ')" 1
daycut='day 2026-10-04 cut at the output cap, 2 of 4 lines shown; the rest: .claude/memory/journal.md, memory.sh index, git log --merges'
want=$(printf '%s\n' '## 2026-10-04' '- stampede fixed' '- second line' \
  "$daycut")
check T23-one-day-over-cap \
  "$(MEM_OUT_MAX=470 TZ=UTC bash "$MEM" -C rd since 2026-10-04 --until 2026-10-04 | sed -n 1,4p)" \
  "$want"
check T23g-no-date "$(rcof rd since)" 2
check T23g-month-13 "$(rcof rd since 2026-13-01)" 2
check T23g-day-32 "$(rcof rd since 2026-10-32)" 2
check T23g-no-dashes "$(rcof rd since 20261001)" 2
check T23g-reversed "$(rcof rd since 2026-10-06 --until 2026-10-01)" 2
check T23g-wrong-flag "$(rcof rd since 2026-10-01 --til 2026-10-02)" 2
check T23g-flag-as-date "$(rcof rd since --since=2020)" 2
check T23g-until-no-value "$(rcof rd since 2026-10-01 --until)" 2
check T23g-until-bad "$(rcof rd since 2026-10-01 --until tomorrow)" 2

# T24 the read verbs under mawk (BDR-110): same entries, ranking, timeline
if [ -x /usr/bin/mawk ]; then
  mkdir -p rdmawk && ln -sf /usr/bin/mawk rdmawk/awk
  OLDPATH=$PATH; PATH="$FIX/rdmawk:$PATH"
  check T24-mawk-show \
    "$(rd show BDR-003 | grep -c '^- \*\*Why\*\*: one cache less to run\.$')" 1
  check T24-mawk-show-rerun \
    "$(MEM_OUT_MAX=1800 bash "$MEM" -C rd show BDR-001 BDR-003 BLK-001 | tail -1)" \
    'show: output cap reached, rerun: memory.sh show BDR-003 BLK-001'
  check T24-mawk-find-order "$(rd find cache | ids)" \
    'BDR-001 EVAL-001 BLK-001 LRN-001 BDR-003 '
  check T24-mawk-find-non-ascii "$(rd find zzz réécriture | tail -1)" \
    'no hit for: zzz réécriture (entries are English: try other words, or since <date>)'
  check T24-mawk-find-file-reset "$(rdf find quokka | ids)" 'LRN-001 '
  check T24-mawk-since-days \
    "$(since rd 2026-10-01 --until 2026-10-06 | grep -c '^## 2026-10-0[1-6]$')" 6
  check T24-mawk-since-last-line \
    "$(since rd 2026-10-01 --until 2026-10-06 | tail -1)" \
    'since 2026-10-01..2026-10-06: 3 journal lines, 6 entries, 2 merges on develop; 1 undated entries not placed'
  check T24-mawk-since-day-cut \
    "$(MEM_OUT_MAX=470 TZ=UTC bash "$MEM" -C rd since 2026-10-04 --until 2026-10-04 | sed -n 4p)" \
    "$daycut"
  PATH=$OLDPATH
else echo "SKIP mawk absent (T24)"; fi


check no-claude-calls "$(claude_stub_calls)" 0
echo "PASS=$pass FAIL=$fail"
[ "$fail" -eq 0 ]
