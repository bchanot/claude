#!/usr/bin/env bash
# lib/floor-guard.sh — diff-scoped detector of a quietly weakened quality bar.
#
#   bash ~/.claude/lib/floor-guard.sh <base-ref> [-- <pathspec>...]
#
# rc 0 = clean       no floor finding in the diff
#    2 = <n> finding(s), <m> waived
#    3 = usage error  (missing <base-ref>, or it does not resolve to a commit)
#        or no result (a pathspec git refuses, no temporary file, a file, a
#        folder, a diff, a list or the attributes of the base that cannot be
#        read or written, a diff cut inside a line, a list cut inside a name,
#        a parser that fails, a filter whose name cannot be turned off):
#        never read it as clean
# A parser the system kills keeps its own code (137 for one): never 0.
#
# WHY (BDR-100 class): "no weakened check in this diff" is exactly the kind
# of judgment an LLM verifier can miss, or be talked past one line at a time
# — a single added TS-ignore comment, a skipped test, a dropped assertion, a
# coverage threshold shaved by one point. This makes that judgment
# deterministic: grep the diff for the known ways a change quietly lowers
# the bar, same floor doctrine as gates.sh (contract oracles) and
# doctrine-citers.test.sh (citation census) — a mechanism, not a lesson.
#
# Adapted from addyosmani/agent-skills constraint-driven-development's
# "floor guard" to this repo's own gate model: `git diff` instead of a
# staged-diff assumption, wired into agents/verifier.md STEP 3 rather than a
# pre-commit hook.
#
# Scope: `git diff <merge-base of base-ref and HEAD>` — working tree included
# (uncommitted changes count) — restricted to <pathspec> when given. The
# merge-base, because a test added on a base that moved ahead is not a test
# this branch deleted. A test lost while merging the base into the branch is
# still seen: the merge-base is then the base's tip. No common commit, or
# several merge bases (any single one may predate a dropped test) →
# <base-ref> itself, every file included: nothing is lost, but a test added
# or renamed on the base since then reads as DELETED_TEST, a false alarm.
# Every ADDED line is classified into one of six kinds
# (full pattern tables below):
#   SUPPRESS       a checker-silencing comment added, any file
#   SKIP           a test disabled or isolated, test files only
#   DELETED_TEST   a whole test file removed
#   ASSERT_DROP    a test file's assertion-line count went down
#   STUB           a not-implemented marker added, any file
#   THRESHOLD_DOWN a numeric value lowered on the same key, config files only
#
# Waiver: an added line also carrying `floor-guard: allow <reason>` prints as
# WAIVED and does not count toward the finding total or the rc.
#
# The diff is read as content: the options of DIFF_OPTS overrule the attributes
# and settings that would take a line out of it or spoil a path or line number.
# A carriage return inside a line starts another piece of the same line.
#
# The text of a file goes from git to the parser through a pipe, never through
# a file: behind an encrypting filter the disk holds clear text. The last line
# of the pipe says the diff is whole; without it there is no result. The
# temporary files hold names, dates and object ids.
#
# Under a filter, working-tree-encoding or ident attribute git may store another
# text than the one that runs. Such a file of the diff is also read on disk,
# beside the text it had on the base, without starting a filter; what only the
# disk shows prints "on disk only, git stores other text", never a text of the
# file, never WAIVED.
#
# Still not seen, or reported in doubt:
# - behind a filter the old content is unknown: when such a file changes, its
#   old triggers come with the new ones; dropped assertions and lowered
#   thresholds between two versions both behind a filter are not seen
# - an attribute in force at `git add`, then taken away, on a file that `text`,
#   `eol` or core.autocrlf governs: git shows the text it kept, not the disk
# - what a filter strips or ident hides is on this disk only: a fresh worktree
#   holds none of it
# - a branch that only adds an attribute over a file of the base, whose stored
#   text does not change: no list of the diff names it, it is not read
# - a file whose stored text and attributes do not change is not read, whatever
#   its disk holds
# - a compiled file behind a filter can hold the text of a trigger: reported, no
#   line is left out for a NUL byte
# - an encoding outside the list of text encodings (UTF-7 and ISO-2022 among
#   them) is read as it is: the base as stored, so old triggers may come back,
#   and a loss between two versions stored as odd characters is not seen
# - from a subfolder: new files outside it are not listed, a new file gets no
#   attribute (its text is judged, and printed, as any other) and is taken for
#   its namesake at the root. Run it from the root
# - a mark moved from one test to another in the very change that puts an
#   encoding on the file: as many marks as before
# - a tracked file absent from the disk is named on stderr, not judged
# - a settings file, one giant line and the base text of a file behind a
#   filter, an encoding or ident are still held whole in memory, and so is
#   every line that holds a trigger word: memory grows with them
# - the memory of the machine (swap, crash dump) is not covered
# - a git that says success after giving only a part is seen when it stops
#   inside a line of the diff or inside a name of the two lists of files,
#   not otherwise
# - with a git before 2.40 the attributes of the base are unknown: a trigger
#   that only the disk shows can be missed
# - if the parser itself dies, a git still at work may leave the lock of our
#   copy of the index in the temporary folder: names, dates and ids, no text
# - behind a filter, a file changed on disk and not yet added is judged as the
#   disk holds it, its driver is never started: no waiver counts there, and the
#   lines the driver would have put back read as new. A date alone that moved
#   counts as a change. `git add` settles it.
# - what changes inside a submodule, even with diff.submodule=diff, which used
#   to show its lines here: showing them starts the submodule's own programs.
#   Only its commit is compared, `clean` says nothing of its content: run the
#   check inside the submodule too
# - a folder that cannot be entered at all: rc 3 names it, not the file inside
# - U+2028 / U+2029 are not cut; a UTF-16 test file git stores as such is not
#   read as text
# A compiled program is read too: it can raise a finding that has no line to
# carry a waiver.
set -uo pipefail

_usage() {
  echo "usage: floor-guard.sh <base-ref> [-- <pathspec>...]" >&2
  exit 3
}

