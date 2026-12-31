#!/usr/bin/env bash
# lib/rejections.sh — trace and bounds of the re-read of a rejected major
# finding (lib/rejected-findings.md). One writer, the main loop. The ledger
# is append-only: the state of a row is its last line, no line is edited.
#
#   add    <ledger> <check> <grade> security|ordinary <text file>
#   count  <ledger> <check> <returned> <changed> [<left out>]     adds up
#   send   <ledger> <Rn>...          one re-read, 1 to 5 rows of one check
#   record <ledger> <n> <report file | none>        none = the agent died;
#            refused while a row is not counted; counts the NEW: findings,
#            prints them and each line it could not read (UNREAD:)
#   close <ledger> <Rn> fixed|keep|fix <reference>    keep, fix = the user
#   check  <ledger>
#
# A captured text comes from a file, never from an argument: an argument goes
# through the caller's shell. The text file has the lines FINDING:, REASON:
# and PROOF:. The ledger is committed, so a security row keeps no text.
# rc 0 = done or CLEAR · 2 = refused, MISSING or OPEN(n) · 3 = ask the user
set -uo pipefail

MAX_ROWS=5
MAX_READS=2
READS_USED='two re-reads used' # MAX_READS, in the words the user reads
TITLE='# Rejections ledger:' # first line of a ledger, and of no other file

refuse() { printf 'REFUSED: %s\n' "$1" >&2; exit 2; }

# One line, no field separator: a text can neither forge nor split a row.
clean() { tr '\n\r\t|' '   /' | sed 's/  */ /g; s/^ //; s/ $//'; }

part() { # part <file> <KEY>: the text under KEY:, up to the next key
  awk -v k="$2:" '
    /^(FINDING|REASON|PROOF):/ { on = (index($0, k) == 1)
      if (on) $0 = substr($0, length(k) + 1) }
    on' "$1" | clean
}

rows() { awk -F' [|] ' '$2 == "open" { print substr($1, 3) }' "$1"; }

field() { # field <ledger> <Rn> <n>: a field of the row's opening line
  awk -F' [|] ' -v r="- $2" -v n="$3" \
    '$1 == r && $2 == "open" { print $n }' "$1"
}

state() { # "" (no such row), open, sent, over, a verdict or an ending
  awk -F' [|] ' -v r="- $2" '$1 == r { s = $2 } END { print s }' "$1"
}

reads() { grep -cE '^- re-read [0-9]+ [|] sent' "$1"; }

put() { # put <ledger> <Rn> <event> [text]
  printf -- '- %s | %s%s\n' "$2" "$3" "${4:+ | $4}" >>"$1" ||
    refuse "cannot write $1"
}

waits() { # what the row still needs; empty once settled
  case "$(state "$1" "$2")" in
    open) echo re-read ;;
    sent) echo verdict ;;
    upheld | fix) echo fix ;;
    undecidable | over) echo user ;;
    confirmed) # a kept BLOCKER and a security finding stay the user's call
      case "$(field "$1" "$2" 3)/$(field "$1" "$2" 4)" in
        BLOCKER/* | */security) echo user ;;
      esac ;;
  esac
}

is_ledger() { # an existing file that opens with TITLE
  local first=''
  [ -f "$1" ] && IFS= read -r first <"$1"
  [[ "$first" == "$TITLE "* ]]
}

ledger() { # creates the ledger on its first line
  if [ -e "$1" ]; then
    is_ledger "$1" || refuse "not a ledger: $1"
    return
  fi
  mkdir -p "$(dirname "$1")" || refuse "cannot create $1"
  printf '%s %s\n\n' "$TITLE" "$(basename "$1" .md)" >"$1" ||
    refuse "cannot create $1"
}

name() { # a check or a reference: one short plain line, or refused
  local plain='^[A-Za-z0-9][A-Za-z0-9 ._/#§:()-]{0,59}$'
  [ "$1" = "$(printf '%s' "$1" | clean)" ] || refuse 'a name is one line'
  printf '%s' "$1" | grep -qE "$plain" ||
    refuse "not a plain name or reference: $1"
}

