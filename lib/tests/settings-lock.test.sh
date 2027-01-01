#!/usr/bin/env bash
# lib/tests/settings-lock.test.sh: one build or undo at a time. A throwaway
# HOME and repository; every value here is invented. Races are forced: a fake
# tool waits where the test wants a run to stand. Never more than 8 runs.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
WORK="$(mktemp -d)" || exit 1
trap 'touch "$WORK/over"; wait; rm -rf "$WORK"' EXIT
pass=0; fail=0
check() { if [ "$2" = "$3" ]; then pass=$((pass+1)); else fail=$((fail+1));
  printf 'FAIL %s: got[%s] want[%s]\n' "$1" "$2" "$3"; fi; }
has() { case "$1" in *"$2"*) echo yes ;; *) echo no ;; esac; }
R="$WORK/repo"; mkdir -p "$R/lib"; cp "$ROOT"/lib/settings-* "$R/lib/"
echo '{"env":{"E":"1"},"permissions":{"deny":["d1"]},"model":"base"}' \
  > "$R/settings.json"
git init -q -b main "$R"; git -C "$R" add -A
git -C "$R" -c user.name=t -c user.email=t@t.invalid commit -qm t
TOOL="$R/lib/settings-build.sh"
run() { OUT="$(HOME="$H" bash "$TOOL" "$@" 2>&1)"; RC=$?; }
use() { H="$1"; C="$H/.claude"; A="$C/settings.json"
  P="$C/settings.personal.json"; L="$C/settings-build.lock"; }
edit() { jq "$1" "$A" > "$H/t" && cat "$H/t" > "$A"; }
there() { if [ -e "$1" ] || [ -L "$1" ]; then echo there; else echo gone; fi; }
locks() { find "$C" -maxdepth 1 -name 'settings-build.lock*' | grep -c .; }

# Two carried keys that wait, and one backup: both verbs have work to do.
use "$WORK/ready"; mkdir -p "$C"; ln -s "$R/settings.json" "$A"
run build; edit '.mine = 1 | .other = 2'; run build
check S0-ready "$RC:$(locks)" 5:0
N=0
ready() { N=$((N+1)); use "$WORK/h$N"; cp -pR "$WORK/ready" "$H"; }
dead() { true & wait "$!"; echo "$!"; }

# A fake tool: it says it was reached, waits for its release, then runs. It
# gives up after thirty seconds, so that nothing outlives the suite.
waits_at() {   # <name> <tool> <shell pattern of its arguments>
  mkdir -p "$WORK/$1"
  { printf '#!/bin/sh\nname=%q over=%q real=%q\n' "$1" "$WORK/over" \
      "$(command -v "$2")"
    printf 'case "$*" in %s)\n' "$3"
    cat <<'FAKE'
  : > "$HOME/reached.$name"; n=0
  while [ "$n" -lt 600 ] && [ ! -e "$HOME/release.$name" ] && [ ! -e "$over" ]
  do n=$((n + 1)); sleep 0.05; done ;;
esac
exec "$real" "$@"
FAKE
  } > "$WORK/$1/$2"
  chmod +x "$WORK/$1/$2"
}
waits_at atjq jq '*" -f "*'
waits_at atmv mv '*settings-build.lock'
waits_at atclaim ln '*settings-build.lock.*'
held() {   # <fake> <verb…>: a run that stands at the fake; its number in PID
  local name="$1" i=0; shift
  rm -f "$H/reached.$name" "$H/release.$name"
  HOME="$H" PATH="$WORK/$name:$PATH" bash "$TOOL" "$@" > "$H/said.$name" 2>&1 &
  PID=$!
  while [ ! -e "$H/reached.$name" ] && [ "$i" -lt 200 ]; do
    i=$((i+1)); sleep 0.05
  done
}
ends() {   # <fake> <number>: released, waited for; its end in RC and OUT
  : > "$H/release.$1"; wait "$2"; RC=$?; OUT="$(cat "$H/said.$1")"
}
busy() { has "$OUT" "another build or undo is running (process $1), nothing \
written: run it again when it has ended. If process $1 is no build or undo, \
remove $L"; }