[ $# -ge 1 ] || _usage
BASE_REF="$1"; shift
PATHSPEC=()
if [ $# -gt 0 ]; then
  [ "$1" = "--" ] || _usage
  shift
  PATHSPEC=("$@")
fi
BASE_SHA="$(git rev-parse --verify -q "${BASE_REF}^{commit}" 2>/dev/null)" \
  || _usage
_fail() { echo "floor-guard: $1" >&2; exit 3; }
# rc 0 and 1 are answers, a HEAD with no commit yet has none to give
_merge_bases() {
  git rev-parse --verify -q HEAD >/dev/null 2>&1
  case $? in
    0) git merge-base --all "$BASE_SHA" HEAD 2>/dev/null ;;
    1) return 1 ;;
    *) return 2 ;;
  esac
}
BASES="$(_merge_bases)"
[ $? -le 1 ] || _fail "the merge base cannot be computed"
BASE="$BASE_SHA"
case "$BASES" in
  *$'\n'*) echo "floor-guard: several merge bases with $BASE_REF," \
             "comparing from its tip" >&2 ;;
  ?*) BASE="$BASES" ;;
esac
if [ "$BASE" != "$BASE_SHA" ]; then
  echo "floor-guard: $BASE_REF moved ahead, comparing from" \
    "$(git rev-parse --short "$BASE")" >&2
fi

# The names go through a file: a long list fits no environment.
# Names, dates and object ids only, never the text of a file.
umask 077
TMPLIST=""; TMPINDEX=""; TMPNEW=""; TMPHELD=""; TMPYOUNG=""
trap 'rm -f ${TMPLIST:+"$TMPLIST"} \
  ${TMPINDEX:+"$TMPINDEX" "$TMPINDEX.lock"} ${TMPNEW:+"$TMPNEW"} \
  ${TMPHELD:+"$TMPHELD"} ${TMPYOUNG:+"$TMPYOUNG"}' EXIT
# a signal waits for the running command, a mktemp then has given its name
trap 'exit 129' HUP; trap 'exit 130' INT; trap 'exit 143' TERM
TMPLIST="$(mktemp)" || _fail "mktemp failed"
TMPINDEX="$(mktemp)" || _fail "mktemp failed"
TMPNEW="$(mktemp)" || _fail "mktemp failed"

TOP="$(git rev-parse --show-toplevel 2>/dev/null)" \
  || _fail "the repository cannot be located"

# No filter of the project is started: every key of its drivers is emptied for
# the commands that read the disk. -c cuts at the first "=".
# GIT_CONFIG names the file `git config` reads, the other commands ignore it:
# the list would not be that of the drivers they start.
unset GIT_CONFIG
DRIVERS=$'\n'; DRIVERS_OFF=(); OWN_INDEX=""
KEYS="$(git config --name-only --get-regexp '^filter\.' 2>/dev/null)"
[ $? -le 1 ] || _fail "the filters of the repository cannot be listed"
while IFS= read -r key; do
  case "$key" in
    '') continue ;;
    *=*) _fail "the filter key $(printf %q "$key") cannot be turned off" ;;
    # the words git answers for a file that no driver governs
    filter.set.*|filter.unset.*|filter.unspecified.*)
      _fail "the filter ${key%.*} cannot be told from no filter" ;;
  esac
  DRIVERS_OFF+=(-c "$key=")
  key="${key#filter.}"; DRIVERS="$DRIVERS${key%.*}"$'\n'
