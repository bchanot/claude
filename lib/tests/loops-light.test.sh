#!/usr/bin/env bash
# ============================================================
# Structure locks — light-flow wiring (verify-loops lot 4)
# feat/bugfix get contract + fresh verifier + security gate
# (bounded 3x); hotfix gets contract + security gate whose
# FAILURE REVERTS (never loops). Locks the load-bearing clauses.
# ============================================================
set -u

REPO="$(cd "$(dirname "$0")/../.." && pwd)"
INC="$REPO/lib/verify-secure-loop.md"
FSK="$REPO/skills/feat/SKILL.md"
BUG="$REPO/agents/bugfixer.md"
BSK="$REPO/skills/bugfix/SKILL.md"
HOT="$REPO/agents/hotfixer.md"
HSK="$REPO/skills/hotfix/SKILL.md"
GSK="$REPO/skills/guardrails/SKILL.md"
ASK="$REPO/skills/a11y/SKILL.md"
HSKL="$REPO/skills/hotfix/SKILL.md"
AUD="$REPO/agents/security-auditor.md"
EFF="$REPO/lib/effort-shift.md"
SFK="$REPO/skills/ship-feature/SKILL.md"
ISK="$REPO/skills/init-project/SKILL.md"
PASS=0; FAIL=0

tf() { # tf <label> <file> <fixed-string>
  if grep -qF -- "$3" "$2" 2>/dev/null; then
    echo "  PASS $1"; PASS=$((PASS+1))
  else
    echo "  FAIL $1 — missing: $3"; FAIL=$((FAIL+1))
  fi
}
tr_() { # tr_ <label> <file> <ERE>
  if grep -qE -- "$3" "$2" 2>/dev/null; then
    echo "  PASS $1"; PASS=$((PASS+1))
  else
    echo "  FAIL $1 — no match: $3"; FAIL=$((FAIL+1))
  fi
}
tn() { # tn <label> <file> <fixed-string> — PASS when ABSENT (mirror of tf, inverted)
  if grep -qF -- "$3" "$2" 2>/dev/null; then
    echo "  FAIL $1 — present (should be absent): $3"; FAIL=$((FAIL+1))
  else
    echo "  PASS $1"; PASS=$((PASS+1))
  fi
}

echo "── verify-secure-loop.md (shared include) ──"
if [ -f "$INC" ]; then echo "  PASS include exists"; PASS=$((PASS+1)); else echo "  FAIL include missing"; FAIL=$((FAIL+1)); fi
tf "gate1 fresh verifier"        "$INC" "GATE 1 — REQUEST CONFORMITY (fresh verifier)"
tf "gate2 fresh auditor"         "$INC" "GATE 2 — SECURITY (fresh security-auditor)"
tf "blind — no dev summary"      "$INC" "Never pass the dev's summary"
tf "conforme first pass no loop" "$INC" "First-pass conforme = no loop"
tf "conformity max 3"            "$INC" "Max 3 conformity iterations"
tf "security max 3"              "$INC" "Max 3 security iterations"
tf "reverify request first"     "$INC" "re-verify the REQUEST first"
tf "order invariant"            "$INC" "always re-checked BEFORE security"
tf "mute never a pass (verify)" "$INC" "NEVER a PASS"
tf "nominal cheap stated"       "$INC" "one verifier dispatch + one security dispatch"
tf "nominal sent together"      "$INC" "one verifier dispatch + one security dispatch, sent together"
tf "first pass heading"         "$INC" "## FIRST PASS — gates in parallel"
tf "first pass defined"         "$INC" "The first pass is the run's first GATE 1 dispatch, after however many GATE 0"
tf "first pass one message"     "$INC" "rounds. Once GATE 0 is MET for it, the main loop dispatches GATE 1 and"
tf "first pass same diff"       "$INC" "GATE 2 in ONE message, on the same diff."
tf "first pass review joins"    "$INC" "review dispatches it in that same message."
tf "first pass gate0 ran suite"  "$INC" "GATE 0 already ran the project suite (the contract's suite criterion;"
tf "first pass suite fallback"  "$INC" "without one, the verifier's \`TEST\` runs it): the review and the auditor run"
tf "first pass others run none" "$INC" "none in this pass. The auditor brief stays scope"
tf "first pass auditor blind"   "$INC" "no verifier output reaches it (LRN-208). All green → DONE."
tf "first pass read together"   "$INC" "First-pass verdicts are read together here: the per-gate bullets below"
tf "first pass bullets re-loop" "$INC" "(CONFORME, ECARTS, PASS, BLOCK) route re-loops only. Verdicts"
tf "first pass human first"     "$INC" "that go to the human, and structural failures, are handled first by their"
tf "first pass human list"      "$INC" "own gate's rule, before any fix dispatch: ABANDONED, UNVERIFIABLE-only. An"
tn "first pass old human list"  "$INC" "UNVERIFIABLE-only, an"
tf "first pass out-of-scope"    "$INC" "out-of-scope file follows its own rule: its removal rides the fix dispatch,"
tf "first pass dev justif"      "$INC" "and only a dev justification goes to the human micro-gate. A structural"
tf "first pass retry only member" "$INC" "failure of any first-pass member is retried once, fresh, re-dispatching"
tf "first pass review retry human" "$INC" "retry, then the human."
tf "first pass any red"         "$INC" "Any red → ONE fix dispatch carries only the dev-fixable red results: the"
tf "first pass minor triage"    "$INC" "items with reproducible evidence (MINOR triage unchanged)."
tf "first pass reloop ordered"  "$INC" "re-loop then replays the gates in order, one dispatch at a time"
tf "first pass caps per gate"   "$INC" "(§ Order invariant). Each verdict counts toward its own gate's cap as"
tf "first pass green goes stale" "$INC" "before; a first-pass green verdict no longer counts toward DONE once a fix"
tf "first pass skip reads it"   "$INC" '"each on its first attempt") reads this pass: all green here is the first'
tf "gate0 met first pass"       "$INC" "go to GATE 1 (first pass: GATE 1 and GATE 2 together,"
tf "gate1 conforme first pass"  "$INC" "on a re-loop go to GATE 2; on the first pass GATE 2 already"
tf "gate2 first pass together"  "$INC" "On the first pass once GATE 0 is MET, together with GATE 1 (§ FIRST PASS);"
tf "gate2 re-loop only after"   "$INC" "on a re-loop, only after GATE 1 is \`CONFORME\`. Dispatch a FRESH"

