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
# project keeps upstream's tree and branch names and puts everything Alphalink
# under one ref namespace. Detected by the ref <vendor>/develop, never by a
# config key (BDR-111, BDR-112). The trailer key marks every patch commit.
GITFLOW_VENDOR="alphalink"
GITFLOW_VENDOR_TRAILER="Alphalink"
# template resolved relative to the lib; overridable for tests.
GITFLOW_GITIGNORE_TEMPLATE="${GITFLOW_GITIGNORE_TEMPLATE:-$_GITFLOW_LIB_DIR/../templates/gitignore/standard.gitignore}"
# Transient planning artifacts (superpowers spec/plan). A feature/bugfix run
# COMMITS them (SDD worktree + reviewers read them from disk); finish PURGES
# them before the merge reaches develop's tip (BDR-065). Fixed path list;
# read GITFLOW_PURGE_TRANSIENT=0 at finish time to opt out (read in the helper,
# never cached here, so an inline `VAR=0 gitflow_finish` override works).
GITFLOW_TRANSIENT_PATHS=("docs/superpowers/specs" "docs/superpowers/plans")
# Hook set. Every writer, emitter, reconciler and drift check reads this list
# (doctor.sh and the tests through `gitflow.sh hooks`), so a hook added here
# reaches every repo with no second edit.
GITFLOW_HOOKS=(pre-commit post-commit post-merge reference-transaction commit-msg)

# ── predicates / pure helpers ────────────────────────────────────────────────

# gitflow_model → stdout vendor | standard, rc 0. vendor iff the ref
# <vendor>/develop exists as a local branch or a remote-tracking copy (a fresh
# clone of a fork has only the latter, LRN-302). The one reader skills call
# (`gitflow.sh model`). Outside a repo → standard (callers then fail on bases).
gitflow_model() {
  if [ -n "$(git for-each-ref --count=1 --format=x "refs/heads/$GITFLOW_VENDOR/develop" "refs/remotes/*/$GITFLOW_VENDOR/develop" 2>/dev/null)" ]; then
    echo vendor
  else
    echo standard
  fi
}

# _gitflow_vendor_local → rc 0 iff <vendor>/develop exists as a LOCAL branch.
# Only then are upstream's main/develop released from protection: a marker seen
# only on a remote (a fork added as a second remote, a fresh clone) keeps both
# base sets protected (fail closed). Mirrored by the hooks.
_gitflow_vendor_local() {
  git rev-parse --verify -q "refs/heads/$GITFLOW_VENDOR/develop" >/dev/null 2>&1
}

# _gitflow_vendor_prod → stdout <vendor>/master or <vendor>/main: the prod base
# is named like upstream's default branch. Found as a local branch or a
# remote-tracking copy. rc 3 when neither or both exist (named on stderr).
_gitflow_vendor_prod() {
  local n found=""
  for n in master main; do
    if git rev-parse --verify -q "refs/heads/$GITFLOW_VENDOR/$n" >/dev/null \
       || [ -n "$(git for-each-ref --count=1 --format=x "refs/remotes/*/$GITFLOW_VENDOR/$n" 2>/dev/null)" ]; then
      [ -z "$found" ] || { echo "gitflow: both $GITFLOW_VENDOR/master and $GITFLOW_VENDOR/main exist — keep the one named like upstream's default branch" >&2; return 3; }
      found="$GITFLOW_VENDOR/$n"
    fi
  done
  [ -n "$found" ] || { echo "gitflow: vendor fork without $GITFLOW_VENDOR/master or $GITFLOW_VENDOR/main" >&2; return 3; }
  echo "$found"
}

# _gitflow_main / _gitflow_develop → the prod / integration base of the repo's model.
_gitflow_main() {
  if [ "$(gitflow_model)" = vendor ]; then _gitflow_vendor_prod; else echo "$GITFLOW_MAIN"; fi
}
_gitflow_develop() {
  if [ "$(gitflow_model)" = vendor ]; then echo "$GITFLOW_VENDOR/develop"; else echo "$GITFLOW_DEVELOP"; fi
}