# ── a holder that lives ──
for pair in 'build undo' 'undo build' 'build build'; do
  ready; held atjq "${pair% *}"; cp "$A" "$H/a"
  check "L1-held $pair" "$(readlink "$L")" "$PID"
  run "${pair#* }"
  check "L2-refused $pair" \
    "$RC:$(busy "$PID"):$(cmp -s "$A" "$H/a" && echo same)" 1:yes:same
  ends atjq "$PID"
  check "L3-released $pair" "$([ "$RC" != 1 ] && echo ran):$(locks)" ran:0
done
# preview, status and start take no lock, and leave one that is there
ready; held atjq build; run status; a="$RC"; run preview; b="$RC"; run start
check L4-readers "$a:$b:$RC:$(readlink "$L")" "5:5:0:$PID"
ends atjq "$PID"
# a process of another account cannot be signalled, and is there
ready; ln -s 1 "$L"; run build
check L5-other-account "$RC:$(busy 1):$(readlink "$L")" 1:yes:1

# ── a holder that was killed ──
for verb in undo build; do
  ready; held atjq build; kill -9 "$PID"; wait "$PID" 2>/dev/null
  check "L6-left $verb" "$(readlink "$L")" "$PID"
  run "$verb"; : > "$H/release.atjq"
  check "L7-taken-over $verb" "$([ "$RC" != 1 ] && echo ran):$(locks)" ran:0
done
# two runs on one dead lock: the second meets the claim of the first
ready; gone="$(dead)"; ln -s "$gone" "$L"; cp "$A" "$H/a"
held atmv build; run build
check L8-claimed "$RC:$(has "$OUT" "$L.$gone"):$(cmp -s "$A" "$H/a" \
  && echo same)" 1:yes:same
ends atmv "$PID"; check L9-first-goes-on "$RC:$(locks)" 5:0
# the second read the dead number, and claims after the first is done
ready; gone="$(dead)"; ln -s "$gone" "$L"; held atclaim build
run build --keep mine; a="$RC"; cp "$A" "$H/a"; ends atclaim "$PID"
check L10-late-claim "$a:$RC:$(has "$OUT" 'the lock changed'):$(cmp -s "$A" \
  "$H/a" && echo same):$(locks)" 5:1:yes:same:0
# … or while the first still holds the lock
ready; gone="$(dead)"; ln -s "$gone" "$L"
held atclaim build; late="$PID"; held atjq build; holder="$PID"
ends atclaim "$late"
check L11-late-claim-held "$RC:$(has "$OUT" 'the lock changed'):$(readlink \
  "$L"):$(locks)" "1:yes:$holder:1"
ends atjq "$holder"; check L11-holder-goes-on "$RC:$(locks)" 5:0

# ── what is no lock of ours ──
no_lock() {   # <name>: both verbs refuse, and it stays
  local verb
  for verb in build undo; do
    cp "$A" "$H/a"; run "$verb"
    check "L12-$1 $verb" "$RC:$(has "$OUT" "$L"):$(has "$OUT" 'nothing '\
'written'):$(cmp -s "$A" "$H/a" && echo same):$(there "$L")" \
      1:yes:yes:same:there
  done
}
ready; echo 12 > "$L"; no_lock file
check L13-file-untouched "$(cat "$L")" 12
ready; mkdir "$L"; no_lock folder
check L13-folder-untouched "$(ls -A "$L")" ''
ready; ln -s 'no number' "$L"; no_lock text
ready; mkdir "$C/77"; ln -s 77 "$L"; no_lock linked-folder
check L13-linked-folder-untouched "$(ls -A "$C/77")" ''
ready; gone="$(dead)"; ln -s "$gone" "$L"; ln -s "$gone" "$L.$gone"
no_lock claim-left
check L14-claim-named "$(has "$OUT" "$L.$gone")" yes
mkdir "$WORK/noln"; printf '#!/bin/sh\nexit 1\n' > "$WORK/noln/ln"
chmod +x "$WORK/noln/ln"
ready; OUT="$(HOME="$H" PATH="$WORK/noln:$PATH" bash "$TOOL" build 2>&1)"
check L15-cannot-write "$?:$(has "$OUT" "cannot write in $C"):$(locks)" 1:yes:0
# each try meets a lock that is gone again: the folder takes a link all right
mkdir "$WORK/flit"
{ printf '#!/bin/sh\ncase "$*" in */settings-build.lock) exit 1 ;; esac\n'
  printf 'exec %q "$@"\n' "$(command -v ln)"; } > "$WORK/flit/ln"