done < <(printf '%s\n' "$KEYS")
# git diff writes the dates it saw in the index: ours, never the user's
_own_index() {
  local index
  index="$(git rev-parse --git-path index 2>/dev/null)" || return 1
  [ -f "$index" ] || return 0
  cat "$index" > "$TMPINDEX" && touch -r "$index" "$TMPINDEX" || return 1
  case "$TMPINDEX" in
    /*) OWN_INDEX="$TMPINDEX" ;; *) OWN_INDEX="$PWD/$TMPINDEX" ;;
  esac
}
_own_index || _fail "the index cannot be copied"
_git() {   # git without its drivers, on our copy of the index if there is one
  if [ -n "$OWN_INDEX" ]; then local -x GIT_INDEX_FILE="$OWN_INDEX"; fi
  # a split index would leave its other half in the user's .git
  git ${DRIVERS_OFF[@]+"${DRIVERS_OFF[@]}"} -c core.splitIndex=false "$@"
}

# it would win over --unified and shift the line numbers
unset GIT_DIFF_OPTS
# The content git holds, whatever an attribute, a setting, a NUL byte or
# a .gitmodules line would have the diff show instead.
DIFF_OPTS=(--text --no-ext-diff --no-textconv --no-color --no-relative
  --find-renames --inter-hunk-context=0 --ignore-submodules=dirty
  --submodule=short
  --src-prefix=a/ --dst-prefix=b/)

# quotePath off: accents stay as written
_diff() {   # <git diff argument>...
  _git -c core.quotePath=false diff "${DIFF_OPTS[@]}" "$@" "$BASE" \
    -- ${PATHSPEC[@]+"${PATHSPEC[@]}"}
}
# git's words are not printed, here and below: they may quote a file. The names
# come from the index alone, no content is read.
_shut() {   # → the tracked files that cannot be opened, two at most
  local name found=() asked=(${PATHSPEC[@]+"${PATHSPEC[@]}"})
  [ "${#asked[@]}" -gt 0 ] || asked=(:/)   # as git diff, from a subfolder too
  while IFS= read -r -d '' name; do
    [ -f "$TOP/$name" ] && [ ! -L "$TOP/$name" ] \
      && [ ! -r "$TOP/$name" ] || continue
    found+=("$(printf %q "$name")")
    [ "${#found[@]}" -lt 2 ] || break
  done < <(git ls-files -z --full-name -- "${asked[@]}" 2>/dev/null)
  printf %s "${found[*]-}"
}
_diff_failed() {
  local names; names="$(_shut)"
  [ -z "$names" ] \
    || _fail "the diff cannot be read: $names cannot be opened"
  _fail "the diff cannot be read (pathspec outside the repository, or a file\
 too large to compare?)"
}

_driven() {   # names on stdin → those a driver governs
  local name value
  git check-attr -z --stdin filter 2>/dev/null \
    | while IFS= read -r -d '' name && IFS= read -r -d '' _ \
        && IFS= read -r -d '' value; do
        case "$DRIVERS" in
          *$'\n'"$value"$'\n'*) printf '%s\0' "$name" || exit 1 ;;
        esac
      done
}
_moved_driven() {   # → the files behind a filter the index holds as moved
  _git diff-files --name-only -z --no-relative --ignore-submodules=all \
    -- ${PATHSPEC[@]+"${PATHSPEC[@]}"} 2>/dev/null \
    | ( cd "$TOP" && _driven )
}
# <names>, the records of the index on stdin → the names whose file did not move
# since git read it: same dates, to the last digit, and same size. No fraction
# of a second in the record: the disk may not keep any, nothing is proven. The
# others are left in <names>.
_unmoved() {
  python3 -I -c '
import os, re, sys
names, top = open(sys.argv[1], "rb").read().split(b"\0"), sys.argv[2]
record = re.compile(rb"([^\0]+)\0  ctime: (\d+):(\d+)\n  mtime: (\d+):(\d+)\n"
                    rb".*\n.*\n  size: (\d+)\t.*\n")
known = {m[1]: [int(n) for n in m.groups()[1:]]
         for m in record.finditer(sys.stdin.buffer.read())}
def unmoved(name):
    try:
        seen = os.lstat(os.path.join(os.fsencode(top), name))
    except OSError:
        return False
    now = [*divmod(seen.st_ctime_ns, 10**9), *divmod(seen.st_mtime_ns, 10**9),
           seen.st_size & 0xffffffff]   # the index keeps 32 bits of it
    return known.get(name) == now and bool(now[1] or now[3])
moved = open(sys.argv[1], "wb")
for name in filter(None, names):
    (sys.stdout.buffer if unmoved(name) else moved).write(name + b"\0")
' "$1" "$TOP"
}
# Without its driver git compares a file with another text than the one it
# stored, and it reads again any file too young for the index. Those that did
# not move are marked unchanged, in our copy of the index. The others stay in
# the diff, as the disk holds them; their names are kept in TMPHELD.
_set_apart() {
  [ -n "$OWN_INDEX" ] || return 0
  _moved_driven > "$TMPHELD" || _diff_failed
  [ -s "$TMPHELD" ] || return 0
  ( cd "$TOP" && git ls-files --debug -z 2>/dev/null ) \
    | _unmoved "$TMPHELD" > "$TMPYOUNG" || return 1
  ( cd "$TOP" && _git update-index -z --assume-unchanged --stdin \
    2>/dev/null ) < "$TMPYOUNG" || return 1
}
if [ "${#DRIVERS_OFF[@]}" -gt 0 ]; then
  TMPHELD="$(mktemp)" || _fail "mktemp failed"
  TMPYOUNG="$(mktemp)" || _fail "mktemp failed"
  _set_apart || _fail "the files behind a filter cannot be set apart"
fi

# The names are asked first. Should that fail, the diff itself is asked too: it
# tells the better reason.
if ! _diff --name-status -z > "$TMPLIST" 2>/dev/null; then
  _diff --unified=0 > /dev/null 2>&1 || _diff_failed
  _fail "the deleted files cannot be listed"
fi

# "working tree included" means brand-new, still-untracked files too: plain
# `git diff <ref>` never shows them (git only diffs what it already tracks),
# so a file added on this branch and never `git add`-ed would be invisible
# to every kind below. --no-index against /dev/null emits the same unified
# format as the tracked diff above (diff --git / +++ b/path / @@ hunks),
# so the parser needs no separate code path for it.
# Git answers 0 for a folder it could not open: only this warning tells. Its
# others (a linked .gitignore it does not follow) list more files, not fewer.
WARNED="$(LC_ALL=C git ls-files -z --others --exclude-standard \
  -- ${PATHSPEC[@]+"${PATHSPEC[@]}"} 2>&1 > "$TMPNEW")" \
  || _fail "the new files cannot all be listed"
case "$WARNED" in *'could not open directory'*)
  # for the message alone: a name may be no text for grep, the verdict stands
  WARNED="$(printf '%s\n' "$WARNED" \
    | LC_ALL=C grep -a 'could not open directory')"
  _fail "the new files cannot all be listed: ${WARNED//$'\n'/ }" ;;
esac

_new_diff() {   # <path>: rc 0 = read, 1 is git's "they differ"
  [ -e "$1" ] || [ -L "$1" ] || return 2
  _git -c core.quotePath=false diff "${DIFF_OPTS[@]}" --no-index --unified=0 \
    -- /dev/null "$1" 2>/dev/null </dev/null
  local rc=$?
  [ "$rc" -eq 1 ] || return "$rc"
}
if [ -n "$TMPHELD" ]; then
  _driven < "$TMPNEW" >> "$TMPHELD" || _fail "the attributes cannot be read"
  # held open from here: a writer that outlives the parser makes no file anew
  exec 4>> "$TMPHELD" || _fail "the files behind a filter cannot be set apart"
fi

# closes the diff of git: half a line then ends with the mark
_mark() { printf '\0floor-guard part\n' 2>/dev/null || exit 141; }
_whole_diff() {   # → the diff of the branch, then that of each new file
  local f
  # 141, here and below: the parser is gone, git is not to blame
  _diff --unified=0 2>/dev/null || { [ $? -ne 141 ] || exit 141; _diff_failed; }
  _mark
  # a file behind a filter saved since: its text above is that of the disk
  if [ -n "$TMPHELD" ]; then
    _moved_driven >&4 || _fail "the files behind a filter cannot be set apart"
  fi
  OWN_INDEX=""
  while IFS= read -r -d '' f; do
    # another repository, a link to a folder or a pipe: no file of this branch
    case "$f" in */) continue ;; -) f=./- ;; esac
    [ -L "$f" ] && [ -e "$f" ] && [ ! -f "$f" ] && continue
    _new_diff "$f" && { _mark; continue; }
    [ $? -ne 141 ] || exit 141
    _fail "the new file $(printf %q "$f") cannot be read"
  done < "$TMPNEW" || _fail "the new files cannot all be listed"
  # a name without its end: the list was cut, `read` left it out
  [ -z "$f" ] || _fail "the new files cannot all be listed"
}
# Its last line: the diff is whole, or it stopped and the reason is told (_fail,
# rc 3). Git starts no line of a diff with a NUL: no content forges either one.
_piped_diff() {
  ( _whole_diff )
  case $? in
    0) printf '\0end\n' ;;
    3) printf '\n\0told\n' ;;
  esac
}

