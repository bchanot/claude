#!/usr/bin/env bash
# lib/tests/settings-template.test.sh — the settings template ships no
# wildcard interpreter allow and no npx ask (contract permissions-defaults),
# the rule that keeps permission findings with the user, and the generator
# lines that cite them. Baseline = b88b209 (run-base). Reads only repo files.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
# shellcheck source=../project-rules.sh disable=SC1091
source "$ROOT/lib/project-rules.sh"
pass=0; fail=0
check() { if [ "$2" = "$3" ]; then pass=$((pass+1)); else fail=$((fail+1));
  printf 'FAIL %s: got[%s] want[%s]\n' "$1" "$2" "$3"; fi; }
has() { grep -qF -- "$2" "$1" && echo yes || echo no; }

BASE=b88b209
TPL=templates/settings/settings.json
RULE=rules/settings-permissions.md
DOC=templates/settings/SETTINGS.md
CLAUSE='no wildcard interpreter allow (node, python, python3, php, ts-node, tsx) and no npx ask unless the user names one'
REMOVED='["Bash(python *)","Bash(python3 *)","Bash(php *)","Bash(node *)","Bash(ts-node *)","Bash(tsx *)"]'
NPX_RE='^Bash\(npx[ :]'
INTERP_RE='^Bash\((node|python[0-9.]*|php|ts-node|tsx)[ :]'
cd "$ROOT" || exit 1
base=$(git show "$BASE:$TPL")

# ── T1 / T1c: valid JSON, blocks preserved ──
check T1-template-parses "$(jq -e . "$TPL" >/dev/null 2>&1 && echo ok)" ok
# offset 2: the emptied node/ts-node/tsx block in allow and the npx entry in ask
blanks() { grep -c '^$'; }
check T1c-block-count "$(blanks < "$TPL")" "$(( $(printf '%s\n' "$base" | blanks) - 2 ))"
check T1c-no-double-blank "$(awk 'NR>1 && prev=="" && $0=="" {n++} {prev=$0} END {print n+0}' "$TPL")" 0

# ── T1b: kept entries ──
check T1b-allow-kept "$(jq -c '.permissions.allow' "$TPL")" \
  "$(printf '%s\n' "$base" | jq -c --argjson s "$REMOVED" '.permissions.allow - $s')"
check T1b-ask-kept "$(jq -c '.permissions.ask' "$TPL")" \
  "$(printf '%s\n' "$base" | jq -c '.permissions.ask - ["Bash(npx *)"]')"

# ── T2 / T3: removed entries absent ──
check T2-no-npx-ask "$(jq -r --arg re "$NPX_RE" \
  '.permissions.ask[] | select(test($re))' "$TPL")" ""
check T3-no-interpreter-allow "$(jq -r --arg re "$INTERP_RE" \
  '.permissions.allow[] | select(test($re))' "$TPL")" ""

# ── T4: positive control, the T2/T3 filters bite ──
fix='{"permissions":{"allow":["Bash(node *)","Bash(python3:*)"],"ask":["Bash(npx *)"]}}'
hits=$(printf '%s' "$fix" | jq -r --arg a "$NPX_RE" --arg b "$INTERP_RE" \
  '(.permissions.ask[] | select(test($a))), (.permissions.allow[] | select(test($b)))' | wc -l)
check T4-filters-bite "$hits" 3

# ── T5 / T6: the rule ──
globs=$(_rules_globs "$(_rules_frontmatter "$RULE")" 2>/dev/null | paste -sd,)
check T5-rule-globs "$globs" '**/settings.json,**/settings.local.json'
check T6a-rule-sentence-a "$(has "$RULE" 'Claude never adds, removes, moves, narrows or widens a permission entry on a finding alone.')" yes
check T6b-rule-sentence-c "$(has "$RULE" 'Claude adds no wildcard interpreter allow and no npx ask unless the user names it; such an entry already there stays until the user removes it or names its removal.')" yes
check T6c-rule-reported "$(has "$RULE" 'is reported to the user')" yes
check T6d-rule-pointer "$(has "$RULE" '~/.claude/templates/settings/SETTINGS.md')" yes

# ── T7: SETTINGS.md ──
check T7a-doc-sentence "$(has "$DOC" 'So the template ships none of the six wildcard interpreter allows (node, python, python3, php, ts-node, tsx) and no npx ask: outside auto those commands prompt, and npx falls to § Package installs.')" yes
check T7b-doc-rule-pointer "$(has "$DOC" '~/.claude/rules/settings-permissions.md')" yes

# ── T8 / T9: generators ──
phase2=$(awk '/^## PHASE 2/{p=1;next} /^## /{p=0} p' agents/onboarder.md)
check T8a-onboarder-node "$(printf '%s' "$phase2" | grep -cF 'npm/node/ts-node')" 0
check T8b-onboarder-python "$(printf '%s' "$phase2" | grep -cF 'python/pytest')" 0
check T8c-onboarder-php "$(printf '%s' "$phase2" | grep -cF 'composer/php')" 0
check T8d-onboarder-clause "$(has agents/onboarder.md "$CLAUSE")" yes
check T9-scaffolder-clause "$(has agents/scaffolder.md "$CLAUSE")" yes

printf 'PASS=%s FAIL=%s\n' "$pass" "$fail"; [ "$fail" -eq 0 ]
