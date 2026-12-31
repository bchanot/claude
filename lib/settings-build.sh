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

# Through a link the backups would not be found again, and other files of the
# folder it points at would have their rights changed.
plain_saved() {
  [ ! -L "$SAVED" ] \
    || die "$SAVED is a link: backups need a plain folder, nothing written"
}

last_backup() {
  [ -d "$SAVED" ] || return 0
  find "$SAVED" -name '[0-9][0-9][0-9][0-9][0-9][0-9].json' | sort | tail -n 1
}

ref_of() { printf '%s\n' "${1%.json}.ref.json"; }

twin() {   # <file>: the backup that holds the same content
  local f
  for f in "$SAVED"/first.json "$SAVED"/[0-9][0-9][0-9][0-9][0-9][0-9].json; do
    if [ -f "$f" ] && cmp -s "$1" "$f"; then echo "$f"; return 0; fi
  done
  return 1
}

sift() {   # <file> <base> <last result>: the file minus what none of them knows
  jq -n --arg mode reference --arg new false --slurpfile a "$1" \
    --slurpfile b "$2" --slurpfile r "$3" --slurpfile p /dev/null \
    -f "$LIB/settings-build.jq"
}

# <checked file> <out>: its reference, fixed now. None can be made: non-zero.
make_ref() {
  local base="$W/base" last="$W/ref" old
  [ -s "$base" ] || base=/dev/null
  [ -s "$last" ] || last="$BUILT"
  [ -s "$last" ] || last=/dev/null
  # With jq the filter judges: a last result written by a cut build may hold
  # what nothing else knows.
  if jq_works && sift "$1" "$base" "$last" > "$2" && is_json "$2"
  then return 0; fi
  if cmp -s "$1" "$BUILT"; then dup "$1" "$2"; return 0; fi
  old="$(twin "$1")" && [ -f "$(ref_of "$old")" ] && dup "$(ref_of "$old")" "$2"
}

