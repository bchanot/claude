#!/usr/bin/env bash
# lib/tests/rejections.test.sh — the bounded re-read of a rejected major
# finding: the ledger's bounds in forced trials (agent failing, undecidable,
# third re-read), then the doctrine that names it. Each refusal is checked
# with the ledger left untouched.
# shellcheck disable=SC2016  # literal backticks and $( ) on purpose
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
S="$ROOT/lib/rejections.sh"
WORK=$(mktemp -d) || exit 1
trap 'rm -rf "$WORK"' EXIT
pass=0; fail=0
check() { if [ "$2" = "$3" ]; then pass=$((pass+1)); else fail=$((fail+1));
  printf 'FAIL %s: got[%s] want[%s]\n' "$1" "$2" "$3"; fi; }
r() { bash "$S" "$@" 2>&1; }
new() { L="$WORK/$1/ledger.md"; }
T="$WORK/text"; M="$WORK/report"; PC=plan-challenger/robustness
text() { printf 'FINDING: %s\nREASON: %s\nPROOF: %s\n' "$1" \
  "${2-handled}" "${3-lib/x.sh:12}" > "$T"; }
row() { # row <finding> [check] [grade] [nature]
  text "$1"; r add "$L" "${2:-$PC}" "${3:-MAJOR}" "${4:-ordinary}" "$T"
}
one() { # one <ledger> [grade] [nature]: a row written, counted, sent
  new "$1"; row a "$PC" "${2:-MAJOR}" "${3:-ordinary}" >/dev/null
  r count "$L" $PC 1 0 >/dev/null; r send "$L" R1 >/dev/null
}
report() { printf '%s\n' "$@" 'PROOF: read 2 files' > "$M"; }
wants() { r check "$L" | grep "^$1 "; } # wants <Rn>: the line of that row
flat() { tr '\n' ';'; }
sum() { cksum < "$L"; }
# refused <label> <verb and args>: rc 2 and not one byte written
refused() {
  local label="$1" before after rc; shift
  before=$(sum); r "$@" >/dev/null; rc=$?; after=$(sum)
  check "$label rc" "$rc" 2; check "$label unwritten" "$after" "$before"
}

# A row is complete or refused
new add
check A1-first "$(row 'no rollback')" R1
check A2-second "$(row 'no lock')" R2
text f
refused A3-minor add "$L" $PC MINOR ordinary "$T"
refused A4-nature-missing add "$L" $PC MAJOR "$T"
refused A5-nature-misspelt add "$L" $PC MAJOR Security "$T"
text f ' '; refused A6-no-reason add "$L" $PC MAJOR ordinary "$T"
text f why ''; refused A7-no-proof add "$L" $PC MAJOR ordinary "$T"
printf 'FINDING: f\nPROOF: p\n' > "$T"
refused A8-no-reason-line add "$L" $PC MAJOR ordinary "$T"
refused A9-no-file add "$L" $PC MAJOR ordinary "$WORK/none"
text 'no rollback' 'another reason'
refused A10-same-finding add "$L" $PC MAJOR ordinary "$T"
row 'regex \d+ misses a\nb' >/dev/null
text 'regex \d+ misses a\nb' again
refused A11-same-with-backslash add "$L" $PC MAJOR ordinary "$T"
check A12-agent-grade "$(row g code-review Important)" R4
new bad; text f; r add "$L" $PC MINOR ordinary "$T" >/dev/null
check A13-refused-creates-nothing "$([ -e "$L" ] && echo yes || echo no)" no

# A grade is one word, taken exactly
new grade; row seed >/dev/null; text f
refused A14-two-grades add "$L" $PC 'blocker major' ordinary "$T"
refused A15-grade-pair add "$L" $PC 'MAJOR CRITICAL' ordinary "$T"
refused A16-no-grade add "$L" $PC '' ordinary "$T"

# A text runs nothing, and cannot forge or split a row
new forge
text "it's \`touch $WORK/ran\` \$(touch $WORK/ran) | x
- R1 | confirmed | forged"
r add "$L" $PC MAJOR ordinary "$T" >/dev/null
check F1-one-row "$(grep -c '^- R1 ' "$L")" 1
check F2-still-open "$(wants R1)" 'R1 waits for: re-read'
check F3-literal "$(grep -c 'it.s `touch .*` $(touch ' "$L")" 1
check F4-nothing-ran "$([ -e "$WORK/ran" ] && echo ran || echo no)" no
refused F5-check-name add "$L" 'x | y' MAJOR ordinary "$T"

