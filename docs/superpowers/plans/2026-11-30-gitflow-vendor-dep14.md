# Gitflow Vendor-Fork DEP-14 Rework Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Rename the already-implemented vendor-fork mode of `lib/gitflow.sh` and its hooks to DEP-14 names: `alphalink/latest` (integration branch, gbp `debian-branch`, vendor marker) and `upstream/latest` (upstream base, outside the vendor prefix); no production branch (a delivery is an annotated tag on `alphalink/latest`, no merge, no patch tags); the commit-msg hook writes `Alphalink:` and `Gbp-Pq: Topic` trailers; docs gain the Debian/gbp section.

**Architecture:** Unchanged from the first plan (`2026-11-30-gitflow-vendor-mode.md`): one detection predicate (`gitflow_model`) plus a local-marker predicate (`_gitflow_vendor_local`) drive the lib; vendor-only paths live in `_gitflow_finish_vendor`, `_gitflow_init_vendor`, `gitflow_deliver`; the hooks are POSIX sh that inline the same names at emit time. What changes: two constants carry the two names (`GITFLOW_VENDOR_LATEST`, `GITFLOW_VENDOR_UPSTREAM`), the prod resolver and the patch-tag helper disappear, `deliver` shrinks to checks plus one tag (pushed by `deliver` itself in auto-push mode).

**Tech Stack:** bash (lib, tests), POSIX sh (hooks; `/bin/dash` on this Mac and on the Debian builders), git 2.56 here / 2.39 on the builders, shellcheck.

**Contract (binding):** `.claude/tasks/contracts/2026-11-30-gitflow-vendor-dep14-1736.md`. Previous contract `2026-11-30-gitflow-vendor-mode-1339.md` holds wherever the new one is silent. Spec to rewrite in Task 4: `docs/superpowers/specs/2026-11-30-gitflow-vendor-mode-design.md`. Base: branch `feature/gitflow-vendor-mode`, HEAD `2b8862d`.

## Global Constraints

