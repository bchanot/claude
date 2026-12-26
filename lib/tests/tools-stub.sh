#!/usr/bin/env bash
# lib/tests/tools-stub.sh — sourced by the suites that must not depend on the
# tools of the machine. Reads ROOT.

# tools_stub <dir> [<name left out>]: one mute program per row of lib/tools.sh
tools_stub() {
  local name
  mkdir -p "$1" || exit 1
  while read -r name; do
    [ "$name" != "${2:-}" ] || continue
    printf '#!/bin/sh\nexit 0\n' > "$1/$name" && chmod +x "$1/$name" || exit 1
  done < <(sed -n '/^TOOLS_TABLE=(/,/^)/p' "$ROOT/lib/tools.sh" \
    | sed -n "s/^  ['\"]\([^|]*\)|.*/\1/p")
  # a machine without timeout runs this one for real
  [ ! -e "$1/timeout" ] || printf '#!/bin/sh\nshift\nexec "$@"\n' > "$1/timeout"
}