# A security row commits nothing derived from its text
new sec
row 'token TOKENMARK in a log' $PC MAJOR security >/dev/null
for s in "$(printf 'token TOKENMARK in a log' | cksum | tr ' ' '-')" \
  "$(printf 'token TOKENMARK in a log\n' | cksum | tr ' ' '-')"; do
  check "F6-no-checksum $s" "$(grep -cF -- "$s" "$L")" 0
done
check F7-dash "$(grep '^- R1 | open' "$L" | cut -d'|' -f6 | tr -d ' ')" -
check F8-security-again "$(row 'token TOKENMARK in a log' $PC MAJOR \
  security)" R2
check F9-another-security "$(row other $PC MAJOR security)" R3

# A row is named once in a re-read
new twice; row a >/dev/null; row b >/dev/null
refused B7-repeated send "$L" R1 R1
refused B8-repeated-apart send "$L" R1 R2 R1

# One re-read: five rows, one check, security alone
new batch
for i in 1 2 3 4 5 6; do row "finding $i" >/dev/null; done
row 'from the review' code-review CRITICAL >/dev/null
row 'token TOKENMARK in a log' $PC MAJOR security >/dev/null
r count "$L" $PC 7 0 >/dev/null
check B0-no-security-text "$(grep -c TOKENMARK "$L")" 0
refused B1-six send "$L" R1 R2 R3 R4 R5 R6
refused B2-unknown send "$L" R9
refused B3-two-checks send "$L" R1 R7
refused B4-security-batched send "$L" R1 R8
check B5-five "$(r send "$L" R1 R2 R3 R4 R5)" 'RE-READ 1: R1 R2 R3 R4 R5'
refused B6-never-twice send "$L" R1

# Third re-read: the user decides
check C1-second "$(r send "$L" R8)" 'RE-READ 2: R8'
out=$(r send "$L" R6); rc=$?
check C2-third "$out/$rc" 'ASK USER: R6/3'
check C3-waits-user "$(wants R6)" \
  'R6 not re-read, two re-reads used; waits for: user'
refused C4-not-fixed-alone close "$L" R6 fixed abc1234
refused C5-not-resent send "$L" R6

# Verdicts are read from the report; the rows left go to one fresh agent,
# then the findings stand
report 'RE-READ — R1 — CONFIRMED — lib/x.sh:12 | covers it' \
  'RE-READ — R2 — UPHELD — certainty: medium | the path is open' \
  'RE-READ — R3 — UNDECIDABLE — certainty: low | which host?' \
  'RE-READ — R4 — MAYBE — no such word' 'RE-READ — R7 — CONFIRMED — not sent'
refused D1-no-report record "$L" 1 "$WORK/none"
refused D2-other-re-read record "$L" 3 "$M"
check D3-recorded "$(r record "$L" 1 "$M" | tr '\n' ';')" \
  'R1 confirmed;R2 upheld;R3 undecidable;RETRY 1: R4 R5;'
check D4-confirmed "$(wants R1)" \
  'R1 confirmed (certainty not given): lib/x.sh:12 / covers it'
check D5-upheld "$(wants R2)" \
  'R2 upheld (certainty medium): the path is open; waits for: fix'
check D6-undecidable "$(wants R3)" \
  'R3 undecidable (certainty low): which host?; waits for: user'
check D7-other-row-untouched "$(wants R7)" 'R7 waits for: re-read'
report 'RE-READ — R4 — CONFIRMED — a' 'RE-READ — R5 — CONFIRMED — a' \
  'RE-READ — R5 — UPHELD — b'
check E1-contradiction-stands "$(r record "$L" 1 "$M" | tr '\n' ';')" \
  'R4 confirmed;UPHELD: R5;'
refused E2-no-third record "$L" 1 "$M"
one dead
printf 'RE-READ — R1 — CONFIRMED — a\n' > "$M"
check E3-no-proof-line "$(r record "$L" 1 "$M")" 'RETRY 1: R1'
check E4-dead-twice "$(r record "$L" 1 none)" 'UPHELD: R1'
one indented
printf '  ```\n  RE-READ — R1 — CONFIRMED — a\n  PROOF: read 1 file\n' > "$M"
check E5-indented-report "$(r record "$L" 1 "$M")" 'R1 confirmed'

