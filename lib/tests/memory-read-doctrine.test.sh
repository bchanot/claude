#!/usr/bin/env bash
# lib/tests/memory-read-doctrine.test.sh — locks of the memory read doctrine,
# one per planned sentence (LRN-312): Session start names the read verbs,
# CLAUDE.global.md keeps its 320 lines (BDR-062), no prose tells to read a
# registry with a raw shell tool (rtk cuts those, BDR-162), the pre-plan
# scan reads through memory.sh inside an analyzer whose return is checked
# (BDR-035).
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
pass=0; fail=0
check() { if [ "$2" = "$3" ]; then pass=$((pass+1)); else fail=$((fail+1));
  printf 'FAIL %s: got[%s] want[%s]\n' "$1" "$2" "$3"; fi; }
G="$ROOT/CLAUDE.global.md"
has() { /usr/bin/grep -cF -- "$1" "$ROOT/$2"; }  # <text> <file> → line count

# raw_reads <file>… → "file:line:text" per line that reads a registry file
# with a raw shell tool instead of memory.sh, a quoted pattern holding `|`
# included
raw_reads() {
  /usr/bin/grep -nHE \
    '(^|[^A-Za-z])(grep|rg|cat|head|tail|sed|awk) .*\.claude/memory/[A-Za-z*]+\.md' \
    "$@" 2>/dev/null
}
count() { wc -l | tr -d ' '; }

# D1 flip-test (LRN-096): the checker bites on the three old lines (a guarded
# grep, a pattern with alternation, a glob) and stays quiet on prose that
# only names a registry
OLD=$(mktemp) || exit 1; OK=$(mktemp) || exit 1
trap 'rm -f "$OLD" "$OK"' EXIT
cat > "$OLD" <<'EOF'
      [ -d .claude/memory ] && grep -nE '^## BLK-' .claude/memory/blockers.md
grep -niE 'symlink|cd -P|BASH_SOURCE' .claude/memory/learnings.md
         && grep -nE '^## (BDR|LRN|BLK|EVAL)-[0-9]+' .claude/memory/*.md
EOF
cat > "$OK" <<'EOF'
- would catch the same bug: propose `LRN-XXX` in `.claude/memory/learnings.md`.
- Bug that cost time to locate → `BLK-XXX` in `.claude/memory/blockers.md`.
- the root cause exposed a pattern → an entry in `.claude/memory/learnings.md`.
bash ~/.claude/lib/memory.sh index blocker   # never a raw read of blockers
EOF
check D1-flip-bites "$(raw_reads "$OLD" | count)" 3
check D1b-flip-quiet "$(raw_reads "$OK" | count)" 0

# D2 census: first-party prose under skills, agents, lib and rules
mapfile -t FILES < <(cd "$ROOT" && find skills agents lib rules -type f \
  -name '*.md' -not -path 'skills/graphify/*' \
  -not -path 'skills/impeccabl[e]/*' -not -path 'skills/synced/*' \
  -not -path 'skills/.trash/*' -not -path 'agents/impeccable-*' \
  -not -path 'lib/tests/*' | sort)
check D2-census-not-empty "$([ "${#FILES[@]}" -gt 20 ] && echo yes)" yes
check D2-no-raw-registry-read "$(cd "$ROOT" && raw_reads "${FILES[@]}")" ''

# D3 Session start names the read verbs, once
check D3-session-start-verbs \
  "$(/usr/bin/grep -cF 'bash ~/.claude/lib/memory.sh since|find|show' "$G")" 1
# D4 the doctrine file keeps its density budget
check D4-320-lines "$([ "$(wc -l < "$G")" -le 320 ] && echo ok)" ok
# D5 the digest rule names parked in the doctrine
check D5-parked-in-doctrine "$(/usr/bin/grep -c 'ones skipped' "$G")" 1

# D6 the scan reads through memory.sh, in an analyzer, never in the main
# loop, and a return without its coverage line is a failed scan
L=lib/analyze-before-plan.md
check D6-pass1-index "$(has 'memory.sh -C <project root> index' "$L")" 1
check D6b-pass2-show "$(has 'memory.sh -C <project root> show' "$L")" 1
check D6c-never-main-loop "$(has 'never in the main loop' "$L")" 1
check D6d-return-check "$(has 'memory scan failed' "$L")" 1
check D6e-debug-no-scan "$(has 'DEBUG MODE → no scan' agents/analyzer.md)" 1
check D6f-no-grep-scan "$(has 'PASS 1: grep' agents/analyzer.md)" 0
for f in "$L" agents/analyzer.md skills/feat/SKILL.md skills/bugfix/SKILL.md
do
  check "D6g-memory-only $f" \
    "$([ "$(has MEMORY-ONLY "$f")" -ge 1 ] && echo yes)" yes
  check "D6h-return-check $f" \
    "$([ "$(has 'RETURN CHECK' "$f")" -ge 1 ] && echo yes)" yes
done
check D6i-hotfix-index-blocker \
  "$(has 'memory.sh index blocker' skills/hotfix/SKILL.md)" 1
check D6j-analyze-can-dispatch \
  "$(/usr/bin/grep -c '^allowed-tools: .*Agent' "$ROOT/skills/analyze/SKILL.md")" 1
check D6k-ship-feature-old-guard-gone \
  "$(has 'bare glob' skills/ship-feature/SKILL.md)" 0
# D7 capitalize dedups through the read verbs
check D7-capitalize-find \
  "$(has 'memory.sh find symlink' skills/capitalize/SKILL.md)" 1
check D7b-capitalize-since \
  "$(has 'memory.sh since <' skills/capitalize/SKILL.md)" 1

printf 'memory-read-doctrine: %d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
