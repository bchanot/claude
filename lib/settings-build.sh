#!/usr/bin/env bash
# lib/settings-build.sh: ~/.claude/settings.json = the shared base of the last
# commit + ~/.claude/settings.personal.json, and nothing else.
#   build    take in what the interface chose, then rebuild the active file
#   status   what a build would do, by key name; start: its line, or nothing
#   undo     put the last backup back; --first: the very first state. Needs a
#            backup only: a choice that cannot be taken in is said and passed
# Exit: 0 up to date · 1 refused · 3 a refusal or a hook is missing · 4 other.
# shortcut: no lock, the files are compared again just before each replace
# (a write in that instant is lost). Upgrade: Claude Code's own lock, if any.
set -euo pipefail
unset GIT_DIR GIT_WORK_TREE
umask 077
LIB="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(dirname "$LIB")"
DIR="$HOME/.claude"; ACTIVE="$DIR/settings.json"
PRIVATE="$DIR/settings.personal.json"; BUILT="$DIR/settings.built.json"
SAVED="$DIR/settings-backups"
die() { echo "settings: $*" >&2; exit 1; }
jq_works() { command -v jq >/dev/null 2>&1 && jq -n . >/dev/null 2>&1; }
is_json() { jq -es 'length == 1 and (.[0] | type) == "object"' "$1" \
  >/dev/null 2>&1; }

# A copy that was cut short may still report success.
dup() { { cp "$1" "$2" && cmp -s "$1" "$2"; } || die "cannot read or copy $1"; }

read_file() {   # <file> <copy>: a missing file reads as {}
  if [ -e "$1" ]; then dup "$1" "$2"
  else echo '{}' > "$2"; fi
  is_json "$2" || die "$1 is not a valid JSON object, nothing written"
}

read_base() {   # a repository answers with its last commit, or nothing does
  if [ -e "$REPO/.git" ]; then
    git -C "$REPO" show HEAD:./settings.json > "$W/base" \
      || die "git gave no settings.json, nothing written"
  else dup "$REPO/settings.json" "$W/base"; fi
  is_json "$W/base" || die "the base is not a valid JSON object"
}

# The reference: the base for a link to the shared file, else the last result.
compute() {
  local new=false
  [ ! -L "$PRIVATE" ] || die "$PRIVATE is a link, a build would replace it"
  read_base
  read_file "$PRIVATE" "$W/private"
  read_file "$ACTIVE" "$W/active"
  read_file "$BUILT" "$W/ref"
  if [ -L "$ACTIVE" ] && [ "$ACTIVE" -ef "$REPO/settings.json" ]; then
    dup "$W/base" "$W/ref"
  elif [ -L "$ACTIVE" ] || [ ! -e "$ACTIVE" ] || [ ! -e "$BUILT" ]; then
    new=true; echo '{}' > "$W/ref"
  fi
  { jq -n --arg mode build --arg new "$new" --slurpfile b "$W/base" \
      --slurpfile p "$W/private" --slurpfile a "$W/active" \
      --slurpfile r "$W/ref" -f "$LIB/settings-build.jq" > "$W/out" \
      && is_json "$W/out"; } || die "comparison failed"
  ! jq -e .refused "$W/out" >/dev/null || die "$PRIVATE holds what only the" \
    "base may set: $(jq -r '.refused | join(", ")' "$W/out")"
  jq -e '.broken == []' "$W/out" >/dev/null || die "a refusal would be lost"
}

still() {   # <file> <the copy made when it was read>
  if [ -e "$1" ]; then cmp -s "$1" "$2"
  else [ "$(cat "$2")" = '{}' ]; fi || die "$1 changed meanwhile, run it again"
}

put() {   # <staged file> <destination>: one rename, rights set in any case
  if cmp -s "$1" "$2"; then chmod 600 "$2"
  else { mv -f "$1" "$2" && chmod 600 "$2"; } || die "cannot replace $2"; fi
}

last_backup() { find "$SAVED" -name '[0-9]*.json' | sort | tail -n 1; }

tighten() {   # rights of what is kept, even where someone widened them
  local f
  [ -d "$SAVED" ] || return 0
  chmod 700 "$SAVED"
  for f in "$SAVED"/first.json "$SAVED"/[0-9]*.json "$SAVED"/unreadable.txt; do
    [ ! -f "$f" ] || chmod 600 "$f"
  done
}

