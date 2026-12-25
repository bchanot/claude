#!/usr/bin/env bash
# ============================================================
# Structure locks — contract/verifier pair (verify-loops lot 2)
# Deterministic greps on load-bearing doctrine clauses: an edit
# that silently drops one (blind verifier, PROOF mandatory,
# immutable REQUEST, micro-gate scope enrichment…) reds here.
# ============================================================
set -u

REPO="$(cd "$(dirname "$0")/../.." && pwd)"
LIB="$REPO/lib/contract-interview.md"
AGT="$REPO/agents/verifier.md"
PASS=0; FAIL=0

# Fixed-string lock (UTF-8 punctuation safe)
tf() { # tf <label> <file> <fixed-string>
  if grep -qF -- "$3" "$2" 2>/dev/null; then
    echo "  PASS $1"; PASS=$((PASS+1))
  else
    echo "  FAIL $1 — missing: $3"; FAIL=$((FAIL+1))
  fi
}

# Regex lock
tr_() { # tr_ <label> <file> <ERE>
  if grep -qE -- "$3" "$2" 2>/dev/null; then
    echo "  PASS $1"; PASS=$((PASS+1))
  else
    echo "  FAIL $1 — no match: $3"; FAIL=$((FAIL+1))
  fi
}

# Negative lock — pattern must NOT match
tn() { # tn <label> <file> <ERE>
  if grep -qE -- "$3" "$2" 2>/dev/null; then
    echo "  FAIL $1 — forbidden match: $3"; FAIL=$((FAIL+1))
  else
    echo "  PASS $1"; PASS=$((PASS+1))
  fi
}

echo "── contract-interview.md locks ──"
if [ -f "$LIB" ]; then
  echo "  PASS lib exists"; PASS=$((PASS+1))
else
  echo "  FAIL lib missing: $LIB"; FAIL=$((FAIL+1))
fi
tf  "verbatim request immutable"      "$LIB" "REQUEST (verbatim — IMMUTABLE)"
tf  "contracts dir committed path"    "$LIB" ".claude/tasks/contracts/"
tf  "unique per-run slug"             "$LIB" "<YYYY-MM-DD>-<slug>-<HHMM>"
tf  "silent when nothing open"        "$LIB" "goes through silently"
tf  "no question cap"                 "$LIB" "No question cap"
tf  "pass B classes"                  "$LIB" "PUBLIC NAME"
tf  "class 4 excluded"                "$LIB" "NEVER ask class 4"
tf  "over-5 guard"                    "$LIB" "More than 5 open choices"
tf  "delegated answer"                "$LIB" "delegated —"
tf  "mid-run channel"                 "$LIB" "## MID-RUN CLARIFICATION"
tf  "class tag"                       "$LIB" "CLASS:"
tf  "how to ask"                      "$LIB" "## HOW TO ASK"
tf  "aborted status"                  "$LIB" "status: aborted"
tf  "never left dirty"                "$LIB" "NEVER left dirty"
tf  "scope enrichment micro-gate"     "$LIB" "micro-gate"
tf  "gated marker"                    "$LIB" "[gated <YYYY-MM-DD>]"
tf  "main-loop only"                  "$LIB" "ORCHESTRATOR MAIN LOOP"
tf  "re-scope supersedes"             "$LIB" "supersedes:"
tf  "changed criterion leaves a trace" "$LIB" "CHANGED: criterion <n>, <YYYY-MM-DD> / was:"
tf  "changed criterion says who"      "$LIB" "accepted by: <user <YYYY-MM-DD> | nobody"
tf  "changed criterion shown first"   "$LIB" "before the contract is called met: accepted"
tf  "repaired oracle leaves none"     "$LIB" "first dispatch under an unchanged sentence leaves no entry"
tf  "removed criterion counts"        "$LIB" "removed counts as changed"
tf  "changed criterion refused"       "$LIB" "refused → the old text comes back"
tf  "hand-off = path not content"     "$LIB" "contract PATH, not a restatement"