tighten() {   # rights of what is kept, even where someone widened them
  local f
  [ -d "$SAVED" ] || return 0
  chmod 700 "$SAVED"
  for f in "$SAVED"/*.json "$SAVED"/unchecked-*; do
    if [ -f "$f" ] && [ ! -L "$f" ]; then chmod 600 "$f"; fi
  done
}

keep_as() {   # <checked file> <backup>: the reference first, then the content
  if make_ref "$1" "$W/next-ref"; then put "$W/next-ref" "$(ref_of "$2")"
  else rm -f "$(ref_of "$2")"; fi
  dup "$1" "$W/next"; put "$W/next" "$2"
}

rotate() {   # ten numbered backups, each with its reference
  local old
  find "$SAVED" -name '[0-9][0-9][0-9][0-9][0-9][0-9].json' | sort -r \
    | tail -n +11 | while IFS= read -r old; do
      rm -f "$old" "$(ref_of "$old")"
    done
}

number() {   # <checked file>: the next numbered backup
  local last
  last="$(basename "$(last_backup)" .json)"
  keep_as "$1" "$SAVED/$(printf '%06d' $((10#${last:-0} + 1))).json"
  rotate
}

# first.link says that the first content was read through the link.
back_up() {
  mkdir -p "$SAVED"; chmod 700 "$SAVED"
  if [ -e "$ACTIVE" ]; then dup "$W/active" "$W/saved"
  else dup "$W/base" "$W/saved"; fi
  if [ ! -e "$SAVED/first.json" ]; then
    rm -f "$SAVED/first.link"
    if [ "$ACTIVE" -ef "$REPO/settings.json" ] \
      || { [ ! -e "$ACTIVE" ] && [ ! -L "$ACTIVE" ]; }; then
      ln -s "$REPO/settings.json" "$SAVED/first.link"
    fi
    keep_as "$W/saved" "$SAVED/first.json"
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

write_seen() {   # the reference of the backup just made, else the content
  local ref
  ref="$(ref_of "$(last_backup)")"
  [ -e "$ref" ] || ref="$W/active"
  dup "$ref" "$W/seen"; put "$W/seen" "$BUILT"
}

rebuild() {
  back_up
  take_private
  # Without a last result, a choice made after a cut would not be seen.
  [ -e "$BUILT" ] || write_seen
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

# What a killed run left: its own flat folders, an hour old. No recursion.
sweep() {
  local d
  for d in "$DIR"/.settings-build.??????; do
    [ -d "$d" ] && [ ! -L "$d" ] && [ -O "$d" ] || continue
    [ -n "$(find "$d" -prune -mmin +60)" ] || continue
    { rm -f "$d"/* && rmdir "$d"; } 2>/dev/null || true
  done
}

cmd_build() {
  plain_saved; sweep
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

next_unchecked() {
  local n=1
  while [ -e "$SAVED/unchecked-$n" ] || [ -L "$SAVED/unchecked-$n" ]
  do n=$((n + 1)); done
  echo "$SAVED/unchecked-$n"
}

# A second name, never a new copy: it needs no space, and overwrites nothing.
keep_unchecked() {   # <file>
  local to
  to="$(next_unchecked)"
  { ln "$1" "$to" && chmod 600 "$to"; } \
    || die "$ACTIVE cannot be kept, nothing replaced"
  echo "settings: the file replaced is kept in $to"
}

checked() {   # <file>: the tool wrote it, or it can be read as settings
  cmp -s "$1" "$BUILT" || twin "$1" >/dev/null \
    || { jq_works && is_json "$1"; }
}

keep_current() {   # what undo replaces
  [ -e "$ACTIVE" ] || return 0
  mkdir -p "$SAVED"; chmod 700 "$SAVED"
  if ! { cp "$ACTIVE" "$W/kept" && cmp -s "$ACTIVE" "$W/kept"; } 2>/dev/null
  then
    rm -f "$W/kept"
    [ ! -L "$ACTIVE" ] \
      || die "$ACTIVE is a link that cannot be copied, nothing replaced"
    keep_unchecked "$ACTIVE"
  elif checked "$W/kept"; then number "$W/kept"; NUMBERED=1
  else keep_unchecked "$W/kept"; fi
}

fetch() {   # <backup>: it and its reference, checked when that can be
  local ref
  ref="$(ref_of "$1")"
  dup "$1" "$W/back"
  ! jq_works || is_json "$W/back" || die "$1 is not valid JSON"
  [ -e "$ref" ] || return 0
  if { cp "$ref" "$W/back-ref" && cmp -s "$ref" "$W/back-ref"; } 2>/dev/null \
    && { ! jq_works || is_json "$W/back-ref"; }; then return 0; fi
  rm -f "$W/back-ref"
  echo "settings: $ref cannot be read, left out: the next build asks anew"
}

unmoved() {   # the file about to be replaced is the one that was kept
  [ ! -e "$W/kept" ] || still "$ACTIVE" "$W/kept"
}

restore() {   # <the backup it comes from>
  unmoved
  # The reference first: a cut in between must not read as choices. Without
  # one, the next build asks anew, which hides nothing.
  if [ -e "$W/back-ref" ]; then put "$W/back-ref" "$BUILT"
  else rm -f "$BUILT"; fi
  mv -f "$W/back" "$ACTIVE" || die "cannot replace $ACTIVE"
  echo "settings: $1 is back in $ACTIVE"
}

say_link() {
  local keys=""
  [ ! -s "$W/out" ] || keys="$(jq -r --slurpfile l "$REPO/settings.json" '
    .target as $t | [.private | keys[] | select($t[.] != $l[0][.])]
    | join(", ")' "$W/out")" || keys=""
  echo "settings: $ACTIVE is the link again"
  [ -n "$keys" ] || return 0
  # Without a copy of what was there, there is no command to give.
  [ -n "$NUMBERED" ] \
    || { echo "  no longer applied: $keys."; return 0; }
  printf '  no longer applied: %s. To put back:\n' "$keys"
  printf '  cp %q %q\n' "$(last_backup)" "$REPO/settings.json"
}

linkable() {   # the repository's file can be read as settings
  local to="$REPO/settings.json"
  [ -f "$to" ] || return 1
  if jq_works; then is_json "$to"
  else cmp -s "$to" "$BUILT" || twin "$to" >/dev/null; fi
}

back_to_link() {
  ln -s "$REPO/settings.json" "$W/link" || die "cannot replace $ACTIVE"
  unmoved
  mv -f "$W/link" "$ACTIVE" || die "cannot replace $ACTIVE"
  say_link
}

unlinked() {   # why undo --first gave a copy where the link was
  local why="not readable as settings"
  jq_works || [ ! -f "$REPO/settings.json" ] \
    || why="cannot be checked as settings"
  echo "settings: no link to $REPO/settings.json, $why"
}

pick() {   # [--first]: the backup asked for, or why there is none
  local first="$SAVED/first.json" last
  last="$(last_backup)"
  [ -e "$first" ] || [ -n "$last" ] || die "nothing to undo"
  if [ "${1:-}" = --first ]; then
    [ -e "$first" ] || die "$first is missing; numbered backups are in $SAVED"
    echo "$first"
  else
    [ -n "$last" ] || die "no numbered backup: undo --first puts $first back"
    echo "$last"
  fi
}

cmd_undo() {
  local from first="${1:-}"
  NUMBERED=""
  plain_saved
  from="$(pick "$first")"
  fetch "$from"
  take_in; keep_current
  if [ "$first" = --first ] && [ -L "$SAVED/first.link" ]; then
    if linkable; then back_to_link; return 0; fi
    unlinked
  fi
  restore "$from"
}

verb="${1:-build}"
usage="usage: settings-build.sh build | status | start | undo [--first]"
[ "$#" -le 2 ] || die "$usage"
case "$verb:${2:-}" in
  undo:|undo:--first) ;;
  build:|status:|start:)
    command -v jq >/dev/null 2>&1 || die "jq is required" ;;
  *) die "$usage" ;;
esac
case "$verb" in
  build|undo) W="$(mktemp -d "$DIR/.settings-build.XXXXXX")" ;;
  *) W="$(mktemp -d "${TMPDIR:-/tmp}/settings.XXXXXX")" ;;
esac || die "no temporary folder"
trap 'rm -rf "$W"' EXIT
"cmd_$verb" "${2:-}"
