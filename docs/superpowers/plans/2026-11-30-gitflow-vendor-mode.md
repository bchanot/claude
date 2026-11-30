# Gitflow Vendor-Fork Mode Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Teach `lib/gitflow.sh` and its generated git hooks an `alphalink/*` vendor-fork convention, detected by the ref `alphalink/develop`, while leaving standard repos unchanged, and fix the reference-transaction false positive on `git pack-refs`.

**Architecture:** One detection predicate (`gitflow_model`) plus a local-marker predicate (`_gitflow_vendor_local`) drive the lib through two resolvers (`_gitflow_main`, `_gitflow_develop`); vendor-only paths live in dedicated functions (`_gitflow_finish_vendor`, `_gitflow_init_vendor`, `gitflow_deliver`). The hooks are POSIX sh with no lib access: each inlines the same detection at runtime. A new `commit-msg` hook writes the `Alphalink: <type>/<name>` trailer after the editor has run. The installed hook copies are regenerated only in the last task, after every test is green, through a checked temp directory.

**Tech Stack:** bash (lib, tests), POSIX sh (hooks; `/bin/dash` present on this Mac and on the Debian 12 builders), git ≥ 2.39 (builders) / 2.56 (this Mac), shellcheck.

**Spec:** `docs/superpowers/specs/2026-11-30-gitflow-vendor-mode-design.md` (read it before Task 1). Contract: `.claude/tasks/contracts/2026-11-30-gitflow-vendor-mode-1339.md`.

## Global Constraints

- Standard mode behaviour is unchanged: every existing test in `lib/gitflow-test.sh` keeps passing, except the T23k hook-list lock and the T19 drift checks, which Task 6 and Task 8 update.
- Vendor name `alphalink`, trailer key `Alphalink`: constants `GITFLOW_VENDOR`, `GITFLOW_VENDOR_TRAILER`; no new `gitflow.*` config key (BDR-111, BDR-112).
- Vendor bases: `alphalink/master` or `alphalink/main` (prod), `alphalink/develop`, `alphalink/upstream`.
- Upstream's `main`/`develop` lose their protection only when `alphalink/develop` exists as a LOCAL branch; a vendor marker seen only on a remote keeps both base sets protected (fail closed).
- Patch-branch and version names are allowlisted whole-string under `LC_ALL=C` before any use: name `^[A-Za-z0-9._-]+$`, version `^[0-9][A-Za-z0-9.+~:-]*$` (LRN-121, LRN-198).
- Hooks: POSIX `#!/bin/sh`, `shellcheck -s sh` clean (no info-level finding either), BSD+GNU portable (BDR-110); the commit-msg hook never fails a commit.
- `~/.claude/lib` and `~/.claude/githooks` are symlinks into this working tree: the lib is live for every Claude session as soon as it is saved, the hooks for every repo of the machine as soon as `githooks/` is written. So: Tasks 1-7 never write `githooks/` or `.githooks/`; only Task 8 does, through a temp dir checked with `sh -n`, `dash -n`, `shellcheck -s sh` and a non-empty test (LRN-114, LRN-200: never `install-hook` / `global-hooks` here).
- Between Task 5 and Task 8 the T19 installed-copy checks of `lib/gitflow-test.sh` are expected red (installed copies lag the emitters); every other check must be green at the end of each task.
- Foreign-code style (BDR-124): gitflow.sh's own style — a comment block above each function, inline helpers, long lines allowed, `local` declarations, rc codes documented in comments. Read the repo model once per public function into a `local model` where it is used more than once.
- Tests run only through `make test suite=lib/gitflow-test.sh` (one suite), `make test suite=lib/tests/doctrine-citers.test.sh`, and `make test` (all, Task 8).
- `settings.json` has an unrelated uncommitted change, `.active-profile` is untracked: never stage or edit them.
- Commit with explicit paths only (`git commit -- <paths>`), never `git add -A`.

## Review Focus

1. A fresh clone of a vendor fork (`origin/alphalink/develop` only): detection says vendor, `start` names the missing local base, and main/develop stay protected until the local marker exists (T26c, T27p, T28q, T31e, T32q).
2. A remote named `alphalink` makes `alphalink/<base>` DWIM-resolve to a remote-tracking ref: lib checks use `refs/heads/...` (T28r plants the trap on the probed base).
3. `git gc` / `git pack-refs` pass in both models while `branch -D`, `update-ref -d <oid>` and `branch -m` of a packed base stay blocked; the lock-file discriminator holds even if a git version drops the nested `0…0 0…0` line (T32a-T32f).
4. An editor commit on a patch branch: subject typed on line 1 gets the trailer in the trailer block; an empty message still aborts (T33a, T33b).
5. A message already carrying one or two `Alphalink:` lines ends with exactly one, other trailers kept (T33c, T33d).

---

### Task 1: Vendor detection, resolvers and predicates

**Files:**
- Modify: `lib/gitflow.sh:16-64` (constants, predicates), `lib/gitflow.sh:634-658` (CLI)
- Test: `lib/gitflow-test.sh` (helpers after line 24; new sections T26, T27 before the RESULT lines)

**Interfaces:**
- Produces: `GITFLOW_VENDOR`, `GITFLOW_VENDOR_TRAILER`; `gitflow_model` → stdout `vendor|standard`, rc 0; `_gitflow_vendor_local` → rc 0 iff local `alphalink/develop`; `_gitflow_vendor_prod` → stdout `alphalink/master|alphalink/main`, rc 3 when neither or both; `_gitflow_main`, `_gitflow_develop` → base name for the repo's model; `gitflow_branch_type` gains `backport` and `upstream` (vendor); `gitflow_protected_base`, `gitflow_base_for` vendor-aware; CLI verb `model`; test helpers `vendorrepo <dir> [master|main]` and `HOOKSH`.

- [ ] **Step 1: Write the failing tests**

In `lib/gitflow-test.sh`, right after the `hookon()` line (line 24), add:

