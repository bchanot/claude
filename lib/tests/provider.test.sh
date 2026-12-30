#!/usr/bin/env bash
# lib/tests/provider.test.sh — hooks/provider-guard.sh and lib/provider.sh
# with fake programs and a fake local server.
set -u
here="$(cd "$(dirname "$0")" && pwd)"
exec python3 "$here/provider_test.py" --parallel
