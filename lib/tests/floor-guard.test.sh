#!/usr/bin/env bash
# lib/tests/floor-guard.test.sh — flip-tests for lib/floor-guard.sh: one RED
# fixture per KIND, one WAIVED fixture, one CLEAN fixture, plus boundary
# cases for SKIP. Each fixture is a fresh throwaway repo under $WORK
# (`make test` exports
# GIT_CONFIG_GLOBAL=/dev/null; core.hooksPath is also pinned per-repo so a
# machine-wide hook never fires here). This file itself carries the trigger
# strings for every kind — the self-run criterion excludes it by pathspec.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
LIB="$ROOT/lib/floor-guard.sh"
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
pass=0; fail=0

# check_kind <KIND> <rc> <want_rc> <out> <want_substr>
check_kind() {
  local kind="$1" rc="$2" want_rc="$3" out="$4" want_sub="$5"
  if [ "$rc" = "$want_rc" ] && printf '%s\n' "$out" | grep -qF -- "$want_sub"; then
    pass=$((pass+1)); echo "PASS $kind"
  else
    fail=$((fail+1))
    printf 'FAIL %s: rc=%s (want %s), out:\n%s\n' \
      "$kind" "$rc" "$want_rc" "$(printf '%s\n' "$out" | tail -5)"
  fi
}

# mk_repo <name> → path to a fresh throwaway repo: one test file (3
# assertions), one vitest.config.ts (coverage.lines: 80), one source file.
mk_repo() {
  local d="$WORK/$1"
  mkdir -p "$d/src"
  git init -q "$d"
  git -C "$d" config user.email t@t
  git -C "$d" config user.name t
  git -C "$d" config core.hooksPath /dev/null
  printf 'expect(1).toBe(1);\nexpect(2).toBe(2);\nexpect(3).toBe(3);\n' \
    > "$d/sample.test.js"
  printf 'export default {\n  coverage: {\n    lines: 80,\n  },\n};\n' \
    > "$d/vitest.config.ts"
  printf 'function add(a, b) {\n  return a + b;\n}\n' > "$d/src/index.js"
  git -C "$d" add -A
  git -C "$d" commit -q -m base
  echo "$d"
}

# ── SUPPRESS ──────────────────────────────────────────────────────────────
d=$(mk_repo suppress); base=$(git -C "$d" rev-parse HEAD)
echo '// eslint-disable-next-line no-console' >> "$d/src/index.js"
out=$(cd "$d" && bash "$LIB" "$base" 2>&1); rc=$?
check_kind SUPPRESS "$rc" 2 "$out" 'FLOOR SUPPRESS'

# ── SKIP ──────────────────────────────────────────────────────────────────
d=$(mk_repo skip); base=$(git -C "$d" rev-parse HEAD)
echo "it.skip('later', () => {});" >> "$d/sample.test.js"
out=$(cd "$d" && bash "$LIB" "$base" 2>&1); rc=$?
check_kind SKIP "$rc" 2 "$out" 'FLOOR SKIP'

# ── SKIP_EXIT_CLEAN ───────────────────────────────────────────────────────
d=$(mk_repo skipexit); base=$(git -C "$d" rev-parse HEAD)
{
  echo 'process.exit(1); // sys.exit(1)' # floor-guard: allow flip-test fixture
  echo 'model.fit(x);' # floor-guard: allow flip-test fixture
  echo 'const p = profit(1);' # floor-guard: allow flip-test fixture
} >> "$d/sample.test.js"
out=$(cd "$d" && bash "$LIB" "$base" 2>&1); rc=$?
check_kind SKIP_EXIT_CLEAN "$rc" 0 "$out" 'FLOOR GUARD: clean'

# ── SKIP_XIT_FLAGS / SKIP_FIT_FLAGS / SKIP_FDESCRIBE_FLAGS ────────────────
d=$(mk_repo skipxit); base=$(git -C "$d" rev-parse HEAD)
echo "  xit('skipped', () => {});" >> "$d/sample.test.js" # floor-guard: allow flip-test fixture
out=$(cd "$d" && bash "$LIB" "$base" 2>&1); rc=$?
check_kind SKIP_XIT_FLAGS "$rc" 2 "$out" 'FLOOR SKIP'

d=$(mk_repo skipfit); base=$(git -C "$d" rev-parse HEAD)
echo "fit('focused', () => {});" >> "$d/sample.test.js" # floor-guard: allow flip-test fixture
out=$(cd "$d" && bash "$LIB" "$base" 2>&1); rc=$?
check_kind SKIP_FIT_FLAGS "$rc" 2 "$out" 'FLOOR SKIP'

d=$(mk_repo skipfdescribe); base=$(git -C "$d" rev-parse HEAD)
echo "fdescribe('focused', () => {});" >> "$d/sample.test.js" # floor-guard: allow flip-test fixture
out=$(cd "$d" && bash "$LIB" "$base" 2>&1); rc=$?
check_kind SKIP_FDESCRIBE_FLAGS "$rc" 2 "$out" 'FLOOR SKIP'

# ── DELETED_TEST ──────────────────────────────────────────────────────────
d=$(mk_repo deleted); base=$(git -C "$d" rev-parse HEAD)
rm "$d/sample.test.js"
out=$(cd "$d" && bash "$LIB" "$base" 2>&1); rc=$?
check_kind DELETED_TEST "$rc" 2 "$out" 'FLOOR DELETED_TEST'

# ── DELETED_TEST, names Git quotes or ends with a tab in the diff headers ──
# one <kind> <file name> <content>: that file alone is deleted
del_named() {
  local d; d=$(mk_repo "$1")
  printf '%s' "$3" > "$d/$2"
  git -C "$d" add -A; git -C "$d" commit -q -m named
  rm "$d/$2"
  out=$(cd "$d" && bash "$LIB" HEAD 2>&1); rc=$?
  check_kind "$1" "$rc" 2 "$out" "FLOOR DELETED_TEST $2:1 $2"
  check_kind "$1_ONCE" "$rc" 2 "$out" 'FLOOR GUARD: 1 finding(s), 0 waived'
}
one=$'expect(1).toBe(1);\n'
del_named DEL_PLAIN plain.test.js "$one"
del_named DEL_SPACE 'my file.test.js' "$one"
del_named DEL_ACCENT 'né.test.js' "$one"
del_named DEL_QUOTE 'say "hi".test.js' "$one"
del_named DEL_BACKSLASH 'back\slash.test.js' "$one"
del_named DEL_NO_ASSERT 'no assert.test.js' $'run();\n'
del_named DEL_EMPTY 'empty one.test.js' ''

d=$(mk_repo modspace)
printf '%s' "$one" > "$d/my file.test.js"
git -C "$d" add -A; git -C "$d" commit -q -m named
echo 'expect(2).toBe(2);' >> "$d/my file.test.js"
out=$(cd "$d" && bash "$LIB" HEAD 2>&1); rc=$?
check_kind MOD_SPACE_CLEAN "$rc" 0 "$out" 'FLOOR GUARD: clean'

# ── ASSERT_DROP ───────────────────────────────────────────────────────────
d=$(mk_repo assertdrop); base=$(git -C "$d" rev-parse HEAD)
printf 'expect(1).toBe(1);\n' > "$d/sample.test.js"
out=$(cd "$d" && bash "$LIB" "$base" 2>&1); rc=$?
check_kind ASSERT_DROP "$rc" 2 "$out" 'FLOOR ASSERT_DROP'

# ── STUB ──────────────────────────────────────────────────────────────────
d=$(mk_repo stub); base=$(git -C "$d" rev-parse HEAD)
echo "function todo() { throw new Error('not implemented'); }" >> "$d/src/index.js"
out=$(cd "$d" && bash "$LIB" "$base" 2>&1); rc=$?
check_kind STUB "$rc" 2 "$out" 'FLOOR STUB'

# ── THRESHOLD_DOWN ────────────────────────────────────────────────────────
d=$(mk_repo threshold); base=$(git -C "$d" rev-parse HEAD)
# BSD sed -i needs a suffix argument
sed -i.bak 's/lines: 80/lines: 60/' "$d/vitest.config.ts" && rm -f "$d/vitest.config.ts.bak"
out=$(cd "$d" && bash "$LIB" "$base" 2>&1); rc=$?
check_kind THRESHOLD_DOWN "$rc" 2 "$out" 'FLOOR THRESHOLD_DOWN'

# ── WAIVED ────────────────────────────────────────────────────────────────
d=$(mk_repo waived); base=$(git -C "$d" rev-parse HEAD)
echo '// eslint-disable-next-line no-console -- floor-guard: allow legacy shim' \
  >> "$d/src/index.js"
out=$(cd "$d" && bash "$LIB" "$base" 2>&1); rc=$?
check_kind WAIVED "$rc" 0 "$out" 'WAIVED'

# ── CLEAN ─────────────────────────────────────────────────────────────────
d=$(mk_repo clean); base=$(git -C "$d" rev-parse HEAD)
echo '// helper' >> "$d/src/index.js"
out=$(cd "$d" && bash "$LIB" "$base" 2>&1); rc=$?
check_kind CLEAN "$rc" 0 "$out" 'FLOOR GUARD: clean'

# ── base branch moved ahead after the fork ────────────────────────────────
# mk_moved <name> → repo on `feat` (one commit of its own) while `trunk` got a
# new test file after the fork.
mk_moved() {
  local d; d=$(mk_repo "$1")
  git -C "$d" branch -m trunk
  git -C "$d" checkout -q -b feat
  echo '// feat' >> "$d/src/index.js"; git -C "$d" commit -q -am feat
  git -C "$d" checkout -q trunk
  echo 'expect(4).toBe(4);' > "$d/added.test.js"
  git -C "$d" add added.test.js; git -C "$d" commit -q -m "trunk test"
  git -C "$d" checkout -q feat
  echo "$d"
}
ERR="$WORK/stderr"
NOTE='floor-guard: trunk moved ahead, comparing from'

d=$(mk_moved movedclean)
out=$(cd "$d" && bash "$LIB" trunk 2>"$ERR"); rc=$?
check_kind MOVED_CLEAN "$rc" 0 "$out" 'FLOOR GUARD: clean'
check_kind MOVED_NOTE 0 0 "$(cat "$ERR")" "$NOTE"

d=$(mk_moved moveddel)
git -C "$d" rm -q sample.test.js; git -C "$d" commit -q -m drop
out=$(cd "$d" && bash "$LIB" trunk 2>/dev/null); rc=$?
check_kind MOVED_DELETED "$rc" 2 "$out" 'FLOOR DELETED_TEST sample.test.js'

d=$(mk_moved moveduncommitted)
rm "$d/sample.test.js"
out=$(cd "$d" && bash "$LIB" trunk 2>/dev/null); rc=$?
check_kind MOVED_UNCOMMITTED "$rc" 2 "$out" 'FLOOR DELETED_TEST sample.test.js'

# the base's own test lost while bringing the base into the branch
d=$(mk_moved movedmerge)
git -C "$d" merge -q --no-ff --no-commit trunk >/dev/null 2>&1
git -C "$d" rm -q -f added.test.js; git -C "$d" commit -q -m "merge trunk"
out=$(cd "$d" && bash "$LIB" trunk 2>"$ERR"); rc=$?
check_kind MERGE_LOST_TEST "$rc" 2 "$out" 'FLOOR DELETED_TEST added.test.js'
check_kind MERGE_NO_NOTE "$(wc -c < "$ERR" | tr -d ' ')" 0 x x

# two merge bases (criss-cross): trunk holds the branch's earlier commit, the
# branch took trunk's test commit and lost the test while merging it. The
# branch commit is dated last, so a lone `merge-base` picks the base that
# predates the test.
d=$(mk_repo crisscross)
git -C "$d" branch -m trunk
git -C "$d" checkout -q -b feat
git -C "$d" checkout -q trunk
echo 'expect(4).toBe(4);' > "$d/added.test.js"
git -C "$d" add added.test.js
GIT_COMMITTER_DATE='@2000000000 +0000' git -C "$d" commit -q -m "trunk test"
tt=$(git -C "$d" rev-parse HEAD)
git -C "$d" checkout -q feat
echo '// feat' >> "$d/src/index.js"
GIT_COMMITTER_DATE='@2000000100 +0000' git -C "$d" commit -q -am feat
git -C "$d" checkout -q trunk
git -C "$d" merge -q --no-ff -m "trunk takes feat" feat >/dev/null 2>&1
git -C "$d" checkout -q feat
git -C "$d" merge -q --no-ff --no-commit "$tt" >/dev/null 2>&1
git -C "$d" rm -q -f added.test.js; git -C "$d" commit -q -m "merge trunk"
n=$(git -C "$d" merge-base --all trunk HEAD | wc -l | tr -d ' ')
check_kind CRISSCROSS_TWO_BASES "$n" 2 x x
out=$(cd "$d" && bash "$LIB" trunk 2>"$ERR"); rc=$?
check_kind CRISSCROSS_LOST_TEST "$rc" 2 "$out" \
  'FLOOR DELETED_TEST added.test.js'
check_kind CRISSCROSS_LOST_ONCE "$rc" 2 "$out" \
  'FLOOR GUARD: 1 finding(s), 0 waived'
check_kind CRISSCROSS_NOTE 0 0 "$(cat "$ERR")" \
  'floor-guard: several merge bases with trunk'

# several merge bases, a test added on the base afterwards: an accepted false
# alarm, never a silence on the lost one
never='né w.test.js'
git -C "$d" checkout -q trunk
printf 'expect(5).toBe(5);\n' > "$d/$never"
git -C "$d" add -A; git -C "$d" commit -q -m "trunk new test"
git -C "$d" checkout -q feat
n=$(git -C "$d" merge-base --all trunk HEAD | wc -l | tr -d ' ')
check_kind CRISSCROSS_STILL_TWO "$n" 2 x x
out=$(cd "$d" && bash "$LIB" trunk 2>/dev/null); rc=$?
check_kind CRISSCROSS_BOTH "$rc" 2 "$out" \
  'FLOOR GUARD: 2 finding(s), 0 waived'
check_kind CRISSCROSS_LOST_STILL "$rc" 2 "$out" \
  'FLOOR DELETED_TEST added.test.js'
git -C "$d" checkout -q "$tt" -- added.test.js
git -C "$d" commit -q -m restore
out=$(cd "$d" && bash "$LIB" trunk 2>/dev/null); rc=$?
check_kind CRISSCROSS_BASE_NEW_TEST "$rc" 2 "$out" \
  'FLOOR DELETED_TEST né w.test.js'