```bash
# vendorrepo <name> [prod] → upstream history on <prod> (default master) plus the
# three vendor bases at HEAD and one extra commit on alphalink/develop, so a
# branch forked from alphalink/upstream is NOT a descendant of develop. Hooks off.
vendorrepo() { local p="${2:-master}"; newrepo "$1"; git symbolic-ref HEAD "refs/heads/$p"; \
               echo up > up.txt; git add up.txt; git commit -q -m "upstream 1"; \
               git branch "alphalink/$p"; git branch alphalink/develop; git branch alphalink/upstream; \
               git checkout -q alphalink/develop; echo d > dev.txt; git add dev.txt; git commit -q -m "dev 1"; \
               git checkout -q "$p"; }
# Run emitted hooks through dash when present (the Debian builders' /bin/sh).
HOOKSH="$(command -v dash || echo sh)"
# packs_clean <cmd> <branch>... → run `git <cmd>` (pack-refs --all or gc -q): it
# must succeed, print no BLOCKED, and leave no loose copy of the named branches
# (a vetoed prune still exits 0 and keeps the loose file — the real symptom).
packs_clean() { local cmd="$1" out b gd; shift; gd="$(git rev-parse --git-dir)"
                if [ "$cmd" = gc ]; then out="$(git gc -q 2>&1)" || return 1; else out="$(git pack-refs --all 2>&1)" || return 1; fi
                if printf '%s' "$out" | grep -q BLOCKED; then return 1; fi
                for b in "$@"; do [ ! -e "$gd/refs/heads/$b" ] || return 1; done; }
```

Then, just before the final `echo` / `echo "==== RESULT` lines, add:

```bash
echo "T26 — vendor model detection (ref alphalink/develop, local or remote-tracking)"
newrepo vstd; echo a>a; git add a; git commit -q -m a; git branch develop
chk "T26a standard repo (develop, no alphalink/develop) → standard" '[ "$(gitflow_model)" = standard ]'
vendorrepo vdet
chk "T26b local alphalink/develop → vendor" '[ "$(gitflow_model)" = vendor ] && _gitflow_vendor_local'
newrepo vremote; echo a>a; git add a; git commit -q -m a
git update-ref refs/remotes/origin/alphalink/develop HEAD
git update-ref refs/remotes/origin/alphalink/master HEAD
chk "T26c remote-tracking alphalink/develop only → vendor, no local marker" '[ "$(gitflow_model)" = vendor ] && ! _gitflow_vendor_local'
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
chk "T27g local marker: develop main master and a patch branch are open" \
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
chk "T27p remote-only marker: develop and main stay protected" 'gitflow_protected_base develop && gitflow_protected_base main && gitflow_protected_base alphalink/develop'
cd "$WORK/vstd" || exit 1
chk "T27o standard resolvers unchanged" '[ "$(_gitflow_main) $(_gitflow_develop)" = "main develop" ]'
```

- [ ] **Step 2: Run the suite to verify the new tests fail**

Run: `make test suite=lib/gitflow-test.sh`
Expected: FAIL lines in T26/T27 (`gitflow_model: command not found`); T1-T25 ok.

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
```

In the CLI `case` add after `type) ...;;`:

```bash
    model)          gitflow_model ;;
