#!/usr/bin/env bash
# lib/tests/plan-challenger.test.sh — structure lock: the plan-challenger agent,
# the reusable lib/challenge-plan.md phase, and every reflection orchestrator that
# wires it (3-way adversarial plan challenge, BDR-066). STATIC only — the agent's
# adversarial behavior needs a live model (manual smoke), not a CI gate.
set -u
R="$(cd "$(dirname "$0")/../.." && pwd)"
skdir() { ls -d "$R"/skills/"$1" "$R"/skills/pack-*/skills/"$1" 2>/dev/null | head -1 | sed "s#^$R/##"; }
pass=0; fail=0
ok() { pass=$((pass+1)); }
ko() { fail=$((fail+1)); printf 'FAIL %s\n' "$1"; }
has() { if grep -qF "$2" "$R/$1"; then ok; else ko "$1 missing: $2"; fi; }
fm_lacks() { if awk 'NR<=10' "$R/$1" | grep -qF "$2"; then ko "$1 frontmatter must NOT contain: $2"; else ok; fi; }

A="agents/plan-challenger.md"
L="lib/challenge-plan.md"

# 1) agent shape
has "$A" "name: plan-challenger"
has "$A" "tools: Read, Grep, Glob, Bash"
fm_lacks "$A" "model: sonnet"                        # BDR-066: audit judgment → NOT sonnet-pinned
has "$A" "CHALLENGE — LENS:"                          # load-bearing verdict grammar
has "$A" "VERDICT: SOLID | CONCERNS(n) | FATAL(n)"
has "$A" "correctness"
has "$A" "robustness"
has "$A" "simplicity"
has "$A" "Report-only"
has "$A" "grounded doubt"                             # uncertain findings → [MINOR], not self-censored (Opus 5 literalism)

# 2) reusable phase — the mechanism lives here (one canonical include)
has "$L" 'subagent_type="plan-challenger"'
has "$L" "BDR-066"                                   # challengers on the big model
has "$L" "a mute verifier is NEVER a PASS"           # fail-safe (never fail open)
has "$L" "Severity-driven"                           # any single-lens BLOCKER = must-address
has "$L" "RE-THINK"                                  # findings re-plan the aspect, not just noted
has "$L" "correctness | robustness | simplicity"
has "$L" "CHALLENGE SUMMARY"
has "$L" "build-plan"                                # the three KINDs
has "$L" "proposals"
has "$L" "fix-bundle"

# 3) every reflection orchestrator wires the phase + carries a challenge summary
#    (hotfix wires it under a logic-only guard — STEP 1.8)
for s in ship-feature init-project feat bugfix hotfix onboard audit-delta code-clean seo geo harden web-validate; do
  has "$(skdir "$s")/SKILL.md" "lib/challenge-plan.md"
  has "$(skdir "$s")/SKILL.md" "CHALLENGE SUMMARY"
done

# 4) bounded challengers (pipeline-speed): one budget source, one
#    confirmation brief that names the sections the revision changed
has "$L" "## BUDGET"
has "$L" "A challenger's advisor call is at most its 20th tool call; past it without a"
has "$L" "call, it makes none. Measured 2026-12-21 on 314 challenger calls, 37 of them"
has "$L" "timeouts: 1 fell before the 20th tool call, 3 before the 30th, 11 before"
has "$L" "the 50th (an \`execution_time_exceeded\` near 360 s, nothing returned). The main"
has "$L" "loop writes \`BUDGET: 20\` into every challenger brief. This section is the"
has "$L" "only place the number is written; every other file cites this section."
has "$L" "Past it, the challenger makes no advisor call and reads only the \`SCOPE\` files."
has "$L" "BUDGET: <the number in § BUDGET>"
has "$L" "the files the challenger reads first, as a path list (the files"
has "$L" "and dirs the plan touches; grounds the critique). It may read beyond them"
has "$L" "challenger (brief below), max 1 extra pass, then the gate. A BLOCKER or"
has "$L" "Confirmation brief: \`PLAN\` (the revised file), \`LENS: correctness\`,"
has "$L" "\`CHANGED: <headings or step labels of the revised sections, removed ones"
has "$L" "listed with (removed)>\`, \`SCOPE\`, \`CONSTRAINTS\`, \`BUDGET\`. The challenger"
has "$L" "reads those sections and what they reference. It stays blind (no author"
has "$L" "note, no finding, no advisor answer)."
has "$L" "confirmation challenger, briefed as in the re-challenge above, whose"
has "$A" "\`SCOPE: <the files you read first>\` — where to ground your critique; read"
has "$A" "beyond it only inside your BUDGET; past it, read only these files."
has "$A" "\`BUDGET: <n>\` — your advisor call is at most your BUDGET-th tool call."
has "$A" "No \`BUDGET\` in the brief → use \`~/.claude/lib/challenge-plan.md\` § BUDGET."
has "$A" "\`CHANGED: <headings or step labels>\` (optional, confirmation pass only) —"
has "$A" "the revised sections; removed sections are listed with \`(removed)\`, and you"
has "$A" "check the plan's remaining references to them. It carries no rationale."
has "$A" "Read those sections first, plus what they reference; the rest of the plan"
has "$A" "with \`CHANGED\` (see INPUT), read"
has "$A" "verdict, whatever the harness prompt schedules; the advisor call is at most"
has "$A" "your BUDGET-th tool call. Past it without a call → make none:"
has "$A" "\`ADVISOR: not called (budget)\`. Tool not listed or call"
has "$A" "erroring → proceed, no retry. Advice may add or sharpen a finding."
has "$A" "when the tool is not listed, the call errored or the budget passed. An"
has "$A" "ADVISOR: changed: <what> | no change | not called (absent | error | budget)"
has "$A" "brief carrying \`BUDGET\` (\`lib/challenge-plan.md\` § BUDGET)."
has "$A" "correctness challenger briefed with \`CHANGED\` (see INPUT)."
# the number has one home: no other file carries it (positive control first)
pat='BUDGET: 20|20 tool calls|20th tool call'
owner=$(cd "$R" && grep -rlE "$pat" lib | grep -c '^lib/challenge-plan.md$')
if [ "$owner" = 1 ]; then ok; else ko "BUDGET census control: owner file not found"; fi
# our own files only: grep -r skips symlinked dirs; the vendored copies and
# the packs are excluded by name so a `make update` cannot red this census
others=$(cd "$R" && grep -rlE "$pat" agents lib skills hooks \
  CLAUDE.global.md README.md USAGE.md 2>/dev/null \
  --exclude-dir='gstack*' --exclude-dir='pack-*' \
  --exclude-dir=requesting-code-review --exclude-dir=writing-plans \
  --exclude-dir=subagent-driven-development --exclude-dir=synced \
  | grep -vc -e '^lib/tests/' -e '^lib/challenge-plan.md$')
if [ "$others" = 0 ]; then ok; else ko "BUDGET number restated outside lib/challenge-plan.md"; fi

printf 'plan-challenge structure lock: %d pass, %d fail\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
