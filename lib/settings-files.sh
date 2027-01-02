# shellcheck shell=bash
# lib/settings-files.sh: the lock, the files, their renames and their backups.
# Sourced by lib/settings-build.sh, which sets the paths and holds jq's
# verdicts (sift), and by link.sh for judge_base: functions only.

# The lock is a link whose text is the holder's process number: made in one
# step, so there is never one without its holder.
locked_by() { [ "$(readlink "$1" 2>/dev/null)" = "$2" ]; }

# A folder in the way would take the link inside itself.
new_lock() {   # <path>
  [ ! -d "$1" ] && ln -sn "$$" "$1" 2>/dev/null && locked_by "$1" "$$"
}

# kill cannot reach the process of another account, ps sees it.
alive() { kill -0 "$1" 2>/dev/null || ps -p "$1" >/dev/null 2>&1; }

busy() {   # <holder>
  die "another build or undo is running (process $1), nothing written:" \
    "run it again when it has ended. If process $1 is no build or undo," \
    "remove $LOCK"
}

stuck() {   # <what is in the way…>
  die "nothing written: $* cannot be taken over. Run it again; if that" \
    "stays, see that no build or undo runs, then remove what is named"
}

moved() {
  die "the lock changed while it was taken, nothing written: run it again"
}

# No holder to read after every try: released each time, or no write at all.
no_holder() {
  ! ln -s "$$" "$W/probe" 2>/dev/null || moved
  die "cannot write in $DIR, nothing written"
}

# A try that meets a lock just released is made again.
take_lock() {
  local held=""
  for _ in 1 2 3; do
    ! new_lock "$LOCK" || return 0
    held="$(readlink "$LOCK" 2>/dev/null)" || held=""
    [ -z "$held" ] || break
    [ ! -e "$LOCK" ] || [ -L "$LOCK" ] || stuck "$LOCK"
  done
  [ -n "$held" ] || no_holder
  case "$held" in 0*|*[!0-9]*) stuck "$LOCK" ;; esac
  [ ! -d "$LOCK" ] || stuck "$LOCK"
  ! alive "$held" || busy "$held"
  take_over "$held"
}

# One run only replaces the lock of a dead holder: the one that made the claim,
# and still reads that number once it has it.
take_over() {   # <dead holder>
  local claim="$LOCK.$1" mine=false
  new_lock "$claim" || stuck "$LOCK, claimed by $claim,"
  if locked_by "$LOCK" "$1" && ln -s "$$" "$W/lock" \
    && mv -f "$W/lock" "$LOCK" && locked_by "$LOCK" "$$"
  then mine=true; fi
  rm -f "$claim"
  [ "$mine" = true ] || moved
}

release() {   # only what holds this run's number
  local link
  for link in "$LOCK" "$LOCK".*; do
    ! locked_by "$link" "$$" || rm -f "$link"
  done
}

# A copy that was cut short may still report success.
dup() { { cp "$1" "$2" && cmp -s "$1" "$2"; } || die "cannot read or copy $1"; }

# jq reads numbers and words that strict JSON refuses (030, .5, nan), and
# Claude Code would drop the whole file for one. Cut at each quote: outside a
# string only punctuation, true, false, null and strict numbers may stand.
# One pass, for a file that jq has read.
strict_json() {   # <file>
  LC_ALL=C awk 'BEGIN { RS = "\""
      num = "^-?(0|[1-9][0-9]*)([.][0-9]+)?([eE][+-]?[0-9]+)?$" }
    inside { size = length($0); n = 0
      while (n < size && substr($0, size - n, 1) == "\\") n++
      if (n % 2 == 0) inside = 0
      next }
    { words = split($0, word, "[][{}:, \t\r\n]+")
      for (i = 1; i <= words; i++)
        if (word[i] != "" && word[i] !~ /^(true|false|null)$/ \
            && word[i] !~ num) exit 1
      inside = 1 }' "$1" 2>/dev/null
}

# By what it prints: a jq that says nothing and exits 0 does not work.
jq_works() { [ "$(jq -n 1 2>/dev/null)" = 1 ]; }
is_json() { jq -es 'length == 1 and (.[0] | type) == "object"' "$1" \
  >/dev/null 2>&1 && strict_json "$1"; }