echo "── feat/SKILL.md (feat orchestrator wiring) ──"
tf "feat contract step"         "$FSK" "STEP 0.7 — CONTRACT"
tf "feat contract-interview"    "$FSK" "lib/contract-interview.md"
tf "feat verify+secure step"    "$FSK" "STEP 4 — VERIFY + SECURE"
tf "feat uses shared include"   "$FSK" "lib/verify-secure-loop.md"
tf "feat gate0 floor"           "$FSK" "GATE 0 — deterministic floor"
tf "feat nominal 1+1 dispatch"  "$FSK" "verifier + one security dispatch"
tf "feat dispatches feater"     "$FSK" 'subagent_type="feater"'

echo "── skills/bugfix/SKILL.md (bugfix wiring — reflection inline) ──"
tf "bug contract step"          "$BSK" "STEP 3.5 — CONTRACT"
tf "bug diagnosis feeds it"     "$BSK" "feeds it: REQUEST verbatim"
tf "bug fresh gates"            "$BSK" "the two fresh gates per"
tf "bug uses shared include"    "$BSK" "lib/verify-secure-loop.md"
tf "bug gate0 floor"            "$BSK" "GATE 0 — deterministic floor"
tf "bug dispatches bugfixer"    "$BSK" 'subagent_type="bugfixer"'

echo "── skills/guardrails/SKILL.md (fix loop reuses the bugfix circuit) ──"
tf "guardrails contract include" "$GSK" "lib/contract-interview.md"
tf "guardrails uses shared include" "$GSK" "lib/verify-secure-loop.md"
tf "guardrails dispatches bugfixer" "$GSK" 'subagent_type="bugfixer"'
tf "guardrails scanner is the oracle" "$GSK" "EXPECT: GUARDRAILS-CLEAR"
tf "guardrails positive control" "$GSK" "Positive control"
tf "guardrails approval gate" "$GSK" "Nothing is applied without the user's explicit acceptance"
tf "guardrails re-pass baseline" "$GSK" "GUARDRAILS-NO-NEW"

