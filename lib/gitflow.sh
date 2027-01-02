#!/usr/bin/env bash
# gitflow.sh — mechanical core of the gitflow model.
#
# Two ways in:
#   - SOURCED by tests / skills that want the functions.
#   - EXECUTED as a CLI dispatcher: `gitflow.sh <op> [args]` (how skills call it,
#     one Bash invocation per operation).
#
# The judgment layer (WHEN to finish — the human gate) lives in skills/gitflow/
# SKILL.md, never here. This file only does the deterministic mechanics, so it
# can be tested on throwaway repos. Mirrors the surgical-commit helper style:
# `set -uo pipefail` on execute, argv arrays, fail loud, no global state.

_GITFLOW_LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# ── branch model ─────────────────────────────────────────────────────────────
GITFLOW_MAIN="main"
GITFLOW_DEVELOP="develop"
# Vendor-fork mode (lib/gitflow-vendor.md): an Alphalink fork of an external
# project follows DEP-14: everything Alphalink under one ref namespace, the
# upstream base outside it. Detected by the ref <vendor>/latest, never by a
# config key (BDR-111, BDR-112). The trailer key marks every patch commit.
GITFLOW_VENDOR="alphalink"
GITFLOW_VENDOR_TRAILER="Alphalink"
GITFLOW_VENDOR_LATEST="$GITFLOW_VENDOR/latest"      # integration branch and vendor marker
GITFLOW_VENDOR_UPSTREAM="upstream/latest"           # upstream base, outside the vendor prefix
# template resolved relative to the lib; overridable for tests.
GITFLOW_GITIGNORE_TEMPLATE="${GITFLOW_GITIGNORE_TEMPLATE:-$_GITFLOW_LIB_DIR/../templates/gitignore/standard.gitignore}"
# Transient planning artifacts (superpowers spec/plan). A feature/bugfix run
# COMMITS them (SDD worktree + reviewers read them from disk); finish PURGES
# them before the merge reaches develop's tip (BDR-065). Fixed path list;
# read GITFLOW_PURGE_TRANSIENT=0 at finish time to opt out (read in the helper,
# never cached here, so an inline `VAR=0 gitflow_finish` override works).
GITFLOW_TRANSIENT_PATHS=("docs/superpowers/specs" "docs/superpowers/plans")
# Identity of every commit `assemble` writes: it marks what no one authored.
GITFLOW_ASSEMBLE_NAME="gitflow assemble"
GITFLOW_ASSEMBLE_EMAIL="gitflow-assemble@localhost"

# worktree-remove, inside a folder named like a build output (awk EREs).
# A name that may be personal, a configuration, a database or a secret, matched
# in lower case, any compression extension removed:
GITFLOW_WT_PERSONAL='^\.env($|[._-]|rc$)|\.env$'
GITFLOW_WT_PERSONAL+='|^\.(npmrc|netrc|pgpass|htpasswd)$'
GITFLOW_WT_PERSONAL+='|^id_(rsa|dsa|ed25519|ecdsa)|\.(sqlite|local\.|tar\.)'
GITFLOW_WT_PERSONAL+='|\.tfstate($|\.)|\.(pem|key|p8|ppk|p12|pfx|jks|keystore'
GITFLOW_WT_PERSONAL+='|kdbx|gpg|db|db3|db-wal|db-journal|mdb|sql|dump|rdb|bak'
GITFLOW_WT_PERSONAL+='|backup|orig|rej|swp|local|ini|conf|toml|yml|yaml|doc'
GITFLOW_WT_PERSONAL+='|docx|xls|xlsx|ppt|pptx|odt|ods|odp|csv|tsv|pdf|eml|psd'
GITFLOW_WT_PERSONAL+='|jpg|jpeg|heic|mp3|mp4|mov|zip|7z|rar|tar|tgz|patch|diff'
GITFLOW_WT_PERSONAL+='|ipynb)$'
# The same for these words, with a data extension or none. In a cargo target,
# where a crate's name holds them too, a real binary is let through:
GITFLOW_WT_SECRET='credential|secret|password|passwd|service[-_]?account'
GITFLOW_WT_SECRET+='|adminsdk|token|api[-_]?key|private[-_]?key'
GITFLOW_WT_DATA_EXT='\.(json|yml|yaml|toml|ini|txt|conf|cfg|xml)$'
# These too, but in an output folder only: frameworks write their own
# tsconfig.json or settings.json in their caches.
GITFLOW_WT_CONFIG='config|settings'
# What a build is known to produce:
GITFLOW_WT_PRODUCT='\.(js|mjs|cjs|css|map|html|htm|svg|png|gif|webp|avif|ico'
GITFLOW_WT_PRODUCT+='|woff|woff2|ttf|otf|eot|wasm|webmanifest|d\.ts|d\.mts'
GITFLOW_WT_PRODUCT+='|d\.cts|tsbuildinfo|info|o|a|so|dylib|dll|exe|lib|obj|d'
GITFLOW_WT_PRODUCT+='|rlib|rmeta|class|jar|war|lst|pyc|whl|cmake|make|ninja'
GITFLOW_WT_PRODUCT+='|gcda|gcno|pdb|dwp)$|\.LICENSE\.txt$|\.so\.'
GITFLOW_WT_PRODUCT+='|^(LICENSE|NOTICE|CNAME|BUILD_ID|Makefile|_headers'
GITFLOW_WT_PRODUCT+='|_redirects|\.nojekyll|\.gitignore|\.gitkeep'
GITFLOW_WT_PRODUCT+='|CACHEDIR\.TAG|CMakeCache\.txt|robots\.txt|humans\.txt'
GITFLOW_WT_PRODUCT+='|llms\.txt|link\.txt|pom\.properties)$'
# json and xml are also what people export: only these names are a build's.
GITFLOW_WT_PRODUCT+='|manifest.*\.json$|^(coverage|pagefind).*\.json$'
GITFLOW_WT_PRODUCT+='|^(stats|compile_commands|_payload|nitro|latest'
# (the last one is a hash, which holds a letter: a date is not one)
GITFLOW_WT_PRODUCT+='|search-index|[0-9a-fA-F-]*[a-fA-F][0-9a-fA-F-]*)\.json$'
GITFLOW_WT_PRODUCT+='|^(sitemap|coverage|cobertura|junit|TEST-).*\.xml$'
GITFLOW_WT_PRODUCT+='|^(rss|atom|feed|clover|browserconfig)\.xml$'
# Hook set. Every writer, emitter, reconciler and drift check reads this list
# (doctor.sh and the tests through `gitflow.sh hooks`), so a hook added here
# reaches every repo with no second edit.
GITFLOW_HOOKS=(pre-commit post-commit post-merge reference-transaction commit-msg)

# ── predicates / pure helpers ────────────────────────────────────────────────

# gitflow_model → stdout vendor | standard, rc 0. vendor iff the ref
# <vendor>/latest exists as a local branch or a remote-tracking copy (a fresh
# clone of a fork has only the latter, LRN-302). The match is EXACT: for-each-ref
# patterns also list refs below the name (<vendor>/latest/x), so its output is
# filtered whole-line. The one reader skills call (`gitflow.sh model`). Outside
# a repo → standard (callers then fail on bases).
gitflow_model() {
  if git for-each-ref --format='%(refname)' "refs/heads/$GITFLOW_VENDOR_LATEST" "refs/remotes/*/$GITFLOW_VENDOR_LATEST" 2>/dev/null \
       | LC_ALL=C grep -qE "^refs/(heads|remotes/.+)/$GITFLOW_VENDOR_LATEST\$"; then
    echo vendor
  else
    echo standard
  fi
}

# _gitflow_vendor_local → rc 0 iff <vendor>/latest exists as a LOCAL branch.
# Only then are upstream's main/develop released from protection: a marker seen
# only on a remote (a fork added as a second remote, a fresh clone) keeps both
# base sets protected (fail closed). Mirrored by the hooks.
_gitflow_vendor_local() {
  git rev-parse --verify -q "refs/heads/$GITFLOW_VENDOR_LATEST" >/dev/null 2>&1
}

# _gitflow_main / _gitflow_develop → the prod / integration base of the repo's
# model. A vendor fork has no prod branch (a delivery is a tag): both name
# <vendor>/latest, the only base that holds finished work.
_gitflow_main() {
  if [ "$(gitflow_model)" = vendor ]; then echo "$GITFLOW_VENDOR_LATEST"; else echo "$GITFLOW_MAIN"; fi
}
_gitflow_develop() {
  if [ "$(gitflow_model)" = vendor ]; then echo "$GITFLOW_VENDOR_LATEST"; else echo "$GITFLOW_DEVELOP"; fi
}

# _gitflow_bases_text → the base names for a message: "develop or main", or
# just "<vendor>/latest" in a vendor fork (one base, never "x or x").
_gitflow_bases_text() {
  if [ "$(gitflow_model)" = vendor ]; then echo "$GITFLOW_VENDOR_LATEST"; else echo "$GITFLOW_DEVELOP or $GITFLOW_MAIN"; fi
}

# echo the gitflow type of a branch: feature|bugfix|release|hotfix|chore|main|develop|other
# (vendor fork: feature|bugfix|backport|release|chore|develop|upstream|other;
# <vendor>/latest prints develop, upstream/latest prints upstream)
gitflow_branch_type() {
  local br="${1:-$(git symbolic-ref --short -q HEAD 2>/dev/null)}" v="$GITFLOW_VENDOR"
  if [ "$(gitflow_model)" = vendor ]; then
    case "$br" in
      "$GITFLOW_VENDOR_LATEST")   echo develop ;;
      "$GITFLOW_VENDOR_UPSTREAM") echo upstream ;;
      "$v/feature/"*)             echo feature ;;
      "$v/bugfix/"*)              echo bugfix ;;
      "$v/backport/"*)            echo backport ;;
      "$v/release/"*)             echo release ;;
      "$v/chore/"*)               echo chore ;;
      *)                          echo other ;;
    esac
    return 0
  fi
  case "$br" in
    "$GITFLOW_MAIN")    echo main ;;
    "$GITFLOW_DEVELOP") echo develop ;;
    feature/*)          echo feature ;;
    bugfix/*)           echo bugfix ;;
    release/*)          echo release ;;
    hotfix/*)           echo hotfix ;;
    chore/*)            echo chore ;;
    *)                  echo other ;;
  esac
}

# THE shared predicate — rc 0 iff (given or current) branch is a protected base.
# Consumed by: start/finish (here), the assistance skills (aiguillage), and the
# pre-commit hook (mirrored, coherence-tested — see gitflow-test.sh T10, T31).
# Vendor fork: <vendor>/latest and upstream/latest always; main/develop only
# while the vendor marker is not a local branch (remote-only → both sets).
gitflow_protected_base() {
  local br="${1:-$(git symbolic-ref --short -q HEAD 2>/dev/null)}"
  if [ "$(gitflow_model)" = vendor ]; then
    case "$br" in "$GITFLOW_VENDOR_LATEST"|"$GITFLOW_VENDOR_UPSTREAM") return 0 ;; esac
    _gitflow_vendor_local && return 1
  fi
  [ "$br" = "$GITFLOW_MAIN" ] || [ "$br" = "$GITFLOW_DEVELOP" ]
}

# echo the base a given type must fork from. Vendor fork: patch branches and
# the bump release fork from upstream/latest (never from latest), a chore from
# <vendor>/latest; no hotfix (urgent fix = bugfix branch, then deliver).
gitflow_base_for() {
  if [ "$(gitflow_model)" = vendor ]; then
    case "$1" in
      feature|bugfix|backport|release) echo "$GITFLOW_VENDOR_UPSTREAM" ;;
      chore) echo "$GITFLOW_VENDOR_LATEST" ;;
      hotfix) echo "gitflow: no hotfix in a vendor fork — urgent fix = bugfix branch, then deliver (lib/gitflow-vendor.md)" >&2; return 2 ;;
      *) echo "gitflow: unknown type '$1'" >&2; return 2 ;;
    esac
    return 0
  fi
  case "$1" in
    feature|bugfix|release|chore) echo "$GITFLOW_DEVELOP" ;;
    hotfix)                 echo "$GITFLOW_MAIN" ;;
    *) echo "gitflow: unknown type '$1'" >&2; return 2 ;;
  esac
}

# rc 0 iff at least one release/* branch exists (hotfix fan-out condition).
gitflow_release_open() {
  [ -n "$(git for-each-ref --format='%(refname:short)' 'refs/heads/release/*')" ]
}

# gitflow_push_mode -> stdout auto | manual | invalid, rc 0 always. The ONE
# reader skills may call: `git config ... gitflow.*` is statically denied to
# Claude (BDR-112). manual = key reads false; auto = true or unset; invalid =
# anything else (unparseable value, git failure); the raw value goes to
# stderr so the caller can name it. Reads only. Ignores GITFLOW_NO_PUSH (a
# test-repo switch, not a mode): a caller that pushes must not rely on this
# verb alone, the lib's own push sites use _gitflow_push_off.
gitflow_push_mode() {
  local val rc raw
  val=$(git config --bool gitflow.autopush 2>/dev/null); rc=$?
  case "$rc:$val" in
    0:false)    echo manual ;;
    0:true|1:*) echo auto ;;
    *) raw=$(git config gitflow.autopush 2>/dev/null | LC_ALL=C tr -cd '[:print:]' 2>/dev/null)
       raw=${raw:0:64}
       if [ -n "$raw" ]; then
         echo "gitflow.sh push-mode: gitflow.autopush='$raw'" \
              "is not a boolean (git rc $rc)" >&2
       else
         echo "gitflow.sh push-mode: could not read" \
              "gitflow.autopush (git rc $rc)" >&2
       fi
       echo invalid ;;
  esac
  return 0
}

# ── start ────────────────────────────────────────────────────────────────────

# rc 0 when pushing is off: GITFLOW_NO_PUSH=1 (throwaway test repos), or
# gitflow.autopush not readable as `true`/unset — manual-push mode (false,
# human-set) AND fail closed on an unparseable value or a config read
# failure (BDR-114). The verb's stderr passes through: it names an invalid
# value and is silent for auto/manual. Single reader for the lib's push sites.
_gitflow_push_off() {
  [ "${GITFLOW_NO_PUSH:-0}" = 1 ] && return 0
  [ "$(gitflow_push_mode)" != auto ]
}

# gitflow_start <type> <name> → checkout -b <type>/<name> from the correct base.
# _gitflow_push_branch <br> → push + set upstream on origin (BDR-095: a remote
# only backs up what it holds, so a branch is pushed the moment it exists).
# Best effort BY CONTRACT: no origin, offline, or refused → loud warning, rc 0.
# A failed push must never block the work, only make the gap visible.
# Opt-outs: see _gitflow_push_off.
_gitflow_push_branch() {
  local br="$1"
  _gitflow_push_off && return 0
  git remote get-url origin >/dev/null 2>&1 || return 0
  if _gitflow_timeout git push -q -u --follow-tags origin "$br" >/dev/null 2>&1; then
    return 0
  fi
  echo "gitflow: push of '$br' FAILED — it exists only on this disk. Push by hand: git push -u origin $br" >&2
  return 0
}

# Wrap a network call in a timeout when coreutils' timeout exists (macOS lacks it).
_gitflow_timeout() {
  if command -v timeout >/dev/null 2>&1; then
    timeout "${GITFLOW_PUSH_TIMEOUT:-30}" "$@"
  else
    "$@"
  fi
}

# _gitflow_sync_base → fast-forward the checked-out base from its upstream.
# Never blocks. A base that cannot fast-forward while the remote is ahead (a
# recorded divergence) is warned about: auto-push used to be the only thing
# that surfaced it. No upstream, or offline with nothing recorded → silent.
_gitflow_sync_base() {
  local behind
  _gitflow_timeout git pull --ff-only -q >/dev/null 2>&1 && return 0
  git rev-parse -q --verify '@{u}' >/dev/null 2>&1 || return 0
  behind=$(git rev-list --count 'HEAD..@{u}' 2>/dev/null || echo 0)
  [ "$behind" -gt 0 ] || return 0
  echo "gitflow: $(git symbolic-ref --short -q HEAD) is behind origin/$(git symbolic-ref --short -q HEAD) by $behind and cannot fast-forward — reconcile by hand (git pull, then push)" >&2
  return 0
}

# gitflow_start <type> <name> [--at <commit>] → stdout: the new branch. --at
# starts it exactly there: the base tip or one of its ancestors. In a linked
# worktree the local base is the start point, never checked out nor pulled.
# rc 2 refused, nothing created · rc 3 base missing · rc 1 git failure.
gitflow_start() {
  local type="${1:-}" name="${2:-}" base br model rt LC_ALL=C
  _gitflow_release_first || return 1
  model="$(gitflow_model)"
  base="$(gitflow_base_for "$type")" || return 2
  [ -n "$name" ] || { echo "gitflow_start: missing <name>" >&2; return 2; }
  if [ $# -gt 2 ] && ! { [ $# -eq 4 ] && [ "$3" = --at ] && [ -n "$4" ]; }; then
    echo "gitflow_start: usage: start <type> <name> [--at <commit>]" >&2
    return 2
  fi
  br="$type/$name"
  if [ "$model" = vendor ]; then
    # whole-string allowlist: the name ends up in the trailer and in tag names (LRN-121)
    case "$name" in *[!A-Za-z0-9._-]*) echo "gitflow_start: name '$name' — letters, digits, . _ - only" >&2; return 2 ;; esac
    br="$GITFLOW_VENDOR/$type/$name"
    git check-ref-format --branch "$br" >/dev/null 2>&1 || { echo "gitflow_start: '$br' is not a valid branch name" >&2; return 2; }
  fi
  if ! git rev-parse --verify -q "refs/heads/$base" >/dev/null; then
    if [ "$model" = standard ]; then
      echo "gitflow_start: base '$base' missing — run 'gitflow init' first" >&2
    elif rt="$(git for-each-ref --count=1 --format='%(refname:lstrip=2)' "refs/remotes/*/$base" 2>/dev/null)" && [ -n "$rt" ]; then
      case "$rt" in
        *[!A-Za-z0-9._/-]*) echo "gitflow_start: base '$base' missing locally — a remote-tracking copy exists (git branch -r lists it), create the local branch from it, then re-run" >&2 ;;
        *) echo "gitflow_start: base '$base' missing locally — a remote-tracking copy exists: git switch -c $base --track $rt, then re-run" >&2 ;;
      esac
    else
      echo "gitflow_start: base '$base' missing — vendor fork without its bases (lib/gitflow-vendor.md)" >&2
    fi
    return 3
  fi
  _gitflow_start_branch "$base" "$br" "${4:-}" || return $?
  _gitflow_push_branch "$br"
  echo "$br"
}