# -I: a module of the scanned repository is never imported
python3 -I - "$TMPLIST" "$TMPNEW" "$TMPHELD" "$BASE" \
  ${PATHSPEC[@]+"${PATHSPEC[@]}"} 3< <(_piped_diff) <<'PY'
import codecs
import collections
import fnmatch
import functools
import locale
import os
import re
import stat
import subprocess
import sys

# file classes (CLARIFICATIONS): "path contains test/spec/__tests__" is a
# superset of the explicit globs (*.test.*, *.spec.*, *_test.go, *_test.py,
# test_*.py all contain one of these substrings themselves), so one check
# covers all five.
TEST_SUBSTRINGS = ('test', 'spec', '__tests__')
CONFIG_GLOBS = ('jest.config*', 'vitest.config*', '.nycrc*', 'codecov*',
                 'sonar-project.properties', 'lighthouserc*', 'CONSTRAINTS.md')

# ── pattern tables — the trigger strings themselves, waived on this file's
# own diff so the guard stays clean on itself (also exercises the waiver
# path for real) ────────────────────────────────────────────────────────────
SUPPRESS_SUBSTRINGS = (
    '@ts-ignore',            # floor-guard: allow pattern table
    'eslint-disable',        # floor-guard: allow pattern table
    '# noqa',                # floor-guard: allow pattern table
    '# type: ignore',        # floor-guard: allow pattern table
    'nosemgrep',             # floor-guard: allow pattern table
    'nosec',                 # floor-guard: allow pattern table
    'shellcheck disable',    # floor-guard: allow pattern table
)
TS_EXPECT_ERROR = '@ts-expect-error'   # floor-guard: allow pattern table

SKIP_SUBSTRINGS = (
    '.skip(', '.only(', 'it.todo(', '@pytest.mark.skip', '@unittest.skip',
    't.Skip(',
)
# bare Jasmine/Jest focus-or-skip calls (xit/fit/xdescribe/fdescribe); the
# lookbehind keeps `exit(`, `SystemExit(`, `model.fit(` out (BLK-023).
SKIP_IDENT_RE = re.compile(r'(?<![A-Za-z0-9_.])(?:xit|fit|xdescribe|fdescribe)\(')
# shortcut: `def fit(` / `function xit(` still match (space before), `xit (`
# and `xit.each(` still do not — upgrade path (?<!def )(?<!function ) and
# (?:\.each)?\s*\(.

STUB_SUBSTRINGS = (
    'not implemented',       # floor-guard: allow pattern table
    'NotImplementedError',   # floor-guard: allow pattern table
)
# read from the end: a long line is gone through once, whatever it repeats
CATCH_RE = re.compile(r'catch\s*\(')
CATCH_END_RE = re.compile(r'\)\s*\{\s*\}')
EXCEPT_RE = re.compile(r'except\b')
EXCEPT_END_RE = re.compile(r':\s*pass\b')

ASSERT_SUBSTRINGS = ('expect(', 'assert', 'should', '.toBe')
FOCUS_WORDS = ('xit', 'fit', 'xdescribe', 'fdescribe')

# a line holding none of these words has no finding: those of any file, then
# those a test file adds
LINE_WORDS = SUPPRESS_SUBSTRINGS + STUB_SUBSTRINGS + (
    TS_EXPECT_ERROR, 'catch', 'except')
TEST_WORDS = SKIP_SUBSTRINGS + ASSERT_SUBSTRINGS + FOCUS_WORDS + (
    'floor-guard:',)

# the lookbehind: a key is read from its first character, never from inside
KEYVAL_RE = re.compile(
    r'["\']?(?<![A-Za-z0-9_.\-])([A-Za-z0-9_.\-]+)["\']?'
    r'\s*[:=]\s*(-?\d+(?:\.\d+)?)')
WAIVER_RE = re.compile(r'floor-guard:\s*allow\s+(\S.*)$')
HUNK_RE = re.compile(r'^@@ -(\d+)(?:,\d+)? \+(\d+)(?:,\d+)? @@')

# ── the disk, when git may store another text ──────────────────────────────
DIFF_FD = 3
DIFF_END, DIFF_TOLD = '\0end\n', '\0told\n'
DIFF_PART = '\0floor-guard part\n'
DISK_NOTE = 'on disk only, git stores other text'
LINE_KINDS = ('SUPPRESS', 'STUB', 'SKIP')
ATTRS = ('working-tree-encoding', 'filter', 'ident')
NO_VALUE = ('unspecified', 'set', 'unset')
CODEC_ALIASES = {
    'UCS-2': 'utf-16', 'UCS-2LE': 'utf-16-le', 'UCS-2BE': 'utf-16-be',
    'UCS-4': 'utf-32', 'UCS-4LE': 'utf-32-le', 'UCS-4BE': 'utf-32-be',
}
BOM_CODECS = {
    'UTF-16LE-BOM': (codecs.BOM_UTF16_LE, 'utf-16-le'),
    'UTF-16BE-BOM': (codecs.BOM_UTF16_BE, 'utf-16-be'),
}
# the only codecs a branch may name: a text encoding expands nothing
TEXT_CODEC_RE = re.compile(
    r'utf-(8|16|32)(-[bl]e)?|ascii|iso8859-\d+|cp125\d|koi8-[ru]|mac-roman'
    r'|cp(437|850|852|866|932|949|950)|shift_jis|euc_(jp|kr)|gb(2312|k|18030)'
    r'|big5')