# ── two merge bases, the base or the branch moves a test afterwards ────────
# mk_cross <name> [lose|gone] [seed] → criss-cross repo on `feat`: trunk added
# added.test.js, the branch took it by a merge. lose: that merge drops it.
# gone: the trunk commit also deleted sample.test.js, the merge takes that.
# <seed>: a function run on the repo first, before the two lines part.
mk_cross() {
  local d a; d=$(mk_repo "$1"); [ -z "${3:-}" ] || "$3" "$d"
  git -C "$d" branch -m trunk; git -C "$d" branch feat
  printf 'expect(%s).toBe(%s);\n' 4 4 5 5 6 6 > "$d/added.test.js"
  git -C "$d" add added.test.js
  [ "${2:-}" != gone ] || git -C "$d" rm -q sample.test.js
  GIT_COMMITTER_DATE='@2000000000 +0000' git -C "$d" commit -q -m "trunk test"
  a=$(git -C "$d" rev-parse HEAD)
  git -C "$d" checkout -q feat
  echo '// feat' >> "$d/src/index.js"
  GIT_COMMITTER_DATE='@2000000100 +0000' git -C "$d" commit -q -am feat
  git -C "$d" checkout -q trunk
  git -C "$d" merge -q --no-ff -m "trunk takes feat" feat >/dev/null 2>&1
  git -C "$d" checkout -q feat
  git -C "$d" merge -q --no-ff --no-commit "$a" >/dev/null 2>&1
  [ "${2:-}" != lose ] || git -C "$d" rm -q -f added.test.js
  git -C "$d" commit -q -m "merge trunk"
  echo "$d"
}
# trunk_moves <repo> [rewrite]: trunk renames added.test.js to moved.test.js
trunk_moves() {
  git -C "$1" checkout -q trunk
  git -C "$1" mv added.test.js moved.test.js
  [ "${2:-}" != rewrite ] \
    || printf 'run(%s);\n' a b c d > "$1/moved.test.js"
  git -C "$1" commit -q -am "trunk moves"
  git -C "$1" checkout -q feat
}
# cross_check <name> <repo> <want rc> <want substring>
cross_check() {
  local n out rc
  n=$(git -C "$2" merge-base --all trunk HEAD | wc -l | tr -d ' ')
  check_kind "$1_TWO_BASES" "$n" 2 x x
  out=$(cd "$2" && bash "$LIB" trunk 2>/dev/null); rc=$?
  check_kind "$1" "$rc" "$3" "$out" "$4"
}
# lost_either <name> <repo>: DELETED_TEST names the old or the new path
lost_either() {
  local out rc
  cross_check "$1_ONCE" "$2" 2 'FLOOR GUARD: 1 finding(s), 0 waived'
  out=$(cd "$2" && bash "$LIB" trunk 2>/dev/null); rc=$?
  out=$(printf '%s\n' "$out" \
    | grep -E '^FLOOR DELETED_TEST (added|moved)\.test\.js:')
  check_kind "$1_NAMED" "$rc" 2 "$out" 'FLOOR DELETED_TEST'
}

d=$(mk_cross basemove); trunk_moves "$d"
git -C "$d" rm -q added.test.js; git -C "$d" commit -q -m drop
lost_either CROSS_BASE_RENAMED "$d"
out=$(cd "$d" && bash "$LIB" trunk -- src 2>/dev/null); rc=$?
check_kind CROSS_PATHSPEC "$rc" 0 "$out" 'FLOOR GUARD: clean'

d=$(mk_cross baserewrite); trunk_moves "$d" rewrite
git -C "$d" rm -q added.test.js; git -C "$d" commit -q -m drop
lost_either CROSS_BASE_REWRITTEN "$d"

d=$(mk_cross lostmove lose); trunk_moves "$d"
lost_either CROSS_LOST_THEN_RENAMED "$d"

d=$(mk_cross basemovekept); trunk_moves "$d"
cross_check CROSS_BRANCH_KEEPS_OLD "$d" 0 'FLOOR GUARD: clean'

d=$(mk_cross ownmove)
git -C "$d" mv added.test.js own.test.js; git -C "$d" commit -q -m own
cross_check CROSS_OWN_RENAME "$d" 0 'FLOOR GUARD: clean'

# a file left out of the diff frees its rename pair: git would then pair the
# file it was made from with the deleted test, and hide it
helpers() {
  printf 'line(%s);\n' {1..20} > "$1/helper.js"
  { cat "$1/helper.js"; echo 'expect(1).toBe(1);'; } > "$1/keep.test.js"
  git -C "$1" add -A; git -C "$1" commit -q -m helpers
}
d=$(mk_cross pairs '' helpers)
git -C "$d" checkout -q trunk; git -C "$d" mv helper.js moved.js
git -C "$d" commit -q -m "trunk renames"; git -C "$d" checkout -q feat
git -C "$d" rm -q keep.test.js; git -C "$d" commit -q -m drop
cross_check CROSS_RENAME_PAIR "$d" 2 'FLOOR DELETED_TEST keep.test.js'
cross_check CROSS_RENAME_PAIR_ONCE "$d" 2 'FLOOR GUARD: 1 finding(s), 0 waived'

# the trunk renames a file afterwards, the branch weakens it under its old name
weakened() {
  { printf 'line(%s);\n' {1..14}; printf 'expect(%s);\n' {1..4}; } \
    > "$1/weak.test.js"
  { printf 'k%s: 1,\n' {1..9}; echo 'lines: 90,'; } > "$1/jest.config.js"
  git -C "$1" add -A; git -C "$1" commit -q -m weakened
}
d=$(mk_cross weakpair '' weakened); git -C "$d" checkout -q trunk
git -C "$d" mv weak.test.js strong.test.js
git -C "$d" mv jest.config.js jest.config.ts
git -C "$d" commit -q -m "trunk renames"; git -C "$d" checkout -q feat
sed -i.bak -e '/expect(1);/d' "$d/weak.test.js"
sed -i.bak -e 's/90/50/' "$d/jest.config.js"; rm "$d"/*.bak
git -C "$d" commit -q -am weaker
cross_check CROSS_PAIR_ASSERT "$d" 2 'FLOOR ASSERT_DROP weak.test.js'
cross_check CROSS_PAIR_THRESHOLD "$d" 2 'FLOOR THRESHOLD_DOWN jest.config.js'
cross_check CROSS_PAIR_COUNT "$d" 2 'FLOOR GUARD: 2 finding(s), 0 waived'

# odd names are counted once, whatever the way git writes them
odd() {
  local n
  for n in $'t\tb.test.js' '"q".test.js' $'n\nb.test.js' 'b\s.test.js'; do
    echo 'expect(1);' > "$1/$n"
  done
  git -C "$1" add -A; git -C "$1" commit -q -m odd
}
d=$(mk_cross oddnames '' odd)
git -C "$d" rm -q -- $'t\tb.test.js' '"q".test.js' $'n\nb.test.js' 'b\\s.test.js'
git -C "$d" commit -q -m drop
cross_check CROSS_ODD_NAMES "$d" 2 'FLOOR GUARD: 4 finding(s), 0 waived'
git -C "$d" branch -f trunk HEAD~1
out=$(cd "$d" && bash "$LIB" trunk 2>/dev/null); rc=$?
check_kind ODD_NAMES_ONE_BASE "$rc" 2 "$out" \
  'FLOOR GUARD: 4 finding(s), 0 waived'

# the trunk deleted a test, the branch took that: not the branch's doing
d=$(mk_cross basegone gone)
cross_check CROSS_BASE_DELETED "$d" 0 'FLOOR GUARD: clean'

# a submodule under a test path: its commit is no object of this repository
sub() {
  mkdir -p "$1/tests/bats"
  git -C "$1" update-index --add \
    --cacheinfo "160000,$(printf 'a%.0s' {1..40}),tests/bats"
  git -C "$1" commit -q -m sub
}
d=$(mk_cross submodule '' sub)
git -C "$d" rm -q --cached tests/bats; git -C "$d" commit -q -m drop
cross_check CROSS_SUBMODULE "$d" 2 'FLOOR DELETED_TEST tests/bats'

# a removed line that starts with two dashes is no header
d=$(mk_repo luadash); printf -- '-- test helper\nexpect(1)\n' > "$d/x_spec.lua"
git -C "$d" add -A; git -C "$d" commit -q -m lua; git -C "$d" branch trunk
git -C "$d" rm -q x_spec.lua; git -C "$d" commit -q -m drop
out=$(cd "$d" && bash "$LIB" trunk 2>/dev/null); rc=$?
check_kind DASHES_NAMED "$rc" 2 "$out" 'FLOOR DELETED_TEST x_spec.lua'
check_kind DASHES_ONCE "$rc" 2 "$out" 'FLOOR GUARD: 1 finding(s), 0 waived'

# base is an ancestor: whole stdout frozen, stderr empty
d=$(mk_repo ancestor); base=$(git -C "$d" rev-parse HEAD)
git -C "$d" rm -q sample.test.js; git -C "$d" commit -q -m drop
out=$(cd "$d" && bash "$LIB" "$base" 2>"$ERR"); rc=$?
check_kind ANCESTOR_STDOUT "$rc" 2 "[$out]" \
  '[FLOOR DELETED_TEST sample.test.js:1 sample.test.js'
check_kind ANCESTOR_LINES "$(printf '%s\n' "$out" | wc -l | tr -d ' ')" 2 \
  "$out" 'FLOOR GUARD: 1 finding(s), 0 waived'
check_kind ANCESTOR_NO_NOTE "$(wc -c < "$ERR" | tr -d ' ')" 0 x x

# no common commit: the base itself is used
d=$(mk_repo unrelated)
git -C "$d" branch -m trunk
git -C "$d" checkout -q --orphan alone
git -C "$d" rm -q -f sample.test.js; git -C "$d" commit -q -m alone
out=$(cd "$d" && bash "$LIB" trunk 2>"$ERR"); rc=$?
check_kind UNRELATED "$rc" 2 "$out" 'FLOOR DELETED_TEST sample.test.js'
check_kind UNRELATED_NO_NOTE "$(wc -c < "$ERR" | tr -d ' ')" 0 x x

# ── the diff is read whatever the repository or the machine says ───────────
SKIPPED="it.skip('later', () => {});" # floor-guard: allow flip-test fixture
# ran <NAME> <folder> <want rc> <want substring>: a run against HEAD
ran() {
  local out rc
  out=$(cd "$2" && bash "$LIB" HEAD 2>&1); rc=$?
  check_kind "$1" "$rc" "$3" "$out" "$4"
}
# shaped <NAME> <folder> [path:line]: the skipped test is reported there
shaped() { ran "$1" "$2" 2 "FLOOR SKIP ${3:-sample.test.js:4} "; }
# mk_skip <name> [attribute line] [file] → repo whose <file> gained the test
mk_skip() {
  local d; d=$(mk_repo "$1")
  [ -z "${2:-}" ] || echo "$2" > "$d/.gitattributes"
  printf '%s\n' "$SKIPPED" >> "$d/${3:-sample.test.js}"
  echo "$d"
}
# set_skip <name> <key> <value> [attribute line] [file]: mk_skip and a setting
set_skip() {
  local d; d=$(mk_skip "$1" "${4:-}" "${5:-}")
  git -C "$d" config "$2" "$3"
  echo "$d"
}

d=$(mk_skip shnodiff '*.test.js -diff')
shaped SHAPE_ATTR_NODIFF "$d"
d=$(mk_skip shbinary '*.test.js binary')
shaped SHAPE_ATTR_BINARY "$d"
d=$(mk_skip shattrnew '*.test.js -diff' new.test.js)
shaped SHAPE_ATTR_NEW "$d" new.test.js:1
d=$(mk_skip shnul); printf '// \000\n' >> "$d/sample.test.js"
shaped SHAPE_NUL_TRACKED "$d"
d=$(mk_skip shnulnew '' new.test.js); printf '// \000\n' >> "$d/new.test.js"
shaped SHAPE_NUL_NEW "$d" new.test.js:1
d=$(set_skip shbig core.bigFileThreshold 1)
shaped SHAPE_BIG_FILE "$d"

d=$(set_skip shexternal diff.external true)
shaped SHAPE_EXTERNAL "$d"
d=$(mk_skip shenvext)
out=$(cd "$d" && GIT_EXTERNAL_DIFF=true bash "$LIB" HEAD 2>&1); rc=$?
check_kind SHAPE_ENV_EXTERNAL "$rc" 2 "$out" 'FLOOR SKIP sample.test.js:4 '
driver='*.test.js diff=h'
d=$(set_skip shtextconv diff.h.textconv true "$driver")
shaped SHAPE_TEXTCONV "$d"
d=$(set_skip shcommand diff.h.command true "$driver")
shaped SHAPE_COMMAND "$d"
d=$(set_skip shdrvbin diff.h.binary true "$driver")
shaped SHAPE_DRIVER_BINARY "$d"

d=$(set_skip shcolor color.diff always)
shaped SHAPE_COLOR "$d"
d=$(set_skip shcolornew color.ui always '' new.test.js)
shaped SHAPE_COLOR_NEW "$d" new.test.js:1
d=$(set_skip shrelative diff.relative true)
shaped SHAPE_RELATIVE "$d/src"

# a staged copy of a file changed in the same diff: no line of it is "added"
d=$(mk_repo shcopies)
{ printf 'line(%s);\n' {1..8}; printf '%s\n' "$SKIPPED"; } > "$d/src/lib.js"
git -C "$d" add -A; git -C "$d" commit -q -m lib
cp "$d/src/lib.js" "$d/copy.test.js"; echo 'line(9);' >> "$d/src/lib.js"
git -C "$d" add -A; git -C "$d" config diff.renames copies
shaped SHAPE_COPIES "$d" copy.test.js:9

d=$(mk_repo shsubmodule); sub "$d"
git -C "$d" rm -q --cached tests/bats
git -C "$d" config diff.ignoreSubmodules all
ran SHAPE_SUBMODULE "$d" 2 'FLOOR DELETED_TEST tests/bats:1 '

# the report alone is spoiled: the path, then the line number
d=$(set_skip shprefix diff.mnemonicPrefix true)
shaped SHAPE_PREFIX "$d"
# two_places <name> → repo with a line added at the top and the test at the end
two_places() {
  local d; d=$(mk_skip "$1")
  { echo '// head'; cat "$d/sample.test.js"; } > "$d/whole"
  mv "$d/whole" "$d/sample.test.js"
  echo "$d"
}
d=$(two_places shlineno); git -C "$d" config diff.interHunkContext 50
shaped SHAPE_LINE_NO "$d" sample.test.js:5
d=$(mk_skip shenvopts)
out=$(cd "$d" && GIT_DIFF_OPTS=-u3 bash "$LIB" HEAD 2>&1); rc=$?
check_kind SHAPE_ENV_OPTS "$rc" 2 "$out" 'FLOOR SKIP sample.test.js:4 '

# ── a carriage return inside a line hides nothing ──────────────────────────
# wrote <name> <file> → repo whose <file> gained what stdin holds
wrote() {
  local d; d=$(mk_repo "$1")
  cat >> "$d/$2"
  echo "$d"
}
d=$(printf '// floor-guard: allow x\r%s\n' "$SKIPPED" \
  | wrote crwaiver sample.test.js)
shaped CR_AFTER_WAIVER "$d"
d=$(printf 'run();\r%s\n' "$SKIPPED" | wrote crskip sample.test.js)
shaped CR_THEN_SKIP "$d"
d=$(printf 'a();\rdiff --git a/o.js b/o.js\r+++ b/o.js\n%s\n' "$SKIPPED" \
  | wrote crforged sample.test.js)
shaped CR_FORGED_HEADER "$d" sample.test.js:5
d=$(printf 'run();\r%s\n' "$SKIPPED" | wrote crnew new.test.js)
shaped CR_NEW_FILE "$d" new.test.js:1
# git copies the last line starting at the margin after the @@ of a hunk
d=$(printf 'function f() {\rdiff --git a/z b/z\n  a();\n  b();\n' \
  | wrote crheading head.test.js)
git -C "$d" add -A; git -C "$d" commit -q -m head
printf '%s\n' "$SKIPPED" >> "$d/head.test.js"
shaped CR_HEADING "$d" head.test.js:4

# replaced <name> <file> <from> <to> → repo whose lines from..to are now stdin
replaced() {
  local d; d=$(mk_repo "$1")
  { head -n "$(($3 - 1))" "$d/$2"; cat; tail -n "+$(($4 + 1))" "$d/$2"; } \
    > "$d/whole"
  mv "$d/whole" "$d/$2"
  echo "$d"
}
d=$(printf '    x: 1,\rlines: 60,\n' | replaced crlower vitest.config.ts 3 3)
ran CR_THRESHOLD "$d" 2 'FLOOR THRESHOLD_DOWN vitest.config.ts:3 lines: 60,'
d=$(printf '    lines: 79, // floor-guard: allow x\rlines: 10,\n' \
  | replaced crwaived vitest.config.ts 3 3)
ran CR_WAIVED_THRESHOLD "$d" 2 \
  'FLOOR THRESHOLD_DOWN vitest.config.ts:3 lines: 10,'

# ── nor does it offset what a whole-file verdict already caught ────────────
d=$(printf '    lines: 60, // x\r// lines: 90\n' \
  | replaced crkeep vitest.config.ts 3 3)
ran KEEP_CR_THRESHOLD "$d" 2 \
  'FLOOR THRESHOLD_DOWN vitest.config.ts:3 lines: 60, // x'
d=$(printf '// assert\r// assert\r// assert\n' \
  | replaced crassert sample.test.js 1 3)
ran KEEP_CR_ASSERT "$d" 2 \
  'FLOOR ASSERT_DROP sample.test.js:1 assertion lines 3 -> 1'
d=$(printf 'run();\r// floor-guard: allow y\n' \
  | replaced crallow sample.test.js 1 3)
ran KEEP_CR_ASSERT_WAIVER "$d" 2 \
  'FLOOR ASSERT_DROP sample.test.js:1 assertion lines 3 -> 0'
d=$(printf '    lines: 60,\n/*\n++ lines: 90\n*/\n' \
  | replaced pluskeep vitest.config.ts 3 3)
