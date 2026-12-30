#!/usr/bin/env bash
# lib/measures.sh — local, text-free measures of Claude Code sessions.
# Verbs: collect, status, report, overdue, purge (lib/measures/cli.py), and
# two for the session-start hook, which never fail. auto: a detached collect,
# one in 12 hours at most, inert before a first `collect` created the store.
# banner: a line when a session newly outlives the retention target, one a
# day at most when attempts have not succeeded for 2 days, else nothing.
# Nobody reads an SDK session's banner: it says and marks nothing.
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
dir="${CLAUDE_MEASURES_DIR:-$HOME/.local/share/claude-measures}"

# <epoch> <seconds>: less than that ago. A time later than now (clock set
# ahead once) is not.
young() {
  local now
  case "$1" in ''|*[!0-9]*) return 1 ;; esac
  now=$(date +%s)
  [ "$1" -le "$now" ] && [ $((now - $1)) -lt "$2" ]
}

# the shell writes and starts only in a folder that is the user's own, closed
# to others, and in no repository
writable() {
  [ -d "$dir" ] && [ -O "$dir" ] || return 1
  [ -n "$(find "$dir/." -prune ! -perm -040 ! -perm -020 ! -perm -010 \
    ! -perm -004 ! -perm -002 ! -perm -001 2>/dev/null)" ] || return 1
  # the session's own GIT_* would answer for another repository
  ! (
    unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE
    git -C "$dir" rev-parse --git-dir >/dev/null 2>&1
  )
}

auto() {
  local stamp
  [ -f "$dir/measures.sqlite" ] || return 0
  # last-auto: a reading that began; auto-launched: a start, whatever came
  # of it. The reading judges the first one under its lock.
  for stamp in last-auto auto-launched; do
    ! young "$(cat "$dir/$stamp" 2>/dev/null)" 43200 || return 0
  done
  writable || return 0
  ( umask 077
    # kept until a reading succeeds, even one that dies before its lock
    [ -s "$dir/unread-since" ] || date +%s >"$dir/unread-since"
    # nothing starts that the next session could not see
    date +%s 2>/dev/null >"$dir/auto-launched" || exit 0
    nohup nice python3 -I "$here/measures/cli.py" collect --auto \
      </dev/null >/dev/null 2>"$dir/last-error" & ) 2>/dev/null
  return 0
}

# judged by attempts: a machine left idle has nothing to tell
stopped() {
  local since
  since=$(cat "$dir/unread-since" 2>/dev/null)
  [ -n "$since" ] || return 0
  ! young "$since" 172800 || return 0
  ! young "$(cat "$dir/stale-said" 2>/dev/null)" 86400 || return 0
  if writable; then ( umask 077; date +%s >"$dir/stale-said" ) 2>/dev/null; fi
  echo "measures: no reading for 2 days or more" \
    "→ bash ~/.claude/lib/measures.sh status"
}

late() {
  local all new
  # 8 full days here, more than 7 in status and overdue: decided, kept
  all=$(find "$HOME/.claude/projects" -mindepth 2 -maxdepth 2 \
    -name '*.jsonl' -mtime +7 2>/dev/null | sed 's|.*/||')
  [ -n "$all" ] || return 0
  new="$all"
  if [ -f "$dir/late-known" ]; then
    new=$(printf '%s\n' "$all" | grep -vxFf "$dir/late-known" 2>/dev/null)
    # 2: the mark cannot be read, so nothing is known
    [ $? -lt 2 ] || new="$all"
  fi
  [ -n "$new" ] || return 0
  echo "transcripts: $(printf '%s\n' "$all" | wc -l | tr -d ' ') session(s)" \
    "older than 7 days, not swept → bash ~/.claude/lib/measures.sh overdue"
  mark "$all"
}

# Python makes the folder, once, with its checks; then the shell writes, so
# that a newly late session costs no interpreter at start
mark() {
  local tmp
  if [ ! -e "$dir" ]; then
    printf '%s\n' "$1" | python3 -I "$here/measures/cli.py" known \
      >/dev/null 2>&1
    return 0
  fi
  writable || return 0
  tmp=$(mktemp "$dir/late-known.XXXXXX" 2>/dev/null) || return 0
  { printf '%s\n' "$1" >"$tmp" && mv "$tmp" "$dir/late-known"; } 2>/dev/null \
    || rm -f "$tmp"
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