echo "── skills/a11y/SKILL.md (fix loop reuses the bugfix circuit) ──"
tf "a11y contract include" "$ASK" "lib/contract-interview.md"
tf "a11y uses shared include" "$ASK" "lib/verify-secure-loop.md"
tf "a11y dispatches bugfixer" "$ASK" 'subagent_type="bugfixer"'
tf "a11y scanner is the oracle" "$ASK" "EXPECT: A11Y-CLEAR"
tf "a11y positive control" "$ASK" "Positive control"
tf "a11y approval gate" "$ASK" "Nothing is applied without the user's explicit acceptance"
tf "a11y re-pass baseline" "$ASK" "A11Y-NO-NEW"

echo "── agents/bugfixer.md (bugfix executor — sonnet, no Agent) ──"
tn "bugfixer lacks Agent tool"  "$BUG" "Agent"
tf "bugfixer model sonnet"      "$BUG" "model: sonnet"
tf "bugfixer report grammar"    "$BUG" "BUGFIX-EXEC REPORT"

echo "── hotfixer.md (hotfix executor — sonnet, no Agent) ──"
tn "hotfixer lacks Agent tool"  "$HOT" "Agent"
tf "hotfixer model sonnet"      "$HOT" "model: sonnet"
tf "hotfixer report grammar"    "$HOT" "HOTFIX-EXEC REPORT"

echo "── skills/hotfix/SKILL.md (hotfix wiring — revert, not loop) ──"
tf "hotfix silent contract"     "$HSKL" "STEP 1.7 — CONTRACT (silent autofill)"
tf "hotfix pass B at locate"    "$HSKL" "run pass B of"
tf "hotfix security gate"       "$HSKL" "Security gate (fresh auditor)"
tf "hotfix block reverts"       "$HSKL" "failure REVERTS, never loops"
tf "hotfix no verifier"         "$HSKL" "No verifier is dispatched at hotfix weight"
tf "hotfix skill has Agent"     "$HSK" "  - Agent"
tf "hotfix dispatches hotfixer" "$HSKL" 'subagent_type="hotfixer"'

echo "── DEGRADED on the TOOL line, feat/bugfix skip (BUGS-FOUND:134) ──"
for f in "$FSK" "$BSK"; do
  n=$(basename "$(dirname "$f")")
  tf "$n skip not DEGRADED"   "$f" "security PASS (not DEGRADED),"
  tf "$n skip first attempt"  "$f" "each on its first attempt;"
  tf "$n skip out of view"    "$f" "a verdict no longer in view runs the call."
  tf "$n skip names TOOL"     "$f" "auditor's \`TOOL:\` line, beside a PASS."
done
tf "effort-shift names TOOL"  "$EFF" "auditor's \`TOOL:\` line. A skipped call"
for f in "$INC" "$AUD" "$HSKL"; do
  n=$(basename "$(dirname "$f")")/$(basename "$f")
  tf "$n PASS reads TOOL"     "$f" "\`PASS\` → read the \`TOOL:\` line first"
  tf "$n DEGRADED off VERDICT" "$f" "never on the VERDICT line;"
  tf "$n no TOOL structural"  "$f" "a PASS with no \`TOOL:\` line"
  tf "$n structural (below)"  "$f" "structural failure (below)"
  tn "$n DEGRADED no verdict" "$f" "\`DEGRADED\`"
  tn "$n DEGRADED no branch"  "$f" "DEGRADED (semgrep absent) →"
done

echo "── end-of-run merge reuse at the site (TODO:14, LRN-297) ──"
tf "effort-shift merge reuse"  "$EFF" "reuses the last run's answer, or its skip, and names any code commit"
for f in "$ASK" "$GSK" "$SFK" "$ISK"; do
  n=$(basename "$(dirname "$f")")
  tf "$n merge reuses answer"  "$f" "the gates. A later merge proposal reuses this"
  tf "$n names later commits"  "$f" "names any code commit made after it (doc and memory"
  tf "$n doc/memory excepted"  "$f" "commits excepted)."
done
for f in "$FSK" "$BSK"; do
  n=$(basename "$(dirname "$f")")
  tf "$n merge reuses answer"  "$f" "the gates. A later merge proposal reuses the last run's answer,"
  tf "$n reuse covers skip"    "$f" "or its skip, and names any code commit made after it (doc and memory"
  tf "$n doc/memory excepted"  "$f" "commits excepted)."
done