# The one judge of a base, for the build and for link.sh: 0 usable; 1 unusable,
# and why is printed; 2 cannot say. The shape is closed by default; the types
# make it unusable on a clear answer only.
judge_base() {   # <file> <lib folder>
  local said
  [ "$(echo 1 | jq . 2>/dev/null)" = 1 ] || return 2
  is_json "$1" || { echo "the base is not a valid JSON object"; return 1; }
  said="$(jq -r -L "$2" 'include "settings-report";
    if wrong_places == [] then "sound" else "the base holds a wrong type: "
      + "\(wrong_list), nothing written" end' "$1" 2>/dev/null)" || return 2
  case "$said" in
    sound) return 0 ;;
    "the base "*) printf '%s\n' "$said"; return 1 ;;
  esac
  return 2
}

read_file() {   # <file> <copy>: a missing file reads as {}
  if [ -e "$1" ]; then dup "$1" "$2"
  else echo '{}' > "$2"; fi
  is_json "$2" || die "$1 is not a valid JSON object, nothing written"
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
  for f in "$SAVED"/*.json "$SAVED"/unchecked-* "$SAVED"/previewed \
    "$SAVED"/said "$SAVED"/redo "$SAVED"/migrated; do
    if [ -f "$f" ] && [ ! -L "$f" ]; then chmod 600 "$f"; fi
  done
}

# The small state: digests only, kept beside the backups.
# Of what was read, whatever the flags: an order that a build does not count
# does not count here either.
# A jq that fails gives none, and none is ever equal to one.
digest() {
  local seen
  seen="$(jq -cS -L "$LIB" 'include "settings-report"; canon' \
    "$W/base" "$W/private" "$W/active" "$W/ref")" && [ -n "$seen" ] \
    || return 0
  printf '%s\n' "$LINKED" "$seen" | cksum
}

unmoved_since() {   # <digest>: what the last preview read is what is there
  [ -n "$1" ] && [ "$(recall previewed)" = "$1" ]
}

# A note is a plain file or nothing: a named pipe would hang.
plain_note() { [ ! -L "$1" ] && { [ ! -e "$1" ] || [ -f "$1" ]; }; }

# A folder made read-only stays so: nothing is kept, and that is said. Nothing
# is written nor removed through a linked folder, nor through a linked file.
remember() {   # <digest> <name>
  [ ! -L "$SAVED" ] && plain_note "$SAVED/$2" \
    && { [ -d "$SAVED" ] || mkdir -p "$SAVED"; } 2>/dev/null \
    && { printf '%s\n' "$1" > "$SAVED/$2"; } 2>/dev/null \
    && chmod 600 "$SAVED/$2"
}

recall() { [ ! -f "$SAVED/$1" ] || cat "$SAVED/$1" 2>/dev/null || true; }

forget() { [ -L "$SAVED" ] || rm -f "$SAVED/$1" 2>/dev/null || true; }

of_today() {
  [ -f "$SAVED/previewed" ] \
    && [ -n "$(find "$SAVED/previewed" -mmin -1440 2>/dev/null)" ]
}

previewed_today() {   # a preview of the day read what is there now
  of_today && unmoved_since "$(digest)"
}

stale_preview() {   # a preview of the day, and what it read has moved since
  of_today && ! unmoved_since "$(digest)"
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
  # First, so that it is never the last one: it holds a wrong type.
  [ ! -e "$W/ignored" ] || number "$W/ignored"
  # A kept value about to leave the private file goes in the numbered one.
  [ ! -e "$W/odd" ] || number "$W/saved"
  [ ! -e "$W/left" ] || dup "$W/left" "$W/saved"
  number "$W/saved"
}

stage() {   # <key of the result> <staged file>
  { jq ".$1" "$W/out" > "$2" && [ -s "$2" ] && is_json "$2"; } \
    || die "cannot write in $DIR, or jq gave no $1: nothing written"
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
  UNCHECKED="$to"
  echo "settings: the file replaced is kept in $to"
}

# Without jq what is replaced cannot be checked, and may get no number: the
# last result is noted beside it, and the next undo takes both back.
note_last() {   # <reference of the unchecked file>
  if [ ! -e "$BUILT" ]; then rm -f "$1"; return 0; fi
  # Not dup: an undo goes on without this copy. An older reference must go.
  if { cp "$BUILT" "$W/next-ref" && cmp -s "$BUILT" "$W/next-ref"; } 2>/dev/null
  then put "$W/next-ref" "$1"; return 0; fi
  rm -f "$1"
  echo "settings: $BUILT cannot be copied, no reference is kept beside the" \
    "file replaced"
}

offer_back() {   # the next undo starts from what this one put aside
  [ -n "$UNCHECKED" ] && ! jq_works || return 0
  # Not noted: the path was said.
  remember "${UNCHECKED##*/}" redo || true
}