room() { # room <ledger> <check> [rows]: returned, less changed and left out
  [ -f "$1" ] || { echo 0; return; } # with "rows", less the rejected too
  awk -F' [|] ' -v c="${2%%/*}" -v less="${3:-}" '
    less != "" && $2 == "open" { k = $5; sub(/\/.*/, "", k); if (k == c) n-- }
    $1 ~ /^- check / && $2 == "returned" {
      k = substr($1, length("- check ") + 1); sub(/\/.*/, "", k)
      if (k == c) n += $3 - $5 - $7 }
    END { print n + 0 }' "$1"
}

tally() { # tally <ledger> <check> <returned> <changed> <left out>
  local out=''
  [ "$5" -eq 0 ] || out=" | left out | $5"
  put "$1" "check $2" returned "$3 | changed | $4$out"
}

cmd_count() { # over the whole run, no more closed than returned
  local n back changed out
  name "${2:-}"
  for n in "${3:-}" "${4:-}" "${5:-0}"; do
    [[ "$n" =~ ^[0-9]{1,3}$ ]] ||
      refuse 'count: check, returned, changed, then left out if any'
  done
  back=$((10#$3)); changed=$((10#$4)); out=$((10#${5:-0}))
  [ $((changed + out)) -le $(($(room "$1" "$2") + back)) ] ||
    refuse 'more changed or left out than returned'
  ledger "$1"
  tally "$1" "$2" "$back" "$changed" "$out"
}

complete() { # complete <text file>: one of each key, none empty
  local k
  [ -f "$1" ] || refuse "no text file: $1"
  for k in FINDING REASON PROOF; do
    [ "$(grep -c "^$k:" "$1")" = 1 ] || refuse "one $k: line, no more, no less"
    [ -n "$(part "$1" "$k")" ] || refuse "$k is empty"
  done
}

unseen() { # unseen <ledger> <checksum>: a finding is rejected once
  local id
  id=$(awk -F' [|] ' -v s="$2" \
    '$2 == "open" && $6 == s { print substr($1, 3); exit }' "$1")
  [ -z "$id" ] || refuse "already $id, $(state "$1" "$id")"
}

cmd_add() { # a security row keeps nothing derived from its text
  local f="$1" grade id sum=- text='text kept out of Git: security'
  [ $# -eq 5 ] || refuse 'add: check, grade, security|ordinary, text file'
  name "$2"
  grade=$(printf '%s' "$3" | tr '[:lower:]' '[:upper:]')
  case "$grade" in
    BLOCKER | MAJOR | CRITICAL | IMPORTANT) ;;
    *) refuse "not a major grade: $3" ;;
  esac
  case "$4" in security | ordinary) ;; *) refuse "security or ordinary?" ;; esac
  complete "$5"
  ledger "$f"
  if [ "$4" = ordinary ]; then
    sum=$(part "$5" FINDING | cksum | tr ' ' '-')
    unseen "$f" "$sum"
    text="$(part "$5" FINDING) | reason: $(part "$5" \
      REASON) | proof: $(part "$5" PROOF)"
  fi
  id=R$(($(rows "$f" | grep -c .) + 1))
  put "$f" "$id" open "$grade | $4 | $2 | $sum | $text"
  echo "$id"
}