# rc 0 in a linked worktree. Absolute forms on purpose: the relative ones
# differ in any subdirectory of the main checkout.
_gitflow_in_linked_worktree() {
  local out
  out="$(git rev-parse --path-format=absolute --git-dir --git-common-dir \
           2>/dev/null)" || return 1
  # git < 2.31 echoes the unknown option first and still returns 0
  case "$out" in /*) ;; *) return 1 ;; esac
  [ "${out%%$'\n'*}" != "${out#*$'\n'}" ]
}

_gitflow_off_base() {             # <commit> <base> → message, rc 2
  echo "gitflow_start: $1 is not on $2, nothing created" >&2
  return 2
}

# _gitflow_start_branch <base> <br> [<at>] → create and check out <br>, at <at>
# when given. rc 2 refused, nothing created · rc 1 git failure.
_gitflow_start_branch() {
  local at=""
  if [ -n "$3" ]; then
    at="$(git rev-parse --verify -q --end-of-options "$3^{commit}")" \
      || { _gitflow_off_base "$3" "$1"; return 2; }
  fi
  if _gitflow_in_linked_worktree; then
    _gitflow_start_linked "$1" "$2" "$at" "$3"
  else
    _gitflow_start_main "$1" "$2" "$at" "$3"
  fi
}

# _gitflow_start_linked <base> <br> <at-id> <at-given> → the base may be checked
# out elsewhere, and an executor must never move it: no checkout, no pull.
_gitflow_start_linked() {
  local dirty
  dirty="$(git status --porcelain --untracked-files=normal)" || return 1
  if [ -n "$dirty" ]; then
    echo "gitflow_start: uncommitted changes in this worktree," \
         "nothing created" >&2
    return 2
  fi
  if [ -n "$3" ] && ! git merge-base --is-ancestor "$3" "refs/heads/$1"; then
    _gitflow_off_base "$4" "$1"; return 2
  fi
  git checkout -q --no-track -b "$2" "${3:-refs/heads/$1}" || return 1
  _gitflow_note_base_behind "$1"
}

# _gitflow_start_main <base> <br> <at-id> <at-given>. <at> is refused before
# leaving the current branch unless the pull can still bring it onto the base.
_gitflow_start_main() {
  if [ -n "$3" ] && ! git merge-base --is-ancestor "$3" "refs/heads/$1" \
     && ! git merge-base --is-ancestor "$3" "$1@{u}" 2>/dev/null; then
    _gitflow_off_base "$4" "$1"; return 2
  fi
  git checkout -q "$1" || return 1
  _gitflow_sync_base   # best-effort sync; warns on divergence, never blocks
  if [ -n "$3" ] && ! git merge-base --is-ancestor "$3" "refs/heads/$1"; then
    git checkout -q -
    _gitflow_off_base "$4" "$1"; return 2
  fi
  git checkout -q -b "$2" ${3:+"$3"} || return 1
}

# No fetch: only what the recorded origin copy already says.
_gitflow_note_base_behind() {     # <base>
  local ref="refs/remotes/origin/$1" n
  git show-ref --verify -q "$ref" || return 0
  n="$(git rev-list --count "refs/heads/$1..$ref")" || return 0
  [ "$n" -gt 0 ] || return 0
  echo "gitflow: origin/$1 is $n commit(s) ahead of $1 — the branch starts" \
       "from the local one" >&2
}

# ── finish (directed merge + hotfix fan-out) ─────────────────────────────────

_gitflow_merge_into() {            # _gitflow_merge_into <target> <source>
  local target="$1" source="$2"
  git checkout -q "$target" || return 1
  _gitflow_sync_base
  git merge --no-ff -q -m "Merge $source into $target" "$source" \
    || { echo "gitflow: conflict merging $source → $target — resolve, commit, re-run finish" >&2; return 4; }
  _gitflow_push_branch "$target"   # git merge fires post-merge, not post-commit; push here too
}

_gitflow_merge_into_open_releases() {   # <source>
  local source="$1" rel
  while IFS= read -r rel; do
    [ -n "$rel" ] || continue
    _gitflow_merge_into "$rel" "$source" || return 4
  done < <(git for-each-ref --format='%(refname:short)' 'refs/heads/release/*')
}

# rc 0 iff <branch> is fully contained in develop or in main — the ONLY state in
# which the lib deletes a branch. Fails closed: neither base in the repo →
# nothing to verify against → rc 1. Explicit on purpose: `git branch -d` checks
# "merged into the upstream" once one is set, and since BDR-095 every branch
# has an auto-pushed upstream that is trivially in sync — its safety valve is
# dead (proven by gitflow-test.sh T22a).
gitflow_merged_into_base() {
  local br="$1" base
  for base in "$(_gitflow_develop)" "$(_gitflow_main)"; do
    git rev-parse --verify -q "refs/heads/$base" >/dev/null || continue
    if git merge-base --is-ancestor "$br" "refs/heads/$base" 2>/dev/null; then return 0; fi
  done
  return 1
}

# _gitflow_note_remote_left <br> → push off (manual mode or invalid value) never
# deletes origin/<br>; say so when a remote-tracking ref shows a copy exists
# (no network call).
_gitflow_note_remote_left() {
  local br="$1"
  gitflow_protected_base "$br" && return 0
  git rev-parse -q --verify "refs/remotes/origin/$br" >/dev/null || return 0
  echo "gitflow: origin/$br left in place (manual push mode) — by hand: git push origin --delete $br" >&2
}

# _gitflow_delete_remote <br> → remove origin/<br> once the LOCAL copy is gone.
# Same contract as the pushes (BDR-095): best effort, warn never fail; skipped
# when push is off (see _gitflow_push_off) or no origin. The REMOTE tip
# is re-checked against develop/main before the delete: a commit pushed from
# elsewhere that never reached a base (or that this clone has never fetched)
# keeps the remote branch alive, loudly. Never a base, by construction and by
# the explicit guards: main, develop and master first (any mode), then
# gitflow_protected_base.
_gitflow_delete_remote() {
  local br="$1" out rc tip
  case "$br" in main|develop|master) return 0 ;; esac
  [ "${GITFLOW_NO_PUSH:-0}" = 1 ] && return 0
  git remote get-url origin >/dev/null 2>&1 || return 0
  if _gitflow_push_off; then
    _gitflow_note_remote_left "$br"
    return 0
  fi
  gitflow_protected_base "$br" && return 0
  out="$(_gitflow_timeout git ls-remote --exit-code --heads origin "refs/heads/$br" 2>/dev/null)"; rc=$?
  [ "$rc" -eq 2 ] && return 0                         # no remote copy — nothing to remove
  if [ "$rc" -ne 0 ]; then
    echo "gitflow: origin unreachable — remote copy of '$br' NOT removed. By hand: git push origin --delete $br" >&2
    return 0
  fi
  tip="${out%%[[:space:]]*}"
  if ! gitflow_merged_into_base "$tip"; then
    echo "gitflow: origin/$br holds commits not merged into $(_gitflow_bases_text) — remote copy KEPT" >&2
    return 0
  fi
  if _gitflow_timeout git push -q origin --delete "$br" >/dev/null 2>&1; then
    echo "gitflow: removed origin/$br (tip merged)" >&2
  else
    echo "gitflow: remote delete of '$br' FAILED — remote copy NOT removed. By hand: git push origin --delete $br" >&2
  fi
  return 0
}

# _gitflow_checkout_containing_base <br> → leave <br>, landing on the base that
# contains it (develop first, main for a branch merged into main only).
_gitflow_checkout_containing_base() {
  local br="$1" dev main
  dev="$(_gitflow_develop)"; main="$(_gitflow_main)"
  if git merge-base --is-ancestor "$br" "refs/heads/$dev" 2>/dev/null; then
    git checkout -q "$dev"
  else
    git checkout -q "$main"
  fi
}

# gitflow_delete <branch> → the one sanctioned way to delete a branch, local
# copy then origin copy. finish calls it after its merges; the CLI exposes it
# for a branch merged elsewhere (a Gitea PR, a hand merge). Refuses, branch
# KEPT: rc 2 no such branch · rc 6 protected base (never deleted) or main,
# develop, master in ANY mode (a legacy branch of a migrated fork is deleted by
# hand, lib/gitflow-vendor.md) · rc 5 not merged into a base · rc 7 vendor
# patch branch (permanent).
gitflow_delete() {
  local br="${1:-}"
  _gitflow_release_first || return 1
  if [ -z "$br" ] || ! git rev-parse --verify -q "refs/heads/$br" >/dev/null; then
    echo "gitflow_delete: no local branch '${br:-<missing>}'" >&2; return 2
  fi
  case "$br" in main|develop|master)
    echo "gitflow: REFUSED — '$br' is a protected base, never deleted by gitflow (a legacy branch in a vendor fork is deleted by hand, lib/gitflow-vendor.md)" >&2; return 6 ;;
  esac
  if gitflow_protected_base "$br"; then
    echo "gitflow: REFUSED — '$br' is a protected base, never deleted" >&2; return 6
  fi
  if [ "$(gitflow_model)" = vendor ]; then
    case "$(gitflow_branch_type "$br")" in
      feature|bugfix|backport)
        echo "gitflow: REFUSED — '$br' is a permanent patch branch, never deleted (archive it by hand under $GITFLOW_VENDOR/archived/)" >&2; return 7 ;;
    esac
  fi
  if ! gitflow_merged_into_base "$br"; then
    echo "gitflow: REFUSED — '$br' is not merged into $(_gitflow_bases_text) — branch kept" >&2
    return 5
  fi
  _gitflow_checkout_containing_base "$br"
  # LRN-161: `-d` judges against the upstream when one is set, against HEAD
  # otherwise. The ancestor check above is the real gate, so HEAD must be the
  # base that contains <br> and a lagging upstream (manual mode) must go.
  git branch -q --unset-upstream "$br" 2>/dev/null || true
  git branch -q -d "$br" || { echo "gitflow: git refused to delete '$br' — branch kept" >&2; return 5; }
  _gitflow_delete_remote "$br"
}

# _gitflow_purge_transient → remove the committed transient planning artifacts
# (BDR-065) from the CURRENT branch just before the directed merge. Result: the
# removal rides the feature/bugfix branch, whose earlier commits stay reachable
# from develop through the --no-ff merge (`git show <sha>:…` = the archive),
# while develop's TIP lands clean. Automates the manual post-merge chore that
# BDR-065 left as doctrine (and that slipped once — commit 655e364).
#
# BEST-EFFORT BY CONTRACT: this NEVER aborts a finish. Nothing tracked → no-op;
# uncommitted changes under those paths, or a failed commit → warn + degrade to
# the old manual-cleanup behaviour, index/tree restored, merge still proceeds.
# The scoped commit (`-- <paths>`) records only the deletions, so a dirty index
# is never swept in. Opt out with GITFLOW_PURGE_TRANSIENT=0.
_gitflow_purge_transient() {
  [ "${GITFLOW_PURGE_TRANSIENT:-1}" = 1 ] || return 0
  _gitflow_release_first || return 1
  local p; local -a tracked=()
  for p in "${GITFLOW_TRANSIENT_PATHS[@]}"; do
    [ -n "$(git ls-files -- "$p")" ] && tracked+=("$p")
  done
  [ "${#tracked[@]}" -gt 0 ] || return 0             # nothing tracked → no-op
  # only purge paths with no pending changes → git rm is all-or-nothing safe and
  # never discards uncommitted work under docs/superpowers.
  if ! git diff --quiet HEAD -- "${tracked[@]}" 2>/dev/null; then
    echo "gitflow: transient artifacts have uncommitted changes — purge skipped, finishing without it (clean up by hand)" >&2
    return 0
  fi
  if git rm -r -q -- "${tracked[@]}" >/dev/null 2>&1 \
     && git commit -q -m "chore: purge transient planning artifacts (BDR-065)" -- "${tracked[@]}"; then
    echo "gitflow: purged transient planning artifacts before merge (${tracked[*]})" >&2
  else
    echo "gitflow: transient-artifact purge failed — finishing without it (clean up by hand)" >&2
    git reset -q HEAD -- "${tracked[@]}" 2>/dev/null || true   # unstage any partial rm
    git checkout -q -- "${tracked[@]}" 2>/dev/null || true     # restore working tree
  fi
  return 0
}

# _gitflow_vendor_sync_origin → before a vendor finish decides, bring the two
# bases level with origin (the team's state, not this clone's): fetch --prune
# origin (a failure warns and the decision falls back on the local copies),
# then for upstream/latest and <vendor>/latest, when origin's copy differs: a
# local copy behind it is fast-forwarded (update-ref, guarded by the old oid);
# a diverged one refuses; a local <vendor>/latest ahead of origin is fine (the
# merge pushes it), a local upstream/latest ahead is not. No origin → no-op.
# rc 0 ok · rc 2 a base differs from origin's, reconcile it first.
_gitflow_vendor_sync_origin() {
  local b o l
  git remote get-url origin >/dev/null 2>&1 || return 0
  _gitflow_timeout git fetch -q --prune origin >/dev/null 2>&1 \
    || echo "gitflow_finish: could not fetch origin — deciding on local copies" >&2
  for b in "$GITFLOW_VENDOR_UPSTREAM" "$GITFLOW_VENDOR_LATEST"; do
    o="$(git rev-parse -q --verify "refs/remotes/origin/$b" 2>/dev/null)" || continue
    l="$(git rev-parse -q --verify "refs/heads/$b" 2>/dev/null)" || continue
    [ "$o" = "$l" ] && continue
    if git merge-base --is-ancestor "$l" "$o" 2>/dev/null; then
      git update-ref "refs/heads/$b" "$o" "$l" && continue
    elif [ "$b" = "$GITFLOW_VENDOR_LATEST" ] && git merge-base --is-ancestor "$o" "$l" 2>/dev/null; then
      continue
    fi
    echo "gitflow_finish: $b differs from origin's — reconcile it first" >&2; return 2
  done
}

# Vendor-fork finish (lib/gitflow-vendor.md). A patch branch (feature, bugfix,
# backport) must descend from upstream/latest; it merges --no-ff into every
# integration branch already on that base (<vendor>/latest, open
# <vendor>/release/*) and is KEPT — permanent, never purged nor deleted. During
# an upstream bump this sends a branch built on the new base into the release,
# never into a latest still on the old base. A chore merges into
# <vendor>/latest and is deleted. A release is an upstream bump: the project
# runbook integrates it. rc 0 merged · rc 2 refused · rc 4 conflict.
_gitflow_finish_vendor() {
  local br="$1" type="$2" up="$GITFLOW_VENDOR_UPSTREAM" dev="$GITFLOW_VENDOR_LATEST" t
  local -a targets=()
  case "$type" in
    feature|bugfix|backport)
      _gitflow_vendor_sync_origin || return $?
      git merge-base --is-ancestor "refs/heads/$up" "$br" 2>/dev/null \
        || { echo "gitflow_finish: '$br' does not descend from $up — it belongs to an older upstream base (lib/gitflow-vendor.md § Upstream bump)" >&2; return 2; }
      while IFS= read -r t; do
        t="${t#refs/heads/}"
        if [ "$t" != "$dev" ] && [ "$(git for-each-ref --format='%(upstream:track)' "refs/heads/$t")" = '[gone]' ]; then
          echo "gitflow: $t was deleted on origin — skipped" >&2; continue
        fi
        git merge-base --is-ancestor "refs/heads/$up" "refs/heads/$t" 2>/dev/null && targets+=("$t")
      done < <(git for-each-ref --format='%(refname)' "refs/heads/$dev" "refs/heads/$GITFLOW_VENDOR/release/")
      [ "${#targets[@]}" -gt 0 ] \
        || { echo "gitflow_finish: no integration branch on $up ($dev or $GITFLOW_VENDOR/release/*) — nothing to merge into" >&2; return 2; }
      for t in "${targets[@]}"; do
        _gitflow_merge_into "$t" "$br" || return $?
      done
      git checkout -q "$br" || return 1
      echo "gitflow: $br kept (permanent patch branch)" >&2 ;;
    chore)
      _gitflow_merge_into "$dev" "$br" && gitflow_delete "$br" ;;
    release)
      echo "gitflow_finish: '$br' is an upstream bump — integrate it with the project runbook (pseudomerge), not finish" >&2; return 2 ;;
    *) echo "gitflow_finish: '$br' is not a finishable vendor branch" >&2; return 2 ;;
  esac
}

# gitflow_finish [<type> <name>] → directed merge of the CURRENT branch per its
# type, then gitflow_delete (refuses main/develop and anything unmerged). WHEN
# to call this is the human gate (SKILL.md).
#
# The merge source is ALWAYS the checked-out branch (HEAD) — that is the contract.
# The optional <type> <name> is a SAFETY ASSERTION, not a target selector: if you
# name a branch it MUST equal the current one, else finish refuses loudly instead
# of silently merging whatever you happen to be standing on. (Guards the audit UX
# trap: `finish bugfix audit-bugs` run from feature/audit-tokens merged the wrong
# branch — args were silently ignored. See BLK-015 / LRN-089.) No args = unchanged.
gitflow_finish() {
  local br type model req_type="${1:-}" req_name="${2:-}"
  _gitflow_release_first || return 1
  br="$(git symbolic-ref --short -q HEAD)" || { echo "gitflow_finish: detached HEAD" >&2; return 3; }
  model="$(gitflow_model)"
  if [ -n "$req_type" ] || [ -n "$req_name" ]; then
    [ "$req_type/$req_name" = "$br" ] \
      || { [ "$model" = vendor ] && [ "$GITFLOW_VENDOR/$req_type/$req_name" = "$br" ]; } \
      || {
      echo "gitflow_finish: operates on the current branch '$br', but you asked '$req_type/$req_name' — checkout '$req_type/$req_name' first (or run finish with no args)." >&2
      return 2
    }
  fi
  type="$(gitflow_branch_type "$br")"
  if [ "$model" = vendor ]; then
    _gitflow_finish_vendor "$br" "$type"; return $?
  fi
  case "$type" in
    feature|bugfix)
      _gitflow_purge_transient   # BDR-065 auto-cleanup, on HEAD, pre-merge; never blocks
      _gitflow_merge_into "$GITFLOW_DEVELOP" "$br" && gitflow_delete "$br" ;;
    chore)
      _gitflow_merge_into "$GITFLOW_DEVELOP" "$br" && gitflow_delete "$br" ;;
    release)
      _gitflow_merge_into "$GITFLOW_MAIN" "$br" \
        && _gitflow_merge_into "$GITFLOW_DEVELOP" "$br" \
        && gitflow_delete "$br" ;;
    hotfix)
      _gitflow_merge_into "$GITFLOW_MAIN" "$br" \
        && _gitflow_merge_into "$GITFLOW_DEVELOP" "$br" \
        && { gitflow_release_open && _gitflow_merge_into_open_releases "$br" || true; } \
        && gitflow_delete "$br" ;;
    *) echo "gitflow_finish: '$br' is not a finishable gitflow branch" >&2; return 2 ;;
  esac
}

# ── worktree-remove (free a linked worktree only when nothing can be lost) ───
# Each _gitflow_wt_* predicate takes the worktree root, works from any cwd of
# the repo, and prints its reason text (one per line) or nothing. A git command
# that fails is a reason: what cannot be read is kept. The look into the build
# folders must also prove it ran to its end.

# Ticks since boot at which <pid> started (field 22 of /proc/<pid>/stat), or
# nothing. Field 2 may hold spaces and parentheses: parse after the last `)`.
_gitflow_pid_start() {
  local stat
  local -a f
  stat="$(cat "/proc/$1/stat" 2>/dev/null)" || return 0
  read -r -a f <<<"${stat##*) }"
  echo "${f[19]:-}"
}

# _gitflow_agent_lock_state <pid> <start> → live | stale. A running pid whose
# start cannot be compared counts as live.
_gitflow_agent_lock_state() {
  local now
  if ! kill -0 "$1" 2>/dev/null && ! ps -p "$1" >/dev/null 2>&1; then
    echo stale; return 0
  fi
  now="$(_gitflow_pid_start "$1")"
  if [ -n "$now" ] && [ "$now" != "$2" ]; then echo stale; else echo live; fi
}

# The reason file of the lock on worktree <path> (there only when locked).
_gitflow_wt_lockfile() {
  local gd
  gd="$(git -C "$1" rev-parse --path-format=absolute --git-dir)" || return 1
  echo "$gd/locked"
}

# _gitflow_wt_lock <path> → none | live | stale | ours | other. live and stale
# are the harness's agent lock, ours starts with `orchestrate `.
_gitflow_wt_lock() {
  local file reason re
  file="$(_gitflow_wt_lockfile "$1")" || { echo other; return 0; }
  [ -e "$file" ] || { echo none; return 0; }
  reason="$(cat "$file" 2>/dev/null)"
  re='^claude agent .* \(pid ([0-9]+) start ([0-9]+)\)$'
  if [[ $reason =~ $re ]]; then
    _gitflow_agent_lock_state "${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}"
    return 0
  fi
  case "$reason" in "orchestrate "*) echo ours ;; *) echo other ;; esac
}

# The reason a lock gives to keep the worktree; stale and ours give none.
_gitflow_wt_lock_reason() {
  local state why
  state="$(_gitflow_wt_lock "$1")"
  case "$state" in live|other) ;; *) return 0 ;; esac
  why="$(cat "$(_gitflow_wt_lockfile "$1")" 2>/dev/null | tr '\n' ' ')"
  echo "$state lock: ${why:-no reason given}"
}

_gitflow_wt_operation() {         # <path>
  local pair at
  for pair in MERGE_HEAD:merge rebase-merge:rebase rebase-apply:rebase \
              CHERRY_PICK_HEAD:cherry-pick REVERT_HEAD:revert \
              sequencer:cherry-pick BISECT_LOG:bisect; do
    at="$(git -C "$1" rev-parse --path-format=absolute \
            --git-path "${pair%%:*}")" \
      || { echo "git cannot be read"; return 0; }
    [ ! -e "$at" ] || echo "${pair##*:} in progress"
  done
}

# <count-label> then the listed names on stdin → one reason line, first 5 names.
_gitflow_wt_name_list() {
  local n=0 names="" line
  while read -r line; do
    [ -n "$line" ] || continue
    n=$((n + 1))
    [ "$n" -le 5 ] && names="$names${names:+, }$line"
  done
  [ "$n" -eq 0 ] || echo "$n $1: $names"
}

_gitflow_wt_changed() {           # <path>: modified, untracked, hidden entries
  local out
  out="$(git -C "$1" status --porcelain --untracked-files=all \
           --ignore-submodules=none)" || { echo "git status failed"; return 0; }
  printf '%s\n' "$out" | _gitflow_wt_name_list "modified or untracked file(s)"
  out="$(git -C "$1" ls-files -v)" || { echo "git ls-files failed"; return 0; }
  out="$(printf '%s\n' "$out" | sed -n 's/^[[:lower:]S] //p')" \
    || { echo "the hidden files could not be listed"; return 0; }
  printf '%s\n' "$out" | _gitflow_wt_name_list \
    "file(s) hidden by assume-unchanged or skip-worktree"
}

# rc 0 when the ignored entry <e> may be rebuilt: a collapsed directory named
# like a build or cache output (its files are still looked into), or a
# generated file.
_gitflow_wt_rebuildable() {
  local e="$1" dir
  case "$e" in
    */) dir="${e%/}"; dir="${dir##*/}" ;;
    *.tsbuildinfo|*.pyc) return 0 ;;
    *) return 1 ;;
  esac
  case "$dir" in
    node_modules|target|dist|build|.next|.nuxt|.output|.astro|.svelte-kit) ;;
    .turbo|.cache|coverage|__pycache__|.pytest_cache|.mypy_cache) ;;
    .ruff_cache|.venv|venv|.gradle) ;;
    *) return 1 ;;
  esac
}

