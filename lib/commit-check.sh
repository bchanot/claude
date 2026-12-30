#!/usr/bin/env bash
# lib/commit-check.sh — refuses to publish private measure data. Called by
# the pre-commit hook of a repository that tracks .commit-check.json.
command -v python3 >/dev/null 2>&1 \
  || { echo "commit check: REFUSED, python3 missing" >&2; exit 2; }
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
exec python3 -I "$here/commit_check.py" "$@"