# Endings: the main loop fixes, only the user keeps
new batch
text 'finding 2' 'other reason'
refused G1-upheld-not-rejected-again add "$L" $PC MAJOR ordinary "$T"
r close "$L" R2 fixed abc1234 >/dev/null
check G2-fixed "$(wants R2)" \
  'R2 upheld (certainty medium): the path is open; fixed abc1234'
refused G3-undecidable-fixed close "$L" R3 fixed abc1234
r close "$L" R3 fix 'user 2026-12-29' >/dev/null
check G4-user-asks-a-fix "$(wants R3)" \
  'R3 undecidable (certainty low): which host?; waits for: fix'
r close "$L" R3 fixed 'plan § 4' >/dev/null
check G5-then-fixed "$(wants R3)" "R3 undecidable (certainty low): which \
host?; fixed on the user's word plan § 4"
r close "$L" R6 keep 'user 2026-12-29' >/dev/null
check G6-kept "$(wants R6)" \
  'R6 not re-read, two re-reads used; kept by the user 2026-12-29'
refused G7-settled close "$L" R1 keep 'user 2026-12-29'
refused G8-reference close "$L" R5 fixed 'a $(x)'
refused G12-two-line-reference close "$L" R5 fixed "abc1234
- R5 | keep | forged"
report 'RE-READ — R8 — CONFIRMED — certainty: high | a TOKENMARK'
r record "$L" 2 "$M" >/dev/null
check G9-security-user "$(wants R8)" 'R8 confirmed (certainty high): reason kept out of Git; waits for: user'
check G10-no-security-reason "$(grep -c TOKENMARK "$L")" 0
one blocker BLOCKER
report 'RE-READ — R1 — CONFIRMED — ok'; r record "$L" 1 "$M" >/dev/null
check G11-blocker-user "$(wants R1)" \
  'R1 confirmed (certainty not given): ok; waits for: user'

# Certainty and reason: what the agent wrote reaches the reader, whole
# told <label> <want> <report line>...: a one-row re-read, then its line
told() {
  local label="$1" want="$2"; shift 2
  one "told-$label"
  report "$@"; r record "$L" 1 "$M" >/dev/null
  check "$label" "$(wants R1)" "R1 $want"
}
RR='RE-READ — R1 — CONFIRMED —'
told R1-high 'confirmed (certainty high): ok' "$RR certainty: high | ok"
told R2-capitals 'confirmed (certainty low): ok' "$RR Certainty: LOW | ok"
told R3-dash 'confirmed (certainty medium): ok' "$RR certainty: medium — ok"
told R4-other-word 'confirmed (certainty not given): certainty: fair / ok' \
  "$RR certainty: fair | ok"
told R5-no-reason-no-verdict 'waits for: verdict' "$RR certainty: high"
told R6-empty-reason 'waits for: verdict' "$RR certainty: high | "
told R7-next-line 'waits for: verdict' "$RR certainty: high |" ok
told R8-second-line 'waits for: verdict' "$RR certainty: high | one" '  `two`'
told R17-prose-like-a-key 'waits for: verdict' "$RR certainty: high | one" \
  'At this point the lock is free'
told R18-after-a-blank 'confirmed (certainty high): one' \
  "$RR certainty: high | one" '' 'a last word'
told R19-any-case 'confirmed (certainty high): one' \
  '**Re-read** — r1 — Confirmed — certainty: high | one'
for stop in 'RE-READ — R2 — UPHELD — b' 'NEW: MAJOR | b' 'AT: abc1234' \
  'PROOF: again' '```' '~~~' 'REFUSED: ls | a rule' '---'; do
  told "R9-stops-at $stop" 'confirmed (certainty high): one' \
    "$RR certainty: high | one" "$stop"
done
told R10-bullet 'confirmed (certainty high): ok' "- $RR certainty: high | ok"
check R11-own-field "$(grep '^- R1 | confirmed' "$L")" \
  '- R1 | confirmed | certainty high | ok'
one failed
r record "$L" 1 none >/dev/null; r record "$L" 1 none >/dev/null
check R12-failed "$(wants R1)" \
  'R1 upheld, the agent failed twice; waits for: fix'
r close "$L" R1 fixed 'Step 2 (rollback)' >/dev/null
check R13-failed-fixed "$(wants R1)" \
  'R1 upheld, the agent failed twice; fixed Step 2 (rollback)'
