#!/usr/bin/env bash
# lib/settings-build.sh: ~/.claude/settings.json = the shared base of the last
# commit + ~/.claude/settings.personal.json + the keys that wait for a
# decision. This file holds the verbs; lib/settings-files.sh the files.
#   build    take in what the interface chose, then rebuild the active file;
#            --keep NAME, --drop NAME decide a key it carries; --first: the
#            word the first build of an existing configuration waits for
#   preview  what that build would do, in plain words; writes a digest of
#            what it read, and a build stops once if that moved since
#   status   what a build would do, by key name; start: its line in the words
#            of make doctor, or nothing, an ordinary one once per content
#   undo     put the last backup back; --first: the very first state. Needs a
#            backup only: a choice that cannot be taken in is said and passed
# Exit: 0 up to date · 1 refused · 3 protection · 5 a key waits · 4 other.
# build, preview: 0, 1 (nothing written), 5 (something still waits).
# build: 6, the first build of this machine waits, nothing written.
# build, undo: one at a time, behind a lock (lib/settings-files.sh).
# shortcut: Claude Code takes no lock, the files are compared again just before
# each replace (a write in that instant is lost). Upgrade: its lock, if any.
set -euo pipefail
unset GIT_DIR GIT_WORK_TREE
umask 077
LIB="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(dirname "$LIB")"
DIR="$HOME/.claude"; ACTIVE="$DIR/settings.json"
PRIVATE="$DIR/settings.personal.json"; BUILT="$DIR/settings.built.json"
SAVED="$DIR/settings-backups"; LOCK="$DIR/settings-build.lock"
# shellcheck source=lib/settings-files.sh
. "$LIB/settings-files.sh"
die() { echo "settings: ${WHY:-}$*" >&2; exit 1; }
# By what it prints: a jq that says nothing and exits 0 does not work.
jq_works() { [ "$(jq -n 1 2>/dev/null)" = 1 ]; }
is_json() { jq -es 'length == 1 and (.[0] | type) == "object"' "$1" \
  >/dev/null 2>&1 && strict_json "$1"; }

read_base() {   # a repository answers with its last commit, or nothing does
  if [ -e "$REPO/.git" ]; then
    git -C "$REPO" show HEAD:./settings.json > "$W/base" \
      || die "git gave no settings.json, nothing written"
  else dup "$REPO/settings.json" "$W/base"; fi
  is_json "$W/base" || die "the base is not a valid JSON object"
}

# The reference: the base for a link to the shared file, else the last result.
read_all() {
  [ ! -L "$PRIVATE" ] || die "$PRIVATE is a link, a build would replace it"
  read_base
  read_file "$PRIVATE" "$W/private"
  read_file "$ACTIVE" "$W/active"
  read_file "$BUILT" "$W/ref"
  if [ ! -L "$ACTIVE" ]; then LINKED=false
  elif [ "$ACTIVE" -ef "$REPO/settings.json" ]; then LINKED=shared
  else LINKED=other; fi
  if [ "$LINKED" = shared ]; then dup "$W/base" "$W/ref"
  elif [ "$LINKED" = other ] || [ ! -e "$ACTIVE" ] || [ ! -e "$BUILT" ]; then
    NEW=true; echo '{}' > "$W/ref"
  fi
}

# What the first login leaves, or nothing of the person: a new machine. Only a
# clear "true" says so.
new_content() {
  local plain=true
  [ ! -L "$ACTIVE" ] || plain=false
  [ "$(jq -n -L "$LIB" --argjson plain "$plain" --slurpfile a "$W/active" \
    --slurpfile b "$W/base" 'include "settings-report";
    $a[0] as $a | $a == {} or ($a | canon) == ($b[0] | canon)
      or ($plain and ($a | keys) == ["theme"])')" = true ]
}

# The word is given by a plain file that holds 1, and by nothing else.
migrated() {
  [ -f "$SAVED/migrated" ] && [ ! -L "$SAVED/migrated" ] \
    && [ "$(recall migrated)" = 1 ]
}

# The first build of an existing configuration waits for it. Without any note
# the content judges; any other note, "undone" included, waits.
first_waits() {
  [ -e "$ACTIVE" ] && ! migrated || return 1
  [ -e "$SAVED/migrated" ] || [ -L "$SAVED/migrated" ] || ! new_content
}

compute() {
  rm -f "$W/history"
  read_all
  # What the printed commands carry while it waits.
  WAITS=""; ! first_waits || WAITS=" --first"
  judge /dev/null
  # The history is read only when something is unknown, and before a flag is
  # refused: it may be what makes the name one that waits. Not read: false.
  # Only a clear "false" skips it.
  if [ "$(jq -r '.history == true' "$W/out")" != false ]; then
    past_bases "$W/history" || echo false > "$W/history"
    judge "$W/history"
  fi
  verdict
  case "$SAID" in
    refused) die "$PRIVATE holds what it may not:" \
      "$(jq -r '.refused | join(", ")' "$W/out")" ;;
    bad) die "$(jq -r .bad "$W/out")" ;;
    broken) die "a refusal would be lost" ;;
  esac
}

