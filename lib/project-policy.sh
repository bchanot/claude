#!/usr/bin/env bash
# lib/project-policy.sh — private list of projects (~/.claude/
# project-policy.json). init: creates it empty. check: is it usable, which
# client folders no name protects, which variants of a name neither
# (--names: the words, folders and variants, private). class [folder]: personal, client or unknown. The user
# edits the list by hand.
command -v python3 >/dev/null 2>&1 \
  || { echo "project-policy: python3 missing" >&2; exit 1; }
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
exec python3 -I "$here/project_policy.py" "$@"