# echo the gitflow type of a branch: feature|bugfix|release|hotfix|chore|main|develop|other
# (vendor fork: feature|bugfix|backport|release|chore|main|develop|upstream|other)
gitflow_branch_type() {
  local br="${1:-$(git symbolic-ref --short -q HEAD 2>/dev/null)}" v="$GITFLOW_VENDOR"
  if [ "$(gitflow_model)" = vendor ]; then
    case "$br" in
      "$v/master"|"$v/main") echo main ;;
      "$v/develop")          echo develop ;;
      "$v/upstream")         echo upstream ;;
      "$v/feature/"*)        echo feature ;;
      "$v/bugfix/"*)         echo bugfix ;;
      "$v/backport/"*)       echo backport ;;
      "$v/release/"*)        echo release ;;
      "$v/chore/"*)          echo chore ;;
      *)                     echo other ;;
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
# Vendor fork: <vendor>/master|main|develop|upstream always; main/develop only
# while the vendor marker is not a local branch (remote-only → both sets).
gitflow_protected_base() {
  local br="${1:-$(git symbolic-ref --short -q HEAD 2>/dev/null)}" v="$GITFLOW_VENDOR"
  if [ "$(gitflow_model)" = vendor ]; then
    case "$br" in "$v/master"|"$v/main"|"$v/develop"|"$v/upstream") return 0 ;; esac
    _gitflow_vendor_local && return 1
  fi
  [ "$br" = "$GITFLOW_MAIN" ] || [ "$br" = "$GITFLOW_DEVELOP" ]
}

# echo the base a given type must fork from. Vendor fork: patch branches and
# the bump release fork from <vendor>/upstream (never develop), a chore from
# <vendor>/develop; no hotfix (urgent fix = bugfix branch, then deliver).
gitflow_base_for() {
  if [ "$(gitflow_model)" = vendor ]; then
    case "$1" in
      feature|bugfix|backport|release) echo "$GITFLOW_VENDOR/upstream" ;;
      chore) echo "$GITFLOW_VENDOR/develop" ;;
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

