#!/usr/bin/env bash
# lib/provider.sh — common launcher and check of external providers.
# Verbs: check, run, list, show, doctor (see lib/provider/cli.py).
command -v python3 >/dev/null 2>&1 \
  || { echo "provider: python3 missing" >&2; exit 3; }
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
exec python3 -I "$here/provider/cli.py" "$@"