IDENT_RE = re.compile(r'\$Id:[^$\n]*\$')
UNPRINTABLE_RE = re.compile(r'[^!-~]+')
BLOCK = 1 << 20
OPEN_FLAGS = os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK

Repo = collections.namedtuple('Repo', 'root prefix base')
# a file to look at: the name reported, then the names from the root
Target = collections.namedtuple('Target', 'path name old')
Values = collections.namedtuple('Values', 'encoding driver ident')
NOTHING = Values(None, None, False)
Summary = collections.namedtuple('Summary', 'triggers assertions lines')
Counter = collections.Counter


def is_test_file(path):
    return any(s in path for s in TEST_SUBSTRINGS)


def is_config_file(path):
    base = os.path.basename(path)
    return any(fnmatch.fnmatch(base, g) for g in CONFIG_GLOBS)


def is_waived(text):
    return bool(WAIVER_RE.search(text))


# Git still C-quotes a name holding a quote, a backslash or a control character
def unquote(name):
    if len(name) < 2 or name[0] != '"' or name[-1] != '"':
        return name
    return re.sub(r'\\(["\\])', r'\1', name[1:-1])


def strip_prefix(raw):
    # a header path holding a space ends with a tab
    raw = unquote(raw.rstrip('\t'))
    if raw == '/dev/null':
        return raw
    return raw[2:] if raw[:2] in ('a/', 'b/') else raw


def _new_file_entry():
    return {'old_path': None, 'new_path': None, 'adds': [], 'dels': [],
            'first_new': None, 'first_adds': {}, 'words': None}


# → the words a line needs to be kept, None = every line: a value of a
# settings file is compared with the one it had
def words_of(path):
    if is_config_file(path):
        return None
    return LINE_WORDS + TEST_WORDS if is_test_file(path) else LINE_WORDS


def keep(entry, side, lineno, text):
    if side == 'adds':   # the first of each reading, kept or not
        entry['first_adds'].setdefault('full', lineno)
        if not text.startswith('++'):
            entry['first_adds'].setdefault('plain', lineno)
    if entry['words'] is None or any(w in text for w in entry['words']):
        entry[side].append((lineno, text))


def parse_diff(lines):   # yields per-file entries (adds/dels + paths)
    cur = None
    old_no = new_no = 0
    for raw in lines:
        if raw.startswith('diff --git '):
            if cur:
                yield cur
            cur = _new_file_entry()
        elif raw.startswith('--- ') and cur['first_new'] is None:
            cur['old_path'] = strip_prefix(raw[4:])
        elif raw.startswith('+++ ') and cur['first_new'] is None:
            cur['new_path'] = strip_prefix(raw[4:])
        elif raw.startswith('@@ '):
            m = HUNK_RE.match(raw)
            if m:
                old_no, new_no = int(m.group(1)), int(m.group(2))
                if cur['first_new'] is None:
                    cur['first_new'] = new_no
                    cur['words'] = words_of(effective_path(cur) or '')
        elif raw.startswith('+'):
            keep(cur, 'adds', new_no, raw[1:]); new_no += 1
        elif raw.startswith('-'):
            keep(cur, 'dels', old_no, raw[1:]); old_no += 1
    if cur:
        yield cur


def effective_path(entry):
    if entry['new_path'] not in (None, '/dev/null'):
        return entry['new_path']
    return entry['old_path']


def suppress_kind(text):
    if TS_EXPECT_ERROR in text:
        after = text.split(TS_EXPECT_ERROR, 1)[1].strip()
        return None if after else 'SUPPRESS'
    return 'SUPPRESS' if any(p in text for p in SUPPRESS_SUBSTRINGS) else None


# an ending, and the opening word after the last sign before it that is the one
# the ending starts with
def closed_by(text, opening, ending):
    for end in ending.finditer(text):
        start = text.rfind(end[0][0], 0, end.start()) + 1
        if opening.search(text, start, end.start()):
            return True
    return False


def stub_kind(text):
    if any(p in text for p in STUB_SUBSTRINGS):
        return 'STUB'
    if closed_by(text, CATCH_RE, CATCH_END_RE) \
            or closed_by(text, EXCEPT_RE, EXCEPT_END_RE):
        return 'STUB'
    return None


def skip_kind(text):
    if any(p in text for p in SKIP_SUBSTRINGS):
        return 'SKIP'
    return 'SKIP' if SKIP_IDENT_RE.search(text) else None


def line_findings(path, lineno, text, test_file):
    out, waived = [], is_waived(text)
    for kindfn in (suppress_kind, stub_kind):
        kind = kindfn(text)
        if kind:
            out.append((kind, path, lineno, text, waived))
    if test_file:
        kind = skip_kind(text)
        if kind:
            out.append((kind, path, lineno, text, waived))
    return out


def _is_assertion(text):
    return any(p in text for p in ASSERT_SUBSTRINGS)


# a carriage return ends a line for the language, not for git
def pieces(lines):
    return [(n, piece) for n, text in lines for piece in text.split('\r')]


# a whole-file verdict also reads each line cut short, ++ and -- left out:
# else a later piece or such a line offsets a weakening the guard caught
def plain_lines(lines, marker):
    return [(n, t.split('\r')[0]) for n, t in lines if not t.startswith(marker)]


def readings(entry):   # → (adds, dels) of the plain reading, then of the full
    yield plain_lines(entry['adds'], '++'), plain_lines(entry['dels'], '--')
    yield pieces(entry['adds']), pieces(entry['dels'])


def assert_drop_finding(path, entry):
    for name, (adds, dels) in zip(('plain', 'full'), readings(entry)):
        added = sum(1 for _, t in adds if _is_assertion(t))
        removed = sum(1 for _, t in dels if _is_assertion(t))
        if removed > added:
            lineno = entry['first_adds'].get(name, entry['first_new'] or 1)
            waived = any(is_waived(t) for _, t in adds)
            snippet = 'assertion lines %d -> %d' % (removed, added)
            return ('ASSERT_DROP', path, lineno, snippet, waived)
    return None


