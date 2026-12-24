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
# headings <SKILL.md> → the STEP headings outside fences, counted
headings() {
  awk '/^[ \t]*```/ { f = !f; next } !f' "$1" | grep -c '^## STEP '
}

# ── the table against the live skills ─────────────────────────────────────
live=""
for wf in feat bugfix hotfix ship-feature init-project; do
  run "$wf"
  check "rc $wf" "$([ "$rc" = 0 ] && echo 1)"
  live="$live$out
"
done
bad=""; rows=0
while IFS='|' read -r _ key how _; do
  key="${key// /}"; how="${how// /}"
  case "$key" in */*) ;; *) continue ;; esac
  rows=$((rows+1))
  case "$how" in once|central|adapted) ;; *) bad="$bad $key:$how" ;; esac
  printf '%s' "$live" \
    | awk -F '\t' -v k="$key" -v h="$how" \
        '$1 == k && $3 == h { f = 1 } END { exit !f }' || bad="$bad $key"
done < "$TABLE"
out="$bad"
check "every row names a live step" \
  "$([ -z "$bad" ] && [ "$rows" -gt 0 ] && echo 1)"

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
printf '%s\n' '# demo' '## STEP 0 — SCOPE' '```' '## STEP 7 — FENCED' '```' \
  '## STEP 0.5 — GATE' '## STEP 1b — AGAIN' '## STEP 1: COLON' \
  '## Other' > "$ORCH_SKILLS/demo/SKILL.md"
printf '%s\n' '| Step | In a lot | What changes |' '|---|---|---|' \
  '| demo/0 | once | one |' \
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

echo "PASS=$pass FAIL=$fail"
[ "$fail" -eq 0 ]