number() {   # <a checked file>: the next numbered backup, the last ten kept
  local last old
  last="$(basename "$(last_backup)" .json)"
  dup "$1" "$W/next"
  put "$W/next" "$SAVED/$(printf '%06d' $((10#${last:-0} + 1))).json"
  find "$SAVED" -name '[0-9]*.json' | sort -r | tail -n +11 \
    | while IFS= read -r old; do rm -f "$old"; done
}

# first.link says that the first content was read through the link.
back_up() {
  mkdir -p "$SAVED"; chmod 700 "$SAVED"
  if [ -e "$ACTIVE" ]; then dup "$W/active" "$W/saved"
  else dup "$W/base" "$W/saved"; fi
  if [ ! -e "$SAVED/first.json" ]; then
    if [ -L "$ACTIVE" ] || [ ! -e "$ACTIVE" ]; then
      ln -sf "$REPO/settings.json" "$SAVED/first.link"
    fi
    dup "$W/saved" "$W/first"; put "$W/first" "$SAVED/first.json"
  fi
  number "$W/saved"
}

stage() {   # <key of the result> <staged file>
  { jq ".$1" "$W/out" > "$2" && is_json "$2"; } || die "cannot write in $DIR"
}

rows() { jq -r '.rows[] | "  " + .' "$W/out"; }
take_private() {
  still "$PRIVATE" "$W/private"; put "$W/new-private" "$PRIVATE"
}

rebuild() {
  back_up
  take_private
  # Without a last result, a choice made after a cut would not be seen.
  [ -e "$BUILT" ] || { dup "$W/active" "$W/seen"; put "$W/seen" "$BUILT"; }
  still "$ACTIVE" "$W/active"
  mv -f "$W/new-active" "$ACTIVE" || die "cannot replace $ACTIVE"
  put "$W/new-built" "$BUILT"
  echo "settings: $ACTIVE rebuilt"; rows
}

keep_active() {   # nothing to rebuild: only the choices are recorded
  [ "$(jq . "$W/private")" = "$(jq . "$W/new-private")" ] \
    || { echo "settings: choices of the interface taken in"; rows; }
  take_private; chmod 600 "$ACTIVE"
  put "$W/new-built" "$BUILT"
}

cmd_build() {
  compute
  stage private "$W/new-private"; stage target "$W/new-active"
  dup "$W/new-active" "$W/new-built"; still "$ACTIVE" "$W/active"
  tighten
  # Anything but a clear "false" rebuilds: the staged file is checked.
  if [ -L "$ACTIVE" ] || [ "$(jq -r .behind "$W/out")" != false ]; then rebuild
  else keep_active; fi
}

cmd_status() {
  local code=0 said="up to date"
  compute
  if jq -e '.missing != []' "$W/out" >/dev/null; then
    code=3 said="a refusal or a hook of the base is missing: make link"
  elif [ -L "$ACTIVE" ]; then code=4 said="still a link: make link"
  elif jq -e .behind "$W/out" >/dev/null; then
    code=4 said="not what a build gives: make link"
  fi
  echo "settings: $said$(jq -r '(.drops | select(. != [])
      | "; a build would drop: " + join(", ")),
    (.notes[] | "; " + .)' "$W/out" | tr -d '\n')"
  jq -r '.missing[] | "  missing   " + .' "$W/out"; rows
  return "$code"
}

cmd_start() {
  local out
  [ ! -L "$ACTIVE" ] || return 0
  [ -e "$BUILT" ] || [ -e "$SAVED/first.json" ] || return 0
  out="$( (cmd_status) 2>&1)" || true; out="${out%%$'\n'*}"
  [ "$out" = "settings: up to date" ] || echo "⚠️  $out"
}

# ── undo: nothing below needs more than a backup ──
choose() {
  compute; still "$ACTIVE" "$W/active"
  stage private "$W/new-private"; take_private
}

take_in() {   # what the interface chose; a failure is said, undo goes on
  # A subshell: a die inside ends the take-in, not the undo.
  ! jq_works || { (choose) && return 0; }
  rm -f "$W/out"
  echo "settings: choices of the interface not taken in, the restore goes on"
}