echo "── first pass in parallel: the citers (pipeline-speed) ──"
tf "feat first pass together"   "$FSK" "go out together in one message; the human-routed verdicts go first,"
tf "feat one fix dev-fixable"   "$FSK" "ONE fix dispatch carries the dev-fixable reds only"
tn "feat no red rides"          "$FSK" "every red result rides"
tf "feat cites first pass"      "$FSK" "(\`lib/verify-secure-loop.md\` § FIRST PASS), their verdicts read"
tf "feat lines route reloops"   "$FSK" "together there; the per-gate lines below route re-loops, which run the"
tf "feat reloop ordered"        "$FSK" "gates in order, GATE 0 → GATE 1 → GATE 2."
tf "feat conforme first pass"   "$FSK" "CONFORME on the first pass → no loop, GATE 2 ran with it. ECARTS → the"
tn "feat no straight to gate 2" "$FSK" "first pass → straight to GATE 2"
tf "bug first pass together"    "$BSK" "GATE 2 go out together in one message; the human-routed verdicts go"
tf "bug one fix dev-fixable"    "$BSK" "ONE fix dispatch carries the dev-fixable reds only"
tn "bug no red rides"           "$BSK" "every red result rides"
tf "bug cites first pass"       "$BSK" "(\`lib/verify-secure-loop.md\` § FIRST PASS), their verdicts read"
tf "bug lines route reloops"    "$BSK" "together there; the per-gate lines below route re-loops, which run"
tf "bug reloop ordered"         "$BSK" "the gates in order, GATE 0 → GATE 1 → GATE 2."
tf "bug conforme first pass"    "$BSK" "CONFORME on the first pass → no loop, GATE 2"
tn "bug no straight to gate 2"  "$BSK" "first pass → straight to"
for f in "$GSK" "$ASK"; do
  n=$(basename "$(dirname "$f")")
  tf "$n gates go out together" "$f" "GATE 2 (a fresh security-auditor) go out together in"
  tf "$n cites first pass"      "$f" "one message on the first pass (\`lib/verify-secure-loop.md\` § FIRST PASS),"
  tf "$n verdicts together"     "$f" "their verdicts read together there, in order on a re-loop. Loop caps and"
  tf "$n loop caps include"     "$f" "escalation are the include's; loop decisions stay in this main loop."
