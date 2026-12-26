#!/usr/bin/env bash
# lib/tests/tools.test.sh — lib/tools.sh: levels, the one-line diagnosis, the
# rows of doctor, the bun and rtk links. Throwaway HOME, PATH made of stubs:
# nothing of the machine decides a verdict.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
LIB="$ROOT/lib/tools.sh"
WORK="$(mktemp -d)" || exit 1
WORK="$(cd "$WORK" && pwd -P)"
trap 'chmod u+w "$WORK"/*/.local 2>/dev/null; rm -rf "$WORK"' EXIT
pass=0; fail=0
check() {
  if [ "$2" = "$3" ]; then pass=$((pass+1)); echo "PASS $1"
  else fail=$((fail+1)); printf 'FAIL %s: got[%s] want[%s]\n' "$1" "$2" "$3"; fi
}
has() { case "$1" in *"$2"*) echo 1 ;; *) echo 0 ;; esac; }
exe() {
  mkdir -p "${1%/*}" && printf '#!/bin/sh\nexit 0\n' > "$1" && chmod +x "$1"
}
rows() { sed -n '/^TOOLS_TABLE=(/,/^)/p' "$LIB" | sed -n "s/^  ['\"]//p"; }
# shellcheck source=lib/tests/tools-stub.sh disable=SC1091
. "$ROOT/lib/tests/tools-stub.sh" || exit 1
ALL="$WORK/all"; N="$WORK/none"; tools_stub "$ALL"
# but <name> → a PATH with every tool but this one
but() { tools_stub "$WORK/but-$1" "$1"; echo "$WORK/but-$1"; }
# tl <home> <PATH> <plain> <verb>...: a run where only the stubs exist
tl() {
  local h="$1" p="$2" packs="$3"; shift 3
  HOME="$h" PATH="$p" PROFILE_PLAIN="$packs" "$BASH" "$LIB" "$@" 2>&1
}
GSTACK='pack-gstack-dev=on'
H="$WORK/h"; mkdir -p "$H"
B="$WORK/hb"; exe "$B/.bun/bin/bun"

# ── the line ──────────────────────────────────────────────────────────────
check all-well "$(tl "$H" "$ALL" "$GSTACK" problems)" ""
check python3-missing "$(tl "$H" "$(but python3)" "" start)" \
  "tools: python3 (missing: the verification gates) → make doctor"
check bun-needed "$(tl "$H" "$(but bun)" "$GSTACK" start)" \
  "tools: bun (missing: gstack, /memory-feedback, some tests) \
→ make doctor"
check bun-unreachable "$(tl "$B" "$(but bun)" "$GSTACK" start)" \
  "tools: bun (not on PATH: gstack, /memory-feedback, some tests) \
→ make doctor"
C="$WORK/hc"; exe "$C/.cargo/bin/cargo"; exe "$C/.cargo/bin/rtk"
check rtk-unreachable "$(tl "$C" "$(but rtk)" "" start)" \
  "tools: rtk (not on PATH: output compression) → make doctor"
# rustup leaves cargo there on purpose, and nothing needs it every day
check optional-unreachable-silent "$(tl "$C" "$(but cargo)" "" problems)" ""
check bun-pack-off "$(tl "$B" "$(but bun)" pack-gstack-dev=off start)" ""
check bun-no-profile "$(tl "$B" "$(but bun)" "" start)" ""
check bun-other-pack "$(tl "$B" "$(but bun)" xpack-gstack-dev=on start)" ""
check helper-not-at-start "$(tl "$H" "$(but semgrep)" "" start)" ""
check helper-in-problems "$(tl "$H" "$(but semgrep)" "" problems)" \
  "tools: semgrep (missing: half of the security gate) → make doctor"
