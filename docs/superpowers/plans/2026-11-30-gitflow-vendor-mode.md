# Gitflow Vendor-Fork Mode Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Teach `lib/gitflow.sh` and its generated git hooks an `alphalink/*` vendor-fork convention, detected by the ref `alphalink/develop`, while leaving standard repos unchanged, and fix the reference-transaction false positive on `git pack-refs`.

**Architecture:** One detection predicate (`gitflow_model`) drives every lib function through two resolvers (`_gitflow_main`, `_gitflow_develop`); vendor-only paths live in small dedicated functions (`_gitflow_finish_vendor`, `_gitflow_init_vendor`, `gitflow_deliver`). The hooks are POSIX sh with no lib access, so each one inlines the same detection (`git for-each-ref` on `refs/heads/alphalink/develop` and `refs/remotes/*/alphalink/develop`) at runtime. A new `prepare-commit-msg` hook writes the `Alphalink: <type>/<name>` trailer.

**Tech Stack:** bash (lib, tests), POSIX sh (hooks), git ≥ 2.39 (builders) / 2.56 (this Mac), shellcheck.

**Spec:** `docs/superpowers/specs/2026-11-30-gitflow-vendor-mode-design.md` (read it before Task 1). Contract: `.claude/tasks/contracts/2026-11-30-gitflow-vendor-mode-1339.md`.

## Global Constraints

- Standard mode behaviour is unchanged: every existing test in `lib/gitflow-test.sh` keeps passing untouched, except the T23k hook-list lock (Task 6) and the T19 drift list (Task 6).
- Vendor name `alphalink`, trailer key `Alphalink`: constants `GITFLOW_VENDOR`, `GITFLOW_VENDOR_TRAILER`; no new `gitflow.*` config key (BDR-111, BDR-112).
- Vendor bases: `alphalink/master` or `alphalink/main` (prod), `alphalink/develop`, `alphalink/upstream`.
- Patch-branch and version names are allowlisted whole-string under `LC_ALL=C` before any use: name `^[A-Za-z0-9._-]+$`, version `^[0-9][A-Za-z0-9.+~:-]*$` (LRN-121, LRN-198).
- Hooks: POSIX `#!/bin/sh`, `shellcheck -s sh` clean, BSD+GNU portable (BDR-110); never fail a commit except the pre-commit protection verdict.
- Installed hook copies (`githooks/*`, `.githooks/*`) are regenerated ONLY with `bash lib/gitflow.sh emit-hook <name> > <file>` in the same commit as the emitter change (LRN-114, LRN-200). Never `install-hook` / `global-hooks` on this repo.
- Foreign-code style (BDR-124): follow gitflow.sh's own style — inline helpers, a comment block above each function, long lines allowed, `local` declarations, rc codes documented in comments.
- Tests run only through `make test suite=lib/gitflow-test.sh` (one suite) and `make test` (all).
- `settings.json` has an unrelated uncommitted change: never stage or edit it.
- Commit with explicit paths only (`git commit -- <paths>`), never `git add -A`.

## Review Focus

1. A fresh clone of a vendor fork where `alphalink/develop` exists only as `origin/alphalink/develop`: detection must say vendor and `start` must name the missing local base instead of creating a wrong branch (T26c, T28q).
2. A remote named `alphalink` makes `alphalink/develop` DWIM-resolve to a remote-tracking ref: lib checks must use `refs/heads/...` explicitly (T28r).
3. `git gc` / `git maintenance` in a standard repo run `pack-refs`: the reference-transaction hook must let them through while `branch -D develop` stays blocked (T32a-T32f).
4. A deletion of a packed base given its exact old value (`update-ref -d refs/heads/develop <oid>`) must stay blocked even though `packed-refs` holds that value (T32d).
5. A commit amended or re-made on a patch branch whose message already carries another trailer after `Alphalink:` must end with exactly one `Alphalink:` line (T33b, T33c).

---

### Task 1: Vendor detection, resolvers and predicates

**Files:**
- Modify: `lib/gitflow.sh:16-64` (constants, predicates), `lib/gitflow.sh:634-658` (CLI)
- Test: `lib/gitflow-test.sh` (new sections T26, T27 before the RESULT lines at the end)

**Interfaces:**
- Produces: `GITFLOW_VENDOR`, `GITFLOW_VENDOR_TRAILER` (strings); `gitflow_model` → stdout `vendor|standard`, rc 0; `_gitflow_vendor_prod` → stdout `alphalink/master|alphalink/main`, rc 3 when neither or both; `_gitflow_main`, `_gitflow_develop` → stdout base name for the repo's model; `gitflow_branch_type` gains `backport` and `upstream` (vendor only); `gitflow_protected_base`, `gitflow_base_for` vendor-aware; CLI verb `model`; test helper `vendorrepo <dir> [master|main]`.

- [ ] **Step 1: Write the failing tests**

In `lib/gitflow-test.sh`, right after the `hookon()` helper line (line 24), add:

```bash
# vendorrepo <name> [prod] → upstream history on <prod> (default master) plus the
# three vendor bases at HEAD and one extra commit on alphalink/develop, so a
# branch forked from alphalink/upstream is NOT a descendant of develop. Hooks off.
vendorrepo() { local p="${2:-master}"; newrepo "$1"; git symbolic-ref HEAD "refs/heads/$p"; \
               echo up > up.txt; git add up.txt; git commit -q -m "upstream 1"; \
               git branch "alphalink/$p"; git branch alphalink/develop; git branch alphalink/upstream; \
               git checkout -q alphalink/develop; echo d > dev.txt; git add dev.txt; git commit -q -m "dev 1"; \
               git checkout -q "$p"; }
```

Then, just before the final `echo` / `echo "==== RESULT` lines, add:

```bash
echo "T26 — vendor model detection (ref alphalink/develop, local or remote-tracking)"
newrepo vstd; echo a>a; git add a; git commit -q -m a; git branch develop
chk "T26a standard repo (develop, no alphalink/develop) → standard" '[ "$(gitflow_model)" = standard ]'
vendorrepo vdet
chk "T26b local alphalink/develop → vendor" '[ "$(gitflow_model)" = vendor ]'
newrepo vremote; echo a>a; git add a; git commit -q -m a
git update-ref refs/remotes/origin/alphalink/develop HEAD
git update-ref refs/remotes/origin/alphalink/master HEAD
chk "T26c remote-tracking alphalink/develop only → vendor" '[ "$(gitflow_model)" = vendor ]'
newrepo vpersonal; echo a>a; git add a; git commit -q -m a; git branch develop; git branch alphalink/feature/x
chk "T26d personal fork of a standard repo (no alphalink/develop) → standard" '[ "$(gitflow_model)" = standard ]'
cd "$WORK/vdet" || exit 1
chk "T26e CLI model verb" '[ "$(bash "$HERE/gitflow.sh" model)" = vendor ]'

echo "T27 — vendor predicates"
cd "$WORK/vdet" || exit 1
chk "T27a type alphalink/feature"           '[ "$(gitflow_branch_type alphalink/feature/x)" = feature ]'
chk "T27b type alphalink/backport"          '[ "$(gitflow_branch_type alphalink/backport/x)" = backport ]'
chk "T27c type alphalink/master = main"     '[ "$(gitflow_branch_type alphalink/master)" = main ]'
chk "T27d type alphalink/upstream"          '[ "$(gitflow_branch_type alphalink/upstream)" = upstream ]'
chk "T27e plain feature/x in a vendor fork = other" '[ "$(gitflow_branch_type feature/x)" = other ]'
chk "T27f protected: alphalink/master main develop upstream" \
    'gitflow_protected_base alphalink/master && gitflow_protected_base alphalink/main && gitflow_protected_base alphalink/develop && gitflow_protected_base alphalink/upstream'
chk "T27g open: develop main master and a patch branch" \
    '! gitflow_protected_base develop && ! gitflow_protected_base main && ! gitflow_protected_base master && ! gitflow_protected_base alphalink/feature/x'
chk "T27h base feature bugfix backport release = alphalink/upstream" \
    '[ "$(gitflow_base_for feature) $(gitflow_base_for bugfix) $(gitflow_base_for backport) $(gitflow_base_for release)" = "alphalink/upstream alphalink/upstream alphalink/upstream alphalink/upstream" ]'
chk "T27i base chore = alphalink/develop"   '[ "$(gitflow_base_for chore)" = alphalink/develop ]'
chk "T27j hotfix refused in a vendor fork"  '! gitflow_base_for hotfix >/dev/null 2>&1'
chk "T27k prod resolves to alphalink/master" '[ "$(_gitflow_vendor_prod)" = alphalink/master ]'
chk "T27l resolvers" '[ "$(_gitflow_main) $(_gitflow_develop)" = "alphalink/master alphalink/develop" ]'
git branch alphalink/main
chk "T27m both alphalink/master and alphalink/main → rc 3" '! _gitflow_vendor_prod >/dev/null 2>&1'
git branch -D alphalink/main >/dev/null 2>&1
cd "$WORK/vremote" || exit 1
chk "T27n prod found on a remote-tracking copy" '[ "$(_gitflow_vendor_prod)" = alphalink/master ]'
cd "$WORK/vstd" || exit 1
chk "T27o standard resolvers unchanged" '[ "$(_gitflow_main) $(_gitflow_develop)" = "main develop" ]'
```