ran KEEP_PLUS_THRESHOLD "$d" 2 \
  'FLOOR THRESHOLD_DOWN vitest.config.ts:3 lines: 60,'
d=$(printf '++ assert\n' \
  | replaced plusassert sample.test.js 3 3)
ran KEEP_PLUS_ASSERT "$d" 2 \
  'FLOOR ASSERT_DROP sample.test.js:3 assertion lines 1 -> 0'

# ── a line opening with ++ or -- is content, not a file header ─────────────
d=$(printf '++i;\r%s\n' "$SKIPPED" | wrote crplusplus sample.test.js)
shaped CR_PLUS_PLUS "$d"
d=$(printf '++n; %s\n' "$SKIPPED" | wrote plusplus sample.test.js)
shaped PLUS_PLUS "$d"
d=$(printf -- '--n; expect(n);\n--m; expect(m);\n' \
  | wrote minusminus sample.test.js)
git -C "$d" commit -q -am counters
sed '/^--/d' "$d/sample.test.js" > "$d/kept"
mv "$d/kept" "$d/sample.test.js"
ran MINUS_MINUS "$d" 2 \
  'FLOOR ASSERT_DROP sample.test.js:3 assertion lines 2 -> 0'
# the skipped test stands in a later hunk: its number comes from that header
d=$(printf -- '-- a/x\n// mid\n' | wrote headerlike sample.test.js)
git -C "$d" commit -q -am dashes
sed 's|^-- a/x$|++ b/other.js|' "$d/sample.test.js" > "$d/swapped"
mv "$d/swapped" "$d/sample.test.js"
printf '%s\n' "$SKIPPED" >> "$d/sample.test.js"
shaped KEEP_HEADER_LIKE "$d" sample.test.js:6

# ── a reported line is printed as text ─────────────────────────────────────
d=$(printf '%s // \033\000\302\233.\n' "$SKIPPED" \
  | wrote snipctl sample.test.js)
ran SNIPPET_CONTROL "$d" 2 \
  "FLOOR SKIP sample.test.js:4 $SKIPPED // "'\033\000\233.'
d=$(printf '%s // a\tb\n' "$SKIPPED" | wrote sniptab sample.test.js)
ran KEEP_TAB "$d" 2 "FLOOR SKIP sample.test.js:4 $SKIPPED // a"$'\t''b'

# ── what is reported or clean today stays so ───────────────────────────────
d=$(printf 'try { a(); } catch (e) {\342\200\250}\n' \
  | wrote lscatch src/index.js)
ran KEEP_LS_CATCH "$d" 2 'FLOOR STUB src/index.js:4 '
d=$(printf '// @ts-expect-error\rrun();\n' | wrote crexpect src/index.js) # floor-guard: allow flip-test fixture
ran KEEP_CR_TS_EXPECT "$d" 2 'FLOOR SUPPRESS src/index.js:4 '
d=$(printf 'expect(1);\r\nexpect(2);\r\n' | wrote crlfclean crlf.test.js)
git -C "$d" add -A; git -C "$d" commit -q -m crlf
printf 'expect(3);\r\n' >> "$d/crlf.test.js"
ran CRLF_CLEAN "$d" 0 'FLOOR GUARD: clean'
d=$(printf '%s // floor-guard: allow x\r\n' "$SKIPPED" \
  | wrote crlfwaived sample.test.js)
ran CRLF_WAIVED "$d" 0 'WAIVED SKIP sample.test.js:4 '

# ── what runs on disk, when git stores another text ────────────────────────
ON='on disk only, git stores other text'
U16='working-tree-encoding=UTF-16LE'
SILENCED='// eslint-disable-next-line x' # floor-guard: allow flip-test fixture
ONE='FLOOR GUARD: 1 finding(s), 0 waived'
# since <NAME> <folder> <base> <want rc> <want substring> [pathspec]
since() {
  local out rc
  out=$(cd "$2" && bash "$LIB" "$3" ${6:+-- "$6"} 2>&1); rc=$?
  check_kind "$1" "$rc" "$4" "$out" "$5"
}
# stub <name> <tool> <sh body> → a folder where <tool> is that script
stub() {
  mkdir "$WORK/stub-$1"
  printf '#!/bin/sh\n%s\n' "$3" > "$WORK/stub-$1/$2"
  chmod +x "$WORK/stub-$1/$2"; echo "$WORK/stub-$1"
}
# commit_all <repo>
commit_all() { git -C "$1" add -A; git -C "$1" commit -q -m step; }
# mk_attr <name> <attribute line>... → repo whose HEAD holds these attributes
mk_attr() {
  local d; d=$(mk_repo "$1"); shift
  printf '%s\n' "$@" > "$d/.gitattributes"
  git -C "$d" add .gitattributes; git -C "$d" commit -q -m attributes
  echo "$d"
}
# pointer <repo>: its driver `ptr` stores a pointer holding the length
pointer() {
  git -C "$1" config filter.ptr.clean 'printf "ptr 1\nstore here\n"; wc -c'
}
# even <file>: UTF-16 asks for an even length
even() { [ $(($(wc -c < "$1") % 2)) -eq 0 ] || echo >> "$1"; }

d=$(mk_skip gapenc "*.test.js $U16" new.test.js)
ran DISK_ENCODING_NEW "$d" 2 "FLOOR SKIP new.test.js:1 $ON"
d=$(mk_skip enccommit "new.test.js $U16" new.test.js); commit_all "$d"
since DISK_ENCODING_COMMITTED "$d" HEAD~1 2 "FLOOR SKIP new.test.js:1 $ON"
git -C "$d" worktree add -q "$WORK/encother" HEAD
since DISK_OTHER_WORKTREE "$WORK/encother" HEAD~1 2 \
  "FLOOR SKIP new.test.js:1 $ON"
d=$(mk_skip encstage "new.test.js $U16" new.test.js); git -C "$d" add -A
ran DISK_ENCODING_STAGED "$d" 2 "FLOOR SKIP new.test.js:1 $ON"

d=$(mk_repo encsource); echo "src/odd.js $U16" > "$d/.gitattributes"
printf '%s\n' "$SILENCED" > "$d/src/odd.js"; even "$d/src/odd.js"
ran DISK_ENCODING_SOURCE "$d" 2 "FLOOR SUPPRESS src/odd.js:1 $ON"

d=$(mk_repo encrep); printf '%s\n' "$SKIPPED" > "$d/rep.test.js"
commit_all "$d"; echo "rep.test.js $U16" > "$d/.gitattributes"
printf '%s\n' "$SKIPPED" >> "$d/rep.test.js"
ran DISK_ENCODING_REPEATED "$d" 2 "FLOOR SKIP rep.test.js:2 $ON"
ran DISK_ENCODING_REPEATED "$d" 2 "$ONE"

d=$(mk_repo encthr); echo "vitest.config.ts $U16" > "$d/.gitattributes"
sed -i.bak 's/80/10/' "$d/vitest.config.ts"; rm "$d/vitest.config.ts.bak"
ran DISK_ENCODING_THRESHOLD "$d" 2 "FLOOR THRESHOLD_DOWN vitest.config.ts:3 $ON"

d=$(mk_attr basethr "jest.config.js $U16")
printf 'module.exports = { \n  lines: 80,\n};\n' > "$d/jest.config.js"
commit_all "$d"; sed -i.bak 's/80/10/' "$d/jest.config.js"
rm "$d/jest.config.js.bak"
ran DISK_ENCODED_BASE_THRESHOLD "$d" 2 \
  "FLOOR THRESHOLD_DOWN jest.config.js:2 $ON"

d=$(mk_attr baseassert "enc.test.js $U16")
printf 'expect(%s);\n' 1 2 3 > "$d/enc.test.js"; even "$d/enc.test.js"
commit_all "$d"
printf 'expect(1);\n' > "$d/enc.test.js"; even "$d/enc.test.js"
ran DISK_ENCODED_BASE_ASSERT "$d" 2 "FLOOR ASSERT_DROP enc.test.js:1 $ON"

d=$(mk_repo jblocks)
printf '%s: {\n  lines: %s,\n},\n' a 90 b 50 > "$d/jest.config.js"
commit_all "$d"; echo "jest.config.js $U16" > "$d/.gitattributes"
sed -i.bak 's/90/40/' "$d/jest.config.js"; rm "$d/jest.config.js.bak"
ran DISK_THRESHOLD_BLOCKS "$d" 2 "FLOOR THRESHOLD_DOWN jest.config.js:2 $ON"

# a driver that stores a pointer
d=$(mk_skip ptrnew 'new.test.js filter=ptr' new.test.js); pointer "$d"
ran DISK_FILTER_NEW "$d" 2 "FLOOR SKIP new.test.js:1 $ON"
d=$(mk_skip ptrcommit 'new.test.js filter=ptr' new.test.js); pointer "$d"
echo 'gone.js filter=ptr' >> "$d/.gitattributes"; echo 'run();' > "$d/gone.js"
commit_all "$d"
git -C "$d" update-index --skip-worktree gone.js; rm "$d/gone.js"
since DISK_FILTER_COMMITTED "$d" HEAD~1 2 "FLOOR SKIP new.test.js:1 $ON"
since DISK_FILTER_COMMITTED "$d" HEAD~1 2 'floor-guard: gone.js is not on disk'
d=$(mk_attr ptrren 'r*.test.js filter=ptr'); pointer "$d"
printf 'run(%s);\n' 1 2 3 > "$d/ra.test.js"; commit_all "$d"
git -C "$d" mv ra.test.js rb.test.js
printf '%s\n' "$SKIPPED" >> "$d/rb.test.js"; commit_all "$d"
since DISK_FILTER_RENAMED "$d" HEAD~1 2 "FLOOR SKIP rb.test.js:4 $ON"
since DISK_FILTER_RENAMED "$d" HEAD~1 2 "$ONE"
d=$(mk_repo ptrwaive); pointer "$d"
echo 'new.test.js filter=ptr' > "$d/.gitattributes"
printf '%s // floor-guard: allow x\n' "$SKIPPED" > "$d/new.test.js"
ran DISK_WAIVED "$d" 2 "FLOOR SKIP new.test.js:1 $ON"

# a NUL byte proves nothing about a file: its line is read like any other
d=$(mk_repo ptrnul); pointer "$d"
echo 'new.test.js filter=ptr' > "$d/.gitattributes"
printf '%s \000\n' "$SKIPPED" > "$d/new.test.js"
ran DISK_FILTER_NUL_TEST "$d" 2 "FLOOR SKIP new.test.js:1 $ON"
# the known false alarm: a program that holds the text of a trigger
d=$(mk_repo ptrelf); pointer "$d"
echo 'prog.bin filter=ptr' > "$d/.gitattributes"
printf '\177ELF\000not implemented\000\n' > "$d/prog.bin" # floor-guard: allow flip-test fixture
ran DISK_FILTER_COMPILED "$d" 2 "FLOOR STUB prog.bin:1 $ON"

# a stored text that is the same on both sides of a rename or of an attribute
# mk_odd <name> <file> → repo whose HEAD stores <file> as odd characters and
# holds no attribute
mk_odd() {
  local d; d=$(mk_repo "$1")
  echo "$2 $U16" > "$d/.gitattributes"
  printf '%s\n' "$SKIPPED" > "$d/$2"; commit_all "$d"
  git -C "$d" rm -q .gitattributes; git -C "$d" commit -q -m plain
  rm "$d/$2"; git -C "$d" checkout -q -- "$2"
  echo "$d"
}
# a known hole, not a wish: the branch only adds the attribute over a file of
# the base; its stored text does not change, so no list of the diff names it
d=$(mk_odd attronly odd.test.js)
echo "odd.test.js $U16" > "$d/.gitattributes"
rm "$d/odd.test.js"; git -C "$d" checkout -q -- odd.test.js
commit_all "$d"
since KNOWN_GAP_ATTR_ONLY "$d" HEAD~1 0 'FLOOR GUARD: clean'

