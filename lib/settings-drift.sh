#!/usr/bin/env bash
# lib/settings-drift.sh: `claude plugin` changes plugins and marketplaces in the
# active settings.json. An installer sources this file, calls drift_save before
# and drift_restore before link.sh, or the build would read that as a choice.
DRIFT=""
drift_save() {   # no file yet: what gets created holds neither
  DRIFT="$(mktemp)" || return 1
  if [ -e "$HOME/.claude/settings.json" ]
  then cp "$HOME/.claude/settings.json" "$DRIFT"
  else echo '{}' > "$DRIFT"; fi
}

# Nothing moved: the file, maybe the tracked one through a link, is not touched.
drift_moved() {   # <settings file>
  ! jq -ne --slurpfile s "$DRIFT" --slurpfile d "$1" \
    '[$s[0], $d[0] | [.enabledPlugins, .extraKnownMarketplaces]]
    | .[0] == .[1]' >/dev/null 2>&1
}

# Only those two keys: the rest may be the person's, meanwhile. The result is
# checked: cut short, it would drop every refusal and hook.
drift_write() {   # <settings file> <staged file>
  (umask 077; jq --slurpfile s "$DRIFT" '
    reduce ("enabledPlugins", "extraKnownMarketplaces") as $k (.;
      if $s[0] | has($k) then .[$k] = $s[0][$k] else del(.[$k]) end)' \
    "$1" > "$2" \
    && jq -es 'length == 1 and (.[0] | type) == "object"' "$2" >/dev/null)
}

drift_target() {   # <path>: the file a chain of links leads to, or non-zero
  local at="$1" to hops=0
  while [ -L "$at" ]; do
    hops=$((hops + 1)); [ "$hops" -le 16 ] || return 1
    to="$(readlink "$at")" || return 1
    case "$to" in /*) at="$to" ;; *) at="${at%/*}/$to" ;; esac
  done
  printf '%s\n' "$at"
}

# One rename beside the file a link leads to: the link stays one, and no
# reader sees the file half written. The content is read once and compared
# just before the rename: a write made meanwhile is not overwritten.
drift_apply() {   # <settings file>
  local to stage seen="$DRIFT.seen" rc=0
  to="$(drift_target "$1")" || return 1
  stage="$to.restore"
  rm -f "$stage"
  # A linked file keeps its rights; the active real file is written private.
  if (umask 077; cp "$to" "$seen") \
    && { [ "$to" = "$1" ] || cp -p "$to" "$stage"; } \
    && drift_write "$seen" "$stage" && cmp -s "$seen" "$to" \
    && mv -f "$stage" "$to"
  then :; else rc=1; fi
  rm -f "$stage" "$seen"
  return "$rc"
}

# Non-zero, and said, when the plugin changes stay: a caller goes on.
drift_restore() {
  local dst="$HOME/.claude/settings.json" rc=0
  [ -n "$DRIFT" ] || return 0   # nothing saved, or already dealt with
  if [ ! -e "$dst" ] || cmp -s "$DRIFT" "$dst"; then :
  elif [ ! -s "$DRIFT" ] || ! command -v jq >/dev/null 2>&1; then rc=1
  elif drift_moved "$dst"; then drift_apply "$dst" || rc=1
  fi
  [ "$rc" = 0 ] || echo "settings: plugin changes not put back in $dst" >&2
  rm -f "$DRIFT"; DRIFT=""
  return "$rc"
}
