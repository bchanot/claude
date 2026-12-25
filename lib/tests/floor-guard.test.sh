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
check_kind CRISSCROSS_NOTE 0 0 "$(cat "$ERR")" \
  'floor-guard: several merge bases with trunk'

# several merge bases, a test added on the base afterwards: no base holds it,
# the branch never had it
never='né w.test.js'
git -C "$d" checkout -q trunk
printf 'expect(5).toBe(5);\n' > "$d/$never"
git -C "$d" add -A; git -C "$d" commit -q -m "trunk new test"
git -C "$d" checkout -q feat
n=$(git -C "$d" merge-base --all trunk HEAD | wc -l | tr -d ' ')
check_kind CRISSCROSS_STILL_TWO "$n" 2 x x
out=$(cd "$d" && bash "$LIB" trunk 2>/dev/null); rc=$?
check_kind CRISSCROSS_ONLY_LOST "$rc" 2 "$out" \
  'FLOOR GUARD: 1 finding(s), 0 waived'
check_kind CRISSCROSS_LOST_STILL "$rc" 2 "$out" \
  'FLOOR DELETED_TEST added.test.js'
git -C "$d" checkout -q "$tt" -- added.test.js
git -C "$d" commit -q -m restore
out=$(cd "$d" && bash "$LIB" trunk 2>/dev/null); rc=$?
check_kind CRISSCROSS_BASE_NEW_TEST "$rc" 0 "$out" 'FLOOR GUARD: clean'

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

echo "PASS=$pass FAIL=$fail"
[ "$fail" -eq 0 ]