def extract_kv(lines):   # → {key: (lineno, value, raw text)} last-wins
    kv = {}
    for lineno, text in lines:
        m = KEYVAL_RE.search(text)
        if m:
            kv[m.group(1)] = (lineno, float(m.group(2)), text)
    return kv


def lowered_keys(adds, dels):   # → {key: (lineno, raw text)}
    old = extract_kv(dels)
    return {key: (lineno, text)
            for key, (lineno, value, text) in extract_kv(adds).items()
            if key in old and value < old[key][1]}


def threshold_down_findings(path, entry):
    found = {}
    for adds, dels in readings(entry):
        for key, hit in lowered_keys(adds, dels).items():
            # the plain reading's comes first, but a waived one hides no other
            kept = found.setdefault(key, hit)
            if is_waived(kept[1]) and not is_waived(hit[1]):
                found[key] = hit
    return [('THRESHOLD_DOWN', path, lineno, text, is_waived(text))
            for lineno, text in found.values()]


def deleted_finding(path):
    return ('DELETED_TEST', path, 1, path, False)


# an empty deleted file has no --- / +++ line: only the list names it
def unseen_deletions(deleted_paths, findings):
    seen = {f[1] for f in findings if f[0] == 'DELETED_TEST'}
    return [deleted_finding(p) for p in deleted_paths - seen
            if is_test_file(p)]


def classify_file(entry, deleted_paths):
    path = effective_path(entry)
    if path is None:
        return []   # pure rename/mode-change: no --- / +++ header, no content diff
    test_file = is_test_file(path)
    gone = entry['new_path'] == '/dev/null' or path in deleted_paths
    if gone and test_file:
        return [deleted_finding(path)]
    findings = []
    for lineno, text in pieces(entry['adds']):
        findings += line_findings(path, lineno, text, test_file)
    if test_file:
        dropped = assert_drop_finding(path, entry)
        if dropped:
            findings.append(dropped)
    if is_config_file(path):
        findings += threshold_down_findings(path, entry)
    return findings


# a control character as unquote leaves it in a header path
def shown(raw):
    names = {'\a': 'a', '\b': 'b', '\t': 't', '\n': 'n', '\v': 'v',
             '\f': 'f', '\r': 'r'}
    return re.sub('[\x01-\x1f\x7f]',
                  lambda m: '\\' + (names.get(m[0]) or '%03o' % ord(m[0])), raw)


def displayed(name):   # a name as the report of the diff writes it
    return shown(name.decode(locale.getpreferredencoding(False), 'replace'))


def name_records(fields):   # → (status letter, old name, name)
    for status in fields:
        if status:
            name = next(fields)
            if status[:1] in (b'R', b'C'):
                yield status[:1], name, next(fields)
            else:
                yield status[:1], name, name


def load_changes(path):   # → (deleted names, {name: old name or None})
    with open(path, 'rb') as fh:
        data = fh.read()
    if data and not data.endswith(b'\0'):
        fail('the list of changed files was cut short')
    fields = iter(data.split(b'\0'))
    deleted, changed = set(), {}
    for status, old, name in name_records(fields):
        if status == b'D':
            deleted.add(name)
        else:
            changed[name] = None if status in (b'A', b'C') else old
    return deleted, changed


def load_names(path):
    if not path:
        return []
    with open(path, 'rb') as fh:
        return [name for name in fh.read().split(b'\0') if name]


def load_new(path):   # → the new names, as they were given to the diff
    return [b'./-' if name == b'-' else name for name in load_names(path)]


# control characters as text, the tab apart: a line never drives the terminal
def snippet_of(text):
    return re.sub(r'[\x00-\x08\x0a-\x1f\x7f-\x9f]',
                  lambda m: '\\%03o' % ord(m[0]), text.strip()[:100])


def emit(findings):
    ordered = sorted(findings, key=lambda f: (f[1], f[2], f[0]))
    n_found = n_waived = 0
    for kind, path, lineno, text, waived in ordered:
        tag = 'WAIVED' if waived else 'FLOOR'
        print('%s %s %s:%d %s' % (tag, kind, path, lineno, snippet_of(text)))
        n_waived += 1 if waived else 0
        n_found += 0 if waived else 1
    if n_found:
        print('FLOOR GUARD: %d finding(s), %d waived' % (n_found, n_waived))
        return 2
    print('FLOOR GUARD: clean')
    return 0


def fail(why):
    print('floor-guard: ' + why, file=sys.stderr)
    sys.exit(3)


def git(root, args, data=b''):
    return subprocess.run(['git', '-C', root] + args, input=data,
                          capture_output=True)


def git_out(root, args, why):
    done = git(root, args)
    if done.returncode:
        fail(why)
    return done.stdout


def open_repo(base):
    out = git_out('.', ['rev-parse', '--show-toplevel', '--show-prefix'],
                  'the repository cannot be located')
    root, prefix = out.split(b'\n')[:2]
    return Repo(root, prefix, base)


# only the files of the diff, whatever an attribute now says of the others
def candidates(repo, changed, new):   # → [Target]
    found = [Target(displayed(n), n, old) for n, old in changed.items()]
    return found + [
        Target(displayed(n), os.path.normpath(repo.prefix + n), None)
        for n in new]


def in_force(seen):   # → Values
    encoding, driver = (
        None if seen[attr] in NO_VALUE else seen[attr]
        for attr in ('working-tree-encoding', 'filter'))
    return Values(encoding, driver, seen['ident'] == 'set')


def predates_source(root):   # check-attr --source came with git 2.40
    out = git_out(root, ['version'],
                  'the attributes of the base cannot be read')
    found = re.match(rb'git version (\d+)\.(\d+)', out)
    return bool(found) and (int(found[1]), int(found[2])) < (2, 40)