verdict() {
  SAID="$(jq -r 'if .refused then "refused" elif .bad then "bad"
    elif .broken != [] then "broken" else "" end' "$W/out")"
}

# <mode> <base> <active> <reference> <past bases>
filter() {
  local private=/dev/null
  [ "$1" = reference ] || private="$W/private"
  jq -n -L "$LIB" --arg mode "$1" --arg new "$NEW" --arg linked "$LINKED" \
    --arg self "$LIB/settings-build.sh" --arg first "$WAITS" \
    --slurpfile b "$2" \
    --slurpfile p "$private" --slurpfile a "$3" --slurpfile r "$4" \
    --slurpfile h "$5" --slurpfile f "$FLAGS" -f "$LIB/settings-build.jq"
}

sift() {   # <file> <base> <last result>: the file minus what none of them knows
  filter reference "$2" "$1" "$3" /dev/null
}

judge() {   # <past bases>: the comparison, in $W/out
  { filter "$MODE" "$W/base" "$W/active" "$W/ref" "$1" > "$W/out" \
      && is_json "$W/out"; } || die "comparison failed"
}

# Every settings.json the history of the base holds, one that is no JSON left
# out. Non-zero: it was not read. A cut one is not read, nor one with a version
# git cannot give, and without a repository there is none to read.
# --full-history: a side branch whose change a merge left out counts too.
# -m, each merge against each parent: what only its resolution held counts.
# --root: the first commit counts whatever log.showRoot says.
past_bases() {
  [ -e "$REPO/.git" ] || return 1
  [ "$(git -C "$REPO" rev-parse --is-shallow-repository)" = false ] || return 1
  git -C "$REPO" -c log.diffMerges=separate log -m --root --full-history \
    --diff-filter=d --format='%H:settings.json' -- settings.json \
    | awk '!seen[$0]++' | git -C "$REPO" cat-file --batch=$'\001' \
    | jq -Rs 'if any(split("\n")[]; endswith(":settings.json missing")) then []
        else [split("\u0001\n")[] | fromjson? | objects] end' > "$1" \
    && [ "$(jq 'length > 0' "$1")" = true ]
}

say_unread() {   # after a compute: the history was asked for and not read
  ! grep -qx false "$W/history" 2>/dev/null \
    || echo "settings: the history of the base was not read"
}

