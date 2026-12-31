#!/usr/bin/env bash
# lib/tests/advisor-removed.test.sh — nothing active names the Advisor tool
# any more: Claude Code drops it in January 2027 and the user removed it on
# 2026-12-29. History keeps its words. The `plugin-advisor` agent, "advisory"
# and TripAdvisor are other things. A planted line proves the census bites.
# shellcheck disable=SC2016  # literal backticks on purpose
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
pass=0; fail=0
check() { if [ "$2" = "$3" ]; then pass=$((pass+1)); else fail=$((fail+1));
  printf 'FAIL %s: got[%s] want[%s]\n' "$1" "$2" "$3"; fi; }

# In these files a bare "the advisor" is the plugin-advisor agent: only the
# tool's own spellings count there.
agent_files=(lib/plugin-gate.md agents/plugin-advisor.md
  agents/plugin-probe.md skills/plugin-check/SKILL.md
  lib/archetype-detector.md lib/animation-lib-check.sh
  lib/tests/session-banner.test.sh lib/tests/model-routing.test.sh)
own='`advisor`|advisor tool|advisor call|advisorModel|/advisor'
own="$own|§ Advisor|ADVISOR:|subagent-advisor|conseiller"
history=(':!CHANGELOG.md' ':!.claude/memory' ':!.claude/tasks'
  ':!.claude/audits' ':!docs/superpowers' ':!docs/context-performance'
  ':!lib/tests/fixtures'
  ':!lib/tests/advisor-removed.test.sh')
# The local measures read past sessions: they name the tool to price what it
# cost, they tell nobody to call it. Five files, by name, never a folder.
readers=(docs/MEASURES.md lib/measures/extract.py lib/measures/indicators.py
  lib/measures/names.py lib/tests/measures_test.py)

census() { # file:line:word of every active mention under $1
  git -C "$1" grep -InioE '[a-z_-]*advisor[a-z]*|conseiller' -- . "${history[@]}" \
    "${agent_files[@]/#/:!}" "${readers[@]/#/:!}" |
    grep -viE ':[a-z_-]*(plugin[-_]advisor|tripadvisor|advisor(y|ies))$'
  git -C "$1" grep -InioE "$own" -- "${agent_files[@]}"
}

# Control: a throwaway repository with planted lines
W=$(mktemp -d) || exit 1
trap 'rm -rf "$W"' EXIT
mkdir -p "$W/lib"
printf '%s\n' 'call the `advisor` tool once' > "$W/lib/a.md"
printf '%s\n' 'the advisor emits tokens' '§ Advisor' 'call the Advisor Tool' \
  'PLUGIN ADVISOR' > "$W/lib/plugin-gate.md"
printf '%s\n' 'un appel au Conseiller' > "$W/lib/c.md"
printf '%s\n' 'plugin-advisor' 'Advisory only' 'TripAdvisor' > "$W/lib/b.md"
printf '%s\n' '"advisorModel": "fable"' > "$W/settings.json"
printf '%s\n' 'Advisor removed' > "$W/CHANGELOG.md"
mkdir -p "$W/lib/measures"
printf '%s\n' 'call the advisor' > "$W/lib/measures/other.py"
git -C "$W" init -q && git -C "$W" add -A
check C1-control "$(census "$W" | cut -d: -f1,2 | sort | tr '\n' ' ')" \
  "$(printf '%s ' lib/a.md:1 lib/c.md:1 lib/measures/other.py:1 \
    lib/plugin-gate.md:2 lib/plugin-gate.md:3 settings.json:1)"

hits=$(census "$ROOT")
check A1-no-active-mention "$(printf '%s' "$hits" | grep -c .)" 0
[ -z "$hits" ] || printf '%s\n' "$hits" | head -40

# a reader that stops naming the tool leaves the list
check A3-readers-used "$(cd "$ROOT" && grep -Li advisor "${readers[@]}" 2>&1)" ''

# every hook settings.json runs from this repository exists
check A2-hooks-exist "$(jq -r '.hooks[][].hooks[].command' \
  "$ROOT/settings.json" |
  grep -oE '\.claude/hooks/[a-z0-9-]+\.sh' | sort -u |
  while read -r h; do [ -f "$ROOT/hooks/${h##*/}" ] || echo "$h"; done)" ''

printf 'advisor-removed: %d pass, %d fail\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