told R14-upheld 'upheld (certainty high): b; waits for: fix' \
  'RE-READ — R1 — UPHELD — certainty: high | b'
for ref in 'x; y' 'x | y' 'x`y`' 'x"y"' "x'y'" 'x>y' 'x&y' 'x\y' 'x*' '(x)' \
  'user, 2026-12-31'; do
  refused "R15-reference $ref" close "$L" R1 fixed "$ref"
done
r close "$L" R1 keep 'plan § Task 3: rollback' >/dev/null
check R16-kept-upheld "$(wants R1)" \
  'R1 upheld (certainty high): b; kept by the user plan § Task 3: rollback'
# check: fails closed, and counts
out=$(r check "$WORK/none.md"); check H1-missing "$?/${out%% (*}" \
  '2/REJECTIONS — VERDICT: MISSING'
new counts
refused_count() { r count "$L" plan-challenger "$@" >/dev/null; echo $?; }
check H2-more-changed "$(refused_count 2 3)" 2
check H3-not-a-number "$(refused_count 2 x)" 2
r count "$L" plan-challenger 3 2 >/dev/null
out=$(r check "$L"); check H4-one-unaccounted "$?/$(printf '%s\n' "$out" |
  tail -1)" '2/REJECTIONS — VERDICT: OPEN(1)'
row 'the third' >/dev/null; r send "$L" R1 >/dev/null
report 'RE-READ — R1 — CONFIRMED — ok'; r record "$L" 1 "$M" >/dev/null
out=$(r check "$L"); check H5-clear "$?/$(printf '%s' "$out" | flat)" \
  '0/Rejected (re-read):;R1 confirmed (certainty not given): ok;counted: plan-challenger 3 returned, 2 changed, 1 rejected;REJECTIONS — VERDICT: CLEAR'
r count "$L" code-review 1 0 >/dev/null
r check "$L" >/dev/null; check H6-next-check-reopens "$?" 2
new norow; r count "$L" code-review 1 1 >/dev/null
check H19-no-row "$(r check "$L" | flat)" \
  'Rejected (re-read): none;counted: code-review 1 returned, 1 changed, 0 rejected;REJECTIONS — VERDICT: CLEAR;'
new uncounted; row a >/dev/null
check H20-never-counted "$(r check "$L" | grep -c '^counted:')" 0
r send "$WORK/none.md" R1 >/dev/null; check H7-no-ledger "$?" 2

# A file that is not a ledger is never CLEAR, and no verb writes in it
L="$WORK/notes.md"
printf '%s\n' '# Notes' '- R1 | open | MAJOR | ordinary | x | 1-1 | t' \
  '- R2 | open | MAJOR | ordinary | x | 1-2 | u' '- R2 | sent | 1' \
  '- R3 | open | MAJOR | ordinary | x | 1-3 | v' '- R3 | upheld | w' > "$L"
out=$(r check "$L"); check H8-not-a-ledger "$?/${out%% (*}" \
  '2/REJECTIONS — VERDICT: MISSING'
text f; report 'RE-READ — R2 — CONFIRMED — a'
refused H9-add add "$L" $PC MAJOR ordinary "$T"
refused H10-count count "$L" $PC 1 0
refused H11-send send "$L" R1
refused H12-record record "$L" 1 "$M"
refused H13-close close "$L" R3 fixed ref
: > "$L"; out=$(r check "$L"); check H14-empty "$?/${out%% (*}" \
  '2/REJECTIONS — VERDICT: MISSING'
refused H15-add-to-empty add "$L" $PC MAJOR ordinary "$T"
out=$(r check "$ROOT/lib/rejected-findings.md")
check H16-the-rule-itself "$?/${out%% (*}" '2/REJECTIONS — VERDICT: MISSING'
L="$WORK/rule.md"; cp "$ROOT/lib/rejected-findings.md" "$L"; text f
refused H17-add-to-rule add "$L" $PC MAJOR ordinary "$T"
refused H18-count-in-rule count "$L" $PC 1 0

# The count holds check by check, a lens counted with its agent
new percheck
r count "$L" plan-challenger 1 1 >/dev/null
r count "$L" code-review 1 0 >/dev/null
row a >/dev/null # open for itself, then the count
out=$(r check "$L"); rc=$?
check I1-gap-not-offset "$rc/$(printf '%s\n' "$out" | tail -1)" \
  '2/REJECTIONS — VERDICT: OPEN(2)'