- [ ] **Step 2: Run the suite to verify the new tests fail**

Run: `make test suite=lib/gitflow-test.sh`
Expected: FAIL lines for T26/T27 (`gitflow_model: command not found`), all older tests ok.

- [ ] **Step 3: Implement**

In `lib/gitflow.sh`, after `GITFLOW_DEVELOP="develop"` (line 18) add:

```bash
# Vendor-fork mode (lib/gitflow-vendor.md): an Alphalink fork of an external
# project keeps upstream's tree and branch names and puts everything Alphalink
# under one ref namespace. Detected by the ref <vendor>/develop, never by a
# config key (BDR-111, BDR-112). The trailer key marks every patch commit.
GITFLOW_VENDOR="alphalink"
GITFLOW_VENDOR_TRAILER="Alphalink"
```

Replace `gitflow_branch_type`, `gitflow_protected_base` and `gitflow_base_for` (lines 34-64) with:

```bash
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
# Vendor fork: <vendor>/master|main|develop|upstream; main/develop are then
# upstream's or legacy names, not bases.
gitflow_protected_base() {
  local br="${1:-$(git symbolic-ref --short -q HEAD 2>/dev/null)}" v="$GITFLOW_VENDOR"
  if [ "$(gitflow_model)" = vendor ]; then
    case "$br" in "$v/master"|"$v/main"|"$v/develop"|"$v/upstream") return 0 ;; *) return 1 ;; esac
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
```

In the CLI `case` (around line 638) add after `type) ...;;`:

```bash
    model)          gitflow_model ;;
```

and in the usage line add `model|` right after `{type|`.

- [ ] **Step 4: Run the suite to verify it passes**

Run: `make test suite=lib/gitflow-test.sh`
Expected: `==== RESULT: N passed, 0 failed ====`

- [ ] **Step 5: Commit**

```bash
git commit -m "feat(gitflow): vendor-fork detection and predicates" -- lib/gitflow.sh lib/gitflow-test.sh
```

---

### Task 2: Vendor start / finish / delete

**Files:**
- Modify: `lib/gitflow.sh` — `gitflow_start` (≈line 150), `gitflow_merged_into_base`, `_gitflow_delete_remote`, `_gitflow_checkout_containing_base`, `gitflow_delete`, `gitflow_finish`; add `_gitflow_finish_vendor`
- Test: `lib/gitflow-test.sh` (new section T28)

**Interfaces:**
- Consumes: `gitflow_model`, `_gitflow_main`, `_gitflow_develop`, `gitflow_branch_type`, `gitflow_base_for`, `vendorrepo` (Task 1).
- Produces: `gitflow_start` creates `alphalink/<type>/<name>` in vendor mode; `_gitflow_finish_vendor <branch> <type>` → rc 0 merged / rc 2 refused / rc 4 conflict; `gitflow_delete` rc 7 = permanent patch branch.

- [ ] **Step 1: Write the failing tests**

Append before the RESULT lines:

```bash
echo "T28 — vendor start / finish / delete"
vendorrepo vflow; git branch develop    # a legacy plain develop that must never be touched
legacy_dev="$(git rev-parse develop)"
gitflow_start feature px >/dev/null 2>&1
chk "T28a start → alphalink/feature/px"              '[ "$(git symbolic-ref --short HEAD)" = alphalink/feature/px ]'
chk "T28b … forked from alphalink/upstream, not develop" 'git merge-base --is-ancestor alphalink/upstream HEAD && ! git merge-base --is-ancestor alphalink/develop HEAD'
echo p>p.txt; git add p.txt; git commit -q -m "patch p"
prod_before="$(git rev-parse alphalink/master)"
gitflow_finish >/dev/null 2>&1
chk "T28c finish merged into alphalink/develop"      'grep -q "Merge alphalink/feature/px into alphalink/develop" < <(git log alphalink/develop --oneline)'
chk "T28d patch branch kept, HEAD back on it"        'git rev-parse --verify -q refs/heads/alphalink/feature/px >/dev/null && [ "$(git symbolic-ref --short HEAD)" = alphalink/feature/px ]'
chk "T28e prod untouched"                            "[ \"\$(git rev-parse alphalink/master)\" = \"$prod_before\" ]"
chk "T28f legacy plain develop never touched"        "[ \"\$(git rev-parse develop)\" = \"$legacy_dev\" ]"
# upstream bump in progress: new upstream base, a release on it, a patch rebased on it
git checkout -q master; echo up2 >> up.txt; git commit -q -am "upstream 2"
git update-ref refs/heads/alphalink/upstream HEAD
git branch alphalink/release/2.0 alphalink/upstream
git checkout -q -b alphalink/feature/py alphalink/upstream; echo q>q.txt; git add q.txt; git commit -q -m "patch q"
dev_before="$(git rev-parse alphalink/develop)"
gitflow_finish >/dev/null 2>&1
chk "T28g bump: merged into the release on the new base" 'grep -q "Merge alphalink/feature/py into alphalink/release/2.0" < <(git log alphalink/release/2.0 --oneline)'
chk "T28h bump: alphalink/develop (old base) untouched" "[ \"\$(git rev-parse alphalink/develop)\" = \"$dev_before\" ]"
git checkout -q -b alphalink/feature/old alphalink/master; echo o>o.txt; git add o.txt; git commit -q -m old
old_rc=0; gitflow_finish >/dev/null 2>&1 || old_rc=$?
chk "T28i branch not on alphalink/upstream → rc 2"   "[ $old_rc -eq 2 ]"
git checkout -q alphalink/feature/py
chk "T28j assertion: short form 'feature py' accepted" 'gitflow_finish feature py >/dev/null 2>&1'
chk "T28k assertion: wrong name refused"             '! gitflow_finish feature nope >/dev/null 2>&1'
gitflow_start chore c1 >/dev/null 2>&1
chk "T28l chore → alphalink/chore/c1 off alphalink/develop" '[ "$(git symbolic-ref --short HEAD)" = alphalink/chore/c1 ] && git merge-base --is-ancestor alphalink/develop HEAD'
echo c>c.txt; git add c.txt; git commit -q -m chore
gitflow_finish >/dev/null 2>&1
chk "T28m chore merged into alphalink/develop and deleted" 'grep -q "Merge alphalink/chore/c1 into alphalink/develop" < <(git log alphalink/develop --oneline) && ! git rev-parse --verify -q refs/heads/alphalink/chore/c1 >/dev/null'
git checkout -q alphalink/release/2.0
rel_rc=0; gitflow_finish >/dev/null 2>&1 || rel_rc=$?
chk "T28n release finish refused (rc 2)"             "[ $rel_rc -eq 2 ]"
git checkout -q alphalink/develop
d_rc=0; gitflow_delete alphalink/feature/px >/dev/null 2>&1 || d_rc=$?
chk "T28o delete a patch branch → rc 7, kept"        "[ $d_rc -eq 7 ] && git rev-parse --verify -q refs/heads/alphalink/feature/px >/dev/null"
b_rc=0; gitflow_delete alphalink/develop >/dev/null 2>&1 || b_rc=$?
chk "T28p delete alphalink/develop → rc 6"           "[ $b_rc -eq 6 ]"
chk "T28s start hotfix refused"                      '! gitflow_start hotfix h >/dev/null 2>&1'
chk "T28t start with an unsafe name refused"         '! gitflow_start feature "bad name" >/dev/null 2>&1 && ! git rev-parse --verify -q "refs/heads/alphalink/feature/bad name" >/dev/null 2>&1'
chk "T28u CLI type verb knows backport in a vendor fork" 'bash "$HERE/gitflow.sh" type alphalink/backport/x | grep -qx backport'
cd "$WORK/vremote" || exit 1
# shellcheck disable=SC2034  # read by the deferred chk evals
rs_out="$(gitflow_start chore x 2>&1)"; rs_rc=$?
chk "T28q fresh clone: missing local base → rc 3, says git switch" "[ $rs_rc -eq 3 ] && printf '%s' \"\$rs_out\" | grep -q 'git switch alphalink/develop'"
vendorrepo vdwim
git update-ref refs/remotes/alphalink/develop HEAD   # a remote NAMED alphalink: DWIM trap
git branch -D alphalink/upstream >/dev/null 2>&1
dw_rc=0; gitflow_start feature z >/dev/null 2>&1 || dw_rc=$?
chk "T28r remote named alphalink: missing local alphalink/upstream → rc 3, nothing created" "[ $dw_rc -eq 3 ] && ! git rev-parse --verify -q refs/heads/alphalink/feature/z >/dev/null"
```