# Judged by what jq prints too: what replaces the active file is one object
# with every refusal, question and hook event of the base, no wrong type and no
# null for a plugin or a preference.
sound_result() {   # <staged result>
  local said
  said="$(jq -rs -L "$LIB" --slurpfile b "$W/base" '
    include "settings-report";
    def gap($k): ($b[0].permissions[$k] // [])
      - (.[0].permissions[$k] // []);
    if length == 1 and (.[0] | type) == "object"
      and (.[0] | misfits) == [] and gap("deny") == [] and gap("ask") == []
      and (.[0] | [places[] as $k | getpath($k)] | all(. != null))
      and ($b[0].hooks // {} | keys) - (.[0].hooks // {} | keys) == []
    then "sound" else empty end' "$1")" || said=""
  [ "$said" = sound ] || die "the result does not hold the refusals of the" \
    "base, or holds a wrong type, nothing written"
}

# <rows | after>: what a build settles is not said once it has run.
rows() { jq -r ".$1[]" "$W/out" | sed 's/^\([^ ]\)/  \1/'; }
waiting() { [ "$(jq '.waiting | length' "$W/out")" != 0 ]; }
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
  echo "settings: $ACTIVE rebuilt"; rows after
}

keep_active() {   # nothing to rebuild: only the choices are recorded
  # A decision, or an entry that leaves the private file: backed up first.
  if [ -s "$FLAGS" ] || [ -e "$W/left" ] || [ -e "$W/ignored" ]
  then back_up; fi
  if [ "$(jq . "$W/private")" != "$(jq . "$W/new-private")" ]; then
    echo "settings: choices of the interface taken in"; rows after
  elif waiting; then
    echo "settings: waiting for your decision"; rows after
  elif [ "$(jq -r .code "$W/out")" = 3 ]; then
    echo "settings: not applied"; rows after
  else jq -r '.after[] | select(startswith("  ignored   "))' "$W/out"
  fi
  take_private; chmod 600 "$ACTIVE"
  put "$W/new-built" "$BUILT"
}

# <whether the private file is about to lose an entry> <whether the active file
# has no room for it>: then the file is backed up as it is, too. <whether a
# wrong value leaves the private file>
stage_left() {
  [ "$1" != true ] || stage left "$W/left"
  [ "$2" != true ] || : > "$W/odd"
  [ "$3" != true ] || stage ignored "$W/ignored"
}

show_preview() {   # printed, then what it read is remembered
  jq -r '.preview[]' "$W/out"
  say_unread
  remember "$(digest)" previewed \
    || echo "settings: preview not recorded in $SAVED: a build will not stop" \
      "on a change"
  [ -z "$WAITS" ] || printf 'settings: to apply it: bash %q build --first\n' \
    "$LIB/settings-build.sh"
}

say_waits() {
  local self
  self="$(printf %q "$LIB/settings-build.sh")"
  echo "settings: the first build on this machine waits for your decision"
  echo "  see what it would change: bash $self preview"
  echo "  then apply it: bash $self build --first (add your --keep and --drop)"
  echo "  nothing has changed"
}

show_first() {
  echo "settings: no preview of today shows this content, here it is"
  MODE=preview; compute; show_preview
  echo "settings: nothing written, run it again to apply"
}

cmd_preview() {
  MODE=preview; WHY="a build would be refused: "
  plain_saved
  compute
  show_preview
  ! waiting || return 5
}

held_back() {   # what a preview of the day read has moved: it is shown again
  echo "settings: what the preview read has changed since, nothing written"
  MODE=preview; compute; show_preview
}

# What was said or shown before is said again after a build or an undo.
forget_state() { forget previewed; forget said; forget redo; }

cmd_build() {
  local behind left odd ignored
  take_lock; plain_saved; sweep
  compute
  if [ -n "$WAITS" ]; then
    [ -n "$FIRST" ] || { say_waits; return 6; }
    if ! previewed_today; then show_first; return 1; fi
  fi
  if stale_preview; then held_back; return 1; fi
  stage private "$W/new-private"; stage target "$W/new-active"
  sound_result "$W/new-active"
  stage built "$W/new-built"; still "$ACTIVE" "$W/active"
  tighten
  read -r behind left odd ignored <<<"$(jq -r \
    '"\(.behind) \(.left != null) \(.odd) \(.ignored != null)"' "$W/out")"
  stage_left "$left" "$odd" "$ignored"
  # Anything but a clear "false" rebuilds: the staged file is checked.
  if [ -L "$ACTIVE" ] || [ "$behind" != false ]; then rebuild
  else keep_active; fi
  say_unread
  forget_state
  note_migrated
  ! waiting || return 5
}

# Written once a build has gone through: the next one asks nothing.
note_migrated() {
  remember 1 migrated || echo "settings: $SAVED/migrated not written: the" \
    "next build waits again"
}

cmd_status() {
  compute
  jq -r '"settings: " + .head' "$W/out"
  rows rows
  say_unread
  return "$(jq -r .code "$W/out")"
}

# <line>: an ordinary message, silent while it and the values it speaks of are
# the same; only their digest is kept.
once() {
  local now
  now="$({ printf '%s\n' "$1"; jq -cS .spoken "$W/out"; } | cksum)"
  [ "$(recall said)" != "$now" ] || return 0
  echo "⚠️  $1"
  # Not kept: it is said again next time.
  remember "$now" said || true
}

said() { echo "settings: $(jq -r .said "$W/out")"; }

cmd_start() {
  local out code=0
  # No link, no private file, no backups folder, no last result: a machine
  # the tool has not touched.
  [ -L "$ACTIVE" ] || [ -e "$BUILT" ] || [ -e "$PRIVATE" ] \
    || [ -e "$SAVED" ] || return 0
  out="$( (cmd_status) 2>&1)" || code=$?
  out="${out%%$'\n'*}"
  case "$code" in
    0) forget said ;;
    3) echo "⚠️  $(said)" ;;
    4|5) once "$(said)" ;;
    1) echo "⚠️  settings: invalid configuration: ${out#settings: }" ;;
    *) echo "⚠️  $out" ;;
  esac
}

# ── undo: nothing below needs more than a backup ──
choose() {
  local part
  compute; still "$ACTIVE" "$W/active"
  stage private "$W/new-private"
  for part in ignored left; do
    jq -e ".$part" "$W/out" >/dev/null || continue
    stage "$part" "$W/$part"
    mkdir -p "$SAVED"; chmod 700 "$SAVED"; number "$W/$part"
  done
  take_private
}

