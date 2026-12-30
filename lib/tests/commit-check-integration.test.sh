#!/usr/bin/env bash
# lib/tests/commit-check-integration.test.sh — the pre-commit hook of this
# repository in a full clone of it, in throwaway folders: real commits.
set -u
here="$(cd "$(dirname "$0")" && pwd)"
exec python3 "$here/commit_check_integration_test.py"