# rc 1 when git failed or said anything: it warns of a folder it cannot open,
# and goes on.
_gitflow_wt_ignored_list() {      # <path> [flag]: ignored, folders collapsed
  local err rc
  { err="$(git -C "$1" -c core.quotePath=false ls-files --others --ignored \
      --exclude-standard --directory ${2:+"$2"} 2>&1 >&3 3>&-)"; rc=$?; } 3>&1
  [ "$rc" -eq 0 ] && [ -z "$err" ]
}

# Folders only, names only: what a removal takes away without keeping it.
_gitflow_wt_note_rebuildable() {  # <path>
  local out e names=""
  out="$(_gitflow_wt_ignored_list "$1" --no-empty-directory)" || return 0
  printf '%s\n' "$out" | {
    while IFS= read -r e; do
      case "$e" in */) ;; *) continue ;; esac
      _gitflow_wt_rebuildable "$e" || continue
      names="$names${names:+, }$e"
    done
    [ -z "$names" ] \
      || echo "gitflow: removed with it (rebuildable): $names" >&2
  }
}

# <label>, names on stdin → one reason line each for 10, then a count.
_gitflow_wt_first10() {
  local e n=0
  while IFS= read -r e; do
    [ -n "$e" ] || continue
    n=$((n + 1))
    [ "$n" -gt 10 ] || echo "$1: $e"
  done
  [ "$n" -le 10 ] || echo "$1: $((n - 10)) more"
}

# The _gitflow_wt_doubts* functions print the doubts of one looked-into folder
# <dir> (./path): `F <file>` a copy of a committed file may clear, `X <name>`
# nothing clears. rc 1 when they did not see all of it. A line a newline in a
# name has cut off makes the folder itself a doubt.

# node_modules: packages are not judged; the manager's own files are known, and
# a clone at any depth may hold work.
_gitflow_wt_doubts_deps() {       # <dir>
  { find "$1/." ! -name . -prune -type f -print && echo // \
      && find "$1" -name '.[Gg][Ii][Tt]' ! -type l -print -prune
  } 2>/dev/null | d="$1" LC_ALL=C awk '
    BEGIN { d = ENVIRON["d"]; split(".package-lock.json .yarn-integrity " \
      ".yarn-state.yml .modules.yaml .pnpm-workspace-state.json " \
      ".pnpm-workspace-state-v1.json", a); for (i in a) own[a[i]] = 1 }
    $0 == "//" { git = 1; next }
    { sub(/\/\.\//, "/") }
    index($0, d "/") != 1 { if (!cut++) print "X " d "/"; next }
    git { print "X " $0; next }
    !(substr($0, length(d) + 2) in own) { print "X " $0 }'
}

# A virtual environment holds what `venv` puts there, nothing else. The slash
# is a variable: bash 3.2 keeps the backslash of an escaped replacement.
_gitflow_wt_doubts_venv() {       # <dir>
  local out p rc=0 slash=/
  out="$(find "$1/." ! -name . -prune ! -type l -print 2>/dev/null)" || rc=1
  while IFS= read -r p; do
    p="${p/\/.\//$slash}"
    case "$p" in ""|"$1"/*) ;; *) echo "X $1/"; continue ;; esac
    case "${p##*/}" in
      ""|bin|include|Include|lib|Lib|lib64|Scripts|share|etc|man) ;;
      pyvenv.cfg|.gitignore|.lock|CACHEDIR.TAG) ;;
      *) [ ! -d "$p" ] || p="$p/"; echo "X $p" ;;
    esac
  done <<<"$out" || rc=1
  return "$rc"
}

# <dir> → its executables without extension that start like a binary, ELF or
# Mach-O. Past 2000 they are not read, and so stay doubts.
_gitflow_wt_binaries() {          # <dir>
  local out p head n=0 LC_ALL=C
  out="$(find "$1" -type d -name node_modules -prune -o \
           -type f ! -name '*.*' -perm -u+x -print)" || return 1
  while IFS= read -r p; do
    n=$((n + 1))
    [ "$n" -le 2000 ] || break
    [ -r "$p" ] || continue
    head=""
    IFS= read -r -d '' -n 4 head <"$p"   # a NUL or the end cuts it short
    case "$head" in
      $'\x7fELF'|$'\xca\xfe\xba\xbe') ;;
      $'\xcf\xfa\xed\xfe'|$'\xce\xfa\xed\xfe') ;;
      $'\xfe\xed\xfa\xcf'|$'\xfe\xed\xfa\xce') ;;
      *) continue ;;
    esac
    printf '%s\n' "$p"
  done <<<"$out"
}

# Three lists, `//` between them: what says which kind a folder is, the binaries
# (asked for with <binaries> 1), then every file and `.git`. A nested
# node_modules is named, never entered.
_gitflow_wt_tree_lists() {        # <dir> <binaries>
  local rc=0
  find "$1" -type d -name node_modules -print -prune \
    -o -type d -name CMakeFiles -print \
    -o -type f \( -name pyvenv.cfg -o -name CACHEDIR.TAG -o -name HEAD \
                  -o -name .rustc_info.json -o -name '*.whl' \) -print || rc=1
  echo //
  [ "$2" -eq 0 ] || _gitflow_wt_binaries "$1" || rc=1
  echo //
  find "$1" -type d -name node_modules -prune -o \
    -name '.[Gg][Ii][Tt]' ! -type l -print -prune -o -type f -print || rc=1
  return "$rc"
}