take_in() {   # what the interface chose; a failure is said, undo goes on
  # A subshell: a die inside ends the take-in, not the undo.
  ! jq_works || { (choose) && return 0; }
  rm -f "$W/out"
  echo "settings: choices of the interface not taken in, the restore goes on"
}

# The entries of the private file the link's file does not give; with "all",
# the carried keys too.
lost_names() {
  jq -r -L "$LIB" --arg all "$1" --slurpfile l "$REPO/settings.json" '
    include "settings-report"; .target as $t | .private as $p | .carried as $c
    | [(.private | del(.keep) | keys[] | {k: [.], n: .}),
      (($p | kept)[] as $k | {k: $k, n: place_name($p.keep; $k)})]
    | map(select(.k as $k | ($t | getpath($k)) != ($l[0] | getpath($k)))
      | .n) + (if $all == "all" then $c else [] end)
    | join(", ")' "$W/out"
}

by_hand() {   # carried keys or a secret never go into the tracked file
  local keys
  keys="$(lost_names all)" || keys=""
  [ -n "$keys" ] || return 0
  printf '  no longer applied: %s.\n' "$keys"
  echo "  Set them again by hand: the backup holds keys or a secret that" \
    "must not enter $REPO/settings.json"
}

say_link() {
  local keys=""
  echo "settings: $ACTIVE is the link again"
  [ -s "$W/out" ] || return 0
  # Without a copy of what was there, there is no command to give.
  if [ -n "$NUMBERED" ] && ! jq -e .clean "$W/out" >/dev/null
  then by_hand; return 0; fi
  keys="$(lost_names private)" || keys=""
  [ -n "$keys" ] || return 0
  [ -n "$NUMBERED" ] \
    || { echo "  no longer applied: $keys."; return 0; }
  printf '  no longer applied: %s. To put back:\n' "$keys"
  printf '  cp %q %q\n' "$(last_backup)" "$REPO/settings.json"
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
  [ "${1:-}" = --first ] || ! returned || return 0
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

# The link, or what first.json holds: the next build asks again.
first_state() { [ -L "$ACTIVE" ] || cmp -s "$ACTIVE" "$SAVED/first.json"; }

# What cannot be written over is removed first. A note that stays, and is no
# plain 1, makes the next build wait all the same.
take_back() {
  remember undone migrated && return 0
  forget migrated
  remember undone migrated || true
}

settled() {   # after a restore
  forget_state
  ! first_state || take_back
  offer_back
  say_protections
  say_types
}

cmd_undo() {
  local from before first="${1:-}"
  NUMBERED=""
  take_lock; plain_saved
  from="$(pick "$first")"
  fetch "$from"
  take_in
  before="$(last_backup)"; keep_current
  [ "$(last_backup)" = "$before" ] || NUMBERED=1
  if [ "$first" = --first ] && [ -L "$SAVED/first.link" ]; then
    if linkable; then back_to_link; settled; return 0; fi
    unlinked
  fi
  restore "$from"
  settled
}

add_flag() {   # <--keep | --drop> <name>
  jq -n --arg o "${1#--}" --arg n "$2" '[$o, $n]' >> "$W/flags" \
    || die "cannot write in $DIR"
}

read_flags() {   # [--first] [--keep NAME | --drop NAME]…
  while [ "$#" -gt 0 ]; do
    case "$1:$#" in --keep:1|--drop:1) die "$usage" ;; esac
    case "$1" in --keep|--drop) add_flag "$1" "$2"; shift 2 ;;
      --first) [ "$verb" = build ] || die "$usage"; FIRST=1; shift ;;
      *) die "$usage" ;;
    esac
  done
  FLAGS="$W/flags"
}

verb="${1:-build}"
[ "$#" -eq 0 ] || shift
usage="usage: settings-build.sh build [--first] | preview, both with"
usage="$usage [--keep NAME] [--drop NAME] | status | start | undo [--first]"
case "$verb:$#:${1:-}" in
  undo:0:|undo:1:--first) ;;
  build:*|preview:*|status:0:|start:0:)
    jq_works || die "jq is required, and it has to answer: nothing written" ;;
  *) die "$usage" ;;
esac
case "$verb" in
  build|undo) W="$(mktemp -d "$DIR/.settings-build.XXXXXX")" ;;
  *) W="$(mktemp -d "${TMPDIR:-/tmp}/settings.XXXXXX")" ;;
esac || die "no temporary folder"
trap 'release; rm -rf "$W"' EXIT
NEW=false; LINKED=false; FLAGS=/dev/null; MODE=build; WHY=""; WAITS=""; FIRST=""
case "$verb" in
  build|preview) : > "$W/flags"; read_flags "$@"; "cmd_$verb" ;;
  *) "cmd_$verb" "${1:-}" ;;
esac