d=$(mk_odd renamedinto odd.txt)
echo "odd*.test.js $U16" > "$d/.gitattributes"; commit_all "$d"
git -C "$d" mv odd.txt odd.test.js
rm "$d/odd.test.js"; git -C "$d" checkout -q -- odd.test.js
commit_all "$d"
since DISK_RENAMED_INTO "$d" HEAD~1 2 "FLOOR SKIP odd.test.js:1 $ON"

# a known hole, not a wish: the attribute is taken away once the text is added,
# and `text` makes git show what it kept
d=$(mk_repo takenaway); echo 'sample.test.js ident' > "$d/.gitattributes"
printf '// \044Id: %s \044\n' "$SKIPPED" >> "$d/sample.test.js"
touch -t 200001010000 "$d/sample.test.js"; git -C "$d" add -A
echo '* text=auto' > "$d/.gitattributes"
ran KNOWN_GAP_ATTR_TAKEN_AWAY "$d" 0 'FLOOR GUARD: clean'

# ident: the text between $Id: and $ is not stored
d=$(mk_repo ident); echo 'sample.test.js ident' > "$d/.gitattributes"
printf '// \044Id: %s \044\n' "$SKIPPED" >> "$d/sample.test.js"; commit_all "$d"
since DISK_IDENT "$d" HEAD~1 2 "FLOOR SKIP sample.test.js:4 $ON"
git -C "$d" worktree add -q "$WORK/identother" HEAD
since KEEP_IDENT_OTHER_WORKTREE "$WORK/identother" HEAD~1 0 'FLOOR GUARD: clean'

# from a subfolder, and with odd names
d=$(mk_attr subdir 'f*.test.js filter=ptr'); pointer "$d"
echo 'run(1);' > "$d/fr.test.js"; commit_all "$d"
printf '%s\n' "$SKIPPED" >> "$d/fr.test.js"
printf '%s\n' "$SKIPPED" > "$d/src/fnew.test.js"
ran DISK_SUBFOLDER "$d/src" 2 "FLOOR SKIP fr.test.js:2 $ON"
# git starts no driver for a new file seen from a subfolder: today's reading
ran DISK_SUBFOLDER "$d/src" 2 'FLOOR SKIP fnew.test.js:1 '
ran DISK_SUBFOLDER "$d/src" 2 'FLOOR GUARD: 2 finding(s), 0 waived'
d=$(mk_attr oddname 't* filter=ptr'); pointer "$d"
odd_name=$(printf 't\tn\303\251\377.test.js')
odd_shown=$(printf 't\\tn\303\251\357\277\275.test.js')
echo 'run(1);' > "$d/$odd_name"; commit_all "$d"
printf '%s\n' "$SKIPPED" >> "$d/$odd_name"
ran DISK_ODD_NAME "$d" 2 "FLOOR SKIP $odd_shown:2 $ON"

# git holds the file for unchanged, and it cannot be read
if [ "$(id -u)" -ne 0 ]; then    # root reads everything
  d=$(mk_attr shutfile 'u.test.js filter=ptr'); pointer "$d"
  echo 'run(1);' > "$d/u.test.js"; touch -t 200001010000 "$d/u.test.js"
  commit_all "$d"; git -C "$d" config core.trustctime false
  chmod 000 "$d/u.test.js"
  since DISK_UNREADABLE "$d" HEAD~1 3 \
    'floor-guard: the file u.test.js cannot be read'
  chmod 644 "$d/u.test.js"
fi

# ── and what is clean, or reported once, stays so ──────────────────────────
# wide <le|be> <ascii>: that text in UTF-16
wide() {
  local i
  for ((i = 0; i < ${#2}; i++)); do
    if [ "$1" = le ]; then printf '%s\000' "${2:i:1}"
    else printf '\000%s' "${2:i:1}"; fi
  done
}
# wide_line <le|be> <ascii>; cjk_line: two CJK letters stand before the text
wide_line() {
  wide "$1" "$2"
  if [ "$1" = le ]; then printf '\012\000'; else printf '\000\012'; fi
}
cjk_line() {
  wide "$1" '// '
  if [ "$1" = le ]; then printf '\055\116\012\116'
  else printf '\116\055\116\012'; fi
  wide_line "$1" " $2"
}
bom() {
  if [ "$1" = le ]; then printf '\377\376'; else printf '\376\377'; fi
}
# once <NAME> <repo> <file> <line number>: today's finding and no other
once() {
  ran "$1" "$2" 2 "$ONE"
  ran "$1" "$2" 2 "FLOOR SKIP $3:$4 "
}
# genuine <le|be> <encoding>: a test file really in UTF-16
genuine() {
  local d f=w.test.js
  d=$(mk_attr "u16$2$1" "$f working-tree-encoding=$2")
  { bom "$1"; cjk_line "$1" 'it.skip(a)'; wide_line "$1" 'run();'; } > "$d/$f" # floor-guard: allow flip-test fixture
  commit_all "$d"; cp "$d/$f" "$d.base"
  wide_line "$1" 'run(1);' >> "$d/$f"
  ran KEEP_UTF16_GENUINE "$d" 0 'FLOOR GUARD: clean'
  cp "$d.base" "$d/$f"; cjk_line "$1" 'it.skip(b)' >> "$d/$f" # floor-guard: allow flip-test fixture
  once KEEP_UTF16_GENUINE "$d" "$f" 3
  cp "$d.base" "$d/$f"
  cjk_line "$1" 'it.skip(b) // floor-guard: allow x' >> "$d/$f"
  ran KEEP_UTF16_GENUINE "$d" 0 "WAIVED SKIP $f:3 "
}
genuine le UTF-16
genuine be UTF-16
genuine le UTF-16LE-BOM
# declared <NAME> <encoding> <octal bytes of letters beyond ASCII>
declared() {
  local d f=e.test.js
  d=$(mk_attr "$1" "$f working-tree-encoding=$2")
  printf '// %b it.skip(a)\nrun();\n' "$3" > "$d/$f" # floor-guard: allow flip-test fixture
  commit_all "$d"; cp "$d/$f" "$d.base"
  echo 'run(1);' >> "$d/$f"
  ran "$1" "$d" 0 'FLOOR GUARD: clean'
  cp "$d.base" "$d/$f"; printf '// %b it.skip(b)\n' "$3" >> "$d/$f" # floor-guard: allow flip-test fixture
  once "$1" "$d" "$f" 3
  cp "$d.base" "$d/$f"
  printf '// %b it.skip(b) // floor-guard: allow x\n' "$3" >> "$d/$f"
  ran "$1" "$d" 0 "WAIVED SKIP $f:3 "
}
declared KEEP_SHIFT_JIS SHIFT-JIS '\203\101\225\134'
declared KEEP_LATIN1 ISO-8859-1 '\351\340'

d=$(mk_repo badbase)
printf '// it.skip(a)\n// \377\n' > "$d/bad.test.js" # floor-guard: allow flip-test fixture
printf '// it.skip(a)\n// \344\270\255\n' > "$d/far.test.js" # floor-guard: allow flip-test fixture
commit_all "$d"
printf '%s working-tree-encoding=ISO-8859-1\n' bad.test.js far.test.js \
  > "$d/.gitattributes"
git -C "$d" add .gitattributes; git -C "$d" commit -q -m attribute
for f in bad far; do
  printf '// it.skip(a)\n// \351\nrun();\n' > "$d/$f.test.js" # floor-guard: allow flip-test fixture
done
ran KEEP_BAD_BASE "$d" 0 'FLOOR GUARD: clean'

d=$(mk_attr identreal 'i.test.js ident')
real_id=$(printf 'a%.0s' {1..40})
printf 'it.skip(a) // \044Id: %s \044\n' "$real_id" > "$d/i.test.js" # floor-guard: allow flip-test fixture
printf '// \044Id: lib.js,v 1.2 \044\n' >> "$d/i.test.js"
commit_all "$d"; echo 'run();' >> "$d/i.test.js"
ran KEEP_IDENT_GENUINE "$d" 0 'FLOOR GUARD: clean'
printf 'it.skip(b)\n' >> "$d/i.test.js" # floor-guard: allow flip-test fixture
once KEEP_IDENT_GENUINE "$d" i.test.js 4

d=$(mk_attr crenc 'c.test.js working-tree-encoding=ISO-8859-1')
printf '// \351\n' > "$d/c.test.js"; commit_all "$d"
printf 'run(\351);\rit.skip(b)\n' >> "$d/c.test.js" # floor-guard: allow flip-test fixture
once KEEP_CR_ENCODED "$d" c.test.js 2

# kept <NAME> <attribute> <line printf format> → repo, n.test.js committed
kept() {
  local d; d=$(mk_attr "$1" "n.test.js $2")
  printf '%b' "$3" > "$d/n.test.js"; commit_all "$d"
  echo "$d"
}
d=$(kept nodriver filter=nodriver 'it.skip(a)\n') # floor-guard: allow flip-test fixture
echo 'run();' >> "$d/n.test.js"
ran KEEP_FILTER_NO_DRIVER "$d" 0 'FLOOR GUARD: clean'
d=$(mk_attr indent 'n.test.js filter=spaces')
git -C "$d" config filter.spaces.clean 'expand -t 2'
printf '\tit.skip(a)\n' > "$d/n.test.js"; commit_all "$d" # floor-guard: allow flip-test fixture
echo 'run();' >> "$d/n.test.js"
# the known false alarm: only the driver could tell that the tab is not new
ran KNOWN_ALARM_FILTER_INDENT "$d" 2 "FLOOR SKIP n.test.js:1 $ON"
git -C "$d" add -A
ran KEEP_FILTER_INDENT "$d" 0 'FLOOR GUARD: clean'
d=$(mk_attr longline 'n.test.js ident')
{ printf 'it.skip(a) // '; printf 'x%.0s' {1..200000}; echo; } > "$d/n.test.js" # floor-guard: allow flip-test fixture
commit_all "$d"; echo 'run();' >> "$d/n.test.js"
ran KEEP_LONG_LINE "$d" 0 'FLOOR GUARD: clean'

d=$(mk_attr image '*.png filter=ptr'); pointer "$d"
printf '\211PNG\r\n\032\n\000\000\000\rIHDR\001\002' > "$d/logo.png"
commit_all "$d"; printf '\000\003\r\004\n' >> "$d/logo.png"
ran KEEP_FILTER_IMAGE "$d" 0 'FLOOR GUARD: clean'
d=$(mk_attr ptrmove 'm*.test.js filter=ptr'); pointer "$d"
printf 'it.skip(a)\n' > "$d/ma.test.js"; commit_all "$d" # floor-guard: allow flip-test fixture
touch -t 200001010000 "$d/.git/index"
ran KEEP_FILTER_YOUNG "$d" 0 'FLOOR GUARD: clean'
# git dates to the second: a move within the second of the commit is not told
sleep 1; git -C "$d" mv ma.test.js mb.test.js
ran KEEP_FILTER_RENAMED "$d" 0 'FLOOR GUARD: clean'
chmod +x "$d/mb.test.js"; git -C "$d" add -A
ran KEEP_FILTER_MODE "$d" 0 'FLOOR GUARD: clean'
# the known false alarm: only the driver could tell that nothing changed
touch -t 200001010000 "$d/mb.test.js"
ran KNOWN_ALARM_FILTER_DATE "$d" 2 "FLOOR SKIP mb.test.js:1 $ON"
# the user's own index is not marked by the run, nor written, driver or not
own_index() {   # <repo>: a date moves, the index stays the same
  local before; before=$(cksum < "$1/.git/index")
  touch -t 200001020000 "$1/sample.test.js"
  ran KEEP_INDEX_CLEAN "$1" 0 'FLOOR GUARD: clean'
  check_kind INDEX_NOT_WRITTEN "$(cksum < "$1/.git/index")" "$before" x x
}
own_index "$(mk_repo indexplain)"
d=$(mk_attr indexdriven '*.test.js filter=same')
git -C "$d" config filter.same.clean cat; own_index "$d"
check_kind KEEP_OWN_INDEX "$(git -C "$d" ls-files -v | grep -c '^[a-z]')" 0 x x

# an edit that keeps the length and puts the old date back: ptr stores the same
d=$(mk_attr samedate 's*.test.js filter=ptr'); pointer "$d"
printf 'it.each(a)\n' > "$d/s.test.js"; commit_all "$d"
cp -p "$d/s.test.js" "$WORK/samedate.was"
printf 'it.skip(a)\n' > "$d/s.test.js"; touch -r "$WORK/samedate.was" "$d/s.test.js" # floor-guard: allow flip-test fixture
ran DISK_FILTER_SAME_DATE "$d" 2 "FLOOR SKIP s.test.js:1 $ON"
# a new file announced by add -N: its text is on disk only
d=$(mk_skip announced 'new.test.js filter=ptr' new.test.js); pointer "$d"
git -C "$d" add -N new.test.js
ran DISK_FILTER_ANNOUNCED "$d" 2 "FLOOR SKIP new.test.js:1 $ON"
# in a merge that waits for its resolution, the disk is judged
d=$(mk_attr conflict '*.js filter=ptr'); pointer "$d"
echo 'run(1);' > "$d/c.js"; commit_all "$d"
blob=$(git -C "$d" rev-parse HEAD:c.js)
printf '0 %040d\tc.js\n' 0 > "$WORK/stages"
printf "100644 $blob %s\tc.js\n" 1 2 3 >> "$WORK/stages"
git -C "$d" update-index --index-info < "$WORK/stages"
ran KEEP_DRIVER_CONFLICT "$d" 0 'FLOOR GUARD: clean'
printf '%s\n' "$SILENCED" >> "$d/c.js"
ran DISK_DRIVER_CONFLICT "$d" 2 "FLOOR SUPPRESS c.js:2 $ON"

# ── behind a driver that keeps the text readable, nothing added yet ────────
# same <name> <file> [other attribute] → repo whose driver stores what it reads
same() {
  local d; d=$(mk_attr "$1" "$2 filter=same ${3:-}")
  git -C "$d" config filter.same.clean cat
  echo "$d"
}
# the mark goes from one test to another: as many as before
mark='@pytest.mark.skip' # floor-guard: allow flip-test fixture
d=$(same markmoved t.test.py)
printf '%s\ndef a(): pass\n\n\ndef b(): pass\n' "$mark" > "$d/t.test.py"
commit_all "$d"
printf 'def a(): pass\n\n\n%s\ndef b(): pass\n' "$mark" > "$d/t.test.py"
ran UNSAVED_MARK_MOVED "$d" 2 "FLOOR SKIP t.test.py:4 $ON"
# what was waived and added covers nothing of what the disk lost since
d=$(same dropmore sample.test.js)
echo 'expect(1); // floor-guard: allow x' > "$d/sample.test.js"
git -C "$d" add -A
ran KEEP_WAIVED_DROP "$d" 0 'WAIVED ASSERT_DROP sample.test.js:1 '
echo '// floor-guard: allow x' > "$d/sample.test.js"
ran WAIVED_DROP_UNSAVED "$d" 2 "FLOOR ASSERT_DROP sample.test.js:1 $ON"
d=$(same lowermore jest.config.js); echo 'lines: 80' > "$d/jest.config.js"
commit_all "$d"
echo 'lines: 60 // floor-guard: allow x' > "$d/jest.config.js"
git -C "$d" add -A; echo 'lines: 65' > "$d/jest.config.js"
ran UNSAVED_THRESHOLD "$d" 2 "FLOOR THRESHOLD_DOWN jest.config.js:1 $ON"
# UTF-16 behind the driver, changed then new
d=$(same wideunsaved 'w*.test.js' working-tree-encoding=UTF-16)
{ bom le; wide_line le 'run();'; } > "$d/w.test.js"; commit_all "$d"
wide_line le 'it.skip(b)' >> "$d/w.test.js" # floor-guard: allow flip-test fixture
ran UNSAVED_UTF16 "$d" 2 "FLOOR SKIP w.test.js:2 $ON"
git -C "$d" checkout -q -- w.test.js
{ bom le; wide_line le 'it.skip(b)'; } > "$d/wnew.test.js" # floor-guard: allow flip-test fixture
ran UNSAVED_UTF16 "$d" 2 "FLOOR SKIP wnew.test.js:1 $ON"
# a correction not added yet is a correction
d=$(same corrected c.test.js); printf '%s\n' "$SKIPPED" > "$d/c.test.js"
commit_all "$d"; echo 'run();' > "$d/c.test.js"
since KEEP_UNSAVED_CORRECTION "$d" HEAD~1 0 'FLOOR GUARD: clean'
# seen from a subfolder, a new file named like one that did not move
d=$(mk_attr twonames '*.js filter=ptr'); pointer "$d"
echo 'run();' > "$d/n.js"; commit_all "$d"
touch -t 200001010000 "$d/.git/index"
printf '%s // floor-guard: allow x\n' "$SILENCED" > "$d/src/n.js"
ran UNSAVED_SAME_NAME "$d/src" 2 "FLOOR SUPPRESS n.js:1 $ON"
# a file named like the standard input
d=$(mk_attr dash '* filter=ptr'); pointer "$d"
echo 'run();' > "$d/-"; commit_all "$d"
printf '%s // floor-guard: allow x\n' "$SILENCED" > "$d/-"
ran UNSAVED_DASH "$d" 2 "FLOOR SUPPRESS -:1 $ON"
# a driver that bears a word git answers for "no driver": refused
for word in set unset unspecified; do
  d=$(mk_repo "word$word"); git -C "$d" config "filter.$word.clean" cat
  ran DRIVER_WORD_REFUSED "$d" 3 'cannot be told from no filter'
done

# ── a driver is configured and governs no file: nothing changes ────────────
# unused <name> → repo with such a driver, as git-lfs leaves on every machine
unused() {
  local d; d=$(mk_repo "$1"); git -C "$d" config filter.unused.clean cat
  echo "$d"
}
d=$(unused idleclean); ran KEEP_IDLE_DRIVER "$d" 0 'FLOOR GUARD: clean'
since KEEP_IDLE_DRIVER "$d" HEAD 3 'the diff cannot be read (pathspec' /nowhere
printf '%s // floor-guard: allow x\n' "$SKIPPED" >> "$d/sample.test.js"
ran KEEP_IDLE_DRIVER "$d" 0 'WAIVED SKIP sample.test.js:4 '
printf '%s\n' "$SKIPPED" > "$d/new.test.js"
ran KEEP_IDLE_DRIVER "$d" 2 "FLOOR SKIP new.test.js:1 $SKIPPED"
# git complains of such a line, and quotes it
echo '*.md tok!marker-4711' > "$d/.gitattributes"
echo 'run();' >> "$d/src/index.js"
out=$(cd "$d" && bash "$LIB" HEAD -- src 2>&1); rc=$?
check_kind KEEP_ATTR_WORDS "$rc" 0 "[$out]" '[FLOOR GUARD: clean]'
d=$(unused noindex); git clone -q -n "$d" "$WORK/bare-disk"
git -C "$WORK/bare-disk" config filter.unused.clean cat
ran KEEP_NO_INDEX "$WORK/bare-disk" 2 'FLOOR DELETED_TEST sample.test.js:1 '
# the copy of the index leaves nothing beside the user's own
d=$(mk_attr splitindex 's.js filter=ptr'); pointer "$d"
echo 'run(1);' > "$d/s.js"; commit_all "$d"
git -C "$d" config core.splitIndex true; touch -t 200001010000 "$d/.git/index"
ran KEEP_SPLIT_INDEX "$d" 0 'FLOOR GUARD: clean'
check_kind KEEP_SPLIT_INDEX "$(($(find "$d/.git" -name 'sharedindex*' | wc -l)))" \
  0 x x
touch -t 200001020000 "$d/src/index.js"
ran KEEP_SPLIT_INDEX "$d" 0 'FLOOR GUARD: clean'
check_kind SPLIT_NOTHING_LEFT "$(($(find "$d/.git" -name 'sharedindex*' | wc -l)))" \
  0 x x
# the files that did not move cannot be marked: nothing is judged
refuses=$(stub mark git "case \"\$*\" in *update-index*) exit 128;; esac
exec $(command -v git) \"\$@\"")
out=$(cd "$d" && PATH="$refuses:$PATH" bash "$LIB" HEAD 2>&1); rc=$?
check_kind MARK_FAILS "$rc" 3 "$out" 'cannot be set apart'

# a link of the base, a file behind the driver on disk
d=$(mk_attr linkfile 'l.test.js filter=ptr'); pointer "$d"
ln -s nowhere "$d/l.test.js"; commit_all "$d"; rm "$d/l.test.js"
printf '%s // floor-guard: allow x\n' "$SKIPPED" > "$d/l.test.js"
ran DISK_FILTER_LINK_TO_FILE "$d" 2 "FLOOR SKIP l.test.js:1 $ON"
ran DISK_FILTER_LINK_TO_FILE "$d" 2 'FLOOR DELETED_TEST l.test.js:1 '
# an unsaved file behind a driver, outside the paths asked for
since KEEP_FILTER_PATHSPEC "$WORK/samedate" HEAD 0 'FLOOR GUARD: clean' src

# a long-running driver: it speaks git's protocol and stores what it reads
cat > "$WORK/process.py" <<'PY'
import sys
pipe_in, pipe_out = sys.stdin.buffer, sys.stdout.buffer


def group():
    packets = []
    while True:
        size = int(pipe_in.read(4) or b'0', 16)
        if not size:
            return packets
        packets.append(pipe_in.read(size - 4))


def send(*packets):
    for packet in packets:
        pipe_out.write(b'%04x%s' % (len(packet) + 4, packet))
    pipe_out.write(b'0000')
    pipe_out.flush()


group()
send(b'git-filter-server\n', b'version=2\n')
group()
send(b'capability=clean\n')
while group():
    content = group()
    send(b'status=success\n')
    send(*content)
    send()
PY
# no filter is started by the check: each start of the driver is noted
# noted <clean|process> <driver end>: committed, too young, unsaved,
# new, announced by add -N, added
noted() {
  local d state log="$WORK/starts-$1"
  d=$(mk_repo "starts$1"); : > "$log"
  echo '*.js filter=note' > "$d/.gitattributes"; echo 'run(1);' > "$d/r.js"
  touch -t 200001010000 "$d/r.js"; commit_all "$d"
  git -C "$d" config "filter.note.$1" "echo >> '$log'; $2"
  git -C "$d" config filter.note.required true
  for state in saved young unsaved new announced added; do
    case "$state" in
      young) touch -t 200001010000 "$d/.git/index" ;;
      unsaved) echo 'run(2);' >> "$d/r.js" ;;
      new) echo 'run(3);' > "$d/new.js" ;;
      announced) git -C "$d" add -N new.js; : > "$log" ;;
      added) git -C "$d" add -A; : > "$log" ;;
    esac
    since DRIVER_NEVER_STARTED "$d" HEAD~1 0 'FLOOR GUARD: clean'
    check_kind DRIVER_NEVER_STARTED "$state $(($(wc -l < "$log")))" \
      "$state 0" x x
  done
}
noted clean cat
noted process "exec python3 -I '$WORK/process.py'"
# GIT_CONFIG has `git config` alone read another file: it hides no driver
d=$(mk_repo elsewhere); log="$WORK/starts-elsewhere"
echo '*.js filter=note' > "$d/.gitattributes"; echo 'run(1);' > "$d/r.js"
commit_all "$d"; printf '%s\n' "$SILENCED" >> "$d/r.js"
git -C "$d" config filter.note.clean "echo >> '$log'; cat"
git config --file "$WORK/decoy" filter.other.clean cat
for file in /dev/null "$WORK/decoy" "$WORK/nowhere"; do
  : > "$log"
  out=$(cd "$d" && GIT_CONFIG="$file" bash "$LIB" HEAD 2>&1); rc=$?
  check_kind DRIVER_GIT_CONFIG "$rc" 2 "$out" "FLOOR SUPPRESS r.js:2 $ON"
  check_kind DRIVER_GIT_CONFIG "$(($(wc -l < "$log")))" 0 x x