# awk: mark() learns the kind of a folder from the first list; rule() says how a
# path is judged: d directly in a cargo target, s below it, p personal names
# only (cargo's intermediates, CMakeFiles), o any other, "" not judged here (a
# venv, a bare clone). known() and placed() say what is a product by its place.
GITFLOW_WT_AWK_PATHS='
  function base(p) { sub(/.*\//, "", p); return p }
  function parent(p) { sub(/\/[^\/]*$/, "", p); return p }
  function under(f, name) {
    while (f != d) { f = parent(f); if (base(f) == name) return 1 }
    return 0
  }
  function mark(f,   n, h, w) {
    n = base(f); h = parent(f)
    if (n == "node_modules") nested[f] = 1
    else if (n == "CMakeFiles") cmake[h] = 1
    else if (n == "pyvenv.cfg") { if (h != d) venv[h] = 1 }
    else if (n == "HEAD") { if (h ~ /[^\/]\.git$/) bare[h] = 1 }
    else if (n ~ /\.whl$/) { split(n, w, "-"); wheel[h "/" w[1] "-" w[2]] = 1 }
    else if (base(h) == "target") cargo[h] = 1
  }
  function rule(f,   c, mid, cm) {
    while (f != d) {
      f = parent(f)
      if (f in venv || f in bare) return ""
      if (f in cargo) {
        if (c == "") return "d"
        return (mid && c != "tmp") || cm ? "p" : "s"
      }
      c = base(f)
      if (c == "CMakeFiles") cm = 1
      if (c ~ /^(\.fingerprint|deps|build|incremental)$/) mid = 1
    }
    return cm ? "p" : "o"
  }
  # what builds and caches write where the names would be doubted
  function known(f, r,   n, h) {
    n = base(f); h = parent(f)
    if (r ~ /[ds]/ && n ~ /^(CACHEDIR\.TAG|\.cargo-([a-z]+-)?lock)$/) return 1
    if (r == "d") return \
      n ~ /^\.(rustc_info|rustdoc_fingerprint|future-incompat-report)\.json$/
    if (n == "CMakeConfigureLog.yaml") return f ~ /\/CMakeFiles\//
    if (h in cmake && n ~ /^(CTestTestfile|cmake_install)\.cmake$/) return 1
    if (h in cmake && n ~ /^(install_manifest\.txt|\.ninja_(deps|log))$/)
      return 1
    if (n ~ /^[0-9a-f]*[a-f][0-9a-f]*\.tar\.zst$/) return under(f, ".turbo")
    if (n ~ /^cache\.([0-9]+\.)?db$/) return under(f, ".mypy_cache")
    return sub(/\.tar\.gz$/, "", f) && f in wheel
  }
  # a product by its place: only "no build writes this" is lifted, a personal
  # or secret name still counts
  function placed(f, r,   n, h) {
    n = base(f); h = parent(f)
    if (n == "version.json" && base(h) == "_app") return 1
    if (n == "package.json" && h ~ /\/\.output\/server$/) return 1
    if (n == "DartConfiguration.tcl" && h in cmake) return 1
    if (r == "s" && (f ~ /\.dSYM\/Contents\// \
        || (n ~ /(LICENSE|COPYRIGHT|NOTICE)|^\.lock$/ && under(f, "doc")) \
        || (n ~ /\.json$/ && under(f, "criterion")) \
        || (n ~ /^std(out|err)$/ && base(h) ~ /^flycheck[0-9]+$/))) return 1
    if (n ~ /\.pf_[^.]*$/ && under(f, "pagefind")) return 1
    for (; h != d; h = parent(h))
      if (h ~ /\/Testing\/Temporary$/ && parent(parent(h)) in cmake) return 1
    return 0
  }
'

# The lists → `<rule> <path>` for what the judge takes, `r <product>`,
# `N <node_modules>` and `V <venv>` to judge by their own rule, `X <name>`.
_gitflow_wt_zones() {             # <dir>
  d="$1" LC_ALL=C awk "$GITFLOW_WT_AWK_PATHS"'
    BEGIN { d = ENVIRON["d"] }
    $0 == "//" { list++; next }
    index($0, d "/") != 1 { if (!cut++) print "X " d "/"; next }
    list == 0 { mark($0); next }
    list == 1 { print "r " $0; next }
    { r = rule($0)
      if (r == "") next
      if (tolower(base($0)) == ".git") print "X " $0
      else if (!known($0, r)) {
        if (placed($0, r)) print "r " $0
        print r " " $0 } }
    END {
      for (f in nested) if (rule(f) != "") print "N " f
      for (f in venv) if (rule(f) != "") print "V " f
      for (f in bare) if (rule(f) != "") print "X " f "/" }'
}

# The `<rule> <path>` lines on stdin → `F` doubts, by the name; the `N`, `V`
# and `X` lines pass.
_gitflow_wt_judge() {             # <strict>
  strict="$1" personal="$GITFLOW_WT_PERSONAL" secret="$GITFLOW_WT_SECRET" \
    data="$GITFLOW_WT_DATA_EXT" product="$GITFLOW_WT_PRODUCT" \
    config="$GITFLOW_WT_CONFIG" LC_ALL=C awk '
    function doubtful(n, r, p,   b, s) {
      while (tolower(n) ~ /\.(gz|br|zst|xz|bz2|lz4)$/) sub(/\.[^.]*$/, "", n)
      b = tolower(n); s = b; sub(/^\./, "", s)
      if (b ~ ENVIRON["personal"]) return 1
      if (r == "p") return 0
      if (b ~ ENVIRON["secret"] \
          && (s ~ ENVIRON["data"] || (s !~ /\./ && !(r == "s" && p in made))))
        return 1
      if (r != "s" && (r != "o" || ENVIRON["strict"] != 1)) return 0
      if (n == "browserconfig.xml") return 0
      if (b ~ ENVIRON["config"] && s ~ ENVIRON["data"]) return 1
      return n !~ ENVIRON["product"] && !(p in made)
    }
    /^r / { made[substr($0, 3)] = 1; next }
    !/^[dspo] / { print; next }
    { r = substr($0, 1, 1); p = substr($0, 3); n = p; sub(/.*\//, "", n)
      if (r == "d" || doubtful(n, r, p)) print "F " p }'
}

# Any other folder. strict=1, an output folder that is not cargo's: a file no
# build is known to produce is a doubt.
_gitflow_wt_doubts_tree() {       # <dir>
  local strict=0 bins=0 found line rc=0
  case "${1##*/}" in dist|build|.output|coverage|target) strict=1 bins=1 ;; esac
  if [ "${1##*/}" = target ] \
     && { [ -f "$1/CACHEDIR.TAG" ] || [ -f "$1/.rustc_info.json" ]; }; then
    strict=0
  fi
  found="$(_gitflow_wt_tree_lists "$1" "$bins" 2>/dev/null \
    | _gitflow_wt_zones "$1" | _gitflow_wt_judge "$strict")" || rc=1
  while IFS= read -r line; do
    case "$line" in
      "N "*) _gitflow_wt_doubts_deps "${line#N }" \
               || { echo "X ${line#N }/"; rc=1; } ;;
      "V "*) _gitflow_wt_doubts_venv "${line#V }" \
               || { echo "X ${line#V }/"; rc=1; } ;;
      ?*) printf '%s\n' "$line" ;;
    esac
  done <<<"$found" || rc=1
  return "$rc"
}

_gitflow_wt_doubts() {            # <dir>
  if [ "${1##*/}" = node_modules ]; then
    _gitflow_wt_doubts_deps "$1"
  elif [ -f "$1/pyvenv.cfg" ]; then
    _gitflow_wt_doubts_venv "$1"
  else
    case "${1##*/}" in
      venv|.venv) echo "X $1/" ;;
      *) _gitflow_wt_doubts_tree "$1" ;;
    esac
  fi
}

# <root>, the ignored entries on stdin → the doubts of each looked-into folder.
# rc 1 when one was not seen whole; it is named.
_gitflow_wt_suspects() {
  local e rc=0
  while IFS= read -r e; do
    case "$e" in */) ;; *) continue ;; esac
    _gitflow_wt_rebuildable "$e" || continue
    (cd "$1" && _gitflow_wt_doubts "./${e%/}") || { echo "X ./$e"; rc=1; }
  done
  return "$rc"
}

# <root>, doubts on stdin → their names, without the `F` files whose content
# HEAD holds. At most 2000 files are hashed, the rest stay doubts. rc 1 when a
# stage failed.
_gitflow_wt_uncommitted() {
  local all files
  all="$(cat)" || return 1
  [ -n "$all" ] || return 0
  files="$(printf '%s\n' "$all" | sed -n 's/^F //p' | awk 'NR <= 2000')" \
    || return 1
  ( rc=0
    git -C "$1" ls-tree -r HEAD | awk '{ print "H " $3 }' || rc=1
    [ -z "$files" ] || printf '%s\n' "$files" \
      | git -C "$1" hash-object --no-filters --stdin-paths | sed 's/^/I /' \
      || rc=1
    echo //
    printf '%s\n' "$all" && exit "$rc"
  ) 2>/dev/null | LC_ALL=C awk '
    $0 == "//" { body = 1; next }
    !body { if ($1 == "H") head[$2] = 1; else id[++n] = $2; next }
    { name = substr($0, 3) }
    /^F / { i++; if ((i in id) && (id[i] in head)) next }
    { sub(/^\.\//, "", name); print name }'
}

# <root> <ignored entries> → the doubtful names, then `//done` only when every
# stage ran to its end: an empty list alone proves nothing.
_gitflow_wt_inspect() {
  (set -o pipefail
   _gitflow_wt_suspects "$1" <<<"$2" | _gitflow_wt_uncommitted "$1") \
    && echo //done
}

_gitflow_wt_ignored() {           # <path>: names only, first 10 of each kind
  local out all e seen bad=0
  out="$(_gitflow_wt_ignored_list "$1" --no-empty-directory)" || bad=1
  all="$(_gitflow_wt_ignored_list "$1")" || bad=1
  [ "$bad" -eq 0 ] || echo "git could not read every ignored folder"
  # a pipe: a here-string that cannot be written would give no reason
  printf '%s\n' "$out" | while IFS= read -r e; do
    _gitflow_wt_rebuildable "$e" || printf '%s\n' "$e"
  done | _gitflow_wt_first10 "ignored, not rebuildable"
  # to git, a folder holding only a `.git` or an unreadable one is empty:
  # what is looked into comes from the list that keeps those.
  seen="$(_gitflow_wt_inspect "$1" "$all")"
  case "$seen" in
    *//done) seen="${seen%//done}" ;;
    *) echo "perhaps not rebuildable: the build folders could not be" \
            "looked into" ;;
  esac
  printf '%s\n' "$seen" | _gitflow_wt_first10 "perhaps not rebuildable"
}

_gitflow_wt_unsaved() {           # <path>: everything only this folder holds
  _gitflow_wt_changed "$1"
  _gitflow_wt_ignored "$1"
}

# A folder its owner cannot write: git deletes the rest, then fails on it.
_gitflow_wt_readonly() {          # <path>
  local out p
  out="$(cd "$1" && find . -type d ! -perm -u+w -print 2>/dev/null)" \
    || echo "the folders could not all be checked for write permission"
  printf '%s\n' "$out" \
    | while IFS= read -r p; do printf '%s\n' "${p#./}"; done \
    | _gitflow_wt_first10 "read-only folder, git could not remove it"
}

# <path>, revisions on stdin (^sha excludes) → how many commits reachable from
# them no branch, remote branch or tag holds, the assembled ones aside. The x
# keeps a commit with an empty committer email a line. rc 1 git failed.
_gitflow_wt_orphans() {
  local out
  out="$(git -C "$1" log --no-show-signature --format='x%ce' --stdin \
           --not --branches --remotes --tags)" || return 1
  printf '%s\n' "$out" | ours="$GITFLOW_ASSEMBLE_EMAIL" awk '
    $0 != "" && $0 != "x" ENVIRON["ours"] { n++ } END { print n + 0 }'
  return 0                        # an awk that failed reads as unknown
}

# Commits of a detached HEAD that no ref holds.
_gitflow_wt_detached() {
  local n
  n="$(_gitflow_wt_orphans "$1" <<<HEAD)" \
    || { echo "git log failed"; return 0; }
  [ "$n" = 0 ] || echo "detached HEAD, ${n:-unknown} commit(s) no branch holds"
}

# <path> → the revisions only the folder may remember, one per line: its HEAD
# log and its private refs; then, excluded, all a branch log reaches (that log
# outlives the folder). rc 1 git failed.
_gitflow_wt_memory() {
  local kept
  git -C "$1" log -g --no-show-signature --format=%H HEAD -- || return 1
  git -C "$1" for-each-ref --format='%(objectname)' \
    refs/worktree/ refs/bisect/ refs/rewritten/ || return 1
  kept="$(git -C "$1" log -g --no-show-signature --format=^%H --branches --)" \
    || return 1
  [ -z "$kept" ] || printf '%s\n' "$kept"
}

# <path> → rc 1 when a log of its HEAD is there and cannot be read: git then
# answers rc 0 and nothing, which would read as "nothing to remember".
_gitflow_wt_headlog() {
  local gd
  gd="$(git -C "$1" rev-parse --path-format=absolute --git-dir)" || return 1
  [ -e "$gd/logs" ] || return 0
  [ -d "$gd/logs" ] && [ -x "$gd/logs" ] && [ -r "$gd/logs" ] || return 1
  [ -e "$gd/logs/HEAD" ] || return 0
  [ -f "$gd/logs/HEAD" ] && [ -r "$gd/logs/HEAD" ]
}

# <path> [^HEAD] → those commits, which go with the folder. ^HEAD: what the
# detached HEAD holds has its own sentence.
_gitflow_wt_remembered() {
  local list n
  _gitflow_wt_headlog "$1" \
    || { echo "the log of its HEAD cannot be read"; return 0; }
  list="$(_gitflow_wt_memory "$1")" || { echo "git log failed"; return 0; }
  # nothing to start from: `git log` must not be left to pick HEAD. No
  # here-string: with no temporary file to write, it would read as nothing.
  case $'\n'"$list" in *$'\n'[!^$'\n']*) ;; *) return 0 ;; esac
  n="$(printf '%s\n' "$list" ${2:+"$2"} | _gitflow_wt_orphans "$1")" \
    || { echo "git log failed"; return 0; }
  [ "$n" = 0 ] || echo "${n:-unknown} commit(s) only this worktree remembers" \
                       "(git -C $1 reflog)"
}

# _gitflow_wt_unpushed <path> → commits that only the folder remembers, and
# detached: commits no ref holds. On a branch, push on and origin there:
# commits origin does not have.
_gitflow_wt_unpushed() {
  local br n
  git -C "$1" rev-parse -q --verify HEAD >/dev/null || {
    echo "HEAD has no commit yet, what its log remembers cannot be checked"
    return 0; }
  br="$(git -C "$1" symbolic-ref -q --short HEAD)" || {
    _gitflow_wt_detached "$1"; _gitflow_wt_remembered "$1" '^HEAD'; return 0; }
  _gitflow_wt_remembered "$1"
  (cd "$1" && _gitflow_push_off) && return 0
  git -C "$1" remote get-url origin >/dev/null 2>&1 || return 0
  n="$(git -C "$1" rev-list --count HEAD --not --remotes=origin --)" \
    || { echo "git rev-list failed"; return 0; }
  [ "$n" -eq 0 ] || echo "$n commit(s) of $br not on origin"
}

# rc 0 when <root> is a linked worktree of this repo, registered at that path
# (a copy of the folder points back to another one).
_gitflow_wt_registered() {
  local ours theirs gd
  ours="$(git rev-parse --path-format=absolute --git-common-dir)" || return 1
  theirs="$(git -C "$1" rev-parse --path-format=absolute --git-common-dir \
              2>/dev/null)" || return 1
  [ "$ours" -ef "$theirs" ] || return 1
  gd="$(git -C "$1" rev-parse --path-format=absolute --git-dir)" || return 1
  [ "$(cat "$gd/gitdir" 2>/dev/null)" -ef "$1/.git" ]
}

_gitflow_wt_refuse() {            # <message> → rc 2
  echo "gitflow worktree-remove: $1" >&2
  return 2
}