# → {name: Values}, None when git refuses (a source before git 2.40)
def attribute_values(root, names, source=None):
    args = ['check-attr', '-z', '--stdin']
    args += ['--source=' + source] if source else []
    done = git(root, args + list(ATTRS), b''.join(n + b'\0' for n in names))
    if done.returncode:
        if source and not predates_source(root):
            fail('the attributes of the base cannot be read')
        return None
    fields = done.stdout.split(b'\0')
    raw = collections.defaultdict(dict)
    for name, attr, value in zip(fields[0::3], fields[1::3], fields[2::3]):
        raw[name][attr.decode()] = value.decode('utf-8', 'replace')
    return {name: in_force(seen) for name, seen in raw.items()}


# → [(Target, values now, values on the base or None when unknown)]
def targets(repo, found, touched):
    if not found:
        return []
    now = attribute_values(repo.root, [t.name for t in found])
    if now is None:
        fail('the attributes cannot be read')
    left = [t for t in found if now[t.name] != NOTHING]
    if not left:
        return []
    before = attribute_values(repo.root, [t.old for t in left if t.old],
                              repo.base)
    return [(t, now[t.name], None if before is None else before.get(t.old))
            for t in left
            if t.old is None or before is None or t.path in touched
            or before[t.old] != now[t.name]]


def unreadable(name):
    fail('the file %s cannot be read' % name)


def gone_names(deleted, changed):   # deleted, and the old names of renames
    return deleted | {old for name, old in changed.items()
                      if old not in (None, name)}


# a file the branch adds in a closed folder is in no list of the diff
def index_names(base, pathspec):   # → the names git holds apart from the base
    args = ['diff-index', '--cached', '--name-only', '-z', '--no-renames',
            base, '--'] + pathspec
    out = git_out('.', args, 'the files of the branch cannot be listed')
    return {name for name in out.split(b'\0') if name}


# in a folder without the right to enter, git lists its files as deleted
def check_gone(repo, names):
    for name in sorted(names):
        try:
            os.lstat(os.path.join(repo.root, name))
        except (FileNotFoundError, NotADirectoryError):
            continue
        except OSError:
            unreadable(displayed(name))


def regular_file(repo, target):   # → its path, None when nothing is to read
    path = os.path.join(repo.root, target.name)
    try:
        mode = os.lstat(path).st_mode
    except (FileNotFoundError, NotADirectoryError):
        print('floor-guard: %s is not on disk, not judged' % target.path,
              file=sys.stderr)
        return None
    except OSError:
        unreadable(target.path)
    return path if stat.S_ISREG(mode) else None


def file_blocks(path, name):   # blocks of about 1 MiB, ending with a line
    try:
        with open(os.open(path, OPEN_FLAGS), 'rb') as fh:
            for block in iter(functools.partial(fh.read, BLOCK), b''):
                yield block + fh.readline()
    except OSError:
        unreadable(name)


def data_blocks(data):
    start = 0
    while start < len(data):
        end = data.find(b'\n', start + BLOCK)
        end = len(data) if end < 0 else end + 1
        yield data[start:end]
        start = end


def python_codec(encoding):   # the text codec that decodes it, or None
    upper = encoding.upper()
    asked = 'utf-16' if upper in BOM_CODECS else CODEC_ALIASES.get(upper, upper)
    try:
        name = codecs.lookup(asked).name   # a lookup decodes nothing
    except LookupError:
        return None
    return name if TEXT_CODEC_RE.fullmatch(name) else None


def encoded_back(blob, encoding):   # the file a checkout writes for a blob
    codec = python_codec(encoding) if encoding else None
    if not codec:
        return blob
    mark, codec = BOM_CODECS.get(encoding.upper(), (b'', codec))
    try:
        return mark + blob.decode('utf-8').encode(codec)
    except ValueError:
        return blob


def assertion_lines(lines):
    return sum(1 for line in lines for piece in line.split('\r')
               if _is_assertion(piece))


def decoded_assertions(blocks, codec):
    count, rest = 0, ''
    try:
        for text in codecs.iterdecode(blocks, codec):
            lines = (rest + text).split('\n')
            rest = lines.pop()
            count += assertion_lines(lines)
    except ValueError:   # not a text of that encoding: read it as it is
        return 0
    return count + assertion_lines([rest])


def literals(path):   # a block without any of these holds no finding
    texts = LINE_WORDS + (TEST_WORDS if is_test_file(path) else ())
    return [text.encode() for text in texts]


def read_block(path, block, first, found):
    test_file, config = is_test_file(path), is_config_file(path)
    text = block.decode('utf-8', 'surrogateescape')
    for lineno, piece in pieces(enumerate(text.split('\n'), first)):
        found.triggers.extend(
            (f[0], lineno, piece)
            for f in line_findings(path, lineno, piece, test_file))
        if test_file and _is_assertion(piece):
            found.assertions.append(lineno)
        if config:
            found.lines.append((lineno, piece))


def summary(path, blocks):   # what a text holds that a finding needs
    wanted, config = literals(path), is_config_file(path)
    found, lineno = Summary([], [], []), 1
    for block in blocks:
        if config or any(text in block for text in wanted):
            read_block(path, block, lineno, found)
        lineno += block.count(b'\n')
    return found


# blocks_of() gives the text anew; assertions: the higher of the two readings
def reading(path, blocks_of, encoding):   # → Summary, assertions counted
    found = summary(path, blocks_of())
    count = len(found.assertions)
    codec = python_codec(encoding) if encoding else None
    if codec and is_test_file(path):
        count = max(count, decoded_assertions(blocks_of(), codec))
    return found._replace(assertions=count)


# → the bytes of the file on the base, None when it had no text there
def base_text(repo, target):
    blob = repo.base.encode() + b':' + target.old
    done = git(repo.root, ['cat-file', 'blob', blob])
    if not done.returncode:
        return done.stdout
    why = 'the old text of %s cannot be read' % target.path
    entry = git_out(repo.root, ['--literal-pathspecs', 'ls-tree', '-z',
                                repo.base, '--', target.old], why)
    if entry and not entry.startswith(b'160000 '):   # 160000: a submodule
        fail(why)
    return None


