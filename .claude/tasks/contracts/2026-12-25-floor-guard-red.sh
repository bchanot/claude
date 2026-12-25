#!/usr/bin/env bash
# Oracle of criterion 1: the new suite, run on the script of the run base, is
# red on exactly the cases the plan names, and on no other.
set -uo pipefail
cd "$(git rev-parse --show-toplevel)" || exit 1
base=10d7cf8dd89bb3a71cfc059f89a70c3c3b97c4dd
suite=lib/tests/floor-guard.test.sh
tree="$(mktemp -d)" || exit 1
mkdir -p "$tree/lib/tests" || exit 1
git show "$base:lib/floor-guard.sh" > "$tree/lib/floor-guard.sh" || exit 1
cp "$suite" "$tree/$suite" || exit 1
make test suite="$tree/$suite" > "$tree/log" 2>&1
grep -q '^PASS=[0-9]* FAIL=[0-9]*$' "$tree/log" || { tail -5 "$tree/log"; exit 1; }
sed -n 's/^FAIL \([A-Z][A-Z0-9_]*\):.*/\1/p' "$tree/log" | sort -u > "$tree/red"
printf '%s\n' SHAPE_ATTR_NODIFF SHAPE_ATTR_BINARY SHAPE_ATTR_NEW \
  SHAPE_NUL_TRACKED SHAPE_NUL_NEW SHAPE_BIG_FILE SHAPE_EXTERNAL \
  SHAPE_ENV_EXTERNAL SHAPE_TEXTCONV SHAPE_COMMAND SHAPE_DRIVER_BINARY \
  SHAPE_COLOR SHAPE_COLOR_NEW SHAPE_RELATIVE SHAPE_COPIES SHAPE_SUBMODULE \
  SHAPE_PREFIX SHAPE_LINE_NO SHAPE_ENV_OPTS CR_THEN_SKIP CR_FORGED_HEADER \
  CR_NEW_FILE CR_HEADING CR_AFTER_WAIVER CR_PLUS_PLUS PLUS_PLUS MINUS_MINUS \
  CR_THRESHOLD CR_WAIVED_THRESHOLD \
  SNIPPET_CONTROL BINARY_REBUILT | sort -u > "$tree/want"
diff "$tree/want" "$tree/red" || { echo "log: $tree/log"; exit 1; }
echo "red on the run base: $(wc -l < "$tree/red") cases"
echo RED-FIRST-OK