- [ ] **Step 2: Run the suite to verify the new tests fail**

Run: `make test suite=lib/gitflow-test.sh`
Expected: FAIL lines in T28 (start creates `feature/px`, finish deletes the branch…).

- [ ] **Step 3: Implement**

Replace `gitflow_start` with:

```bash
gitflow_start() {
  local type="${1:-}" name="${2:-}" base br LC_ALL=C
  base="$(gitflow_base_for "$type")" || return 2
  [ -n "$name" ] || { echo "gitflow_start: missing <name>" >&2; return 2; }
  br="$type/$name"
  if [ "$(gitflow_model)" = vendor ]; then
    # whole-string allowlist: the name ends up in the trailer and in tag names (LRN-121)
    case "$name" in *[!A-Za-z0-9._-]*) echo "gitflow_start: name '$name' — letters, digits, . _ - only" >&2; return 2 ;; esac
    br="$GITFLOW_VENDOR/$type/$name"
  fi
  if ! git rev-parse --verify -q "refs/heads/$base" >/dev/null; then
    if [ "$(gitflow_model)" = vendor ]; then
      if [ -n "$(git for-each-ref --count=1 --format=x "refs/remotes/*/$base" 2>/dev/null)" ]; then
        echo "gitflow_start: base '$base' missing locally — a remote-tracking copy exists: git switch $base, then re-run" >&2
      else
        echo "gitflow_start: base '$base' missing — vendor fork without its bases (lib/gitflow-vendor.md)" >&2
      fi
    else
      echo "gitflow_start: base '$base' missing — run 'gitflow init' first" >&2
    fi
    return 3
  fi
  git checkout -q "$base" || return 1
  _gitflow_sync_base   # best-effort sync; warns on divergence, never blocks
  git checkout -q -b "$br" || return 1
  _gitflow_push_branch "$br"
  echo "$br"
}
```

Replace `gitflow_merged_into_base` with:

```bash
gitflow_merged_into_base() {
  local br="$1" base
  for base in "$(_gitflow_develop)" "$(_gitflow_main 2>/dev/null)"; do
    [ -n "$base" ] || continue
    git rev-parse --verify -q "refs/heads/$base" >/dev/null || continue
    if git merge-base --is-ancestor "$br" "refs/heads/$base" 2>/dev/null; then return 0; fi
  done
  return 1
}
```

In `_gitflow_delete_remote`, replace the KEPT message line with:

```bash
    echo "gitflow: origin/$br holds commits not merged into $(_gitflow_develop) or $(_gitflow_main 2>/dev/null) — remote copy KEPT" >&2
```

Replace `_gitflow_checkout_containing_base` with:

```bash
_gitflow_checkout_containing_base() {
  local br="$1" dev main
  dev="$(_gitflow_develop)"; main="$(_gitflow_main 2>/dev/null)"
  if git merge-base --is-ancestor "$br" "refs/heads/$dev" 2>/dev/null; then
    git checkout -q "$dev"
  else
    git checkout -q "$main"
  fi
}
```

In `gitflow_delete`, right after the `gitflow_protected_base` refusal block, add:

```bash
  if [ "$(gitflow_model)" = vendor ]; then
    case "$(gitflow_branch_type "$br")" in
      feature|bugfix|backport)
        echo "gitflow: REFUSED — '$br' is a permanent patch branch, never deleted (archive it by hand under $GITFLOW_VENDOR/archived/)" >&2; return 7 ;;
    esac
  fi
```

and change its "not merged" message to `"gitflow: REFUSED — '$br' is not merged into $(_gitflow_develop) or $(_gitflow_main 2>/dev/null) — branch kept"`. Update its header comment: `rc 2 no such branch · rc 6 protected base · rc 5 not merged · rc 7 vendor patch branch (permanent)`.

Before `gitflow_finish`, add:

```bash
# Vendor-fork finish (lib/gitflow-vendor.md). A patch branch (feature, bugfix,
# backport) must descend from <vendor>/upstream; it merges --no-ff into every
# integration branch already on that base (<vendor>/develop, open
# <vendor>/release/*) and is KEPT — permanent, never purged nor deleted. During
# an upstream bump this sends a rebased branch into the release, never into a
# develop still on the old base. A chore merges into <vendor>/develop and is
# deleted. A release is an upstream bump: the project runbook integrates it.
# rc 0 merged · rc 2 refused · rc 4 conflict (from _gitflow_merge_into).
_gitflow_finish_vendor() {
  local br="$1" type="$2" up="$GITFLOW_VENDOR/upstream" dev="$GITFLOW_VENDOR/develop" t
  local -a targets=()
  case "$type" in
    feature|bugfix|backport)
      git merge-base --is-ancestor "refs/heads/$up" "$br" 2>/dev/null \
        || { echo "gitflow_finish: '$br' does not descend from $up — rebase it on $up first" >&2; return 2; }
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
```

In `gitflow_finish`, replace the assertion block and add the vendor dispatch:

```bash
  if [ -n "$req_type" ] || [ -n "$req_name" ]; then
    [ "$req_type/$req_name" = "$br" ] \
      || { [ "$(gitflow_model)" = vendor ] && [ "$GITFLOW_VENDOR/$req_type/$req_name" = "$br" ]; } \
      || {
      echo "gitflow_finish: operates on the current branch '$br', but you asked '$req_type/$req_name' — checkout '$req_type/$req_name' first (or run finish with no args)." >&2
      return 2
    }
  fi
  type="$(gitflow_branch_type "$br")"
  if [ "$(gitflow_model)" = vendor ]; then
    _gitflow_finish_vendor "$br" "$type"; return $?
  fi
```

(the standard `case "$type" in …` below stays as is).

- [ ] **Step 4: Run the suite to verify it passes**

Run: `make test suite=lib/gitflow-test.sh`
Expected: `0 failed` (T6-T25 standard tests still green).

- [ ] **Step 5: Commit**

```bash
git commit -m "feat(gitflow): vendor start, finish and delete" -- lib/gitflow.sh lib/gitflow-test.sh
```

---

### Task 3: init in a vendor fork

**Files:**
- Modify: `lib/gitflow.sh` — `gitflow_init` (≈line 411); add `_gitflow_init_vendor` before it; CLI usage `init [--vendor]`
- Test: `lib/gitflow-test.sh` (new section T29)

**Interfaces:**
- Consumes: `gitflow_model`, `GITFLOW_VENDOR`.
- Produces: `gitflow_init --vendor` (rc 0 created / rc 2 refused / rc 1 transaction failed); standard `gitflow_init` returns rc 2 in a vendor fork.

- [ ] **Step 1: Write the failing tests**

```bash
echo "T29 — init: standard init refused in a vendor fork, init --vendor creates the bases"
newrepo vinit; git symbolic-ref HEAD refs/heads/master; echo u>u; git add u; git commit -q -m up
gitflow_init --vendor >/dev/null 2>&1
chk "T29a three bases at HEAD" \
    'h=$(git rev-parse HEAD); [ "$(git rev-parse alphalink/master)" = "$h" ] && [ "$(git rev-parse alphalink/develop)" = "$h" ] && [ "$(git rev-parse alphalink/upstream)" = "$h" ]'
chk "T29b no file, no commit, master kept"  '[ -z "$(git status --porcelain)" ] && [ "$(git rev-list --count HEAD)" = 1 ] && [ ! -e .gitignore ] && [ ! -d .githooks ] && git rev-parse --verify -q refs/heads/master >/dev/null'
chk "T29c second run refused"               '! gitflow_init --vendor >/dev/null 2>&1'
std_rc=0; gitflow_init >/dev/null 2>&1 || std_rc=$?
chk "T29d standard init refused (rc 2), master not renamed, no develop" "[ $std_rc -eq 2 ] && git rev-parse --verify -q refs/heads/master >/dev/null && ! git rev-parse --verify -q refs/heads/main >/dev/null && ! git rev-parse --verify -q refs/heads/develop >/dev/null"
newrepo vinitmain; git symbolic-ref HEAD refs/heads/main; echo u>u; git add u; git commit -q -m up
bash "$HERE/gitflow.sh" init --vendor >/dev/null 2>&1
chk "T29e upstream on main → alphalink/main (CLI)" 'git rev-parse --verify -q refs/heads/alphalink/main >/dev/null && ! git rev-parse --verify -q refs/heads/alphalink/master >/dev/null'
newrepo vinitbad; git symbolic-ref HEAD refs/heads/trunk; echo u>u; git add u; git commit -q -m up
chk "T29f not on master/main → refused, nothing created" '! gitflow_init --vendor >/dev/null 2>&1 && [ -z "$(git for-each-ref refs/heads/alphalink)" ]'
chk "T29g extra argument refused"           '! gitflow_init --vendor extra >/dev/null 2>&1'
```