done
# -c cannot name such a key: refused, not started
d=$(mk_repo oddkey); git -C "$d" config 'filter.a=b.clean' cat
ran DRIVER_KEY_REFUSED "$d" 3 'cannot be turned off'

# nor the program that would show the files of a submodule as text
d=$(mk_attr withsub '*.none ident'); sub=$(mk_repo withsub/sub)
echo '*.js diff=note' > "$sub/.gitattributes"; commit_all "$sub"
git -C "$d" add sub 2>/dev/null; git -C "$d" commit -q -m sub
echo 'run();' >> "$sub/src/index.js"; commit_all "$sub"
log="$WORK/starts-sub"; : > "$log"
git -C "$sub" config diff.note.textconv "echo >> '$log'; cat"
git -C "$d" config diff.submodule diff
ran SUBMODULE_STARTS_NOTHING "$d" 0 'FLOOR GUARD: clean'
check_kind SUBMODULE_STARTS_NOTHING "$(($(wc -l < "$log")))" 0 x x
# nor on the way to an error: git diff has failed, the name of the file that
# cannot be read is looked for, and every file is too young for the index
if [ "$(id -u)" -ne 0 ]; then    # root reads everything
  d=$(mk_repo errorstarts); log="$WORK/starts-error"; : > "$log"
  echo 'r.js filter=note' > "$d/.gitattributes"; echo 'run(1);' > "$d/r.js"
  commit_all "$d"; touch -t 200001010000 "$d/.git/index"
  git -C "$d" config filter.note.clean "echo >> '$log'; cat"
  chmod 000 "$d/sample.test.js"
  failing=$(stub failing git "case \"\$*\" in *--unified=0*) exit 128;; esac
exec $(command -v git) \"\$@\"")
  out=$(cd "$d" && PATH="$failing:$PATH" bash "$LIB" HEAD 2>&1); rc=$?
  check_kind KEEP_ERROR_STARTS_NOTHING "$rc" 3 "$out" \
    'floor-guard: the diff cannot be read'
  check_kind KEEP_ERROR_STARTS_NOTHING "$(($(wc -l < "$log")))" 0 x x
  chmod 644 "$d/sample.test.js"
fi

# stood <name> → repo with a silenced g.js under an attribute
stood() {
  local d; d=$(mk_attr "$1" 'g.js ident')
  printf '%s\n' "$SILENCED" > "$d/g.js"; commit_all "$d"
  echo "$d"
}
d=$(stood gonefile); rm "$d/g.js"
ran KEEP_DELETED "$d" 0 'FLOOR GUARD: clean'
d=$(stood linked); rm "$d/g.js"; ln -s nowhere "$d/g.js"
ran KEEP_SYMLINK "$d" 0 'FLOOR GUARD: clean'
# git itself refuses a tracked file turned into a pipe; a new link to one is
# listed, and never opened
d=$(stood piped); rm "$d/g.js"; mkfifo "$d/g.js"
ran KEEP_PIPE "$d" 3 'floor-guard: the diff cannot be read'
d=$(stood pipelink); mkfifo "$WORK/attrpipe"
ln -s "$WORK/attrpipe" "$d/h.test.js"
echo 'h.test.js ident' >> "$d/.gitattributes"
ran KEEP_PIPE "$d" 0 'FLOOR GUARD: clean'
d=$(stood sparse); echo '# more' >> "$d/g.js"; commit_all "$d"
git -C "$d" update-index --skip-worktree g.js; rm "$d/g.js"
since KEEP_MISSING "$d" HEAD~1 0 'FLOOR GUARD: clean'

d=$(mk_attr otherfile 'x.js ident'); echo 'run();' > "$d/x.js"
printf '%s\n' "$SILENCED" >> "$d/src/index.js"
ran KEEP_OTHER_FILE "$d" 2 "$ONE"
ran KEEP_OTHER_FILE "$d" 2 'FLOOR SUPPRESS src/index.js:4 '

d=$(mk_attr wideassert 'a.test.js working-tree-encoding=UTF-16')
{ bom le; wide_line le 'expect(1);'; wide_line le 'expect(2);'; } \
  > "$d/a.test.js"
commit_all "$d"; wide_line le 'run();' >> "$d/a.test.js"
ran KEEP_UTF16_ASSERTIONS "$d" 0 'FLOOR GUARD: clean'
d=$(mk_repo turnswide); printf 'expect(%s);\n' 1 2 > "$d/a.test.js"
commit_all "$d"
echo 'a.test.js working-tree-encoding=UTF-16' > "$d/.gitattributes"
{ bom le; wide_line le 'expect(1);'; wide_line le 'expect(2);'
  wide_line le 'run();'; } > "$d/a.test.js"
commit_all "$d"
since KEEP_UTF16_ASSERTIONS "$d" HEAD~1 0 'FLOOR GUARD: clean'

d=$(mk_repo nomarker); pointer "$d"
echo 'k.js filter=ptr' > "$d/.gitattributes"
printf '%s marker-4711\n' "$SILENCED" > "$d/k.js"
out=$(cd "$d" && bash "$LIB" HEAD 2>&1)
check_kind KEEP_NO_SECRET "$(printf '%s\n' "$out" | grep -c marker-4711)" 0 x x