done
tf "ship plan names suite"      "$SFK" "Each task also names its suite: the command that runs only that task's tests"
tf "init plan names suite"      "$ISK" "Each task also names its suite: the command that runs only that task's tests"
tf "ship brief names suites"     "$SFK" "Every implementer and fix-round brief names the suites to run and says"
tn "ship no own-suite brief"     "$SFK" "run only the suite your task"
tf "init brief names suites"     "$ISK" "Every implementer and fix-round brief names the suites to run and says"
tn "init no own-suite brief"     "$ISK" "run only the suite your task"
tf "ship full suite at gate"    "$SFK" "\"run only these suites, never the full suite\" (the two exceptions below name the full suite instead); the full suite runs at STEP 5, in GATE 0 (the contract's suite criterion)."
tf "ship two exceptions name full" "$SFK" "(the two exceptions below name the full suite instead)"
tf "init full suite at gate"    "$ISK" "\"run only these suites, never the full suite\" (the two exceptions below name the full suite instead); the full suite runs at STEP 9, in GATE 0 (the contract's suite criterion)."
tf "init two exceptions name full" "$ISK" "(the two exceptions below name the full suite instead)"
tf "ship no-suite task full"    "$SFK" "A task that names no suite, and a fix round for a red suite criterion, run"
tf "init no-suite task full"    "$ISK" "A task that names no suite, and a fix round for a red suite criterion, run"
tf "ship branch fix suites"     "$SFK" "the full suite; any other fix round that covers the whole branch (SDD final"
tf "init branch fix suites"     "$ISK" "the full suite; any other fix round that covers the whole branch (SDD final"
tf "ship branch fix red items"  "$SFK" "review fixes, STEP 5 gate fixes) runs the suites of the tasks its red items"
tf "init branch fix red items"  "$ISK" "review fixes, STEP 9 gate fixes) runs the suites of the tasks its red items"
tf "ship overrides SDD prompt"  "$SFK" "This overrides the SDD implementer prompt's \"run the full suite once before"
tf "init overrides SDD prompt"  "$ISK" "This overrides the SDD implementer prompt's \"run the full suite once before"
tf "ship gate0 first pass"      "$SFK" "MET (an all-manual contract too) → first pass: see First pass below; a"
tf "init gate0 first pass"      "$ISK" "MET (an all-manual contract too) → first pass: see First pass below; a"
tf "ship gate1 reloop arrows"   "$SFK" "(all criteria, including the \`[gated]\` design ones). On a re-loop:"
tf "init gate1 reloop arrows"   "$ISK" "features + \`[gated]\` design criteria). On a re-loop: CONFORME → GATE 2."
tf "ship gate2 reloop arrows"   "$SFK" "scans the branch. On a re-loop: PASS → STEP 6. BLOCK → fix, re-verify the"
tf "init gate2 reloop arrows"   "$ISK" "On a re-loop: PASS → STEP 10. BLOCK → fix, re-verify request THEN"
tf "ship gate1 fresh verifier"  "$SFK" "- GATE 1 — a FRESH verifier judges the branch against the ENRICHED contract"
tf "init gate1 fresh verifier"  "$ISK" "- GATE 1 — a FRESH verifier judges the MVP against the enriched contract (V1"
tf "ship gate2 fresh auditor"   "$SFK" "- GATE 2 — a FRESH security-auditor (\`MODE: gate\`, \`SCOPE: develop..HEAD\`)"
tf "init gate2 fresh auditor"   "$ISK" "- GATE 2 — a FRESH security-auditor (\`MODE: gate\`, \`SCOPE: develop..HEAD\`)."
tf "ship first pass message"    "$SFK" "First pass (\`lib/verify-secure-loop.md\` § FIRST PASS): once GATE 0 is MET,"
tf "init first pass message"    "$ISK" "First pass (\`lib/verify-secure-loop.md\` § FIRST PASS): once GATE 0 is MET,"
tf "ship first pass one message" "$SFK" "GATE 1, GATE 2 and the STEP 6 opus code review go out in ONE message on the"
tf "init first pass one message" "$ISK" "GATE 1, GATE 2 and the STEP 10 opus code review go out in ONE message on the"
tf "ship review brief prepared" "$SFK" "same branch diff. The review brief is prepared before that message:"
tf "init review brief prepared" "$ISK" "same diff. The review brief is prepared before that message:"
tf "ship review brief items"    "$SFK" "\`requesting-code-review\` invoked, the SHAs, \`model: \"opus\"\`, \`effort=\"xhigh\"\`,"
tf "init review brief items"    "$ISK" "\`requesting-code-review\` invoked, the SHAs, \`model: \"opus\"\`, \`effort=\"xhigh\"\`,"
tf "ship all green triaged"     "$SFK" "and the advisor sentence. All green (the review's findings triaged per STEP 6:"
tf "init all green triaged"     "$ISK" "and the advisor sentence. All green (the review's findings triaged per STEP 10:"
tf "ship triage list"           "$SFK" "one attempt at a failing command, MINOR drop lines, a security finding to the"
tf "init triage list"           "$ISK" "one attempt at a failing command, MINOR drop lines, a security finding to the"
tf "ship all green to capitalize" "$SFK" "user) → STEP 7. Any red → the human-routed verdicts first, then ONE fix"
tf "init all green to capitalize" "$ISK" "user) → STEP 10b. Any red → the human-routed verdicts first, then ONE fix"
tf "ship fix dev-fixable only"  "$SFK" "dispatch with the dev-fixable reds only (§ FIRST PASS); the re-loop then runs"
tf "init fix dev-fixable only"  "$ISK" "dispatch with the dev-fixable reds only (§ FIRST PASS); the re-loop then runs"
tf "ship review step pointer"   "$SFK" "First pass: dispatched with the gates (STEP 5 First pass). After a fix it"
tf "init review step pointer"   "$ISK" "First pass: dispatched with the gates (STEP 9 First pass). After a fix it"
tf "ship review reruns if red"  "$SFK" "re-runs only when it was red on the first pass, otherwise STEP 7 follows."
tf "init review reruns if red"  "$ISK" "re-runs only when it was red on the first pass, otherwise STEP 10b follows."
tf "ship review runs no suite"  "$SFK" "Its brief says not to run the project suite: GATE 0 ran it."
tf "init review runs no suite"  "$ISK" "Its brief says not to run the project suite: GATE 0 ran it."
tn "ship failure row old"       "$SFK" "Loop back to STEP 4 for those items only."
tf "ship failure row new"       "$SFK" "Loop back to STEP 4 for those items only: STEP 5 First pass routes them"

echo ""
echo "loops-light structure locks: $PASS pass, $FAIL fail"
[ "$FAIL" -eq 0 ]