send_guard() { # one check per re-read, a security finding alone, once each
  local f="$1" r check='' c
  shift
  [ -z "$(printf '%s\n' "$@" | sort | uniq -d)" ] || refuse 'a row named twice'
  for r in "$@"; do
    [ -n "$(state "$f" "$r")" ] || refuse "no row $r"
    [ "$(state "$f" "$r")" = open ] ||
      refuse "$r is $(state "$f" "$r"): one re-read per finding"
    if [ "$(field "$f" "$r" 4)" = security ] && [ $# -gt 1 ]; then
      refuse "$r is a security finding: re-read alone"
    fi
    c=$(field "$f" "$r" 5); c=${c%%/*}
    [ "${check:-$c}" = "$c" ] || refuse 'one re-read, one check'
    check=$c
  done
}

cmd_send() {
  local f="$1" r k
  shift
  [ $# -ge 1 ] && [ $# -le "$MAX_ROWS" ] ||
    refuse "a re-read takes 1 to $MAX_ROWS rows"
  send_guard "$f" "$@"
  k=$(($(reads "$f") + 1))
  if [ "$k" -gt "$MAX_READS" ]; then
    for r in "$@"; do put "$f" "$r" over "$READS_USED"; done
    echo "ASK USER: $*"
    exit 3
  fi
  put "$f" "re-read $k" sent "$*"
  for r in "$@"; do put "$f" "$r" sent "$k"; done
  echo "RE-READ $k: $*"
}

entries() { # the report line by line: RE-READ, NEW, PROOF, else UNREAD
  awk '
    function flush() { if (row != "") print row; row = "" }
    { sub(/[ \t\r]+$/, "") }
    /^[ \t>*_#|=-]*$/ || /^[ \t>]*(```|~~~)[A-Za-z0-9]*$/ { flush(); next }
    { line = $0 # less its list, heading, quote and emphasis marks
      sub(/^([^A-Za-z0-9]|[0-9]+[.)]|[A-Za-z][.)])+/, "", line)
      key = toupper(line) }
    key ~ /^RE-READ[*_`]* — R[0-9]+ — / { flush(); row = substr(line, 8)
      sub(/^[*_`]+/, "", row); row = "RE-READ" row; next }
    key ~ /^NEW([^A-Z0-9]|$)/ { flush(); print "NEW" substr(line, 4); next }
    key ~ /^(PROOF|AT|REFUSED)[*_` ]*:/ { flush()
      sub(/^[^:]*:[*_` \t]*/, "", line)
      if (key ~ /^PROOF/) print "PROOF: " line
      next }
    row != "" { split(row, word, " — ") # its reason may be cut here
      row = word[1] " — " word[2] " — CUT" }
    { flush(); print "UNREAD: " $0 }
    END { flush() }' "$1"
}

answer() { # answer <report> <Rn>: "verdict certainty why", none or one
  entries "$1" | awk -v r="RE-READ — $2 — " '
    /^PROOF: ./ { proof = 1 }
    index(toupper($0), r) == 1 { n++; $0 = substr($0, length(r) + 1)
      if (!match(toupper($0), /^(CONFIRMED|UPHELD|UNDECIDABLE) —/)) next
      out = tolower(substr($0, 1, index($0, " ") - 1))
      $0 = substr($0, RLENGTH + 1); sure = "none"
      if (match(tolower($0), /^ *certainty: *(high|medium|low) *([|]|—|$)/)) {
        split(tolower($0), word, /[^a-z]+/)
        sure = word[3]; $0 = substr($0, RLENGTH + 1) }
      out = out " " sure " " $0 }
    END { if (n == 1 && proof) print out }'
}

take() { # writes the verdict the report gives to one row, if any
  local verdict sure why
  [ "$3" != none ] || return 1
  read -r verdict sure why <<<"$(answer "$3" "$2" | clean)"
  [ -n "$why" ] || return 1 # a verdict without its reason is no verdict
  [ "$sure" != none ] || sure='not given'
  [ "$(field "$1" "$2" 4)" = ordinary ] || why='reason kept out of Git'
  put "$1" "$2" "$verdict" "certainty $sure | $why"
  echo "$2 $verdict"
}