- All design decisions are closed (contract + the brief of this plan). Names are exactly: `alphalink/latest`, `upstream/latest`, `alphalink/<type>/<name>` (`feature|bugfix|backport|release|chore`), tag `alphalink/<DEP-14 mangled version>`, trailers `Alphalink: <type>/<name>` and `Gbp-Pq: Topic <type>/<name>`. No `alphalink/master|main|develop|upstream` name survives anywhere in lib, hooks, tests or docs (T31f guards the lib source and the emitted hooks, Task 4 Step 6 greps the docs).
- Vendor mode iff the ref `alphalink/latest` exists, local or remote-tracking (`refs/remotes/*/alphalink/latest`). Only a LOCAL marker releases upstream's `main`/`develop`/`master`; a remote-only marker or a detection failure keeps both base sets protected (fail closed). Standard mode is unchanged.
- Protected vendor bases, in the lib predicate, the pre-commit and the reference-transaction: exactly `alphalink/latest` and `upstream/latest`. In a standard repo `alphalink/*` (other than the marker itself, which makes the repo vendor) and `upstream/*` are not bases.
- `~/.claude/lib` and `~/.claude/githooks` are symlinks into this working tree: the lib is live for every Claude session the moment it is saved, the hooks for every repo of the machine the moment `githooks/` is written. `hooks/session-start.sh` runs `reconcile-hooks` from the live lib under `set -u` at every session start, and the `.githooks/` of onboarded repos are re-emitted from it: a half-edited lib (an emitter reading `GITFLOW_VENDOR_LATEST` before the constant exists, an unset variable emptying a hook's case list) breaks or empties the hooks of every repo. So Task 2 never edits `lib/gitflow.sh` in place: every edit goes to a working copy, the copy is gated, and ONE `mv` publishes it. Tasks 1, 2 and 4 never write `githooks/` or `.githooks/`; only Task 3 does, and the user runs its install command (the auto-mode classifier refused Claude doing it last time).
- Order: Task 1 tests, Task 2 lib, Task 4 docs, then Task 3 rollout (the user's install, then the checks and every other suite; Task 3 Step 4 is the only run of the non-gitflow suites, so it must follow the doc edits for doctrine-citers to cover them). No `gitflow.sh init --vendor` and no migration of any fork (accel-ppp included) until Task 3's checks pass: the installed hooks must match the lib first.
- Between Task 2 and Task 3 the T19 installed-copy checks are expected red for the three changed hooks (6 checks, listed in Task 2). If a session starts in this repo, `hooks/session-start.sh` may rewrite `.githooks/` by itself from the live lib (this repo carries `.githooks/pre-commit`, which is what makes reconcile-hooks treat it as onboarded; it may also set a local `core.hooksPath=.githooks`): then the three `.githooks/*` T19 checks go green early. That is harmless (same bytes as Task 3); Task 3 still diffs and installs both dirs.
- Rollback restores the lib, its test and BOTH hook dirs together, never the hooks alone: onboarded repos' `.githooks/` are re-emitted from the live lib at the next session start, so a rolled-back `githooks/` with a new lib is undone at once. The USER runs every rollback in a terminal (restoring the installed hooks is refused to Claude); Claude stops and prints the command. Before Task 2's commit: `git checkout 6218b37 -- lib/gitflow.sh lib/gitflow-test.sh githooks .githooks`. After the commits: `git revert --no-edit <task-2-commit> [<rollout-commit>]` on the branch. If a vetoing hook blocks git itself, the user runs the same command with the hooks bypassed: `git -c core.hooksPath=/dev/null <command>`.
- Tests run only through `make test suite=...`. The gitflow suite takes about 35 minutes (output buffered). This plan runs it twice: Run A (Task 1, red) and Run B (Task 2, green except 6 T19 lines). The one full green run is ship-feature's GATE 0 (the contract's CHECK), launched with `GATES_TIMEOUT=3000`, in the background, because `lib/gates.sh` defaults to 600 s per check. Task 3 runs every other suite once (`make test suite="<SUITES entries except lib/gitflow-test.sh>"`) and compares with the baseline log. Do not add gitflow runs.
- Red/green lists below were derived by tracing the code of HEAD `2b8862d` against the new tests, not by running them. A deviation is a signal to stop and read the failing check, never to edit the list or the test until it matches.
- Foreign-code style of `lib/gitflow.sh` (BDR-124): comment block above each function, inline helpers, long lines allowed, `local` declarations, rc codes in comments. Hooks: POSIX `#!/bin/sh`, `shellcheck -s sh` clean, BSD+GNU portable, the commit-msg hook never fails a commit.
- `settings.json` has an unrelated uncommitted change, `.active-profile` and `skills/*` extras are untracked: never stage them. Commit with explicit paths (`git commit -m ... -- <paths>`), never `git add -A`.
- `CLAUDE.global.md` stays at 320 lines (it cites no vendor ref name: no edit).

## Decisions taken inside the plan (not in the brief, internal only)

- **`_gitflow_main` in vendor mode returns `alphalink/latest`**, same as `_gitflow_develop`. What the callers need: `gitflow_merged_into_base` (is the branch contained in a base: only `alphalink/latest` holds finished work), `_gitflow_checkout_containing_base` (land on the base that contains the branch: always `alphalink/latest`), the two "not merged into ..." messages (now through a new one-line helper `_gitflow_bases_text`, so a vendor fork prints `alphalink/latest`, never "alphalink/latest or alphalink/latest"; standard text is byte-identical). No caller needs a second vendor base, so the two callers lose their `2>/dev/null` on `_gitflow_main` and the `[ -n "$base" ] || continue` guard that only covered `_gitflow_vendor_prod` failing.
- **Reference-transaction keeps reading stdin whole first** (`lines=$(cat)`, then the loop over `"$lines"` in the existing `printf | { ...; } || exit 1` subshell). Only the prod-pair rule is removed. The hook therefore never exits before git's writer has finished: no EPIPE risk on any git version (2.39 on the builders included). T32n locks that a harmless ref listed before a base still gets the whole transaction vetoed.
- **`gitflow.sh type` output tokens kept**: `alphalink/latest` prints `develop`, `upstream/latest` prints `upstream` (old tokens, same roles; the aiguillage treats any non-working answer alike). Listed in Open points.
- **Two internal constants** `GITFLOW_VENDOR_LATEST="$GITFLOW_VENDOR/latest"` and `GITFLOW_VENDOR_UPSTREAM="upstream/latest"`, so the emitters interpolate one name each (the file already does this with `GITFLOW_MAIN`/`GITFLOW_DEVELOP`).
- **`deliver` pushes its own tag.** The tag is annotated, so `--follow-tags` (used by every branch push of the lib) would carry it with any later push of any branch. Ruling: in auto-push mode `gitflow_deliver` pushes `refs/tags/<vendor>/<v>` explicitly right after tagging (a failure warns and never fails the delivery, rc stays 0); in manual-push mode (or `GITFLOW_NO_PUSH=1`) it prints the command. No origin: it says so. T30e locks the first, T30t the second.
- **`deliver` leaves HEAD on `alphalink/latest`** (it checks it out to read and sync it), like the old deliver left HEAD on prod.
- **`deliver` fetches origin's `alphalink/latest` when the branch has no upstream** (`_gitflow_sync_base` pulls only a tracked branch): the lag check compares with origin's current tip, not with what the last fetch left. A failed fetch only warns (origin unreachable, or the branch never pushed) and the check uses the last known copy. T30u proves it: the test no longer fetches by itself.

## Review Focus

1. A remote named `upstream` makes `upstream/latest` DWIM-resolve to a remote-tracking ref: every lib check uses `refs/heads/...`, T28r plants the trap and expects rc 3 with nothing created. The docs advise naming the upstream remote `upstreamvcs`.
2. Fresh clone of a fork (`origin/alphalink/latest` only): vendor detected, `start` names the missing local base, `main`/`develop` stay protected until the local marker exists (T26c, T27m, T28q, T31e, T32q).
3. `git gc` / `git pack-refs` pass while `branch -D`, `update-ref -d <oid>` and `branch -m` of a packed base stay blocked, and a transaction that lists a harmless ref before a base is vetoed whole, stdin being drained whole before the loop (T32a-f, T32k-n).
4. `deliver` refuses in this order and tags nothing: not vendor, version allowlist, tag exists locally, tag exists on origin, `alphalink/latest` lags origin (tracked or not), HEAD already carries an `alphalink/*` tag, `debian/changelog` names another version. The lag check also works without upstream tracking (it compares with `origin/alphalink/latest`, T30u). It never merges, never tags patch branches, pushes only its own tag (explicitly, auto-push mode only; T30e, T30t).
5. commit-msg: after any edit the message has exactly one `Alphalink:` and exactly one `Gbp-Pq: Topic` line, other trailers kept, empty message still aborts, merge/detached/standard/unsafe name untouched (T33).
6. `init --vendor` needs only a commit (detached allowed), creates both bases in one transaction, refuses when the marker (local or remote) or either base exists (T29).

---

### Task 1: Tests first (T26-T33 rewritten) and Run A

**Files:**
- Modify: `lib/gitflow-test.sh` (helper `vendorrepo`, lines 25-32; sections T26-T31, lines 627-817; T32 vendor part and T33, lines 830-882). T19, T23k, T32a-T32f (lines 818-829) stay byte-identical.
- Do NOT touch `lib/gitflow.sh`, `githooks/`, `.githooks/` here.

**Interfaces:**
- Consumes: `newrepo`, `hookon`, `chk`, `ok`, `no`, `packs_clean`, `HOOKSH`, `gitflow_*`, `_gitflow_*` (existing).
- Produces: `vendorrepo <name>` (upstream history on `master`, `upstream/latest` and `alphalink/latest` at HEAD, one extra commit on `alphalink/latest`, hooks off); tests T26-T33 as listed below.

- [ ] **Step 1: Replace the helper (lines 25-32)**

Replace from `# vendorrepo <name> [prod] ...` through the line `git checkout -q "$p"; }` with:

```bash
# vendorrepo <name> → upstream history on master plus the two vendor bases at
# HEAD (upstream/latest, alphalink/latest) and one extra commit on
# alphalink/latest, so a branch forked from upstream/latest is NOT a
# descendant of alphalink/latest. Hooks off.
vendorrepo() { newrepo "$1"; git symbolic-ref HEAD refs/heads/master; \
               echo up > up.txt; git add up.txt; git commit -q -m "upstream 1"; \
               git branch upstream/latest; git branch alphalink/latest; \
               git checkout -q alphalink/latest; echo d > dev.txt; git add dev.txt; git commit -q -m "dev 1"; \
               git checkout -q master; }
```

- [ ] **Step 2: Replace T26-T31 (lines 627-817)**

Replace from `echo "T26 — vendor model detection ...` through the line `git reset -q --hard` that follows `chk "T31e ..."` (line 816) with:

```bash
echo "T26 — vendor model detection (ref alphalink/latest, local or remote-tracking)"
newrepo vstd; echo a>a; git add a; git commit -q -m a; git branch develop
chk "T26a standard repo (develop, no alphalink/latest) → standard" '[ "$(gitflow_model)" = standard ]'
vendorrepo vdet
chk "T26b local alphalink/latest → vendor" '[ "$(gitflow_model)" = vendor ] && _gitflow_vendor_local'
newrepo vremote; echo a>a; git add a; git commit -q -m a
git update-ref refs/remotes/origin/alphalink/latest HEAD
chk "T26c remote-tracking alphalink/latest only → vendor, no local marker" '[ "$(gitflow_model)" = vendor ] && ! _gitflow_vendor_local'
newrepo vpersonal; echo a>a; git add a; git commit -q -m a; git branch develop; git branch alphalink/feature/x; git branch upstream/latest
chk "T26d personal fork of a standard repo (no alphalink/latest) → standard" '[ "$(gitflow_model)" = standard ]'
cd "$WORK/vdet" || exit 1
chk "T26e CLI model verb" '[ "$(bash "$HERE/gitflow.sh" model)" = vendor ]'

echo "T27 — vendor predicates"
cd "$WORK/vdet" || exit 1
chk "T27a type alphalink/feature"           '[ "$(gitflow_branch_type alphalink/feature/x)" = feature ]'
chk "T27b type alphalink/backport"          '[ "$(gitflow_branch_type alphalink/backport/x)" = backport ]'
chk "T27c type alphalink/latest = develop"  '[ "$(gitflow_branch_type alphalink/latest)" = develop ]'
chk "T27d type upstream/latest"             '[ "$(gitflow_branch_type upstream/latest)" = upstream ]'
chk "T27e plain feature/x in a vendor fork = other" '[ "$(gitflow_branch_type feature/x)" = other ]'
chk "T27f protected: alphalink/latest and upstream/latest" \
    'gitflow_protected_base alphalink/latest && gitflow_protected_base upstream/latest'
chk "T27g local marker: develop, main, master and a patch branch are open" \
    '! gitflow_protected_base develop && ! gitflow_protected_base main && ! gitflow_protected_base master && ! gitflow_protected_base alphalink/feature/x'
chk "T27h base feature bugfix backport release = upstream/latest" \
    '[ "$(gitflow_base_for feature) $(gitflow_base_for bugfix) $(gitflow_base_for backport) $(gitflow_base_for release)" = "upstream/latest upstream/latest upstream/latest upstream/latest" ]'
chk "T27i base chore = alphalink/latest"    '[ "$(gitflow_base_for chore)" = alphalink/latest ]'
chk "T27j hotfix refused in a vendor fork"  '! gitflow_base_for hotfix >/dev/null 2>&1'
chk "T27k no prod or pre-DEP-14 vendor name is a base" \
    'pn=0; for n in master main develop upstream; do gitflow_protected_base "alphalink/$n" && pn=1; done; [ $pn -eq 0 ]'
chk "T27l resolvers: one vendor base" '[ "$(_gitflow_main) $(_gitflow_develop)" = "alphalink/latest alphalink/latest" ]'
cd "$WORK/vremote" || exit 1
chk "T27m remote-only marker: develop and main stay protected, vendor bases too" \
    'gitflow_protected_base develop && gitflow_protected_base main && gitflow_protected_base alphalink/latest && gitflow_protected_base upstream/latest'
cd "$WORK/vstd" || exit 1
chk "T27n standard resolvers unchanged" '[ "$(_gitflow_main) $(_gitflow_develop)" = "main develop" ]'

echo "T28 — vendor start / finish / delete"
vendorrepo vflow; git branch develop    # a legacy plain develop that must never be touched
legacy_dev="$(git rev-parse develop)"
gitflow_start feature px >/dev/null 2>&1
chk "T28a start → alphalink/feature/px"              '[ "$(git symbolic-ref --short HEAD)" = alphalink/feature/px ]'
chk "T28b … forked from upstream/latest, not alphalink/latest" 'git merge-base --is-ancestor upstream/latest HEAD && ! git merge-base --is-ancestor alphalink/latest HEAD'
echo p>p.txt; git add p.txt; git commit -q -m "patch p"
base_before="$(git rev-parse upstream/latest)"
gitflow_finish >/dev/null 2>&1
chk "T28c finish merged into alphalink/latest"       'grep -q "Merge alphalink/feature/px into alphalink/latest" < <(git log alphalink/latest --oneline)'
chk "T28d patch branch kept, HEAD back on it"        'git rev-parse --verify -q refs/heads/alphalink/feature/px >/dev/null && [ "$(git symbolic-ref --short HEAD)" = alphalink/feature/px ]'
chk "T28e upstream/latest untouched"                 "[ \"\$(git rev-parse upstream/latest)\" = \"$base_before\" ]"
chk "T28f legacy plain develop never touched"        "[ \"\$(git rev-parse develop)\" = \"$legacy_dev\" ]"
# upstream bump in progress: new upstream base, a release on it, a patch on it
git checkout -q master; echo up2 >> up.txt; git commit -q -am "upstream 2"
git update-ref refs/heads/upstream/latest HEAD
git branch alphalink/release/2.0 upstream/latest
git checkout -q -b alphalink/feature/py upstream/latest; echo q>q.txt; git add q.txt; git commit -q -m "patch q"
dev_before="$(git rev-parse alphalink/latest)"
gitflow_finish >/dev/null 2>&1
chk "T28g bump: merged into the release on the new base" 'grep -q "Merge alphalink/feature/py into alphalink/release/2.0" < <(git log alphalink/release/2.0 --oneline)'
chk "T28h bump: alphalink/latest (old base) untouched" "[ \"\$(git rev-parse alphalink/latest)\" = \"$dev_before\" ]"
git checkout -q -b alphalink/feature/old alphalink/latest; echo o>o.txt; git add o.txt; git commit -q -m old
old_rc=0; gitflow_finish >/dev/null 2>&1 || old_rc=$?
chk "T28i branch not on upstream/latest → rc 2"      "[ $old_rc -eq 2 ]"
git checkout -q alphalink/feature/py
chk "T28j assertion: short form 'feature py' accepted" 'gitflow_finish feature py >/dev/null 2>&1'
chk "T28k assertion: wrong name refused"             '! gitflow_finish feature nope >/dev/null 2>&1'
gitflow_start chore c1 >/dev/null 2>&1
chk "T28l chore → alphalink/chore/c1 off alphalink/latest" '[ "$(git symbolic-ref --short HEAD)" = alphalink/chore/c1 ] && git merge-base --is-ancestor alphalink/latest HEAD'
echo c>c.txt; git add c.txt; git commit -q -m chore
gitflow_finish >/dev/null 2>&1
chk "T28m chore merged into alphalink/latest and deleted" 'grep -q "Merge alphalink/chore/c1 into alphalink/latest" < <(git log alphalink/latest --oneline) && ! git rev-parse --verify -q refs/heads/alphalink/chore/c1 >/dev/null'
git checkout -q alphalink/release/2.0
rel_rc=0; gitflow_finish >/dev/null 2>&1 || rel_rc=$?
chk "T28n release finish refused (rc 2)"             "[ $rel_rc -eq 2 ]"
git checkout -q alphalink/latest
d_rc=0; gitflow_delete alphalink/feature/px >/dev/null 2>&1 || d_rc=$?
chk "T28o delete a patch branch → rc 7, kept"        "[ $d_rc -eq 7 ] && git rev-parse --verify -q refs/heads/alphalink/feature/px >/dev/null"
b_rc=0; gitflow_delete alphalink/latest >/dev/null 2>&1 || b_rc=$?
chk "T28p delete alphalink/latest → rc 6"            "[ $b_rc -eq 6 ]"
u_rc=0; gitflow_delete upstream/latest >/dev/null 2>&1 || u_rc=$?
chk "T28w delete upstream/latest → rc 6"             "[ $u_rc -eq 6 ]"
chk "T28s start hotfix refused"                      '! gitflow_start hotfix h >/dev/null 2>&1'
chk "T28t start with an unsafe name refused"         '! gitflow_start feature "bad name" >/dev/null 2>&1 && ! git rev-parse --verify -q "refs/heads/alphalink/feature/bad name" >/dev/null 2>&1'
chk "T28v start with a git-invalid name refused, HEAD unmoved" 'h0=$(git symbolic-ref HEAD); ! gitflow_start feature "a..b" >/dev/null 2>&1 && [ "$(git symbolic-ref HEAD)" = "$h0" ]'
chk "T28u CLI type verb knows backport in a vendor fork" 'bash "$HERE/gitflow.sh" type alphalink/backport/x | grep -qx backport'
cd "$WORK/vremote" || exit 1
# shellcheck disable=SC2034  # read by the deferred chk evals
rs_out="$(gitflow_start chore x 2>&1)"; rs_rc=$?
chk "T28q fresh clone: missing local base → rc 3, prints git switch -c … --track origin/…" "[ $rs_rc -eq 3 ] && printf '%s' \"\$rs_out\" | grep -qF 'git switch -c alphalink/latest --track origin/alphalink/latest'"
vendorrepo vdwim
git branch -D upstream/latest >/dev/null 2>&1
git update-ref refs/remotes/upstream/latest HEAD   # a remote NAMED upstream: DWIM would resolve upstream/latest to it
dw_rc=0; gitflow_start feature z >/dev/null 2>&1 || dw_rc=$?
chk "T28r remote named upstream: missing local upstream/latest → rc 3, nothing created" "[ $dw_rc -eq 3 ] && ! git rev-parse --verify -q refs/heads/alphalink/feature/z >/dev/null"

echo "T29 — init: standard init refused in a vendor fork, init --vendor creates the two bases"
newrepo vinit; git symbolic-ref HEAD refs/heads/master; echo u>u; git add u; git commit -q -m up
git remote add origin https://example.invalid/upstream/project.git
# shellcheck disable=SC2034
iv_out="$(gitflow_init --vendor 2>&1)"
chk "T29a both bases at HEAD" \
    'h=$(git rev-parse HEAD); [ "$(git rev-parse alphalink/latest)" = "$h" ] && [ "$(git rev-parse upstream/latest)" = "$h" ]'
chk "T29b no file, no commit, master kept"  '[ -z "$(git status --porcelain)" ] && [ "$(git rev-list --count HEAD)" = 1 ] && [ ! -e .gitignore ] && [ ! -d .githooks ] && git rev-parse --verify -q refs/heads/master >/dev/null'
chk "T29h next steps name origin's URL"     'printf "%s" "$iv_out" | grep -q "origin = https://example.invalid/upstream/project.git"'
chk "T29i next steps recommend the upstreamvcs remote name" 'printf "%s" "$iv_out" | grep -q upstreamvcs'
chk "T29c second run refused"               '! gitflow_init --vendor >/dev/null 2>&1'
std_rc=0; gitflow_init >/dev/null 2>&1 || std_rc=$?
chk "T29d standard init refused (rc 2), master not renamed, no develop" "[ $std_rc -eq 2 ] && git rev-parse --verify -q refs/heads/master >/dev/null && ! git rev-parse --verify -q refs/heads/main >/dev/null && ! git rev-parse --verify -q refs/heads/develop >/dev/null"
newrepo vinitany; git symbolic-ref HEAD refs/heads/trunk; echo u>u; git add u; git commit -q -m up
bash "$HERE/gitflow.sh" init --vendor >/dev/null 2>&1
chk "T29e any current branch name works (CLI)" 'git rev-parse --verify -q refs/heads/alphalink/latest >/dev/null && git rev-parse --verify -q refs/heads/upstream/latest >/dev/null'
newrepo vinitdet; echo u>u; git add u; git commit -q -m up; git checkout -q --detach
gitflow_init --vendor >/dev/null 2>&1
chk "T29f detached HEAD works: only a commit is required" 'git rev-parse --verify -q refs/heads/alphalink/latest >/dev/null && git rev-parse --verify -q refs/heads/upstream/latest >/dev/null'
newrepo vinitarg; git symbolic-ref HEAD refs/heads/master; echo u>u; git add u; git commit -q -m up
chk "T29g extra argument refused, nothing created" '! gitflow_init --vendor extra >/dev/null 2>&1 && [ -z "$(git for-each-ref refs/heads/alphalink refs/heads/upstream)" ]'
newrepo vinitup; git symbolic-ref HEAD refs/heads/master; echo u>u; git add u; git commit -q -m up; git branch upstream/latest
chk "T29j an existing upstream/latest refuses, alphalink/latest not created" '! gitflow_init --vendor >/dev/null 2>&1 && ! git rev-parse -q --verify refs/heads/alphalink/latest >/dev/null'
newrepo vinitmk; git symbolic-ref HEAD refs/heads/master; echo u>u; git add u; git commit -q -m up
git update-ref refs/remotes/origin/alphalink/latest HEAD
chk "T29k a remote-only marker refuses, nothing created" '! gitflow_init --vendor >/dev/null 2>&1 && [ -z "$(git for-each-ref refs/heads/alphalink refs/heads/upstream)" ]'
newrepo vinitempty
chk "T29l no commit yet → refused, nothing created" '! gitflow_init --vendor >/dev/null 2>&1 && [ -z "$(git for-each-ref refs/heads)" ]'

echo "T30 — vendor deliver: annotated tag on alphalink/latest, no merge, no patch tags, tag pushed by deliver (auto mode)"
vendorrepo vdel
bare="$WORK/vdel.git"; git init -q --bare "$bare"; git remote add origin "$bare"
git push -q origin alphalink/latest upstream/latest 2>/dev/null
gitflow_start feature a >/dev/null 2>&1; echo a>fa; git add fa; git commit -q -m fa; gitflow_finish >/dev/null 2>&1
latest_before="$(git rev-parse alphalink/latest)"
# shellcheck disable=SC2034  # read by the deferred chk evals
del_out="$(gitflow_deliver 1.15.0-alphalink2~rc1 2>"$WORK/del.err")"
chk "T30a annotated tag, ~ mangled to _"         '[ "$(git cat-file -t refs/tags/alphalink/1.15.0-alphalink2_rc1)" = tag ]'
chk "T30b tag on the tip of alphalink/latest, no merge commit" "[ \"\$(git rev-parse 'refs/tags/alphalink/1.15.0-alphalink2_rc1^{commit}')\" = $latest_before ] && [ \"\$(git rev-parse alphalink/latest)\" = $latest_before ]"
chk "T30c stdout = the tag"                      '[ "$del_out" = alphalink/1.15.0-alphalink2_rc1 ]'
chk "T30d tag message = the version"             '[ "$(git tag -l --format="%(contents:subject)" alphalink/1.15.0-alphalink2_rc1)" = "1.15.0-alphalink2~rc1" ]'
chk "T30e auto-push mode: deliver pushed its own tag to origin" '[ -n "$(git ls-remote --tags origin refs/tags/alphalink/1.15.0-alphalink2_rc1)" ]'
chk "T30f no patch tag created"                  '[ -z "$(git tag -l "alphalink/patches/*")" ]'
dup_rc=0; gitflow_deliver 1.15.0-alphalink2~rc1 >/dev/null 2>&1 || dup_rc=$?
chk "T30g same version again → rc 2"             "[ $dup_rc -eq 2 ]"
# shellcheck disable=SC2034
nn_err="$(gitflow_deliver 1.15.0-alphalink3 2>&1 >/dev/null)"; nn_rc=$?
chk "T30h HEAD already carries a delivery tag → rc 2, 'nothing new', no tag" "[ $nn_rc -eq 2 ] && ! git rev-parse -q --verify refs/tags/alphalink/1.15.0-alphalink3 >/dev/null && printf '%s' \"\$nn_err\" | grep -q 'nothing new'"
gitflow_start chore c9 >/dev/null 2>&1; echo z>z9; git add z9; git commit -q -m z9; gitflow_finish >/dev/null 2>&1
git -C "$bare" tag alphalink/9.9 "$(git rev-parse alphalink/latest)"   # after the finish: a pull would fetch it otherwise
chk "T30i tag already on origin → refused"       '! gitflow_deliver 9.9 >/dev/null 2>&1 && ! git rev-parse -q --verify refs/tags/alphalink/9.9 >/dev/null'
other="$WORK/vdel-other"; git clone -q "$bare" "$other" 2>/dev/null
( cd "$other" && git config core.hooksPath /dev/null && git config user.email o@o && git config user.name o \
  && git checkout -q alphalink/latest && echo x>x && git add x && git commit -q -m "from elsewhere" && git push -q origin alphalink/latest 2>/dev/null )
gitflow_deliver 1.15.0-alphalink4 >/dev/null 2>&1
chk "T30j deliver syncs alphalink/latest from origin first" '[ "$(git rev-parse "refs/tags/alphalink/1.15.0-alphalink4^{commit}")" = "$(git -C "$bare" rev-parse alphalink/latest)" ]'
git checkout -q alphalink/latest; echo l>lloc; git add lloc; git -c core.hooksPath=/dev/null commit -q -m "local only"
( cd "$other" && git pull -q origin alphalink/latest 2>/dev/null; echo y>y && git add y && git commit -q -m "origin only" && git push -q origin alphalink/latest 2>/dev/null )
latest_before="$(git rev-parse alphalink/latest)"
div_rc=0; gitflow_deliver 1.15.0-alphalink5 >/dev/null 2>&1 || div_rc=$?
chk "T30k alphalink/latest diverged from origin → rc 2, no tag, branch unmoved" "[ $div_rc -eq 2 ] && ! git rev-parse -q --verify refs/tags/alphalink/1.15.0-alphalink5 >/dev/null && [ \"\$(git rev-parse alphalink/latest)\" = $latest_before ]"
for bad in "1.0 beta" "v1.0" "1.0^" '1.0;rm' ""; do
  chk "T30l version '$bad' refused by the allowlist" "{ gitflow_deliver '$bad' 2>&1 >/dev/null || true; } | grep -qE 'must start with a digit|Debian version characters only'"
done
chk "T30m mangle 2:1.2~rc1-1" '[ "$(_gitflow_dep14_mangle "2:1.2~rc1-1")" = "2%1.2_rc1-1" ]'
chk "T30n mangle 1...2."      '[ "$(_gitflow_dep14_mangle "1...2.")" = "1.#.#.2.#" ]'
chk "T30o mangle 1.lock"      '[ "$(_gitflow_dep14_mangle "1.lock")" = "1.#lock" ]'
vendorrepo vdelm; bare2="$WORK/vdelm.git"; git init -q --bare "$bare2"; git remote add origin "$bare2"
git push -q origin alphalink/latest upstream/latest 2>/dev/null; git config gitflow.autopush false
git checkout -q alphalink/latest; echo a>ah; git add ah; git commit -q -m "ahead of origin"
# shellcheck disable=SC2034
mn_err="$(gitflow_deliver 2.1 2>&1 >/dev/null)"; mn_rc=$?
chk "T30t manual-push mode, no tracking, HEAD ahead of origin: tagged, branch push and tag push commands printed, nothing pushed" "[ $mn_rc -eq 0 ] && ! git rev-parse -q --verify 'alphalink/latest@{u}' >/dev/null 2>&1 && [ \"\$(git cat-file -t refs/tags/alphalink/2.1)\" = tag ] && printf '%s' \"\$mn_err\" | grep -qF 'git push origin alphalink/latest' && printf '%s' \"\$mn_err\" | grep -qF 'git push origin refs/tags/alphalink/2.1' && [ -z \"\$(git ls-remote --tags origin 'refs/tags/alphalink/*')\" ]"
oth2="$WORK/vdelm-other"; git clone -q "$bare2" "$oth2" 2>/dev/null
( cd "$oth2" && git config core.hooksPath /dev/null && git config user.email o@o && git config user.name o \
  && git checkout -q alphalink/latest && echo x>x && git add x && git commit -q -m "from elsewhere" && git push -q origin alphalink/latest 2>/dev/null )
# no fetch here: deliver itself fetches origin's alphalink/latest (no upstream tracking)
lg_rc=0
# shellcheck disable=SC2034  # read by the deferred chk evals
lg_err="$(gitflow_deliver 2.2 2>&1 >/dev/null)" || lg_rc=$?
chk "T30u no tracking, origin/alphalink/latest ahead → rc 2 'behind or diverged', no tag" "[ $lg_rc -eq 2 ] && ! git rev-parse -q --verify refs/tags/alphalink/2.2 >/dev/null && printf '%s' \"\$lg_err\" | grep -q 'behind or diverged'"
cd "$WORK/vstd" || exit 1
chk "T30p standard repo → deliver refused" '! gitflow_deliver 1.0 >/dev/null 2>&1'
vendorrepo vdelcl; git checkout -q alphalink/latest; mkdir debian
printf 'accel-ppp (1:2.0~rc1-1) bookworm; urgency=medium\n\n  * x\n' > debian/changelog
git add debian/changelog; git commit -q -m changelog
cl_rc=0
# shellcheck disable=SC2034  # read by the deferred chk evals
cl_err="$(gitflow_deliver 2.0 2>&1 >/dev/null)" || cl_rc=$?
chk "T30q changelog names another version → rc 2, no tag, names debian/changelog" "[ $cl_rc -eq 2 ] && [ -z \"\$(git tag -l 'alphalink/*')\" ] && printf '%s' \"\$cl_err\" | grep -q debian/changelog"
printf 'garbage\n' > debian/changelog; git commit -q -am "broken changelog"
chk "T30r changelog first line without parentheses → refused, no tag" '! gitflow_deliver 2.0 >/dev/null 2>&1 && [ -z "$(git tag -l "alphalink/*")" ]'
printf 'accel-ppp (1:2.0~rc1-1) bookworm; urgency=medium\n' > debian/changelog; git commit -q -am "changelog ok"
# shellcheck disable=SC2034  # read by the deferred chk evals
cl_out="$(gitflow_deliver '1:2.0~rc1-1' 2>/dev/null)"
chk "T30s changelog matches → tag alphalink/1%2.0_rc1-1 (epoch and tilde mangled)" '[ "$cl_out" = "alphalink/1%2.0_rc1-1" ] && [ "$(git cat-file -t "refs/tags/alphalink/1%2.0_rc1-1")" = tag ]'

echo "T31 — vendor pre-commit: bases blocked with no allowlist, Claude's files refused, coherent with the lib"
vendorrepo vpc; git branch develop; git branch main; gitflow_install_hook
for br in alphalink/latest upstream/latest alphalink/feature/x alphalink/chore/c develop main master feature/x; do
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
git checkout -q alphalink/latest
printf 'x\n' >> up.txt; git add up.txt
# shellcheck disable=SC2034
pc_out="$("$HOOKSH" .githooks/pre-commit 2>&1)"
chk "T31c message names the vendor base" "printf '%s\n' \"\$pc_out\" | grep -qx \"gitflow pre-commit: BLOCKED — direct commit on 'alphalink/latest' (vendor fork base).\""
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
git update-ref refs/remotes/fork/alphalink/latest HEAD   # vendor marker on a remote only
git checkout -q develop; echo x>>a; git add a
chk "T31e remote-only marker: develop still protected" '! "$HOOKSH" .githooks/pre-commit 2>/dev/null'
git reset -q --hard
chk "T31f no pre-DEP-14 vendor name in the lib source or in any emitted hook" '! grep -qE "(alphalink|[$]GITFLOW_VENDOR|[$]v|<vendor>)/(master|main|develop|upstream)" "$HERE/gitflow.sh" "$WORK"/emit-*'
```

- [ ] **Step 3: Replace the T32 vendor part and T33 (lines 830-882)**

Keep lines 818-829 (T32 header, T32a-T32f) exactly as they are. Replace from `vendorrepo vrt; git branch develop; gitflow_install_hook` (line 830) through the line `chk "T33j standard repo: no trailer" ...` (line 882) with:

```bash
vendorrepo vrt; git branch develop; gitflow_install_hook
git checkout -q -b alphalink/feature/w upstream/latest
chk "T32g vendor: legacy develop deletable"      'git branch -D develop >/dev/null 2>&1 && ! git rev-parse --verify -q refs/heads/develop >/dev/null'
chk "T32h vendor: alphalink/latest delete blocked" '! git branch -D alphalink/latest >/dev/null 2>&1 && git rev-parse --verify -q refs/heads/alphalink/latest >/dev/null'
chk "T32i vendor: upstream/latest delete blocked" '! git branch -D upstream/latest >/dev/null 2>&1 && git rev-parse --verify -q refs/heads/upstream/latest >/dev/null'
chk "T32j vendor: update-ref -d alphalink/latest blocked" '! git update-ref -d refs/heads/alphalink/latest >/dev/null 2>&1 && git rev-parse --verify -q refs/heads/alphalink/latest >/dev/null'
chk "T32k vendor: pack-refs prunes the loose vendor bases, no BLOCKED" 'packs_clean pack-refs alphalink/latest upstream/latest'
chk "T32l vendor: packed alphalink/latest branch -D blocked" '! git branch -D alphalink/latest >/dev/null 2>&1 && git rev-parse --verify -q refs/heads/alphalink/latest >/dev/null'
oid="$(git rev-parse upstream/latest)"
chk "T32m vendor: packed upstream/latest, update-ref -d <oid> and rename blocked" "! git update-ref -d refs/heads/upstream/latest $oid >/dev/null 2>&1 && ! git branch -m upstream/latest upstream/other >/dev/null 2>&1 && git rev-parse --verify -q refs/heads/upstream/latest >/dev/null"
git branch tmpx
chk "T32n vendor: a harmless ref first, a base second, one transaction → blocked, nothing deleted" "! printf 'start\\ndelete refs/heads/tmpx\\ndelete refs/heads/upstream/latest\\nprepare\\ncommit\\n' | git update-ref --stdin >/dev/null 2>&1 && git rev-parse --verify -q refs/heads/tmpx >/dev/null && git rev-parse --verify -q refs/heads/upstream/latest >/dev/null"
newrepo vmig; echo a>a; hookon; gitflow_init >/dev/null 2>&1
git branch alphalink/latest develop; git branch upstream/latest main
git checkout -q alphalink/latest
chk "T32o migration: once alphalink/latest exists locally, old develop and main delete" 'git branch -D develop >/dev/null 2>&1 && git branch -D main >/dev/null 2>&1'
newrepo stdal; echo a>a; hookon; gitflow_init >/dev/null 2>&1; git branch upstream/latest
chk "T32p standard repo: upstream/latest is not a base, deletable" 'git branch -D upstream/latest >/dev/null 2>&1'
newrepo rtr; echo a>a; hookon; gitflow_init >/dev/null 2>&1
git update-ref refs/remotes/fork/alphalink/latest HEAD
gitflow_start feature r >/dev/null 2>&1
chk "T32q remote-only marker: develop delete still blocked" '! git branch -D develop >/dev/null 2>&1 && git rev-parse --verify -q refs/heads/develop >/dev/null'
echo "T33 — commit-msg: Alphalink and Gbp-Pq trailers on vendor patch branches only"
vendorrepo vtr; gitflow_install_hook
ed1="$WORK/ed-subject.sh"; printf '#!/bin/sh\n{ echo "fix the thing"; echo; echo body; cat "$1"; } > "$1.n" && mv "$1.n" "$1"\n' > "$ed1"; chmod +x "$ed1"
git checkout -q -b alphalink/feature/ppp_proxy upstream/latest
echo a>t1; git add t1; GIT_EDITOR="$ed1" git commit -q
chk "T33a editor commit: subject kept, both trailers in the trailer block" \
    '[ "$(git log -1 --format=%s)" = "fix the thing" ] && [ "$(git log -1 --format="%(trailers:key=Alphalink,valueonly,separator=%x2C)")" = feature/ppp_proxy ] && [ "$(git log -1 --format="%(trailers:key=Gbp-Pq,valueonly,separator=%x2C)")" = "Topic feature/ppp_proxy" ]'
echo b>t2; git add t2
chk "T33b empty message still aborts the commit" '! GIT_EDITOR=true git commit -q >/dev/null 2>&1 && [ "$(git log -1 --format=%s)" = "fix the thing" ]'
git commit -q -m t2 -m "$(printf 'Alphalink: feature/one\nAlphalink: feature/two\nGbp-Pq: Topic feature/one\nGbp-Pq: Topic bugfix/two\nGbp-Pq: Name 0001-keep.patch\nSigned-off-by: A <a@b>')"
chk "T33c two wrong trailers of each key → exactly one Alphalink and one Gbp-Pq: Topic, other trailer kept" \
    '[ "$(git log -1 --format=%B | grep -c "^Alphalink:")" = 1 ] && [ "$(git log -1 --format=%B | grep -c "^Gbp-Pq: Topic")" = 1 ] && git log -1 --format=%B | grep -qx "Alphalink: feature/ppp_proxy" && git log -1 --format=%B | grep -qx "Gbp-Pq: Topic feature/ppp_proxy" && git log -1 --format=%B | grep -qx "Gbp-Pq: Name 0001-keep.patch" && git log -1 --format=%B | grep -q "^Signed-off-by: A"'
git commit -q --amend --no-edit
chk "T33d amend keeps exactly one of each" '[ "$(git log -1 --format=%B | grep -c "^Alphalink:")" = 1 ] && [ "$(git log -1 --format=%B | grep -c "^Gbp-Pq: Topic")" = 1 ]'
git checkout -q -b alphalink/backport/fix1 upstream/latest; echo c>t5; git add t5; git commit -q -m t5
chk "T33e backport branch → backport/fix1 on both trailers" '[ "$(git log -1 --format="%(trailers:key=Alphalink,valueonly,separator=%x2C)")" = backport/fix1 ] && [ "$(git log -1 --format="%(trailers:key=Gbp-Pq,valueonly,separator=%x2C)")" = "Topic backport/fix1" ]'
git checkout -q -b alphalink/chore/c alphalink/latest; echo c>t3; git add t3; git commit -q -m t3
chk "T33f no trailer on a chore" '! git log -1 --format=%B | grep -qE "^(Alphalink|Gbp-Pq):"'
git checkout -q -b side alphalink/feature/ppp_proxy; echo s>t6; git add t6; git commit -q -m side
git checkout -q alphalink/feature/ppp_proxy; git merge -q --no-ff -m "merge side" side
chk "T33g merge commit: no trailer" '! git log -1 --format=%B | grep -qE "^(Alphalink|Gbp-Pq):"'
git checkout -q --detach; echo d>t4; git add t4
chk "T33h detached HEAD: commit ok, no trailer" 'git commit -q -m t4 && ! git log -1 --format=%B | grep -qE "^(Alphalink|Gbp-Pq):"'
git checkout -q -b "alphalink/feature/bad@name" upstream/latest; echo e>t7; git add t7
chk "T33i unsafe name: commit ok, no trailer" 'git commit -q -m t7 && ! git log -1 --format=%B | grep -qE "^(Alphalink|Gbp-Pq):"'
git checkout -q alphalink/feature/ppp_proxy
printf 'direct run\n' > "$WORK/msg"
chk "T33k the hook under dash writes both trailers" '"$HOOKSH" .githooks/commit-msg "$WORK/msg" && grep -qx "Alphalink: feature/ppp_proxy" "$WORK/msg" && grep -qx "Gbp-Pq: Topic feature/ppp_proxy" "$WORK/msg"'
newrepo vtrstd; echo a>a; git add a; git commit -q -m a; git branch develop; gitflow_install_hook
git checkout -q -b alphalink/feature/x; echo f>f; git add f; git commit -q -m f
chk "T33j standard repo: no trailer" '! git log -1 --format=%B | grep -qE "^(Alphalink|Gbp-Pq):"'
```

- [ ] **Step 4: Syntax and lint the test file, nothing else**

Run: `bash -n lib/gitflow-test.sh && shellcheck -x lib/gitflow-test.sh`
Expected: no output (the file's own `# shellcheck disable=SC2016` header and the inline `disable=SC2034` comments cover the eval-read variables; if shellcheck flags a variable the new blocks read only inside a `chk` string, add the same `# shellcheck disable=SC2034` line above its assignment, as the neighbours do).

- [ ] **Step 5 (controller): Run A (red)**

The controller runs this with the Bash tool's `run_in_background: true` (about 35 minutes through make, which buffers the output; a foreground call times out at 10 minutes) and reads the log when notified. The implementer stops before this step. Nothing writes `lib/gitflow.sh`, `lib/gitflow-test.sh`, `githooks/` or `.githooks/` while a run is in flight (bash reads a script as it runs it).

Run: `cd /Users/b.chanot/Documents/claude && make test suite=lib/gitflow-test.sh 2>&1 | tee .superpowers/sdd/2026-11-30-gitflow-vendor-dep14/runA.log | tail -3`
Then: `grep '^  FAIL' .superpowers/sdd/2026-11-30-gitflow-vendor-dep14/runA.log | awk '{print $2}' | sort | uniq -c`

Expected: the result line is `==== RESULT: N passed, 68 failed ====` and the FAIL ids are exactly these 68 (id, count):

```
T26: b c e                                   (3)
T27: a b c d e f g h i j l m                 (12; k and n pass)
T28: a c d f g j l m o p q u w               (13; b e h i k n r s t v pass)
T29: a e f i j k                             (6; b c d g h l pass)
T30: a b c d e h j q s t u, and l x5      (16; f g i k m n o p r pass)
T31: b x3, c, f                              (5; a x8, d, e pass)
T32: g h i j l m n o                         (8; a-f, k, p, q pass)
T33: a c d e k                               (5; b f g h i j pass)
```

Every FAIL outside T26-T33, or a different count in the lists above, means stop and read the check (the vacuous passes come from negative checks that the old lib satisfies by refusing everything). Do not edit lib code in this task.

- [ ] **Step 6: No commit.** Task 2 commits the tests together with the lib.

---

### Task 2: Lib and emitters to DEP-14 names, Run B

**Files:**
- Modify: `lib/gitflow.sh`, through a working copy `$NEW` (blocks below; line numbers are those of the unedited file at HEAD `2b8862d`, +2 after Step 2; apply BOTTOM-UP after Step 2 and anchor on the quoted first and last lines)
- Do NOT touch `githooks/`, `.githooks/`.

**Interfaces:**
- Produces: constants `GITFLOW_VENDOR_LATEST` (`alphalink/latest`), `GITFLOW_VENDOR_UPSTREAM` (`upstream/latest`); `gitflow_model` marker = `alphalink/latest`; `_gitflow_vendor_prod` and `_gitflow_patch_tip` removed; `_gitflow_main`/`_gitflow_develop` both `alphalink/latest` in a vendor fork; new `_gitflow_bases_text`; `gitflow_deliver <version>` (stdout tag name, rc 2 refused, rc 1 git failure; rc 4 gone; pushes its own tag in auto-push mode); `_gitflow_lags_upstream <branch>` also compares with `origin/<branch>` when there is no upstream tracking; `_gitflow_init_vendor`; emitters pre-commit, reference-transaction, commit-msg; `gitflow_start` rc 3 hint `git switch -c <base> --track <remote>/<base>`.

**Why a working copy.** `lib/gitflow.sh` is live (symlinked): `hooks/session-start.sh` runs `reconcile-hooks` from it under `set -u` at every session start and rewrites the `.githooks/` of onboarded repos from its emitters. A lib saved half-way (an emitter that reads `$GITFLOW_VENDOR_LATEST` before the constant exists, a variable unset under `set -u`) emits hooks with an empty case list or aborts the reconcile, in every repo. So every edit below goes to `$NEW`, the copy is gated (Step 12), and ONE rename publishes it (Step 13).

- [ ] **Step 1: working copy**

```bash
cd /Users/b.chanot/Documents/claude
NEW="$(mktemp -d)/gitflow.sh"; cp -p lib/gitflow.sh "$NEW"; echo "$NEW"
```

Use the printed absolute path as the target of every Edit below (`$NEW` stands for it). Never edit `lib/gitflow.sh` itself before Step 13.

- [ ] **Step 2: constants FIRST, replace lines 19-24** (comment `# Vendor-fork mode (...` through `GITFLOW_VENDOR_TRAILER="Alphalink"`). This is the only edit that shifts lines (6 old lines become 8): every other step below is located by its quoted first and last lines, not by number, and the numbers given are those of the unedited file, +2 after this step.

Apply it before any emitter edit: no emitter of the copy may ever read a constant that is not defined above it.

```bash
# Vendor-fork mode (lib/gitflow-vendor.md): an Alphalink fork of an external
# project follows DEP-14: everything Alphalink under one ref namespace, the
# upstream base outside it. Detected by the ref <vendor>/latest, never by a
# config key (BDR-111, BDR-112). The trailer key marks every patch commit.
GITFLOW_VENDOR="alphalink"
GITFLOW_VENDOR_TRAILER="Alphalink"
GITFLOW_VENDOR_LATEST="$GITFLOW_VENDOR/latest"      # integration branch and vendor marker
GITFLOW_VENDOR_UPSTREAM="upstream/latest"           # upstream base, outside the vendor prefix
```

- [ ] **Step 3: commit-msg emitter, replace lines 911-944** (from the comment `# Emit the commit-msg hook (vendor fork, ...` through the closing `}` of `_gitflow_emit_commit_msg`):

```bash
# Emit the commit-msg hook (vendor fork, lib/gitflow-vendor.md): on
# <vendor>/(feature|bugfix|backport)/<name>, set the two trailers that mark
# every patch commit: "<Trailer>: <type>/<name>" (the fork's build refuses a
# patch without it) and "Gbp-Pq: Topic <type>/<name>" (gbp pq export groups
# the patches by topic). Every `Alphalink:` and `Gbp-Pq: Topic` line is
# replaced; `Gbp-Pq: Name` is kept (gbp pq import writes it, export reuses it).
# Both trailers are added in one interpret-trailers call. Runs after the editor, so a
# message left empty stays empty and git still aborts. Never fails a commit;
# does nothing in a standard repo, on a merge, or on a detached HEAD (rebase
# picks). `git am` runs no commit-msg.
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
LC_ALL=C
case "\${v#*/}" in ''|*[!A-Za-z0-9._-]*) exit 0 ;; esac
gd=\$(git rev-parse --git-dir 2>/dev/null) || exit 0
[ -f "\$gd/MERGE_HEAD" ] && exit 0
[ -n "\$(git for-each-ref --count=1 --format=x "refs/heads/$GITFLOW_VENDOR_LATEST" "refs/remotes/*/$GITFLOW_VENDOR_LATEST" 2>/dev/null)" ] || exit 0
git stripspace --strip-comments < "\$1" 2>/dev/null | grep -q . || exit 0
if sed '/^$GITFLOW_VENDOR_TRAILER:[[:space:]]/d;/^Gbp-Pq:[[:space:]]*Topic[[:space:]]/d' "\$1" > "\$1.gitflow" 2>/dev/null; then
  mv "\$1.gitflow" "\$1" || exit 0
else
  rm -f "\$1.gitflow"; exit 0
fi
git interpret-trailers --in-place --trailer "$GITFLOW_VENDOR_TRAILER: \$v" --trailer "Gbp-Pq: Topic \$v" "\$1" 2>/dev/null || true
exit 0
HOOK
}
```

- [ ] **Step 4: reference-transaction emitter, replace lines 840-909** (comment block `# Emit the reference-transaction hook: ...` through the closing `}` of `_gitflow_emit_reference_transaction`). Only the prod-pair rule goes: the `lines=$(cat)` drain and the `printf | { ...; } || exit 1` subshell stay as they are in the live lib:

```bash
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
    ml=\$(git for-each-ref --count=1 --format=x "refs/heads/$GITFLOW_VENDOR_LATEST" 2>/dev/null) || ml=error
    mr=\$(git for-each-ref --count=1 --format=x "refs/remotes/*/$GITFLOW_VENDOR_LATEST" 2>/dev/null) || mr=error
  fi
  case "\$ref" in
    refs/heads/$GITFLOW_MAIN|refs/heads/$GITFLOW_DEVELOP)
      [ "\$ml" = x ] && continue ;;            # vendor fork: upstream or legacy names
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
```

- [ ] **Step 5: pre-commit emitter, four single-line edits** inside `_gitflow_emit_pre_commit` (use Edit; each `old_string` is unique):

1. line 755, old: `# Vendor fork (lib/gitflow-vendor.md): the ref $GITFLOW_VENDOR/develop exists. In any vendor` → new: `# Vendor fork (lib/gitflow-vendor.md): the ref $GITFLOW_VENDOR_LATEST exists. In any vendor`
2. line 760, old: `ml=\$(git for-each-ref --count=1 --format=x "refs/heads/$GITFLOW_VENDOR/develop" 2>/dev/null) || ml=error` → new: `ml=\$(git for-each-ref --count=1 --format=x "refs/heads/$GITFLOW_VENDOR_LATEST" 2>/dev/null) || ml=error`
3. line 761, old: `mr=\$(git for-each-ref --count=1 --format=x "refs/remotes/*/$GITFLOW_VENDOR/develop" 2>/dev/null) || mr=error` → new: `mr=\$(git for-each-ref --count=1 --format=x "refs/remotes/*/$GITFLOW_VENDOR_LATEST" 2>/dev/null) || mr=error`
4. line 771, old: `  $GITFLOW_VENDOR/master|$GITFLOW_VENDOR/main|$GITFLOW_VENDOR/develop|$GITFLOW_VENDOR/upstream)` → new: `  $GITFLOW_VENDOR_LATEST|$GITFLOW_VENDOR_UPSTREAM)`

(Edits 2 and 3 appear once each in the pre-commit emitter; the reference-transaction and commit-msg emitters were already rewritten in Steps 3-4, so the strings are unique at this point.)

- [ ] **Step 6: `_gitflow_init_vendor`, replace lines 645-669** (comment block `# gitflow_init --vendor → ...` through the closing `}`):

```bash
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
  head="$(git rev-parse -q --verify HEAD)" || { echo "gitflow_init --vendor: no commit yet" >&2; return 2; }
  if [ "$(gitflow_model)" = vendor ] \
     || [ -n "$(git for-each-ref --count=1 --format=x "refs/heads/$latest" "refs/heads/$ubase")" ]; then
    echo "gitflow_init --vendor: already a vendor fork ($latest or $ubase exists) — nothing done" >&2; return 2
  fi
  printf 'start\ncreate refs/heads/%s %s\ncreate refs/heads/%s %s\nprepare\ncommit\n' \
         "$latest" "$head" "$ubase" "$head" | git update-ref --stdin >/dev/null \
    || { echo "gitflow_init --vendor: ref transaction failed — nothing created" >&2; return 1; }
  url="$(git remote get-url origin 2>/dev/null || echo none)"
  echo "gitflow: vendor fork ready — $latest and $ubase at ${head:0:10}" >&2
  echo "  origin = $url — the push hooks push there: it must be the Alphalink repo before gitflow.sh start; name upstream's remote 'upstreamvcs' (DEP-14), never 'upstream' (lib/gitflow-vendor.md)" >&2
}
```

- [ ] **Step 7: `_gitflow_patch_tip`, `_gitflow_lags_upstream`, `gitflow_deliver`: replace lines 511-590** (from the comment `# _gitflow_patch_tip <type>/<name> → ...` through the closing `}` of `gitflow_deliver`; `_gitflow_dep14_mangle` above it stays):

```bash
# _gitflow_lags_upstream <branch> → rc 0 (and says so) when the checked-out
# branch is behind or diverged from origin after the sync: it could not
# fast-forward. The reference is its upstream; without upstream tracking, the
# remote-tracking copy origin/<branch> when one exists (gitflow_deliver
# fetches it first when the branch has no upstream). A HEAD ahead of that
# reference is no refusal (rc 1), but the note says the branch must be pushed
# too: a tag pushed alone points at commits origin does not hold.
_gitflow_lags_upstream() {
  local ref='@{u}'
  if ! git rev-parse -q --verify '@{u}' >/dev/null 2>&1; then
    ref="refs/remotes/origin/$1"
    git rev-parse -q --verify "$ref" >/dev/null 2>&1 || return 1
  fi
  if [ "$(git rev-list --count "HEAD..$ref" 2>/dev/null || echo 0)" -gt 0 ]; then
    echo "gitflow_deliver: $1 is behind or diverged from origin — reconcile it with origin first (no tag)" >&2
    return 0
  fi
  if [ "$(git rev-list --count "$ref..HEAD" 2>/dev/null || echo 0)" -gt 0 ]; then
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
```

- [ ] **Step 8: `_gitflow_finish_vendor`, replace lines 421-453** (comment block `# Vendor-fork finish (...` through the closing `}`):

```bash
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

- [ ] **Step 9: start hint, the two base-walking callers, two "not merged into" messages** (use Edit; each `old_string` unique)

1. in `gitflow_start`, the `local` line, old: `local type="${1:-}" name="${2:-}" base br model LC_ALL=C` → new: `local type="${1:-}" name="${2:-}" base br model rt LC_ALL=C`; and in the vendor branch of the missing-base block (lines 247-248), old:
```
    elif [ -n "$(git for-each-ref --count=1 --format=x "refs/remotes/*/$base" 2>/dev/null)" ]; then
      echo "gitflow_start: base '$base' missing locally — a remote-tracking copy exists: git switch $base, then re-run" >&2
```
new:
```
    elif rt="$(git for-each-ref --count=1 --format='%(refname:lstrip=2)' "refs/remotes/*/$base" 2>/dev/null)" && [ -n "$rt" ]; then
      echo "gitflow_start: base '$base' missing locally — a remote-tracking copy exists: git switch -c $base --track $rt, then re-run" >&2
```
(`git switch <base>` DWIM fails for `upstream/latest` when a remote is named `upstream`, and for any base that two remotes hold; `%(refname:lstrip=2)` prints `<remote>/<base>` of the copy found, so the hint names the right remote. T28q, whose remote is `origin`, expects `git switch -c alphalink/latest --track origin/alphalink/latest`.)
2. in `gitflow_merged_into_base` (lines 287-293), replace the loop head:

old:
```
  for base in "$(_gitflow_develop)" "$(_gitflow_main 2>/dev/null)"; do
    [ -n "$base" ] || continue
    git rev-parse --verify -q "refs/heads/$base" >/dev/null || continue
```
new:
```
  for base in "$(_gitflow_develop)" "$(_gitflow_main)"; do
    git rev-parse --verify -q "refs/heads/$base" >/dev/null || continue
```
(the `2>/dev/null` and the empty-name guard only covered `_gitflow_vendor_prod` failing; nothing can fail now.)
3. in `_gitflow_checkout_containing_base` (line 345), old: `dev="$(_gitflow_develop)"; main="$(_gitflow_main 2>/dev/null)"` → new: `dev="$(_gitflow_develop)"; main="$(_gitflow_main)"`.
4. in `_gitflow_delete_remote`, old: `echo "gitflow: origin/$br holds commits not merged into $(_gitflow_develop) or $(_gitflow_main 2>/dev/null) — remote copy KEPT" >&2` → new: `echo "gitflow: origin/$br holds commits not merged into $(_gitflow_bases_text) — remote copy KEPT" >&2`
5. in `gitflow_delete`, old: `echo "gitflow: REFUSED — '$br' is not merged into $(_gitflow_develop) or $(_gitflow_main 2>/dev/null) — branch kept" >&2` → new: `echo "gitflow: REFUSED — '$br' is not merged into $(_gitflow_bases_text) — branch kept" >&2`

Standard text stays byte-identical (`develop or main`). In a vendor fork both resolvers return `alphalink/latest`, so the second pass of the `merged_into_base` loop is a repeat and the checkout always lands on `alphalink/latest`.

- [ ] **Step 10: predicates, replace lines 114-146** (comment `# THE shared predicate ...` through the closing `}` of `gitflow_base_for`):

```bash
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
```

- [ ] **Step 11: detection, resolvers, branch type, replace lines 40-112** (comment `# gitflow_model → ...` through the closing `}` of `gitflow_branch_type`):

```bash
# gitflow_model → stdout vendor | standard, rc 0. vendor iff the ref
# <vendor>/latest exists as a local branch or a remote-tracking copy (a fresh
# clone of a fork has only the latter, LRN-302). The one reader skills call
# (`gitflow.sh model`). Outside a repo → standard (callers then fail on bases).
gitflow_model() {
  if [ -n "$(git for-each-ref --count=1 --format=x "refs/heads/$GITFLOW_VENDOR_LATEST" "refs/remotes/*/$GITFLOW_VENDOR_LATEST" 2>/dev/null)" ]; then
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
```

- [ ] **Step 12: gate the working copy (nothing is live yet)**

```bash
cd /Users/b.chanot/Documents/claude
bash -n "$NEW" && echo SYNTAX-OK
grep -nE '(alphalink|\$GITFLOW_VENDOR|\$v|<vendor>)/(master|main|develop|upstream)|_gitflow_vendor_prod|_gitflow_patch_tip|vendor_prod' "$NEW" || echo NO-OLD-NAME
hd="$(dirname "$NEW")"
for h in $(bash "$NEW" hooks); do
  bash "$NEW" emit-hook "$h" > "$hd/emit-$h" \
    && sh -n "$hd/emit-$h" && dash -n "$hd/emit-$h" && shellcheck -s sh "$hd/emit-$h" \
    && [ -s "$hd/emit-$h" ] && echo "emit $h ok"
done
bash "$NEW" model && bash "$NEW" hooks
```

Expected: `SYNTAX-OK`, `NO-OLD-NAME`, five `emit <h> ok` lines, `standard` (this repo has no `alphalink/latest`) and the five hook names (`pre-commit`, `post-commit`, `post-merge`, `reference-transaction`, `commit-msg`). The old-name pattern is the one of T31f (the lib source as well as the emitted hooks). `emit-hook` prints to stdout: nothing in `githooks/` or `.githooks/` is written. Any failure: fix it in `$NEW`, re-run this step. Do not go on before everything is green.

- [ ] **Step 13: publish the copy: ONE rename, then re-check the live file**

```bash
cd /Users/b.chanot/Documents/claude
cp -p "$NEW" lib/.gitflow.sh.new && mv lib/.gitflow.sh.new lib/gitflow.sh   # same-directory rename: atomic, a reader sees the old or the new file, never half
bash -n lib/gitflow.sh && bash lib/gitflow.sh model && echo LIVE-OK
```

Expected: `standard` then `LIVE-OK`. (The temp dir of `$NEW` is left in place: no recursive delete is run.) If anything is wrong after the rename, stop and give the user the pre-commit form of the rollback in Global Constraints (the user runs it; `git checkout 6218b37 -- lib/gitflow.sh lib/gitflow-test.sh githooks .githooks`: the lib, its test and both hook dirs together).

- [ ] **Step 14 (controller): Run B (green except six T19 lines)**

The controller runs this with the Bash tool's `run_in_background: true` (about 35 minutes through make, which buffers the output; a foreground call times out at 10 minutes) and reads the log when notified. The implementer stops before this step. Nothing writes `lib/gitflow.sh`, `lib/gitflow-test.sh`, `githooks/` or `.githooks/` while a run is in flight (bash reads a script as it runs it).

Run: `make test suite=lib/gitflow-test.sh 2>&1 | tee .superpowers/sdd/2026-11-30-gitflow-vendor-dep14/runB.log | tail -3`
Then: `grep '^  FAIL' .superpowers/sdd/2026-11-30-gitflow-vendor-dep14/runB.log`

Expected: `==== RESULT: N passed, 6 failed ====` and exactly 6 FAIL lines, each starting with `  FAIL T19 <dir>/<hook> installed == emitted, executable` (`chk` appends ` [ expression ]` to the label), for these dir/hook pairs, nothing else:

```
.githooks/pre-commit
.githooks/reference-transaction
.githooks/commit-msg
githooks/pre-commit
githooks/reference-transaction
githooks/commit-msg
```

(`post-commit` and `post-merge` are unchanged, their T19 checks stay green. All of T26-T33, including T31f, T32a-T32q and T33a-T33k, must be green. If the three `.githooks/*` lines are green already because `session-start` reconciled them, that is the harmless case described in Global Constraints.) Any other FAIL: stop, read it, fix the lib or the test that is wrong, and rerun only if the cause is understood (each run is 35 minutes).

- [ ] **Step 15: Commit lib and tests**

```bash
git commit -m "feat(gitflow): vendor fork to DEP-14 names (alphalink/latest, upstream/latest), tag-only deliver, Gbp-Pq trailer" -- lib/gitflow.sh lib/gitflow-test.sh
```

---

### Task 3: Rollout of the installed hooks and the other suites (after Task 4)

**Files:**
- Regenerate: `githooks/pre-commit`, `githooks/reference-transaction`, `githooks/commit-msg`, `.githooks/pre-commit`, `.githooks/reference-transaction`, `.githooks/commit-msg` (the two push hooks come out byte-identical and are copied unchanged)

This makes the new hooks live for every repo of the machine. The auto-mode classifier refused Claude doing the install last time: the user runs Step 1. Claude runs Steps 2-5. Until this task's checks pass, no `gitflow.sh init --vendor` and no fork migration anywhere (Global Constraints).

Rollback, if anything misbehaves after Step 1: the USER runs it; the lib, its test and BOTH hook dirs go back together (onboarded repos' `.githooks/` are re-emitted from the live lib at the next session start, so hooks rolled back alone are undone at once). Before the rollout commit: `git checkout 6218b37 -- lib/gitflow.sh lib/gitflow-test.sh githooks .githooks`. After the commits: `git revert --no-edit <task-2-commit> <rollout-commit>` on the branch. A vetoing hook can block ordinary git commands: the user then runs the same command with the hooks bypassed, `git -c core.hooksPath=/dev/null <command>`.

- [ ] **Step 1 (USER): install.** In a terminal, in `~/Documents/claude`:

```bash
bash -c 'source lib/gitflow.sh && _gitflow_write_hook githooks && _gitflow_write_hook .githooks'
```

`_gitflow_write_hook` writes the five hooks into the given directory and sets their mode, nothing else: no `core.hooksPath`, no config. Two things to know. The emitted bytes were already checked in Task 2 Step 12 (`sh -n`, `dash -n`, `shellcheck -s sh`). And this framework repo carries `.githooks/pre-commit`, so the session-start reconcile may set a LOCAL `core.hooksPath=.githooks` in it (pre-existing behaviour, not caused by this plan): keep it, or unset it with `git config --unset core.hooksPath`. Then the user says "installed".

- [ ] **Step 2 (Claude): fast check, installed == emitted and executable, both dirs**

```bash
cd /Users/b.chanot/Documents/claude
for d in githooks .githooks; do
  for h in $(bash lib/gitflow.sh hooks); do
    if diff -q <(bash lib/gitflow.sh emit-hook "$h") "$d/$h" >/dev/null && [ -x "$d/$h" ]; then echo "ok $d/$h"; else echo "BAD $d/$h"; fi
  done
done
git status --short githooks .githooks
```

Expected: ten `ok` lines, no `BAD`; `git status` lists exactly the three changed hooks of each dir (6 lines, the push hooks unmodified). Any `BAD`: stop and hand the user the rollback above.

- [ ] **Step 3 (Claude): live behaviour in throwaway repos**

```bash
cd /Users/b.chanot/Documents/claude
d="$(mktemp -d)"; echo "$d"
git -C "$d" init -q -b master; git -C "$d" -c user.name=t -c user.email=t@t commit -q --allow-empty -m a
git -C "$d" branch alphalink/latest; git -C "$d" branch upstream/latest; git -C "$d" branch develop
git -C "$d" pack-refs --all 2>&1 | grep -q BLOCKED || { [ ! -e "$d/.git/refs/heads/alphalink/latest" ] && echo "pack-refs ok"; }
s="$(mktemp -d)"; git -C "$s" init -q -b main; git -C "$s" -c user.name=t -c user.email=t@t commit -q --allow-empty -m a
git -C "$s" branch develop; git -C "$s" pack-refs --all 2>&1 | grep -q BLOCKED || { [ ! -e "$s/.git/refs/heads/develop" ] && echo "standard pack-refs ok"; }
grep -nE '(alphalink|\$GITFLOW_VENDOR|\$v|<vendor>)/(master|main|develop|upstream)' lib/gitflow.sh githooks/* .githooks/* || echo NO-OLD-NAME-IN-LIB-AND-HOOKS
```

Expected lines, all of them: `pack-refs ok`, `standard pack-refs ok`, `NO-OLD-NAME-IN-LIB-AND-HOOKS`. (The two temp dirs are left in place: no recursive delete is run.) Deletion refusals are not re-run live: `git branch -D` is refused to Claude by the settings, and T32 (Run B) plus Step 2's byte identity prove the installed hooks veto it.

- [ ] **Step 4 (Claude): every other suite, compared with the baseline.** The gitflow suite is not re-run here (about 35 minutes; Run B already proved the lib, Step 2 proves the installed hooks).

The controller runs this with the Bash tool's `run_in_background: true` (make buffers the output) and reads the log when notified. The implementer stops before this step. Nothing writes `lib/gitflow.sh`, `lib/gitflow-test.sh`, `githooks/` or `.githooks/` while a run is in flight (bash reads a script as it runs it).

```bash
cd /Users/b.chanot/Documents/claude
make test suite="lib/tests/*.test.sh lib/seo-data/*.test.sh lib/tests/run-*.sh skills/prune-memory/tests/run-deterministic.sh" 2>&1 | tee .superpowers/sdd/2026-11-30-gitflow-vendor-dep14/rollout.log | tail -5
grep -E 'FAIL|failed' .superpowers/sdd/2026-11-30-gitflow-vendor-dep14/rollout.log
grep -E 'FAIL|failed' .superpowers/sdd/2026-11-30-gitflow-vendor-mode/baseline-make-test.log
```

The suite list is the Makefile's `SUITES` minus `lib/gitflow-test.sh`. Expected: doctrine-citers, portability-census, review-guards G5, precommit-failclosed, session-digest, push-guard green, and the red suites (if any) identical to the baseline's (known timing flakes aside). A new red suite: stop and report, hand the user the rollback above, do not commit.

- [ ] **Step 5 (Claude): commit**

```bash
git commit -m "chore(gitflow): regenerate installed hooks (DEP-14 vendor names, Gbp-Pq trailer)" -- githooks .githooks
```

- [ ] **Step 6: Closing note and hand-off facts for the final report**

- Gitflow suite runs in this plan: Run A red (68 FAIL as listed), Run B (6 T19 lines red). The one full green run is ship-feature's GATE 0 (the contract's CHECK, `lib/gitflow-test.sh` through `lib/gates.sh`): it must be launched with `GATES_TIMEOUT=3000`, because the gates default is 600 s per check and the suite lasts about 35 minutes. After this task T19 is green for all ten checks.
- The user still owns: `settings.json` (`ask` rule on `bash *gitflow.sh deliver*`, classifier prose naming the bases), Gitea/GitLab protection of `alphalink/latest` and `upstream/latest`, the accel-ppp migration, the team how-to document.
- Accel-ppp hand-off (the migration itself waits for this task's checks, and for Task 4's docs):
  - `build-deb.sh`'s delivery tag lookup must move to `alphalink/<DEP-14 mangled version>` (`:` to `%`, `~` to `_`).
  - RC builds are not delivered: `deliver` requires the top of `debian/changelog` to equal the version, so an RC is delivered only with a changelog that says the RC string.
  - The existing `upstream` branch blocks `upstream/latest` (ref directory/file conflict). Order: create `alphalink/latest`; delete or rename `upstream` locally and on each remote (lift the server-side protection first) and run `git fetch --prune` in every clone; then create and push `upstream/latest`. Name upstream's remote `upstreamvcs`.

---

### Task 4: Docs, spec, citers (before Task 3)

**Files:**
- Rewrite: `lib/gitflow-vendor.md`, `docs/superpowers/specs/2026-11-30-gitflow-vendor-mode-design.md`
- Modify: `lib/gitflow-aiguillage.md` (lines 57-58), `skills/gitflow/SKILL.md` (lines 42-45, 57, 114, rows after line 120), `templates/settings/SETTINGS.md` (lines 171-172)
- Checked, no edit needed (they cite no vendor ref name; Step 6 check 2 proves it): `lib/capitalize-commit.md`, `skills/capitalize/SKILL.md`, `ARCHITECTURE.md`, `CLAUDE.global.md` (stays 320 lines)

Prose rules (writing-style): no em-dash, no emoji, short sentences. Names exact.

- [ ] **Step 1: Rewrite `lib/gitflow-vendor.md`** with exactly this content:

````markdown
# Gitflow vendor fork: DEP-14 names

An Alphalink fork of an external project (accel-ppp, FRR, ifupdown2...) keeps
upstream's tree and branch names untouched and follows DEP-14, the Debian
convention for packaging branches and tags. Everything Alphalink lives under
the `alphalink/` namespace. Upstream's pristine state lives in `upstream/latest`,
outside that namespace. `lib/gitflow.sh` and the hooks switch to this
convention by themselves in such a repo. Everywhere else, a personal fork of a
standard Alphalink repo included, the standard gitflow of CLAUDE.md applies
unchanged.

## Detection

A repo is a vendor fork iff the ref `alphalink/latest` exists, as a local
branch or a remote-tracking copy. No config key. Skills read it with
`bash ~/.claude/lib/gitflow.sh model` (`vendor` or `standard`). Upstream's
`main`, `develop` and `master` lose their protection only once
`alphalink/latest` is a local branch. A marker seen only on a remote, or a
detection failure, keeps both base sets protected.

## Refs

| Ref | Role |
|---|---|
| `alphalink/latest` | integration branch, gbp `debian-branch`, vendor marker (protected) |
| `upstream/latest` | upstream base in use, gbp `upstream-branch`, moved at each bump (protected) |
| `alphalink/feature/*`, `alphalink/bugfix/*`, `alphalink/backport/*` | permanent patch branches, forked from `upstream/latest`, never deleted |
| `alphalink/release/<v>` | upstream bump preparation |
| `alphalink/chore/*` | maintenance off `alphalink/latest` |
| `alphalink/archived/*`, `alphalink/deprecated/*` | history |
| `alphalink/<NN-codename>` (e.g. `alphalink/12-bookworm`) | only when two Debian releases coexist; created by hand, outside the lib |
| tag `alphalink/<version>` | delivery, annotated, DEP-14 mangled (`:` to `%`, `~` to `_`) |

There is no production branch. A delivery is a tag on `alphalink/latest`.
Because the tag pins the whole tree, it pins every patch branch's state too:
no per-branch tag is needed, and `build-deb.sh --series` run at the tag lists
the series.

## Operations

- `gitflow.sh init --vendor`: needs only a commit (any branch name, detached
  HEAD allowed). Creates `alphalink/latest` and `upstream/latest` at HEAD in one
  ref transaction. No file, no commit. Prints origin's URL and recommends
  naming upstream's remote `upstreamvcs`. Refuses when the marker (local or
  remote) or either base exists. Standard `init` refuses a vendor fork.
- `gitflow.sh start feature|bugfix|backport|release <name>` creates
  `alphalink/<type>/<name>` off `upstream/latest`. `start chore <name>` goes
  off `alphalink/latest`. No hotfix: an urgent fix is a bugfix branch, then
  `deliver`.
- `gitflow.sh finish` (explicit human signal): a patch branch must descend
  from `upstream/latest`. It merges `--no-ff` into each integration branch
  that already contains `upstream/latest` (`alphalink/latest`, every local
  `alphalink/release/*`; during a bump, only the release on the new base) and
  is kept. A chore merges into `alphalink/latest` and is deleted. A release is
  refused: the bump is the project runbook.
- `gitflow.sh deliver <version>` (explicit human signal): puts the annotated
  tag `alphalink/<mangled version>` on the tip of `alphalink/latest`, message
  = the version. No merge, no patch tags. It pushes only its own tag: an
  annotated tag rides any later `git push --follow-tags` of any branch, so in
  auto-push mode `deliver` pushes it explicitly (a failed push only warns), and
  in manual-push mode it prints
  `git push origin refs/tags/alphalink/<mangled version>` for you to run.
  Push `alphalink/latest` too when `deliver` says it is ahead of origin.
  Refused (rc 2, nothing tagged) when the tag exists here or on origin, when
  `alphalink/latest` lags origin (its upstream, or `origin/alphalink/latest`,
  fetched first, when it tracks nothing), when its tip already carries an
  `alphalink/*` tag ("nothing new since the last delivery"), or when
  `debian/changelog` exists at the tip and its first line names another
  version.
- `gitflow.sh delete` refuses a patch branch (rc 7): archive it by hand under
  `alphalink/archived/`.

## Hooks

- pre-commit: no direct commit on `alphalink/latest` or `upstream/latest`, no
  allowlist. On every branch, `.claude/` and `docs/superpowers/` are refused.
- reference-transaction: the two bases are never deleted or renamed. Legacy
  `develop`, `main` and `master` may go once the marker is local. `pack-refs`
  and `gc` pass.
- commit-msg: on a patch branch, sets `Alphalink: <type>/<name>` and
  `Gbp-Pq: Topic <type>/<name>` (one line each, after the editor). Every
  `Alphalink:` and `Gbp-Pq: Topic` line is replaced; `Gbp-Pq: Name` is kept
  (`gbp pq import` writes it, `gbp pq export` reuses it). `git am` and
  `--no-verify` skip it: the fork's build catches a missing trailer.

## Debian and gbp

The names follow DEP-14 and git-buildpackage (gbp), so the Debian tooling
works without translation. Minimal `debian/gbp.conf`, committed in each fork:

```
[DEFAULT]
debian-branch = alphalink/latest
upstream-branch = upstream/latest
debian-tag = alphalink/%(version)s
upstream-tag = <upstream's tag format, e.g. %(version)s or v%(version)s>
```

- Name upstream's remote `upstreamvcs`. A remote named `upstream` makes
  `upstream/latest` ambiguous (git resolves it to the remote-tracking ref).
- `gitflow.sh deliver` produces the same tag name gbp would (`debian-tag`),
  and checks the changelog version first, as gbp does when it tags.
- Delivery recipe: `gitflow.sh start chore release-<v>`, where `<v>` has
  every character outside `A-Za-z0-9._-` replaced by `-` (a Debian version
  with `~`, `:` or `+` is not a valid name for `start`); then
  `gbp dch --ignore-branch -R -N <v>` (`--ignore-branch`: the chore is not
  gbp's `debian-branch`), or `dch -v <v>` then `dch -r`; commit
  `debian/changelog` on the chore, `gitflow.sh finish`, then
  `gitflow.sh deliver <v>`. The top of `debian/changelog` must equal `<v>`.
- In a fork whose build generates `debian/patches` (accel-ppp's `build-deb.sh`
  does), never commit the output of `gbp pq export`: the generated series and
  the committed one would collide. The `Gbp-Pq: Topic` trailer is metadata for
  local `gbp pq` use.
- `alphalink/<NN-codename>` is only for the day two Debian releases coexist
  (`alphalink/12-bookworm`). Create it by hand from `alphalink/latest`. The lib
  does not manage it.
- The `Gbp-Pq: Topic` trailer lets a local `gbp pq export` group the patches
  by feature: they land under `debian/patches/<type>/<name>/`. The
  `Alphalink:` trailer is the fork's own marker.
- Reading list: https://wiki.debian.org/PackagingWithGit,
  https://honk.sigxcpu.org/projects/git-buildpackage/manual-html/gbp.branch.naming.html,
  https://dep-team.pages.debian.net/deps/dep14/ (branch and tag names),
  https://dep-team.pages.debian.net/deps/dep3/ (patch headers).

## Upstream bump

The bump stays a project runbook. Around it:
- ship urgent fixes BEFORE moving `upstream/latest`: once it moves, a new
  bugfix merges only into the bump release;
- a patch branch is permanent and pushed: carry it to the new base under the
  runbook's rebase-and-force-push step (team warned), never by hand;
- once the release is integrated, delete `alphalink/release/<v>` by hand, or
  every later finish keeps merging into it.

## Rules for Claude

- `origin` must be the Alphalink repo: the push hooks push to `origin`.
- Claude's files (`.claude/`, `docs/superpowers/`) are never committed in a
  vendor fork (pre-commit refuses them): memory, specs and plans stay local.
  Keep them out of `git status` with `.git/info/exclude` (`.claude/` and
  `docs/superpowers/`).
- Migrating an existing fork, in this order. (1) Create `alphalink/latest` at
  the right commit: the repo becomes a vendor fork. (2) A branch named
  `upstream`, local or on a remote, blocks `upstream/latest` (a ref cannot be
  both a file and a directory): delete or rename it locally and on each remote
  (lift the server-side protection first), then run `git fetch --prune` in
  every clone. (3) Create and push `upstream/latest`. (4) Delete the other old
  base names. Never `git branch -m` a base. Non-base branches (patch,
  archived, deprecated) may be renamed into `alphalink/`. Remove a repo-local
  `.githooks/` and its local `core.hooksPath` so the global hooks apply.
  Rename upstream's remote to `upstreamvcs` (`git remote rename upstream
  upstreamvcs`), DEP-14's name.
- Skills other than the aiguillage, capitalize and gitflow do not know this
  convention: in a migrated fork they find no `develop` and skip branch work.
````

- [ ] **Step 2: Aiguillage vendor section.** In `lib/gitflow-aiguillage.md`, Edit (old text spans lines 57-58):

old:
```
`alphalink/<type>/<name>` off `alphalink/upstream`, `start chore <name>`
`alphalink/chore/<name>` off `alphalink/develop`. `/hotfix` starts a `bugfix`
```
new:
```
`alphalink/<type>/<name>` off `upstream/latest`, `start chore <name>`
`alphalink/chore/<name>` off `alphalink/latest`. `/hotfix` starts a `bugfix`
```

- [ ] **Step 3: `skills/gitflow/SKILL.md`.** Five Edits.

1. old: `# rc 0 on a protected base (main/develop; vendor fork: alphalink/master|main|develop|upstream) — the shared predicate` → new: `# rc 0 on a protected base (main/develop; vendor fork: alphalink/latest, upstream/latest) — the shared predicate`
2. old: `# vendor | standard — vendor fork = ref alphalink/develop exists (lib/gitflow-vendor.md)` → new: `# vendor | standard — vendor fork = ref alphalink/latest exists (lib/gitflow-vendor.md)`
3. old: `# turn a clone of an external project into an alphalink/* vendor fork` → new: `# turn a clone of an external project into a vendor fork (alphalink/latest + upstream/latest)`; and old: `# vendor fork: develop → prod + tags — HUMAN-GATED like finish` → new: `# vendor fork: annotated tag alphalink/<version> on alphalink/latest, no merge, tag pushed in auto-push mode — HUMAN-GATED like finish`
4. old: `In a vendor fork the names and the finish rules differ (patch branches kept, release refused, \`deliver\`): lib/gitflow-vendor.md.` → new: `In a vendor fork the names and the finish rules differ (DEP-14 names, no prod branch, patch branches kept, release refused, \`deliver\` tags): lib/gitflow-vendor.md.`
5. in the `start` rc=3 row, old: `Vendor fork: run the printed \`git switch <base>\` (fresh clone), never \`init\`` → new: `Vendor fork: run the printed \`git switch -c <base> --track <remote>/<base>\` (fresh clone), never \`init\``

Then add this row to the failure-modes table, directly after the `delete rc=7` row (line 120):

```
| `deliver` rc=2 — refused (tag exists here or on origin, `alphalink/latest` behind origin (tracked or not), "nothing new since the last delivery", `debian/changelog` names another version, bad version) | Nothing was tagged. Read the stderr line, fix the cause (sync with origin, update the changelog or pass its version), re-run once the human gives the signal again. Never tag by hand. rc=1 = git failed: the printed command is the manual step. On success the tag is pushed by `deliver` itself in auto-push mode; in manual-push mode (or when the stderr says the push failed) hand the printed `git push origin refs/tags/alphalink/<v>` to the user, and the branch push too when it says `alphalink/latest` is ahead of origin |
```

- [ ] **Step 4: `templates/settings/SETTINGS.md`.** Edit (lines 171-172):

old:
```
`main`/`develop` at the ref layer (in a vendor fork the `alphalink/*` bases,
lib/gitflow-vendor.md); a fifth, `commit-msg`, writes the vendor trailer.
```
new:
```
`main`/`develop` at the ref layer (in a vendor fork `alphalink/latest` and
`upstream/latest`, lib/gitflow-vendor.md); a fifth, `commit-msg`, writes the
vendor trailers.
```

- [ ] **Step 5: Rewrite the spec** `docs/superpowers/specs/2026-11-30-gitflow-vendor-mode-design.md` with exactly this content:

````markdown
# Gitflow vendor-fork mode, DEP-14 names: design

Contracts: `.claude/tasks/contracts/2026-11-30-gitflow-vendor-dep14-1736.md`
(binding), `.claude/tasks/contracts/2026-11-30-gitflow-vendor-mode-1339.md`
(holds where the first is silent). Supersedes the first design of 2026-11-30,
which used `alphalink/{master|main,develop,upstream}`.

## Goal

An Alphalink fork of an external project (accel-ppp, FRR, ifupdown2...) keeps
upstream's tree and branch names untouched and follows DEP-14, the Debian
packaging convention: Alphalink work under `alphalink/`, upstream's base in
`upstream/latest`, deliveries as tags. The gitflow lib and hooks follow that
convention in such a repo and keep the current convention everywhere else,
including a personal fork of a standard Alphalink repo. Names are the ones of
git-buildpackage (gbp) so `debian/gbp.conf` needs no translation.

## 1. Detection

- Constants in `lib/gitflow.sh`: `GITFLOW_VENDOR="alphalink"`,
  `GITFLOW_VENDOR_TRAILER="Alphalink"`, `GITFLOW_VENDOR_LATEST=alphalink/latest`,
  `GITFLOW_VENDOR_UPSTREAM=upstream/latest`, inlined into the hooks at emit
  time. No config key (BDR-111, BDR-112).
- Vendor mode iff `refs/heads/alphalink/latest` or
  `refs/remotes/*/alphalink/latest` exists (`git for-each-ref --count=1`).
  `gitflow.sh model` prints `vendor` or `standard`.
- Hooks decide at runtime (one global hook set per machine, BDR-095). A
  detection failure protects both base sets (fail closed, BDR-114).
- `main`, `develop`, `master` are released only on a LOCAL `alphalink/latest`.
  `.claude/` and `docs/superpowers/` are refused by the pre-commit in a vendor
  fork.

## 2. Refs

| Ref | Role | Protected |
|---|---|---|
| `alphalink/latest` | integration, gbp `debian-branch`, vendor marker | yes |
| `upstream/latest` | upstream base in use, gbp `upstream-branch` | yes |
| `alphalink/feature/*`, `alphalink/bugfix/*`, `alphalink/backport/*` | permanent patch branches | no (never deleted by the lib) |
| `alphalink/release/<v>` | upstream bump preparation | no |
| `alphalink/chore/*` | maintenance off `alphalink/latest` | no |
| `alphalink/archived/*`, `alphalink/deprecated/*` | history | no |
| `alphalink/<NN-codename>` | two coexisting Debian releases; by hand, outside the lib | no |
| tag `alphalink/<version>` | delivery, annotated | n/a |

There is no production branch and there are no patch-state tags: the
annotated delivery tag pins every patch branch's state. `<version>` in a tag
name is DEP-14 mangled (`:` to `%`, `~` to `_`, `..` to `.#.`, a trailing `.`
to `.#`, a trailing `.lock` to `.#lock`), after a whole-string allowlist under
`LC_ALL=C`: `^[0-9][A-Za-z0-9.+~:-]*$` (LRN-121, LRN-198).

## 3. Lib

Standard mode: no behaviour change. Vendor mode:

- `gitflow_branch_type`: `alphalink/{feature,bugfix,backport,release,chore}/*`
  give that type; `alphalink/latest` gives `develop`, `upstream/latest` gives
  `upstream`; anything else `other`.
- `gitflow_protected_base`: `alphalink/latest` and `upstream/latest`.
- `_gitflow_main` and `_gitflow_develop` both return `alphalink/latest` (no
  prod): `gitflow_merged_into_base` and `_gitflow_checkout_containing_base` use
  the one base, messages go through `_gitflow_bases_text`.
- `gitflow_base_for`: feature, bugfix, backport, release give `upstream/latest`;
  chore gives `alphalink/latest`; hotfix is refused (rc 2).
- `gitflow_start <type> <name>`: name allowlisted (`^[A-Za-z0-9._-]+$`),
  creates `alphalink/<type>/<name>`. A missing local base gives rc 3 and names
  `git switch -c <base> --track <remote>/<base>` for the remote-tracking
  copy found (LRN-302). Checks use
  `refs/heads/...` so a remote named `upstream` cannot resolve the base.
- `gitflow_finish [<type> <name>]`: assertion accepts `<type>/<name>` or
  `alphalink/<type>/<name>` equal to HEAD (BLK-015).
  - feature, bugfix, backport: HEAD must descend from `upstream/latest` (else
    rc 2). Targets: each integration branch (`alphalink/latest`, every
    local `alphalink/release/*`) that already contains `upstream/latest`; none
    gives rc 2. `--no-ff` merge into each, back to the patch branch, kept. No transient purge.
  - chore: merge into `alphalink/latest`, then `gitflow_delete`.
  - release: rc 2 (the bump is the project runbook).
- `gitflow_delete`: a patch branch gives rc 7, a protected base rc 6.
- `gitflow_init --vendor`: needs only a commit (any branch name, detached
  allowed). Creates `alphalink/latest` and `upstream/latest` at HEAD in one
  `update-ref --stdin` transaction. No file, no commit. Prints origin's URL
  and recommends the remote name `upstreamvcs` (a remote named `upstream`
  makes `upstream/latest` ambiguous). Refuses (rc 2) when the marker or either
  base exists. Standard `init` refuses a vendor fork.
- `gitflow_deliver <version>` (CLI `deliver`), vendor only, explicit human
  signal like `finish`. In this order: version allowlist, mangling and
  check-ref-format; refuse if tag `alphalink/<v>` exists locally or on origin;
  check out `alphalink/latest`, sync from origin, refuse if it lags (its
  upstream, or `origin/alphalink/latest`, fetched first, when it tracks
  nothing; ahead of it, the note says to push the branch too); refuse if
  HEAD already carries an `alphalink/*` tag ("nothing new since the last
  delivery"); if HEAD has `debian/changelog`, its first line's version (between
  the first parentheses) must equal `<version>`, else rc 2; then annotated tag
  `alphalink/<mangled>` on HEAD, message = version. No merge, no patch tags. It
  pushes only its own tag: explicitly in auto-push mode (an annotated tag would
  ride any later `push --follow-tags`; a failed push warns, the delivery
  stands), printed as `git push origin refs/tags/alphalink/<mangled>` in
  manual-push mode. stdout = the tag name. rc 2 refused, rc 1 git failure.
- CLI usage line: `model`, `deliver <version>`, `init [--vendor]`.

## 4. Hooks

`GITFLOW_HOOKS` has five hooks. `githooks/` and `.githooks/` are regenerated
from `emit-hook` in a final rollout task (LRN-114, LRN-200).

- **pre-commit**: after the `gitflow.protect` opt-out, detect the mode. Vendor:
  block a direct commit on `alphalink/latest` and `upstream/latest` with no
  allowlist, refuse `.claude/` and `docs/superpowers/` on every branch; every
  other branch allowed. Standard: unchanged. Detection failure blocks both sets.
- **reference-transaction** (`prepared` only): a line with an all-zero new
  value on a candidate ref is a deletion, unless the ref is not a base in the
  detected mode, or the old value is non-zero and the common-dir `packed-refs`
  already holds `<old> <ref>` with no `packed-refs.lock` (the loose copy pruned
  by `pack-refs`; probe on git 2.56). stdin is drained whole first
  (`lines=$(cat)`), then read line by line, so the hook never exits before
  git's writer has finished (no EPIPE on any git version); each line is judged
  alone. In standard mode `alphalink/*` and
  `upstream/*` are not bases. Opt-out unchanged.
- **commit-msg** (after the editor): on `alphalink/(feature|bugfix|backport)/<name>`
  with a safe name, in a vendor fork, not a merge, not detached, non-empty
  message: every `Alphalink:` and `Gbp-Pq: Topic` line is replaced (`Gbp-Pq: Name`
  is kept), by `Alphalink: <type>/<name>` and `Gbp-Pq: Topic <type>/<name>` added
  in one `git interpret-trailers --in-place` call. Any failure exits 0.

## 5. Docs and doctrine

- `lib/gitflow-vendor.md`: the convention for humans, the Debian and gbp
  section (`debian/gbp.conf` template, `upstreamvcs`, `alphalink/<NN-codename>`,
  `Gbp-Pq: Topic` and `gbp pq export`, DEP-3 and DEP-14 links), upstream bump,
  rules for Claude.
- `lib/gitflow-aiguillage.md`, `skills/gitflow/SKILL.md`,
  `templates/settings/SETTINGS.md`: the new names, `deliver` rows.
- `lib/capitalize-commit.md`, `skills/capitalize/SKILL.md`: a vendor fork
  commits nothing (no ref name cited, unchanged).
- `CLAUDE.global.md` (320 lines) and `ARCHITECTURE.md` cite no vendor name.

## 6. Tests (`lib/gitflow-test.sh`)

- T26 detection (local, remote-only, personal fork with `upstream/latest` but no
  marker). T27 predicates, resolvers, no pre-DEP-14 name is a base.
- T28 start/finish/delete (bump flow, chore, release refused, rc 6/7, remote
  named `upstream` trap). T29 init (any branch, detached, refusals).
- T30 deliver (tag only, no merge, tag pushed in auto-push mode and only
  printed in manual mode, no patch tags, refusals: duplicate, already tagged,
  origin tag, lagging with and without upstream tracking, allowlist, changelog
  mismatch and match, epoch and tilde mangling).
- T31 pre-commit coherence with the lib and no old name left. T32
  reference-transaction (pack-refs, packed deletes and renames, multi-line
  transaction, migration, standard mode). T33 commit-msg (both trailers).
- T19 loops and T23k unchanged.

## Out of scope

Upstream bump automation (project runbook), Gitea/GitLab branch protection of
the vendor bases (per repo, manual), the other skills (they degrade in a fork),
`settings.json` edits (user side), the team how-to document (separate task).
````

- [ ] **Step 6: Verification (cheap, no gitflow suite run)**

```bash
cd /Users/b.chanot/Documents/claude
# 1. no pre-DEP-14 vendor name left (history files excluded: the first plan, .claude/); same pattern as T31f
grep -rnE '(alphalink|\$GITFLOW_VENDOR|\$v|<vendor>)/(master|main|develop|upstream)' lib skills templates ARCHITECTURE.md CLAUDE.global.md githooks .githooks docs/superpowers/specs || echo NO-OLD-NAME-IN-SCOPE
# 2. the two files that cite no ref name really cite none
grep -nE 'alphalink|upstream/latest' lib/capitalize-commit.md skills/capitalize/SKILL.md ARCHITECTURE.md CLAUDE.global.md || echo NO-NAME-CITED
# 3. CLAUDE.global.md still 320 lines
wc -l CLAUDE.global.md
# 4. no em-dash introduced in the rewritten prose docs
grep -c '—' lib/gitflow-vendor.md docs/superpowers/specs/2026-11-30-gitflow-vendor-mode-design.md
make test suite=lib/tests/doctrine-citers.test.sh
```

Expected: `NO-OLD-NAME-IN-SCOPE` (the hook dirs were regenerated by Task 3, the lib by Task 2, so nothing is left to excuse). Everything else: `NO-NAME-CITED`, `320 CLAUDE.global.md`, em-dash counts `0`, doctrine-citers green. If `alphalink/latest` or `upstream/latest` shows up in a file of check 2 because someone edited it since, update the plan note, not the rule.

- [ ] **Step 7: Commit docs (the plan is a transient artifact, committed with them and purged at finish, BDR-065)**

```bash
git commit -m "docs(gitflow): vendor fork DEP-14 names, Debian/gbp section, deliver tag-only, spec rewritten" -- lib/gitflow-vendor.md lib/gitflow-aiguillage.md skills/gitflow/SKILL.md templates/settings/SETTINGS.md docs/superpowers/specs/2026-11-30-gitflow-vendor-mode-design.md docs/superpowers/plans/2026-11-30-gitflow-vendor-dep14.md
```

---

## Out of scope

- `settings.json`, provider-side branch protection, bump automation, the other ~30 skills (they degrade in a fork), the team how-to document (separate task after the accel-ppp migration).
- The lock-file discriminator of the reference-transaction hook is verified on git 2.56 and Apple git 2.54; on the Debian 12 builders (git 2.39) run `make test suite=lib/gitflow-test.sh` once if the framework is installed there.

## Open points

1. RESOLVED (controller ruling 2026-11-30): the sed deletes only `Gbp-Pq: Topic` lines; `Gbp-Pq: Name <file>.patch` (written by `gbp pq import`, reused by `gbp pq export`) is kept; T33c asserts it survives.
2. **`gitflow.sh type` tokens.** `alphalink/latest` prints `develop` and `upstream/latest` prints `upstream` (the old tokens, kept so no skill text changes). No new name was invented; if the user wants `latest` printed instead, it touches `gitflow_branch_type`, T27c and any skill that reads `type`.
3. **Repos already migrated with the old marker.** A fork that already carries `alphalink/develop` (old convention) is seen as standard once Task 2 publishes the lib (and its hooks once Task 3 installs them), and its `alphalink/master|main|develop|upstream` are no longer protected. The brief closes "no compatibility shim"; confirm no fork was migrated with the old names (the accel-ppp migration is queued after this task).
4. **`deliver` and legacy `alphalink/patches/*` tags.** The "HEAD already carries an `alphalink/*` tag" refusal matches any tag under `alphalink/`, legacy patch-state tags included. They point at patch-branch tips, never at the `--no-ff` merge tip of `alphalink/latest`, so they cannot trip it in practice; if a migrated fork keeps them and a fast-forwarded tip ever equals one, narrow the pattern to exclude `alphalink/patches/*`.