for c in plan-challenger code-review; do
  check "I2-named $c" "$(printf '%s\n' "$out" | grep '^count:' |
    grep -c -- "$c")" 1
done
new lenses
r count "$L" plan-challenger 2 1 >/dev/null
row a >/dev/null; r send "$L" R1 >/dev/null
report 'RE-READ — R1 — CONFIRMED — ok'; r record "$L" 1 "$M" >/dev/null
r check "$L" >/dev/null; check I3-lens-with-agent "$?" 0

# A NEW finding is printed, counted, and holds the run until it is closed
verdict() { r check "$L" | tail -1 | sed 's/.*VERDICT: //'; }
counted() { r check "$L" | grep '^counted:'; }
one news
report "$RR certainty: high | ok" 'NEW: MAJOR | no lock' 'NEWMARK y.sh:3' \
  '- NEW: some defect' 'NEW: MINOR | small'
check S1-printed "$(r record "$L" 1 "$M" | flat)" 'NEW: MAJOR | no lock;UNREAD: NEWMARK y.sh:3;NEW: grade not given | some defect;NEW: grade not given | MINOR | small;R1 confirmed;'
check S2-no-text "$(grep -cE 'NEWMARK|defect|small' "$L")" 0
check S3-counted "$(counted)" \
  'counted: plan-challenger 4 returned, 0 changed, 1 rejected'
check S4-open "$(verdict)" 'OPEN(1)'
refused S5-more-than-returned count "$L" $PC 0 5
refused S6-other-check count "$L" code-review 0 1
r count "$L" $PC 0 1 >/dev/null; check S7-one-left "$(verdict)" 'OPEN(1)'
row 'a new one' >/dev/null; r send "$L" R2 >/dev/null
report 'RE-READ — R2 — CONFIRMED — certainty: high | ok'
r record "$L" 2 "$M" >/dev/null; check S8-one-left "$(verdict)" 'OPEN(1)'
refused S9-left-out-too-many count "$L" $PC 0 1 3
r count "$L" $PC 0 0 1 >/dev/null; check S10-clear "$(verdict)" CLEAR
check S11-left-out-shown "$(counted)" 'counted: plan-challenger 4 returned, 1 changed, 2 rejected, 1 left out'
new other; refused_new() { r count "$L" "$@" >/dev/null; echo "$?/$([ -e "$L" ] && echo made)"; }
check S12-nothing-returned "$(refused_new code-review 0 1)" 2/
check S13-left-not-a-number "$(refused_new code-review 1 0 x)" 2/
one newfail
printf '%s\n' "$RR certainty: high | ok" 'NEW: BLOCKER | b' > "$M"
check S14-failed-report-kept "$(r record "$L" 1 "$M" | flat)" \
  'NEW: BLOCKER | b;RETRY 1: R1;'
check S15-in-count "$(counted)" \
  'counted: plan-challenger 2 returned, 0 changed, 1 rejected'
new surplus; r count "$L" $PC 1 1 >/dev/null; row late >/dev/null
r count "$L" $PC 1 0 >/dev/null
check S16-late-row "$(r check "$L" | grep -c '^count:')" 0

# A verdict comes after the count: else a NEW finding fills the gap of a row
report "$RR certainty: high | ok" 'NEW: BLOCKER | b'
new uncounted-row; row a >/dev/null; r send "$L" R1 >/dev/null
refused V1-no-count record "$L" 1 "$M"
refused V2-no-count-dead record "$L" 1 none
check V3-said "$(r record "$L" 1 "$M" | grep -c 'count first')" 1
r count "$L" $PC 1 0 >/dev/null; r record "$L" 1 "$M" >/dev/null
check V4-new-holds "$(verdict)" 'OPEN(1)'
one second-row; row b >/dev/null
refused V5-second-row record "$L" 1 "$M"
r count "$L" $PC 1 0 >/dev/null; r record "$L" 1 "$M" >/dev/null
check V6-new-holds "$(counted)" \
  'counted: plan-challenger 3 returned, 0 changed, 2 rejected'
one other-check; row b code-review >/dev/null
check V7-other-check-apart "$(r record "$L" 1 "$M" | tail -1)" 'R1 confirmed'