news() { # news <ledger> <Rn> <report>: NEW counted; NEW, UNREAD printed
  local found check n
  [ "$3" != none ] || return 0
  found=$(entries "$3" | awk '/^UNREAD: /
    sub(/^NEW[*_`: \t|)-]*/, "") {
      known = toupper($0) ~ /^(BLOCKER|MAJOR|CRITICAL|IMPORTANT) *[|]/
      print "NEW: " (known ? "" : "grade not given | ") $0 }')
  [ -n "$found" ] || return 0
  n=$(grep -c '^NEW: ' <<<"$found"); check=$(field "$1" "$2" 5)
  # no text of either in the ledger: it may be a security finding
  [ "$n" -eq 0 ] || tally "$1" "${check%%/*}" "$n" 0 0
  printf '%s\n' "$found"
}

accounted() { # accounted <ledger> <Rn>: no row of its check left uncounted
  local check
  check=$(field "$1" "$2" 5); check=${check%%/*}
  [ "$(room "$1" "$check" rows)" -ge 0 ] ||
    refuse "count first: $check has more rows than findings returned"
}

awaited() { # awaited <ledger> <n>: the rows re-read <n> has not answered
  local r
  for r in $(rows "$1"); do
    grep -qxF -- "- $r | sent | $2" "$1" &&
      [ "$(state "$1" "$r")" = sent ] && echo "$r"
  done
}

cmd_record() { # rows left: a fresh agent once, then the findings stand
  local f="$1" k="${2:-}" r waiting left=''
  [ "${3:-}" = none ] || [ -f "${3:-}" ] || refuse 'no report file'
  waiting=$(awaited "$f" "$k")
  [ -n "$waiting" ] || refuse "re-read $k waits for no verdict"
  accounted "$f" "${waiting%%[[:space:]]*}" # else a NEW fills the gap of a row
  # NEW: first, so that a write that fails after it loses no finding
  news "$f" "${waiting%%[[:space:]]*}" "$3"
  for r in $waiting; do take "$f" "$r" "$3" || left="$left $r"; done
  [ -n "$left" ] || return 0
  if ! grep -qE "^- re-read $k [|] failed" "$f"; then
    put "$f" "re-read $k" failed "${left# }"
    echo "RETRY $k:$left"
    return
  fi
  for r in $left; do put "$f" "$r" upheld 'the agent failed twice'; done
  echo "UPHELD:$left"
}

cmd_close() { # only the user keeps a finding that was not settled
  local need
  need=$(waits "$1" "${2:-}")
  name "${4:-}"
  case "$need/${3:-}" in
    fix/fixed | fix/keep | user/keep | user/fix) ;;
    *) refuse "${2:-} waits for ${need:-nothing}, not ${3:-}" ;;
  esac
  put "$1" "$2" "$3" "$4"
  echo "$2 $3"
}

say() { # one row: its verdict with certainty and reason, then how it ended
  awk -F' [|] ' -v r="- $2" -v need="$(waits "$1" "$2")" '
    $1 != r { next }
    $2 ~ /^(confirmed|upheld|undecidable)$/ {
      now = " " $2 ($3 ~ /^certainty / ? " (" $3 "): " $4 : ", " $3) }
    $2 == "over" { now = " not re-read, " $3 }
    $2 == "fix" { by = " on the user\047s word" }
    $2 == "fixed" { end = "; fixed" by " " $3 }
    $2 == "keep" { sub(/^user /, "", $3); end = "; kept by the user " $3 }
    END { if (need != "") end = (now == "" ? " " : "; ") "waits for: " need
      print substr(r, 3) now end }' "$1"
}

account() { # per check, a lens with its agent; then where it is not 0
  awk -F' [|] ' '
    function see(c) { sub(/\/.*/, "", c)
      if (!(c in rows)) { rows[c] = 0; order[++last] = c }
      return c }
    $2 == "open" { c = see($5); rows[c]++ }
    $1 ~ /^- check / && $2 == "returned" {
      c = see(substr($1, length("- check ") + 1))
      back[c] += $3; changed[c] += $5; out[c] += $7 }
    END { for (i = 1; i <= last; i++) { c = order[i]
        if (c in back) printf "counted: %s %d returned, %d changed, " \
          "%d rejected%s\n", c, back[c], changed[c], rows[c],
          (out[c] ? ", " out[c] " left out" : "")
        n = back[c] - changed[c] - rows[c] - out[c]
        if (n != 0) { gap = gap sep c " = " n; sep = ", " } }
      if (gap != "") print "count: returned - changed - rejected - left " \
        "out is not 0: " gap }' "$1"
}

cmd_check() {
  local f="$1" r open=0 lines='' sums
  is_ledger "$f" || { echo "REJECTIONS — VERDICT: MISSING ($f)"; exit 2; }
  for r in $(rows "$f"); do
    lines="$lines"$'\n'"$(say "$f" "$r")"
    [ -z "$(waits "$f" "$r")" ] || open=$((open + 1))
  done
  echo "Rejected (re-read):${lines:- none}"
  sums=$(account "$f")
  [ -z "$sums" ] || printf '%s\n' "$sums"
  if grep -q '^count:' <<<"$sums"; then open=$((open + 1)); fi
  [ "$open" -eq 0 ] || { echo "REJECTIONS — VERDICT: OPEN($open)"; exit 2; }
  echo 'REJECTIONS — VERDICT: CLEAR'
}

[ $# -ge 2 ] || refuse 'rejections.sh <verb> <ledger> ...: see the header'
verb="$1"
shift
case "$verb" in
  count | add | check) ;;
  send | record | close) is_ledger "$1" || refuse "no ledger at $1" ;;
  *) refuse "unknown verb: $verb" ;;
esac
"cmd_$verb" "$@"