# _gitflow_wt_resolve <path> → stdout: the real path of a removable candidate.
# rc 2: none given, gone, not a linked worktree root of this repo, or the
# current directory is inside it.
_gitflow_wt_resolve() {
  local top here
  [ -n "$1" ] || { _gitflow_wt_refuse "missing <path>"; return 2; }
  [ -d "$1" ] || { _gitflow_wt_refuse "'$1' does not exist (if 'git worktree \
list' still shows it, its folder was removed by hand)"; return 2; }
  top="$(CDPATH='' cd -- "$1" && pwd -P)" || return 2
  [ "$(git -C "$top" rev-parse --show-toplevel 2>/dev/null)" = "$top" ] \
    || { _gitflow_wt_refuse "'$1' is not the root of a worktree"; return 2; }
  (cd "$top" && _gitflow_in_linked_worktree) \
    || { _gitflow_wt_refuse "'$1' is the main worktree"; return 2; }
  _gitflow_wt_registered "$top" \
    || { _gitflow_wt_refuse "'$1' is not a worktree of this repo"; return 2; }
  here="$(pwd -P)"
  case "$here/" in "$top"/*)
    _gitflow_wt_refuse "the current directory is inside '$1'"; return 2 ;;
  esac
  echo "$top"
}

# _gitflow_wt_release <root> → unlock a stale or `orchestrate ` lock, remove
# without --force; a refusal of git puts the lock back. git may fail after the
# folder is gone: that is not "kept". rc 1 in both cases.
_gitflow_wt_release() {
  local why="" file
  case "$(_gitflow_wt_lock "$1")" in
    stale|ours)
      file="$(_gitflow_wt_lockfile "$1")" || return 1
      why="$(cat "$file")"
      git worktree unlock "$1" || return 1 ;;
  esac
  git worktree remove "$1" && return 0
  if [ -e "$1" ]; then
    [ -z "$why" ] || git worktree lock --reason "$why" "$1"
    echo "gitflow: git refused to remove $1 — kept" >&2
  else
    echo "gitflow: git removed $1, then failed on its own records" \
         "(git worktree prune)" >&2
  fi
  return 1
}

# gitflow_worktree_remove <path> → removes the linked worktree, never a branch.
# Ignored build outputs, dependencies and caches go with it, unless a file in
# them may be something nothing rebuilds.
# Every reason to keep it is printed, one per line. rc 5 kept · rc 2 bad
# argument · rc 1 git refused.
gitflow_worktree_remove() {
  local top reasons line
  _gitflow_release_first || return 1
  top="$(_gitflow_wt_resolve "${1:-}")" || return 2
  reasons="$(_gitflow_wt_lock_reason "$top"; _gitflow_wt_operation "$top"
             _gitflow_wt_unsaved "$top"; _gitflow_wt_readonly "$top"
             _gitflow_wt_unpushed "$top")"
  if [ -z "$reasons" ]; then
    _gitflow_wt_note_rebuildable "$top"
    _gitflow_wt_release "$top"; return $?
  fi
  printf '%s\n' "$reasons" | while IFS= read -r line; do
    echo "gitflow: KEPT $top: $line" >&2
  done
  return 5
}

# ── assemble (the develop a series of finishes would produce) ────────────────

# _gitflow_assemble_commit <dated-from> <tree> <msg> <parent>... → a commit
# object under the assemble identity, both dates the committer date of
# <dated-from>: same inputs, same id.
_gitflow_assemble_commit() {
  local when tree="$2" msg="$3" p
  local -a parents=()
  when="@$(git log -1 --no-show-signature --date=raw \
             --format=%cd "$1")" || return 1
  shift 3
  for p in "$@"; do parents+=(-p "$p"); done
  GIT_AUTHOR_NAME="$GITFLOW_ASSEMBLE_NAME" GIT_AUTHOR_DATE="$when" \
  GIT_COMMITTER_NAME="$GITFLOW_ASSEMBLE_NAME" GIT_COMMITTER_DATE="$when" \
  GIT_AUTHOR_EMAIL="$GITFLOW_ASSEMBLE_EMAIL" \
  GIT_COMMITTER_EMAIL="$GITFLOW_ASSEMBLE_EMAIL" \
    git commit-tree "$tree" "${parents[@]}" -m "$msg"
}

# _gitflow_assemble_purged_tree <commit> <index-file> → the tree of <commit>
# without the transient paths, built in <index-file>: the real index and the
# working tree are not touched.
_gitflow_assemble_purged_tree() {
  local p
  local -a specs=()
  for p in "${GITFLOW_TRANSIENT_PATHS[@]}"; do specs+=(":(top)$p"); done
  GIT_INDEX_FILE="$2" git read-tree "$1" \
    && GIT_INDEX_FILE="$2" git rm --cached -r -f -q --sparse --ignore-unmatch \
         -- "${specs[@]}" >/dev/null \
    && GIT_INDEX_FILE="$2" git write-tree
}

# _gitflow_assemble_purge <commit> → what _gitflow_purge_transient would leave
# on a branch whose tip is <commit>: a purge commit on top of it, or <commit>
# itself (opt-out, nothing tracked there).
_gitflow_assemble_purge() {
  local src="$1" tmp tree rc=0
  [ "${GITFLOW_PURGE_TRANSIENT:-1}" = 1 ] || { echo "$src"; return 0; }
  tmp="$(mktemp -d)" || return 1
  tree="$(_gitflow_assemble_purged_tree "$src" "$tmp/index")" || rc=1
  rm -f "$tmp/index" "$tmp/index.lock"
  rmdir "$tmp"
  [ "$rc" -eq 0 ] || return 1
  [ "$tree" != "$(git rev-parse "$src^{tree}")" ] || { echo "$src"; return 0; }
  _gitflow_assemble_commit "$src" "$tree" \
    "chore: purge transient planning artifacts (BDR-065)" "$src"
}

# _gitflow_assemble_merge <tip> <source> <branch> → the merge commit of <source>
# into <tip>. Attributes are read from <tip>, as the real merge reads those of
# the develop it merges into. rc 4 conflict, files named · rc 1 git failure.
_gitflow_assemble_merge() {
  local out rc files
  out="$(git --attr-source="$1" merge-tree --write-tree --name-only \
           --no-messages "$1" "$2")"
  rc=$?
  if [ "$rc" -eq 1 ]; then
    files="$(printf '%s\n' "$out" | sed 1d | tr '\n' ' ')"
    echo "gitflow: conflict merging $3 → $GITFLOW_DEVELOP: ${files% }" >&2
    return 4
  fi
  if [ "$rc" -ne 0 ]; then
    echo "gitflow: merge-tree failed on $3 (git rc $rc)" >&2; return 1
  fi
  _gitflow_assemble_commit "$2" "$out" \
    "Merge $3 into $GITFLOW_DEVELOP" "$1" "$2"
}

# _gitflow_assemble_step <tip> <branch> → the tip after finishing <branch>.
_gitflow_assemble_step() {
  local src
  src="$(git rev-parse --verify -q "refs/heads/$2^{commit}")" || return 1
  case "$(gitflow_branch_type "$2")" in
    feature|bugfix) src="$(_gitflow_assemble_purge "$src")" || return 1 ;;
  esac
  if git merge-base --is-ancestor "$src" "$1"; then
    echo "gitflow: $2 brings no commit" >&2
    echo "$1"; return 0
  fi
  _gitflow_assemble_merge "$1" "$src" "$2"
}

# _gitflow_assemble_check <branch>... → rc 0 when assemble can run. rc 2 vendor
# fork, no develop, no branch, unknown branch or type · rc 1 git too old.
_gitflow_assemble_check() {
  local br
  if [ "$(gitflow_model)" = vendor ]; then
    echo "gitflow_assemble: not available in a vendor fork" \
         "(lib/gitflow-vendor.md)" >&2
    return 2
  fi
  [ $# -gt 0 ] || { echo "gitflow_assemble: no branch given" >&2; return 2; }
  git show-ref --verify -q "refs/heads/$GITFLOW_DEVELOP" \
    || { echo "gitflow_assemble: base '$GITFLOW_DEVELOP' missing" >&2
         return 2; }
  for br in "$@"; do
    git show-ref --verify -q "refs/heads/$br" \
      || { echo "gitflow_assemble: no local branch '$br'" >&2; return 2; }
    case "$(gitflow_branch_type "$br")" in
      feature|bugfix|chore) ;;
      *) echo "gitflow_assemble: '$br' is not a feature, bugfix or chore" >&2
         return 2 ;;
    esac
  done
  git --attr-source=HEAD merge-tree --write-tree HEAD HEAD \
      >/dev/null 2>&1 && return 0
  echo "gitflow_assemble: this git lacks 'merge-tree --write-tree' or" \
       "'--attr-source' (git 2.41 or later)" >&2
  return 1
}

# finish pulls develop before it merges; assemble never fetches, so it can only
# say when the recorded origin copy is ahead.
_gitflow_assemble_note_origin() {
  local ref="refs/remotes/origin/$GITFLOW_DEVELOP" n
  git show-ref --verify -q "$ref" || return 0
  n="$(git rev-list --count "refs/heads/$GITFLOW_DEVELOP..$ref")" || return 0
  [ "$n" -gt 0 ] || return 0
  echo "gitflow: origin/$GITFLOW_DEVELOP is $n commit(s) ahead of" \
       "$GITFLOW_DEVELOP — finish pulls first, the assembled commit does" \
       "not hold them" >&2
}

# gitflow_assemble <branch>... → stdout: ONE commit id, the develop that the
# ordered gitflow_finish of these branches would produce. Creates objects only:
# no ref, no index, no worktree, no network. Standard model. rc 2 refused ·
# rc 1 git failure or too old · rc 4 conflict; nothing on stdout on any of them.
gitflow_assemble() {
  local tip br
  _gitflow_release_first || return 1          # its temporary index runs a hook
  _gitflow_assemble_check "$@" || return $?
  tip="$(git rev-parse "refs/heads/$GITFLOW_DEVELOP")" || return 1
  _gitflow_assemble_note_origin
  for br in "$@"; do
    tip="$(_gitflow_assemble_step "$tip" "$br")" || return $?
  done
  echo "$tip"
}

# _gitflow_dep14_mangle <version> → the DEP-14 tag form of a Debian version:
# ':'→'%', '~'→'_', a '#' between adjacent dots, a trailing '.'→'.#', a
# trailing '.lock'→'.#lock'. Pure string function; validate before calling.
_gitflow_dep14_mangle() {
  local s="$1"
  s="${s//:/%}"; s="${s//\~/_}"
  while [ "$s" != "${s//../.#.}" ]; do s="${s//../.#.}"; done
  case "$s" in *.lock) s="${s%.lock}.#lock" ;; *.) s="$s#" ;; esac
  echo "$s"
}

# _gitflow_lags_upstream <branch> → rc 0 (and says so) when the checked-out
# branch is behind or diverged from origin after the sync: it could not
# fast-forward. The reference is its upstream; without upstream tracking, the
# remote-tracking copy origin/<branch> when one exists (gitflow_deliver
# fetches it first when the branch has no upstream). A HEAD ahead of that
# reference is no refusal (rc 1), but the note says the branch must be pushed
# too: pushing the tag sends its commits, yet origin's branch ref stays behind
# the tag. A rev-list failure refuses (rc 0): an unreadable comparison never
# passes.
_gitflow_lags_upstream() {
  local ref='@{u}' n
  if ! git rev-parse -q --verify '@{u}' >/dev/null 2>&1; then
    ref="refs/remotes/origin/$1"
    git rev-parse -q --verify "$ref" >/dev/null 2>&1 || return 1
  fi
  n=$(git rev-list --count "HEAD..$ref" 2>/dev/null) || { echo "gitflow_deliver: cannot compare $1 with origin — no tag" >&2; return 0; }
  if [ "$n" -gt 0 ]; then
    echo "gitflow_deliver: $1 is behind or diverged from origin — reconcile it with origin first (no tag)" >&2
    return 0
  fi
  n=$(git rev-list --count "$ref..HEAD" 2>/dev/null) || { echo "gitflow_deliver: cannot compare $1 with origin — no tag" >&2; return 0; }
  if [ "$n" -gt 0 ]; then
    echo "gitflow_deliver: $1 is ahead of origin — the branch must be pushed too: git push origin $1" >&2
  fi
  return 1
}

# gitflow_deliver <version> → vendor-fork delivery (lib/gitflow-vendor.md):
# annotated tag <vendor>/<v> (DEP-14 mangled, message <v>) on the tip of
# <vendor>/latest. No merge (there is no prod branch) and no patch tags: the
# delivery tag already pins every patch branch's state. Runs only on an
# explicit human signal, like finish. Pushes only its own tag: the annotated
# tag would otherwise ride any later `push --follow-tags` of any branch, so in
# auto-push mode it is pushed explicitly (a failure warns, the delivery stands),
# in manual-push mode (or GITFLOW_NO_PUSH=1) the command is printed. Refused,
# nothing tagged, when the tag exists here or on origin, when <vendor>/latest
# lags or diverges from origin's after the sync (tracked or not; without
# upstream, origin's copy is fetched first, see _gitflow_lags_upstream), when
# its tip already carries a <vendor>/* tag, or when its debian/changelog names
# another version than <v> (gbp tags what the changelog says; an unreadable
# first line counts as another version).
# stdout: the tag. rc 2 refused · rc 1 git failure.
gitflow_deliver() {
  local ver="${1:-}" v="$GITFLOW_VENDOR" latest="$GITFLOW_VENDOR_LATEST" tagv out rc old first clver LC_ALL=C
  _gitflow_release_first || return 1
  [ "$(gitflow_model)" = vendor ] || { echo "gitflow_deliver: not a vendor fork (no $latest) — a standard repo releases with /release-candidate" >&2; return 2; }
  case "$ver" in [0-9]*) ;; *) echo "gitflow_deliver: version '$ver' must start with a digit" >&2; return 2 ;; esac
  case "$ver" in *[!A-Za-z0-9.+~:-]*) echo "gitflow_deliver: version '$ver' — Debian version characters only (A-Z a-z 0-9 . + ~ : -)" >&2; return 2 ;; esac
  tagv="$(_gitflow_dep14_mangle "$ver")"
  git check-ref-format "refs/tags/$v/$tagv" || { echo "gitflow_deliver: '$v/$tagv' is not a valid tag name" >&2; return 2; }
  if git rev-parse -q --verify "refs/tags/$v/$tagv" >/dev/null; then echo "gitflow_deliver: tag $v/$tagv already exists" >&2; return 2; fi
  if git remote get-url origin >/dev/null 2>&1; then
    out="$(_gitflow_timeout git ls-remote --tags origin "refs/tags/$v/$tagv" 2>/dev/null)"; rc=$?
    if [ "$rc" -ne 0 ]; then
      echo "gitflow_deliver: origin unreachable — cannot check that tag $v/$tagv is new there" >&2
    elif [ -n "$out" ]; then
      echo "gitflow_deliver: tag $v/$tagv already exists on origin" >&2; return 2
    fi
  fi
  git rev-parse --verify -q "refs/heads/$latest" >/dev/null \
    || { echo "gitflow_deliver: $latest must exist as a local branch" >&2; return 2; }
  git checkout -q "$latest" || return 1
  _gitflow_sync_base
  if ! git rev-parse -q --verify '@{u}' >/dev/null 2>&1 && git remote get-url origin >/dev/null 2>&1; then
    _gitflow_timeout git fetch -q origin "+refs/heads/$latest:refs/remotes/origin/$latest" >/dev/null 2>&1 \
      || echo "gitflow_deliver: could not fetch origin's $latest (origin unreachable, or the branch never pushed) — lag checked against the last known copy" >&2
  fi
  _gitflow_lags_upstream "$latest" && return 2   # never tag a branch that lags origin's
  old="$(git tag --points-at HEAD --list "$v/*")"
  [ -z "$old" ] || { echo "gitflow_deliver: $latest already carries $old — nothing new since the last delivery" >&2; return 2; }
  if git cat-file -e "HEAD:debian/changelog" 2>/dev/null; then
    first="$(git show "HEAD:debian/changelog" 2>/dev/null | sed -n 1p)"
    clver="${first#*(}"; clver="${clver%%)*}"
    [ "$clver" = "$ver" ] \
      || { echo "gitflow_deliver: debian/changelog names '$clver', not '$ver' — fix one of them (nothing tagged)" >&2; return 2; }
  fi
  git tag -a -m "$ver" "$v/$tagv" \
    || { echo "gitflow: $latest NOT tagged — by hand: git tag -a -m '$ver' $v/$tagv $latest" >&2; return 1; }
  if _gitflow_push_off; then
    echo "gitflow: delivered $ver — push is off, push the tag by hand: git push origin refs/tags/$v/$tagv" >&2
  elif ! git remote get-url origin >/dev/null 2>&1; then
    echo "gitflow: delivered $ver — no origin, the tag stays local" >&2
  elif _gitflow_timeout git push -q origin "refs/tags/$v/$tagv" >/dev/null 2>&1; then
    echo "gitflow: delivered $ver — tag $v/$tagv pushed to origin" >&2
  else
    echo "gitflow: delivered $ver — push of tag $v/$tagv FAILED, push it by hand: git push origin refs/tags/$v/$tagv" >&2
  fi
  echo "$v/$tagv"
}

# ── init (resolves BLK-010) + reconcile + hook install ───────────────────────

_gitflow_init_fresh() {            # unborn HEAD → deterministic root commit on main
  local msg="${1:-chore: initial commit}"
  git symbolic-ref HEAD "refs/heads/$GITFLOW_MAIN"   # name the unborn branch 'main'
  git add -A
  git commit -q -m "$msg" \
    || { echo "gitflow_init: nothing staged for the root commit (scaffold first)" >&2; return 1; }
  git branch "$GITFLOW_DEVELOP"
}

_gitflow_init_existing() {         # has commits → ensure main (rename master) + develop
  if ! git rev-parse --verify -q "refs/heads/$GITFLOW_MAIN" >/dev/null; then
    if git rev-parse --verify -q refs/heads/master >/dev/null; then
      git branch -m master "$GITFLOW_MAIN"
    else
      echo "gitflow_init: no '$GITFLOW_MAIN' and no 'master' — refusing to guess the prod branch" >&2
      return 2
    fi
  fi
  git checkout -q "$GITFLOW_MAIN" || return 1
  # The socle (.gitignore + versioned hooks) reaches main through a MERGE: the
  # pre-commit hook is global on the machine (BDR-095), so a direct commit on
  # main is refused even during init, while a merge commit is hook-exempt.
  # Any failure aborts BEFORE develop is created and before a value the lib set
  # is released, so a partial run stays recoverable.
  # one at a time: a path that matches nothing fails the whole add
  git add -- .gitignore 2>/dev/null || true
  git add -- :/.githooks 2>/dev/null || true
  if ! git diff --cached --quiet -- .gitignore :/.githooks 2>/dev/null; then
    _gitflow_adopt_socle || return 1
  fi
  git rev-parse --verify -q "refs/heads/$GITFLOW_DEVELOP" >/dev/null \
    || git branch "$GITFLOW_DEVELOP" "$GITFLOW_MAIN"
}

# Commit the staged socle on chore/gitflow-adopt (a working branch, so the
# pre-commit allows it), merge it --no-ff into main (a merge commit runs no
# pre-commit), delete the branch. The branch forks off main because develop
# does not exist yet at init time.
_gitflow_adopt_socle() {
  local br="chore/gitflow-adopt"
  if git rev-parse --verify -q "refs/heads/$br" >/dev/null; then
    echo "gitflow_init: '$br' already exists (earlier run) — merge or delete it, then re-run" >&2
    return 1
  fi
  git checkout -q -b "$br" || return 1
  git commit -q -m "chore: adopt gitflow socle + versioned hooks" \
    || { echo "gitflow_init: socle commit failed — aborting before hook activation (recoverable)" >&2; return 1; }
  git checkout -q "$GITFLOW_MAIN" || return 1
  git merge --no-ff -q -m "Merge $br into $GITFLOW_MAIN" "$br" \
    || { echo "gitflow_init: socle merge into $GITFLOW_MAIN failed — aborting before hook activation" >&2; return 1; }
  git branch -q -d "$br"
}

# gitflow_init --vendor → turn a clone of an external project into an
# Alphalink vendor fork (lib/gitflow-vendor.md): create <vendor>/latest and
# upstream/latest at HEAD in ONE ref transaction. Needs only a commit (the
# current branch name does not matter, detached is fine). Writes no file and
# makes no commit: the fork's tree stays upstream's, the global hooks protect
# it. Names origin's URL: the push hooks push there, so it must be the
# Alphalink repo before the first start; recommends `upstreamvcs` for
# upstream's remote (DEP-14: a remote named `upstream` makes upstream/latest
# ambiguous). A branch named `upstream` or `alphalink` blocks the transaction
# (ref directory/file conflict): nothing is created, rc 1.
# rc 2 refused (nothing changed) · rc 1 transaction failed.
_gitflow_init_vendor() {
  local head url latest="$GITFLOW_VENDOR_LATEST" ubase="$GITFLOW_VENDOR_UPSTREAM"
  _gitflow_release_first || return 1
  head="$(git rev-parse -q --verify HEAD)" || { echo "gitflow_init --vendor: no commit yet" >&2; return 2; }
  if [ "$(gitflow_model)" = vendor ] || git rev-parse -q --verify "refs/heads/$ubase" >/dev/null 2>&1; then
    echo "gitflow_init --vendor: already a vendor fork ($latest or $ubase exists) — nothing done" >&2; return 2
  fi
  printf 'start\ncreate refs/heads/%s %s\ncreate refs/heads/%s %s\nprepare\ncommit\n' \
         "$latest" "$head" "$ubase" "$head" | git update-ref --stdin >/dev/null \
    || { echo "gitflow_init --vendor: ref transaction failed — nothing created" >&2; return 1; }
  url="$(git remote get-url origin 2>/dev/null | sed 's#://[^/@]*@#://#')"; [ -n "$url" ] || url=none   # no userinfo in the output
  echo "gitflow: vendor fork ready — $latest and $ubase at ${head:0:10}" >&2
  echo "  origin = $url — the push hooks push there: it must be the Alphalink repo before gitflow.sh start; name upstream's remote 'upstreamvcs' (DEP-14), never 'upstream' (lib/gitflow-vendor.md)" >&2
}

# gitflow_init [msg] → idempotent. Order matters (full BLK-010 closure):
# reconcile .gitignore + write the versioned hook FIRST, so the fresh root
# commit / existing adoption commit EMBED them; release a value the lib set LAST,
# so the bootstrap commits run under whatever ran before. It ends well where the
# machine-wide hooks are missing (rc 3 below): said, the repository is set up.
gitflow_init() {
  git rev-parse --git-dir >/dev/null 2>&1 || { echo "gitflow_init: not a git repo" >&2; return 1; }
  if [ "${1:-}" = --vendor ]; then
    [ $# -eq 1 ] || { echo "gitflow_init: --vendor takes no other argument" >&2; return 2; }
    _gitflow_init_vendor; return $?
  fi
  if [ "$(gitflow_model)" = vendor ]; then
    echo "gitflow_init: vendor fork — gitflow init would rename master and commit into upstream's tree; nothing to do (lib/gitflow-vendor.md)" >&2
    return 2
  fi
  # identity precheck — without it the root/socle commit fails mid-run (see fatal
  # guard in _gitflow_init_existing). Fail loud up front instead of half-applying.
  { [ -n "$(git config user.name)" ] && [ -n "$(git config user.email)" ]; } \
    || { echo "gitflow_init: git identity unset (user.name/user.email) — set it first" >&2; return 1; }
  local top
  top=$(git rev-parse --show-toplevel 2>/dev/null) && [ -n "$top" ] \
    || { echo "gitflow_init: no work tree here, nothing written" >&2; return 1; }
  gitflow_reconcile_gitignore || return $?   # socle into .gitignore BEFORE any commit
  _gitflow_release_first || return 1         # BEFORE any command that runs a hook
  # .githooks/ at the top of the repository: a copy, git is never pointed at it
  _gitflow_write_copy "$top" || return $?
  if ! git rev-parse --verify -q HEAD >/dev/null 2>&1; then
    _gitflow_init_fresh "$@" || return $?     # root commit embeds scaffold + socle + hook
  else
    _gitflow_init_existing || return $?       # adoption commit
  fi
  gitflow_activate_hook || [ $? -eq 3 ]       # LAST
}

# Additive reconcile: ensure every non-comment template line is present; append
# only what's missing under a managed marker. NEVER rewrites project-own rules.
gitflow_reconcile_gitignore() {
  local tmpl="$GITFLOW_GITIGNORE_TEMPLATE" gi=".gitignore" line
  local -a missing=()
  [ ! -L "$gi" ] \
    || { echo "gitflow: .gitignore is a link, refused: nothing written" >&2; return 1; }
  [ -f "$tmpl" ] || { echo "gitflow: gitignore template missing: $tmpl" >&2; return 1; }
  [ -e "$gi" ] || : > "$gi"
  while IFS= read -r line; do
    case "$line" in ''|\#*) continue ;; esac
    grep -qxF -- "$line" "$gi" || missing+=("$line")
  done < "$tmpl"
  [ "${#missing[@]}" -gt 0 ] || return 0          # idempotent no-op
  {
    echo ""
    echo "# ── gitflow standard socle (added by gitflow_init; additive, safe to edit) ──"
    printf '%s\n' "${missing[@]}"
  } >> "$gi"
  echo "gitflow: appended ${#missing[@]} socle line(s) to $gi" >&2
}

# Emit the content check of the pre-commit hook. One text for every
# repository: the hook asks at run time whether .commit-check.json is there,
# so the machine-wide hook checks a fresh clone at once.
_gitflow_content_check_block() {
  cat <<'CHECK'

# Content check (lib/commit_check.py), any branch and the first commit of an
# orphan one: private measure data is refused. Merges are not checked. HEAD is
# asked too: removing the switch does not skip the check.
if [ ! -f "$gd/MERGE_HEAD" ] \
  && { git cat-file -e HEAD:.commit-check.json 2>/dev/null \
    || git cat-file -e :.commit-check.json 2>/dev/null; }; then
  # only removals: nothing to read, so the way back needs no tool
  if git diff --cached --quiet --no-renames --no-ext-diff \
    --ignore-submodules=none --diff-filter=d; then
    git cat-file -e :.commit-check.json 2>/dev/null \
      || echo "commit check: SWITCHED OFF by this commit" >&2
  else
    command -v gitleaks >/dev/null 2>&1 || {
      echo "gitflow pre-commit: BLOCKED — gitleaks is required in this repository." >&2
      exit 1
    }
    bash "$HOME/.claude/lib/commit-check.sh" staged || exit 1
  fi
fi
CHECK
}

# Emit the provider-key rule of the pre-commit hook. It needs no gitleaks,
# which may not know these keys.
_gitflow_key_block() {
  cat <<'KEYS'

# Provider keys, any branch, first commit included: the added lines of the
# staged diff, long runs of filler characters set aside. The file is named,
# never the value. Merges are not read.
if [ ! -f "$gd/MERGE_HEAD" ]; then
  seen=$({ git diff --cached -U0 --text --no-color --no-ext-diff --no-textconv
           echo "rc=$?"; } | LC_ALL=C sed -nE -e '/^diff --git /h' \
    -e 's/[xX0*._-]{20,}//g' \
    -e '/^\+.*sk-ant-[a-z]+[0-9]+-[A-Za-z0-9_-]{40,}/{g;s/sk-ant-.*//;p;}' \
    -e '/^rc=[0-9]+$/p')
  case "$seen" in
    rc=0) ;;
    *"
