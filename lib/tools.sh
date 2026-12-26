#!/usr/bin/env bash
# lib/tools.sh — the external tools this configuration needs: one table.
#
#   bash ~/.claude/lib/tools.sh start     session start: one line, or nothing
#                               problems  the same, helpers included
#                               all       doctor.sh: one line per tool
#                               link      link.sh: bun and rtk in ~/.local/bin
#
# Called, never sourced: a fault here stops none of its readers. The diagnosis
# runs no external program (subshells are forked): no network, no --version.
# Active packs: PROFILE_PLAIN when set (the session start has it), else
# `profile.sh current --plain`, the one case where a program is started.
# Unknown packs count as off.
set -uo pipefail

GSTACK_PACKS='pack-gstack-dev,pack-gstack-browser,pack-gstack-design'
# name|need|folder under $HOME its installer uses|what stops without it|get it
# need: core (every session), helper (always on, blocks nothing), optional, or
# the packs it serves.
TOOLS_TABLE=(
  'git|core||every branch and commit|your package manager'
  'jq|core||the guard hooks, the profiles|your package manager'
  'python3|core||the verification gates|your package manager'
  'node|core||npm tools, web checks|your package manager (18 or later)'
  'claude|core|.local/bin|headless checks, mods|https://code.claude.com'
  'timeout|helper||the time bounds of checks|coreutils (macOS: its gnubin '\
'folder on the PATH)'
  'rtk|helper|.cargo/bin|output compression|make plugin'
  'semgrep|helper|.local/bin|half of the security gate|make plugin'
  'gitleaks|helper||the secret scan of commits|your package manager'
  "bun|$GSTACK_PACKS|.bun/bin|gstack, /memory-feedback, some tests|make plugin"
  '21st|pack-design|.local/bin|the component catalog|make plugin'
  'npm|optional||installs of npm tools|your package manager'
  'shellcheck|optional|.local/bin|the lint of this repository|make plugin'
  'ctx7|optional|.local/bin|docs of fast libraries|npm install -g ctx7'
  'graphify|optional|.local/bin|the code graph|pipx install graphifyy'
  'gsd|optional|.local/bin|GSD milestones|npm install -g gsd-pi'
  'pipx|optional||installs of Python tools|your package manager'
  'cargo|optional|.cargo/bin|building RTK from source|https://rustup.rs'
  'gh|optional||GitHub pull requests|your package manager'
  'docker|optional||the docker part of disk-clean|your package manager'
)

pack_on() {   # <packs> <plain>: one of these packs is on
  local pack rest="$1,"
  while [ -n "$rest" ]; do
    pack="${rest%%,*}"; rest="${rest#*,}"
    case $'\n'"$2"$'\n' in *$'\n'"$pack=on"$'\n'*) return 0 ;; esac
  done
  return 1
}

# A row is left in NAME NEED DIR STOPS GET, not printed: reading a printed
# answer would start one process per tool at each session start.
read_row() {   # <row>
  local rest="$1"
  NAME="${rest%%|*}"; rest="${rest#*|}"
  NEED="${rest%%|*}"; rest="${rest#*|}"
  DIR="${rest%%|*}"; rest="${rest#*|}"
  STOPS="${rest%%|*}"; GET="${rest#*|}"
}

# `type -P` also answers for a file that cannot run, and leaves no folder out.
on_path() {   # <name> [<folder left out>]
  local dir rest="$PATH:"
  while [ -n "$rest" ]; do
    dir="${rest%%:*}"; rest="${rest#*:}"; dir="${dir:-.}"
    if [ ! -f "$dir/$1" ] || [ ! -x "$dir/$1" ]; then continue; fi
    if [ -z "${2:-}" ] || [ ! "$dir" -ef "$2" ]; then return 0; fi
  done
  return 1
}

# Installed into a folder that some shells have on their PATH and some have not
# (BLK-016): `link` gives these a place in ~/.local/bin.
linkable() { case "$NAME" in bun|rtk) return 0 ;; *) return 1 ;; esac; }

# → LEVEL of the row: ok, required, degraded (a helper), needed (its pack is
# on), unreachable (one of these, but in its folder), optional (its packs off
# included). FOUND: it is in its folder.
judge() {   # <plain> [<folder left out>]
  LEVEL=ok; FOUND=""
  if on_path "$NAME" "${2:-}"; then return; fi
  if [ -n "$DIR" ] && [ -f "$HOME/$DIR/$NAME" ] \
    && [ -x "$HOME/$DIR/$NAME" ]; then FOUND=1; fi
  LEVEL=optional
  case "$NEED" in
    core) LEVEL=required ;;
    helper) LEVEL=degraded ;;
    optional) ;;
    *) if pack_on "$NEED" "$1"; then LEVEL=needed; fi ;;
  esac
  if [ -n "$FOUND" ] && [ "$LEVEL" != optional ]; then LEVEL=unreachable; fi
}

