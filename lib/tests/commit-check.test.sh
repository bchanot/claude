#!/usr/bin/env bash
# lib/tests/commit-check.test.sh — lib/commit-check.sh in throwaway folders.
set -u
here="$(cd "$(dirname "$0")" && pwd)"
exec python3 "$here/commit_check_test.py"