rc=0")
      echo "gitflow pre-commit: BLOCKED — a provider key is staged, in:" >&2
      printf '%s\n' "$seen" | sed -n 's/^diff --git /  /p' >&2
      echo "  Use an environment variable. An example: cut the string, or build it at run time. A real key: revoke it." >&2
      exit 1 ;;
    *) echo "gitflow pre-commit: cannot read the staged changes: BLOCKED" >&2
       exit 1 ;;
  esac
fi
KEYS
}

# Emit the self-contained pre-commit hook. The protected-base test is INLINED
# (mirror of gitflow_protected_base) because the hook runs in arbitrary project
# repos with no access to this lib. Coherence guaranteed by gitflow-test.sh T10.
_gitflow_emit_pre_commit() {
cat <<HOOK
#!/bin/sh
# gitflow pre-commit — generated by gitflow_init. Do not hand-edit.
# Mirrors gitflow_protected_base (lib/gitflow.sh). Drift caught by T10.
gd=\$(git rev-parse --git-dir)
br=\$(git symbolic-ref --short -q HEAD 2>/dev/null)
$(_gitflow_content_check_block)
$(_gitflow_key_block)
git rev-parse --verify -q HEAD >/dev/null 2>&1 || exit 0   # root commit — allow
[ -f "\$gd/MERGE_HEAD" ] && exit 0                          # merge in progress — allow

# Secret backstop (job7) — any branch, not just protected ones. Non-blocking
# if gitleaks isn't installed; auto-discovers ./.gitleaks.toml (repo root).
# gitleaks >= 8.19 scans the index with \`git --staged\`; older builds (Ubuntu's
# 8.16 package) only know \`protect --staged\`, and \`git\` exits 1 there as an
# unknown command — which would block every commit. Probe the subcommand first.
if command -v gitleaks >/dev/null 2>&1; then
  gl_sub=git
  gitleaks git --help >/dev/null 2>&1 || gl_sub=protect
  if ! gitleaks "\$gl_sub" --staged --no-banner >/dev/null 2>&1; then
    echo "gitflow pre-commit: BLOCKED — gitleaks found a secret in staged changes." >&2
    echo "  Details: gitleaks \$gl_sub --staged --no-banner" >&2
    echo "  Genuine false-positive? add an allowlist rule to .gitleaks.toml — never bypass with --no-verify." >&2
    exit 1
  fi
else
  echo "gitflow pre-commit: gitleaks not installed — secret scan skipped (https://github.com/gitleaks/gitleaks)." >&2
fi

# Per-repo opt-out of the branch model (a clone of a foreign project):
#   git config gitflow.protect false
[ "\$(git config --bool --default true gitflow.protect)" = false ] && exit 0

# Vendor fork (lib/gitflow-vendor.md): the ref $GITFLOW_VENDOR_LATEST exists. In any vendor
# fork Claude's files (.claude/, docs/superpowers/) are refused on every branch:
# they would be exported as patches. The vendor bases take NO allowlist. Only a
# LOCAL marker releases upstream's main/develop; a remote-only marker or a
# detection failure keeps both base sets protected.
# The marker is the EXACT ref: for-each-ref also lists refs below the name
# ($GITFLOW_VENDOR_LATEST/x), so the output is filtered whole-line.
if ml=\$(git for-each-ref --format='%(refname)' "refs/heads/$GITFLOW_VENDOR_LATEST" 2>/dev/null); then
  if printf '%s\\n' "\$ml" | grep -qx "refs/heads/$GITFLOW_VENDOR_LATEST"; then ml=x; else ml=; fi
else ml=error; fi
if mr=\$(git for-each-ref --format='%(refname)' "refs/remotes/*/$GITFLOW_VENDOR_LATEST" 2>/dev/null); then
  if printf '%s\\n' "\$mr" | LC_ALL=C grep -qE "^refs/remotes/.+/$GITFLOW_VENDOR_LATEST\$"; then mr=x; else mr=; fi
else mr=error; fi
case "\$ml\$mr" in
  *x*|*error*)
    # pathspec test: no path quoting, case-insensitive (.Claude on a case-folding checkout)
    git diff --cached --quiet --no-renames -- ':(icase).claude' ':(icase)docs/superpowers'
    case \$? in
      0) ;;
      1) echo "gitflow pre-commit: BLOCKED — .claude/ or docs/superpowers/ staged in a vendor fork (Claude's files stay local here)." >&2
         exit 1 ;;
      *) echo "gitflow pre-commit: cannot list staged paths: BLOCKED" >&2; exit 1 ;;
    esac ;;
esac
case "\$br" in
  $GITFLOW_VENDOR_LATEST|$GITFLOW_VENDOR_UPSTREAM)
    case "\$ml\$mr" in
      *x*|*error*)
        echo "gitflow pre-commit: BLOCKED — direct commit on '\$br' (vendor fork base)." >&2
        echo "  Commit on a patch branch (gitflow.sh start feature|bugfix|backport <name>) or a chore, then finish (lib/gitflow-vendor.md)." >&2
        exit 1 ;;
    esac ;;
esac
[ "\$ml" = x ] && exit 0                                     # vendor fork: every other branch is a working branch

case "\$br" in
  $GITFLOW_MAIN|$GITFLOW_DEVELOP) ;;                        # protected — keep checking
  *) exit 0 ;;                                              # working branch — allow
esac

# whitelist: every staged path under .claude/{memory,tasks,audits,deploy}/ or
# .githooks/ (memory/doc/deploy helpers, the hooks themselves) — allow. Rules,
# settings, agents, skills stay blocked. --no-renames lists a rename's source
# too, so a git mv out of a blocked path cannot hide.
staged=\$(git diff --cached --name-only --no-renames) || {
  echo "gitflow pre-commit: cannot list staged paths: BLOCKED" >&2
  exit 1
}
[ -n "\$staged" ] || exit 0
printf '%s\\n' "\$staged" | grep -qvE '^(\.claude/(memory|tasks|audits|deploy)|\.githooks)/'
case \$? in
  0) ;;
  1) exit 0 ;;
  *) echo "gitflow pre-commit: cannot filter staged paths: BLOCKED" >&2; exit 1 ;;
esac

echo "gitflow pre-commit: BLOCKED — direct commit on '\$br'." >&2
echo "  Branch from the right base (feature/bugfix->develop, hotfix->main), or merge." >&2
echo "  (.claude/{memory,tasks,audits,deploy}/ and .githooks/ commits are exempt; foreign clone? git config gitflow.protect false)" >&2
exit 1
HOOK
}

# Emit the self-contained push hook, $1 = post-commit | post-merge: push every
# commit as it lands (BDR-095). `git commit` fires post-commit, `git merge` and
# `git pull` fire post-merge, so both carry the same body. Same contract as
# _gitflow_push_branch, inlined because the hook runs in arbitrary project
# repos with no access to this lib.
_gitflow_emit_push_hook() {
printf '#!/bin/sh\n# gitflow %s — generated by gitflow_init. Do not hand-edit.\nhook=%s\n' "$1" "$1"
cat <<'HOOK'
# Pushes every commit as it lands (BDR-095): a remote only backs up what it
# holds. Never fails the commit: no origin / offline / refused → warning only.
# Opt out for one command with GITFLOW_NO_PUSH=1 (throwaway repos, tests).
[ "${GITFLOW_NO_PUSH:-0}" = 1 ] && exit 0
# Manual-push mode (human-set): git config gitflow.autopush false. Fail closed:
# an unparseable value or a config read failure also means "no push", named.
# Mirrors gitflow_push_mode (lib/gitflow.sh); arms pinned by T18b/T18h/T18q2/T18q4.
v=$(git config --bool gitflow.autopush 2>/dev/null); rc=$?
case "$rc:$v" in
  0:true|1:*) ;;
  0:false) exit 0 ;;
  *) echo "gitflow $hook: gitflow.autopush unreadable (git rc $rc) — NOT pushed, treated as manual push mode; fix the value by hand" >&2; exit 0 ;;
esac
git remote get-url origin >/dev/null 2>&1 || exit 0
br=$(git symbolic-ref --short -q HEAD 2>/dev/null) || exit 0   # detached HEAD — nothing to track
if command -v timeout >/dev/null 2>&1; then t="timeout ${GITFLOW_PUSH_TIMEOUT:-30}"; else t=""; fi
if $t git push -q -u --follow-tags origin "$br" >/dev/null 2>&1; then exit 0; fi
echo "gitflow $hook: push of '$br' FAILED — this commit exists only on this disk." >&2
echo "  Push by hand: git push -u origin $br   (rejected as non-fast-forward? never force-push; ask first)" >&2
exit 0
HOOK
}