chmod +x "$WORK/flit/ln"
ready; OUT="$(HOME="$H" PATH="$WORK/flit:$PATH" bash "$TOOL" build 2>&1)"
check L20-released-each-time "$?:$(has "$OUT" 'the lock changed while it was '\
'taken, nothing written: run it again'):$(has "$OUT" 'cannot write'):$(locks)" \
  1:yes:no:0

# ── released whatever ends the run ──
ready; echo '{"hooks":{}}' > "$P"; run build
check L16-after-a-refusal "$RC:$(locks)" 1:0
run undo; check L16-after-an-undo "$RC:$(locks)" 0:0
for sig in INT TERM; do
  ready; set -m; held atjq build; set +m
  kill "-$sig" -- "-$PID"; wait "$PID" 2>/dev/null; a=$?
  check "L17-$sig" "$([ "$a" != 0 ] && echo ended):$(locks)" ended:0
done

# ── forty pairs started together, a decision each ──
# The rename of the private file is slow: without a lock both would pass their
# last comparison, and one decision would be lost.
mkdir "$WORK/slowmv"
{ printf '#!/bin/sh\ncase "$*" in *settings.personal.json) sleep 0.2 ;; esac\n'
  printf 'exec %q "$@"\n' "$(command -v mv)"; } > "$WORK/slowmv/mv"
chmod +x "$WORK/slowmv/mv"
decide() {   # <key>: its end in $H/rc-<key>
  HOME="$H" PATH="$WORK/slowmv:$PATH" bash "$TOOL" build --keep "$1" \
    > "$H/said-$1" 2>&1
  echo "$?" > "$H/rc-$1"
}
judged() {   # <key>: says nothing when its end and the private file agree
  case "$(cat "$H/rc-$1")" in
    0|5) jq -e --arg k "$1" '.keep | has($k)' "$P" >/dev/null 2>&1 \
      || printf 'lost %s in %s; ' "$1" "$H" ;;
    1) grep -q 'nothing written' "$H/said-$1" \
      || printf 'silent %s in %s; ' "$1" "$H" ;;
    *) printf 'code of %s in %s; ' "$1" "$H" ;;
  esac
}
bad=""; pairs=0; refused=0
for _ in 1 2 3 4 5 6 7 8 9 10; do
  set --
  for _ in 1 2 3 4; do
    ready; set -- "$@" "$H"
    decide mine & decide other &
  done
  wait
  for home in "$@"; do
    use "$home"; pairs=$((pairs+1))
    bad="$bad$(judged mine)$(judged other)"
    [ "$(locks)" = 0 ] || bad="${bad}lock left in $H; "
    refused=$((refused + $(cat "$H"/rc-* | grep -cx 1)))
  done
done
check L18-pairs "$pairs:$bad" 40:
check L19-they-did-meet "$([ "$refused" -ge 20 ] && echo yes)" yes

printf 'PASS=%s FAIL=%s\n' "$pass" "$fail"; [ "$fail" -eq 0 ]