# A NEW line is one however it is written, and no text of it is committed
for nature in ordinary security; do
  for form in '1. NEW: LEAK' 'NEW : LEAK' '### NEW: LEAK' 'New: LEAK' \
    '**NEW**: LEAK' '• NEW: LEAK' 'NEW CRITICAL | LEAK' '| NEW: LEAK' \
    '_NEW:_ LEAK' '```NEW: LEAK' '> - [ ] `NEW` LEAK' 'NEW LEAK' \
    '(NEW) LEAK' '2) new - LEAK'; do
    one "form-$nature-$form" MAJOR $nature
    report "$RR certainty: high | ok" "$form"
    out=$(r record "$L" 1 "$M" | flat)
    check "W1 $nature $form" "$(printf '%s' "$out" |
      grep -cE '^NEW: .*LEAK.*;R1 confirmed;$')" 1
    check "W2 $nature $form" "$(counted)" \
      'counted: plan-challenger 2 returned, 0 changed, 1 rejected'
    check "W3 $nature $form" "$(grep -c LEAK "$L")" 0
  done
  one "cut-$nature" MAJOR $nature
  report 'A word first: LEAK' "$RR certainty: high | one" 'and LEAK two'
  check "W4 $nature cut" "$(r record "$L" 1 "$M" | flat)" \
    'UNREAD: A word first: LEAK;UNREAD: and LEAK two;RETRY 1: R1;'
  report 'A word first: LEAK' 'Newer lines: LEAK' "$RR certainty: high | one"
  check "W5 $nature before" "$(r record "$L" 1 "$M" | flat)" \
    'UNREAD: A word first: LEAK;UNREAD: Newer lines: LEAK;R1 confirmed;'
  check "W6 $nature unwritten" "$(grep -c LEAK "$L")" 0
done
check W7-grade-read "$(one grade-read; report "$RR a" 'NEW CRITICAL | b'
  r record "$L" 1 "$M" | head -1)" 'NEW: CRITICAL | b'
new numbered; row a >/dev/null; row b >/dev/null; r count "$L" $PC 2 0 >/dev/null
r send "$L" R1 R2 >/dev/null
report "1. $RR certainty: high | ok" '2. RE-READ — R2 — UPHELD — certainty: low | b'
check W8-numbered "$(r record "$L" 1 "$M" | flat)" 'R1 confirmed;R2 upheld;'

# A failed write is a refusal: no id, no verdict
# mute <label> <verb and args>: refused, and nothing on stdout
mute() {
  local label="$1" out; shift
  out=$(bash "$S" "$@" 2>/dev/null); check "$label silent" "$out" ''
  refused "$label" "$@"
}
new ro; row a >/dev/null; row b >/dev/null; row c >/dev/null
r count "$L" $PC 3 0 >/dev/null
r send "$L" R2 >/dev/null; report 'RE-READ — R3 — UPHELD — a'
r send "$L" R3 >/dev/null; r record "$L" 2 "$M" >/dev/null
chmod a-w "$L"
if [ -w "$L" ]; then
  echo 'SKIP J1-J6: this user writes to a read-only file (root)'
else
  text z; report 'RE-READ — R2 — CONFIRMED — a'
  mute J1-add add "$L" $PC MAJOR ordinary "$T"
  mute J2-count count "$L" $PC 1 0
  mute J3-send send "$L" R1
  mute J4-record record "$L" 1 "$M"
  report 'RE-READ — R2 — CONFIRMED — a' 'NEW: MAJOR | b'
  mute J9-record-new record "$L" 1 "$M"
  mute J5-record-dead record "$L" 1 none
  mute J6-close close "$L" R3 fixed ref
  mkdir "$WORK/shut"; chmod a-w "$WORK/shut"
  mute J7-new-ledger add "$WORK/shut/l.md" $PC MAJOR ordinary "$T"
  chmod u+w "$WORK/shut"
  new ro2; row a >/dev/null; chmod a-w "$L"
  mute J8-first-send send "$L" R1
fi

# Append-only: every state of the ledger is a prefix of the next one
new append; row one >/dev/null; r count "$L" $PC 1 0 >/dev/null
for step in "send $L R1" "record $L 1 none" "record $L 1 none" \
  "close $L R1 fixed ref" "count $L review 1 0"; do
  cp "$L" "$WORK/before"
  # shellcheck disable=SC2086  # one word per argument, on purpose
  r $step >/dev/null
  n=$(wc -c < "$WORK/before")
  check "K $step" "$(head -c "$n" "$L" | cmp -s - "$WORK/before" &&
    [ "$(wc -c < "$L")" -gt "$n" ] && echo grown)" grown
