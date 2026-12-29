#!/usr/bin/env bash
# lib/provider.sh — common launcher and check of external providers.
# Verbs: check, run, list, show, doctor (see lib/provider/cli.py).
# python3 and git come from the hook's fixed PATH; the user's own serves
# only the command that `run` starts
user_path=$PATH
PATH=/usr/bin:/bin:/usr/local/bin:/opt/homebrew/bin
command -v python3 >/dev/null 2>&1 \
  || { echo "provider: python3 missing" >&2; exit 3; }
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
PROVIDER_USER_PATH="$user_path" exec python3 -I "$here/provider/cli.py" "$@"