# Emit the reference-transaction hook: vetoes the deletion of a protected base
# at the ref layer, whatever issued it — branch -d/-D, update-ref -d, a rename
# (which deletes the old name), a script, a sub-agent. Names inlined like the
# pre-commit's (the hook runs with no access to this lib; drift caught by T19).
# Vendor fork (lib/gitflow-vendor.md): <vendor>/latest and upstream/latest are
# the bases; upstream's main/develop only once the vendor marker is a LOCAL
# branch. pack-refs prunes each loose ref with `<oid> 0…0 <ref>` once
# packed-refs holds `<oid> <ref>` and has released packed-refs.lock; a real
# deletion or rename runs with that lock held (probe, git 2.56, 2026-11-30).
# stdin is drained whole first (`lines=$(cat)`), then read line by line: the
# hook never exits before git's writer has finished, so there is no EPIPE on
# any git version. Each line is judged alone. Only the `prepared` call can veto.
_gitflow_emit_reference_transaction() {
cat <<HOOK
#!/bin/sh
# gitflow reference-transaction — generated by gitflow_init. Do not hand-edit.
# Refuses deleting (or renaming) a protected base, whatever the command:
# $GITFLOW_MAIN / $GITFLOW_DEVELOP, or in a vendor fork $GITFLOW_VENDOR_LATEST and $GITFLOW_VENDOR_UPSTREAM.
# Mirrors gitflow_protected_base (lib/gitflow.sh). A loose ref pruned by
# pack-refs after packing (same value in packed-refs, no lock held) passes.
[ "\$1" = prepared ] || exit 0
lines=\$(cat)
gd='' ml=- mr=-
printf '%s\\n' "\$lines" | {
while read -r old new ref; do
  case "\$new" in *[!0]*) continue ;; esac     # new value not all-zeros → an update, not a deletion
  case "\$ref" in
    refs/heads/$GITFLOW_MAIN|refs/heads/$GITFLOW_DEVELOP) ;;
    refs/heads/$GITFLOW_VENDOR_LATEST|refs/heads/$GITFLOW_VENDOR_UPSTREAM) ;;
    *) continue ;;
  esac
  # Per-repo opt-out (a foreign clone): git config gitflow.protect false
  [ "\$(git config --bool --default true gitflow.protect)" = false ] && exit 0
  [ -n "\$gd" ] || gd=\$(git rev-parse --git-common-dir 2>/dev/null)
  case "\$old" in
    *[!0]*) if [ -n "\$gd" ] && [ ! -e "\$gd/packed-refs.lock" ] \\
               && grep -qxF "\$old \$ref" "\$gd/packed-refs" 2>/dev/null; then
              continue                         # pack-refs pruning the loose copy
            fi ;;
  esac
  if [ "\$ml" = - ]; then
    # exact marker ref, not a ref below it ($GITFLOW_VENDOR_LATEST/x): filter the listing whole-line
    if ml=\$(git for-each-ref --format='%(refname)' "refs/heads/$GITFLOW_VENDOR_LATEST" 2>/dev/null); then
      if printf '%s\\n' "\$ml" | grep -qx "refs/heads/$GITFLOW_VENDOR_LATEST"; then ml=x; else ml=; fi
    else ml=error; fi
    if mr=\$(git for-each-ref --format='%(refname)' "refs/remotes/*/$GITFLOW_VENDOR_LATEST" 2>/dev/null); then
      if printf '%s\\n' "\$mr" | LC_ALL=C grep -qE "^refs/remotes/.+/$GITFLOW_VENDOR_LATEST\$"; then mr=x; else mr=; fi
    else mr=error; fi
  fi
  case "\$ref" in
    refs/heads/$GITFLOW_MAIN|refs/heads/$GITFLOW_DEVELOP)
      [ "\$ml" = x ] && continue ;;            # vendor fork: upstream's or the fork's old names
    *)
      [ -z "\$ml\$mr" ] && continue ;;          # standard repo: not a base
  esac
  echo "gitflow reference-transaction: BLOCKED — deleting '\$ref', a protected base." >&2
  echo "  Bases are never deleted or renamed. A merged working branch: gitflow.sh delete <branch> (vendor fork: lib/gitflow-vendor.md)" >&2
  exit 1
done
exit 0
} || exit 1
exit 0
HOOK
}

# Emit the commit-msg hook (vendor fork, lib/gitflow-vendor.md): on
# <vendor>/(feature|bugfix|backport)/<name>, set the two trailers that mark
# every patch commit: "<Trailer>: <type>/<name>" (the fork's build refuses a
# patch without it) and "Gbp-Pq: Topic <type>/<name>" (gbp pq export groups
# the patches by topic). Only the LAST paragraph (comment lines ignored) is
# rewritten, never line 1: a subject or a body line that starts with
# `Alphalink:` survives. In it every `Alphalink:` and `Gbp-Pq: Topic` line is
# replaced, keys compared case-insensitively (gbp does); `Gbp-Pq: Name` is
# kept (gbp pq import writes it, export reuses it).
# Both trailers are added in one interpret-trailers call. Runs after the editor, so a
# message left empty stays empty and git still aborts. Never fails a commit;
# does nothing in a standard repo, on a merge, or on a detached HEAD (rebase
# picks). `git am`, `git cherry-pick` and `git revert` run no commit-msg.
_gitflow_emit_commit_msg() {
cat <<HOOK
#!/bin/sh
# gitflow commit-msg — generated by gitflow_init. Do not hand-edit.
# Vendor fork: on $GITFLOW_VENDOR/(feature|bugfix|backport)/<name>, set the trailers
# "$GITFLOW_VENDOR_TRAILER: <type>/<name>" and "Gbp-Pq: Topic <type>/<name>". Never fails a commit.
br=\$(git symbolic-ref --short -q HEAD 2>/dev/null) || exit 0
case "\$br" in
  $GITFLOW_VENDOR/feature/*|$GITFLOW_VENDOR/bugfix/*|$GITFLOW_VENDOR/backport/*) ;;
  *) exit 0 ;;
esac
v=\${br#$GITFLOW_VENDOR/}
LC_ALL=C; export LC_ALL
case "\${v#*/}" in ''|*[!A-Za-z0-9._-]*) exit 0 ;; esac
gd=\$(git rev-parse --git-dir 2>/dev/null) || exit 0
[ -f "\$gd/MERGE_HEAD" ] && exit 0
# exact marker ref (not a ref below it), local or remote-tracking
m=\$(git for-each-ref --format='%(refname)' "refs/heads/$GITFLOW_VENDOR_LATEST" "refs/remotes/*/$GITFLOW_VENDOR_LATEST" 2>/dev/null) || exit 0
printf '%s\\n' "\$m" | grep -qE "^refs/(heads|remotes/.+)/$GITFLOW_VENDOR_LATEST\$" || exit 0
git stripspace --strip-comments < "\$1" 2>/dev/null | grep -q . || exit 0
tmp=\$(mktemp "\$gd/gitflow-msg.XXXXXX") || exit 0
# last paragraph = lines after the last blank line that precedes content; comment lines are ignored
if awk -v tk='$GITFLOW_VENDOR_TRAILER' '
  { l[NR] = \$0 }
  END {
    ps = 1; pb = 0
    for (i = 1; i <= NR; i++) {
      if (l[i] ~ /^#/) continue
      if (l[i] ~ /^[[:space:]]*\$/) pb = 1
      else { if (pb) ps = i; pb = 0 }
    }
    for (i = 1; i <= NR; i++) {
      t = tolower(l[i])
      if (i > 1 && i >= ps && l[i] !~ /^#/ && (t ~ ("^" tolower(tk) ":[[:space:]]") || t ~ /^gbp-pq:[[:space:]]*topic[[:space:]]/)) continue
      print l[i]
    }
  }' "\$1" > "\$tmp" 2>/dev/null; then
  mv "\$tmp" "\$1" || { rm -f "\$tmp"; exit 0; }
else
  rm -f "\$tmp"; exit 0
fi
git interpret-trailers --in-place --trailer "$GITFLOW_VENDOR_TRAILER: \$v" --trailer "Gbp-Pq: Topic \$v" "\$1" 2>/dev/null || true
exit 0
HOOK
}

_gitflow_emit_hook() {             # <name> — one of GITFLOW_HOOKS
  case "$1" in
    pre-commit) _gitflow_emit_pre_commit ;;
    post-commit|post-merge) _gitflow_emit_push_hook "$1" ;;
    reference-transaction) _gitflow_emit_reference_transaction ;;
    commit-msg) _gitflow_emit_commit_msg ;;
    *) return 2 ;;
  esac
}

# A file the lib generated: a plain file, the marker in its first two lines.
_gitflow_ours() {
  [ -f "$1" ] && [ ! -L "$1" ] \
    && grep -q 'generated by gitflow_init' <<<"$(head -n 2 "$1" 2>/dev/null)"
}

# <top>: the repository holds a portable copy of ours.
_gitflow_copy_ours() {
  [ ! -L "$1/.githooks" ] && _gitflow_ours "$1/.githooks/pre-commit"
}

# <dir> <name>: in a repository's copy (a folder named .githooks), an entry the
# lib did not write: another file, a link, a folder.
_gitflow_left_alone() {
  case "$1" in .githooks|*/.githooks) ;; *) return 1 ;; esac
  { [ -e "$1/$2" ] || [ -L "$1/$2" ]; } && ! _gitflow_ours "$1/$2"
}

# write the hook files into $1 (default .githooks) — does NOT activate (only
# gitflow_global_hooks points git at a folder). Prints the number of entries
# left alone, nothing when none; the status is for errors only.
_gitflow_write_hook() {
  local hd="${1:-.githooks}" name left=0
  mkdir -p "$hd" || return 1
  for name in "${GITFLOW_HOOKS[@]}"; do
    if _gitflow_left_alone "$hd" "$name"; then left=$((left+1)); continue; fi
    _gitflow_emit_hook "$name" > "$hd/$name" || return 1
    chmod +x "$hd/$name" || return 1
  done
  [ "$left" -eq 0 ] || echo "$left"
}

# <top>: the value git uses is someone else's and names the portable copy, in
# whatever form and from whatever source. Nothing is written there then.
_gitflow_copy_named() {
  local value hd="$1/.githooks"
  value=$(git -C "$1" config --type=path --get core.hooksPath \
    2>/dev/null) || return 1
  value=${value#./}
  value=${value%/}
  case "$value" in /*) ;; *) value="$1/$value" ;; esac
  [ "$value" = "$hd" ] || [ "$value" -ef "$hd" ] || return 1
  [ "$(_gitflow_hooks_case "$1")" = custom ]
}

# <top>: write the repository's portable copy and say what was left.
_gitflow_write_copy() {
  local hd="$1/.githooks" left
  ! _gitflow_copy_named "$1" || return 0
  if [ -L "$hd" ]; then
    echo "git hooks: .githooks is a link, not used"
    return 0
  fi
  left=$(_gitflow_write_hook "$hd") || return 1
  [ -z "$left" ] \
    || echo "git hooks: $left file(s) of .githooks/ are not ours, left as they are"
}

# ── where a repository's hooks run ───────────────────────────────────────────
# The machine-wide folder runs (git's global core.hooksPath, `make link`). The
# lib never sets a local value: a repository's folder is never activated. It
# removes the value it once set, where the machine-wide hooks can take over.
GITFLOW_NO_MACHINE_HOOKS="git hooks: machine-wide hooks missing or old → make link"
GITFLOW_OWN_HOOKS="git hooks: this repository uses its own (core.hooksPath), gitflow hooks do not run here"
GITFLOW_INSTALL="make link in the configuration repository"

_gitflow_machine_dir() {
  git config --global --type=path core.hooksPath 2>/dev/null
}

# <dir>: what a hooks folder lacks, as "missing: <hooks>" and "old: <hooks>".
# Empty when it is whole.
_gitflow_hooks_gaps() {
  local name gone="" old="" out=""
  for name in "${GITFLOW_HOOKS[@]}"; do
    if [ ! -f "$1/$name" ] || [ ! -x "$1/$name" ]; then
      gone="$gone $name"
    elif ! diff -q <(_gitflow_emit_hook "$name") "$1/$name" >/dev/null 2>&1; then
      old="$old $name"
    fi
  done
  [ -z "$gone" ] || out="missing:$gone"
  [ -z "$old" ] || out="${out:+$out; }old:$old"
  [ -z "$out" ] || echo "$out"
}

_gitflow_machine_ok() {
  local dir
  dir=$(_gitflow_machine_dir) || return 1
  case "$dir" in /*) ;; *) return 1 ;; esac
  [ -z "$(_gitflow_hooks_gaps "$dir")" ]
}

# <top> → every registered worktree that is not bare; rc 1 when git cannot say.
_gitflow_worktrees() {
  local listing
  listing=$(git -C "$1" worktree list --porcelain 2>/dev/null) || return 1
  [ -n "$listing" ] || return 1
  printf '%s\n\n' "$listing" | sed -n -e '/^worktree /{s///;h;}' \
    -e '/^bare$/{s/.*//;h;}' -e '/^$/{x;/./p;s/.*//;x;}'
}

# <top> <value>: the folder a local value names, when it has a form the lib
# sets: .githooks, a worktree's, or one that no longer exists. None of the two
# last when git cannot list the worktrees.
_gitflow_value_folder() {
  local wt list
  case "$2" in
    .githooks) echo "$1/.githooks"; return 0 ;;
    /*/.githooks) ;;
    *) return 1 ;;
  esac
  list=$(_gitflow_worktrees "$1") || return 1
  while IFS= read -r wt; do
    [ "$2" != "$wt/.githooks" ] || { echo "$2"; return 0; }
  done <<<"$list"
  [ ! -e "$2" ] && [ ! -L "$2" ] && echo "$2"
}

# <top>: the pre-commit tracked by HEAD, develop or main carries our marker.
_gitflow_tracked_ours() {
  local ref at=.githooks/pre-commit
  for ref in HEAD refs/heads/develop refs/heads/main; do
    case "$(git -C "$1" ls-tree "$ref" -- "$at" 2>/dev/null)" in
      100*) ;;
      *) continue ;;
    esac
    grep -q 'generated by gitflow_init' \
      <<<"$(git -C "$1" cat-file -p "$ref:$at" 2>/dev/null | head -n 2)" \
      && return 0
  done
  return 1
}

# <top> <folder>: proof that the folder a setting names came from the lib.
_gitflow_proven() {
  [ ! -L "$2" ] || return 1
  if [ -e "$2/pre-commit" ] || [ -L "$2/pre-commit" ]; then
    _gitflow_ours "$2/pre-commit"
  else
    _gitflow_tracked_ours "$1"
  fi
}

# <top>: the relative value serves every worktree, so one pre-commit that is
# not ours in any of them and it is not proven.
_gitflow_worktrees_ours() {
  local wt hook list
  list=$(_gitflow_worktrees "$1") || return 1
  while IFS= read -r wt; do
    hook="$wt/.githooks/pre-commit"
    [ -e "$hook" ] || [ -L "$hook" ] || continue
    _gitflow_copy_ours "$wt" || return 1
  done <<<"$list"
}

# ── the setting git really uses ──────────────────────────────────────────────
# <config options>...: every core.hooksPath they reach, three lines each
# (scope, origin, value), in git's order: the last one wins. rc 1 none, another
# status: this git cannot say.
_gitflow_settings() {
  git "$@" -z --show-scope --show-origin --type=path \
    --get-all core.hooksPath 2>/dev/null | tr '\0' '\n'
  return "${PIPESTATUS[0]}"
}

# <top> <origin>: that origin is the repository's own config file.
_gitflow_own_file() {
  local file=${2#file:} common
  [ "$file" != "$2" ] || return 1
  case "$file" in /*) ;; *) file="$1/$file" ;; esac
  common=$(git -C "$1" rev-parse --git-common-dir) || return 1
  case "$common" in /*) ;; *) common="$1/$common" ;; esac
  [ "$file" -ef "$common/config" ]
}

# <top> <scope> <origin> <global origin>: local (the repository's own file),
# global (the global file's own value), else the name of the other source.
_gitflow_source() {
  if _gitflow_own_file "$1" "$3"; then echo local; return 0; fi
  case "$2" in
    global) if [ "$3" = "$4" ]; then echo global; else echo included file; fi ;;
    local) echo included file ;;
    *) echo "$2" ;;
  esac
}

# <top> [without-local] → "<source><TAB><value>" of the setting git uses there,
# or would use without the repository's own file. "none" when unset, "unknown"
# when git cannot say.
_gitflow_effective() {
  local out rc=0 scope origin value global found="none" used=""
  out=$(_gitflow_settings -C "$1" config) || rc=$?
  if [ "$rc" -gt 1 ]; then printf 'unknown\t\n'; return 0; fi
  global=$(_gitflow_settings config --global | sed -n 2p)
  while [ "$rc" -eq 0 ] && IFS= read -r scope; do
    IFS= read -r origin; IFS= read -r value
    [ -z "${2:-}" ] || ! _gitflow_own_file "$1" "$origin" || continue
    found=$(_gitflow_source "$1" "$scope" "$origin" "$global"); used=$value
  done <<<"$out"
  printf '%s\t%s\n' "$found" "$used"
}

# <top>: the source of the setting git uses. Where git cannot say, the
# repository's own value or else the global one, as before.
_gitflow_used_source() {
  local source
  IFS=$'\t' read -r source _ <<<"$(_gitflow_effective "$1")"
  if [ "$source" = unknown ]; then
    source=global
    ! git -C "$1" config --local --get core.hooksPath >/dev/null 2>&1 \
      || source=local
  fi
  echo "$source"
}

# <worktree> <machine-wide folder>: without the repository's own setting, git
# takes the hooks from that folder there.
_gitflow_takes_over() {
  local source value
  IFS=$'\t' read -r source value <<<"$(_gitflow_effective "$1" without-local)"
  [ "$source" != none ] && [ "$source" != unknown ] && [ "$value" -ef "$2" ]
}

# <top>: removing the repository's own setting takes no protection away, in any
# worktree: the machine-wide hooks are whole and git would use them.
_gitflow_releasable() {
  local wt dir list
  _gitflow_machine_ok || return 1
  dir=$(_gitflow_machine_dir)
  list=$(_gitflow_worktrees "$1") || return 1
  while IFS= read -r wt; do
    [ ! -d "$wt" ] || _gitflow_takes_over "$wt" "$dir" || return 1
  done <<<"$list"
}

# <top>: machine | ours | custom | none. Every command reads this one answer.
_gitflow_hooks_case() {
  case "$(_gitflow_used_source "$1")" in
    none|global)
      if _gitflow_machine_ok; then echo machine; else echo none; fi ;;
    local) _gitflow_local_case "$1" ;;
    *) echo custom ;;
  esac
}

# <top>: ours | custom, for the value of the repository's own file.
_gitflow_local_case() {
  local value folder
  value=$(git -C "$1" config --local --get core.hooksPath 2>/dev/null)
  if folder=$(_gitflow_value_folder "$1" "$value") \
    && [ "$(git -C "$1" config --local --get-all core.hooksPath | wc -l)" -eq 1 ] \
    && _gitflow_proven "$1" "$folder" \
    && { [ "$value" != .githooks ] || _gitflow_worktrees_ours "$1"; }; then
    echo ours
  else
    echo custom
  fi
}

# <dir>: the entries the lib did not write: anything under one of the five
# names, any other file git would run.
_gitflow_foreign_count() {
  local entry n=0
  for entry in "$1"/* "$1"/.[!.]*; do
    case " ${GITFLOW_HOOKS[*]} " in
      *" ${entry##*/} "*) [ -e "$entry" ] || [ -L "$entry" ] || continue ;;
      *) [ -f "$entry" ] && [ -x "$entry" ] || continue ;;
    esac
    _gitflow_ours "$entry" || n=$((n+1))
  done
  echo "$n"
}