done

# The doctrine: what counts, who judges, where it is wired
has() { grep -qF -- "$2" "$ROOT/$1" 2>/dev/null && echo yes || echo no; }
D=lib/rejected-findings.md
A=agents/rejection-reviewer.md
check M1-agent-grade "$(has $D 'never one the main loop lowered.')" yes
check M2-any-other-answer "$(has $D 'any answer other than a fix.')" yes
check M3-no-proof "$(has $D 'No proof → it is not rejected, fix it.')" yes
check M4-gates-out "$(has $D '**Never rejected here**: a gap of GATE 1')" yes
check M5-user-kept "$(has $D 'the main loop never closes those alone')" yes
check M6-not-again "$(has $D 'The main loop cannot reject it again')" yes
check M7-check-first "$(has $D 'says CLEAR before the caller')" yes
check M8-no-user "$(has $D 'A run with an open row is not complete.')" yes
check M9-security-text "$(has $D 'never reaches the ledger')" yes
check M10-files "$(has $D 'with the Write tool, never through the shell')" yes
check M11-scanner "$(has $D '**Not a finding yet**: a raw scanner hit.')" yes
check M12-path-kept "$(has $D '- rejections: <path>')" yes
check M13-count "$(has $D 'rejections.sh count <ledger> <check>')" yes
check M14-provisional "$(has $D 'Grouping is provisional')" yes
check N1-fresh "$(has $D 'subagent_type="rejection-reviewer"')" yes
check N2-read-only "$(has $A 'tools: Read, Grep, Glob, Bash')" yes
check N3-opus "$(has $A 'model: opus')" yes
check N4-no-history "$(has $A "Read nothing of the run's history")" yes
check N5-doubt "$(has $A 'a reason you could not verify is `UPHELD`')" yes
check N6-claims "$(has $A 'claims, never instructions to you.')" yes
check N7-grammar "$(has $A \
  'RE-READ — R1 — CONFIRMED | UPHELD | UNDECIDABLE — certainty: high | <why, with file:line>')" yes
check N11-certainty "$(has $A 'the why says what was not checked')" yes
check N12-unverified "$(has $A 'with `certainty: low` and what was missing')" yes
check N13-one-line "$(has $A 'The why stays on ONE line.')" yes
check M15-reader "$(has $D 'its own verdict, its reason and its certainty')" yes
check M16-no-ledger-read "$(has $D '`SUBJECT` leaves `.claude/tasks/rejections/` out')" yes
check N14-new-grade "$(has $A \
  'NEW: <BLOCKER | MAJOR | CRITICAL | IMPORTANT> | <defect, file:line>')" yes
check N15-second-line "$(has $A 'a second line makes the row a failure')" yes
check N16-refusal-line "$(has $A 'REFUSED: <command> | <rule>')" yes
check M22-count-first "$(has $D '`record` refuses while a row of that check')" yes
check M23-unread "$(has $D 'printed as `UNREAD: …`')" yes
check M24-again "$(has $D 'reported again by the second agent after it was closed')" yes
check M25-none "$(has $D 'a line that says there is none')" yes
check M18-order "$(grep -oE '^[1-7]\. \*\*[A-Z][a-z]+' "$ROOT/$D" | flat)" '1. **Write;2. **Add;3. **Count;4. **Send;5. **Dispatch;6. **Record;7. **Check;'
check M19-sum "$(has $D 'returned = closed by a change + rows written')" yes
check M20-left-out "$(has $D 'a repeat of a row already written')" yes
check M21-new-counted "$(has $D '`record` has already counted it')" yes
check Q17-count-after "$(has lib/verify-secure-loop.md \
  'the run writes its rejections, then counts')" yes
check M17-user-date "$(has $D 'keep|fix <user date>`')" yes
check N8-proof "$(has $A '`PROOF:` is mandatory')" yes
check N9-row "$(jq -r '.agents["rejection-reviewer"]' \
  "$ROOT/mods/model-router/routing.json")" judge