- [ ] **Step 2: Run to verify failure**

Run: `make test suite=lib/gitflow-test.sh` — Expected: FAIL in T29 (`--vendor` is taken as a commit message today).

- [ ] **Step 3: Implement**

Before `gitflow_init`, add:

```bash
# gitflow_init --vendor → turn a clone of an external project into an
# Alphalink vendor fork (lib/gitflow-vendor.md): create <vendor>/<prod>,
# <vendor>/develop and <vendor>/upstream at HEAD in ONE ref transaction. <prod>
# is the current branch, which must be upstream's default (master or main).
# Writes no file and makes no commit: the fork's tree stays upstream's, the
# global hooks protect it. rc 2 refused (nothing changed) · rc 1 transaction failed.
_gitflow_init_vendor() {
  local cur head v="$GITFLOW_VENDOR"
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
  echo "gitflow: vendor fork ready — $v/$cur (prod), $v/develop, $v/upstream at ${head:0:10}; next: gitflow.sh start feature <name> (lib/gitflow-vendor.md)" >&2
}
```

At the top of `gitflow_init`, right after the "not a git repo" check, add:

```bash
  if [ "${1:-}" = --vendor ]; then
    [ $# -eq 1 ] || { echo "gitflow_init: --vendor takes no other argument" >&2; return 2; }
    _gitflow_init_vendor; return $?
  fi
  if [ "$(gitflow_model)" = vendor ]; then
    echo "gitflow_init: vendor fork — gitflow init would rename master and commit into upstream's tree; nothing to do (lib/gitflow-vendor.md)" >&2
    return 2
  fi
```

CLI usage: replace `init|` with `init [--vendor]|`.

- [ ] **Step 4: Run to verify it passes** — `make test suite=lib/gitflow-test.sh`, Expected `0 failed`.

- [ ] **Step 5: Commit**

```bash
git commit -m "feat(gitflow): init --vendor, standard init refused in a vendor fork" -- lib/gitflow.sh lib/gitflow-test.sh
```

---

### Task 4: deliver

**Files:**
- Modify: `lib/gitflow.sh` — add `_gitflow_dep14_mangle` and `gitflow_deliver` after `gitflow_finish`; CLI `deliver`
- Test: `lib/gitflow-test.sh` (new section T30)

**Interfaces:**
- Consumes: `gitflow_model`, `_gitflow_vendor_prod`, `_gitflow_sync_base`, `_gitflow_push_branch`.
- Produces: `_gitflow_dep14_mangle <version>` → stdout mangled; `gitflow_deliver <version>` → stdout `alphalink/<mangled>`, rc 0 / rc 2 refused / rc 4 conflict / rc 1 git failure.

- [ ] **Step 1: Write the failing tests**

```bash
echo "T30 — vendor deliver: develop → prod, DEP-14 tag, patch-state tags"
vendorrepo vdel
gitflow_start feature a >/dev/null 2>&1; echo a>fa; git add fa; git commit -q -m fa; gitflow_finish >/dev/null 2>&1
git checkout -q -b alphalink/feature/notmerged alphalink/upstream; echo n>fn; git add fn; git commit -q -m fn
git checkout -q alphalink/develop
# shellcheck disable=SC2034  # read by the deferred chk evals
del_out="$(gitflow_deliver 1.15.0-alphalink2~rc1 2>/dev/null)"
chk "T30a prod got the --no-ff delivery merge"   'grep -q "Deliver 1.15.0-alphalink2~rc1" < <(git log alphalink/master --oneline) && [ "$(git rev-list --count --merges alphalink/master -1)" = 1 ]'
chk "T30b annotated tag, ~ mangled to _"         '[ "$(git cat-file -t refs/tags/alphalink/1.15.0-alphalink2_rc1)" = tag ]'
chk "T30c stdout = the tag"                      '[ "$del_out" = alphalink/1.15.0-alphalink2_rc1 ]'
chk "T30d patch tag for the delivered branch"    '[ "$(git rev-parse refs/tags/alphalink/patches/1.15.0-alphalink2_rc1/feature/a)" = "$(git rev-parse alphalink/feature/a)" ]'
chk "T30e no patch tag for a branch not delivered" '! git rev-parse -q --verify refs/tags/alphalink/patches/1.15.0-alphalink2_rc1/feature/notmerged >/dev/null'
dup_rc=0; gitflow_deliver 1.15.0-alphalink2~rc1 >/dev/null 2>&1 || dup_rc=$?
chk "T30f same version again → rc 2"             "[ $dup_rc -eq 2 ]"
chk "T30g nothing new on develop → refused"      '! gitflow_deliver 1.15.0-alphalink3 >/dev/null 2>&1 && ! git rev-parse -q --verify refs/tags/alphalink/1.15.0-alphalink3 >/dev/null'
for bad in "1.0 beta" "v1.0" "1.0^" '1.0;rm' ""; do
  chk "T30h version '$bad' refused" "! gitflow_deliver '$bad' >/dev/null 2>&1"
done
chk "T30i mangle 2:1.2~rc1-1" '[ "$(_gitflow_dep14_mangle "2:1.2~rc1-1")" = "2%1.2_rc1-1" ]'
chk "T30j mangle 1...2."      '[ "$(_gitflow_dep14_mangle "1...2.")" = "1.#.#.2.#" ]'
chk "T30k mangle 1.lock"      '[ "$(_gitflow_dep14_mangle "1.lock")" = "1.#lock" ]'
cd "$WORK/vstd" || exit 1
chk "T30l standard repo → deliver refused" '! gitflow_deliver 1.0 >/dev/null 2>&1'
```

- [ ] **Step 2: Run to verify failure** — `make test suite=lib/gitflow-test.sh`, Expected FAIL in T30.

- [ ] **Step 3: Implement**

After `gitflow_finish`, add:

```bash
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

# gitflow_deliver <version> → vendor-fork delivery (lib/gitflow-vendor.md):
# merge <vendor>/develop --no-ff into the prod base, tag it <vendor>/<v>
# (annotated, DEP-14 mangled) and tag every patch branch the delivered commit
# contains <vendor>/patches/<v>/<type>/<name> (lightweight). Runs only on an
# explicit human signal, like finish. Pushes the prod merge like finish does
# (auto-push mode only) and never the tags (BDR-113): it prints the command.
# stdout: the delivery tag. rc 2 refused · rc 4 conflict · rc 1 git failure.
gitflow_deliver() {
  local ver="${1:-}" v="$GITFLOW_VENDOR" prod dev tagv br typ LC_ALL=C
  [ "$(gitflow_model)" = vendor ] || { echo "gitflow_deliver: not a vendor fork (no $v/develop) — a standard repo releases with /release-candidate" >&2; return 2; }
  case "$ver" in [0-9]*) ;; *) echo "gitflow_deliver: version '$ver' must start with a digit" >&2; return 2 ;; esac
  case "$ver" in *[!A-Za-z0-9.+~:-]*) echo "gitflow_deliver: version '$ver' — Debian version characters only (A-Z a-z 0-9 . + ~ : -)" >&2; return 2 ;; esac
  tagv="$(_gitflow_dep14_mangle "$ver")"
  git check-ref-format "refs/tags/$v/$tagv" || { echo "gitflow_deliver: '$v/$tagv' is not a valid tag name" >&2; return 2; }
  if git rev-parse -q --verify "refs/tags/$v/$tagv" >/dev/null; then echo "gitflow_deliver: tag $v/$tagv already exists" >&2; return 2; fi
  prod="$(_gitflow_vendor_prod)" || return 2
  dev="$v/develop"
  git rev-parse --verify -q "refs/heads/$prod" >/dev/null && git rev-parse --verify -q "refs/heads/$dev" >/dev/null \
    || { echo "gitflow_deliver: $prod and $dev must exist as local branches" >&2; return 2; }
  [ -n "$(git rev-list -n1 "refs/heads/$prod..refs/heads/$dev")" ] \
    || { echo "gitflow_deliver: $dev holds nothing new for $prod" >&2; return 2; }
  git checkout -q "$prod" || return 1
  _gitflow_sync_base
  git merge --no-ff -q -m "Deliver $ver" "refs/heads/$dev" \
    || { echo "gitflow: conflict merging $dev → $prod — git merge --abort, resolve on a branch, re-run deliver" >&2; return 4; }
  _gitflow_push_branch "$prod"
  git tag -a -m "$ver" "$v/$tagv" || return 1
  while IFS= read -r br; do
    br="${br#refs/heads/}"
    git merge-base --is-ancestor "refs/heads/$br" HEAD 2>/dev/null || continue
    typ="${br#"$v"/}"
    git tag "$v/patches/$tagv/$typ" "refs/heads/$br" || echo "gitflow: tag $v/patches/$tagv/$typ not created" >&2
  done < <(git for-each-ref --format='%(refname)' "refs/heads/$v/feature/" "refs/heads/$v/bugfix/" "refs/heads/$v/backport/")
  echo "gitflow: delivered $ver — push the tags by hand: git push origin refs/tags/$v/$tagv 'refs/tags/$v/patches/$tagv/*:refs/tags/$v/patches/$tagv/*'" >&2
  echo "$v/$tagv"
}
```

(`$typ` is `<type>/<name>`, so the patch tag is `alphalink/patches/<v>/<type>/<name>`.)

CLI: add `deliver)        gitflow_deliver "$@" ;;` after `finish)`, and `deliver <version>|` in the usage line after `finish|`.

- [ ] **Step 4: Run to verify it passes** — `make test suite=lib/gitflow-test.sh`, Expected `0 failed`.

- [ ] **Step 5: Commit**

```bash
git commit -m "feat(gitflow): vendor deliver with DEP-14 delivery and patch-state tags" -- lib/gitflow.sh lib/gitflow-test.sh
```

---

### Task 5: pre-commit and reference-transaction hooks (vendor + pack-refs)

**Files:**
- Modify: `lib/gitflow.sh` — `_gitflow_emit_pre_commit`, `_gitflow_emit_reference_transaction`
- Regenerate: `githooks/pre-commit`, `githooks/reference-transaction`, `.githooks/pre-commit`, `.githooks/reference-transaction`
- Test: `lib/gitflow-test.sh` (new sections T31, T32)

**Interfaces:**
- Consumes: `gitflow_protected_base`, `gitflow_install_hook`, `vendorrepo`, `GITFLOW_VENDOR`.
- Produces: emitted hooks whose verdicts mirror `gitflow_protected_base` in both models.

- [ ] **Step 1: Write the failing tests**

```bash
echo "T31 — vendor pre-commit: bases blocked with no allowlist, coherent with the lib"
vendorrepo vpc; git branch develop; git branch main; gitflow_install_hook
for br in alphalink/master alphalink/develop alphalink/upstream alphalink/feature/x alphalink/chore/c develop main master feature/x; do
  if gitflow_protected_base "$br"; then lib=protected; else lib=open; fi
  git checkout -q "$br" 2>/dev/null || git checkout -q -b "$br" 2>/dev/null
  printf 'x\n' >> up.txt; git add up.txt
  if .githooks/pre-commit 2>/dev/null; then hook=allow; else hook=block; fi
  git restore --staged up.txt 2>/dev/null || true; git checkout -q -- up.txt
  if { [ "$lib" = protected ] && [ "$hook" = block ]; } || { [ "$lib" = open ] && [ "$hook" = allow ]; }; then
    ok "T31a coherent($br): lib=$lib hook=$hook"
  else
    no "T31a DRIFT($br): lib=$lib hook=$hook"
  fi
done
git checkout -q alphalink/develop
mkdir -p .claude/memory; echo m > .claude/memory/x.md; git add .claude/memory/x.md
# shellcheck disable=SC2034
pc_out="$(.githooks/pre-commit 2>&1)"; pc_rc=$?
chk "T31b .claude/memory-only on alphalink/develop → blocked (no allowlist)" "[ $pc_rc -ne 0 ]"
chk "T31c message names the vendor base" "printf '%s\n' \"\$pc_out\" | grep -qx \"gitflow pre-commit: BLOCKED — direct commit on 'alphalink/develop' (vendor fork base).\""
git reset -q; rm -rf .claude
git config gitflow.protect false
printf 'x\n' >> up.txt; git add up.txt
chk "T31d gitflow.protect=false still opts out in a vendor fork" '.githooks/pre-commit 2>/dev/null'
git config --unset gitflow.protect; git reset -q --hard

echo "T32 — reference-transaction: pack-refs passes, real deletions stay blocked (both models)"
newrepo rtp; echo a>a; hookon; gitflow_init >/dev/null 2>&1
gitflow_start feature w >/dev/null 2>&1
chk "T32a pack-refs --all, loose main/develop → passes, bases kept" 'git pack-refs --all >/dev/null 2>&1 && git rev-parse --verify -q refs/heads/develop >/dev/null && git rev-parse --verify -q refs/heads/main >/dev/null'
git checkout -q develop; echo b >> a; git -c core.hooksPath=/dev/null commit -q -am b; git checkout -q feature/w
chk "T32b pack-refs again (packed + newer loose develop) → passes" 'git pack-refs --all >/dev/null 2>&1'
chk "T32c branch -D packed develop → blocked"    '! git branch -D develop >/dev/null 2>&1 && git rev-parse --verify -q refs/heads/develop >/dev/null'
oid="$(git rev-parse develop)"
chk "T32d update-ref -d develop <its oid> (packed) → blocked" "! git update-ref -d refs/heads/develop $oid >/dev/null 2>&1 && git rev-parse --verify -q refs/heads/develop >/dev/null"
chk "T32e rename packed develop → blocked"       '! git branch -m develop dev2 >/dev/null 2>&1 && git rev-parse --verify -q refs/heads/develop >/dev/null'
chk "T32f gc (runs pack-refs) → passes"          'git gc -q >/dev/null 2>&1 && git rev-parse --verify -q refs/heads/develop >/dev/null'
vendorrepo vrt; git branch develop; gitflow_install_hook
git checkout -q -b alphalink/feature/w alphalink/upstream
chk "T32g vendor: legacy develop deletable"      'git branch -D develop >/dev/null 2>&1 && ! git rev-parse --verify -q refs/heads/develop >/dev/null'
chk "T32h vendor: alphalink/develop delete blocked" '! git branch -D alphalink/develop >/dev/null 2>&1 && git rev-parse --verify -q refs/heads/alphalink/develop >/dev/null'
chk "T32i vendor: alphalink/upstream delete blocked" '! git branch -D alphalink/upstream >/dev/null 2>&1'
chk "T32j vendor: update-ref -d alphalink/master blocked" '! git update-ref -d refs/heads/alphalink/master >/dev/null 2>&1'
chk "T32k vendor: pack-refs passes"               'git pack-refs --all >/dev/null 2>&1'
chk "T32l vendor: packed alphalink/develop branch -D blocked" '! git branch -D alphalink/develop >/dev/null 2>&1 && git rev-parse --verify -q refs/heads/alphalink/develop >/dev/null'
newrepo vmig; echo a>a; hookon; gitflow_init >/dev/null 2>&1
git branch alphalink/main main; git branch alphalink/develop develop; git branch alphalink/upstream main
git checkout -q alphalink/develop
chk "T32m migration: once alphalink/develop exists, old develop and main delete" 'git branch -D develop >/dev/null 2>&1 && git branch -D main >/dev/null 2>&1'
newrepo stdal; echo a>a; hookon; gitflow_init >/dev/null 2>&1; git branch alphalink/master
chk "T32n standard repo: alphalink/master is not a base, deletable" 'git branch -D alphalink/master >/dev/null 2>&1'
_gitflow_emit_reference_transaction > "$WORK/rt.sh"; _gitflow_emit_pre_commit > "$WORK/pcv.sh"
if command -v shellcheck >/dev/null 2>&1; then
  chk "T32o emitted reference-transaction and pre-commit are POSIX-clean" "shellcheck -s sh \"$WORK/rt.sh\" \"$WORK/pcv.sh\""
else
  ok "T32o skipped (no shellcheck)"
fi
```

