#!/usr/bin/env bash
# deploy-commit.sh — surgical commit for the .claude/deploy/ runbook family.
# Allowlist scope = .claude/deploy/ ONLY (inverse of doc-commit's .claude exclusion).
#
# Exit code taxonomy:
#   0  committed (short-hash on stdout), or `pending`: something changed;
#      also 0 with empty stdout: Claude's files stay local in this repo
#   1  no-op — nothing staged/changed (`pending`: clean) — NOT a failure
#   2  usage error, or not a git repo
#   3  unsafe git state (detached HEAD / merge / rebase in progress)
#   4  a passed path is outside the .claude/deploy/ allowlist
#   5  a passed path is git-ignored and would not persist
#   6  `git commit` itself was REJECTED (pre-commit hook, protected branch,
#      signing failure, …), or `gitflow.sh claude-files` failed (tracked or
#      local unknown, nothing committed) — distinct from rc 1 (no-op): here something WAS
#      staged and git refused it. Client repos may parse this by exit code,
#      not just stderr, so it can't share rc 1's "nothing to do" (J4-22).
set -uo pipefail

DC_GITFLOW_SH="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)/gitflow.sh"

_in_git_repo() { git rev-parse --git-dir >/dev/null 2>&1; }

_unsafe_state() {                       # 0 = unsafe
  local g; g=$(git rev-parse --git-dir 2>/dev/null) || return 0
  git symbolic-ref -q HEAD >/dev/null 2>&1 || return 0     # detached HEAD
  [ -e "$g/MERGE_HEAD" ] || [ -d "$g/rebase-merge" ] || \
    [ -d "$g/rebase-apply" ] || [ -e "$g/CHERRY_PICK_HEAD" ] && return 0
  return 1
}

_out_of_scope() {                       # 0 = forbidden, 1 = in scope
  case "$1" in
    *..*) return 0 ;;                   # traversal — forbidden FIRST
    .claude/deploy/*) return 1 ;;       # allowed
    *) return 0 ;;                      # everything else forbidden
  esac
}

_scope_violations() { local p; for p in "$@"; do _out_of_scope "$p" && printf '%s\n' "$p"; done; }

# Exits 4 with the REFUSED text (parsed by the calling skill) when any
# passed path is outside the allowlist; returns normally otherwise.
_refuse_outside_allowlist() {
  local violations
  mapfile -t violations < <(_scope_violations "$@")
  if [ "${#violations[@]}" -gt 0 ]; then
    { echo "deploy-commit: REFUSED — path(s) outside .claude/deploy/ allowlist:";
      printf '  - %s\n' "${violations[@]}";
      echo "deploy-commit: NOTHING committed. Caller must pass only .claude/deploy/ files."; } >&2
    exit 4
  fi
}

_ignored() { git check-ignore -q "$1"; }   # rc 0 = ignored

_changed_only() {                       # echo passed files that actually have changes
  local p; for p in "$@"; do
    [ -n "$(git status --porcelain -- "$p" 2>/dev/null)" ] && printf '%s\n' "$p"; done
}

cmd="${1:-}"; shift || true
_in_git_repo || { echo "deploy-commit: not a git repo" >&2; exit 2; }

case "$cmd" in
  pending)
    [ "$#" -gt 0 ] || { echo "deploy-commit: pending needs file args" >&2; exit 2; }
    _refuse_outside_allowlist "$@"
    [ -n "$(_changed_only "$@")" ] && exit 0 || exit 1 ;;
  commit)
    msg="${1:-}"; shift || true
    [ -n "$msg" ] && [ "$#" -gt 0 ] || { echo "deploy-commit: commit needs <msg> <file>..." >&2; exit 2; }
    _refuse_outside_allowlist "$@"
    mode=$(bash "$DC_GITFLOW_SH" claude-files 2>/dev/null)
    case "$mode" in
      tracked) ;;
      local) echo "deploy-commit: Claude's files stay local in this repo — nothing committed" >&2; exit 0 ;;
      *) echo "deploy-commit: cannot tell whether Claude's files are tracked here (gitflow.sh claude-files failed) — nothing committed" >&2; exit 6 ;;
    esac
    mapfile -t ignored_paths < <(for p in "$@"; do _ignored "$p" && printf '%s\n' "$p"; done)
    if [ "${#ignored_paths[@]}" -gt 0 ]; then
      { echo "deploy-commit: REFUSED — path(s) are git-ignored and will NOT persist; \`.claude/deploy/\` must be committable in this project:";
        printf '  - %s\n' "${ignored_paths[@]}"; } >&2
      exit 5
    fi
    _unsafe_state && { echo "deploy-commit: unsafe git state (detached/merge/rebase) — not committing" >&2; exit 3; }
    mapfile -t changed < <(_changed_only "$@")
    [ "${#changed[@]}" -gt 0 ] || exit 1
    git add -- "${changed[@]}"
    if git diff --cached --quiet -- "${changed[@]}"; then
      echo "deploy-commit: nothing staged — no-op" >&2; exit 1
    fi
    git commit -q -m "$msg" -- "${changed[@]}" \
      || { echo "deploy-commit: COMMIT REJECTED — git commit exited non-zero (pre-commit hook? protected branch? signing?)." >&2; exit 6; }
    git rev-parse --short HEAD ;;
  *) echo "usage: deploy-commit.sh pending <file>... | commit \"<msg>\" <file>..." >&2; exit 2 ;;
esac