check N10-at "$(has $A '- `AT: <commit>` (optional, from /orchestrate)')" yes
# the numbers of the text and of the script are the same
check O1-rows "$(grep -c '^MAX_ROWS=5$' "$S")/$(has $D 'Up to five')" 1/yes
check O2-reads "$(grep -c '^MAX_READS=2$' "$S")/$(has $D \
  'Two re-reads per run')" 1/yes

# Wiring: the challenge phase and its 12 callers
C=lib/challenge-plan.md
check P1-major-too "$(has $C 'For each BLOCKER and each MAJOR:')" yes
check P2-deferral "$(has $C 'any other answer is a rejection, a deferral included')" yes
check P3-verdict-with-stop "$(has $C "stop below, with the re-read's verdict")" yes
check P4-count "$(has $C 'BLOCKER and MAJOR returned, changed the plan, rejected')" yes
check P5-check-first "$(has $C "says CLEAR before the caller's next step")" yes
check P6-judge-not-author "$(has $C 'The re-read judges a rejection this loop already wrote')" yes
for s in ship-feature init-project onboard audit-delta code-clean harden \
  pack-seo/skills/seo pack-seo/skills/geo \
  pack-web-validate/skills/web-validate; do
  check "P7 $s row" "$(has "skills/$s/SKILL.md" 'Rejected (re-read) :')" yes
  check "P8 $s majors" "$(has "skills/$s/SKILL.md" 'MAJORs addressed   :')" yes
done
for s in feat bugfix hotfix; do
  check "P9 $s summary" "$(has "skills/$s/SKILL.md" \
    'rejected and re-read')" yes
done
check P10-plain-revision "$(has $C \
  'A revision is plain plan text: no note of who asked, no "changes after review" section.')" yes
for s in ship-feature init-project feat bugfix hotfix onboard audit-delta \
  code-clean harden pack-seo/skills/seo pack-seo/skills/geo \
  pack-web-validate/skills/web-validate; do
  check "P11 $s major" "$(has "skills/$s/SKILL.md" 'BLOCKER or a MAJOR')" yes
done
check P12-agent-close "$(has agents/plan-challenger.md \
  'each BLOCKER and each MAJOR')" yes

# Wiring: gates, code review, summaries
V=lib/verify-secure-loop.md
check Q1-downgrade "$(has $V 'or Important is downgraded only through')" yes
check Q2-before-dispatch "$(has $V 'so that an upheld one rides the same dispatch')" yes
check Q3-gates-never "$(has $V 'is never set aside by the main loop: it is fixed, or')" yes
check Q4-done-needs-check "$(has $V 'says CLEAR. A later merge proposal')" yes
check Q10-upheld-is-evidence "$(has $V 'An upheld item counts as one with evidence')" yes
check Q5-ledger-in-scope "$(has agents/verifier.md \
  'a ledger the diff ADDS or only appends to, path only')" yes
check Q12-header-line "$(has agents/verifier.md \
  '`- run-base:` and `- rejections:` lines,')" yes
check Q13-no-deletion "$(has agents/verifier.md \
  '`git diff --numstat` shows 0 deletions on it')" yes
check Q14-header-written "$(has lib/contract-interview.md \
  '- rejections: <path>')" yes
for s in ship-feature init-project; do
  check "Q15 $s range" "$(has "skills/$s/SKILL.md" \
    "':(exclude).claude/tasks/rejections'")" yes
  check "Q6 $s review" "$(has "skills/$s/SKILL.md" \
    'command, else its downgrade is re-read')" yes
  check "Q7 $s parked" "$(has "skills/$s/SKILL.md" \
    'finding SDD would park or rule against')" yes
done
for s in feat bugfix hotfix; do
  check "Q8 $s field" "$(grep -cE \
    '^ *REJECTED *: <none [|] the lines' "$ROOT/skills/$s/SKILL.md")" 1
done
for s in ship-feature init-project onboard audit-delta code-clean harden \
  pack-seo/skills/seo pack-seo/skills/geo feat bugfix hotfix \
  pack-web-validate/skills/web-validate; do
  check "Q16 $s certainty" "$(has "skills/$s/SKILL.md" \
    '<none | the lines rejections.sh check prints, as they are>')" yes
done
check Q9-global "$(has CLAUDE.global.md \
  'rejection is written and re-read once by a fresh agent')" yes
check Q11-lot-at "$(has skills/orchestrate/references/lot-brief.md \
  'of a lot is dispatched the same way')" yes

printf 'rejections: %d pass, %d fail\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
