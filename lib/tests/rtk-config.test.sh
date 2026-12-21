#!/usr/bin/env bash
# lib/tests/rtk-config.test.sh
# lib/rtk-config.toml behaviour under the real rtk, and link_rtk_config
# (link.sh) under a throwaway HOME with a shim rtk.
set -u
REPO="$(cd "$(dirname "$0")/../.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
pass=0; fail=0
check() { if [ "$2" = "$3" ]; then pass=$((pass+1)); else fail=$((fail+1));
  printf 'FAIL %s: got[%s] want[%s]\n' "$1" "$2" "$3"; fi; }

# Real rtk, resolved on the real HOME before anything is overridden.
RTK="$(command -v rtk || true)"
for c in "$HOME/.cargo/bin/rtk" "$HOME/.local/bin/rtk"; do
  if [ -z "$RTK" ] && [ -x "$c" ]; then RTK="$c"; fi
done

# --- T1/T2: the tracked config, read by the real rtk ---
mkdir -p "$WORK/fix" "$WORK/cfg/rtk" "$WORK/empty" "$WORK/data"
for i in $(seq 1 60); do echo "needle $i"; done > "$WORK/fix/a.txt"
cp "$REPO/lib/rtk-config.toml" "$WORK/cfg/rtk/config.toml"

# rtk_cfg <xdg-config-dir> <args...>: the real rtk on a throwaway XDG tree.
rtk_cfg() {
  local xdg="$1"; shift
  XDG_CONFIG_HOME="$xdg" XDG_DATA_HOME="$WORK/data" "$RTK" "$@" 2>&1
}
# shown <xdg-config-dir>: grep lines rtk prints for the fixture.
shown() { (cd "$WORK/fix" && rtk_cfg "$1" grep -n needle a.txt | grep -c needle); }

xdg_honored() {
  [ "$(rtk_cfg "$WORK/cfg" config | sed -n '1p')" = "Config: $WORK/cfg/rtk/config.toml" ]
}

if [ -z "$RTK" ]; then
  fail=$((fail+1)); echo "FAIL T1 (rtk not installed)"
elif ! xdg_honored && [ "$(uname -s)" = Darwin ]; then
  echo "SKIP T1 (rtk ignores XDG_CONFIG_HOME here)"
elif ! xdg_honored; then
  fail=$((fail+1)); echo "FAIL T1 (rtk ignores XDG_CONFIG_HOME)"
else
  echo "RAN T1"
  check T1-control-default "$(shown "$WORK/empty")" 25
  check T1-per-file-50 "$(shown "$WORK/cfg")" 50
  rtk_cfg "$WORK/cfg" config >/dev/null; rc=$?
  check T2-config-parses "$rc:$(rtk_cfg "$WORK/cfg" config | grep -c 'missing field')" 0:0
fi

# --- link cases: link_rtk_config under set -euo pipefail, shim rtk ---
FN="$(sed -n '/^rtk_config_bin() {$/,/^}$/p;/^link_rtk_config() {$/,/^}$/p' "$REPO/link.sh")"
mkdir -p "$WORK/shim" "$WORK/emptybin"
cat > "$WORK/shim/rtk" <<'SHIM'
#!/bin/sh
[ "$1" = config ] || exit 0
[ "${SHIM_MODE:-}" = nopath ] && exit 0
echo "Config: $HOME/.config/rtk/config.toml"
if [ "${SHIM_MODE:-}" = reject ]; then echo "rtk: missing field x" >&2; exit 1; fi
SHIM
chmod +x "$WORK/shim/rtk"

cat > "$WORK/run.sh" <<'SH'
set -euo pipefail
eval "$FN"
if [ "${NORTK:-}" = 1 ]; then PATH="$WORK/emptybin"; fi
link_rtk_config
SH