# One tool at these levels: what stops. Several: their names. None: nothing.
tools_line() {   # <plain> <levels, blank separated>
  local row word names="" text="" count=0
  for row in "${TOOLS_TABLE[@]}"; do
    read_row "$row"; judge "$1"
    case " $2 " in *" $LEVEL "*) ;; *) continue ;; esac
    word="${FOUND:+not on PATH}"; word="${word:-missing}"
    count=$((count + 1)); text="$NAME ($word: $STOPS)"
    names="$names${names:+, }$NAME ($word)"
  done
  if [ "$count" -gt 1 ]; then text="$names"; fi
  if [ "${#text}" -gt 130 ]; then text="${text:0:129}…"; fi
  if [ -n "$text" ]; then printf 'tools: %s → make doctor\n' "$text"; fi
}

explain() {   # what doctor says of a row that is not ok
  local where="not installed" repair="$GET"
  if [ -n "$FOUND" ]; then
    where="is in ~/$DIR only, not on every PATH"
    repair="add ~/$DIR to the PATH"
    if linkable; then repair="make link"; fi
    if linkable && [ "$HOME/.local/bin/$NAME" -ef "$HOME/$DIR/$NAME" ]; then
      repair="add ~/.local/bin to the PATH"
    fi
  fi
  if [ "$LEVEL" = optional ]; then where="$where (optional: $STOPS)"
  else where="$where, stops: $STOPS"; fi
  echo "$NAME $where: $repair"
}

# A tool that answers: ok, name, need, what stops. The others: level, text. The
# folder bun and rtk are installed into proves nothing here: doctor often runs
# in a terminal that has it, and the sessions have not.
tools_all() {   # <plain>
  local row skip
  for row in "${TOOLS_TABLE[@]}"; do
    read_row "$row"
    skip=""; if linkable; then skip="$HOME/$DIR"; fi
    judge "$1" "$skip"
    if [ "$LEVEL" = ok ]; then
      printf 'ok\t%s\t%s\t%s\n' "$NAME" "$NEED" "$STOPS"
    else printf '%s\t%s\n' "$LEVEL" "$(explain)"; fi
  done
  if [ -z "$1" ]; then
    printf 'degraded\t%s\n' "active packs unknown (profile.sh gave no answer): \
their tools are listed as optional"
  fi
  case ":$PATH:" in
    *":$HOME/.local/bin:"*) ;;
    *) printf 'degraded\t%s\n' "$HOME/.local/bin is not on the PATH: the \
links made there (bun, rtk) are not found" ;;
  esac
}

# ~/.local/bin/<name> → the file its installer left. Only into a free place, and
# never -f: a file born in between makes ln fail.
link_tool() {
  local src="$HOME/$DIR/$NAME" dst="$HOME/.local/bin/$NAME"
  if [ -L "$dst" ] && [ ! -e "$dst" ] && [ "$(readlink "$dst")" = "$src" ]; then
    echo "⚠️  $dst points to $src, which is gone: kept."
    echo "    Install $NAME again (make plugin), or remove the link."
  elif [ ! -f "$src" ] || [ ! -x "$src" ] || [ "$dst" -ef "$src" ]; then
    return 0
  elif [ -e "$dst" ] || [ -L "$dst" ]; then
    echo "⚠️  $dst exists and is not our link: kept."
    echo "    To use $src instead, move it away and run make link."
  elif on_path "$NAME" "$HOME/$DIR"; then
    return 0
  elif mkdir -p "$HOME/.local/bin" 2>/dev/null \
    && ln -s "$src" "$dst" 2>/dev/null; then
    echo "🔗 $NAME linked: $dst"
  else
    echo "⚠️  cannot create $dst: $NAME stays out of the PATH"
  fi
}

tools_link() {
  local row
  for row in "${TOOLS_TABLE[@]}"; do
    read_row "$row"
    if linkable; then link_tool; fi
  done
}

active_packs() {
  if [ -n "${PROFILE_PLAIN+set}" ]; then printf '%s\n' "$PROFILE_PLAIN"
  else
    bash "$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)/profile.sh" \
      -C "$PWD" current --plain 2>/dev/null
  fi
}

main() {
  local soon="required needed unreachable"
  case "$*" in
    start) tools_line "$(active_packs)" "$soon" ;;
    problems) tools_line "$(active_packs)" "$soon degraded" ;;
    all) tools_all "$(active_packs)" ;;
    link) tools_link ;;
    *) echo "usage: tools.sh {start|problems|all|link}" >&2; return 2 ;;
  esac
}
main "$@"