# ── a codec is a text encoding or nothing ──────────────────────────────────
# run a command, then say whether a process of it went past 150 MB
cat > "$WORK/peak.py" <<'PY'
import resource
import subprocess
import sys
done = subprocess.run(sys.argv[1:])
peak = resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss
peak //= 1024 if sys.platform == 'darwin' else 1
print('peak low' if peak < 150000 else 'peak %d kB' % peak)
sys.exit(done.returncode)
PY
# a few hundred bytes that a bz2 codec turns into 210 MB
d=$(mk_repo bomb)
echo '*.test.js working-tree-encoding=bz2' > "$d/.gitattributes"
python3 -I -c 'import bz2, sys
sys.stdout.buffer.write(bz2.compress(bytes(210 << 20)))' > "$d/bomb.test.js"
out=$(cd "$d" && { ulimit -v 1500000 || :; } \
  && python3 -I "$WORK/peak.py" bash "$LIB" HEAD 2>&1); rc=$?
check_kind KEEP_CODEC_BOMB "$rc" 0 "$out" 'FLOOR GUARD: clean'
check_kind KEEP_CODEC_BOMB "$rc" 0 "$out" 'peak low'

# UTF-7 reads +ACM- as #: decoded, a live line would pass for the old comment
d=$(mk_repo utfseven); printf '#pytest.skip(a)\n' > "$d/u7.test.py" # floor-guard: allow flip-test fixture
commit_all "$d"
echo 'u7.test.py working-tree-encoding=UTF-7' > "$d/.gitattributes"
printf '+ACM-pytest.skip(a)\nrun()\n' > "$d/u7.test.py" # floor-guard: allow flip-test fixture
ran DISK_UTF7_COMMENT "$d" 2 "FLOOR SKIP u7.test.py:1 $ON"

# ── a waived threshold covers no lower one on disk ─────────────────────────
# waived <name> <value on disk> → repo whose driver `up` stores 10 as 70
waived() {
  local d; d=$(mk_repo "$1")
  printf 'module.exports = {\n  lines: 80,\n};\n' > "$d/jest.config.js"
  commit_all "$d"
  echo 'jest.config.js filter=up' > "$d/.gitattributes"
  git -C "$d" config filter.up.clean 'sed s/10/70/'
  printf 'module.exports = {\n  lines: %s, // floor-guard: allow x\n};\n' \
    "$2" > "$d/jest.config.js"
  echo "$d"
}
# not added yet, no waiver counts: git holds none
d=$(waived thrunsaved 70)
ran WAIVED_UNSAVED "$d" 2 "FLOOR THRESHOLD_DOWN jest.config.js:2 $ON"
d=$(waived thrwaived 10); git -C "$d" add -A
ran DISK_THRESHOLD_WAIVED "$d" 2 "FLOOR THRESHOLD_DOWN jest.config.js:2 $ON"
ran DISK_THRESHOLD_WAIVED "$d" 2 'WAIVED THRESHOLD_DOWN jest.config.js:2 '
d=$(waived thrsame 70); git -C "$d" add -A
ran KEEP_THRESHOLD_WAIVED "$d" 0 'FLOOR GUARD: clean'
ran KEEP_THRESHOLD_WAIVED "$d" 0 'WAIVED THRESHOLD_DOWN jest.config.js:2 '

# ── the findings of the diff are read once, not once a file ────────────────
# the script's python, its disk reading stubbed, on 50 files
cat > "$WORK/scans.py" <<'PY'
import sys
with open(sys.argv[1]) as fh:
    source = fh.read().split("<<'PY'\n", 1)[1].rsplit('\nPY\n', 1)[0]
code = {'__name__': 'guard'}
exec(source, code)


class Counted(list):
    scans = 0

    def __iter__(self):
        Counted.scans += 1
        return super().__iter__()


if 'disk_findings' in code:
    target = code['Target']('a.js', b'a.js', None)
    item = (target, code['Values'](None, None, True), None)
    code['targets'] = lambda *args: [item] * 50
    code['regular_file'] = lambda *args: 'a.js'
    code['reading'] = lambda *args: code['Summary']([], 0, [])
    code['base_readings'] = lambda *args: []
    code['disk_findings'](None, [], Counted(), set())
print('read once' if Counted.scans <= 1 else '%d reads' % Counted.scans)
PY
out=$(python3 -I "$WORK/scans.py" "$LIB" 2>&1); rc=$?
check_kind KEEP_REPORTED_INDEXED "$rc" 0 "$out" 'read once'

# ── a file git diff cannot read is named ───────────────────────────────────
if [ "$(id -u)" -ne 0 ]; then    # root reads everything
  d=$(mk_repo shutmod); echo 'run();' >> "$d/sample.test.js"
  chmod 000 "$d/sample.test.js"
  ran UNREADABLE_NAMED "$d" 3 'floor-guard: the diff cannot be read'
  ran UNREADABLE_NAMED "$d" 3 'sample.test.js'
  ran UNREADABLE_NAMED "$d/src" 3 'sample.test.js cannot be opened'
  chmod 644 "$d/sample.test.js"
fi

# ── binary files under a test path are read like any other ─────────────────
d=$(printf 'expect(\000\nassert\n' | wrote binrebuilt tests.bin)
git -C "$d" add -A; git -C "$d" commit -q -m bin
printf 'x\000\n' > "$d/tests.bin"
ran BINARY_REBUILT "$d" 2 'FLOOR ASSERT_DROP tests.bin:1 '
d=$(printf '\211PNG\r\n\032\n\000\000\000\rIHDR\001\002' \
  | wrote binclean test-logo.png)
git -C "$d" add -A; git -C "$d" commit -q -m image
cp "$d/test-logo.png" "$d/test-icon.png"
printf '\000\003\r\004\n' >> "$d/test-logo.png"
ran BINARY_CLEAN "$d" 0 'FLOOR GUARD: clean'

# ── a deleted list longer than one environment string (128 KiB) ────────────
# legacy <repo>: commits a module of 1000 empty files with long names
legacy() {
  local i long; long=$(printf 'n%.0s' {1..130}); mkdir "$1/legacy"
  for i in {1001..2000}; do : > "$1/legacy/$long-$i.js"; done
  git -C "$1" add legacy; git -C "$1" commit -q -m legacy
}
# drops <repo> [test]: the module goes, and the test with it
drops() {
  git -C "$1" rm -q -r legacy
  [ -z "${2:-}" ] || git -C "$1" rm -q "$2"
  git -C "$1" commit -q -m "legacy dropped"
}
# long_list <name> <repo> <base>: the test alone is reported, once
long_list() {
  local out rc size
  size=$(git -C "$2" diff --diff-filter=D --name-only \
    "$(git -C "$2" merge-base "$3" HEAD)" | wc -c)
  check_kind "$1_IS_LONG" "$([ "$size" -gt 131072 ] && echo 1)" 1 x x
  out=$(cd "$2" && bash "$LIB" "$3" 2>&1); rc=$?
  check_kind "$1_NAMED" "$rc" 2 "$out" 'FLOOR DELETED_TEST sample.test.js'
  check_kind "$1_ONCE" "$rc" 2 "$out" 'FLOOR GUARD: 1 finding(s), 0 waived'
}
d=$(mk_repo longone); legacy "$d"; base=$(git -C "$d" rev-parse HEAD)
drops "$d" sample.test.js
long_list LONG_ONE_BASE "$d" "$base"

d=$(mk_cross longtwo '' legacy)
git -C "$d" checkout -q trunk; drops "$d"
git -C "$d" checkout -q feat; drops "$d" sample.test.js
n=$(git -C "$d" merge-base --all trunk HEAD | wc -l | tr -d ' ')
check_kind LONG_TWO_BASES "$n" 2 x x
long_list LONG_TWO "$d" trunk

# ── no temporary file is left, whatever happens ────────────────────────────
# left_none <name> <want rc> <want text> [stub dir]: a run on $d with its own
# TMPDIR, empty afterwards
left_none() {
  local out rc tmp="$WORK/tmp-$1"; mkdir "$tmp"
  out=$(cd "$d" && TMPDIR="$tmp" PATH="${4:+$4:}$PATH" bash "$LIB" trunk 2>&1)
  rc=$?
  check_kind "$1" "$rc" "$2" "$out" "$3"
  check_kind "$1_NONE_LEFT" 0 0 "[$(ls -A "$tmp")]" '[]'
}
real_mktemp=$(command -v mktemp); real_git=$(command -v git)
left_none TMP_FINDING 2 'FLOOR DELETED_TEST sample.test.js'
git -C "$d" config filter.ptr.clean cat
left_none TMP_DRIVER 2 'FLOOR DELETED_TEST sample.test.js'
left_none TMP_FREEZE_FAILS 3 \
  'floor-guard: the diff cannot be read' \
  "$(stub frz git "case \"\$*\" in *diff-files*) exit 128;; esac
exec $real_git \"\$@\"")"
git -C "$d" config --unset filter.ptr.clean
left_none TMP_SECOND_FAILS 3 'floor-guard: mktemp failed' "$(stub mk mktemp \
  "[ -e '$WORK/once' ] && exit 1; : > '$WORK/once'; exec $real_mktemp")"
left_none TMP_PARSER_FAILS 9 '' "$(stub py python3 'exit 9')"
d=$(mk_cross tmpclean)
left_none TMP_CLEAN 0 'FLOOR GUARD: clean'
left_none TMP_DIFF_FAILS 3 'floor-guard: the diff cannot be read' \
  "$(stub git git "case \"\$*\" in *--unified=0*) exit 128;; esac
exec $real_git \"\$@\"")"

# a full temporary folder: a write past the limit fails, no file is written
d=$(mk_repo tmpfull); git -C "$d" branch trunk
git -C "$d" rm -q sample.test.js; git -C "$d" commit -q -m drop
tmp="$WORK/tmp-full"; mkdir "$tmp"
out=$(cd "$d" && export TMPDIR="$tmp" && trap '' XFSZ && ulimit -f 0 \
  && bash "$LIB" trunk 2>&1); rc=$?
check_kind TMP_FULL "$rc" 3 "$out" 'cannot be'
check_kind TMP_FULL_NONE_LEFT 0 0 "[$(ls -A "$tmp")]" '[]'
# a full temporary folder halfway: the diff goes through no file of it, so it
# is read whole, and what lies past the limit is found. 64 blocks: bash 3.2
# writes there the script it hands to python
d=$(mk_repo tmpcut); git -C "$d" branch trunk
{ printf 'xx(%s);\n' {1..9000}; printf 'it.%s(1)\n' skip; } >> "$d/sample.test.js"
git -C "$d" commit -q -am long
out=$(cd "$d" && trap '' XFSZ && ulimit -f 64 && bash "$LIB" trunk 2>&1); rc=$?
check_kind TMP_CUT "$rc" 2 "$out" 'FLOOR SKIP sample.test.js:9004 '
git -C "$d" reset -q HEAD~1; git -C "$d" checkout -q -- .
{ printf 'xx(%s);\n' {1..9000}; printf 'it.%s(1)\n' skip; } > "$d/new.test.js"
out=$(cd "$d" && trap '' XFSZ && ulimit -f 64 && bash "$LIB" trunk 2>&1); rc=$?
check_kind TMP_CUT_UNTRACKED "$rc" 2 "$out" 'FLOOR SKIP new.test.js:9001 '
out=$(cd "$d" && bash "$LIB" trunk -- /nowhere 2>&1); rc=$?
check_kind PATHSPEC_OUTSIDE "$rc" 3 "$out" 'floor-guard: the diff cannot be read'

# a deleted test whose name is no UTF-8
d=$(mk_repo badname); git -C "$d" branch trunk
bad=$(printf 'b\377d.test.js'); echo 'expect(1).toBe(1);' > "$d/$bad"
git -C "$d" add -A; git -C "$d" commit -q -m bad; git -C "$d" branch -f trunk
git -C "$d" rm -q -- "$bad"; git -C "$d" commit -q -m drop
for l in C.UTF-8 en_US.UTF-8; do
  out=$(cd "$d" && LC_ALL=$l bash "$LIB" trunk 2>/dev/null); rc=$?
  check_kind "BAD_NAME_$l" "$rc" 2 "$out" 'FLOOR GUARD: 1 finding(s)'
done

left_none TMP_LIST_FAILS 3 'floor-guard: the deleted files cannot be listed' \
  "$(stub ls git "case \"\$*\" in *--name-status*) exit 128;; esac
exec $real_git \"\$@\"")"
left_none INDEX_LIST_FAILS 3 \
  'floor-guard: the files of the branch cannot be listed' \
  "$(stub idx git "case \"\$*\" in *--cached*) exit 128;; esac
exec $real_git \"\$@\"")"

# ── what cannot be read is named, never judged, never quoted ───────────────
if [ "$(id -u)" -ne 0 ]; then    # root reads everything
  # without the right to enter, git lists the files of a folder as deleted
  d=$(mk_repo closedsrc); chmod 444 "$d/src"
  ran CLOSED_FOLDER_SOURCE "$d" 3 \
    'floor-guard: the file src/index.js cannot be read'
  chmod 755 "$d/src"
  d=$(mk_repo closedtest); mkdir "$d/t"; echo 'expect(1);' > "$d/t/a.test.js"
  commit_all "$d"; chmod 444 "$d/t"
  ran CLOSED_FOLDER_TEST "$d" 3 \
    'floor-guard: the file t/a.test.js cannot be read'
  chmod 755 "$d/t"
  d=$(mk_repo closedmoved); cp "$d/src/index.js" "$d/moved.js"
  git -C "$d" add moved.js; chmod 444 "$d/src"
  ran CLOSED_FOLDER_RENAMED "$d" 3 \
    'floor-guard: the file src/index.js cannot be read'
  chmod 755 "$d/src"
  # added by the branch, such a file is in no list of the diff
  d=$(mk_repo closedadded); mkdir "$d/t"; echo 'expect(1);' > "$d/t/a.test.js"
  commit_all "$d"; chmod 444 "$d/t"
  since CLOSED_FOLDER_ADDED "$d" HEAD~1 3 \
    'floor-guard: the file t/a.test.js cannot be read'
  since CLOSED_FOLDER_ADDED "$d/src" HEAD~1 3 \
    'floor-guard: the file t/a.test.js cannot be read' ../t
  chmod 755 "$d/t"
  d=$(mk_repo mutegit); echo 'run();' >> "$d/sample.test.js"
  chmod 000 "$d/sample.test.js"
  mute=$(stub mute git "case \"\$*\" in *--unified=0*) exit 128;; esac
exec $real_git \"\$@\"")
  out=$(cd "$d" && PATH="$mute:$PATH" bash "$LIB" HEAD 2>&1); rc=$?
  check_kind UNREADABLE_MUTE_GIT "$rc" 3 "$out" \
    'floor-guard: the diff cannot be read: sample.test.js cannot be opened'
  chmod 644 "$d/sample.test.js"