gitflow_start() {
  local type="${1:-}" name="${2:-}" base br model LC_ALL=C
  model="$(gitflow_model)"
  base="$(gitflow_base_for "$type")" || return 2
  [ -n "$name" ] || { echo "gitflow_start: missing <name>" >&2; return 2; }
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
    elif [ -n "$(git for-each-ref --count=1 --format=x "refs/remotes/*/$base" 2>/dev/null)" ]; then
      echo "gitflow_start: base '$base' missing locally — a remote-tracking copy exists: git switch $base, then re-run" >&2
    else
      echo "gitflow_start: base '$base' missing — vendor fork without its bases (lib/gitflow-vendor.md)" >&2
    fi
    return 3
  fi
  git checkout -q "$base" || return 1
  _gitflow_sync_base   # best-effort sync; warns on divergence, never blocks
  git checkout -q -b "$br" || return 1
  _gitflow_push_branch "$br"
  echo "$br"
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
  for base in "$(_gitflow_develop)" "$(_gitflow_main 2>/dev/null)"; do
    [ -n "$base" ] || continue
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
# the explicit guard below.
_gitflow_delete_remote() {
  local br="$1" out rc tip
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
    echo "gitflow: origin/$br holds commits not merged into $(_gitflow_develop) or $(_gitflow_main 2>/dev/null) — remote copy KEPT" >&2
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
  dev="$(_gitflow_develop)"; main="$(_gitflow_main 2>/dev/null)"
  if git merge-base --is-ancestor "$br" "refs/heads/$dev" 2>/dev/null; then
    git checkout -q "$dev"
  else
    git checkout -q "$main"
  fi
}

# gitflow_delete <branch> → the one sanctioned way to delete a branch, local
# copy then origin copy. finish calls it after its merges; the CLI exposes it
# for a branch merged elsewhere (a Gitea PR, a hand merge). Refuses, branch
# KEPT: rc 2 no such branch · rc 6 protected base (never deleted) · rc 5 not
# merged into a base · rc 7 vendor patch branch (permanent).
gitflow_delete() {
  local br="${1:-}"
  if [ -z "$br" ] || ! git rev-parse --verify -q "refs/heads/$br" >/dev/null; then
    echo "gitflow_delete: no local branch '${br:-<missing>}'" >&2; return 2
  fi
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
    echo "gitflow: REFUSED — '$br' is not merged into $(_gitflow_develop) or $(_gitflow_main 2>/dev/null) — branch kept" >&2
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

# Vendor-fork finish (lib/gitflow-vendor.md). A patch branch (feature, bugfix,
# backport) must descend from <vendor>/upstream; it merges --no-ff into every
# integration branch already on that base (<vendor>/develop, open
# <vendor>/release/*) and is KEPT — permanent, never purged nor deleted. During
# an upstream bump this sends a branch built on the new base into the release,
# never into a develop still on the old base. A chore merges into
# <vendor>/develop and is deleted. A release is an upstream bump: the project
# runbook integrates it. rc 0 merged · rc 2 refused · rc 4 conflict.
_gitflow_finish_vendor() {
  local br="$1" type="$2" up="$GITFLOW_VENDOR/upstream" dev="$GITFLOW_VENDOR/develop" t
  local -a targets=()
  case "$type" in
    feature|bugfix|backport)
      git merge-base --is-ancestor "refs/heads/$up" "$br" 2>/dev/null \
        || { echo "gitflow_finish: '$br' does not descend from $up — it belongs to an older upstream base (lib/gitflow-vendor.md § Upstream bump)" >&2; return 2; }
      while IFS= read -r t; do
        t="${t#refs/heads/}"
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

# _gitflow_patch_tip <type>/<name> → stdout the most advanced copy of the patch
# branch (local, or origin's) that the checked-out commit contains; rc 1 when
# no copy is contained.
_gitflow_patch_tip() {
  local tb="$1" v="$GITFLOW_VENDOR" ref best=""
  for ref in "refs/heads/$v/$tb" "refs/remotes/origin/$v/$tb"; do
    git rev-parse -q --verify "$ref" >/dev/null || continue
    git merge-base --is-ancestor "$ref" HEAD 2>/dev/null || continue
    if [ -z "$best" ] || git merge-base --is-ancestor "$best" "$ref" 2>/dev/null; then best="$ref"; fi
  done
  [ -n "$best" ] && git rev-parse "$best"
}

# _gitflow_lags_upstream <branch> → rc 0 (and says so) when the checked-out
# branch is behind its upstream after the sync: it could not fast-forward.
_gitflow_lags_upstream() {
  git rev-parse -q --verify '@{u}' >/dev/null 2>&1 || return 1
  [ "$(git rev-list --count 'HEAD..@{u}' 2>/dev/null || echo 0)" -gt 0 ] || return 1
  echo "gitflow_deliver: $1 is behind or diverged from its upstream — reconcile it with origin first (nothing merged, no tag)" >&2
}

# gitflow_deliver <version> → vendor-fork delivery (lib/gitflow-vendor.md):
# fast-forward <vendor>/develop and prod from origin, merge develop --no-ff into
# prod, tag it <vendor>/<v> (annotated, DEP-14 mangled) and tag every patch
# branch the delivered commit contains <vendor>/patches/<v>/<type>/<name>
# (lightweight, local or origin's copy). Runs only on an explicit human signal,
# like finish. Tags first, then pushes prod like finish does (auto-push mode
# only): git's --follow-tags sends the annotated delivery tag along, never the
# lightweight patch tags (BDR-113): their push command is printed.
# stdout: the delivery tag. rc 2 refused (incl. develop or prod behind or
# diverged from origin, checked after each sync) · rc 4 conflict · rc 1 git failure.
gitflow_deliver() {
  local ver="${1:-}" v="$GITFLOW_VENDOR" prod dev tagv tb tip out rc LC_ALL=C
  [ "$(gitflow_model)" = vendor ] || { echo "gitflow_deliver: not a vendor fork (no $v/develop) — a standard repo releases with /release-candidate" >&2; return 2; }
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
  prod="$(_gitflow_vendor_prod)" || return 2
  dev="$v/develop"
  git rev-parse --verify -q "refs/heads/$prod" >/dev/null && git rev-parse --verify -q "refs/heads/$dev" >/dev/null \
    || { echo "gitflow_deliver: $prod and $dev must exist as local branches" >&2; return 2; }
  git checkout -q "$dev" || return 1
  _gitflow_sync_base
  _gitflow_lags_upstream "$dev" && return 2   # never ship a develop that lags origin's
  [ -n "$(git rev-list -n1 "refs/heads/$prod..refs/heads/$dev")" ] \
    || { echo "gitflow_deliver: $dev holds nothing new for $prod" >&2; return 2; }
  git checkout -q "$prod" || return 1
  _gitflow_sync_base
  _gitflow_lags_upstream "$prod" && return 2
  git merge --no-ff -q -m "Deliver $ver" "refs/heads/$dev" \
    || { echo "gitflow: conflict merging $dev → $prod — git merge --abort, resolve on a branch, re-run deliver" >&2; return 4; }
  if ! git tag -a -m "$ver" "$v/$tagv"; then
    echo "gitflow: $prod merged but NOT tagged and NOT pushed — by hand: git tag -a -m '$ver' $v/$tagv $prod" >&2
    return 1
  fi
  while IFS= read -r tb; do
    tb="${tb#refs/heads/$v/}"; tb="${tb#refs/remotes/origin/$v/}"
    if tip="$(_gitflow_patch_tip "$tb")"; then
      git rev-parse -q --verify "refs/tags/$v/patches/$tagv/$tb" >/dev/null \
        || git tag "$v/patches/$tagv/$tb" "$tip" || echo "gitflow: tag $v/patches/$tagv/$tb not created" >&2
    else
      echo "gitflow: $v/$tb not in $ver — no patch tag" >&2
    fi
  done < <(git for-each-ref --format='%(refname)' "refs/heads/$v/feature/" "refs/heads/$v/bugfix/" "refs/heads/$v/backport/" \
             "refs/remotes/origin/$v/feature/" "refs/remotes/origin/$v/bugfix/" "refs/remotes/origin/$v/backport/")
  _gitflow_push_branch "$prod"
  echo "gitflow: delivered $ver — patch tags stay local; push them by hand: git push origin 'refs/tags/$v/patches/$tagv/*:refs/tags/$v/patches/$tagv/*'" >&2
  _gitflow_push_off && echo "gitflow: push is off — the delivery tag is not pushed either: git push origin refs/tags/$v/$tagv" >&2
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
  # Any failure aborts BEFORE develop/hook activation so a partial run can't
  # activate the hook and self-block every re-run.
  git add -- .gitignore .githooks 2>/dev/null || true
  if ! git diff --cached --quiet -- .gitignore .githooks 2>/dev/null; then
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
# Alphalink vendor fork (lib/gitflow-vendor.md): create <vendor>/<prod>,
# <vendor>/develop and <vendor>/upstream at HEAD in ONE ref transaction. <prod>
# is the current branch, which must be upstream's default (master or main).
# Writes no file and makes no commit: the fork's tree stays upstream's, the
# global hooks protect it. Names origin's URL: the push hooks push there, so it
# must be the Alphalink repo before the first start.
# rc 2 refused (nothing changed) · rc 1 transaction failed.
_gitflow_init_vendor() {
  local cur head url v="$GITFLOW_VENDOR"
  cur="$(git symbolic-ref --short -q HEAD)" \
    || { echo "gitflow_init --vendor: detached HEAD — checkout upstream's master or main first" >&2; return 2; }
  case "$cur" in master|main) ;; *) echo "gitflow_init --vendor: on '$cur' — checkout upstream's default branch (master or main) first" >&2; return 2 ;; esac
  head="$(git rev-parse -q --verify HEAD)" || { echo "gitflow_init --vendor: no commit yet" >&2; return 2; }
  if [ "$(gitflow_model)" = vendor ] \
     || [ -n "$(git for-each-ref --count=1 --format=x "refs/heads/$v/master" "refs/heads/$v/main" "refs/heads/$v/upstream")" ]; then
    echo "gitflow_init --vendor: already a vendor fork ($v/* bases exist) — nothing done" >&2; return 2
  fi
  printf 'start\ncreate refs/heads/%s/%s %s\ncreate refs/heads/%s/develop %s\ncreate refs/heads/%s/upstream %s\nprepare\ncommit\n' \
         "$v" "$cur" "$head" "$v" "$head" "$v" "$head" | git update-ref --stdin >/dev/null \
    || { echo "gitflow_init --vendor: ref transaction failed — nothing created" >&2; return 1; }
  url="$(git remote get-url origin 2>/dev/null || echo none)"
  echo "gitflow: vendor fork ready — $v/$cur (prod), $v/develop, $v/upstream at ${head:0:10}" >&2
  echo "  origin = $url — the push hooks push there: it must be the Alphalink repo (keep upstream under another remote) before gitflow.sh start (lib/gitflow-vendor.md)" >&2
}

# gitflow_init [msg] → idempotent. Order matters (full BLK-010 closure):
# reconcile .gitignore + write the versioned hook FIRST, so the fresh root
# commit / existing adoption commit EMBED them; activate the hook LAST so the
# bootstrap commits are never self-blocked by the hook they install.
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
  gitflow_reconcile_gitignore || return $?   # socle into .gitignore BEFORE any commit
  _gitflow_write_hook || return $?           # write .githooks/pre-commit (inactive)
  if ! git rev-parse --verify -q HEAD >/dev/null 2>&1; then
    _gitflow_init_fresh "$@" || return $?     # root commit embeds scaffold + socle + hook
  else
    _gitflow_init_existing || return $?       # adoption commit (hook still inactive)
  fi
  gitflow_activate_hook || return $?          # activate LAST
}

# Additive reconcile: ensure every non-comment template line is present; append
# only what's missing under a managed marker. NEVER rewrites project-own rules.
gitflow_reconcile_gitignore() {
  local tmpl="$GITFLOW_GITIGNORE_TEMPLATE" gi=".gitignore" line
  local -a missing=()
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

# Vendor fork (lib/gitflow-vendor.md): the ref $GITFLOW_VENDOR/develop exists. In any vendor
# fork Claude's files (.claude/, docs/superpowers/) are refused on every branch:
# they would be exported as patches. The vendor bases take NO allowlist. Only a
# LOCAL marker releases upstream's main/develop; a remote-only marker or a
# detection failure keeps both base sets protected.
ml=\$(git for-each-ref --count=1 --format=x "refs/heads/$GITFLOW_VENDOR/develop" 2>/dev/null) || ml=error
mr=\$(git for-each-ref --count=1 --format=x "refs/remotes/*/$GITFLOW_VENDOR/develop" 2>/dev/null) || mr=error
case "\$ml\$mr" in
  *x*)
    vs=\$(git diff --cached --name-only --no-renames) || { echo "gitflow pre-commit: cannot list staged paths: BLOCKED" >&2; exit 1; }
    if printf '%s\\n' "\$vs" | grep -qE '^(\\.claude|docs/superpowers)/'; then
      echo "gitflow pre-commit: BLOCKED — .claude/ or docs/superpowers/ staged in a vendor fork (Claude's files stay local here)." >&2
      exit 1
    fi ;;
esac
case "\$br" in
  $GITFLOW_VENDOR/master|$GITFLOW_VENDOR/main|$GITFLOW_VENDOR/develop|$GITFLOW_VENDOR/upstream)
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
# Vendor fork (lib/gitflow-vendor.md): <vendor>/{master,main,develop,upstream}
# are bases; upstream's main/develop only once the vendor marker is a LOCAL
# branch; of two prod names the extra one may go. pack-refs prunes each loose
# ref with `<oid> 0…0 <ref>` once packed-refs holds `<oid> <ref>` and has
# released packed-refs.lock; a real deletion or rename runs with that lock held
# (probe, git 2.56, 2026-11-30). stdin is read whole first, so one transaction
# deleting BOTH prod names is refused. Only the `prepared` call can veto.
_gitflow_emit_reference_transaction() {
cat <<HOOK
#!/bin/sh
# gitflow reference-transaction — generated by gitflow_init. Do not hand-edit.
# Refuses deleting (or renaming) a protected base, whatever the command:
# $GITFLOW_MAIN / $GITFLOW_DEVELOP, or in a vendor fork $GITFLOW_VENDOR/{master,main,develop,upstream}.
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
    refs/heads/$GITFLOW_VENDOR/master|refs/heads/$GITFLOW_VENDOR/main|refs/heads/$GITFLOW_VENDOR/develop|refs/heads/$GITFLOW_VENDOR/upstream) ;;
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
    ml=\$(git for-each-ref --count=1 --format=x "refs/heads/$GITFLOW_VENDOR/develop" 2>/dev/null) || ml=error
    mr=\$(git for-each-ref --count=1 --format=x "refs/remotes/*/$GITFLOW_VENDOR/develop" 2>/dev/null) || mr=error
  fi
  case "\$ref" in
    refs/heads/$GITFLOW_MAIN|refs/heads/$GITFLOW_DEVELOP)
      [ "\$ml" = x ] && continue ;;            # vendor fork: upstream or legacy names
    refs/heads/$GITFLOW_VENDOR/master)
      [ -z "\$ml\$mr" ] && continue             # standard repo: not a base
      if git rev-parse -q --verify "refs/heads/$GITFLOW_VENDOR/main" >/dev/null \\
         && ! printf '%s\\n' "\$lines" | grep -qE '^[0-9a-f]+ 0+ refs/heads/$GITFLOW_VENDOR/main\$'; then
        continue                               # the other prod name stays: this one is the extra
      fi ;;
    refs/heads/$GITFLOW_VENDOR/main)
      [ -z "\$ml\$mr" ] && continue
      if git rev-parse -q --verify "refs/heads/$GITFLOW_VENDOR/master" >/dev/null \\
         && ! printf '%s\\n' "\$lines" | grep -qE '^[0-9a-f]+ 0+ refs/heads/$GITFLOW_VENDOR/master\$'; then
        continue
      fi ;;
    *)
      [ -z "\$ml\$mr" ] && continue ;;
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
# <vendor>/(feature|bugfix|backport)/<name>, set the trailer
# "<Trailer>: <type>/<name>" that marks every patch commit (the fork's build
# refuses a patch without it): every existing <Trailer>: line goes first, then
# one is added. Runs after the editor, so a message left empty stays empty and
# git still aborts. Never fails a commit; does nothing in a standard repo, on a
# merge, or on a detached HEAD (rebase picks). `git am` runs no commit-msg.
_gitflow_emit_commit_msg() {
cat <<HOOK
#!/bin/sh
# gitflow commit-msg — generated by gitflow_init. Do not hand-edit.
# Vendor fork: on $GITFLOW_VENDOR/(feature|bugfix|backport)/<name>, set the trailer
# "$GITFLOW_VENDOR_TRAILER: <type>/<name>". Never fails a commit.
br=\$(git symbolic-ref --short -q HEAD 2>/dev/null) || exit 0
case "\$br" in
  $GITFLOW_VENDOR/feature/*|$GITFLOW_VENDOR/bugfix/*|$GITFLOW_VENDOR/backport/*) ;;
  *) exit 0 ;;
esac
v=\${br#$GITFLOW_VENDOR/}
LC_ALL=C
case "\${v#*/}" in ''|*[!A-Za-z0-9._-]*) exit 0 ;; esac
gd=\$(git rev-parse --git-dir 2>/dev/null) || exit 0
[ -f "\$gd/MERGE_HEAD" ] && exit 0
[ -n "\$(git for-each-ref --count=1 --format=x "refs/heads/$GITFLOW_VENDOR/develop" "refs/remotes/*/$GITFLOW_VENDOR/develop" 2>/dev/null)" ] || exit 0
git stripspace --strip-comments < "\$1" 2>/dev/null | grep -q . || exit 0
if sed '/^$GITFLOW_VENDOR_TRAILER:[[:space:]]/d' "\$1" > "\$1.gitflow" 2>/dev/null; then
  mv "\$1.gitflow" "\$1" || exit 0
else
  rm -f "\$1.gitflow"; exit 0
fi
git interpret-trailers --in-place --trailer "$GITFLOW_VENDOR_TRAILER: \$v" "\$1" 2>/dev/null || true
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

# write the versioned hook files into $1 (default .githooks) — does NOT
# activate (see gitflow_activate_hook / gitflow_global_hooks).
_gitflow_write_hook() {
  local hd="${1:-.githooks}" name
  mkdir -p "$hd"
  for name in "${GITFLOW_HOOKS[@]}"; do
    _gitflow_emit_hook "$name" > "$hd/$name" || return 1
    chmod +x "$hd/$name" || return 1
  done
}

# point git at the versioned hook dir. Run LAST in init so the bootstrap commits
# (socle / adoption / root) are never blocked by the hook they install.
gitflow_activate_hook() {
  git config core.hooksPath .githooks
}

# convenience: write + activate in one call (re-install / CLI 'install-hook').
gitflow_install_hook() {
  _gitflow_write_hook && gitflow_activate_hook
}

# gitflow_reconcile_hooks → refresh a repo's .githooks/ when it lags the lib
# (LRN-114: a generator edit never reaches installed hooks by itself; the
# session-start hook calls this once per session). Only for repos that opted
# into the per-repo layout (.githooks/pre-commit present, or local
# core.hooksPath = .githooks); others are covered by the global hooks dir.
# Prints "gitflow hooks refreshed: <names>" when it wrote something, nothing
# when current. Never fails the caller.
gitflow_reconcile_hooks() {
  local root hd name stale=""
  root=$(git rev-parse --show-toplevel 2>/dev/null) || return 0
  hd="$root/.githooks"
  [ -f "$hd/pre-commit" ] \
    || [ "$(git config --local core.hooksPath 2>/dev/null)" = ".githooks" ] \
    || return 0
  for name in "${GITFLOW_HOOKS[@]}"; do
    diff -q <(_gitflow_emit_hook "$name") "$hd/$name" >/dev/null 2>&1 || stale="$stale $name"
  done
  [ -n "$stale" ] || return 0
  (cd "$root" && gitflow_install_hook) || return 0
  echo "gitflow hooks refreshed:$stale"
}

# gitflow_global_hooks <dir> [config-value] → write the hooks (GITFLOW_HOOKS) into <dir>
# and point git's GLOBAL core.hooksPath at it (value defaults to <dir>; link.sh
# passes '~/.claude/githooks' so the setting is machine-agnostic). Every repo
# on the machine is then protected and auto-pushed, whether or not it ever ran
# gitflow init; a repo's own local core.hooksPath still wins, by git's rules.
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
    merged)         [ -n "${1:-}" ] || { echo "usage: gitflow.sh merged <branch>" >&2; exit 2; }
                    gitflow_merged_into_base "$1" ;;
    push-mode)      gitflow_push_mode ;;
    hooks)          printf '%s\n' "${GITFLOW_HOOKS[@]}" ;;
    init)           gitflow_init "$@" ;;
    reconcile)      gitflow_reconcile_gitignore "$@" ;;
    purge-transient) _gitflow_purge_transient ;;
    install-hook)   gitflow_install_hook "$@" ;;
    reconcile-hooks) gitflow_reconcile_hooks ;;
    global-hooks)   gitflow_global_hooks "$@" ;;
    emit-hook)      _gitflow_emit_hook "${1:-pre-commit}" \
                      || { echo "gitflow.sh emit-hook {$(IFS='|'; echo "${GITFLOW_HOOKS[*]}")}" >&2; exit 2; } ;;
    *) echo "usage: gitflow.sh {type|model|protected-base|base-for|release-open|start|finish|deliver <version>|delete <br>|merged <br>|push-mode|init [--vendor]|reconcile|purge-transient|install-hook|reconcile-hooks|global-hooks <dir> [value]|hooks|emit-hook <name>}" >&2; exit 2 ;;
  esac
fi