# <top>: remove the value the lib set, and say what stops running with it.
_gitflow_release_value() {
  local value folder others=0
  local said="git hooks: now run from the machine-wide folder"
  value=$(git -C "$1" config --local --get core.hooksPath) || return 1
  folder=$(_gitflow_value_folder "$1" "$value") || return 1
  [ ! -d "$folder" ] || others=$(_gitflow_foreign_count "$folder")
  if ! git -C "$1" config --local --unset core.hooksPath 2>/dev/null; then
    echo "git hooks: the local setting could not be removed"
    return 1
  fi
  [ "$others" -eq 0 ] \
    || said="$said, $others other file(s) of .githooks/ no longer run"
  echo "$said"
}

_gitflow_runs() {                  # <dir> <hook>: git would run ours there
  [ -x "$1/$2" ] && _gitflow_ours "$1/$2"
}

_gitflow_runs_gitflow() {          # <dir>: git would run a gitflow hook there
  local name
  for name in "${GITFLOW_HOOKS[@]}"; do
    ! _gitflow_runs "$1" "$name" || return 0
  done
  return 1
}

# <dir git takes the hooks from>: the protections it does not give, in words,
# nothing when all are there.
_gitflow_unavailable() {
  local out=""
  _gitflow_runs "$1" pre-commit \
    || out="commit on main or develop, content check before a commit"
  { _gitflow_runs "$1" post-commit && _gitflow_runs "$1" post-merge; } \
    || out="${out:+$out, }automatic push"
  _gitflow_runs "$1" reference-transaction \
    || out="${out:+$out, }veto on the deletion of main and develop"
  [ -z "$out" ] || echo "$out"
}

# <top>: an unproven value of the lib's form under which no gitflow hook runs.
_gitflow_note_idle_value() {
  local value folder
  value=$(git -C "$1" config --local --get core.hooksPath) || return 0
  folder=$(_gitflow_value_folder "$1" "$value") || return 0
  _gitflow_runs_gitflow "$folder" || echo "$GITFLOW_OWN_HOOKS"
}

# <top>: why the value the lib set stays.
_gitflow_say_held() {
  if _gitflow_machine_ok; then
    echo "git hooks: setting kept, the machine-wide folder is not proven to" \
      "take over without it"
  else
    echo "$GITFLOW_NO_MACHINE_HOOKS"
  fi
}

# <top> <source>: a setting from neither the repository's file nor the global
# one's own value: named, with what it leaves out.
_gitflow_say_source() {
  local off
  echo "git hooks: core.hooksPath comes from another source ($2), left alone"
  off=$(_gitflow_unavailable "$(_gitflow_hooks_dir "$1")")
  [ -z "$off" ] || echo "git hooks: protections that do not run here: $off"
}

# <top>: someone else's setting, where there is something to say about it.
_gitflow_note_custom() {
  local source
  source=$(_gitflow_used_source "$1")
  case "$source" in
    none|global|local) _gitflow_note_idle_value "$1" ;;
    *) _gitflow_say_source "$1" "$source" ;;
  esac
}

# <top>: what a session start does with the setting. It never sets a value.
_gitflow_session_value() {
  case "$(_gitflow_hooks_case "$1")" in
    ours) if _gitflow_releasable "$1"; then _gitflow_release_value "$1"
          else _gitflow_say_held; fi ;;
    none) echo "$GITFLOW_NO_MACHINE_HOOKS" ;;
    custom) _gitflow_note_custom "$1" ;;
  esac
}

# Before any git command that could run a hook: release the value the lib set,
# where that is safe. rc 1 (said) when the removal fails: the caller stops.
_gitflow_release_first() {
  local top
  top=$(git rev-parse --show-toplevel 2>/dev/null) && [ -n "$top" ] || return 0
  [ "$(_gitflow_hooks_case "$top")" = ours ] && _gitflow_releasable "$top" \
    || return 0
  _gitflow_release_value "$top" >&2
}

# <folder>: the value an earlier lib set stays: it is all the protection there.
_gitflow_say_kept() {
  local out="git hooks: setting kept" theirs
  ! _gitflow_has_hooks "$1" || out="$out, git still runs the folder it names"
  theirs=$(_gitflow_foreign_count "$1")
  [ "$theirs" -eq 0 ] || out="$out, $theirs file(s) there are not ours"
  echo "$out"
}

# <top> <case>: the machine-wide hooks are missing or old: what that leaves out
# here and how they are installed.
_gitflow_say_incomplete() {
  local dir off
  dir=$(_gitflow_hooks_dir "$1")
  [ "$2" != ours ] || _gitflow_say_kept "$dir"
  off=$(_gitflow_unavailable "$dir")
  [ -z "$off" ] \
    || echo "git hooks: protections that do not run here until make link is" \
      "run in the configuration repository: $off"
  echo "$GITFLOW_NO_MACHINE_HOOKS"
}

# <top>: what init and install-hook say of a setting that is not theirs.
_gitflow_say_custom() {
  local source
  source=$(_gitflow_used_source "$1")
  case "$source" in
    none|global|local) echo "$GITFLOW_OWN_HOOKS" ;;
    *) _gitflow_say_source "$1" "$source" ;;
  esac
}

# Run LAST in init and install-hook. Never sets a value: releases the one the
# lib set, where that is safe. rc 0 done, 1 another setting is in use or the
# removal failed, 3 the lib's value or missing machine-wide hooks stay (said).
gitflow_activate_hook() {
  local top kind
  top=$(git rev-parse --show-toplevel) || return 1
  kind=$(_gitflow_hooks_case "$top")
  case "$kind" in
    machine) return 0 ;;
    custom) _gitflow_say_custom "$top"; return 1 ;;
    ours) if _gitflow_releasable "$top"; then
            _gitflow_release_value "$top"; return
          fi
          ! _gitflow_machine_ok || { _gitflow_say_held; return 3; } ;;
  esac
  _gitflow_say_incomplete "$top" "$kind"
  return 3
}

# CLI 'install-hook': write the repository's copy, then the same as init's last
# step. rc 1 whenever gitflow's machine-wide hooks are not what runs.
gitflow_install_hook() {
  local root
  root=$(git rev-parse --show-toplevel 2>/dev/null) || {
    echo "gitflow: install-hook wants a git repository, nothing written" >&2
    return 1
  }
  _gitflow_write_copy "$root" || return 1
  gitflow_activate_hook || return 1
}

# gitflow_reconcile_hooks → refresh a repo's .githooks/ when it lags the lib
# (LRN-114: a generator edit never reaches installed hooks by itself; the
# session-start hook calls this once per session), remove the setting the lib
# made, then say when the content check the repository asks for will not run.
# Silent when all is current. Never fails the caller.
gitflow_reconcile_hooks() {
  local root
  root=$(git rev-parse --show-toplevel 2>/dev/null) || return 0
  _gitflow_refresh_hooks "$root"
  _gitflow_session_value "$root"
  _gitflow_note_unchecked "$root"
}

# A line when .commit-check.json is tracked and the pre-commit hook git will
# run does not call the content check. A foreign clone (gitflow.protect false) gets none. The
# command names the installed lib, never a script of the repository looked at.
# $1 = root of the repository.
_gitflow_note_unchecked() {
  git -C "$1" ls-files --error-unmatch .commit-check.json >/dev/null 2>&1 \
    || return 0
  [ "$(git -C "$1" config --bool gitflow.protect 2>/dev/null)" != false ] \
    || return 0
  (
    cd "$1" || exit 0
    hook=$(git rev-parse --git-path hooks/pre-commit) || exit 0
    [ -x "$hook" ] && grep -qF commit-check.sh "$hook" && exit 0
    fix="bash ~/.claude/lib/gitflow.sh install-hook"
    _gitflow_machine_ok || fix=$GITFLOW_INSTALL
    echo "commit check: not active in this clone → $fix"
  )
}

# <top>: the hooks of our copy that lag the lib, each after a space. Only a
# repository whose pre-commit carries the marker has a copy.
_gitflow_copy_lag() {
  local hd="$1/.githooks" name
  _gitflow_copy_ours "$1" || return 0
  for name in "${GITFLOW_HOOKS[@]}"; do
    _gitflow_left_alone "$hd" "$name" && continue
    diff -q <(_gitflow_emit_hook "$name") "$hd/$name" >/dev/null 2>&1 \
      || printf ' %s' "$name"
  done
}

# <top>: what a session start refreshes: the lag of the copy, unless someone
# else's local value names it.
_gitflow_copy_stale() {
  ! _gitflow_copy_named "$1" || return 0
  _gitflow_copy_lag "$1"
}

# <top>: refresh the portable copy, never the setting. Prints "gitflow hooks
# refreshed: <names>" when it wrote something.
_gitflow_refresh_hooks() {
  local stale
  stale=$(_gitflow_copy_stale "$1")
  [ -n "$stale" ] || return 0
  _gitflow_write_copy "$1" || return 0
  echo "gitflow hooks refreshed:$stale"
}

# ── hooks-status: which hooks run, read only ─────────────────────────────────
# <top>: the folder git takes the hooks from.
_gitflow_hooks_dir() {
  local dir
  dir=$(git -C "$1" config --type=path --get core.hooksPath 2>/dev/null) \
    || dir="$(git -C "$1" rev-parse --git-common-dir)/hooks"
  case "$dir" in /*) echo "$dir" ;; *) echo "$1/$dir" ;; esac
}

_gitflow_has_hooks() {             # <dir>: git would run something there
  local entry
  for entry in "$1"/*; do
    case "$entry" in *.sample) continue ;; esac
    [ ! -f "$entry" ] || [ ! -x "$entry" ] || return 0
  done
  return 1
}

# <case> <folder git takes the hooks from> <source of the setting>
_gitflow_status_runs() {
  local wide source=$3
  wide=$(_gitflow_machine_dir)
  case "$wide" in /*) ;; *) wide="" ;; esac
  if ! _gitflow_has_hooks "$2"; then echo nothing
  elif [ "$1" = ours ]; then echo "the project's .githooks, set by gitflow"
  elif [ "$1" != custom ] && [ "$2" -ef "$wide" ] \
    && _gitflow_runs_gitflow "$2"; then echo machine-wide
  else
    case "$source" in
      none|global|local) echo "its own folder" ;;
      *) echo "another source's folder ($source)" ;;
    esac
  fi
}

_gitflow_status_copy() {           # <top>: the portable copy
  local hd="$1/.githooks" others out=""
  if [ -L "$hd" ] || [ ! -d "$hd" ]; then echo none; return 0; fi
  others=$(_gitflow_foreign_count "$hd")
  if _gitflow_copy_ours "$1"; then
    out="up to date"
    [ -z "$(_gitflow_copy_lag "$1")" ] || out=behind
  fi
  [ "$others" -eq 0 ] || out="${out:+$out, }$others file(s) not ours"
  echo "${out:-none}"
}

# <top> <case>: what is left to do, from what a session start decides on.
_gitflow_status_next() {
  local out="" step=""
  [ -z "$(_gitflow_copy_stale "$1")" ] || out="copy to refresh, then commit"
  case "$2" in
    ours)
      if ! _gitflow_machine_ok; then step="setting kept, run $GITFLOW_INSTALL"
      elif _gitflow_releasable "$1"; then
        step="session start removes the local setting"
      else step="setting kept, the machine-wide folder would not take over"
      fi ;;
    none) step="run $GITFLOW_INSTALL" ;;
    custom) step="your own setting, left alone" ;;
  esac
  [ -z "$step" ] || out="${out:+$out; }$step"
  echo "${out:-nothing}"
}

# <path> → its report. rc 0 nothing to do, 1 otherwise, 2 no repository.
_gitflow_status_one() {
  local top kind dir
  if ! top=$(git -C "$1" rev-parse --show-toplevel 2>/dev/null); then
    printf '%s\n  not a git repository\n' "$1"
    return 2
  fi
  kind=$(_gitflow_hooks_case "$top")
  dir=$(_gitflow_hooks_dir "$top")
  _gitflow_status_print "$top" \
    "$(_gitflow_status_runs "$kind" "$dir" "$(_gitflow_used_source "$top")")" \
    "$dir" "$(_gitflow_status_next "$top" "$kind")"
}

# <top> <runs> <folder> <next>: the report; rc 0 when nothing is to do.
_gitflow_status_print() {
  local gaps off
  gaps=$(_gitflow_hooks_gaps "$3")
  off=$(_gitflow_unavailable "$3")
  printf '%s\n  runs     : %s\n  complete : %s\n' "$1" "$2" "${gaps:-yes}"
  [ -z "$off" ] || printf '  inactive : %s\n' "$off"
  printf '  copy     : %s\n  next     : %s\n' \
    "$(_gitflow_status_copy "$1")" "$4"
  [ "$4" = nothing ]
}

# gitflow_hooks_status [<repository>...] → which hooks run, where they come
# from, what a session start would do. Writes nothing, not even an index
# refresh, runs no hook, names no file of the project.
gitflow_hooks_status() {
  local path rc=0 one
  local -x GIT_OPTIONAL_LOCKS=0
  [ $# -gt 0 ] || set -- .
  for path in "$@"; do
    one=0
    _gitflow_status_one "$path" || one=$?
    [ "$one" -le "$rc" ] || rc=$one
  done
  return "$rc"
}

# gitflow_global_hooks <dir> [config-value] → write the hooks (GITFLOW_HOOKS) into <dir>
# and point git's GLOBAL core.hooksPath at it (value defaults to <dir>; link.sh
# passes '~/.claude/githooks' so the setting is machine-agnostic). Every repo
# on the machine is then protected and auto-pushed, whether or not it ever ran
# gitflow init; a repo's own local core.hooksPath still wins, by git's rules,
# and the lib leaves such a value alone unless it set it itself.
gitflow_global_hooks() {
  local dir="${1:-}" value="${2:-${1:-}}"
  [ -n "$dir" ] || { echo "gitflow_global_hooks: missing <dir>" >&2; return 2; }
  _gitflow_write_hook "$dir" || return 1
  [ "$(git config --global core.hooksPath 2>/dev/null)" = "$value" ] && return 0
  git config --global core.hooksPath "$value"
}

# ── CLI dispatch (only when executed, not sourced) ───────────────────────────
if [ "${BASH_SOURCE[0]}" = "${0}" ]; then
  set -uo pipefail
  cmd="${1:-}"; shift 2>/dev/null || true
  case "$cmd" in
    type)           gitflow_branch_type "$@" ;;
    model)          gitflow_model ;;
    protected-base) gitflow_protected_base "$@" ;;
    base-for)       gitflow_base_for "$@" ;;
    release-open)   gitflow_release_open ;;
    start)          gitflow_start "$@" ;;
    finish)         gitflow_finish "$@" ;;
    deliver)        gitflow_deliver "$@" ;;
    delete)         gitflow_delete "$@" ;;
    assemble)       gitflow_assemble "$@" ;;
    worktree-remove) gitflow_worktree_remove "$@" ;;
    merged)         [ -n "${1:-}" ] || { echo "usage: gitflow.sh merged <branch>" >&2; exit 2; }
                    gitflow_merged_into_base "$1" ;;
    push-mode)      gitflow_push_mode ;;
    hooks)          printf '%s\n' "${GITFLOW_HOOKS[@]}" ;;
    init)           gitflow_init "$@" ;;
    reconcile)      gitflow_reconcile_gitignore "$@" ;;
    purge-transient) _gitflow_purge_transient ;;
    install-hook)   gitflow_install_hook "$@" ;;
    reconcile-hooks) gitflow_reconcile_hooks ;;
    hooks-status)   gitflow_hooks_status "$@" ;;
    global-hooks)   gitflow_global_hooks "$@" ;;
    emit-hook)      _gitflow_emit_hook "${1:-pre-commit}" \
                      || { echo "gitflow.sh emit-hook {$(IFS='|'; echo "${GITFLOW_HOOKS[*]}")}" >&2; exit 2; } ;;
    *) echo "usage: gitflow.sh {type|model|protected-base|base-for|release-open|start <type> <name> [--at <commit>]|finish|deliver <version>|delete <br>|worktree-remove <path>|assemble <br>...|merged <br>|push-mode|init [--vendor]|reconcile|purge-transient|install-hook|reconcile-hooks|hooks-status [<repository>...]|global-hooks <dir> [value]|hooks|emit-hook <name>}" >&2; exit 2 ;;
  esac
fi