check optional-silent "$(tl "$H" "$(but gh)" "" problems)" ""
# a PATH that leads nowhere: no program is needed to answer
check several "$(tl "$H" "$N" "" start)" "tools: git (missing), jq (missing), \
python3 (missing), node (missing), claude (missing) → make doctor"
out="$(tl "$H" "$N" "$GSTACK"$'\n'pack-design=on problems)"
check longest "$([ "${#out}" -le 160 ] && has "$out" '… → make doctor')" 1
D="$(but jq)"; mkdir -p "$D/jq"
check folder-is-no-tool "$(has "$(tl "$H" "$D" "" start)" 'jq (missing')" 1
D="$(but git)"; printf 'x' > "$D/git"
check not-executable-is-no-tool \
  "$(has "$(tl "$H" "$D" "" start)" 'git (missing')" 1
D="$(but node)"; ln -sf "$WORK/gone" "$D/node"
check dangling-is-no-tool "$(has "$(tl "$H" "$D" "" start)" 'node (missing')" 1

# ── the table ─────────────────────────────────────────────────────────────
PACKS="$(sed -n "s/^GSTACK_PACKS='\(.*\)'/\1/p" "$LIB")"
bad=""; known="$(HOME="$H" bash "$ROOT/lib/profile.sh" current --plain)"
while IFS= read -r row; do
  row="${row/\$GSTACK_PACKS/$PACKS}"
  cells="${row//[^|]/}"; [ "${#cells}" = 4 ] || bad="$bad ${row%%|*}:cells"
  need="${row#*|}"; need="${need%%|*}"
  case "$need" in core|helper|optional) continue ;; esac
  for p in ${need//,/ }; do
    case "$known" in *"$p="*) ;; *) bad="$bad $p" ;; esac
  done
done < <(rows)
check table-sound "$bad" ""

# ── the rows of doctor ────────────────────────────────────────────────────
TAB="$(printf '\t')"
# line <text of tools.sh all> <name>: the row of this tool
line() { printf '%s\n' "$1" | grep -E "$TAB$2($TAB| )"; }
out="$(tl "$H" "$ALL:$H/.local/bin" "$GSTACK" all)"
check all-ok "$(printf '%s\n' "$out" | grep -vc "^ok$TAB")" 0
check all-lists "$(printf '%s\n' "$out" | wc -l | tr -d ' ')" \
  "$(rows | wc -l | tr -d ' ')"
check all-ok-row "$(line "$out" python3)" \
  "ok${TAB}python3${TAB}core${TAB}the verification gates"
out="$(tl "$H" "$(but python3):$H/.local/bin" "" all)"
check all-python3 "$(line "$out" python3)" "required${TAB}python3 not \
installed, stops: the verification gates: your package manager"
check all-no-packs "$(has "$out" "degraded${TAB}active packs unknown")" 1
out="$(tl "$B" "$(but bun)" "$GSTACK" all)"
BUN_ROW="unreachable${TAB}bun is in ~/.bun/bin only, not on every PATH, stops: \
gstack, /memory-feedback, some tests: make link"
check all-bun "$(line "$out" bun)" "$BUN_ROW"
check all-local-bin "$(has "$out" '.local/bin is not on the PATH')" 1
check all-packs-known "$(has "$out" 'active packs unknown')" 0
# a terminal that has the folder of the installer: the sessions have it not
out="$(tl "$B" "$(but bun):$B/.bun/bin" "$GSTACK" all)"
check all-bun-terminal "$(line "$out" bun)" "$BUN_ROW"
check start-bun-terminal \
  "$(tl "$B" "$(but bun):$B/.bun/bin" "$GSTACK" start)" ""
out="$(tl "$H" "$(but bun):$H/.local/bin" pack-gstack-dev=off all)"
check all-bun-off "$(line "$out" bun)" "optional${TAB}bun not installed \
(optional: gstack, /memory-feedback, some tests): make plugin"
out="$(tl "$B" "$(but bun)" pack-gstack-dev=off all)"
check all-bun-off-there "$(line "$out" bun)" "optional${TAB}bun is in \
~/.bun/bin only, not on every PATH (optional: gstack, /memory-feedback, some \
tests): make link"

