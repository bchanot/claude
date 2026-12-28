#!/usr/bin/env bash
# lib/tests/project-policy.test.sh — lib/project-policy.sh in throwaway folders.
set -u
here="$(cd "$(dirname "$0")" && pwd)"
exec python3 "$here/project_policy_test.py"