```

and in the usage line add `model|` right after `{type|`.

- [ ] **Step 4: Run the suite to verify it passes**

Run: `make test suite=lib/gitflow-test.sh` — Expected: `0 failed`.

- [ ] **Step 5: Commit**

```bash
git commit -m "feat(gitflow): vendor-fork detection and predicates" -- lib/gitflow.sh lib/gitflow-test.sh
```

---

### Task 2: Vendor start / finish / delete

**Files:**
- Modify: `lib/gitflow.sh` — `gitflow_start`, `gitflow_merged_into_base`, `_gitflow_delete_remote`, `_gitflow_checkout_containing_base`, `gitflow_delete`, `gitflow_finish`; add `_gitflow_finish_vendor`
- Test: `lib/gitflow-test.sh` (new section T28)

**Interfaces:**
- Consumes: Task 1 functions, `vendorrepo`.
- Produces: `gitflow_start` creates `alphalink/<type>/<name>` in vendor mode; `_gitflow_finish_vendor <branch> <type>` → rc 0 / rc 2 refused / rc 4 conflict; `gitflow_delete` rc 7 = permanent patch branch.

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
# upstream bump in progress: new upstream base, a release on it, a patch on it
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
git branch -D alphalink/upstream >/dev/null 2>&1
git update-ref refs/remotes/alphalink/upstream HEAD   # a remote NAMED alphalink: DWIM would resolve alphalink/upstream to it
dw_rc=0; gitflow_start feature z >/dev/null 2>&1 || dw_rc=$?
chk "T28r remote named alphalink: missing local alphalink/upstream → rc 3, nothing created" "[ $dw_rc -eq 3 ] && ! git rev-parse --verify -q refs/heads/alphalink/feature/z >/dev/null"
```

- [ ] **Step 2: Run the suite to verify the new tests fail**

Run: `make test suite=lib/gitflow-test.sh` — Expected: FAIL lines in T28 only.

- [ ] **Step 3: Implement**

Replace `gitflow_start` with:

```bash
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

change its "not merged" message to `"gitflow: REFUSED — '$br' is not merged into $(_gitflow_develop) or $(_gitflow_main 2>/dev/null) — branch kept"`, and its header comment rc list to `rc 2 no such branch · rc 6 protected base (never deleted) · rc 5 not merged into a base · rc 7 vendor patch branch (permanent)`.

Before `gitflow_finish`, add:

```bash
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
```

In `gitflow_finish`, declare `model` in its `local` line, set `model="$(gitflow_model)"` right after `br` is read, and replace the assertion block plus the `type=` line with:

```bash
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
```

(the standard `case "$type" in …` below stays as is).

- [ ] **Step 4: Run the suite to verify it passes** — `make test suite=lib/gitflow-test.sh`, Expected `0 failed`.

- [ ] **Step 5: Commit**

```bash
git commit -m "feat(gitflow): vendor start, finish and delete" -- lib/gitflow.sh lib/gitflow-test.sh
```

---

### Task 3: init in a vendor fork

**Files:**
- Modify: `lib/gitflow.sh` — `gitflow_init`; add `_gitflow_init_vendor` before it; CLI usage `init [--vendor]`
- Test: `lib/gitflow-test.sh` (new section T29)

**Interfaces:**
- Consumes: `gitflow_model`, `GITFLOW_VENDOR`.
- Produces: `gitflow_init --vendor` (rc 0 / rc 2 refused / rc 1 transaction failed); standard `gitflow_init` rc 2 in a vendor fork.

- [ ] **Step 1: Write the failing tests**

```bash
echo "T29 — init: standard init refused in a vendor fork, init --vendor creates the bases"
newrepo vinit; git symbolic-ref HEAD refs/heads/master; echo u>u; git add u; git commit -q -m up
git remote add origin https://example.invalid/upstream/project.git
# shellcheck disable=SC2034
iv_out="$(gitflow_init --vendor 2>&1)"
chk "T29a three bases at HEAD" \
    'h=$(git rev-parse HEAD); [ "$(git rev-parse alphalink/master)" = "$h" ] && [ "$(git rev-parse alphalink/develop)" = "$h" ] && [ "$(git rev-parse alphalink/upstream)" = "$h" ]'
chk "T29b no file, no commit, master kept"  '[ -z "$(git status --porcelain)" ] && [ "$(git rev-list --count HEAD)" = 1 ] && [ ! -e .gitignore ] && [ ! -d .githooks ] && git rev-parse --verify -q refs/heads/master >/dev/null'
chk "T29h next steps name origin's URL"     'printf "%s" "$iv_out" | grep -q "origin = https://example.invalid/upstream/project.git"'
chk "T29c second run refused"               '! gitflow_init --vendor >/dev/null 2>&1'
std_rc=0; gitflow_init >/dev/null 2>&1 || std_rc=$?
chk "T29d standard init refused (rc 2), master not renamed, no develop" "[ $std_rc -eq 2 ] && git rev-parse --verify -q refs/heads/master >/dev/null && ! git rev-parse --verify -q refs/heads/main >/dev/null && ! git rev-parse --verify -q refs/heads/develop >/dev/null"
newrepo vinitmain; git symbolic-ref HEAD refs/heads/main; echo u>u; git add u; git commit -q -m up
bash "$HERE/gitflow.sh" init --vendor >/dev/null 2>&1
chk "T29e upstream on main → alphalink/main (CLI)" 'git rev-parse --verify -q refs/heads/alphalink/main >/dev/null && ! git rev-parse --verify -q refs/heads/alphalink/master >/dev/null'
newrepo vinitbad; git symbolic-ref HEAD refs/heads/trunk; echo u>u; git add u; git commit -q -m up
chk "T29f not on master/main → refused, nothing created" '! gitflow_init --vendor >/dev/null 2>&1 && [ -z "$(git for-each-ref refs/heads/alphalink)" ]'
newrepo vinitarg; git symbolic-ref HEAD refs/heads/master; echo u>u; git add u; git commit -q -m up
chk "T29g extra argument refused, nothing created" '! gitflow_init --vendor extra >/dev/null 2>&1 && [ -z "$(git for-each-ref refs/heads/alphalink)" ]'
```

- [ ] **Step 2: Run to verify failure** — Expected FAIL in T29 only.

- [ ] **Step 3: Implement**

Before `gitflow_init`, add:

```bash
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

- [ ] **Step 4: Run to verify it passes** — Expected `0 failed`.

- [ ] **Step 5: Commit**

```bash
git commit -m "feat(gitflow): init --vendor, standard init refused in a vendor fork" -- lib/gitflow.sh lib/gitflow-test.sh
```

---

### Task 4: deliver

**Files:**
- Modify: `lib/gitflow.sh` — add `_gitflow_dep14_mangle`, `_gitflow_patch_tip` and `gitflow_deliver` after `gitflow_finish`; CLI `deliver`
- Test: `lib/gitflow-test.sh` (new section T30)

**Interfaces:**
- Consumes: `gitflow_model`, `_gitflow_vendor_prod`, `_gitflow_sync_base`, `_gitflow_push_branch`, `_gitflow_timeout`.
- Produces: `_gitflow_dep14_mangle <version>` → stdout; `gitflow_deliver <version>` → stdout `alphalink/<mangled>`, rc 0 / rc 2 refused / rc 4 conflict / rc 1 git failure.

- [ ] **Step 1: Write the failing tests**

```bash
echo "T30 — vendor deliver: develop → prod, DEP-14 tag, patch-state tags"
vendorrepo vdel
bare="$WORK/vdel.git"; git init -q --bare "$bare"; git remote add origin "$bare"
git push -q origin alphalink/master alphalink/develop alphalink/upstream 2>/dev/null
gitflow_start feature a >/dev/null 2>&1; echo a>fa; git add fa; git commit -q -m fa; gitflow_finish >/dev/null 2>&1
gitflow_start feature remote >/dev/null 2>&1; echo r>fr; git add fr; git commit -q -m fr; gitflow_finish >/dev/null 2>&1
git push -q origin alphalink/feature/remote 2>/dev/null
git checkout -q alphalink/develop; git branch -D alphalink/feature/remote >/dev/null 2>&1   # only origin's copy left
git checkout -q -b alphalink/feature/notmerged alphalink/upstream; echo n>fn; git add fn; git commit -q -m fn
git checkout -q alphalink/develop
# shellcheck disable=SC2034  # read by the deferred chk evals
del_out="$(gitflow_deliver 1.15.0-alphalink2~rc1 2>"$WORK/del.err")"
chk "T30a prod got the --no-ff delivery merge"   'grep -q "Deliver 1.15.0-alphalink2~rc1" < <(git log alphalink/master --oneline -1)'
chk "T30b annotated tag, ~ mangled to _"         '[ "$(git cat-file -t refs/tags/alphalink/1.15.0-alphalink2_rc1)" = tag ]'
chk "T30c stdout = the tag"                      '[ "$del_out" = alphalink/1.15.0-alphalink2_rc1 ]'
chk "T30d patch tag for the delivered local branch" '[ "$(git rev-parse refs/tags/alphalink/patches/1.15.0-alphalink2_rc1/feature/a)" = "$(git rev-parse alphalink/feature/a)" ]'
chk "T30m patch tag for a delivered branch known only on origin" '[ "$(git rev-parse refs/tags/alphalink/patches/1.15.0-alphalink2_rc1/feature/remote)" = "$(git rev-parse origin/alphalink/feature/remote)" ]'
chk "T30e no patch tag for a branch not delivered, named on stderr" '! git rev-parse -q --verify refs/tags/alphalink/patches/1.15.0-alphalink2_rc1/feature/notmerged >/dev/null && grep -q "notmerged" "$WORK/del.err"'
chk "T30n patch tags not pushed"                 '[ -z "$(git ls-remote --tags origin "refs/tags/alphalink/patches/*")" ]'
dup_rc=0; gitflow_deliver 1.15.0-alphalink2~rc1 >/dev/null 2>&1 || dup_rc=$?
chk "T30f same version again → rc 2"             "[ $dup_rc -eq 2 ]"
chk "T30g nothing new on develop → refused"      '! gitflow_deliver 1.15.0-alphalink3 >/dev/null 2>&1 && ! git rev-parse -q --verify refs/tags/alphalink/1.15.0-alphalink3 >/dev/null'
gitflow_start chore c9 >/dev/null 2>&1; echo z>z9; git add z9; git commit -q -m z9; gitflow_finish >/dev/null 2>&1
git -C "$bare" tag alphalink/9.9 "$(git rev-parse alphalink/master)"   # after the finish: a pull would fetch it otherwise
chk "T30o tag already on origin → refused"       '! gitflow_deliver 9.9 >/dev/null 2>&1 && ! git rev-parse -q --verify refs/tags/alphalink/9.9 >/dev/null'
other="$WORK/vdel-other"; git clone -q "$bare" "$other" 2>/dev/null
( cd "$other" && git config core.hooksPath /dev/null && git config user.email o@o && git config user.name o \
  && git checkout -q alphalink/develop && echo x>x && git add x && git commit -q -m "from elsewhere" && git push -q origin alphalink/develop 2>/dev/null )
gitflow_deliver 1.15.0-alphalink4 >/dev/null 2>&1
chk "T30p deliver syncs alphalink/develop from origin first" 'git merge-base --is-ancestor "$(git -C "$bare" rev-parse alphalink/develop)" alphalink/master'
for bad in "1.0 beta" "v1.0" "1.0^" '1.0;rm' ""; do
  chk "T30h version '$bad' refused by the allowlist" "gitflow_deliver '$bad' 2>&1 >/dev/null | grep -qE 'must start with a digit|Debian version characters only'"
done
chk "T30i mangle 2:1.2~rc1-1" '[ "$(_gitflow_dep14_mangle "2:1.2~rc1-1")" = "2%1.2_rc1-1" ]'
chk "T30j mangle 1...2."      '[ "$(_gitflow_dep14_mangle "1...2.")" = "1.#.#.2.#" ]'
chk "T30k mangle 1.lock"      '[ "$(_gitflow_dep14_mangle "1.lock")" = "1.#lock" ]'
cd "$WORK/vstd" || exit 1
chk "T30l standard repo → deliver refused" '! gitflow_deliver 1.0 >/dev/null 2>&1'
```

- [ ] **Step 2: Run to verify failure** — Expected FAIL in T30 only.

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

# gitflow_deliver <version> → vendor-fork delivery (lib/gitflow-vendor.md):
# fast-forward <vendor>/develop and prod from origin, merge develop --no-ff into
# prod, tag it <vendor>/<v> (annotated, DEP-14 mangled) and tag every patch
# branch the delivered commit contains <vendor>/patches/<v>/<type>/<name>
# (lightweight, local or origin's copy). Runs only on an explicit human signal,
# like finish. Tags first, then pushes prod like finish does (auto-push mode
# only): git's --follow-tags sends the annotated delivery tag along, never the
# lightweight patch tags (BDR-113): their push command is printed.
# stdout: the delivery tag. rc 2 refused · rc 4 conflict · rc 1 git failure.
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
  _gitflow_sync_base                       # never ship a develop that lags origin's
  [ -n "$(git rev-list -n1 "refs/heads/$prod..refs/heads/$dev")" ] \
    || { echo "gitflow_deliver: $dev holds nothing new for $prod" >&2; return 2; }
  git checkout -q "$prod" || return 1
  _gitflow_sync_base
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
  echo "$v/$tagv"
}
```

Note: a branch present locally and on origin is visited twice; the second visit finds its tag (the `rev-parse … ||` guard) and creates nothing; for a branch not delivered the "not in" line may print twice, which is accepted.

CLI: add `deliver)        gitflow_deliver "$@" ;;` after `finish)`, and `deliver <version>|` in the usage line after `finish|`.

- [ ] **Step 4: Run to verify it passes** — Expected `0 failed`.

- [ ] **Step 5: Commit**

```bash
git commit -m "feat(gitflow): vendor deliver with DEP-14 delivery and patch-state tags" -- lib/gitflow.sh lib/gitflow-test.sh
```

---

### Task 5: pre-commit and reference-transaction emitters (vendor, artifacts, pack-refs)

**Files:**
- Modify: `lib/gitflow.sh` — `_gitflow_emit_pre_commit`, `_gitflow_emit_reference_transaction`
- Test: `lib/gitflow-test.sh` (new sections T31, T32)
- Do NOT touch `githooks/` or `.githooks/` (Task 8).

**Interfaces:**
- Consumes: `gitflow_protected_base`, `gitflow_install_hook` (writes hooks into a throwaway test repo only), `vendorrepo`, `HOOKSH`, `GITFLOW_VENDOR`.
- Produces: emitted hooks whose verdicts mirror `gitflow_protected_base` in both models.

- [ ] **Step 1: Write the failing tests**

```bash
echo "T31 — vendor pre-commit: bases blocked with no allowlist, Claude's files refused, coherent with the lib"
vendorrepo vpc; git branch develop; git branch main; gitflow_install_hook
for br in alphalink/master alphalink/develop alphalink/upstream alphalink/feature/x alphalink/chore/c develop main master feature/x; do
  if gitflow_protected_base "$br"; then lib=protected; else lib=open; fi
  git checkout -q "$br" 2>/dev/null || git checkout -q -b "$br" 2>/dev/null
  printf 'x\n' >> up.txt; git add up.txt
  if "$HOOKSH" .githooks/pre-commit 2>/dev/null; then hook=allow; else hook=block; fi
  git restore --staged up.txt 2>/dev/null || true; git checkout -q -- up.txt
  if { [ "$lib" = protected ] && [ "$hook" = block ]; } || { [ "$lib" = open ] && [ "$hook" = allow ]; }; then
    ok "T31a coherent($br): lib=$lib hook=$hook"
  else
    no "T31a DRIFT($br): lib=$lib hook=$hook"
  fi