unverifiable() {   # <file put aside>
  die "$1 was put aside unchecked and jq is missing to check it: nothing" \
    "replaced. Install jq, then run the same undo: it checks that file and" \
    "puts it back if it reads as settings. Without jq: undo --first, and the" \
    "numbered backups are in $SAVED"
}

returned() {   # prints that file, when it is there and can be used
  local name to
  name="$(recall redo)"
  case "$name" in unchecked-*) ;; *) return 1 ;; esac
  case "${name#unchecked-}" in ''|*[!0-9]*) return 1 ;; esac
  to="$SAVED/$name"
  [ -f "$to" ] && [ ! -L "$to" ] && [ -r "$to" ] || return 1
  # Said on stderr: what this prints is its result.
  if jq_works; then is_json "$to" || { echo "settings: $to cannot be read as" \
    "settings, the last numbered backup is taken instead" >&2; return 1; }
  else checked "$to" || unverifiable "$to"; fi
  echo "$to"
}

checked() {   # <file>: the tool wrote it, or it can be read as settings
  cmp -s "$1" "$BUILT" || twin "$1" >/dev/null \
    || { jq_works && is_json "$1"; }
}

keep_current() {   # what undo replaces
  UNCHECKED=""
  [ -e "$ACTIVE" ] || return 0
  mkdir -p "$SAVED"; chmod 700 "$SAVED"
  if ! { cp "$ACTIVE" "$W/kept" && cmp -s "$ACTIVE" "$W/kept"; } 2>/dev/null
  then
    rm -f "$W/kept"
    [ ! -L "$ACTIVE" ] \
      || die "$ACTIVE is a link that cannot be copied, nothing replaced"
    keep_unchecked "$ACTIVE"
  elif checked "$W/kept"; then number "$W/kept"
  else keep_unchecked "$W/kept"; fi
  [ -z "$UNCHECKED" ] || jq_works || note_last "$(ref_of "$UNCHECKED")"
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

# What cannot be written over is removed first. A note that stays, and is no
# plain 1, makes the next build wait all the same.
take_back() {
  remember undone migrated && return 0
  forget migrated
  remember undone migrated || true
}

restore() {   # <the backup it comes from>
  unmoved
  # The reference first: a cut in between must not read as choices. Without
  # one, the next build asks anew, which hides nothing.
  if [ -e "$W/back-ref" ]; then put "$W/back-ref" "$BUILT"
  else rm -f "$BUILT"; fi
  # Noted before the rename: a kill in between still makes the next build wait.
  ! cmp -s "$W/back" "$SAVED/first.json" || take_back
  mv -f "$W/back" "$ACTIVE" || die "cannot replace $ACTIVE"
  echo "settings: $1 is back in $ACTIVE"
}

# Said by place and type, never by value; without jq it cannot be seen.
say_types() {
  local wrong
  jq_works || return 0
  wrong="$(jq -r -L "$LIB" 'include "settings-report"; wrong_list' \
    "$ACTIVE" 2>/dev/null)" || return 0
  [ -z "$wrong" ] || echo "settings: $ACTIVE holds a wrong type, $wrong:" \
    "Claude Code may load nothing of it"
}

protected() {   # the file put back is seen to hold the base's protections
  jq_works && (read_base) >/dev/null 2>&1 \
    && jq -en -L "$LIB" --slurpfile b "$W/base" --slurpfile a "$ACTIVE" \
      'include "settings-report"; $b[0] | missing($a[0]) == []' \
      >/dev/null 2>&1
}

say_protections() {   # without jq or Git it cannot be seen: said as a "may"
  protected || printf '%s %q status\n' \
    "settings: protections may be missing in $ACTIVE: check with bash" \
    "$LIB/settings-build.sh"
}

linkable() {   # the repository's file can be read as settings
  local to="$REPO/settings.json"
  [ -f "$to" ] || return 1
  if jq_works; then is_json "$to"
  else cmp -s "$to" "$BUILT" || twin "$to" >/dev/null; fi
}
