# CONTRACT — extract-guard-msg
- date: 2026-12-22 | flow: bugfix (run 3, scope reduced by user to the message) | branch: bugfix/extract-guard-msg
- run-base: 9de69e5c5509346634f103ed505d5cc8c1de664e
- status: active

## REQUEST (verbatim — IMMUTABLE)
Run 3 of the 2026-12-21 queue, user choice "Lire les chemins temp": hooks/extract-guard.sh refuses legitimate extractions into a temp dir when the target is not a literal path written in the command. Reduced on 2026-12-22 by the user, after the three variable-resolution designs were each judged FATAL by review (copies into /usr got through): "Arrêter, message seul (Recommandé)".

## CLARIFICATIONS
Q: what changes [gated] / A: only the kind-2 refusal message (hooks/extract-guard.sh why(), l.392). It must say plainly that a variable is never resolved, even one set earlier in the same command, and keep the existing remedy (write the literal path: run mktemp -d alone and extract into the path it prints), the rule reference, and the `! <command>` line.
Q: what stays [gated] / A: every allow/deny verdict is unchanged; the CLAUDE.md doctrine is unchanged (no `${d:?}` line); the kind-1 message is unchanged.
Q: plan trail / A: .claude/tasks/plans/2026-12-21-extract-guard-vars-2336.md (revisions 1-3, not built) goes into one TODO line.
Q: wording precision (2026-12-22, user "Préciser puis commit") [gated] / A: kind-2 text becomes "cannot be checked: only a literal path (or a leading $HOME) is read, never a variable, even one set earlier in the same command; write the literal path: run mktemp -d alone and extract into the path it prints (CLAUDE.md § Destructive tools & data loss); a real install is the user's: ! <command>"

## ACCEPTANCE CRITERIA
1. The kind-2 message names "never a variable" and still names the rule and the mktemp remedy; the kind-1 message is unchanged.
   CHECK: f=hooks/extract-guard.sh; [ "$(grep -c 'never a variable' $f)" -eq 1 ] && grep -q 'run mktemp -d alone and extract into the path it prints' $f && grep -q 'writes into system directory " dest " (CLAUDE.md' $f && echo C1-OK
   EXPECT: C1-OK
   EVIDENCE: MET exit=0 marker-found :: C1-OK
2. Regression test: the suite checks that a variable-destination refusal carries the new wording.
   CHECK: [ "$(grep -c 'never a variable' lib/tests/extract-guard.test.sh)" -ge 1 ] && echo C2-OK
   EXPECT: C2-OK
   EVIDENCE: MET exit=0 marker-found :: C2-OK
3. Suite green: `make test suite=lib/tests/extract-guard.test.sh` exits 0 with FAIL=0.
   CHECK: out=$(make test suite=lib/tests/extract-guard.test.sh 2>&1); rc=$?; [ $rc -eq 0 ] && printf '%s\n' "$out" | grep -q 'FAIL=0' && echo C3-OK
   EXPECT: C3-OK
   EVIDENCE: MET exit=0 marker-found :: C3-OK
4. Full suite green.
   CHECK: out=$(PATH="$HOME/.bun/bin:$PATH" make test 2>&1); rc=$?; [ $rc -eq 0 ] && printf '%s\n' "$out" | tail -1 | grep -qx 'all suites green' && echo C4-OK
   EXPECT: C4-OK
   EVIDENCE: MET exit=0 marker-found :: C4-OK

## FILE SCOPE
hooks/extract-guard.sh
lib/tests/extract-guard.test.sh