done
git checkout -q alphalink/develop
printf 'x\n' >> up.txt; git add up.txt
# shellcheck disable=SC2034
pc_out="$("$HOOKSH" .githooks/pre-commit 2>&1)"
chk "T31c message names the vendor base" "printf '%s\n' \"\$pc_out\" | grep -qx \"gitflow pre-commit: BLOCKED — direct commit on 'alphalink/develop' (vendor fork base).\""
git reset -q --hard
git checkout -q alphalink/feature/x
for p in .claude/memory/x.md .claude/tasks/t.md docs/superpowers/plans/p.md; do
  mkdir -p "$(dirname "$p")"; echo m > "$p"; git add "$p"
  chk "T31b $p on a patch branch → blocked (Claude's files never committed in a fork)" '! "$HOOKSH" .githooks/pre-commit 2>/dev/null'
  git reset -q; rm -rf .claude docs
done
git config gitflow.protect false
printf 'x\n' >> up.txt; git add up.txt
chk "T31d gitflow.protect=false still opts out in a vendor fork" '"$HOOKSH" .githooks/pre-commit 2>/dev/null'
git config --unset gitflow.protect; git reset -q --hard
newrepo vpcr; echo a>a; hookon; gitflow_init >/dev/null 2>&1
git update-ref refs/remotes/fork/alphalink/develop HEAD   # vendor marker on a remote only
git checkout -q develop; echo x>>a; git add a
chk "T31e remote-only marker: develop still protected" '! "$HOOKSH" .githooks/pre-commit 2>/dev/null'
git reset -q --hard