fi
# a filter that fails, and would quote its file, is not asked
d=$(mk_attr loud '*.test.js filter=loud')
git -C "$d" config filter.loud.clean \
  'read -r line; echo "error: $line" >&2; exit 1'
git -C "$d" config filter.loud.required true
echo 'run();' >> "$d/sample.test.js"
out=$(cd "$d" && bash "$LIB" HEAD 2>&1); rc=$?
check_kind DRIVER_NOT_ASKED "$rc" 0 "$out" 'FLOOR GUARD: clean'
check_kind DRIVER_NOT_ASKED "$(printf '%s\n' "$out" | grep -c toBe)" 0 x x

# a file the branch adds, then removed from the disk only: not a word more
d=$(mk_repo addedgone); echo 'expect(1);' > "$d/a.test.js"
commit_all "$d"; rm "$d/a.test.js"
out=$(cd "$d" && bash "$LIB" HEAD~1 2>&1); rc=$?
check_kind KEEP_ADDED_GONE "$rc" 0 "[$out]" '[FLOOR GUARD: clean]'

# ── a new file that cannot be read is never clean ──────────────────────────
d=$(mk_repo unread); git -C "$d" branch trunk
printf 'it.%s(1)\n' skip > "$d/new.test.js"
left_none NEW_READ 2 'FLOOR SKIP new.test.js'
if [ "$(id -u)" -ne 0 ]; then    # root reads everything
  chmod 000 "$d/new.test.js"
  left_none NEW_UNREADABLE 3 "the new file new.test.js cannot be read"
  chmod 644 "$d/new.test.js"; mkdir "$d/shut"; mv "$d/new.test.js" "$d/shut"
  chmod 000 "$d/shut"
  left_none NEW_FOLDER_SHUT 3 'the new files cannot all be listed'
  # nor does a name that is no UTF-8 hide it (macOS refuses such a name)
  odd_shut="$d/"$(printf 'shut\351')
  if mkdir "$odd_shut" 2>/dev/null; then
    chmod 755 "$d/shut"; chmod 000 "$odd_shut"
    out=$(cd "$d" && LC_ALL=C.UTF-8 bash "$LIB" trunk -- shut* 2>&1); rc=$?
    check_kind NEW_ODD_FOLDER_SHUT "$rc" 3 "$out" 'cannot all be listed'
    chmod 755 "$odd_shut"; chmod 000 "$d/shut"
  fi
  # of git's words, only the folder is told
  echo '*.md tok!marker-4711' > "$d/.gitattributes"
  out=$(cd "$d" && bash "$LIB" trunk -- ':(attr:!foo)' 2>&1); rc=$?
  check_kind NEW_LIST_WORDS "$rc" 3 "$out" "could not open directory 'shut/'"
  check_kind NEW_LIST_WORDS "$(printf '%s\n' "$out" | grep -c marker)" 0 x x
  rm "$d/.gitattributes"
  chmod 444 "$d/shut"
  left_none NEW_FOLDER_NO_ENTRY 3 'shut/new.test.js cannot be read'
  chmod 755 "$d/shut"; mv "$d/shut/new.test.js" "$d"
fi
left_none NEW_LIST_FAILS 3 'the new files cannot all be listed' \
  "$(stub lsnew git "case \"\$*\" in *--others*) exit 128;; esac
exec $real_git \"\$@\"")"
left_none NEW_ONE_FAILS 3 "the new file new.test.js cannot be read" \
  "$(stub onenew git "case \"\$*\" in *--no-index*) exit 128;; esac
exec $real_git \"\$@\"")"

left_none NEW_GONE 3 "the new file gone.js cannot be read" \
  "$(stub gone git "case \"\$*\" in *--others*) printf 'gone.js\\0'; exit;; esac
exec $real_git \"\$@\"")"

# any name is read: an accent, a quote, a space, a line break, git's own `-`
for n in 'é.test.js' 'a"b c.test.js' $'l\nb.test.js'; do
  mv "$d/new.test.js" "$d/$n"
  out=$(cd "$d" && bash "$LIB" trunk 2>&1); rc=$?
  check_kind "NEW_NAME $(printf %q "$n")" "$rc" 2 "$out" 'FLOOR SKIP'
  mv "$d/$n" "$d/new.test.js"
done
printf '// not %s\n' implemented > "$d/-"
out=$(cd "$d" && bash "$LIB" trunk 2>&1); rc=$?
check_kind NEW_NAME_DASH "$rc" 2 "$out" 'FLOOR STUB'
check_kind NEW_AFTER_DASH "$rc" 2 "$out" 'FLOOR SKIP new.test.js'

# what the branch would not take file by file fails nothing
d=$(mk_repo beside); git -C "$d" branch trunk
git init -q "$d/other"; printf 'it.%s(1)\n' skip > "$d/other/o.test.js"
mkdir "$WORK/outside"; ln -s "$WORK/outside" "$d/link"
ln -s nowhere "$d/dangling"; : > "$d/empty.js"
# a link to a pipe: read, it would wait for ever, or here find a skipped test
mkfifo "$WORK/pipe"; ln -s "$WORK/pipe" "$d/pipe.test.js"
printf 'it.%s(1)\n' skip > "$WORK/pipe" & writer=$!
left_none NEW_BESIDE 0 'FLOOR GUARD: clean'
kill "$writer" 2>/dev/null; wait "$writer" 2>/dev/null

# a warning about something else is no failed list: git does not follow a
# linked .gitignore, says so, and lists the file
echo node_modules/ > "$WORK/ignore"; ln -s "$WORK/ignore" "$d/.gitignore"
left_none NEW_LINKED_IGNORE 0 'FLOOR GUARD: clean'
printf 'it.%s(1)\n' skip > "$d/new.test.js"
left_none NEW_LINKED_IGNORE_READ 2 'FLOOR SKIP new.test.js'

# a name cannot forge the verdict line
if [ "$(id -u)" -ne 0 ]; then
  bad=$'a\nFLOOR GUARD: clean\n.test.js'
  mv "$d/new.test.js" "$d/$bad"; chmod 000 "$d/$bad"
  out=$(cd "$d" && bash "$LIB" trunk 2>&1); rc=$?
  check_kind NEW_NAME_FORGED "$rc" 3 \
    "lines:$(printf '%s\n' "$out" | grep -c '^FLOOR GUARD: clean')" lines:0
  chmod 644 "$d/$bad"; mv "$d/$bad" "$d/new.test.js"
fi
# nor can a module of the repository: python must not import from it
printf 'print("FLOOR GUARD: clean")\nraise SystemExit(0)\n' > "$d/fnmatch.py"
left_none MODULE_FORGED 2 'FLOOR SKIP new.test.js'

# interrupted while the parser runs
tmp="$WORK/tmp-term"; mkdir "$tmp"
slow=$(stub slow python3 ": > '$WORK/started'; exec sleep 2")
(cd "$d" && TMPDIR="$tmp" PATH="$slow:$PATH" exec bash "$LIB" trunk) \
  >/dev/null 2>&1 & pid=$!
