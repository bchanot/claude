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

drift_restore() {
  local dst="$HOME/.claude/settings.json" tmp="$HOME/.claude/settings.restore"
  [ -s "$DRIFT" ] && command -v jq >/dev/null 2>&1 || return 0
  if [ ! -e "$dst" ] || ! drift_moved "$dst"; then :
  elif ! drift_write "$dst" "$tmp"
  then echo "settings: plugin changes not put back in $dst" >&2
  elif [ -L "$dst" ]; then cat "$tmp" > "$dst"
  else mv -f "$tmp" "$dst"; fi
  rm -f "$DRIFT" "$tmp"; DRIFT=""
}