echo "T32 — reference-transaction: pack-refs passes, real deletions stay blocked (both models)"
newrepo rtp; echo a>a; hookon; gitflow_init >/dev/null 2>&1
gitflow_start feature w >/dev/null 2>&1
chk "T32a pack-refs --all, loose main/develop → loose copies pruned, no BLOCKED, bases kept" 'packs_clean pack-refs develop main && git rev-parse --verify -q refs/heads/develop >/dev/null && git rev-parse --verify -q refs/heads/main >/dev/null'
git checkout -q develop; echo b >> a; git -c core.hooksPath=/dev/null commit -q -am b; git checkout -q feature/w
chk "T32b pack-refs again (packed + newer loose develop) → pruned, no BLOCKED" 'packs_clean pack-refs develop'
chk "T32c branch -D packed develop → blocked"    '! git branch -D develop >/dev/null 2>&1 && git rev-parse --verify -q refs/heads/develop >/dev/null'
oid="$(git rev-parse develop)"
chk "T32d update-ref -d develop <its oid> (packed) → blocked" "! git update-ref -d refs/heads/develop $oid >/dev/null 2>&1 && git rev-parse --verify -q refs/heads/develop >/dev/null"
chk "T32e rename packed develop → blocked"       '! git branch -m develop dev2 >/dev/null 2>&1 && git rev-parse --verify -q refs/heads/develop >/dev/null'
git checkout -q develop; echo c >> a; git -c core.hooksPath=/dev/null commit -q -am c; git checkout -q feature/w   # develop loose again
chk "T32f gc (runs pack-refs) → loose develop pruned, no BLOCKED" 'packs_clean gc develop && git rev-parse --verify -q refs/heads/develop >/dev/null'
vendorrepo vrt; git branch develop; gitflow_install_hook
git checkout -q -b alphalink/feature/w alphalink/upstream
chk "T32g vendor: legacy develop deletable"      'git branch -D develop >/dev/null 2>&1 && ! git rev-parse --verify -q refs/heads/develop >/dev/null'
chk "T32h vendor: alphalink/develop delete blocked" '! git branch -D alphalink/develop >/dev/null 2>&1 && git rev-parse --verify -q refs/heads/alphalink/develop >/dev/null'
chk "T32i vendor: alphalink/upstream delete blocked" '! git branch -D alphalink/upstream >/dev/null 2>&1'
chk "T32j vendor: update-ref -d alphalink/master blocked" '! git update-ref -d refs/heads/alphalink/master >/dev/null 2>&1'
chk "T32k vendor: pack-refs prunes the loose vendor bases, no BLOCKED" 'packs_clean pack-refs alphalink/develop alphalink/master alphalink/upstream'
chk "T32l vendor: packed alphalink/develop branch -D blocked" '! git branch -D alphalink/develop >/dev/null 2>&1 && git rev-parse --verify -q refs/heads/alphalink/develop >/dev/null'
git branch alphalink/main alphalink/master
git branch alphalink/main alphalink/master
chk "T32r one transaction deleting BOTH prod names → blocked" "! printf 'start\\ndelete refs/heads/alphalink/main\\ndelete refs/heads/alphalink/master\\nprepare\\ncommit\\n' | git update-ref --stdin >/dev/null 2>&1 && git rev-parse --verify -q refs/heads/alphalink/master >/dev/null && git rev-parse --verify -q refs/heads/alphalink/main >/dev/null"
chk "T32p two prod names: the extra one is deletable, the last one is not" 'git branch -D alphalink/main >/dev/null 2>&1 && ! git branch -D alphalink/master >/dev/null 2>&1'
newrepo vmig; echo a>a; hookon; gitflow_init >/dev/null 2>&1
git branch alphalink/main main; git branch alphalink/develop develop; git branch alphalink/upstream main
git checkout -q alphalink/develop
chk "T32m migration: once alphalink/develop exists locally, old develop and main delete" 'git branch -D develop >/dev/null 2>&1 && git branch -D main >/dev/null 2>&1'
newrepo stdal; echo a>a; hookon; gitflow_init >/dev/null 2>&1; git branch alphalink/master
chk "T32n standard repo: alphalink/master is not a base, deletable" 'git branch -D alphalink/master >/dev/null 2>&1'
newrepo rtr; echo a>a; hookon; gitflow_init >/dev/null 2>&1
git update-ref refs/remotes/fork/alphalink/develop HEAD
gitflow_start feature r >/dev/null 2>&1
chk "T32q remote-only marker: develop delete still blocked" '! git branch -D develop >/dev/null 2>&1 && git rev-parse --verify -q refs/heads/develop >/dev/null'
```

- [ ] **Step 2: Run to verify failure**

Run: `make test suite=lib/gitflow-test.sh`
Expected FAIL exactly: T31a rows alphalink/master, alphalink/develop, alphalink/upstream (allowed by the old hook), develop, main (blocked by it); T31b (3 lines), T31c; T32a, T32b, T32f, T32k (the old hook vetoes the prune: loose copies stay, BLOCKED printed); T32g, T32h, T32i, T32j, T32l, T32m, T32p, T32r. Everything else ok (T31d, T31e, T32c, T32d, T32e, T32n, T32q pass under the old hook too).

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
```

(Inside this unquoted heredoc, `\\n` and `\\.` emit `\n` and `\.` — same escaping as the existing allowlist line `'^(\.claude/(memory|tasks|audits|deploy)|\.githooks)/'`; check the emitted text with `bash lib/gitflow.sh emit-hook pre-commit | grep -n 'superpowers'`.)

Replace the whole `_gitflow_emit_reference_transaction` function (its comment block included) with:

```bash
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
```

- [ ] **Step 4: Run to verify the new tests pass**

Run: `make test suite=lib/gitflow-test.sh 2>&1 | grep FAIL`
Expected: only T19 lines for pre-commit and reference-transaction (the installed copies lag the emitters until Task 8). Everything else ok.

- [ ] **Step 5: Commit**

```bash
git commit -m "fix(gitflow): vendor bases and artifacts in pre-commit, ref veto lets pack-refs through" -- lib/gitflow.sh lib/gitflow-test.sh
```

---

### Task 6: commit-msg hook (trailer) and hook-list tests

**Files:**
- Modify: `lib/gitflow.sh` — `GITFLOW_HOOKS`, add `_gitflow_emit_commit_msg`, `_gitflow_emit_hook` dispatch, `gitflow_global_hooks` comment
- Test: `lib/gitflow-test.sh` — T19 (loops), T23k lock, new section T33
- Do NOT touch `githooks/` or `.githooks/` (Task 8).

