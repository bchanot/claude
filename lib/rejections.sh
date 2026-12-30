#!/usr/bin/env bash
# lib/rejections.sh — trace and bounds of the re-read of a rejected major
# finding (lib/rejected-findings.md). One writer, the main loop. The ledger
# is append-only: the state of a row is its last line, no line is edited.
#
#   count  <ledger> <check> <returned> <changed>
#   add    <ledger> <check> <grade> security|ordinary <text file>
#   send   <ledger> <Rn>...          one re-read, 1 to 5 rows of one check
#   record <ledger> <n> <report file | none>        none = the agent died
#   close  <ledger> <Rn> fixed|keep|fix <reference>    keep, fix = the user
#   check  <ledger>
#
# A captured text comes from a file, never from an argument: an argument goes
# through the caller's shell. The text file has the lines FINDING:, REASON:
# and PROOF:. The ledger is committed, so a security row keeps no text.
# rc 0 = done or CLEAR · 2 = refused, MISSING or OPEN(n) · 3 = ask the user
set -uo pipefail

MAX_ROWS=5
MAX_READS=2
GRADES=' BLOCKER MAJOR CRITICAL IMPORTANT '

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
  printf -- '- %s | %s%s\n' "$2" "$3" "${4:+ | $4}" >>"$1"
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

ledger() { # creates the ledger on its first line
  [ -f "$1" ] && return
  mkdir -p "$(dirname "$1")" || refuse "cannot create $1"
  printf '# Rejected findings: %s\n\n' "$(basename "$1" .md)" >"$1"
}

name() { # a check or a reference: one short plain line, or refused
  local plain='^[A-Za-z0-9][A-Za-z0-9 ._/#§-]{0,59}$'
  [ "$1" = "$(printf '%s' "$1" | clean)" ] || refuse 'a name is one line'
  printf '%s' "$1" | grep -qE "$plain" ||
    refuse "not a plain name or reference: $1"
}

cmd_count() {
  local n
  name "${2:-}"
  for n in "${3:-}" "${4:-}"; do
    [[ "$n" =~ ^[0-9]{1,3}$ ]] || refuse 'count: check, returned, changed'
  done
  [ "$((10#$4))" -le "$((10#$3))" ] || refuse 'more changed than returned'
  ledger "$1"
  put "$1" "check $2" returned "$((10#$3)) | changed | $((10#$4))"
}

cmd_add() {
  local f="$1" grade k id sum text
  [ $# -eq 5 ] || refuse 'add: check, grade, security|ordinary, text file'
  name "$2"
  grade=$(printf '%s' "$3" | tr '[:lower:]' '[:upper:]')
  case "$GRADES" in *" $grade "*) ;; *) refuse "not a major grade: $3" ;; esac
  case "$4" in security | ordinary) ;; *) refuse "security or ordinary?" ;; esac
  [ -f "$5" ] || refuse "no text file: $5"
  for k in FINDING REASON PROOF; do
    [ "$(grep -c "^$k:" "$5")" = 1 ] || refuse "one $k: line, no more, no less"
    [ -n "$(part "$5" "$k")" ] || refuse "$k is empty"
  done
  sum=$(part "$5" FINDING | cksum | tr ' ' '-')
  ledger "$f"
  id=$(awk -F' [|] ' -v s="$sum" \
    '$2 == "open" && $6 == s { print substr($1, 3); exit }' "$f")
  [ -z "$id" ] || refuse "already $id, $(state "$f" "$id")"
  id=R$(($(rows "$f" | grep -c .) + 1))
  text='text kept out of Git: security'
  [ "$4" = security ] || text="$(part "$5" FINDING) | reason: $(part "$5" \
    REASON) | proof: $(part "$5" PROOF)"
  put "$f" "$id" open "$grade | $4 | $2 | $sum | $text"
  echo "$id"
}

send_guard() { # one check per re-read, a security finding alone, once each
  local f="$1" r check='' c
  shift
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
    for r in "$@"; do put "$f" "$r" over "$MAX_READS re-reads used"; done
    echo "ASK USER: $*"
    exit 3
  fi
  put "$f" "re-read $k" sent "$*"
  for r in "$@"; do put "$f" "$r" sent "$k"; done
  echo "RE-READ $k: $*"
}

answer() { # answer <report> <Rn>: "verdict why"; empty unless exactly one
  awk -v r="$2" '
    { sub(/^[ \t>`]+/, "") } # a report comes back indented or fenced
    index($0, "RE-READ — " r " — ") == 1 {
      $0 = substr($0, length("RE-READ — " r " — ") + 1); n++
      if (match($0, /^(CONFIRMED|UPHELD|UNDECIDABLE) — ./))
        out = tolower(substr($0, 1, index($0, " ") - 1)) " " \
          substr($0, index($0, " — ") + length(" — "))
    }
    END { if (n == 1 && out != "") print out }' "$1"
}

take() { # writes the verdict the report gives to one row, if any
  local got why
  [ "$3" != none ] && grep -qE '^[[:space:]>`]*PROOF: .' "$3" || return 1
  got=$(answer "$3" "$2" | clean)
  [ -n "$got" ] || return 1
  why=${got#* }
  [ "$(field "$1" "$2" 4)" = ordinary ] || why='reason kept out of Git'
  put "$1" "$2" "${got%% *}" "$why"
  echo "$2 ${got%% *}"
}

cmd_record() { # rows left: a fresh agent once, then the findings stand
  local f="$1" k="${2:-}" r waiting='' left=''
  [ "${3:-}" = none ] || [ -f "${3:-}" ] || refuse 'no report file'
  for r in $(rows "$f"); do
    grep -qxF -- "- $r | sent | $k" "$f" && [ "$(state "$f" "$r")" = sent ] &&
      waiting="$waiting $r"
  done
  [ -n "$waiting" ] || refuse "re-read $k waits for no verdict"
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

say() { # one row, in the words of the summary line
  local now need
  now=$(state "$1" "$2"); need=$(waits "$1" "$2")
  case "$now" in
    fixed) now='upheld, fixed' ;;
    keep) now='kept by the user' ;;
    open | sent) now='' ;;
  esac
  now="${now}${need:+${now:+, }waits for: $need}"
  echo "$2 $now"
}

cmd_check() {
  local f="$1" r line='' open=0 gap
  [ -f "$f" ] || { echo "REJECTIONS — VERDICT: MISSING ($f)"; exit 2; }
  for r in $(rows "$f"); do
    line="$line${line:+ · }$(say "$f" "$r")"
    [ -z "$(waits "$f" "$r")" ] || open=$((open + 1))
  done
  echo "Rejected (re-read): ${line:-none}"
  gap=$(awk -F' [|] ' '$2 == "open" { n-- }
    $1 ~ /^- check / && $2 == "returned" { n += $3 - $5 }
    END { print n + 0 }' "$f")
  if [ "$gap" -ne 0 ]; then
    echo "count: returned - changed - rejected = $gap, not 0"
    open=$((open + 1))
  fi
  [ "$open" -eq 0 ] || { echo "REJECTIONS — VERDICT: OPEN($open)"; exit 2; }
  echo 'REJECTIONS — VERDICT: CLEAR'
}

[ $# -ge 2 ] || refuse 'rejections.sh <verb> <ledger> ...: see the header'
verb="$1"
shift
case "$verb" in
  count | add | check) ;;
  send | record | close) [ -f "$1" ] || refuse "no ledger at $1" ;;
  *) refuse "unknown verb: $verb" ;;
esac
"cmd_$verb" "$@"
