#!/usr/bin/env bash
# lib/tests/measures.test.sh — lib/measures.sh on dummy transcripts, in a
# HOME of its own. No real transcript is read.
set -u
here="$(cd "$(dirname "$0")" && pwd)"
python3 "$here/measures_test.py" || exit 1
exec python3 "$here/measures_reference_test.py"