**Interfaces:**
- Consumes: `GITFLOW_VENDOR`, `GITFLOW_VENDOR_TRAILER`, `gitflow_install_hook`, `vendorrepo`, `HOOKSH`.
- Produces: `GITFLOW_HOOKS=(pre-commit post-commit post-merge reference-transaction commit-msg)`.

- [ ] **Step 1: Write / update the failing tests**

Replace the whole T19 section (from `echo "T19 —` to the `fi` closing the `githooks` block) with:

```bash
echo "T19 — installed hooks == emitted hooks in the config repo (LRN-114 drift gate), executable, POSIX-clean"
for dir in .githooks githooks; do
  if [ -d "$HERE/../$dir" ]; then
    for h in "${GITFLOW_HOOKS[@]}"; do
      chk "T19 $dir/$h installed == emitted, executable" "diff -q <(_gitflow_emit_hook $h) \"$HERE/../$dir/$h\" >/dev/null && [ -x \"$HERE/../$dir/$h\" ]"
    done
  else
    ok "T19 skipped (no $dir next to the lib)"
  fi
done
for h in "${GITFLOW_HOOKS[@]}"; do
  _gitflow_emit_hook "$h" > "$WORK/emit-$h"
  chk "T19s emitted $h passes sh -n" "sh -n \"$WORK/emit-$h\""
  if command -v dash >/dev/null 2>&1; then chk "T19s emitted $h passes dash -n" "dash -n \"$WORK/emit-$h\""; fi
  if command -v shellcheck >/dev/null 2>&1; then chk "T19s emitted $h is shellcheck -s sh clean" "shellcheck -s sh \"$WORK/emit-$h\""; fi
done
```

Change the T23k lock to:

```bash
chk "T23k CLI: hooks verb lists the five hooks" \
    '[ "$(bash "$HERE/gitflow.sh" hooks | tr "\n" " ")" = "pre-commit post-commit post-merge reference-transaction commit-msg " ]'
```

Append before the RESULT lines:

```bash
echo "T33 — commit-msg: Alphalink trailer on vendor patch branches only"
vendorrepo vtr; gitflow_install_hook
ed1="$WORK/ed-subject.sh"; printf '#!/bin/sh\n{ echo "fix the thing"; echo; echo body; cat "$1"; } > "$1.n" && mv "$1.n" "$1"\n' > "$ed1"; chmod +x "$ed1"
git checkout -q -b alphalink/feature/ppp_proxy alphalink/upstream
echo a>t1; git add t1; GIT_EDITOR="$ed1" git commit -q
chk "T33a editor commit: subject kept, trailer in the trailer block" \
    '[ "$(git log -1 --format=%s)" = "fix the thing" ] && [ "$(git log -1 --format="%(trailers:key=Alphalink,valueonly,separator=%x2C)")" = feature/ppp_proxy ]'
echo b>t2; git add t2
chk "T33b empty message still aborts the commit" '! GIT_EDITOR=true git commit -q >/dev/null 2>&1 && [ "$(git log -1 --format=%s)" = "fix the thing" ]'
git commit -q -m t2 -m "$(printf 'Alphalink: feature/one\nAlphalink: feature/two\nSigned-off-by: A <a@b>')"
chk "T33c two wrong trailers → exactly one right one, other trailer kept" \
    '[ "$(git log -1 --format=%B | grep -c "^Alphalink:")" = 1 ] && git log -1 --format=%B | grep -qx "Alphalink: feature/ppp_proxy" && git log -1 --format=%B | grep -q "^Signed-off-by: A"'
git commit -q --amend --no-edit
chk "T33d amend keeps exactly one trailer" '[ "$(git log -1 --format=%B | grep -c "^Alphalink:")" = 1 ]'
git checkout -q -b alphalink/backport/fix1 alphalink/upstream; echo c>t5; git add t5; git commit -q -m t5
chk "T33e backport branch → backport/fix1" '[ "$(git log -1 --format="%(trailers:key=Alphalink,valueonly,separator=%x2C)")" = backport/fix1 ]'
git checkout -q -b alphalink/chore/c alphalink/develop; echo c>t3; git add t3; git commit -q -m t3
chk "T33f no trailer on a chore" '! git log -1 --format=%B | grep -q "^Alphalink:"'
git checkout -q -b side alphalink/feature/ppp_proxy; echo s>t6; git add t6; git commit -q -m side
git checkout -q alphalink/feature/ppp_proxy; git merge -q --no-ff -m "merge side" side
chk "T33g merge commit: no trailer" '! git log -1 --format=%B | grep -q "^Alphalink:"'
git checkout -q --detach; echo d>t4; git add t4
chk "T33h detached HEAD: commit ok, no trailer" 'git commit -q -m t4 && ! git log -1 --format=%B | grep -q "^Alphalink:"'
git checkout -q -b "alphalink/feature/bad@name" alphalink/upstream; echo e>t7; git add t7
chk "T33i unsafe name: commit ok, no trailer" 'git commit -q -m t7 && ! git log -1 --format=%B | grep -q "^Alphalink:"'
git checkout -q alphalink/feature/ppp_proxy
printf 'direct run\n' > "$WORK/msg"
chk "T33k the hook under dash writes the trailer" '"$HOOKSH" .githooks/commit-msg "$WORK/msg" && grep -qx "Alphalink: feature/ppp_proxy" "$WORK/msg"'
newrepo vtrstd; echo a>a; git add a; git commit -q -m a; git branch develop; gitflow_install_hook
git checkout -q -b alphalink/feature/x; echo f>f; git add f; git commit -q -m f
chk "T33j standard repo: no trailer" '! git log -1 --format=%B | grep -q "^Alphalink:"'
```

- [ ] **Step 2: Run to verify failure** — Expected FAIL exactly: T23k; T33a, T33c, T33d, T33e, T33k (no commit-msg hook yet; T33b, T33f-T33j pass without it); the T19 installed-copy lines for pre-commit and reference-transaction (red since Task 5). GITFLOW_HOOKS still has 4 entries at this step, so no commit-msg T19 line exists yet.

- [ ] **Step 3: Implement**

`GITFLOW_HOOKS=(pre-commit post-commit post-merge reference-transaction commit-msg)`.

Add after `_gitflow_emit_reference_transaction`:

```bash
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
```

In `_gitflow_emit_hook` add `    commit-msg) _gitflow_emit_commit_msg ;;` before `*) return 2 ;;`.
In the `gitflow_global_hooks` comment, replace "write the three hooks into <dir>" with "write the hooks (GITFLOW_HOOKS) into <dir>".

- [ ] **Step 4: Run to verify it passes**