# ── the section of doctor.sh ──────────────────────────────────────────────
# Run alone, on stubs that say a version: V before the mute ones, and of the
# real tools only what the section itself calls.
{
  echo 'set -euo pipefail'; printf 'REPO=%q\n' "$ROOT"
  cat <<'EOF'
pass() { echo "P $1"; }; fail() { echo "F $1"; }
warn() { echo "W $1"; }; info() { echo "I $1"; }
EOF
  sed -n '/^# 3\. Prerequisites/,/^# 4\. Key plugins/p' "$ROOT/doctor.sh"
  echo 'echo END'
} > "$WORK/doctor.sh"
sed "s|^REPO=.*|REPO=$WORK/nowhere|" "$WORK/doctor.sh" > "$WORK/lost.sh"
REAL="$WORK/real"; mkdir "$REAL"
for t in bash sed mktemp rm; do ln -s "$(command -v "$t")" "$REAL/$t"; done
# says <folder> <name> <sh body>: a stub that answers
says() {
  exe "$WORK/$1/$2"; printf '#!/bin/sh\n%s\n' "$3" > "$WORK/$1/$2"
}
says v git 'echo git version 2.50.1'
says old node 'echo v16.2.0'; says bad python3 'exit 1'; says bad cargo 'exit 1'
# doc <home> <PATH> [script]: its rows on the stubs
doc() {
  HOME="$1" PATH="$WORK/v:$2:$1/.local/bin:$REAL" PROFILE_PLAIN="$GSTACK" \
    "$BASH" "$WORK/${3:-doctor}.sh" 2>&1
}
row() { printf '%s\n' "$1" | grep -cFx -- "$2"; }
out="$(doc "$H" "$ALL")"
check doctor-git "$(row "$out" 'P git 2.50.1')" 1
check doctor-no-version-said "$(row "$out" 'P claude')" 1
check doctor-all-well "$(printf '%s\n' "$out" | grep -c '^[FWI] ')" 0
check doctor-every-tool "$(printf '%s\n' "$out" | grep -c '^P ')" \
  "$(rows | wc -l | tr -d ' ')"
