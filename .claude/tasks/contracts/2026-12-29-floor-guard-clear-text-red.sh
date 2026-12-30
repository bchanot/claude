#!/usr/bin/env bash
# Oracle of criterion 1: the new suite, run on the script of the run base, is
# red on exactly the cases the plan names, and on no other. Run from the
# worktree that holds the suite.
set -uo pipefail
cd "$(git rev-parse --show-toplevel)" || exit 1
base=e26a2d757975272969179d40c8c4741a1566b3df
suite=lib/tests/floor-guard.test.sh
tree="$(mktemp -d)" || exit 1
trap 'rm -f "$tree"/lib/tests/*.sh "$tree"/lib/*.sh "$tree"/log "$tree"/red \
  "$tree"/want' EXIT
mkdir -p "$tree/lib/tests" || exit 1
git show "$base:lib/floor-guard.sh" > "$tree/lib/floor-guard.sh" || exit 1
cp "$suite" "$tree/$suite" || exit 1
make test suite="$tree/$suite" > "$tree/log" 2>&1
grep -q '^PASS=[0-9]* FAIL=[0-9]*$' "$tree/log" || { tail -5 "$tree/log"; exit 1; }
sed -n 's/^FAIL \([A-Z][A-Z0-9_]*\)[: ].*/\1/p' "$tree/log" | sort -u > "$tree/red"
printf '%s\n' CLEAR_TEXT_NOWHERE CLEAR_TEXT_KILLED FILTER_SAVED_DURING \
  DIFF_CUT_IN_LINE PARSER_RC_ONE LONG_KEY LONG_CATCH LONG_EXCEPT \
  PEAK_TEST_FILE TMP_CUT TMP_CUT_UNTRACKED \
  BASE_TEXT_KILLED HALF_LINE_BEFORE_NEW HALF_LINE_BETWEEN_NEW NEW_NAME_CUT \
  MERGE_BASE_KILLED INDEX_PATH_KILLED \
  BASE_ATTR_KILLED NAME_LIST_CUT EVERY_GIT_CALL |
  sort -u > "$tree/want"
diff "$tree/want" "$tree/red" || exit 1
echo "red on the run base: $(wc -l < "$tree/red") cases"
echo RED-FIRST-OK