Run: `make test suite=lib/gitflow-test.sh 2>&1 | grep FAIL`
Expected: only `T19 .githooks/…` and `T19 githooks/…` installed-copy lines for pre-commit, reference-transaction and commit-msg. Every `T19s` line ok.

- [ ] **Step 5: Commit**

```bash
git commit -m "feat(gitflow): commit-msg writes the vendor trailer; hook tests loop over GITFLOW_HOOKS" -- lib/gitflow.sh lib/gitflow-test.sh
```

---

### Task 7: Doctrine and citers

**Files:**
- Create: `lib/gitflow-vendor.md`
- Modify: `CLAUDE.global.md:176`, `CLAUDE.global.md:204`, `lib/gitflow-aiguillage.md`, `lib/capitalize-commit.md` (§ WHEN TO RUN), `skills/capitalize/SKILL.md` (§ Gitflow aiguillage, STEP 5C), `skills/gitflow/SKILL.md`, `ARCHITECTURE.md:24`, `templates/settings/SETTINGS.md:170`
- Test: `make test suite=lib/tests/doctrine-citers.test.sh`

- [ ] **Step 1: Create `lib/gitflow-vendor.md`** with exactly:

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
`bash ~/.claude/lib/gitflow.sh model` (`vendor` | `standard`). Upstream's
`main`/`develop` lose their protection only once `alphalink/develop` is a local
branch; a marker seen only on a remote keeps both base sets protected.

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

## Operations

- `gitflow.sh init --vendor`: on upstream's `master` or `main`, creates the
  three bases at HEAD; no file, no commit; prints origin's URL. Standard
  `init` refuses a vendor fork.
- `gitflow.sh start feature|bugfix|backport <name>` → `alphalink/<type>/<name>`
  off `alphalink/upstream`; `start chore <name>` off `alphalink/develop`. No
  hotfix: an urgent fix is a bugfix branch, then `deliver`.
- `gitflow.sh finish` (explicit human signal): a patch branch merges `--no-ff`
  into `alphalink/develop` and every open `alphalink/release/*` already on
  `alphalink/upstream`, and is kept; a chore merges into `alphalink/develop` and
  is deleted; a release is refused (the bump is the project runbook).
