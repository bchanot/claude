#!/usr/bin/env bash
# lib/measures.sh — local, text-free measures of Claude Code sessions.
# Verbs: collect, report, overdue, purge (see lib/measures/cli.py), and two
# for the session-start hook, which never fail. auto: a detached collect, at
# most twice a day, inert before a first `collect` created the store. banner:
# one line when transcripts outlive the retention target, one when the
# readings stopped, else nothing.
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

auto() {
  local dir="${CLAUDE_MEASURES_DIR:-$HOME/.local/share/claude-measures}"
  [ -f "$dir/measures.sqlite" ] || return 0
  [ -n "$(find "$dir/measures.sqlite" -mmin +720 2>/dev/null)" ] || return 0
  ( umask 077
    nohup nice python3 -I "$here/measures/cli.py" collect \
      </dev/null >/dev/null 2>"$dir/last-error" & )
  return 0
}

banner() {
  local n db="${CLAUDE_MEASURES_DIR:-$HOME/.local/share/claude-measures}"
  db="$db/measures.sqlite"
  if [ -n "$(find "$db" -mtime +1 2>/dev/null)" ]; then
    echo "measures: no reading for 2 days or more" \
      "→ bash ~/.claude/lib/measures.sh collect"
  fi
  n=$(find "$HOME/.claude/projects" -mindepth 2 -maxdepth 2 -name '*.jsonl' \
    -mtime +7 2>/dev/null | wc -l | tr -d ' ')
  [ "${n:-0}" -gt 0 ] || return 0
  echo "transcripts: $n session(s) older than 7 days, not swept" \
    "→ bash ~/.claude/lib/measures.sh overdue"
}

command -v python3 >/dev/null 2>&1 \
  || { echo "measures: python3 missing" >&2; exit 1; }
case "${1:-}" in auto|banner) "$1"; exit 0 ;; esac
exec python3 -I "$here/measures/cli.py" "$@"