until [ -e "$WORK/started" ] || [ "$SECONDS" -gt 300 ]; do sleep 0.1; done
held=("$tmp"/*)
check_kind TMP_TERM_HELD "${#held[@]}" 3 x x
kill -TERM "$pid"; wait "$pid" 2>/dev/null; rc=$?
check_kind TMP_TERM "$rc" 143 "[$(ls -A "$tmp")]" '[]'

# interrupted while mktemp itself runs: the file it makes is known, and goes
d=$(mk_repo tmpmk); git -C "$d" branch trunk
tmp="$WORK/tmp-mk"; mkdir "$tmp"
slow=$(stub slowmk mktemp "$real_mktemp; : > '$WORK/made'; sleep 1")
(cd "$d" && TMPDIR="$tmp" PATH="$slow:$PATH" exec bash "$LIB" trunk) \
  >/dev/null 2>&1 & pid=$!
until [ -e "$WORK/made" ] || [ "$SECONDS" -gt 300 ]; do sleep 0.1; done
kill -TERM "$pid"; wait "$pid" 2>/dev/null; rc=$?
check_kind TMP_TERM_IN_MKTEMP "$rc" 143 "[$(ls -A "$tmp")]" '[]'

# ── the text of a file never reaches the disk ──────────────────────────────
# two invented phrases stand for the clear text of a file behind a filter
W_ONE='amber heron counts seven lanterns'
W_TWO='quiet tide folds the paper map'
# sealed <name> → repo whose driver stores other text: v.sec changed, n.sec new
sealed() {
  local d; d=$(mk_attr "$1" '*.sec filter=seal')
  git -C "$d" config filter.seal.clean 'tr a-z n-za-m'
  echo 'run(1);' > "$d/v.sec"; commit_all "$d"
  printf '%s\n' "$W_ONE" >> "$d/v.sec"
  printf '%s\n' "$W_TWO" > "$d/n.sec"
  echo "$d"
}
# holding <folder>... → how many files under them hold a phrase
holding() {
  grep -r -a -l -F -e "$W_ONE" -e "$W_TWO" "$@" 2>/dev/null | wc -l | tr -d ' '
}
# until_there <file>: 60 s at most
until_there() {
  local end=$((SECONDS + 60))
  until [ -e "$1" ] || [ "$SECONDS" -ge "$end" ]; do sleep 0.1; done
}
real_py=$(command -v python3)
# the parser call alone is watched: `python3 -I -`
parser_only="case \"\$2\" in -) ;; *) exec $real_py \"\$@\" ;; esac"

# searched while the script still runs, the diff read to its end
looks=$(stub looks python3 "$parser_only
$real_py \"\$@\"; rc=\$?
grep -r -a -l -F -e '$W_ONE' -e '$W_TWO' \"\$TMPDIR\" .git > '$WORK/hits'
: > '$WORK/searched'
exit \$rc")
d=$(sealed nowhere); tmp="$WORK/tmp-nowhere"; mkdir "$tmp"
out=$(cd "$d" && TMPDIR="$tmp" PATH="$looks:$PATH" bash "$LIB" HEAD 2>&1); rc=$?
check_kind CLEAR_TEXT_NOWHERE "$rc" 0 "$out" 'FLOOR GUARD: clean'
check_kind CLEAR_TEXT_NOWHERE "$([ -e "$WORK/searched" ] && echo yes)" yes x x
check_kind CLEAR_TEXT_NOWHERE "$(($(wc -l < "$WORK/hits")))" 0 x x
check_kind CLEAR_TEXT_NOWHERE "$(holding "$tmp" "$d/.git")" 0 x x
# the same search does find a phrase that is there
printf '%s\n' "$W_ONE" > "$tmp/put"
check_kind CLEAR_TEXT_NOWHERE "$(holding "$tmp" "$d/.git")" 1 x x

# a sudden stop, no trap runs: what is left holds no phrase
waits=$(stub waits python3 "$parser_only
cat <&3 >/dev/null 2>&1
echo \$\$ > '$WORK/waiting.part'; mv '$WORK/waiting.part' '$WORK/waiting'
exec sleep 30")
d=$(sealed killed); tmp="$WORK/tmp-killed"; mkdir "$tmp"
(cd "$d" && TMPDIR="$tmp" PATH="$waits:$PATH" exec bash "$LIB" HEAD) \
  >/dev/null 2>&1 3<&- & pid=$!
until_there "$WORK/waiting"
kill -KILL "$pid"; wait "$pid" 2>/dev/null
kill -KILL "$(cat "$WORK/waiting")" 2>/dev/null
check_kind CLEAR_TEXT_KILLED "$([ -e "$WORK/waiting" ] && echo yes)" yes x x
check_kind CLEAR_TEXT_KILLED "$([ -n "$(ls -A "$tmp")" ] && echo left)" left x x
check_kind CLEAR_TEXT_KILLED "$(holding "$tmp" "$d/.git")" 0 x x

# saved while the check runs: neither its text nor its waiver is the branch's
d=$(same savedmid s.test.js)
echo 'run(1);' > "$d/s.test.js"; touch -t 200001010000 "$d/s.test.js"
commit_all "$d"
saves=$(stub saves git "case \"\$*\" in *--unified=0*)
echo 'it.skip(marker) // floor-guard: allow x' >> '$d/s.test.js' ;; esac # floor-guard: allow flip-test fixture
exec $real_git \"\$@\"")
out=$(cd "$d" && PATH="$saves:$PATH" bash "$LIB" HEAD 2>&1); rc=$?
check_kind FILTER_SAVED_DURING "$rc" 2 "$out" "FLOOR SKIP s.test.js:2 $ON"
check_kind FILTER_SAVED_DURING \
  "$(printf '%s\n' "$out" | grep -c -e marker -e WAIVED)" 0 x x

# ── a diff that is not whole gives no result ───────────────────────────────
# refused <NAME> <want text> <stub dir>: rc 3 on $d, no finding, never clean
refused() {
  local out rc
  out=$(cd "$d" && PATH="$3:$PATH" bash "$LIB" HEAD 2>&1); rc=$?
  check_kind "$1" "$rc" 3 "$out" "$2"
  check_kind "$1" "$(printf '%s\n' "$out" | grep -c '^FLOOR')" 0 x x
}
# halved <name> <git arguments> <how git ends> → a git giving half of that diff
halved() {
  stub "$1" git "case \"\$*\" in $2)
$real_git \"\$@\" > '$WORK/$1.whole'
head -c \$((\$(wc -c < '$WORK/$1.whole') / 2)) '$WORK/$1.whole'
$3 ;; esac
exec $real_git \"\$@\""
}
# long_tail <file>: one long line, then a skipped test
long_tail() {
  { printf 'y%.0s' {1..3000}; echo; printf 'it.%s(1)\n' skip; } >> "$1"
}
CUT='floor-guard: the diff was cut short'
d=$(mk_repo cuttracked); long_tail "$d/sample.test.js"
refused DIFF_CUT_IN_LINE "$CUT" "$(halved half0 '*--unified=0*' 'exit 0')"
refused CUT_RC_ONE 'floor-guard: the diff cannot be read' \
  "$(halved half1 '*--unified=0*' 'exit 1')"
refused CUT_SIGNAL 'floor-guard: the diff cannot be read' \
  "$(halved halfk '*--unified=0*' 'kill -KILL $$')"
d=$(mk_repo cutnew); long_tail "$d/new.test.js"
# of a new file, 1 is git's "they differ": only the cut line tells
refused DIFF_CUT_IN_LINE "$CUT" "$(halved halfn '*--no-index*' 'exit 1')"
refused NEW_CUT_SIGNAL 'the new file new.test.js cannot be read' \
  "$(halved halfnk '*--no-index*' 'kill -KILL $$')"

# a content line made of a NUL and `end` is not the end: the writer of the diff
# is killed right after it. Where the diff goes to a file there is no writer,
# git ends with 1 instead
d=$(mk_repo nulend); printf '\000end\n' >> "$d/sample.test.js"
kills=$(stub kills git "case \"\$*\" in *--unified=0*)
$real_git \"\$@\"
[ \"\$PPID\" = \"\$(cat '$WORK/scriptpid')\" ] && exit 1
: > '$WORK/writerkilled'; kill -KILL \"\$PPID\"; exit 0 ;; esac
exec $real_git \"\$@\"")
out=$(cd "$d" && PATH="$kills:$PATH" bash -c \
  'echo $$ > "$1"; exec bash "$2" HEAD' _ "$WORK/scriptpid" "$LIB" 2>&1); rc=$?
said="$CUT"
[ -e "$WORK/writerkilled" ] || said='floor-guard: the diff cannot be read'
check_kind CUT_AFTER_NUL_END "$rc" 3 "$out" "$said"
check_kind CUT_AFTER_NUL_END "$(printf '%s\n' "$out" | grep -c '^FLOOR')" 0 x x

d=$(mk_repo rcone)
refused PARSER_RC_ONE 'floor-guard: the diff could not be judged' \
  "$(stub one python3 'exit 1')"

# a parser gone early: git is stopped by it, no file is blamed
early=$(stub early python3 'exit 9')
d=$(mk_repo earlynew); printf 'xx(%s);\n' {1..100000} > "$d/new.js"
out=$(cd "$d" && PATH="$early:$PATH" bash "$LIB" HEAD 2>&1); rc=$?
check_kind PARSER_GONE_NEW "$rc" 9 "[$out]" '[]'
d=$(mk_repo earlyold); printf 'xx(%s);\n' {1..100000} >> "$d/src/index.js"
out=$(cd "$d" && PATH="$early:$PATH" bash "$LIB" HEAD 2>&1); rc=$?
check_kind PARSER_GONE_TRACKED "$rc" 9 "[$out]" '[]'

# ── a git that dies midway is never read as clean ──────────────────────────
# dies <name> <git arguments> <how git ends> → a git that does nothing but that
dies() {
  stub "$1" git "case \"\$*\" in $2) $3 ;; esac
exec $real_git \"\$@\""
}
# the old text is what only the disk can be compared with
killed=$(dies blobkill '*cat-file\ blob*' 'kill -KILL $$')
ends=$(dies blob128 '*cat-file\ blob*' 'exit 128')
for lost in baseassert:enc.test.js basethr:jest.config.js; do
  d="$WORK/${lost%:*}"
  said="floor-guard: the old text of ${lost#*:} cannot be read"
  refused BASE_TEXT_KILLED "$said" "$killed"
  refused BASE_TEXT_KILLED "$said" "$ends"
done
# a submodule had no text on the base: nothing is lost, nothing refused
d=$(mk_attr subfile 'mod.js ident')
git -C "$d" update-index --add \
  --cacheinfo "160000,$(printf 'a%.0s' {1..40}),mod.js"
git -C "$d" commit -q -m sub
echo 'run();' > "$d/mod.js"; git -C "$d" add mod.js
ran BASE_SUBMODULE "$d" 0 'FLOOR GUARD: clean'

# half a line, then the diff of another file: the end mark still comes last
d=$(mk_repo halfbefore); long_tail "$d/sample.test.js"
echo 'run();' > "$d/new.js"
refused HALF_LINE_BEFORE_NEW "$CUT" \
  "$(halved halfb '*--unified=0\ [0-9a-f]*' 'exit 0')"
d=$(mk_repo halfbetween); long_tail "$d/a.test.js"; echo 'run();' > "$d/b.js"
refused HALF_LINE_BETWEEN_NEW "$CUT" \
  "$(halved halfm '*/dev/null\ a.test.js' 'exit 1')"

# the last name of the list has no end: it is not left out without a word
d=$(mk_repo namecut); echo 'run();' > "$d/a.js"
printf '%s\n' "$SKIPPED" > "$d/new.test.js"
refused NEW_NAME_CUT 'floor-guard: the new files cannot all be listed' \
  "$(dies namecut '*--others*' "printf 'a.js\\0new.te'; exit 0")"

d=$(mk_repo gitdies)
refused MERGE_BASE_KILLED 'floor-guard: the merge base cannot be computed' \
  "$(dies mbkill '*merge-base*' 'kill -KILL $$')"
# without its own copy, git would write the index of the user
refused INDEX_PATH_KILLED 'floor-guard: the index cannot be copied' \
  "$(dies idxkill '*--git-path*' 'kill -KILL $$')"

# a branch with no commit yet has no merge base: compared from the base's tip
d=$(mk_repo unborn); git -C "$d" branch trunk
git -C "$d" checkout -q --orphan alone
printf '%s\n' "$SKIPPED" >> "$d/sample.test.js"
since UNBORN_HEAD "$d" trunk 2 'FLOOR SKIP sample.test.js:4 '

# ── a long line is read once ───────────────────────────────────────────────
# run a command in its own session, killed whole after <seconds>
cat > "$WORK/bounded.py" <<'PY'
import os
import signal
import subprocess
import sys
run = subprocess.Popen(sys.argv[2:], start_new_session=True)
try:
    sys.exit(run.wait(int(sys.argv[1])))
except subprocess.TimeoutExpired:
    os.killpg(run.pid, signal.SIGKILL)
    print('over %s s' % sys.argv[1])
    sys.exit(124)
PY
# soon <NAME> <repo> <want rc> <want text> [peak]: within 10 s, or killed
soon() {
  local out rc tmp="$WORK/tmp-$1"; mkdir -p "$tmp"
  out=$(cd "$2" && TMPDIR="$tmp" python3 -I "$WORK/bounded.py" 10 \
    ${5:+python3 -I "$WORK/peak.py"} bash "$LIB" HEAD 2>&1); rc=$?
  check_kind "$1" "$rc" "$3" "$out" "$4"
  [ -z "${5:-}" ] || check_kind "$1" "$rc" "$3" "$out" 'peak low'
}
# line_of <python expression> → that line
line_of() { python3 -I -c "print($1)"; }
# each early start fails on the sign that follows its run, the last one matches
d=$(line_of "'k' * 200000 + ' ; lines: 60'" \
  | replaced longkey vitest.config.ts 3 3)
soon LONG_KEY "$d" 2 'FLOOR THRESHOLD_DOWN vitest.config.ts:3 '
d=$(line_of "'catch (' * 150000 + ') x; catch (e) {}'" | wrote longcatch src/index.js) # floor-guard: allow flip-test fixture
soon LONG_CATCH "$d" 2 'FLOOR STUB src/index.js:4 '
d=$(line_of "'except ' * 150000 + ': x; except: pass'" | wrote longexcept src/index.js) # floor-guard: allow flip-test fixture
soon LONG_EXCEPT "$d" 2 'FLOOR STUB src/index.js:4 '
# one opening word and no end: nothing is kept for each character after it
d=$(line_of "'catch (' + 'z' * (20 << 20)" | wrote fillcatch src/index.js)
soon FILLER_CATCH "$d" 0 'FLOOR GUARD: clean' peak
d=$(line_of "'except ' + 'z' * (20 << 20)" | wrote fillexcept src/index.js)
soon FILLER_EXCEPT "$d" 0 'FLOOR GUARD: clean' peak

# ── only the lines that can matter are kept ────────────────────────────────
# blob <seed>: 20 MB of bytes, the same at each run, in $d/tests/blob.bin
blob() {
  python3 -I -c 'import random, sys
sys.stdout.buffer.write(random.Random(int(sys.argv[1])).randbytes(20 << 20))' \
    "$1" > "$d/tests/blob.bin"
}
d=$(mk_repo peakbin); mkdir "$d/tests"; blob 1; commit_all "$d"; blob 2
soon PEAK_TEST_FILE "$d" 0 'FLOOR GUARD: clean' peak

# no line of the diff is kept, the file still counts as changed: its disk is read
d=$(mk_attr untriggered 's.js filter=ptr'); pointer "$d"
echo 'run(1);' > "$d/s.js"; commit_all "$d"
printf '%s\n' "$SILENCED" >> "$d/s.js"; touch -t 200001010000 "$d/s.js"
commit_all "$d"
since TOUCHED_NO_TRIGGER "$d" HEAD~1 2 "FLOOR SUPPRESS s.js:2 $ON"

# the line of a dropped assertion: the first added one, kept or not
DROP='FLOOR ASSERT_DROP sample.test.js'
d=$(printf 'run();\n' | replaced dropunkept sample.test.js 2 3)
ran ASSERT_LINE_NOT_KEPT "$d" 2 "$DROP:2 assertion lines 2 -> 0"
d=$(printf '++n;\nrun();\n' | replaced dropplus sample.test.js 2 3)
ran ASSERT_LINE_PLUS "$d" 2 "$DROP:3 assertion lines 2 -> 0"
d=$(: | replaced dropnone sample.test.js 2 3)
ran ASSERT_LINE_NONE "$d" 2 "$DROP:1 assertion lines 2 -> 0"

# ── a failed read of the base gives no result ──────────────────────────────
# the skipped test ran under an encoding of the base, the diff does not add it
d=$(mk_attr baseattr "s.test.js $U16")
{ wide_line le 'it.skip(1)' # floor-guard: allow flip-test fixture
  wide_line le 'run();'; } > "$d/s.test.js"
commit_all "$d"; echo 's.test.js ident' > "$d/.gitattributes"
printf 'it.%s(1)\nrun();\nmore();\n' skip > "$d/s.test.js"
ran BASE_ATTR_KILLED "$d" 2 "FLOOR SKIP s.test.js:1 $ON"
said='floor-guard: the attributes of the base cannot be read'
refused BASE_ATTR_KILLED "$said" \
  "$(dies attrkill '*--source=*' 'kill -KILL $$')"
refused BASE_ATTR_KILLED "$said" "$(dies attr128 '*--source=*' 'exit 128')"

# a git before 2.40 knows no --source: the base is read both ways, as before
old=$(stub oldgit git "case \"\$*\" in
*\\ version) echo 'git version 2.39.0'; exit 0 ;;
*--source=*) exit 129 ;; esac
exec $real_git \"\$@\"")
out=$(cd "$d" && PATH="$old:$PATH" bash "$LIB" HEAD 2>&1); rc=$?
check_kind OLD_GIT "$rc" 0 "$out" 'FLOOR GUARD: clean'
out=$(cd "$WORK/baseassert" && PATH="$old:$PATH" bash "$LIB" HEAD 2>&1); rc=$?
check_kind OLD_GIT "$rc" 2 "$out" "FLOOR ASSERT_DROP enc.test.js:1 $ON"

# the list of names ends inside a name: the deleted test is not left out
d=$(mk_repo listcut); : > "$d/empty.test.js"; commit_all "$d"
rm "$d/empty.test.js"
refused NAME_LIST_CUT 'floor-guard: the list of changed files was cut short' \
  "$(dies listcut '*--name-status*' "printf 'D\\0empty.te'; exit 0")"

# ── no git call fails without a word ───────────────────────────────────────
# the fixture reaches every git call of a run that succeeds
d=$(mk_attr everycall "s.test.js $U16" "enc.test.js $U16" '*.sec filter=seal')
git -C "$d" config filter.seal.clean 'tr a-z n-za-m'
{ wide_line le 'it.skip(1)' # floor-guard: allow flip-test fixture
  wide_line le 'run();'; } > "$d/s.test.js"
printf 'expect(%s);\n' 1 2 3 > "$d/enc.test.js"; even "$d/enc.test.js"
: > "$d/empty.test.js"
echo 'run(1);' > "$d/v.sec"; echo 'run(2);' > "$d/young.sec"; commit_all "$d"
printf '%s\n' 's.test.js ident' "enc.test.js $U16" '*.sec filter=seal' \
  > "$d/.gitattributes"
printf 'it.%s(1)\nrun();\nmore();\n' skip > "$d/s.test.js"
printf 'expect(1);\n' > "$d/enc.test.js"; even "$d/enc.test.js"
rm "$d/empty.test.js"; echo 'run(3);' >> "$d/v.sec"
printf 'it.%s(2) // floor-guard: allow x\n' skip >> "$d/sample.test.js"
printf 'it.%s(3)\n' skip > "$d/new.test.js"
# a git that numbers its calls, the NTH one dies as HOW says
mkdir "$WORK/nth"
cat > "$WORK/nth/git" <<STUB
#!/bin/sh
i=1; until mkdir "\$CALLS/\$i" 2>/dev/null; do i=\$((i+1)); done
echo "\$*" > "\$CALLS/\$i/args"
[ "\$i" != "\$NTH" ] || case "\$HOW" in
  kill) kill -KILL \$\$ ;;
  *) exit 128 ;;
esac
exec $real_git "\$@"
STUB
chmod +x "$WORK/nth/git"
# nth <n> <how> → out, rc, found (its FLOOR and WAIVED lines), calls
nth() {
  calls="$WORK/calls-$2-$1"; mkdir "$calls"
  out=$(cd "$d" && CALLS="$calls" NTH="$1" HOW="$2" PATH="$WORK/nth:$PATH" \
    bash "$LIB" HEAD 2>"$ERR"); rc=$?
  found=$(printf '%s\n' "$out" | grep -E '^(FLOOR|WAIVED)')
}
nth 0 none; whole=$found; whole_rc=$rc; all=$calls
check_kind EVERY_GIT_CALL "$rc" 2 "$out" "FLOOR SKIP s.test.js:1 $ON"
check_kind EVERY_GIT_CALL "$rc" 2 "$out" "FLOOR ASSERT_DROP enc.test.js:1 $ON"
bad=''
for want in '^config ' merge-base diff-files 'ls-files --debug' update-index \
    name-status others 'unified=0 [0-9a-f]{40}' no-index diff-index \
    'check-attr .*source=' cat-file; do
  grep -q -E -e "$want" "$all"/*/args \
    || bad="$bad never called: $want"$'\n'
done
grep -h check-attr "$all"/*/args | grep -q -v -e '--source=' \
  || bad="$bad never called: check-attr without a source"$'\n'
set -- "$all"/*; total=$#
# refused with a word, or the same result as the whole run
for how in kill 128; do
  for ((n = 1; n <= total; n++)); do
    nth "$n" "$how"
    [ "$rc" != 0 ] && [ "$rc" != 2 ] && [ -z "$found" ] && [ -s "$ERR" ] \
      && continue
    [ "$rc" = "$whole_rc" ] && [ "$found" = "$whole" ] && continue
    bad="$bad$how #$n rc=$rc: $(cut -c1-150 "$calls/$n/args" 2>/dev/null)"$'\n'
  done
done
check_kind EVERY_GIT_CALL "${#bad}" 0 "$bad" ''

echo "PASS=$pass FAIL=$fail"
[ "$fail" -eq 0 ]