- `gitflow.sh deliver <version>` (explicit human signal): fast-forwards
  develop and prod from origin, merges develop into prod, tags the delivery
  and the patch branches it contains (local or origin's copy). In auto-push
  mode the prod push carries the annotated delivery tag (`--follow-tags`);
  the patch tags stay local, the user pushes them with the printed command.
- `delete` refuses a patch branch (rc 7): archive it by hand under
  `alphalink/archived/`.

## Hooks

- pre-commit: no direct commit on the three bases, no allowlist; on every
  branch, `.claude/` and `docs/superpowers/` are refused.
- reference-transaction: the bases are never deleted or renamed (of two prod
  names, the extra one may go); legacy `develop`/`main` may, once the marker
  is local; `pack-refs`/`gc` pass.
- commit-msg: on a patch branch, sets `Alphalink: <type>/<name>` (one line,
  after the editor). `git am` and `--no-verify` skip it: the fork's build
  catches a missing trailer.

## Upstream bump

The bump stays a project runbook. Around it:
- ship urgent fixes BEFORE moving `alphalink/upstream`: once it moves, a new
  bugfix merges only into the bump release;
- a patch branch is permanent and pushed: carry it to the new base under the
  runbook's rebase-and-force-push step (team warned), never by hand;
- once the release is integrated, delete `alphalink/release/<v>` by hand, or
  every later finish keeps merging into it.

## Rules for Claude

- `origin` must be the Alphalink repo: the push hooks push to `origin`.
- Claude's files (`.claude/`, `docs/superpowers/`) are never committed in a
  vendor fork (pre-commit refuses them): memory, specs and plans stay local.
- Migrating an existing fork: create the `alphalink/*` names at the old
  commits first (the repo becomes a vendor fork), then delete the old names;
  never `git branch -m`. Remove a repo-local `.githooks/` and its local
  `core.hooksPath` so the global hooks apply.
- Skills other than the aiguillage, capitalize and gitflow do not know this
  convention: in a migrated fork they find no `develop` and skip branch work.
```

- [ ] **Step 2: Edit `CLAUDE.global.md`** (stays at 320 lines, BDR-062)

Replace `` `master` → `main` everywhere. `` with `` `master` → `main` everywhere (vendor fork: lib/gitflow-vendor.md). ``
Replace `The four hooks run in every repo` with `The five hooks run in every repo`.
Check: `wc -l < CLAUDE.global.md` prints 320.

- [ ] **Step 3: Edit `lib/gitflow-aiguillage.md`** — append at the end:

```markdown

## Vendor fork (`gitflow.sh model` prints `vendor`, lib/gitflow-vendor.md)

Replace the check by `bash "$HOME/.claude/lib/gitflow.sh" type`: WORKING only
when it prints `feature`, `bugfix`, `backport`, `chore` or `release`; any
other answer (upstream's `master`/`main`/`develop`, a base, `other`) → `start`.
The lib maps the names: `start feature|bugfix <name>` creates
`alphalink/<type>/<name>` off `alphalink/upstream`, `start chore <name>`
`alphalink/chore/<name>` off `alphalink/develop`. `/hotfix` starts a `bugfix`
(no hotfix in a vendor fork). `/capitalize` `/close` `/prune-memory`
`/reconcile` make NO commit in a vendor fork (Claude's files stay local): they
skip the aiguillage and the finish. `/doc` and `/refactor` start a chore as usual.
```

- [ ] **Step 4: Edit `lib/capitalize-commit.md`** — at the end of § WHEN TO RUN (after the paragraph ending `tune it there.`), add:

```markdown

Vendor fork (`bash ~/.claude/lib/gitflow.sh model` prints `vendor`,
lib/gitflow-vendor.md): commit NOTHING. The registries stay local and
untracked (the pre-commit refuses `.claude/` there). Report
`memory kept local (vendor fork)` instead of a commit hash.
```

- [ ] **Step 5: Edit `skills/capitalize/SKILL.md`**

After the line `finish is STEP 5C's job, after the commit, and only for a branch THIS run created.` add a blank line and:

```markdown
Vendor fork (`bash "$HOME/.claude/lib/gitflow.sh" model` prints `vendor`):
skip the aiguillage, STEP 5B's commit and STEP 5C entirely — the registries
are written and stay local (lib/capitalize-commit.md).
```

In STEP 5C replace the two lines

```
Skip this step entirely (go to STEP 6, which prints the hold note) on
`--no-push`, on a WORKING branch, or when STEP 5B returned rc 3.
```

with

```
Skip this step entirely (go to STEP 6, which prints the hold note) on
`--no-push`, on a WORKING branch, in a vendor fork, or when STEP 5B
returned rc 3.
```

- [ ] **Step 6: Edit `skills/gitflow/SKILL.md`**

Replace the line `bash ~/.claude/lib/gitflow.sh protected-base [br] # rc 0 on main/develop — the shared predicate` with:

```
bash ~/.claude/lib/gitflow.sh protected-base [br] # rc 0 on a protected base (main/develop; vendor fork: alphalink/master|main|develop|upstream) — the shared predicate
bash ~/.claude/lib/gitflow.sh model               # vendor | standard — vendor fork = ref alphalink/develop exists (lib/gitflow-vendor.md)
bash ~/.claude/lib/gitflow.sh init --vendor       # turn a clone of an external project into an alphalink/* vendor fork
bash ~/.claude/lib/gitflow.sh deliver <version>   # vendor fork: develop → prod + tags — HUMAN-GATED like finish
```

After the finish table, add one line:

```markdown
In a vendor fork the names and the finish rules differ (patch branches kept, release refused, `deliver`): lib/gitflow-vendor.md.
```

In the failure-modes table, replace the row
`` | `start` rc=3 — base branch missing | `gitflow init` first, then retry `start` | ``
with
`` | `start` rc=3 — base branch missing | Standard repo: `gitflow init` first, then retry `start`. Vendor fork: run the printed `git switch <base>` (fresh clone), never `init` | ``
and add after the rc=6 row:
`` | `delete` rc=7 — vendor patch branch | Permanent by design: never deleted. Archive by hand under `alphalink/archived/` if the user asks | ``

- [ ] **Step 7: Edit `ARCHITECTURE.md:24` and `templates/settings/SETTINGS.md:170`**

ARCHITECTURE.md: `(pre-commit, post-commit, post-merge, reference-transaction)` → `(pre-commit, post-commit, post-merge, reference-transaction, commit-msg)`.

SETTINGS.md: replace
```
fourth hook, `reference-transaction`, vetoes any deletion or rename of
`main`/`develop` at the ref layer. The hooks
```
with
```
fourth hook, `reference-transaction`, vetoes any deletion or rename of
`main`/`develop` at the ref layer (in a vendor fork the `alphalink/*` bases,
lib/gitflow-vendor.md); a fifth, `commit-msg`, writes the vendor trailer.
The hooks
```

- [ ] **Step 8: Sweep for stale citers (LRN-164, LRN-169)**

Run: `git grep -n -e 'four hooks' -e 'three hooks' -e 'prepare-commit-msg' -- ':!docs/superpowers' ':!CHANGELOG.md' ':!MIGRATION.md' ':!.claude/memory' ':!.claude/tasks'` (registries are append-only, plans are history: never edited here)
Expected: no hit. Fix any hit in the same commit.

- [ ] **Step 9: Run the doctrine census** — `make test suite=lib/tests/doctrine-citers.test.sh`, Expected green.

- [ ] **Step 10: Commit**

```bash
git add lib/gitflow-vendor.md
git commit -m "docs(gitflow): vendor-fork convention and citers" -- lib/gitflow-vendor.md CLAUDE.global.md lib/gitflow-aiguillage.md lib/capitalize-commit.md skills/capitalize/SKILL.md skills/gitflow/SKILL.md ARCHITECTURE.md templates/settings/SETTINGS.md
```

---

### Task 8: Rollout of the installed hooks and full suite

**Files:**
- Regenerate: `githooks/*`, `.githooks/*` (the five hooks; the push hooks come out identical)

This task makes the new hooks live for every repo of the machine. Rollback, if anything misbehaves after it (the user runs it; a vetoing hook can block ordinary git commands, so the hooks are bypassed for this one command):

```
! git -C ~/Documents/claude -c core.hooksPath=/dev/null checkout develop -- githooks .githooks && rm -f ~/Documents/claude/githooks/commit-msg ~/Documents/claude/.githooks/commit-msg
```

- [ ] **Step 1: Generate into a temp dir and check every file**

```bash
tmp="$(mktemp -d)"
bash -c 'source lib/gitflow.sh && _gitflow_write_hook "$1"' _ "$tmp"
for h in $(bash lib/gitflow.sh hooks); do
  if [ -s "$tmp/$h" ] && [ -x "$tmp/$h" ] && sh -n "$tmp/$h" && dash -n "$tmp/$h" && shellcheck -s sh "$tmp/$h" \
     && cmp -s <(bash lib/gitflow.sh emit-hook "$h") "$tmp/$h"; then echo "checked $h"; else echo "BAD $h"; fi
done
```

Expected: five `checked` lines, no `BAD`. Any `BAD` → stop, report, write nothing.

- [ ] **Step 2: Install by copy (mode kept)**

```bash
for h in $(bash lib/gitflow.sh hooks); do cp -p "$tmp/$h" "githooks/$h"; cp -p "$tmp/$h" ".githooks/$h"; done
```

- [ ] **Step 3: Live checks in a throwaway repo (global hooks now new)**

```bash
d="$(mktemp -d)"; git -C "$d" init -q -b main; git -C "$d" -c user.name=t -c user.email=t@t commit -q --allow-empty -m a
git -C "$d" branch develop
git -C "$d" pack-refs --all 2>&1 | grep -q BLOCKED || { [ ! -e "$d/.git/refs/heads/develop" ] && echo "pack-refs ok"; }
git -C "$d" checkout -q -b feature/x; git -C "$d" branch -D develop 2>&1 | grep -q BLOCKED && echo "develop still protected"
```

Expected: `pack-refs ok` and `develop still protected`.

- [ ] **Step 4: Full suite**

Run: `make test`
Expected: every suite green (gitflow incl. T19, doctrine-citers, portability-census, review-guards G5, precommit-failclosed, session-digest, push-guard).

- [ ] **Step 5: Commit**

```bash
git add githooks/commit-msg .githooks/commit-msg
git commit -m "chore(gitflow): regenerate installed hooks (vendor mode, commit-msg, pack-refs fix)" -- githooks .githooks
```

---

## Out of scope (user side, named in the final report)

- `settings.json` (user-maintained, uncommitted change): an `ask` rule on `bash *gitflow.sh deliver*`; the classifier prose naming four hooks and only main/develop as bases.
- GitLab/Gitea protection of the `alphalink/*` bases per repo.
- Upstream-bump automation; the other ~30 skills (decision (a)); `/ship-feature` and `/brainstorming` in a vendor fork cannot commit their spec/plan (pre-commit refuses `docs/superpowers/`).
- The lock-file discriminator is verified on git 2.56 and Apple git 2.54; on the Debian 12 builders (git 2.39), run `make test suite=lib/gitflow-test.sh` once if the framework is installed there.