OUT=""; RC=0; N=0; H=""
# run_link <home> [mode]: sets OUT (stdout+stderr) and RC.
run_link() {
  local nortk=0
  if [ "${2:-}" = nortk ]; then nortk=1; fi
  OUT="$(env HOME="$1" REPO="$REPO" FN="$FN" WORK="$WORK" NORTK="$nortk" \
    SHIM_MODE="${2:-}" PATH="$WORK/shim:$PATH" bash "$WORK/run.sh" 2>&1)"; RC=$?
}
# fresh_home: sets H to a new empty HOME under WORK (no subshell: N counts).
fresh_home() { N=$((N+1)); H="$WORK/h$N"; mkdir -p "$H"; }
has() { case "$1" in *"$2"*) echo yes ;; *) echo no ;; esac; }
SRC="$REPO/lib/rtk-config.toml"

fresh_home; DST="$H/.config/rtk/config.toml"
run_link "$H"
check T3-fresh-link "$RC:$(readlink "$DST"):$(has "$OUT" 'rtk config linked')" "0:$SRC:yes"

run_link "$H"
check T4-second-run "$RC:[$OUT]:$(readlink "$DST")" "0:[]:$SRC"

fresh_home; DST="$H/.config/rtk/config.toml"
mkdir -p "$H/.config/rtk"; echo mine > "$DST"
run_link "$H"
check T5-real-file-kept \
  "$RC:$(cat "$DST"):$([ -L "$DST" ] && echo link || echo file):$(has "$OUT" 'real file, not our link')" \
  "0:mine:file:yes"

fresh_home; DST="$H/.config/rtk/config.toml"
mkdir -p "$H/.config/rtk"; echo other > "$H/other.toml"; ln -s "$H/other.toml" "$DST"
run_link "$H"
check T6-foreign-live-link \
  "$RC:$(readlink "$DST"):$(has "$OUT" 'link to')" "0:$H/other.toml:yes"
rm -f "$DST"; ln -s "$H/gone.toml" "$DST"
run_link "$H"
check T6-foreign-dangling-link \
  "$RC:$(readlink "$DST"):$(has "$OUT" 'link to')" "0:$H/gone.toml:yes"

fresh_home; DST="$H/.config/rtk/config.toml"
mkdir -p "$H/.config/rtk" "$H/clone2/lib"; echo other > "$H/clone2/lib/rtk-config.toml"
ln -s "$H/clone2/lib/rtk-config.toml" "$DST"
run_link "$H"
check T6-live-other-clone-kept \
  "$RC:$(readlink "$DST"):$(has "$OUT" 'link to')" \
  "0:$H/clone2/lib/rtk-config.toml:yes"

fresh_home; DST="$H/.config/rtk/config.toml"
mkdir -p "$H/.config/rtk"; ln -s "$H/elsewhere/lib/rtk-config.toml" "$DST"
run_link "$H"
check T7-moved-repo-relinked \
  "$RC:$(readlink "$DST"):$(has "$OUT" 'rtk config linked')" "0:$SRC:yes"

fresh_home
run_link "$H" nopath
check T8-no-path \
  "$RC:$([ -e "$H/.config" ] && echo made || echo none):$(has "$OUT" 'not linked')" \
  "0:none:yes"

fresh_home; DST="$H/.config/rtk/config.toml"
run_link "$H" reject
check T9-reject-removes-link \
  "$RC:$([ -e "$DST" ] || [ -L "$DST" ] && echo present || echo absent):$(has "$OUT" 'missing field x'):$(has "$OUT" 'link removed')" \
  "0:absent:yes:yes"

fresh_home
run_link "$H" nortk
check T10-rtk-unresolvable \
  "$RC:$([ -e "$H/.config" ] && echo made || echo none):$(has "$OUT" 'rtk not found'):$(has "$OUT" 're-run make link')" \
  "0:none:yes:yes"

printf 'PASS=%s FAIL=%s\n' "$pass" "$fail"; [ "$fail" -eq 0 ]
