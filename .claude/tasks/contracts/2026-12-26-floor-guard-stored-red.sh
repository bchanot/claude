#!/usr/bin/env bash
# Oracle of criterion 1: the new suite, run on the script of the run base, is
# red on exactly the cases the plan names, and on no other. Run from the
# worktree that holds the suite.
set -uo pipefail
cd "$(git rev-parse --show-toplevel)" || exit 1
base=649301aff1582c480aaa1f2a1a1aecc7dade6729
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
printf '%s\n' DISK_ENCODING_NEW DISK_ENCODING_COMMITTED DISK_ENCODING_STAGED \
  DISK_ENCODING_SOURCE DISK_ENCODING_REPEATED DISK_ENCODING_THRESHOLD \
  DISK_ENCODED_BASE_THRESHOLD DISK_ENCODED_BASE_ASSERT DISK_FILTER_NEW \
  DISK_FILTER_COMMITTED DISK_FILTER_RENAMED DISK_FILTER_NUL_TEST \
  DISK_FILTER_COMPILED DISK_RENAMED_INTO \
  DISK_THRESHOLD_BLOCKS DISK_OTHER_WORKTREE DISK_IDENT DISK_WAIVED \
  DISK_SUBFOLDER DISK_ODD_NAME DISK_UNREADABLE TMP_LIST_FAILS \
  DISK_THRESHOLD_WAIVED DISK_UTF7_COMMENT UNREADABLE_NAMED \
  CLOSED_FOLDER_SOURCE CLOSED_FOLDER_TEST CLOSED_FOLDER_RENAMED \
  UNREADABLE_MUTE_GIT CLOSED_FOLDER_ADDED INDEX_LIST_FAILS \
  DRIVER_NEVER_STARTED DRIVER_NOT_ASKED DRIVER_KEY_REFUSED \
  DISK_DRIVER_CONFLICT DISK_FILTER_LINK_TO_FILE DISK_FILTER_SAME_DATE \
  DISK_FILTER_ANNOUNCED KNOWN_ALARM_FILTER_DATE KNOWN_ALARM_FILTER_INDENT \
  UNSAVED_MARK_MOVED UNSAVED_THRESHOLD UNSAVED_UTF16 WAIVED_DROP_UNSAVED \
  WAIVED_UNSAVED UNSAVED_SAME_NAME TMP_FREEZE_FAILS MARK_FAILS \
  INDEX_NOT_WRITTEN DRIVER_WORD_REFUSED SUBMODULE_STARTS_NOTHING \
  UNSAVED_DASH SPLIT_NOTHING_LEFT NEW_LIST_WORDS DRIVER_GIT_CONFIG |
  sort -u > "$tree/want"
diff "$tree/want" "$tree/red" || exit 1
echo "red on the run base: $(wc -l < "$tree/red") cases"
echo RED-FIRST-OK