echo "── verifier.md locks ──"
if [ -f "$AGT" ]; then
  echo "  PASS agent exists"; PASS=$((PASS+1))
else
  echo "  FAIL agent missing: $AGT"; FAIL=$((FAIL+1))
fi
tr_ "frontmatter name"                "$AGT" "^name: verifier$"
tr_ "tools read-only set"             "$AGT" "^tools: Read, Grep, Glob, Bash$"
tn  "no write-capable tools"          "$AGT" "^tools:.*(Edit|Write|NotebookEdit)"
tf  "verdict grammar"                 "$AGT" "VERIFY — VERDICT: CONFORME | ECARTS(n) | ABANDONED(n) | ERROR(<reason>)"
tf  "blind — no iteration history"    "$AGT" "NEVER receive iteration history"
tf  "blind — complete every time"     "$AGT" "every verification is complete and blind"
tf  "changed criterion read"          "$AGT" "Criteria that moved: read the \`CHANGED:\` entries"
tf  "changed criterion compared"      "$AGT" "when Git holds an earlier version of the contract"
tf  "changed criterion in scope"      "$AGT" "the criteria an accepted \`CHANGED:\` entry covers"
tf  "gone criterion counts"           "$AGT" "whose meaning differs, or that is gone, and that no"
tf  "changed criterion not conforme"  "$AGT" "\`criterion changed, not accepted by the user\`, with the old text quoted"
tf  "changed criterion reported"      "$AGT" "CHANGED CRITERIA: none | <n>"
tf  "unverifiable is not met"         "$AGT" "\`UNVERIFIABLE\` ≠ \`MET\`"
tf  "proof mandatory"                 "$AGT" "\`PROOF\` is MANDATORY"
tf  "contract read from disk"         "$AGT" "READ it from disk"
tf  "checked count equality"          "$AGT" "checked count in"
tf  "report-only"                     "$AGT" "Report-only. Never edit"
tf  "bash observation only"           "$AGT" "OBSERVATION ONLY"
tf  "loop bound"                      "$AGT" "Max 3 iterations"
tf  "structural retry then escalate"  "$AGT" "2nd structural failure"
tf  "mute never a pass"               "$AGT" "A mute verifier is NEVER a PASS"
tf  "conforme re-loop straight to security gate" "$AGT" "proceed straight to the security gate"
tf  "first pass gate sent with it"    "$AGT" "no forced loop: the security gate was"
tf  "first pass verdicts together"    "$AGT" "First pass (\`lib/verify-secure-loop.md\` § FIRST PASS): verdicts are read"
tf  "first pass routes re-loops only" "$AGT" "(\`CONFORME\`, \`ECARTS\`) route re-loops only;"
tf  "first pass human first"          "$AGT" "\`ABANDONED\` and \`UNVERIFIABLE\`-only go to the human before any fix"
tf  "first pass out-of-scope rides"   "$AGT" "file's removal rides that dispatch,"
tf  "first pass justif micro-gate"    "$AGT" "a dev justification goes to the human micro-gate."
fp_line=$(grep -nF -- "First pass (\`lib/verify-secure-loop.md\` § FIRST PASS): verdicts are read" "$AGT" | head -1 | cut -d: -f1)
cf_line=$(grep -nF -- "\`CONFORME\` on first pass → no forced loop" "$AGT" | head -1 | cut -d: -f1)
if [ -n "$fp_line" ] && [ -n "$cf_line" ] && [ "$fp_line" -lt "$cf_line" ]; then
  echo "  PASS first pass bullet before CONFORME"; PASS=$((PASS+1))
else
  echo "  FAIL first pass bullet before CONFORME — order reverted"; FAIL=$((FAIL+1))
fi
tf  "first pass dev-fixable only"     "$AGT" "dispatch, which carries the dev-fixable reds only; an out-of-scope"
tf  "reverify order request first"    "$AGT" "re-verify the request FIRST"

echo ""
echo "contract-verifier structure locks: $PASS pass, $FAIL fail"
[ "$FAIL" -eq 0 ]