out="$(doc "$B" "$(but bun)")"
check doctor-bun "$(row "$out" "W ${BUN_ROW#*"$TAB"}")" 1
out="$(doc "$H" "$(but python3)")"
check doctor-python3-missing "$(row "$out" "F python3 not installed, stops: \
the verification gates: your package manager")" 1
check doctor-optional "$(row "$(doc "$H" "$(but gh)")" "I gh not installed \
(optional: GitHub pull requests): your package manager")" 1
out="$(doc "$H" "$WORK/bad:$ALL")"
check doctor-python3-broken "$(row "$out" "F python3 is there and does not run \
($WORK/bad/python3), stops: the verification gates")" 1
check doctor-cargo-broken "$(row "$out" "W cargo is there and does not run \
($WORK/bad/cargo), stops: building RTK from source")" 1
check doctor-broken-goes-on "$(row "$out" END)" 1
out="$(doc "$H" "$WORK/old:$ALL")"
check doctor-node-old "$(printf '%s\n' "$out" | grep ' node')" \
  'W node 16.2.0: 18 or later is needed'
out="$(doc "$H" "$ALL" lost)"
check doctor-no-answer \
  "$(row "$out" 'F lib/tools.sh gave no answer: the tools are not checked')" 1
check doctor-no-answer-goes-on "$(row "$out" END)" 1

# ── the link ──────────────────────────────────────────────────────────────
# lk <home> <PATH>: the real readlink, mkdir and ln behind the stubs
SYS="$WORK/sys"; mkdir "$SYS"
for t in readlink mkdir ln; do ln -s "$(command -v "$t")" "$SYS/$t"; done
lk() { tl "$1" "$2:$SYS" "" link; }
home() { exe "$WORK/$1/.bun/bin/bun"; echo "$WORK/$1"; }
target() { readlink "$1/.local/bin/bun" 2>/dev/null; }
L="$(home 'l 1')"
check link-made "$(lk "$L" "$N")" "🔗 bun linked: $L/.local/bin/bun"
check link-target "$(target "$L")" "$L/.bun/bin/bun"
check link-again-silent "$(lk "$L" "$N")" ""
check link-off-path "$(line "$(tl "$L" "$(but bun)" "$GSTACK" all)" bun \
  | grep -c ': add ~/.local/bin to the PATH$')" 1
L="$(home l2)"
check link-installer-path "$(has "$(lk "$L" "$L/.bun/bin")" 'bun linked')" 1
L="$(home l3)"; exe "$WORK/other/bun"
check link-elsewhere-silent "$(lk "$L" "$WORK/other")" ""
check link-elsewhere-none "$(target "$L")" ""
L="$(home l4)"; exe "$L/.local/bin/bun"; echo mine >> "$L/.local/bin/bun"
cp "$L/.local/bin/bun" "$WORK/before"
check link-foreign-said "$(has "$(lk "$L" "$N")" 'not our link: kept')" 1
check link-foreign-kept \
  "$(cmp "$L/.local/bin/bun" "$WORK/before" && echo same)" same
L="$(home l5)"; mkdir -p "$L/.local/bin"
ln -s "$WORK/gone" "$L/.local/bin/bun"
check link-dangling-said "$(has "$(lk "$L" "$N")" 'not our link: kept')" 1
check link-dangling-kept "$(target "$L")" "$WORK/gone"
L="$(home l6)"; lk "$L" "$N" >/dev/null; rm "$L/.bun/bin/bun"
check link-ours-gone "$(has "$(lk "$L" "$N")" 'which is gone: kept')" 1
check link-ours-gone-kept "$(target "$L")" "$L/.bun/bin/bun"
L="$(home l7)"; mkdir -p "$L/.local/bin"
ln -s ../../.bun/bin/bun "$L/.local/bin/bun"
check link-relative-silent "$(lk "$L" "$N")" ""
L="$WORK/l8"; mkdir -p "$L"
check link-no-bun "$(lk "$L" "$N")$(ls -A "$L")" ""
L="$(home l9)"; mkdir -p "$L/.local"; chmod 555 "$L/.local"
[ "$(id -u)" = 0 ] \
  || check link-not-writable "$(has "$(lk "$L" "$N")" 'cannot create')" 1
L="$WORK/l10"; exe "$L/.cargo/bin/rtk"
check link-rtk "$(lk "$L" "$N")" "🔗 rtk linked: $L/.local/bin/rtk"
# a file that is not ours and cannot run: the PATH is no repair, make link is
L="$(home l11)"; mkdir -p "$L/.local/bin"; echo mine > "$L/.local/bin/bun"
check foreign-says-make-link "$(line "$(tl "$L" \
  "$(but bun):$L/.local/bin" "$GSTACK" all)" bun)" "$BUN_ROW"

# ── the packs, asked to profile.sh ────────────────────────────────────────
# PROFILE_PLAIN not set at all, as in doctor and preflight. profile.sh runs on
# the real tools it needs; a fresh HOME and project have the gstack packs on.
PRO="$WORK/pro"; mkdir -p "$PRO" "$WORK/hp" "$WORK/proj/.claude"
for t in bash jq git dirname basename; do
  ln -s "$(command -v "$t")" "$PRO/$t"
done
asked() {
  ( unset PROFILE_PLAIN CLAUDE_PROFILE_SETTINGS; cd "$WORK/proj" || exit 1
    HOME="$WORK/hp" PATH="$PRO:$(but bun)" "$BASH" "$LIB" problems 2>&1 )
}
check packs-asked "$(asked)" "tools: bun (missing: gstack, /memory-feedback, \
some tests) → make doctor"

# ── the installers ────────────────────────────────────────────────────────
check link-sh-asks \
  "$(grep -c '^bash .*/lib/tools\.sh" link ' "$ROOT/link.sh")" 1
check no-forced-link \
  "$(grep -c 'ln -sf.*\.local/bin' "$ROOT/install-plugins.sh")" 0
# the bun step alone, a bun already in its folder, then one that does not run
{
  cat <<'EOF'
info() { echo "$1"; }; ok() { echo "$1"; }; err() { echo "$1"; }
EOF
  sed -n '/# --- bun (required/,/# Bump gstack.s Playwright/p' \
    "$ROOT/install-plugins.sh"
} > "$WORK/bunstep.sh"
says net curl 'echo DOWNLOAD; exit 1'
bun_step() {
  HOME="$1" PATH="$WORK/net:$1/.local/bin:$REAL" "$BASH" "$WORK/bunstep.sh" 2>&1
}
says i1/.bun/bin bun 'echo 9.9'; says i2/.bun/bin bun 'exit 1'
check bun-not-downloaded "$(bun_step "$WORK/i1")" 'bun 9.9'
mkdir -p "$WORK/i2/.local/bin"
ln -s "$WORK/i2/.bun/bin/bun" "$WORK/i2/.local/bin/bun"
check bun-broken-downloaded "$(has "$(bun_step "$WORK/i2")" DOWNLOAD)" 1
says i3/.local/bin bun 'echo 8.8'; says i3/.bun/bin bun 'echo 9.9'
check bun-of-the-path-kept "$(bun_step "$WORK/i3")" 'bun 8.8'

# ── command line ──────────────────────────────────────────────────────────
bash "$LIB" nope >/dev/null 2>&1; check usage "$?" 2

echo "PASS=$pass FAIL=$fail"
[ "$fail" -eq 0 ]