in_backups() {   # <file>: the same content is already kept
  local f
  for f in "$SAVED"/first.json "$SAVED"/[0-9]*.json; do
    if [ -f "$f" ] && cmp -s "$1" "$f"; then return 0; fi
  done
  return 1
}

keep_raw() {   # an unchecked file never takes a number
  dup "$W/kept" "$W/raw"
  put "$W/raw" "$SAVED/unreadable.txt"
  echo "settings: the file replaced is kept in $SAVED/unreadable.txt"
}

keep_link() {   # no copy can be made: a second name keeps the content
  { ln -f "$ACTIVE" "$SAVED/unreadable.txt" \
    && chmod 600 "$SAVED/unreadable.txt"; } \
    || die "$ACTIVE cannot be kept, nothing changed"
  echo "settings: the file replaced is kept in $SAVED/unreadable.txt"
}

keep_current() {   # what undo replaces
  [ -e "$ACTIVE" ] || return 0
  mkdir -p "$SAVED"; chmod 700 "$SAVED"
  if ! { cp "$ACTIVE" "$W/kept" && cmp -s "$ACTIVE" "$W/kept"; } 2>/dev/null
  then rm -f "$W/kept"; keep_link
  elif jq_works && is_json "$W/kept"; then number "$W/kept"; NUMBERED=1
  else in_backups "$W/kept" || keep_raw; fi
}

# The personal places of the restored file, or no reference at all: with more,
# a key added by hand would pass for the tool's own.
set_reference() {
  if jq_works && jq -n --arg mode reference --arg new false \
    --slurpfile a "$W/back" --slurpfile b /dev/null --slurpfile p /dev/null \
    --slurpfile r /dev/null -f "$LIB/settings-build.jq" > "$W/seen" \
    && is_json "$W/seen"; then put "$W/seen" "$BUILT"
  else rm -f "$BUILT"; fi
}

restore() {   # <the backup it comes from>
  [ ! -e "$W/kept" ] || still "$ACTIVE" "$W/kept"
  set_reference   # first: a cut in between must not read as choices
  mv -f "$W/back" "$ACTIVE" || die "cannot replace $ACTIVE"
  echo "settings: $1 is back in $ACTIVE"
}

say_link() {
  local keys=""
  [ ! -s "$W/out" ] || keys="$(jq -r --slurpfile l "$REPO/settings.json" '
    .target as $t | [.private | keys[] | select($t[.] != $l[0][.])]
    | join(", ")' "$W/out")" || keys=""
  echo "settings: $ACTIVE is the link again"
  [ -z "$keys" ] || [ -z "$NUMBERED" ] || printf '%s\n' \
    "  no longer applied: $keys. To put back:" \
    "  cp '$(last_backup)' '$REPO/settings.json'"
}

back_to_link() {
  { ln -s "$REPO/settings.json" "$W/link" && mv -f "$W/link" "$ACTIVE"; } \
    || die "cannot replace $ACTIVE"
  say_link
}

cmd_undo() {
  local from="$SAVED/first.json" first="${1:-}"
  NUMBERED=""
  [ -e "$from" ] || die "nothing to undo"
  [ "$first" = --first ] || from="$(last_backup)"
  dup "$from" "$W/back"
  ! jq_works || is_json "$W/back" || die "$from is not valid JSON"
  take_in; keep_current
  if [ "$first" = --first ] && [ -L "$SAVED/first.link" ]; then back_to_link
  else restore "$from"; fi
}

verb="${1:-build}"
case "$verb:${2:-}" in
  undo:|undo:--first) ;;
  build:*|status:*|start:*)
    command -v jq >/dev/null 2>&1 || die "jq is required" ;;
  *) die "usage: settings-build.sh build | status | start | undo [--first]" ;;
esac
case "$verb" in
  build|undo) W="$(mktemp -d "$DIR/.settings-build.XXXXXX")" ;;
  *) W="$(mktemp -d "${TMPDIR:-/tmp}/settings.XXXXXX")" ;;
esac || die "no temporary folder"
trap 'rm -rf "$W"' EXIT
"cmd_$verb" "${2:-}"
