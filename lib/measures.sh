#!/usr/bin/env bash
# lib/measures.sh — local, text-free measures of Claude Code sessions.
# Verbs: collect, status, report, overdue, purge (lib/measures/cli.py), and
# two for the session-start hook, which never fail. auto: a detached collect,
# one in 12 hours at most, inert before a first `collect` created the store.
# banner: a line when a session newly outlives the retention target, one a
# day at most when no reading has succeeded for 2 days, else nothing. Nobody
# reads an SDK session's banner: it says and marks nothing.
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
dir="${CLAUDE_MEASURES_DIR:-$HOME/.local/share/claude-measures}"

auto() {
  [ -f "$dir/measures.sqlite" ] || return 0
  [ -z "$(find "$dir/last-auto" -mmin -720 2>/dev/null)" ] || return 0
  ( umask 077
    nohup nice python3 -I "$here/measures/cli.py" collect --auto \
      </dev/null >/dev/null 2>"$dir/last-error" & )
  return 0
}

stopped() {
  local since
  [ -f "$dir/measures.sqlite" ] || return 0
  since=$(sed -n 's/.*"since": *\([0-9]*\).*/\1/p' "$dir/last-read.json" \
    2>/dev/null)
  [ -n "$since" ] && [ $(($(date +%s) - since)) -ge 172800 ] || return 0
  [ -z "$(find "$dir/stale-said" -mmin -1440 2>/dev/null)" ] || return 0
  ( umask 077; : >"$dir/stale-said" ) 2>/dev/null
  echo "measures: no reading for 2 days or more" \
    "→ bash ~/.claude/lib/measures.sh status"
}

late() {
  local all new
  all=$(find "$HOME/.claude/projects" -mindepth 2 -maxdepth 2 \
    -name '*.jsonl' -mtime +7 2>/dev/null | sed 's|.*/||')
  [ -n "$all" ] || return 0
  new="$all"
  if [ -f "$dir/late-known" ]; then
    new=$(printf '%s\n' "$all" | grep -vxFf "$dir/late-known")
  fi
  [ -n "$new" ] || return 0
  echo "transcripts: $(printf '%s\n' "$all" | wc -l | tr -d ' ') session(s)" \
    "older than 7 days, not swept → bash ~/.claude/lib/measures.sh overdue"
  mark "$all"
}

# Python makes the folder, once, with its checks; then the shell writes, so
# that a newly late session costs no interpreter at start
mark() {
  if [ -d "$dir" ]; then
    ( umask 077
      printf '%s\n' "$1" >"$dir/late-known.$$" \
        && mv "$dir/late-known.$$" "$dir/late-known" ) 2>/dev/null
  else
    printf '%s\n' "$1" | python3 -I "$here/measures/cli.py" known \
      >/dev/null 2>&1
  fi
  return 0
}

banner() {
  case "${CLAUDE_CODE_ENTRYPOINT:-}" in sdk*) return 0 ;; esac
  stopped
  late
}

command -v python3 >/dev/null 2>&1 \
  || { echo "measures: python3 missing" >&2; exit 1; }
case "${1:-}" in auto|banner) "$1"; exit 0 ;; esac
exec python3 -I "$here/measures/cli.py" "$@"
