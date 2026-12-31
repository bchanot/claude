#!/usr/bin/env bash
# lib/settings-drift.sh: `claude plugin` turns plugins on and off in the active
# settings.json. An installer sources this file, calls drift_save before and
# drift_restore before link.sh, or the build would read that as a choice.
DRIFT=""
drift_save() {
  [ -e "$HOME/.claude/settings.json" ] || return 0
  DRIFT="$(mktemp)" && cp "$HOME/.claude/settings.json" "$DRIFT"
}
drift_restore() {   # only the plugins: the rest may be the person's, meanwhile
  local dst="$HOME/.claude/settings.json" tmp="$HOME/.claude/settings.restore"
  [ -s "$DRIFT" ] && command -v jq >/dev/null 2>&1 || return 0
  # The result is checked: cut short, it would drop every refusal and hook.
  if ! (umask 077; jq --slurpfile s "$DRIFT" '
    if $s[0] | has("enabledPlugins") then .enabledPlugins
      = $s[0].enabledPlugins else del(.enabledPlugins) end' "$dst" > "$tmp" \
    && jq -es 'length == 1 and (.[0] | type) == "object"' "$tmp" >/dev/null)
  then echo "settings: plugin changes not put back in $dst" >&2
  elif [ -L "$dst" ]; then cat "$tmp" > "$dst"
  else mv -f "$tmp" "$dst"; fi
  rm -f "$DRIFT" "$tmp"; DRIFT=""
}