# the file as it ran on the base; unknown base values: both readings
def base_readings(repo, target, then, now):   # → [Summary]
    if target.old is None:
        return []
    stored = base_text(repo, target)
    if stored is None:
        return []
    encodings = {None, now.encoding} if then is None else {then.encoding}
    return [
        reading(target.path, functools.partial(
            data_blocks, encoded_back(stored, encoding)), encoding)
        for encoding in encodings]


def line_key(text):   # two lines are the same when this is
    return UNPRINTABLE_RE.sub('', text)


def line_forms(piece, encoding):   # a disk line, as git may store it
    yield line_key(piece)
    yield line_key(IDENT_RE.sub('$Id$', piece))
    codec = python_codec(encoding) if encoding else None
    if codec:
        raw = piece.encode('utf-8', 'surrogateescape')
        try:
            yield line_key(raw.decode(codec))
        except ValueError:
            return


# reported: the findings of the diff on this file, here and below
def known_triggers(bases, reported):   # what is old or already said
    counts = [Counter((kind, line_key(piece))
                      for kind, _, piece in base.triggers) for base in bases]
    old = counts[0] & counts[-1] if counts else Counter()
    return old + Counter((f[0], line_key(f[3])) for f in reported
                         if f[0] in LINE_KINDS)


def unmatched(triggers, known, encoding):   # membership by count
    for kind, lineno, piece in triggers:
        for form in line_forms(piece, encoding):
            if known[(kind, form)]:
                known[(kind, form)] -= 1
                break
        else:
            yield kind, lineno, piece


def dropped_assertions(path, disk, bases, reported):
    # waived too: the disk count, the higher reading, is never under the stored
    said = any(f[0] == 'ASSERT_DROP' for f in reported)
    most = max((base.assertions for base in bases), default=0)
    if said or disk.assertions >= most:
        return []
    return [('ASSERT_DROP', path, 1, DISK_NOTE, False)]


def only_in(lines, others):   # the numbered lines the other text lacks
    left = Counter(text for _, text in others)
    for lineno, text in lines:
        if left[text]:
            left[text] -= 1
        else:
            yield lineno, text


# a waived finding covers no value lower than its own
def uncovered(found, reported):   # → the lowered keys not said yet
    left = dict(found)
    for said in (f for f in reported if f[0] == 'THRESHOLD_DOWN'):
        match = KEYVAL_RE.search(said[3])
        if match and match[1] in left:
            value = float(KEYVAL_RE.search(left[match[1]][1])[2])
            if not said[4] or value >= float(match[2]):
                del left[match[1]]
    return left


def lowered_on_disk(path, disk, bases, reported):
    found = {}
    for base in bases:
        found.update(lowered_keys(list(only_in(disk.lines, base.lines)),
                                  list(only_in(base.lines, disk.lines))))
    found = uncovered(found, reported)
    return [('THRESHOLD_DOWN', path, lineno, DISK_NOTE, False)
            for lineno, _ in found.values()]


def compared(path, disk, bases, reported, encoding):   # → disk findings
    known = known_triggers(bases, reported)
    found = [(kind, path, lineno, DISK_NOTE, False)
             for kind, lineno, _ in unmatched(disk.triggers, known, encoding)]
    found += dropped_assertions(path, disk, bases, reported)
    return found + lowered_on_disk(path, disk, bases, reported)


def judge_file(repo, item, reported):
    target, now, then = item
    path = regular_file(repo, target)
    if path is None:
        return []
    blocks = functools.partial(file_blocks, path, target.path)
    return compared(target.path, reading(target.path, blocks, now.encoding),
                    base_readings(repo, target, then, now), reported,
                    now.encoding)


def disk_findings(repo, found, reported, touched):
    by_path = collections.defaultdict(list)
    for finding in reported:
        by_path[finding[1]].append(finding)
    return [finding for item in targets(repo, found, touched)
            for finding in judge_file(repo, item, by_path[item[0].path])]


def whole_lines(fh):   # a diff without its last line is no result
    last = ''
    for last in fh:
        if last == DIFF_PART:
            continue
        if last.endswith(DIFF_PART):
            fail('the diff was cut short')
        yield last.rstrip('\n')
    if last == DIFF_TOLD:
        sys.exit(3)
    if last != DIFF_END:
        fail('the diff was cut short')


# the reading of the stored text: → (findings, paths with a line in the diff)
def stored_findings(deleted):
    findings, touched = [], set()
    with open(DIFF_FD, 'r', errors='replace', newline='\n') as fh:
        for entry in parse_diff(whole_lines(fh)):
            findings += classify_file(entry, deleted)
            if entry['first_new'] is not None:   # a hunk, lines kept or not
                touched.add(effective_path(entry))
    return findings + unseen_deletions(deleted, findings), touched


# behind a filter and not added: git may store neither the text nor its waiver
def as_unsaved(finding):
    kind, path, lineno, _, _ = finding
    return finding if kind == 'DELETED_TEST' else (
        kind, path, lineno, DISK_NOTE, False)


def main():
    listed, new, held, base, *pathspec = sys.argv[1:]
    changes = load_changes(listed)
    repo = open_repo(base)
    findings, touched = stored_findings(
        {displayed(name) for name in changes[0]})
    # after the diff is read to its end: its own failure is told first
    check_gone(repo, gone_names(*changes) | index_names(base, pathspec))
    found = candidates(repo, changes[1], load_new(new))
    on_disk = disk_findings(repo, found, findings, touched)
    # `-` names a file git holds, `./-` a new one
    unsaved = {displayed(n) for n in load_names(held) + load_new(held)}
    return emit([as_unsaved(f) if f[1] in unsaved else f for f in findings]
                + on_disk)


if __name__ == '__main__':
    sys.exit(main())
PY
rc=$?
# 1 is python's own failure, or a script the shell could not hand over
[ "$rc" -ne 1 ] || _fail "the diff could not be judged"
exit "$rc"