- [ ] **Step 2: Run to verify failure** — `make test suite=lib/gitflow-test.sh`. Expected FAIL: T31 drift on alphalink bases, T32a/T32b/T32f (pack-refs blocked), T32g/T32m.

- [ ] **Step 3: Implement the emitters**

In `_gitflow_emit_pre_commit`, replace the block

```
case "\$br" in
  $GITFLOW_MAIN|$GITFLOW_DEVELOP) ;;                        # protected — keep checking
  *) exit 0 ;;                                              # working branch — allow
esac
```

with:

```
# Vendor fork (lib/gitflow-vendor.md): the ref $GITFLOW_VENDOR/develop exists, local or
# remote-tracking. Its bases take NO allowlist (anything committed on them is
# exported as a patch); main/develop/master are upstream or legacy names there.
# Detection failure → both sets stay protected (fail closed).
m=\$(git for-each-ref --count=1 --format=x "refs/heads/$GITFLOW_VENDOR/develop" "refs/remotes/*/$GITFLOW_VENDOR/develop" 2>/dev/null) || m=error
case "\$m:\$br" in
  x:$GITFLOW_VENDOR/master|x:$GITFLOW_VENDOR/main|x:$GITFLOW_VENDOR/develop|x:$GITFLOW_VENDOR/upstream)
    echo "gitflow pre-commit: BLOCKED — direct commit on '\$br' (vendor fork base)." >&2
    echo "  Commit on a patch branch (gitflow.sh start feature|bugfix|backport <name>) or a chore, then finish (lib/gitflow-vendor.md)." >&2
    exit 1 ;;
  x:*) exit 0 ;;
  error:$GITFLOW_VENDOR/master|error:$GITFLOW_VENDOR/main|error:$GITFLOW_VENDOR/develop|error:$GITFLOW_VENDOR/upstream)
    echo "gitflow pre-commit: BLOCKED — cannot tell whether this repo is a vendor fork; '\$br' is a base there." >&2
    exit 1 ;;
esac

case "\$br" in
  $GITFLOW_MAIN|$GITFLOW_DEVELOP) ;;                        # protected — keep checking
  *) exit 0 ;;                                              # working branch — allow
esac
```

Replace the whole `_gitflow_emit_reference_transaction` function with:

```bash
# Emit the reference-transaction hook: vetoes the deletion of a protected base
# at the ref layer, whatever issued it — branch -d/-D, update-ref -d, a rename
# (which deletes the old name), a script, a sub-agent. Names inlined like the
# pre-commit's (the hook runs with no access to this lib; drift caught by T19).
# Vendor fork (lib/gitflow-vendor.md): the bases are <vendor>/{master,main,
# develop,upstream} and main/develop are not. pack-refs prunes each loose ref
# with `<oid> 0…0 <ref>` once packed-refs holds `<oid> <ref>`: not a deletion
# (a real deletion of a packed ref always carries a `0…0 0…0` line too; probe
# on git 2.56, 2026-11-30). Only the `prepared` call can veto.
_gitflow_emit_reference_transaction() {
cat <<HOOK
#!/bin/sh
# gitflow reference-transaction — generated by gitflow_init. Do not hand-edit.
# Refuses deleting (or renaming) a protected base, whatever the command:
# $GITFLOW_MAIN / $GITFLOW_DEVELOP, or in a vendor fork $GITFLOW_VENDOR/{master,main,develop,upstream}.
# Mirrors gitflow_protected_base (lib/gitflow.sh). A loose ref pruned by
# pack-refs after packing (same value already in packed-refs) passes.
[ "\$1" = prepared ] || exit 0
m=
while read -r old new ref; do
  case "\$new" in *[!0]*) continue ;; esac     # new value not all-zeros → an update, not a deletion
  case "\$ref" in
    refs/heads/$GITFLOW_MAIN|refs/heads/$GITFLOW_DEVELOP) ;;
    refs/heads/$GITFLOW_VENDOR/master|refs/heads/$GITFLOW_VENDOR/main|refs/heads/$GITFLOW_VENDOR/develop|refs/heads/$GITFLOW_VENDOR/upstream) ;;
    *) continue ;;
  esac
  # Per-repo opt-out (a foreign clone): git config gitflow.protect false
  [ "\$(git config --bool --default true gitflow.protect)" = false ] && exit 0
  case "\$old" in
    *[!0]*) gd=\$(git rev-parse --git-common-dir 2>/dev/null) \\
              && grep -qxF "\$old \$ref" "\$gd/packed-refs" 2>/dev/null && continue ;;
  esac
  if [ -z "\$m" ]; then
    m=\$(git for-each-ref --count=1 --format=x "refs/heads/$GITFLOW_VENDOR/develop" "refs/remotes/*/$GITFLOW_VENDOR/develop" 2>/dev/null) || m=error
    [ -n "\$m" ] || m=standard
  fi
  case "\$m:\$ref" in
    x:refs/heads/$GITFLOW_MAIN|x:refs/heads/$GITFLOW_DEVELOP) continue ;;   # vendor fork: upstream/legacy names
    standard:refs/heads/$GITFLOW_VENDOR/*) continue ;;                     # standard repo: not a base
  esac
  echo "gitflow reference-transaction: BLOCKED — deleting '\$ref', a protected base." >&2
  echo "  Bases are never deleted or renamed. A merged working branch: gitflow.sh delete <branch> (vendor fork: lib/gitflow-vendor.md)" >&2
  exit 1
done
exit 0
HOOK
}
```

- [ ] **Step 4: Run to verify the new tests pass, T19 now red**

Run: `make test suite=lib/gitflow-test.sh`
Expected: T26-T32 ok; T19a/T19e/T19d (pre-commit, reference-transaction) FAIL — the installed copies lag the emitter.

- [ ] **Step 5: Regenerate the installed copies (LRN-200: emit-hook only)**

```bash
for h in pre-commit reference-transaction; do
  bash lib/gitflow.sh emit-hook "$h" > "githooks/$h"
  bash lib/gitflow.sh emit-hook "$h" > ".githooks/$h"
done
```

Run: `make test suite=lib/gitflow-test.sh` — Expected `0 failed`.
Then a live check in this repo (its global hooks are now the new ones): `git pack-refs --all` → exits 0 with no "BLOCKED" line.

- [ ] **Step 6: Commit**

```bash
git commit -m "fix(gitflow): vendor bases in pre-commit and ref veto; pack-refs no longer blocked" -- lib/gitflow.sh lib/gitflow-test.sh githooks/pre-commit githooks/reference-transaction .githooks/pre-commit .githooks/reference-transaction
```

---

### Task 6: prepare-commit-msg hook (trailer)

**Files:**
- Modify: `lib/gitflow.sh` — `GITFLOW_HOOKS` (line ≈30), add `_gitflow_emit_prepare_commit_msg`, `_gitflow_emit_hook` dispatch, `gitflow_global_hooks` comment ("three hooks" → "the hooks")
- Create: `githooks/prepare-commit-msg`, `.githooks/prepare-commit-msg` (generated, mode 755)
- Test: `lib/gitflow-test.sh` — T19 (add T19f), T23k lock, new section T33

**Interfaces:**
- Consumes: `GITFLOW_VENDOR`, `GITFLOW_VENDOR_TRAILER`, `gitflow_install_hook`, `vendorrepo`.
- Produces: `GITFLOW_HOOKS=(pre-commit post-commit post-merge reference-transaction prepare-commit-msg)`.

- [ ] **Step 1: Write / update the failing tests**

Change the T23k lock to:

```bash
chk "T23k CLI: hooks verb lists the five hooks" \
    '[ "$(bash "$HERE/gitflow.sh" hooks | tr "\n" " ")" = "pre-commit post-commit post-merge reference-transaction prepare-commit-msg " ]'
```

In T19, after the T19e line add:

```bash
  chk "T19f prepare-commit-msg installed == emitted" 'diff -q <(_gitflow_emit_prepare_commit_msg) "$HERE/../.githooks/prepare-commit-msg" >/dev/null'
```

Append before the RESULT lines:

```bash
echo "T33 — prepare-commit-msg: Alphalink trailer on vendor patch branches only"
vendorrepo vtr; gitflow_install_hook
git checkout -q -b alphalink/feature/ppp_proxy alphalink/upstream
echo a>t1; git add t1; git commit -q -m t1
chk "T33a trailer added" '[ "$(git log -1 --format="%(trailers:key=Alphalink,valueonly,separator=%x2C)")" = feature/ppp_proxy ]'
echo b>t2; git add t2; git commit -q -m t2 -m "$(printf 'Alphalink: feature/other\nSigned-off-by: A <a@b>')"
chk "T33b wrong trailer replaced, never duplicated, other trailer kept" \
    '[ "$(git log -1 --format=%B | grep -c "^Alphalink:")" = 1 ] && git log -1 --format=%B | grep -qx "Alphalink: feature/ppp_proxy" && git log -1 --format=%B | grep -q "^Signed-off-by: A"'
git commit -q --amend --no-edit
chk "T33c amend keeps exactly one trailer" '[ "$(git log -1 --format=%B | grep -c "^Alphalink:")" = 1 ]'
git checkout -q -b alphalink/backport/fix1 alphalink/upstream; echo c>t5; git add t5; git commit -q -m t5
chk "T33d backport branch → backport/fix1" '[ "$(git log -1 --format="%(trailers:key=Alphalink,valueonly,separator=%x2C)")" = backport/fix1 ]'
git checkout -q -b alphalink/chore/c alphalink/develop; echo c>t3; git add t3; git commit -q -m t3
chk "T33e no trailer on a chore" '! git log -1 --format=%B | grep -q "^Alphalink:"'
git checkout -q -b side alphalink/feature/ppp_proxy; echo s>t6; git add t6; git commit -q -m side
git checkout -q alphalink/feature/ppp_proxy; git merge -q --no-ff -m "merge side" side
chk "T33f merge commit: no trailer" '! git log -1 --format=%B | grep -q "^Alphalink:"'
git checkout -q --detach; echo d>t4; git add t4
chk "T33g detached HEAD: commit ok, no trailer" 'git commit -q -m t4 && ! git log -1 --format=%B | grep -q "^Alphalink:"'
git checkout -q -b "alphalink/feature/bad@name" alphalink/upstream; echo e>t7; git add t7
chk "T33h unsafe name: commit ok, no trailer" 'git commit -q -m t7 && ! git log -1 --format=%B | grep -q "^Alphalink:"'
newrepo vtrstd; echo a>a; git add a; git commit -q -m a; git branch develop; gitflow_install_hook
git checkout -q -b alphalink/feature/x; echo f>f; git add f; git commit -q -m f
chk "T33i standard repo: no trailer" '! git log -1 --format=%B | grep -q "^Alphalink:"'
_gitflow_emit_prepare_commit_msg > "$WORK/pcm.sh"
if command -v shellcheck >/dev/null 2>&1; then
  chk "T33j emitted prepare-commit-msg is POSIX-clean" "shellcheck -s sh \"$WORK/pcm.sh\""
else
  ok "T33j skipped (no shellcheck)"
fi
```

- [ ] **Step 2: Run to verify failure** — `make test suite=lib/gitflow-test.sh`. Expected FAIL: T23k, T19f, T33.

- [ ] **Step 3: Implement**

`GITFLOW_HOOKS=(pre-commit post-commit post-merge reference-transaction prepare-commit-msg)`.

Add after `_gitflow_emit_reference_transaction`:

```bash
# Emit the prepare-commit-msg hook (vendor fork, lib/gitflow-vendor.md): on
# <vendor>/(feature|bugfix|backport)/<name>, add or replace the trailer
# "<Trailer>: <type>/<name>" that marks every patch commit (the fork's build
# refuses a patch without it). Never fails a commit; does nothing in a standard
# repo, on merges and squashes, or on a detached HEAD (rebase picks).
_gitflow_emit_prepare_commit_msg() {
cat <<HOOK
#!/bin/sh
# gitflow prepare-commit-msg — generated by gitflow_init. Do not hand-edit.
# Vendor fork: on $GITFLOW_VENDOR/(feature|bugfix|backport)/<name>, add or replace the
# trailer "$GITFLOW_VENDOR_TRAILER: <type>/<name>". Never fails a commit.
case "\${2:-}" in ''|message|template|commit) ;; *) exit 0 ;; esac
br=\$(git symbolic-ref --short -q HEAD 2>/dev/null) || exit 0
case "\$br" in
  $GITFLOW_VENDOR/feature/*|$GITFLOW_VENDOR/bugfix/*|$GITFLOW_VENDOR/backport/*) ;;
  *) exit 0 ;;
esac
v=\${br#$GITFLOW_VENDOR/}
LC_ALL=C
case "\${v#*/}" in ''|*[!A-Za-z0-9._-]*) exit 0 ;; esac
[ -n "\$(git for-each-ref --count=1 --format=x "refs/heads/$GITFLOW_VENDOR/develop" "refs/remotes/*/$GITFLOW_VENDOR/develop" 2>/dev/null)" ] || exit 0
git interpret-trailers --in-place --if-exists replace --trailer "$GITFLOW_VENDOR_TRAILER: \$v" "\$1" 2>/dev/null || true
exit 0
HOOK
}
```

In `_gitflow_emit_hook` add `    prepare-commit-msg) _gitflow_emit_prepare_commit_msg ;;` before `*) return 2 ;;`.
In the `gitflow_global_hooks` comment, replace "write the three hooks into <dir>" with "write the hooks (GITFLOW_HOOKS) into <dir>".

- [ ] **Step 4: Generate the new installed copies**

```bash
bash lib/gitflow.sh emit-hook prepare-commit-msg > githooks/prepare-commit-msg
bash lib/gitflow.sh emit-hook prepare-commit-msg > .githooks/prepare-commit-msg
chmod 755 githooks/prepare-commit-msg .githooks/prepare-commit-msg
```

Run: `make test suite=lib/gitflow-test.sh` — Expected `0 failed`.

- [ ] **Step 5: Commit**

```bash
git add githooks/prepare-commit-msg .githooks/prepare-commit-msg
git commit -m "feat(gitflow): prepare-commit-msg writes the vendor trailer" -- lib/gitflow.sh lib/gitflow-test.sh githooks/prepare-commit-msg .githooks/prepare-commit-msg
```

---

### Task 7: Doctrine, citers and full suite

**Files:**
- Create: `lib/gitflow-vendor.md`
- Modify: `CLAUDE.global.md:169-214`, `lib/gitflow-aiguillage.md`, `lib/capitalize-commit.md` (§ WHEN TO RUN), `skills/capitalize/SKILL.md` (§ Gitflow aiguillage, STEP 5C), `skills/gitflow/SKILL.md` (Operations, failure table), `ARCHITECTURE.md:24`, `templates/settings/SETTINGS.md:170`
- Test: `make test` (all suites, incl. doctrine-citers census, portability census, review guards G5, doctor drift)

**Interfaces:**
- Consumes: CLI verbs `model`, `deliver`, `init --vendor` (Tasks 1-4); five hooks (Task 6).

- [ ] **Step 1: Create `lib/gitflow-vendor.md`** with exactly this content:

```markdown
# Gitflow vendor fork — alphalink/* convention

An Alphalink fork of an external project (accel-ppp, FRR, ifupdown2…) keeps
upstream's tree and branch names and puts everything Alphalink under one ref
namespace, `alphalink/` (DEP-14 vendor namespace). `lib/gitflow.sh` and the
hooks switch to this convention by themselves in such a repo; everywhere else,
a personal fork of a standard Alphalink repo included, the standard gitflow of
CLAUDE.md applies unchanged.

## Detection

A repo is a vendor fork iff the ref `alphalink/develop` exists, as a local
branch or a remote-tracking copy. No config key. Skills read it with
`bash ~/.claude/lib/gitflow.sh model` (`vendor` | `standard`).

## Refs

| Ref | Role |
|---|---|
| `alphalink/master` or `alphalink/main` | production, named like upstream's default branch (protected) |
| `alphalink/develop` | integration (protected) |
| `alphalink/upstream` | upstream base in use, moved at each bump (protected) |
| `alphalink/feature/*`, `alphalink/bugfix/*`, `alphalink/backport/*` | permanent patch branches, forked from `alphalink/upstream`, never deleted |
| `alphalink/release/<v>` | upstream bump preparation |
| `alphalink/chore/*` | maintenance off `alphalink/develop` |
| `alphalink/archived/*`, `alphalink/deprecated/*` | history |
| tag `alphalink/<version>` | delivery (annotated; `~`→`_`, `:`→`%`, DEP-14) |
| tags `alphalink/patches/<version>/<type>/<name>` | state of each patch branch in that delivery |

`main`, `master`, `develop` are upstream's or legacy names there: not protected.

## Operations

- `gitflow.sh init --vendor`: on upstream's `master` or `main`, creates the
  three bases at HEAD; no file, no commit. Standard `init` refuses a vendor fork.
- `gitflow.sh start feature|bugfix|backport <name>` → `alphalink/<type>/<name>`
  off `alphalink/upstream`; `start chore <name>` off `alphalink/develop`; no hotfix
  (urgent fix = bugfix branch, then deliver).
- `gitflow.sh finish` (explicit human signal): a patch branch merges `--no-ff`
  into `alphalink/develop` and every open `alphalink/release/*` already on
  `alphalink/upstream`, and is kept; a chore merges into `alphalink/develop` and
  is deleted; a release is refused (upstream bump = the project runbook).
- `gitflow.sh deliver <version>` (explicit human signal): merges
  `alphalink/develop` into prod, tags the delivery and the patch branches it
  contains. Pushes no tag: the user runs the printed `! git push`.
- `delete` refuses a patch branch (rc 7): archive it by hand under
  `alphalink/archived/`.

## Hooks

- pre-commit: no direct commit on the three bases, no allowlist (anything
  committed there is exported as a patch).
- reference-transaction: the bases are never deleted or renamed; legacy
  `develop`/`main` are.
- prepare-commit-msg: on a patch branch, writes `Alphalink: <type>/<name>`.

## Rules for Claude

- `origin` must be the Alphalink repo: the push hooks push to `origin`.
- Claude's memory (`.claude/`) is never committed in a vendor fork: it would be
  exported as a patch. Registries stay local and untracked.
- Migrating an existing fork: create the `alphalink/*` names at the old
  commits first (the repo becomes a vendor fork), then delete the old names.
  Never `git branch -m` (the old name is a base until `alphalink/develop` exists).
- Skills other than the aiguillage, capitalize and gitflow do not know this
  convention: in a migrated fork they find no `develop` and skip branch work.
```

- [ ] **Step 2: Edit `CLAUDE.global.md`** (must stay ≤ 320 lines, BDR-062):

Replace

```
open release; prod incidents only, a small fix on develop is a `bugfix`).
`master` → `main` everywhere.
```

with

```
open release; prod incidents only, a small fix on develop is a `bugfix`).
`master` → `main` everywhere, except a vendor fork (`alphalink/*` refs,
upstream's prod name): lib/gitflow-vendor.md.
```

Replace

```
Deterministic backstops behind the doctrine: the pre-commit hook (blocks
code commits on main/develop; exempts the
`.claude/{memory,tasks,audits,deploy}/` allowlist, `.githooks/`, merges,
the root commit), Gitea branch protection on both, and never
`--no-verify`.
```

with

```
Backstops: the pre-commit hook (blocks code commits on main/develop;
exempts the `.claude/{memory,tasks,audits,deploy}/` allowlist,
`.githooks/`, merges, the root commit), Gitea branch protection on both,
never `--no-verify`.
```

Replace `The four hooks run in every repo` with `The five hooks run in every repo`.
Check: `wc -l < CLAUDE.global.md` → 320 or less.

- [ ] **Step 3: Edit `lib/gitflow-aiguillage.md`** — append at the end:

```markdown

## Vendor fork (`gitflow.sh model` prints `vendor`, lib/gitflow-vendor.md)

The check and the `start` call are the same; the lib maps them. Protected
bases are `alphalink/master|main`, `alphalink/develop`, `alphalink/upstream`;
`start feature|bugfix <name>` creates `alphalink/<type>/<name>` off
`alphalink/upstream`. `/hotfix` starts a `bugfix` (no hotfix in a vendor
fork). The `chore` rows (memory/doc skills) make NO commit in a vendor fork:
Claude's memory stays local, so they skip the aiguillage and the finish.
```

- [ ] **Step 4: Edit `lib/capitalize-commit.md`** — at the end of § WHEN TO RUN (after the paragraph ending "tune it there."), add:

```markdown

Vendor fork (`bash ~/.claude/lib/gitflow.sh model` prints `vendor`,
lib/gitflow-vendor.md): commit NOTHING. The registries stay local and
untracked (a `.claude/` commit would be exported as a patch). Report
`memory kept local (vendor fork)` instead of a commit hash.
```

- [ ] **Step 5: Edit `skills/capitalize/SKILL.md`** — in § Gitflow aiguillage, right after the line ending `finish is STEP 5C's job, after the commit, and only for a branch THIS run created.`, add a blank line and:

```markdown
Vendor fork (`bash "$HOME/.claude/lib/gitflow.sh" model` prints `vendor`):
skip the aiguillage, STEP 5B's commit and STEP 5C entirely — the registries
are written and stay local (lib/capitalize-commit.md).
```

In STEP 5C, replace `on `--no-push`, on a WORKING branch, or when STEP 5B returned rc 3.` with `on `--no-push`, on a WORKING branch, in a vendor fork, or when STEP 5B returned rc 3.`

- [ ] **Step 6: Edit `skills/gitflow/SKILL.md`**

In the Operations block add three lines after the `push-mode` line:

```
bash ~/.claude/lib/gitflow.sh model               # vendor | standard — vendor fork = ref alphalink/develop exists (lib/gitflow-vendor.md)
bash ~/.claude/lib/gitflow.sh init --vendor       # turn a clone of an external project into an alphalink/* vendor fork
bash ~/.claude/lib/gitflow.sh deliver <version>   # vendor fork: develop → prod + tags — HUMAN-GATED like finish
```

After the finish table add:

```markdown
A vendor fork (lib/gitflow-vendor.md) uses the `alphalink/*` names: patch
branches merge into `alphalink/develop` (and an open bump release on the same
upstream base) and are KEPT; a chore merges and is deleted; a release is the
upstream-bump runbook, never `finish`; `deliver <version>` merges develop into
prod and tags. `deliver` runs only on the same explicit human signal as `finish`.
```

In the failure-modes table add two rows:

```
| `delete`/`finish` rc=7 — vendor patch branch | Permanent by design: never deleted. Archive by hand under `alphalink/archived/` if the user asks |
| `finish`/`start`/`deliver` rc=2 in a vendor fork — "does not descend from alphalink/upstream", "upstream bump", "nothing new", "version …" | Report the message verbatim; a bump follows the project runbook, a branch off the wrong base is rebased by the user |
```

- [ ] **Step 7: Edit `ARCHITECTURE.md:24` and `templates/settings/SETTINGS.md:170`**

ARCHITECTURE.md: `(pre-commit, post-commit, post-merge, reference-transaction)` → `(pre-commit, post-commit, post-merge, reference-transaction, prepare-commit-msg)`.

SETTINGS.md: replace
```
fourth hook, `reference-transaction`, vetoes any deletion or rename of
`main`/`develop` at the ref layer. The hooks
```
with
```
fourth hook, `reference-transaction`, vetoes any deletion or rename of
`main`/`develop` at the ref layer (in a vendor fork the `alphalink/*` bases,
lib/gitflow-vendor.md); a fifth, `prepare-commit-msg`, writes the vendor
trailer. The hooks
```

- [ ] **Step 8: Sweep for stale citers (LRN-164, LRN-169)**

Run: `git grep -n -e 'four hooks' -e 'three hooks' -e 'fourth hook' -- ':!docs/superpowers' ':!CHANGELOG.md' ':!MIGRATION.md'`
Expected: only the SETTINGS.md "fourth hook" sentence just edited (it now also names the fifth). Fix any other hit in the same commit.

- [ ] **Step 9: Run the whole suite**

Run: `make test`
Expected: every suite green (gitflow, doctrine-citers, portability-census, review-guards G5, precommit-failclosed, session-digest, push-guard). A red doctrine-citers line names a citation to fix; fix it and re-run.

- [ ] **Step 10: Commit**

```bash
git add lib/gitflow-vendor.md
git commit -m "docs(gitflow): vendor-fork convention and citers" -- lib/gitflow-vendor.md CLAUDE.global.md lib/gitflow-aiguillage.md lib/capitalize-commit.md skills/capitalize/SKILL.md skills/gitflow/SKILL.md ARCHITECTURE.md templates/settings/SETTINGS.md
```

---

## Out of scope (user side, named in the final report)

- `settings.json` (user-maintained, uncommitted change): an `ask` rule on `bash *gitflow.sh deliver*`; the classifier prose naming four hooks and only main/develop as bases.
- GitLab/Gitea protection of the `alphalink/*` bases per repo.
- Upstream-bump automation; the other ~30 skills (decision (a)).
