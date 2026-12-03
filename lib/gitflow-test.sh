#!/usr/bin/env bash
# Throwaway-repo test suite for lib/gitflow.sh. Each test builds an isolated
# repo under $WORK, asserts, and cleans up. Run: bash lib/gitflow-test.sh
#
# shellcheck disable=SC2016
# (the chk helper EVALs its second arg; single-quoted assertion strings are
#  intentional — they must not expand at definition time.)
set -uo pipefail
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
HERE="$(cd "$(dirname "$0")" && pwd)"
# Do NOT override GITFLOW_GITIGNORE_TEMPLATE: the lib self-resolves it from its
# own location (../templates), which is correct in both the repo and installed.
# shellcheck source=/dev/null
source "$HERE/gitflow.sh"

WORK="$(mktemp -d)" || exit 1; trap 'rm -rf "$WORK"' EXIT
PASS=0; FAIL=0
ok()   { PASS=$((PASS+1)); printf '  ok   %s\n' "$1"; }
no()   { FAIL=$((FAIL+1)); printf '  FAIL %s\n' "$1"; }
chk()  { if eval "$2"; then ok "$1"; else no "$1 [ $2 ]"; fi; }
newrepo() { local d="$WORK/$1"; rm -rf "$d"; mkdir -p "$d"; cd "$d" || exit 1; git init -q && \
            git config user.email t@t && git config user.name t && \
            git config core.hooksPath /dev/null || exit 1; }   # hooks off during setup
hookon() { git config --unset core.hooksPath 2>/dev/null || true; }  # use repo default .githooks
# vendorrepo <name> → upstream history on master plus the two vendor bases at
# HEAD (upstream/latest, alphalink/latest) and one extra commit on
# alphalink/latest, so a branch forked from upstream/latest is NOT a
# descendant of alphalink/latest. Hooks off.
vendorrepo() { newrepo "$1"; git symbolic-ref HEAD refs/heads/master; \
               echo up > up.txt; git add up.txt; git commit -q -m "upstream 1"; \
               git branch upstream/latest; git branch alphalink/latest; \
               git checkout -q alphalink/latest; echo d > dev.txt; git add dev.txt; git commit -q -m "dev 1"; \
               git checkout -q master; }
# Run emitted hooks through dash when present (the Debian builders' /bin/sh).
HOOKSH="$(command -v dash || echo sh)"
# packs_clean <cmd> <branch>... → run `git <cmd>` (pack-refs --all or gc -q): it
# must succeed, print no BLOCKED, and leave no loose copy of the named branches
# (a vetoed prune still exits 0 and keeps the loose file — the real symptom).
packs_clean() { local cmd="$1" out b gd; shift; gd="$(git rev-parse --git-dir)"
                if [ "$cmd" = gc ]; then out="$(git gc -q 2>&1)" || return 1; else out="$(git pack-refs --all 2>&1)" || return 1; fi
                if printf '%s' "$out" | grep -q BLOCKED; then return 1; fi
                for b in "$@"; do [ ! -e "$gd/refs/heads/$b" ] || return 1; done; }

echo "T1 — pure predicates"
chk "type feature"        '[ "$(gitflow_branch_type feature/x)" = feature ]'
chk "type hotfix"         '[ "$(gitflow_branch_type hotfix/x)" = hotfix ]'
chk "type main"           '[ "$(gitflow_branch_type main)" = main ]'
chk "type other"          '[ "$(gitflow_branch_type wip/x)" = other ]'
chk "protected main"      'gitflow_protected_base main'
chk "protected develop"   'gitflow_protected_base develop'
chk "not protected feat"  '! gitflow_protected_base feature/x'
chk "base feature=develop" '[ "$(gitflow_base_for feature)" = develop ]'
chk "base hotfix=main"     '[ "$(gitflow_base_for hotfix)" = main ]'
chk "type chore"           '[ "$(gitflow_branch_type chore/x)" = chore ]'
chk "base chore=develop"   '[ "$(gitflow_base_for chore)" = develop ]'
chk "not protected chore"  '! gitflow_protected_base chore/x'

echo "T2 — init fresh (BLK-010 root commit)"
newrepo fresh; git config claude.trackClaudeFiles true; echo scaffold > README.md; hookon
gitflow_init "chore: scaffold" >/dev/null 2>&1
chk "main exists"        'git rev-parse --verify -q refs/heads/main >/dev/null'
chk "develop exists"     'git rev-parse --verify -q refs/heads/develop >/dev/null'
chk "root commit on main" '[ -n "$(git rev-parse -q --verify main)" ]'
chk "gitignore created"  '[ -f .gitignore ]'
chk "socle: !.claude/deploy/" 'grep -qxF "!.claude/deploy/" .gitignore'
chk "socle: !.claude/rules/" 'grep -qxF "!.claude/rules/" .gitignore'
chk "socle: re-ignore PENDING" 'grep -qxF ".claude/deploy/PENDING.json" .gitignore'
chk "hook installed"     '[ -x .githooks/pre-commit ] && [ "$(git config core.hooksPath)" = .githooks ]'
chk "tree CLEAN after init"  '[ -z "$(git status --porcelain)" ]'
chk "hook TRACKED in commit" 'git ls-files --error-unmatch .githooks/pre-commit >/dev/null 2>&1'
chk "socle IN root commit"   'grep -qxF ".claude/deploy/PENDING.json" < <(git show HEAD:.gitignore)'

echo "T2b — init existing (master→main rename + adoption via chore/gitflow-adopt merge)"
newrepo existing
git symbolic-ref HEAD refs/heads/master          # force the repo onto 'master'
echo a > a.txt; printf 'node_modules/\n' > .gitignore; git add -A
git -c core.hooksPath=/dev/null commit -q -m "pre-existing on master"
hookon
gitflow_init >/dev/null 2>&1
chk "master→main renamed"   'git rev-parse --verify -q refs/heads/main >/dev/null && ! git rev-parse --verify -q refs/heads/master >/dev/null'
chk "develop created"        'git rev-parse --verify -q refs/heads/develop >/dev/null'
chk "adoption commit"        'grep -q "adopt gitflow" < <(git log main --oneline)'
chk "existing tree CLEAN"    '[ -z "$(git status --porcelain)" ]'
chk "existing hook tracked"  'git ls-files --error-unmatch .githooks/pre-commit >/dev/null 2>&1'
chk "kept project rule"      'grep -qxF "node_modules/" < <(git show HEAD:.gitignore)'

echo "T2c — init existing under a LIVE pre-commit (global hooks simulated): socle lands via merge"
newrepo live; git config claude.trackClaudeFiles true; git symbolic-ref HEAD refs/heads/master
echo a > a.txt; printf 'node_modules/\n' > .gitignore; git add -A
git -c core.hooksPath=/dev/null commit -q -m "pre-existing on master"
_gitflow_write_hook "$WORK/globalhooks"            # the machine-wide hook set, as make link installs it
git config core.hooksPath "$WORK/globalhooks"      # stands in for git's GLOBAL core.hooksPath during init
# shellcheck disable=SC2034
live_rc=0; GITFLOW_NO_PUSH=1 gitflow_init >/dev/null 2>&1 || live_rc=$?
chk "T2c init succeeds under the live hook (rc 0)" "[ $live_rc -eq 0 ]"
chk "T2c socle reached main via a merge commit"    'grep -q "Merge chore/gitflow-adopt" < <(git log main --oneline -1)'
chk "T2c .gitignore socle on main"                 'grep -qxF ".claude/deploy/PENDING.json" < <(git show main:.gitignore)'
chk "T2c hooks tracked on main"                    'grep -q "^.githooks/pre-commit$" < <(git ls-tree -r main --name-only)'
chk "T2c adoption branch deleted"                  '! git rev-parse --verify -q refs/heads/chore/gitflow-adopt >/dev/null'
chk "T2c develop created from main"                '[ "$(git rev-parse develop)" = "$(git rev-parse main)" ]'
chk "T2c repo hook active afterwards"              '[ "$(git config core.hooksPath)" = .githooks ]'

echo "T3 — hook blocks/permits after init"
cd "$WORK/fresh" || exit 1
git checkout -q main
echo x >> README.md; git add README.md
chk "block direct code on main" '! git commit -q -m onmain 2>/dev/null'
git restore --staged README.md 2>/dev/null; git checkout -q -- README.md
mkdir -p .claude/memory; echo m > .claude/memory/decisions.md; git add .claude/memory/decisions.md
chk "allow .claude/memory on main" 'git commit -q -m "chore(memory)" 2>/dev/null'
gitflow_start feature demo >/dev/null 2>&1
echo f > feat.txt; git add feat.txt
chk "allow code on feature"     'git commit -q -m "feat work" 2>/dev/null'

echo "T4/T5 — start picks correct base"
newrepo starts; echo a>a; hookon; gitflow_init >/dev/null 2>&1
gitflow_start feature foo >/dev/null 2>&1
chk "feature off develop" '[ "$(git symbolic-ref --short HEAD)" = feature/foo ]'
chk "feature has develop ancestry" 'git merge-base --is-ancestor develop HEAD'
git checkout -q develop
gitflow_start hotfix bar >/dev/null 2>&1
chk "hotfix branch named"  '[ "$(git symbolic-ref --short HEAD)" = hotfix/bar ]'
chk "hotfix off main"      'git merge-base --is-ancestor main HEAD'

echo "T6 — finish feature → develop only"
newrepo finfeat; echo a>a; hookon; gitflow_init >/dev/null 2>&1
gitflow_start feature f1 >/dev/null 2>&1; echo w>w.txt; git add w.txt; git commit -q -m w
main_before="$(git rev-parse main)"
gitflow_finish >/dev/null 2>&1
chk "merged into develop" 'grep -q "Merge feature/f1 into develop" < <(git log develop --oneline)'
chk "main untouched"      "[ \"\$(git rev-parse main)\" = \"$main_before\" ]"
chk "branch deleted"      '! git rev-parse --verify -q refs/heads/feature/f1 >/dev/null'

echo "T6b — finish chore → develop only (standalone memory/doc maintenance)"
newrepo finchore; git config claude.trackClaudeFiles true; echo a>a; hookon; gitflow_init >/dev/null 2>&1
gitflow_start chore c1 >/dev/null 2>&1
mkdir -p .claude/memory; echo m>.claude/memory/x.md; git add -A; git commit -q -m "chore(memory)"
main_before="$(git rev-parse main)"
gitflow_finish >/dev/null 2>&1
chk "chore merged into develop" 'grep -q "Merge chore/c1 into develop" < <(git log develop --oneline)'
chk "chore main untouched"      "[ \"\$(git rev-parse main)\" = \"$main_before\" ]"
chk "chore branch deleted"      '! git rev-parse --verify -q refs/heads/chore/c1 >/dev/null'

echo "T7 — finish hotfix → main + develop fan-out"
newrepo finhot; echo a>a; hookon; gitflow_init >/dev/null 2>&1
gitflow_start hotfix h1 >/dev/null 2>&1; echo p>patch.txt; git add patch.txt; git commit -q -m patch
gitflow_finish >/dev/null 2>&1
chk "hotfix in main"     'grep -q "Merge hotfix/h1 into main" < <(git log main --oneline)'
chk "hotfix in develop"  'grep -q "Merge hotfix/h1 into develop" < <(git log develop --oneline)'
chk "hotfix branch gone" '! git rev-parse --verify -q refs/heads/hotfix/h1 >/dev/null'

echo "T8 — finish hotfix also lands in OPEN release"
newrepo finhotrel; echo a>a; hookon; gitflow_init >/dev/null 2>&1
gitflow_start release 1.0 >/dev/null 2>&1; echo r>rel.txt; git add rel.txt; git commit -q -m relwork
gitflow_start hotfix h2 >/dev/null 2>&1; echo p>p2.txt; git add p2.txt; git commit -q -m patch2
gitflow_finish >/dev/null 2>&1
chk "hotfix in open release" 'grep -q "Merge hotfix/h2 into release/1.0" < <(git log release/1.0 --oneline)'

echo "T9 — reconcile is additive + idempotent + preserves project rules"
newrepo recon; git config claude.trackClaudeFiles true; echo a>a; git add a; git commit -q -m a
printf '%s\n' "node_modules/" "# my project rule" > .gitignore
gitflow_reconcile_gitignore 2>/dev/null
chk "kept project rule"   'grep -qxF "node_modules/" .gitignore'
chk "added socle"         'grep -qxF ".claude/*" .gitignore'
before="$(md5sum .gitignore)"
gitflow_reconcile_gitignore 2>/dev/null
chk "idempotent 2nd run"  "[ \"$before\" = \"\$(md5sum .gitignore)\" ]"

echo "T10 — COHERENCE: hook verdict == lib predicate (drift detector, #4)"
newrepo coh; echo a>a; hookon; gitflow_init >/dev/null 2>&1
for br in main develop feature/x bugfix/y release/z hotfix/w chore/m master mainline qa; do
  if gitflow_protected_base "$br"; then lib=protected; else lib=open; fi
  git checkout -q -B "$br" 2>/dev/null
  printf 'x\n' >> a; git add a
  if .githooks/pre-commit 2>/dev/null; then hook=allow; else hook=block; fi
  git restore --staged a 2>/dev/null || true
  if { [ "$lib" = protected ] && [ "$hook" = block ]; } || { [ "$lib" = open ] && [ "$hook" = allow ]; }; then
    ok "coherent($br): lib=$lib hook=$hook"
  else
    no "DRIFT($br): lib=$lib hook=$hook"
  fi
done

echo "T11 — CLI executable mode (the contract orchestrators call)"
newrepo cli; echo a>a
bash "$HERE/gitflow.sh" init >/dev/null 2>&1
chk "cli init → develop"      'git rev-parse --verify -q refs/heads/develop >/dev/null'
cli_out="$(bash "$HERE/gitflow.sh" start feature cli-foo 2>/dev/null)"
chk "cli start echoes branch"  "[ \"$cli_out\" = feature/cli-foo ]"
chk "cli start switched HEAD"  '[ "$(git symbolic-ref --short HEAD)" = feature/cli-foo ]'
if bash "$HERE/gitflow.sh" protected-base main;       then ok "cli protected-base main → rc0";    else no "cli protected-base main"; fi
if bash "$HERE/gitflow.sh" protected-base feature/x;  then no "cli protected-base feature (rc0?)"; else ok "cli protected-base feature → rc1"; fi
chk "cli base-for hotfix=main" '[ "$(bash "$HERE/gitflow.sh" base-for hotfix)" = main ]'

echo "T11b — push-mode verb (the sanctioned reader for skills, BDR-112)"
newrepo pm; echo a>a
bash "$HERE/gitflow.sh" init >/dev/null 2>&1
chk "cli push-mode default auto" '[ "$(bash "$HERE/gitflow.sh" push-mode)" = auto ]'
git config gitflow.autopush true
chk "cli push-mode true auto" '[ "$(bash "$HERE/gitflow.sh" push-mode)" = auto ]'
git config gitflow.autopush false
chk "cli push-mode manual" '[ "$(bash "$HERE/gitflow.sh" push-mode)" = manual ]'
git config gitflow.autopush flase
pm_out=$(bash "$HERE/gitflow.sh" push-mode 2>"$WORK/pm.err"); pm_rc=$?
chk "cli push-mode invalid, rc 0, value on stderr" "[ $pm_rc -eq 0 ] && [ \"$pm_out\" = invalid ] && grep -q flase \"$WORK/pm.err\""
printf '[gitflow\n' >> .git/config
pm2_out=$(bash "$HERE/gitflow.sh" push-mode 2>/dev/null); pm2_rc=$?
chk "cli push-mode corrupt config → invalid, rc 0" "[ $pm2_rc -eq 0 ] && [ \"$pm2_out\" = invalid ]"
chk "cli usage lists push-mode" 'grep -q push-mode <<<"$(bash "$HERE/gitflow.sh" nope 2>&1)"'

echo "T12 — finish arg-guard (named branch must equal current, else refuse)"
newrepo finargs; echo a>a; hookon; gitflow_init >/dev/null 2>&1
gitflow_start feature standon >/dev/null 2>&1; echo w>w.txt; git add w.txt; git commit -q -m w
# mismatch: standing on feature/standon but asking to finish bugfix/other → refuse
# shellcheck disable=SC2034  # mism_out/mism_rc are used in the deferred chk eval strings
mism_out="$(gitflow_finish bugfix other 2>&1)"; mism_rc=$?
chk "arg-mismatch → nonzero rc"       "[ $mism_rc -ne 0 ]"
chk "arg-mismatch → HEAD untouched"   '[ "$(git symbolic-ref --short HEAD)" = feature/standon ]'
chk "arg-mismatch → branch kept"      'git rev-parse --verify -q refs/heads/feature/standon >/dev/null'
chk "arg-mismatch → develop NOT merged" '! grep -q "Merge feature/standon into develop" < <(git log develop --oneline)'
chk "arg-mismatch → message names both" 'printf "%s" "$mism_out" | grep -q "current branch" && printf "%s" "$mism_out" | grep -q "bugfix/other"'
# match: naming the current branch explicitly finishes exactly like the no-arg path
gitflow_finish feature standon >/dev/null 2>&1
chk "arg-match → merged into develop" 'grep -q "Merge feature/standon into develop" < <(git log develop --oneline)'
chk "arg-match → branch deleted"      '! git rev-parse --verify -q refs/heads/feature/standon >/dev/null'

echo "T13 — finish release fan-out (main+develop+delete), 2 open releases + bugfix→develop-only"
newrepo finrel; echo a>a; hookon; gitflow_init >/dev/null 2>&1
gitflow_start release 9.9.9 >/dev/null 2>&1; echo v>VERSION; git add VERSION; git commit -q -m "bump 9.9.9"
finish_rc=0; gitflow_finish >/dev/null 2>&1 || finish_rc=$?
chk "T13a finish rc 0"                 "[ $finish_rc -eq 0 ]"
chk "T13a main has release commit"     'grep -q "bump 9.9.9" < <(git log main --oneline)'
chk "T13a develop has release commit"  'grep -q "bump 9.9.9" < <(git log develop --oneline)'
chk "T13a release branch deleted"      '! git rev-parse --verify -q refs/heads/release/9.9.9 >/dev/null'

newrepo finrel2; echo a>a; hookon; gitflow_init >/dev/null 2>&1
gitflow_start release 1.0 >/dev/null 2>&1; echo r1>r1; git add r1; git commit -q -m rel1
gitflow_start release 2.0 >/dev/null 2>&1; echo r2>r2; git add r2; git commit -q -m rel2
gitflow_start hotfix hboth >/dev/null 2>&1; echo p>p; git add p; git commit -q -m hotfixboth
gitflow_finish >/dev/null 2>&1
chk "T13b hotfix in release/1.0" 'grep -q "Merge hotfix/hboth into release/1.0" < <(git log release/1.0 --oneline)'
chk "T13b hotfix in release/2.0" 'grep -q "Merge hotfix/hboth into release/2.0" < <(git log release/2.0 --oneline)'

newrepo finbugfix; echo a>a; hookon; gitflow_init >/dev/null 2>&1
gitflow_start bugfix bx >/dev/null 2>&1; echo w>w.txt; git add w.txt; git commit -q -m bugfixwork
main_before="$(git rev-parse main)"
gitflow_finish >/dev/null 2>&1
chk "T13c develop has bugfix commit" 'grep -q "Merge bugfix/bx into develop" < <(git log develop --oneline)'
chk "T13c main untouched"            "[ \"\$(git rev-parse main)\" = \"$main_before\" ]"
chk "T13c bugfix branch deleted"     '! git rev-parse --verify -q refs/heads/bugfix/bx >/dev/null'

echo "T14 — hook exemption matrix (mixed-block / MERGE_HEAD / root-commit), direct invocation"
newrepo hookmix; git config claude.trackClaudeFiles true; echo a>a; hookon; gitflow_init >/dev/null 2>&1
git checkout -q main
echo "console.log(1)" > src.js
mkdir -p .claude/tasks; echo t > .claude/tasks/t.md
git add src.js .claude/tasks/t.md
chk "T14a mixed code+.claude BLOCKED on main" '! git commit -q -m mixed 2>/dev/null'

newrepo mergehead; echo a>a; hookon; gitflow_init >/dev/null 2>&1
git checkout -q main
echo "console.log(1)" > src.js; git add src.js
touch "$(git rev-parse --git-dir)/MERGE_HEAD"
chk "T14b MERGE_HEAD exemption allows commit on main" 'git commit -q -m "resolve conflict" 2>/dev/null'

newrepo root14c
git symbolic-ref HEAD refs/heads/main   # name the unborn branch 'main' (protected)
gitflow_install_hook   # write + activate BEFORE any commit (unlike newrepo/hookon)
echo x > x.txt; git add x.txt
chk "T14c root commit succeeds hook-active-before-first-commit" 'git commit -q -m root 2>/dev/null'

echo "T15 — init identity precheck: no identity → rc1, zero mutation"
d="$WORK/noident"; rm -rf "$d"; mkdir -p "$d"; cd "$d" || exit 1
git init -q
echo a > a.txt
init_rc=0
GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null gitflow_init >/dev/null 2>&1 || init_rc=$?
chk "T15 rc 1 (identity unset)"    "[ $init_rc -eq 1 ]"
chk "T15 no develop branch"        '! git rev-parse --verify -q refs/heads/develop >/dev/null'
chk "T15 unborn HEAD (no commit)"  '! git rev-parse --verify -q HEAD >/dev/null 2>&1'
chk "T15 hooksPath unset"          '[ -z "$(git config core.hooksPath 2>/dev/null)" ]'
chk "T15 nothing staged"           '[ -z "$(git diff --cached --name-only)" ]'
chk "T15 no .gitignore written"    '[ ! -e .gitignore ]'
chk "T15 no .githooks written"     '[ ! -d .githooks ]'

echo "T16 — gitleaks pre-commit backstop (job7), independent of branch protection"
newrepo gl; echo a>a; hookon; gitflow_init >/dev/null 2>&1
gitflow_start feature glwork >/dev/null 2>&1

# T16a — a real secret pattern staged on a working branch (not main/develop,
# proving this backstop is NOT gated by the branch-protection check above it)
printf 'aws_access_key_id = AKIA%s\n' "GDR5XRBXYARW2I5N" > secret.txt
git add secret.txt
# shellcheck disable=SC2034  # gl_out is used in the deferred chk eval strings
gl_out="$(git commit -q -m "add secret" 2>&1)"; gl_rc=$?
chk "T16a fake secret on feature branch → blocked" "[ $gl_rc -ne 0 ]"
chk "T16a message mentions gitleaks"               'printf "%s" "$gl_out" | grep -qi gitleaks'
chk "T16a nothing committed"          '! grep -q "add secret" < <(git log --oneline 2>/dev/null)'
git restore --staged secret.txt 2>/dev/null || true; rm -f secret.txt

# T16b — a clean commit is unaffected
echo clean > clean.txt; git add clean.txt
chk "T16b clean commit still succeeds" 'git commit -q -m "clean work" 2>/dev/null'

# T16c — gitleaks missing from PATH → warn, never block (defense in depth
# must not become a new single point of failure). A distro package puts
# gitleaks in /usr/bin next to git, so "PATH without gitleaks" is a symlink
# farm of /usr/bin minus gitleaks, not a shorter PATH.
nogl="$WORK/nogl-bin"; mkdir -p "$nogl"
for f in /usr/bin/*; do ln -s "$f" "$nogl/" 2>/dev/null; done
rm -f "$nogl/gitleaks"
echo clean2 > clean2.txt; git add clean2.txt
# shellcheck disable=SC2034  # noleaks_out is used in the deferred chk eval strings
noleaks_out="$(PATH="$nogl" git commit -q -m "clean work 2" 2>&1)"; noleaks_rc=$?
chk "T16c missing-gitleaks → still commits (rc0)" "[ $noleaks_rc -eq 0 ]"
chk "T16c missing-gitleaks → warns"    'printf "%s" "$noleaks_out" | grep -qi "not installed"'

echo "T17 — finish auto-purges transient superpowers artifacts (BDR-065)"
# T17a — feature carrying docs/superpowers spec+plan: purged before merge,
# develop TIP clean, artifacts still recoverable from history (archive property)
newrepo purgefeat; git config claude.trackClaudeFiles true; echo a>a; hookon; gitflow_init >/dev/null 2>&1
gitflow_start feature pf >/dev/null 2>&1
mkdir -p docs/superpowers/specs docs/superpowers/plans
echo spec > docs/superpowers/specs/s.md
echo plan > docs/superpowers/plans/p.md
echo code > feat.txt
git add -A; git commit -q -m "feat + transient spec/plan"
gitflow_finish >/dev/null 2>&1
# the add-commit stays reachable from develop via the --no-ff merge's 2nd parent;
# --full-history defeats the path simplification that hides it, and `git show
# <sha>:path` proves BDR-065's "git history = the archive" recovery.
# shellcheck disable=SC2034  # pf_add_sha is used in the deferred chk eval string
pf_add_sha="$(git log develop --full-history --format=%H -- docs/superpowers/specs/s.md | tail -1)"
chk "T17a merged into develop"           'grep -q "Merge feature/pf into develop" < <(git log develop --oneline)'
chk "T17a develop TIP has no transient"  '[ -z "$(git ls-tree -r develop --name-only -- docs/superpowers)" ]'
chk "T17a purge commit on record"        'grep -q "purge transient planning artifacts" < <(git log develop --oneline)'
chk "T17a artifact recoverable from history" '[ "$(git show "$pf_add_sha":docs/superpowers/specs/s.md 2>/dev/null)" = spec ]'
chk "T17a non-transient code survives"   'grep -qx feat.txt < <(git ls-tree -r develop --name-only)'
chk "T17a feature branch deleted"        '! git rev-parse --verify -q refs/heads/feature/pf >/dev/null'

# T17b — no artifacts → purge is a silent no-op, no spurious commit
newrepo purgenone; echo a>a; hookon; gitflow_init >/dev/null 2>&1
gitflow_start feature pn >/dev/null 2>&1; echo w>w.txt; git add w.txt; git commit -q -m w
gitflow_finish >/dev/null 2>&1
chk "T17b merged into develop"     'grep -q "Merge feature/pn into develop" < <(git log develop --oneline)'
chk "T17b no purge commit created" '! grep -q "purge transient" < <(git log develop --oneline)'

# T17c — opt-out (GITFLOW_PURGE_TRANSIENT=0) keeps the artifacts on develop
newrepo purgeoff; git config claude.trackClaudeFiles true; echo a>a; hookon; gitflow_init >/dev/null 2>&1
gitflow_start feature po >/dev/null 2>&1
mkdir -p docs/superpowers/specs; echo spec > docs/superpowers/specs/s.md
git add -A; git commit -q -m "feat + spec"
GITFLOW_PURGE_TRANSIENT=0 gitflow_finish >/dev/null 2>&1
chk "T17c opt-out keeps transient on develop TIP" '[ -n "$(git ls-tree -r develop --name-only -- docs/superpowers)" ]'

# T17d — chore is OUT of purge scope (only feature/bugfix originate artifacts)
newrepo purgechore; git config claude.trackClaudeFiles true; echo a>a; hookon; gitflow_init >/dev/null 2>&1
gitflow_start chore pc >/dev/null 2>&1
mkdir -p docs/superpowers/specs; echo spec > docs/superpowers/specs/s.md
git add -A; git commit -q -m "chore + spec"
gitflow_finish >/dev/null 2>&1
chk "T17d chore leaves transient (not in scope)" '[ -n "$(git ls-tree -r develop --name-only -- docs/superpowers)" ]'

echo "T18 — auto-push: branch pushed at start, every commit pushed (BDR-095)"
newrepo pushsrc; echo a>a; hookon; gitflow_init >/dev/null 2>&1
bare="$WORK/pushsrc.git"; git init -q --bare "$bare"; git remote add origin "$bare"
git push -q origin main develop 2>/dev/null
gitflow_start feature ap >/dev/null 2>&1
chk "T18a start pushed the branch"        'grep -q feature/ap < <(git ls-remote --heads origin feature/ap)'
echo w>w; git add w; git commit -q -m w 2>/dev/null
chk "T18b commit pushed by post-commit"   '[ "$(git rev-parse HEAD)" = "$(git -C "$bare" rev-parse feature/ap)" ]'
echo w2>>w; git add w; GITFLOW_NO_PUSH=1 git commit -q -m w2 2>/dev/null
chk "T18c GITFLOW_NO_PUSH=1 → not pushed" '[ "$(git rev-parse HEAD)" != "$(git -C "$bare" rev-parse feature/ap)" ]'
git config gitflow.autopush false
echo w2b>>w; git add w; git commit -q -m w2b 2>/dev/null
chk "T18h gitflow.autopush=false → not pushed" '[ "$(git rev-parse HEAD)" != "$(git -C "$bare" rev-parse feature/ap)" ]'
git config --unset gitflow.autopush
git remote set-url origin /nonexistent/x.git
echo w3>>w; git add w
# shellcheck disable=SC2034  # ap_out/ap_rc are read by the deferred chk evals
ap_out="$(git commit -q -m w3 2>&1)"; ap_rc=$?
chk "T18d unreachable origin → commit still succeeds" "[ $ap_rc -eq 0 ]"
chk "T18e unreachable origin → loud warning"         'printf "%s" "$ap_out" | grep -q "FAILED"'
git remote set-url origin "$bare"
gitflow_finish >/dev/null 2>&1
chk "T18f finish pushed develop (merge commit)"      '[ "$(git rev-parse develop)" = "$(git -C "$bare" rev-parse develop)" ]'
newrepo noremote; echo a>a; hookon; gitflow_init >/dev/null 2>&1
gitflow_start feature nr >/dev/null 2>&1; echo w>w; git add w
# shellcheck disable=SC2034
nr_out="$(git commit -q -m w 2>&1)"; nr_rc=$?
chk "T18g no origin → silent, commit ok"            "[ $nr_rc -eq 0 ] && ! printf '%s' \"\$nr_out\" | grep -q FAILED"

echo "T18m — manual-push mode: gitflow.autopush=false (human-set) → nothing pushed, finish still deletes"
newrepo manual; echo a>a; hookon; gitflow_init >/dev/null 2>&1
bare="$WORK/manual.git"; git init -q --bare "$bare"; git remote add origin "$bare"
git push -q -u origin main develop 2>/dev/null
chk "T18m0 develop tracks origin/develop" "git rev-parse -q --verify 'develop@{u}' >/dev/null"
git config gitflow.autopush false
gitflow_start feature manual >/dev/null 2>&1
chk "T18i start → branch local, no copy on origin" 'git rev-parse --verify -q refs/heads/feature/manual >/dev/null && ! git ls-remote --exit-code --heads origin feature/manual >/dev/null 2>&1'
echo m>m.txt; git add m.txt; git commit -q -m m
dev_remote_before=$(git -C "$bare" rev-parse develop)
gitflow_finish >/dev/null 2>&1; fin_rc=$?
chk "T18j finish → merged locally, origin develop unchanged, branch deleted" "[ $fin_rc -eq 0 ] && grep -q 'Merge feature/manual into develop' < <(git log develop --format=%s) && [ \"\$(git -C \"$bare\" rev-parse develop)\" = \"$dev_remote_before\" ] && ! git rev-parse --verify -q refs/heads/feature/manual >/dev/null"
git config gitflow.autopush true; gitflow_start feature lag >/dev/null 2>&1
git config gitflow.autopush false
echo l>l.txt; git add l.txt; git commit -q -m l
gitflow_finish >"$WORK/lag.out" 2>&1; lag_rc=$?
chk "T18k lagging upstream → finish deletes, remote copy left in place" "[ $lag_rc -eq 0 ] && ! git rev-parse --verify -q refs/heads/feature/lag >/dev/null && [ \"\$(git -C \"$bare\" rev-parse develop)\" = \"$dev_remote_before\" ] && grep -q 'left in place' \"$WORK/lag.out\" && git ls-remote --exit-code --heads origin feature/lag >/dev/null 2>&1"
git config gitflow.autopush true; gitflow_start feature np >/dev/null 2>&1
git config gitflow.autopush false
echo n>n.txt; git add n.txt; git commit -q -m n
GITFLOW_NO_PUSH=1 gitflow_finish >"$WORK/np.out" 2>&1; np_rc=$?
chk "T18o NO_PUSH → silent on the remote copy" "[ $np_rc -eq 0 ] && ! git rev-parse --verify -q refs/heads/feature/np >/dev/null && ! grep -q 'left in place' \"$WORK/np.out\" && git ls-remote --exit-code --heads origin feature/np >/dev/null 2>&1"
git remote set-url origin /nonexistent/x.git
gitflow_start feature off2 >"$WORK/off2.out" 2>&1
chk "T18n offline, nothing recorded → silent, branch created" "! grep -q behind \"$WORK/off2.out\" && git rev-parse --verify -q refs/heads/feature/off2 >/dev/null"
git remote set-url origin "$bare"; git checkout -q develop
other="$WORK/manual-other"; git clone -q "$bare" "$other" 2>/dev/null
( cd "$other" && git config user.email t@t && git config user.name t \
  && git config core.hooksPath /dev/null && git checkout -q develop \
  && echo o>o.txt && git add o.txt && git commit -q -m o \
  && git push -q origin develop ) >/dev/null 2>&1
div_err="$WORK/div.err"
div_out=$(gitflow_start feature div 2>"$div_err")
chk "T18l diverged base → warns on stderr, stdout stays the branch name" "[ \"$div_out\" = feature/div ] && grep -q 'behind origin/develop' \"$div_err\" && git rev-parse --verify -q refs/heads/feature/div >/dev/null"

echo "T18q — fail closed: unparseable gitflow.autopush → nothing pushes, named (BDR-114)"
newrepo badval; echo a>a; hookon; gitflow_init >/dev/null 2>&1
bare="$WORK/badval.git"; git init -q --bare "$bare"; git remote add origin "$bare"
git push -q -u origin main develop 2>/dev/null
git config gitflow.autopush flase
gitflow_start feature bad >/dev/null 2>"$WORK/q1.err"
chk "T18q1 start → branch local, not on origin, value named" "git rev-parse --verify -q refs/heads/feature/bad >/dev/null && ! git ls-remote --exit-code --heads origin feature/bad >/dev/null 2>&1 && grep -q 'not a boolean' \"$WORK/q1.err\""
echo b>b.txt; git add b.txt; git commit -q -m b 2>"$WORK/q2.err"
chk "T18q2 commit → not pushed, hook says NOT pushed" "! git ls-remote --exit-code --heads origin feature/bad >/dev/null 2>&1 && grep -q 'NOT pushed' \"$WORK/q2.err\""
dev_before=$(git -C "$bare" rev-parse develop)
gitflow_finish >/dev/null 2>&1; q_rc=$?
chk "T18q3 finish → merged locally, origin develop unchanged" "[ $q_rc -eq 0 ] && [ \"\$(git -C \"$bare\" rev-parse develop)\" = \"$dev_before\" ] && ! git rev-parse --verify -q refs/heads/feature/bad >/dev/null"
git config gitflow.autopush true
gitflow_start feature good >/dev/null 2>&1
echo g>g.txt; git add g.txt; git commit -q -m g 2>/dev/null
chk "T18q4 true → post-commit pushed (tips equal)" '[ "$(git rev-parse HEAD)" = "$(git -C "$bare" rev-parse feature/good)" ]'
_gitflow_emit_push_hook post-commit > "$WORK/pc.sh"
chk "T18q5a emitted hook carries the rc:value case" "[ -s \"$WORK/pc.sh\" ] && grep -qF 'case \"\$rc:\$v\"' \"$WORK/pc.sh\""
if command -v shellcheck >/dev/null 2>&1; then
  chk "T18q5 emitted hook is POSIX-clean" "shellcheck -s sh \"$WORK/pc.sh\""
else
  ok "T18q5 skipped (no shellcheck)"
fi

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

echo "T20 — reconcile-hooks: a stale .githooks/ is refreshed, a current one is left alone"
newrepo rec; echo a>a; hookon; gitflow_init >/dev/null 2>&1
rm -f .githooks/post-commit; echo "# stale" >> .githooks/pre-commit
# shellcheck disable=SC2034
rec_out="$(gitflow_reconcile_hooks 2>/dev/null)"
chk "T20a names the refreshed hooks"      'printf "%s" "$rec_out" | grep -q "pre-commit" && printf "%s" "$rec_out" | grep -q "post-commit"'
chk "T20b pre-commit rewritten == emitted" 'diff -q <(_gitflow_emit_pre_commit) .githooks/pre-commit >/dev/null'
chk "T20c post-commit restored"            '[ -x .githooks/post-commit ]'
chk "T20d second run is silent"            '[ -z "$(gitflow_reconcile_hooks 2>/dev/null)" ]'
mkdir -p sub; cd sub || exit 1; echo "# stale" >> ../.githooks/post-merge
chk "T20e works from a subdirectory"       'grep -q post-merge < <(gitflow_reconcile_hooks 2>/dev/null)'
cd .. || exit 1
newrepo plain; echo a>a; git add a; git commit -q -m a
chk "T20f non-gitflow repo → silent, no .githooks created" '[ -z "$(gitflow_reconcile_hooks 2>/dev/null)" ] && [ ! -d .githooks ]'

echo "T21 — pre-commit whitelist + per-repo protect opt-out"
newrepo wl; git config claude.trackClaudeFiles true; echo a>a; hookon; gitflow_init >/dev/null 2>&1
git checkout -q develop
echo "# tweak" >> .githooks/post-merge; git add .githooks/post-merge
chk "T21a .githooks/-only commit on develop → allowed" '.githooks/pre-commit 2>/dev/null'
echo code>code.txt; git add code.txt
chk "T21b .githooks/ + code on develop → blocked"    '! .githooks/pre-commit 2>/dev/null'
git config gitflow.protect false
chk "T21c gitflow.protect=false → allowed"           '.githooks/pre-commit 2>/dev/null'
git config --unset gitflow.protect
git restore --staged code.txt .githooks/post-merge 2>/dev/null || true
git reset -q; rm -f code.txt
# allowlist (memory, tasks, audits, deploy, .githooks): any other .claude/ path blocks
mkdir -p .claude/rules .claude/tasks .claude/memory .claude/audits .claude/deploy
echo r > .claude/rules/x.md; echo '{}' > .claude/settings.json
git add .claude/rules/x.md; git -c core.hooksPath=/dev/null commit -q -m "seed rules"
echo r2 >> .claude/rules/x.md; git add .claude/rules/x.md
chk "T21d .claude/rules-only on develop → blocked"    '! .githooks/pre-commit 2>/dev/null'
git reset -q; git checkout -q -- .claude/rules/x.md
git add .claude/settings.json
chk "T21e .claude/settings.json-only on develop → blocked" '! .githooks/pre-commit 2>/dev/null'
git reset -q
git mv .claude/rules/x.md .claude/tasks/x.md
chk "T21f rename rules→tasks on develop → blocked (--no-renames)" '! .githooks/pre-commit 2>/dev/null'
git reset -q --hard
for d in memory tasks audits deploy; do
  echo "$d" > ".claude/$d/n.md"; git add ".claude/$d/n.md"
  chk "T21g .claude/$d-only on develop → allowed" '.githooks/pre-commit 2>/dev/null'
  git reset -q
done
echo m > .claude/memory/n.md; echo r3 >> .claude/rules/x.md
git add .claude/memory/n.md .claude/rules/x.md
chk "T21h memory + rules mix on develop → blocked" '! .githooks/pre-commit 2>/dev/null'
git reset -q --hard

echo "T22 — delete guard: never main/develop, never unmerged (premise: -d is dead once the upstream is in sync)"
newrepo delguard; echo a>a; hookon; gitflow_init >/dev/null 2>&1
bare="$WORK/delguard.git"; git init -q --bare "$bare"; git remote add origin "$bare"
git push -q origin main develop 2>/dev/null
gitflow_start feature weak >/dev/null 2>&1; echo w>w; git add w; git commit -q -m w 2>/dev/null
git checkout -q develop
chk "T22a PREMISE: git branch -d deletes an UNMERGED branch whose upstream is in sync" \
    'git branch -q -d feature/weak 2>/dev/null && ! git rev-parse --verify -q refs/heads/feature/weak >/dev/null'
gitflow_start feature keep >/dev/null 2>&1; echo k>k; git add k; git commit -q -m k 2>/dev/null
chk "T22b merged_into_base: unmerged → false"        '! gitflow_merged_into_base feature/keep'
# shellcheck disable=SC2034  # *_rc are read by the deferred chk evals
del_rc=0; gitflow_delete feature/keep >/dev/null 2>&1 || del_rc=$?
chk "T22c gitflow_delete refuses an unmerged branch (rc 5)" "[ $del_rc -eq 5 ]"
chk "T22d … and the branch is kept"                  'git rev-parse --verify -q refs/heads/feature/keep >/dev/null'
dev_rc=0; gitflow_delete develop >/dev/null 2>&1 || dev_rc=$?
chk "T22e refuses develop (rc 6), develop kept"      "[ $dev_rc -eq 6 ] && git rev-parse --verify -q refs/heads/develop >/dev/null"
main_rc=0; gitflow_delete main >/dev/null 2>&1 || main_rc=$?
chk "T22f refuses main (rc 6), main kept"            "[ $main_rc -eq 6 ] && git rev-parse --verify -q refs/heads/main >/dev/null"
nope_rc=0; gitflow_delete feature/nope >/dev/null 2>&1 || nope_rc=$?
chk "T22g unknown branch → rc 2"                     "[ $nope_rc -eq 2 ]"
git checkout -q develop; git merge -q --no-ff -m "merge keep" feature/keep 2>/dev/null
chk "T22h merged_into_base: merged into develop → true" 'gitflow_merged_into_base feature/keep'
chk "T22i gitflow_delete deletes a merged branch"    'gitflow_delete feature/keep >/dev/null 2>&1 && ! git rev-parse --verify -q refs/heads/feature/keep >/dev/null'
git checkout -q main; git checkout -q -b hotfix/h; echo h>h; git add h; git commit -q -m h 2>/dev/null
git checkout -q main; git merge -q --no-ff -m "merge h" hotfix/h 2>/dev/null
chk "T22j merged into main only → deletable"         'gitflow_delete hotfix/h >/dev/null 2>&1 && ! git rev-parse --verify -q refs/heads/hotfix/h >/dev/null'
chk "T22k CLI: merged verb"                          'bash "$HERE/gitflow.sh" merged develop'
newrepo nobase; git symbolic-ref HEAD refs/heads/trunk; echo a>a; git add a; git commit -q -m a
git checkout -q -b topic; echo t>t; git add t; git commit -q -m t; git checkout -q trunk
chk "T22l no main/develop in the repo → refuses (fail closed), branch kept" \
    '! gitflow_delete topic >/dev/null 2>&1 && git rev-parse --verify -q refs/heads/topic >/dev/null'

echo "T23 — reference-transaction hook: main/develop can never be deleted or renamed, whatever the command"
newrepo rt; echo a>a; hookon; gitflow_init >/dev/null 2>&1
chk "T23a hook installed + executable"               '[ -x .githooks/reference-transaction ]'
gitflow_start feature rt >/dev/null 2>&1   # stand on a working branch: git itself would allow deleting develop
chk "T23b force-delete develop → blocked, develop kept"    '! git branch -D develop >/dev/null 2>&1 && git rev-parse --verify -q refs/heads/develop >/dev/null'
chk "T23c force-delete main → blocked, main kept"          '! git branch -D main >/dev/null 2>&1 && git rev-parse --verify -q refs/heads/main >/dev/null'
chk "T23d update-ref -d refs/heads/develop → blocked"      '! git update-ref -d refs/heads/develop >/dev/null 2>&1 && git rev-parse --verify -q refs/heads/develop >/dev/null'
chk "T23e rename develop → blocked, nothing renamed" \
    '! git branch -m develop dev2 >/dev/null 2>&1 && git rev-parse --verify -q refs/heads/develop >/dev/null && ! git rev-parse --verify -q refs/heads/dev2 >/dev/null'
echo r>r; git add r; git commit -q -m r 2>/dev/null
chk "T23f ordinary commit unaffected"                '[ "$(git log -1 --format=%s)" = r ]'
git checkout -q develop; git checkout -q feature/rt
chk "T23g checkout unaffected"                       '[ "$(git symbolic-ref --short HEAD)" = feature/rt ]'
gitflow_finish >/dev/null 2>&1
chk "T23h finish: the merged feature still deletes through the hook" '! git rev-parse --verify -q refs/heads/feature/rt >/dev/null'
git checkout -q -b feature/tmp; git checkout -q develop
chk "T23i a non-protected branch passes the hook"    'git branch -d feature/tmp >/dev/null 2>&1'
git config gitflow.protect false; git checkout -q main
chk "T23j gitflow.protect=false → develop deletable (foreign-clone opt-out)" \
    'git branch -D develop >/dev/null 2>&1 && ! git rev-parse --verify -q refs/heads/develop >/dev/null'
git config --unset gitflow.protect
chk "T23k CLI: hooks verb lists the six hooks" \
    '[ "$(bash "$HERE/gitflow.sh" hooks | tr "\n" " ")" = "pre-commit post-commit post-merge reference-transaction commit-msg pre-push " ]'

echo "T24 — remote copy removed after a verified merge (best effort; never a base, never an unmerged tip)"
newrepo rdel; echo a>a; hookon; gitflow_init >/dev/null 2>&1
bare="$WORK/rdel.git"; git init -q --bare "$bare"; git remote add origin "$bare"
git push -q origin main develop 2>/dev/null
gitflow_start feature rd >/dev/null 2>&1; echo w>w; git add w; git commit -q -m w 2>/dev/null
chk "T24a precondition: origin/feature/rd exists"    'git ls-remote --exit-code --heads origin feature/rd >/dev/null 2>&1'
# shellcheck disable=SC2034  # *_out/*_rc are read by the deferred chk evals
fin_out="$(gitflow_finish 2>&1)"
chk "T24b finish removed origin/feature/rd, said so" '! git ls-remote --exit-code --heads origin feature/rd >/dev/null 2>&1 && printf "%s" "$fin_out" | grep -q "removed origin/feature/rd"'
chk "T24c develop + main still on origin"           'git ls-remote --exit-code --heads origin develop >/dev/null 2>&1 && git ls-remote --exit-code --heads origin main >/dev/null 2>&1'
# a commit pushed from elsewhere onto origin/feature/ahead, never merged → remote copy KEPT
gitflow_start feature ahead >/dev/null 2>&1; echo x>x; git add x; git commit -q -m x 2>/dev/null
git checkout -q develop; git merge -q --no-ff -m "merge ahead" feature/ahead 2>/dev/null
other="$WORK/rdel-other"; git clone -q "$bare" "$other" 2>/dev/null
( cd "$other" && git config core.hooksPath /dev/null && git config user.email o@o && git config user.name o \
  && git checkout -q feature/ahead && echo z>z && git add z && git commit -q -m elsewhere && git push -q origin feature/ahead 2>/dev/null )
# shellcheck disable=SC2034
ah_out="$(gitflow_delete feature/ahead 2>&1)"; ah_rc=$?
chk "T24d local merged branch deleted, rc 0"        "[ $ah_rc -eq 0 ] && ! git rev-parse --verify -q refs/heads/feature/ahead >/dev/null"
chk "T24e remote tip holds an unmerged commit → origin copy KEPT, loud" \
    'git ls-remote --exit-code --heads origin feature/ahead >/dev/null 2>&1 && printf "%s" "$ah_out" | grep -q KEPT'
# never pushed → nothing to remove, silent
GITFLOW_NO_PUSH=1 gitflow_start feature local >/dev/null 2>&1; echo l>l; git add l; GITFLOW_NO_PUSH=1 git commit -q -m l 2>/dev/null
git checkout -q develop; GITFLOW_NO_PUSH=1 git merge -q --no-ff -m "merge local" feature/local 2>/dev/null
# shellcheck disable=SC2034
nl_out="$(gitflow_delete feature/local 2>&1)"; nl_rc=$?
chk "T24f no remote copy → rc 0, silent"             "[ $nl_rc -eq 0 ] && [ -z \"\$nl_out\" ]"
# origin unreachable → local gone, loud, rc 0, remote copy untouched
gitflow_start feature off >/dev/null 2>&1; echo o>o; git add o; git commit -q -m o 2>/dev/null
git checkout -q develop; git merge -q --no-ff -m "merge off" feature/off 2>/dev/null
git remote set-url origin /nonexistent/x.git
# shellcheck disable=SC2034
off_out="$(gitflow_delete feature/off 2>&1)"; off_rc=$?
git remote set-url origin "$bare"
chk "T24g origin unreachable → local deleted, rc 0, loud 'NOT removed'" \
    "[ $off_rc -eq 0 ] && ! git rev-parse --verify -q refs/heads/feature/off >/dev/null && printf '%s' \"\$off_out\" | grep -q 'NOT removed'"
chk "T24h … remote copy still there"                'git ls-remote --exit-code --heads origin feature/off >/dev/null 2>&1'
# gitflow.autopush=false (no push rights) → remote copy untouched
gitflow_start feature np >/dev/null 2>&1; echo n>n; git add n; git commit -q -m n 2>/dev/null
git checkout -q develop; git merge -q --no-ff -m "merge np" feature/np 2>/dev/null
git config gitflow.autopush false
gitflow_delete feature/np >/dev/null 2>&1
git config --unset gitflow.autopush
chk "T24i gitflow.autopush=false → remote copy untouched" 'git ls-remote --exit-code --heads origin feature/np >/dev/null 2>&1'

echo "T25 — CLI start outside a git repo fails"
nogit="$WORK/nogit"; mkdir -p "$nogit"; cd "$nogit" || exit 1
# shellcheck disable=SC2034  # read by the eval in chk
nogit_out="$(bash "$HERE/gitflow.sh" start chore x 2>&1)"; nogit_rc=$?
chk "T25a rc non-zero"       "[ $nogit_rc -ne 0 ]"
chk "T25b names the missing base" 'printf "%s" "$nogit_out" | grep -q "base .develop. missing"'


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
newrepo vinitcred; git symbolic-ref HEAD refs/heads/master; echo u>u; git add u; git commit -q -m up
git remote add origin https://u:s3cr3t@example.invalid/r.git
# shellcheck disable=SC2034  # read by the deferred chk evals
cred_out="$(gitflow_init --vendor 2>&1)"
chk "T29m origin's URL printed without userinfo (no password in the output)" '! printf "%s" "$cred_out" | grep -q s3cr3t && printf "%s" "$cred_out" | grep -qF "https://example.invalid/r.git"'

echo "T30 — vendor deliver: annotated tag on alphalink/latest, no merge, no patch tags, tag pushed by deliver (auto mode)"
vendorrepo vdel
bare="$WORK/vdel.git"; git init -q --bare "$bare"; git remote add origin "$bare"
git push -q origin alphalink/latest upstream/latest 2>/dev/null
gitflow_start feature a >/dev/null 2>&1; echo a > fa; git add fa; git commit -q -m fa; gitflow_finish >/dev/null 2>&1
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
mkdir -p .claude/memory; echo m > ".claude/memory/décision.md"; git add ".claude/memory/décision.md"
chk "T31g a non-ASCII path under .claude/ is blocked" '! "$HOOKSH" .githooks/pre-commit 2>/dev/null'
git reset -q; rm -rf .claude
mkdir -p .Claude; echo m > .Claude/x; git add .Claude/x
chk "T31h .Claude/ (other case) is blocked" '! "$HOOKSH" .githooks/pre-commit 2>/dev/null'
git reset -q; rm -rf .Claude
# T31i — vendor fork + local opt-in: the opt-in is ignored (BDR-159), pre-commit and pre-push still refuse
git config claude.trackClaudeFiles true
for p in .claude/x .gstack/x; do
  mkdir -p "$(dirname "$p")"; echo m > "$p"; git add "$p"
  chk "T31i vendor fork + opt-in: $p still blocked at pre-commit" '! "$HOOKSH" .githooks/pre-commit 2>/dev/null'
  git reset -q; rm -rf .claude .gstack
done
bare_vpc="$WORK/vpc.git"; git init -q --bare "$bare_vpc"; git remote add origin "$bare_vpc"
mkdir -p .claude; echo m > .claude/x; git add .claude/x
git -c core.hooksPath=/dev/null commit -q -m "claude file, hooks off"
chk "T31i vendor fork + opt-in: pushing a commit that adds .claude/x is refused (pre-push)" '! git -c core.hooksPath=.githooks push -q origin alphalink/feature/x >/dev/null 2>&1'
git reset -q --hard HEAD~1; rm -rf .claude
# T31j — vendor fork: deleting a tracked Claude file is refused too (elsewhere deletions pass)
mkdir -p .claude; echo m > .claude/x; git add .claude/x
git -c core.hooksPath=/dev/null commit -q -m "claude file, hooks off"
git rm -q .claude/x
chk "T31j vendor fork: deletion of a tracked .claude/x is blocked" '! "$HOOKSH" .githooks/pre-commit 2>/dev/null'
git reset -q --hard HEAD~1; git config --unset claude.trackClaudeFiles
mkdir -p src; echo c > src/a.c; git add src/a.c
chk "T31h2 an ordinary file on a patch branch still commits" 'GITFLOW_NO_PUSH=1 git commit -q -m c >/dev/null 2>&1'
# T31k — vendor fork: upstream/latest carries upstream's imported code, a patch branch does not
vk_seed() { mkdir -p .claude; echo m > .claude/settings.json; echo m > CLAUDE.md; git add .claude/settings.json CLAUDE.md; git -c core.hooksPath=/dev/null commit -q -m "imported, hooks off"; }
git checkout -q upstream/latest; vk_seed
chk "T31k1 vendor fork: CLAUDE.md + .claude/settings.json pushed to upstream/latest allowed" 'git -c core.hooksPath=.githooks push -q origin upstream/latest >/dev/null 2>&1 && git ls-remote --exit-code origin refs/heads/upstream/latest >/dev/null'
git checkout -q alphalink/feature/x; vk_seed
chk "T31k2 vendor fork: the same content pushed from a patch branch refused, path listed" '! git -c core.hooksPath=.githooks push origin alphalink/feature/x >"$WORK/pp.out" 2>&1 && grep -q "\.claude/settings.json" "$WORK/pp.out"'
git reset -q --hard HEAD~1
# T31k3-6 — the upstream skip needs a positive marker AND local ref = remote ref = upstream/latest
# (hook probed by piping the pre-push stdin lines in: nothing is pushed)
mkdir -p .claude; echo m > .claude/x; git add .claude/x; git -c core.hooksPath=/dev/null commit -q -m "claude file, hooks off"
vk_sha=$(git rev-parse HEAD); vk_zero=0000000000000000000000000000000000000000
vk_push() { printf '%s %s %s %s\n' "$1" "$vk_sha" "$2" "$vk_zero" | "$HOOKSH" .githooks/pre-push origin url 2>&1; }
mkdir -p "$WORK/vk-shim"; printf '#!/bin/sh\n[ "$1" = for-each-ref ] && exit 1\nexec %s "$@"\n' "$(command -v git)" > "$WORK/vk-shim/git"; chmod +x "$WORK/vk-shim/git"
# shellcheck disable=SC2034  # read by the deferred chk evals
vk_out=$(PATH="$WORK/vk-shim:$PATH" vk_push refs/heads/upstream/latest refs/heads/upstream/latest); vk_rc=$?
chk "T31k3 marker detection error + push to upstream/latest: refused (rc 1, BLOCKED)" '[ "$vk_rc" = 1 ] && printf "%s\n" "$vk_out" | grep -q "BLOCKED"'
chk "T31k3b same probe, no shim: the skip applies (rc 0)" 'vk_push refs/heads/upstream/latest refs/heads/upstream/latest >/dev/null'
chk "T31k4 alphalink/feature/x:upstream/latest (local ref differs) refused" '! vk_push refs/heads/alphalink/feature/x refs/heads/upstream/latest >/dev/null'
chk "T31k4b HEAD:upstream/latest refused" '! vk_push HEAD refs/heads/upstream/latest >/dev/null'
git reset -q --hard HEAD~1
# a non-vendor repo (no marker ref) judges a push to upstream/latest; a bare local branch alphalink/latest IS the marker (local ref only, no setup needed), so the skip applies there
newrepo nvk; echo a > a; git add a; git -c core.hooksPath=/dev/null commit -q -m a; hookon; gitflow_init >/dev/null 2>&1
mkdir -p .claude; echo m > .claude/x; git add .claude/x; git -c core.hooksPath=/dev/null commit -q -m "claude file, hooks off"
vk_sha=$(git rev-parse HEAD)
chk "T31k5 non-vendor repo: push to upstream/latest judged, refused" '! vk_push refs/heads/upstream/latest refs/heads/upstream/latest >/dev/null'
git branch alphalink/latest HEAD~1
chk "T31k6 plain local branch alphalink/latest counts as the marker (positive): upstream/latest skip applies" 'vk_push refs/heads/upstream/latest refs/heads/upstream/latest >/dev/null'
chk "T31k6b ... but alphalink/latest:upstream/latest-style mismatch stays refused" '! vk_push refs/heads/alphalink/latest refs/heads/upstream/latest >/dev/null'
newrepo vpcr; echo a>a; hookon; gitflow_init >/dev/null 2>&1
git update-ref refs/remotes/fork/alphalink/latest HEAD   # vendor marker on a remote only
git checkout -q develop; echo x>>a; git add a
chk "T31e remote-only marker: develop still protected" '! "$HOOKSH" .githooks/pre-commit 2>/dev/null'
git reset -q --hard
chk "T31f no pre-DEP-14 vendor name in the lib source or in any emitted hook" '! grep -qE "(alphalink|[$]GITFLOW_VENDOR|[$]v|<vendor>)/(master|main|develop|upstream)" "$HERE/gitflow.sh" "$WORK"/emit-*'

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
git checkout -q -b alphalink/feature/sub upstream/latest; echo e1>e1; git add e1
git commit -q -m "Alphalink: rebrand the login banner"
chk "T33l a subject starting with Alphalink: survives, both trailers once" \
    '[ "$(git log -1 --format=%s)" = "Alphalink: rebrand the login banner" ] && [ "$(git log -1 --format=%B | grep -c "^Alphalink: feature/sub")" = 1 ] && [ "$(git log -1 --format=%B | grep -c "^Gbp-Pq: Topic")" = 1 ]'
echo e2>e2; git add e2
git commit -q -m "subject" -m "$(printf 'body line\nAlphalink: not a trailer\nlast body line')" -m "Signed-off-by: A <a@b>"
chk "T33m a body line starting with Alphalink: is kept, trailers added once" \
    'git log -1 --format=%B | grep -qx "Alphalink: not a trailer" && [ "$(git log -1 --format=%B | grep -c "^Alphalink: feature/sub")" = 1 ]'
echo e3>e3; git add e3
git commit -q -m "subject 3" -m "$(printf 'alphalink: feature/old\nGbp-Pq: topic feature/old\nGbp-Pq: Name 0001-x.patch')"
chk "T33n lower-case trailers are replaced, not duplicated; Gbp-Pq: Name kept" \
    '[ "$(git log -1 --format=%B | grep -ci "^alphalink:")" = 1 ] && [ "$(git log -1 --format=%B | grep -ci "^gbp-pq: topic")" = 1 ] && git log -1 --format=%B | grep -qx "Alphalink: feature/sub" && git log -1 --format=%B | grep -qx "Gbp-Pq: Name 0001-x.patch"'
newrepo vtrstd; echo a>a; git add a; git commit -q -m a; git branch develop; gitflow_install_hook
git checkout -q -b alphalink/feature/x; echo f>f; git add f; git commit -q -m f
chk "T33j standard repo: no trailer" '! git log -1 --format=%B | grep -qE "^(Alphalink|Gbp-Pq):"'

echo "T34 — gitflow_delete never deletes main, develop or master, in any mode"
vendorrepo vdelbase; git branch develop; git branch main
for b in develop main; do
  db_rc=0; GITFLOW_NO_PUSH=1 gitflow_delete "$b" >/dev/null 2>&1 || db_rc=$?
  chk "T34a vendor fork, local marker, $b merged → rc 6, kept" "[ $db_rc -eq 6 ] && git rev-parse --verify -q refs/heads/$b >/dev/null"
done
newrepo vdelstd; git symbolic-ref HEAD refs/heads/trunk; echo a>a; git add a; git commit -q -m a; git branch master
db_rc=0; GITFLOW_NO_PUSH=1 gitflow_delete master >/dev/null 2>&1 || db_rc=$?
chk "T34b standard repo, master merged → rc 6, kept" "[ $db_rc -eq 6 ] && git rev-parse --verify -q refs/heads/master >/dev/null"

echo "T35 — exact vendor marker: a branch below alphalink/latest is not the marker"
newrepo vprefix; git symbolic-ref HEAD refs/heads/master; echo a>a; git add a; git commit -q -m a; git branch develop; git branch alphalink/latest/x
chk "T35a only alphalink/latest/x → model standard" '[ "$(gitflow_model)" = standard ]'
gitflow_install_hook
git checkout -q develop; echo b>>a; git add a
chk "T35b pre-commit still blocks a commit on develop" '! "$HOOKSH" .githooks/pre-commit 2>/dev/null'
git reset -q --hard; git checkout -q master
chk "T35c reference-transaction still blocks git branch -D develop" '! git branch -D develop >/dev/null 2>&1 && git rev-parse --verify -q refs/heads/develop >/dev/null'
git checkout -q -b alphalink/feature/y; echo f>f; git add f; GITFLOW_NO_PUSH=1 git commit -q -m f >/dev/null 2>&1
chk "T35d commit-msg adds no trailer on alphalink/feature/y" '! git log -1 --format=%B | grep -qE "^(Alphalink|Gbp-Pq):"'

echo "T36 — vendor finish decides on origin's state (fetch, fast-forward the bases, skip a release gone on origin)"
vendorrepo vfo; bare3="$WORK/vfo.git"; git init -q --bare "$bare3"; git remote add origin "$bare3"
git push -q origin alphalink/latest upstream/latest 2>/dev/null
gitflow_start feature fa >/dev/null 2>&1; echo a > fa; git add fa; git commit -q -m fa
oth3="$WORK/vfo-other"; git clone -q "$bare3" "$oth3" 2>/dev/null
( cd "$oth3" && git config core.hooksPath /dev/null && git config user.email o@o && git config user.name o \
  && git checkout -q alphalink/latest && echo x>x && git add x && git commit -q -m "from elsewhere" && git push -q origin alphalink/latest 2>/dev/null )
remote_tip="$(git -C "$bare3" rev-parse alphalink/latest)"
gitflow_finish >/dev/null 2>&1
chk "T36a origin's alphalink/latest ahead → finish merges into the updated latest" "git merge-base --is-ancestor $remote_tip alphalink/latest && grep -q 'Merge alphalink/feature/fa into alphalink/latest' < <(git log alphalink/latest --oneline)"
vendorrepo vfr; bare4="$WORK/vfr.git"; git init -q --bare "$bare4"; git remote add origin "$bare4"
git push -q origin alphalink/latest upstream/latest 2>/dev/null
git branch alphalink/release/2.0 upstream/latest; git push -q -u origin alphalink/release/2.0 2>/dev/null
git push -q origin --delete alphalink/release/2.0 2>/dev/null
gitflow_start feature fb >/dev/null 2>&1; echo b > fb; git add fb; git commit -q -m fb
# shellcheck disable=SC2034  # read by the deferred chk evals
fb_err="$(gitflow_finish 2>&1 >/dev/null)"; fb_rc=$?
chk "T36b release deleted on origin → skipped (noted), not recreated there, latest still merged" "[ $fb_rc -eq 0 ] && printf '%s' \"\$fb_err\" | grep -q 'alphalink/release/2.0 was deleted on origin' && [ -z \"\$(git ls-remote --heads origin alphalink/release/2.0)\" ] && grep -q 'Merge alphalink/feature/fb into alphalink/latest' < <(git log alphalink/latest --oneline)"
vendorrepo vfu; bare5="$WORK/vfu.git"; git init -q --bare "$bare5"; git remote add origin "$bare5"
git push -q origin alphalink/latest upstream/latest 2>/dev/null
gitflow_start feature fc >/dev/null 2>&1; echo c > fc.txt; git add fc.txt; git commit -q -m fc
oth5="$WORK/vfu-other"; git clone -q "$bare5" "$oth5" 2>/dev/null
( cd "$oth5" && git config core.hooksPath /dev/null && git config user.email o@o && git config user.name o \
  && git checkout -q upstream/latest && echo u2>u2 && git add u2 && git commit -q -m "upstream 2" && git push -q origin upstream/latest 2>/dev/null )
fc_rc=0
# shellcheck disable=SC2034  # read by the deferred chk evals
fc_err="$(gitflow_finish 2>&1 >/dev/null)" || fc_rc=$?
chk "T36c origin's upstream/latest ahead, patch on the old base → upstream/latest fast-forwarded, rc 2 'does not descend'" "[ $fc_rc -eq 2 ] && [ \"\$(git rev-parse upstream/latest)\" = \"\$(git -C \"$bare5\" rev-parse upstream/latest)\" ] && printf '%s' \"\$fc_err\" | grep -q 'does not descend'"

echo "T37 — pre-commit: Claude's files stay local without the opt-in (any branch, protect false, root commit)"
newrepo pcl; echo a>a; git add a; git commit -q -m a; _gitflow_write_hook .githooks
git checkout -q -b feature/t; git config gitflow.protect false   # protect false: the scan must run before that exit
pcrun() { "$HOOKSH" .githooks/pre-commit 2>&1; }
# pcrefuses <name> → rc 1 AND the offending name in the output (not a bare failure)
pcrefuses() { local out rc; out="$(pcrun)"; rc=$?; [ "$rc" -eq 1 ] && printf '%s' "$out" | grep -qF -- "$1"; }
pcclean() { git reset -q --hard; rm -rf .claude sub .gstack graphify-out .ctx7-cache .superpowers .onboard-audit docs pkg dd .Claude CLAUDE.local.md .claudeignore .graphifyignore; }
mkdir -p .claude/memory; echo m > .claude/memory/a.md; git add .claude/memory/a.md
# shellcheck disable=SC2034  # read by the deferred chk evals
pc_out="$(pcrun)"; pc_rc=$?
chk "T37a .claude/memory/a.md refused, message names the opt-in" "[ $pc_rc -eq 1 ] && printf '%s' \"\$pc_out\" | grep -q 'claude.trackClaudeFiles' && printf '%s' \"\$pc_out\" | grep -q '.claude/memory/a.md'"
pcclean
mkdir -p sub/.claude; echo m > sub/.claude/x; git add sub/.claude/x
chk "T37b sub/.claude/x refused (any depth)" "pcrefuses 'sub/.claude/x'"
pcclean
for p in .gstack/x graphify-out/x .ctx7-cache/x .superpowers/x .onboard-audit/x docs/superpowers/specs/x; do
  mkdir -p "$(dirname "$p")"; echo m > "$p"; git add "$p"
  chk "T37c $p refused" "pcrefuses '$p'"
  pcclean
done
mkdir -p dd; for p in CLAUDE.local.md dd/CLAUDE.local.md .claudeignore .graphifyignore; do
  echo m > "$p"; git add "$p"
  chk "T37d $p refused" "pcrefuses '$p'"
  pcclean; mkdir -p dd
done
mkdir -p pkg; for p in CLAUDE.md pkg/CLAUDE.md; do
  echo m > "$p"; git add "$p"
  chk "T37e new $p refused" "pcrefuses '$p'"
  pcclean; mkdir -p pkg
done
echo c > CLAUDE.md; git add CLAUDE.md; git -c core.hooksPath=/dev/null commit -q -m "seed CLAUDE.md"
echo c2 >> CLAUDE.md; git add CLAUDE.md
chk "T37f modified tracked CLAUDE.md allowed" 'pcrun >/dev/null'
pcclean
mkdir -p .Claude; echo m > .Claude/x; git add .Claude/x
chk "T37g .Claude/x (other case) refused" "pcrefuses '.Claude/x'"
pcclean
mkdir -p .claude; echo m > ".claude/décision.md"; git add ".claude/décision.md"
chk "T37h non-ASCII .claude/décision.md refused, readable name printed" "pcrefuses '.claude/décision.md'"
pcclean
mkdir -p .claude; echo m > .claude/x; git add .claude/x
chk "T37i GIT_LITERAL_PATHSPECS=1: .claude/x still refused" "GIT_LITERAL_PATHSPECS=1 pcrefuses '.claude/x'"
pcclean
mkdir -p .claude; echo m > '.claude/a"b.md'; git add '.claude/a"b.md'
chk "T37j .claude/a\"b.md (quote in the name) refused" "pcrefuses 'b.md'"
pcclean
mkdir -p .claude; echo m > .claude/x; git add .claude/x; git -c core.hooksPath=/dev/null commit -q -m "seed .claude/x"
git rm -q .claude/x
chk "T37k deletion of a tracked .claude/x allowed" 'pcrun >/dev/null'
git reset -q --hard
mkdir -p src; echo s > src/y; git add src/y; git -c core.hooksPath=/dev/null commit -q -m "seed src/y"
git mv src/y .claude/y
chk "T37l1 rename src/y -> .claude/y refused" "pcrefuses '.claude/y'"
git reset -q --hard; rm -rf .claude/y
git mv .claude/x src/x
chk "T37l2 rename .claude/x -> src/x allowed" 'pcrun >/dev/null'
git reset -q --hard
newrepo pcroot; _gitflow_write_hook .githooks; git checkout -q -b main 2>/dev/null; git config gitflow.protect false
mkdir -p .claude; echo m > .claude/x; git add .claude/x
chk "T37m ROOT commit with .claude/x refused" "pcrefuses '.claude/x'"
cd "$WORK/pcl" || exit 1
mkdir -p .claude; echo m > .claude/x2; git add .claude/x2
git config claude.trackClaudeFiles true
chk "T37n local opt-in: .claude/x2 allowed" 'pcrun >/dev/null'
git config --unset claude.trackClaudeFiles
chk "T37o -c claude.trackClaudeFiles=true on the command line does not opt in" '! GITFLOW_NO_PUSH=1 git -c core.hooksPath=.githooks -c claude.trackClaudeFiles=true commit -q -m o >/dev/null 2>&1'
git config claude.trackClaudeFiles maybe
chk "T37p unparseable opt-in value refused" "pcrefuses '.claude/x2'"
git config --unset claude.trackClaudeFiles
pcclean
mkdir -p src; echo c > src/a.c; git add src/a.c
chk "T37q src/a.c allowed" 'pcrun >/dev/null'
chk "T37q2 GIT_LITERAL_PATHSPECS=1: src/a.c allowed (positive control)" 'GIT_LITERAL_PATHSPECS=1 pcrun >/dev/null'
pcclean
git checkout -q -b side; mkdir -p pkg; echo n > pkg/CLAUDE.md; git add pkg/CLAUDE.md
git -c core.hooksPath=/dev/null commit -q -m "side adds a CLAUDE.md"
git checkout -q feature/t; echo z > z.txt; git add z.txt; git -c core.hooksPath=/dev/null commit -q -m z
git merge -q --no-ff --no-commit side >/dev/null 2>&1
chk "T37r1 merge in progress (side added pkg/CLAUDE.md) has MERGE_HEAD" '[ -f "$(git rev-parse --git-dir)/MERGE_HEAD" ]'
chk "T37r merge commit that brings a CLAUDE.md allowed" 'pcrun >/dev/null'
git merge --abort 2>/dev/null; git reset -q --hard

echo "T38 — pre-push: a commit adding Claude's files never reaches a remote"
newrepo ppr; echo a>a; git add a; git commit -q -m a; _gitflow_write_hook .githooks
bare_pp="$WORK/ppr.git"; git init -q --bare "$bare_pp"; git remote add origin "$bare_pp"
git -c core.hooksPath=/dev/null push -q origin main 2>/dev/null || git -c core.hooksPath=/dev/null push -q origin HEAD 2>/dev/null
ppmain="$(git symbolic-ref --short HEAD)"
pphooks() { git -c core.hooksPath=.githooks push "$@" >"$WORK/pp.out" 2>&1; }
pphoff() { git -c core.hooksPath=/dev/null push -q "$@" >/dev/null 2>&1; }
ppcommit() { local f="$1"; mkdir -p "$(dirname "$f")"; echo "$RANDOM" > "$f"; git add "$f"; git -c core.hooksPath=/dev/null commit -q -m "add $f"; }
git checkout -q -b b "$ppmain"; ppcommit .claude/x
chk "T38a commit adding .claude/x refused, path listed" '! pphooks origin b && grep -q "\.claude/x" "$WORK/pp.out" && grep -q "claude.trackClaudeFiles" "$WORK/pp.out"'
git checkout -q -b hist "$ppmain"; ppcommit .claude/h; pphoff origin hist
ppcommit clean1.txt
chk "T38b clean commit on a branch whose origin history has .claude/h allowed" 'pphooks origin hist'
git checkout -q -b nb hist; ppcommit clean2.txt
chk "T38c new branch off origin history with tracked .claude/ plus clean commits allowed" 'pphooks origin nb'
chk "T38d deleting a remote branch allowed" 'pphooks origin --delete nb'
git checkout -q b; git config claude.trackClaudeFiles true
chk "T38e local opt-in: the .claude/x commit pushes" 'pphooks origin b'
git config --unset claude.trackClaudeFiles
git checkout -q -b fa "$ppmain"; ppcommit CLAUDE.md
chk "T38f1 added CLAUDE.md refused" '! pphooks origin fa && grep -q "CLAUDE.md" "$WORK/pp.out"'
git checkout -q -b cm "$ppmain"; ppcommit CLAUDE.md; pphoff origin cm
echo more >> CLAUDE.md; git add CLAUDE.md; git -c core.hooksPath=/dev/null commit -q -m "edit CLAUDE.md"
chk "T38f2 modified tracked CLAUDE.md allowed" 'pphooks origin cm'
git checkout -q -b mg1 "$ppmain"; ppcommit mg1.txt
git checkout -q -b side2 "$ppmain"; ppcommit .claude/y; pphoff origin side2
git checkout -q mg1; git -c core.hooksPath=/dev/null merge -q --no-ff -m "merge side2" side2
chk "T38g merge commit whose 2nd parent is on origin allowed" 'pphooks origin mg1'
bare_up="$WORK/ppup.git"; git init -q --bare "$bare_up"; git remote add upstream "$bare_up"
git checkout -q -b uh "$ppmain"; ppcommit .claude/u; pphoff upstream uh
chk "T38h commits held by ANOTHER remote's tracking ref allowed" 'pphooks origin uh'
git checkout -q --orphan orph; git rm -rfq --cached . ; ppcommit .claude/o
chk "T38i root commit with .claude/o refused under -c log.showRoot=false" '! git -c core.hooksPath=.githooks -c log.showRoot=false push origin orph >"$WORK/pp.out" 2>&1 && grep -q "\.claude/o" "$WORK/pp.out"'

git checkout -q -f -b gone "$ppmain"; ppcommit .claude/g; pphoff origin gone
git rm -q .claude/g; git -c core.hooksPath=/dev/null commit -q -m "untrack .claude/g"
chk "T38j commit DELETING a tracked .claude/g (go-live untrack remedy) allowed" 'pphooks origin gone'

echo "T39 — claude-files verb and fresh init keep Claude's files local"
newrepo cf1
chk "T39a claude-files: no opt-in → local" '[ "$(bash "$HERE/gitflow.sh" claude-files)" = local ]'
git config claude.trackClaudeFiles true
chk "T39b claude-files: local opt-in → tracked" '[ "$(bash "$HERE/gitflow.sh" claude-files)" = tracked ]'
vendorrepo cf2; git config claude.trackClaudeFiles true
chk "T39c claude-files: vendor fork + opt-in → local" '[ "$(bash "$HERE/gitflow.sh" claude-files)" = local ]'
newrepo cf3; mkdir -p .claude/memory src; echo m > .claude/memory/x; echo c > CLAUDE.md; echo s > .claude/settings.local.json; echo a > src/a; hookon
gitflow_init "chore: scaffold" >/dev/null 2>&1
chk "T39d local init: root commit has src/a only" 'git ls-tree -r main --name-only | grep -qx src/a && ! git ls-tree -r main --name-only | grep -qE "^(\.claude/|CLAUDE\.md)"'
chk "T39e local init: Claude files still on disk" '[ -f .claude/memory/x ] && [ -f CLAUDE.md ] && [ -f .claude/settings.local.json ]'
chk "T39f local init: socle has the transient re-ignore, no re-include block" 'grep -qxF ".claude/deploy/PENDING.json" .gitignore && ! grep -q "^!/\.claude/" .gitignore && ! grep -qxF "!/CLAUDE.md" .gitignore'
newrepo cf4; git config claude.trackClaudeFiles true; mkdir -p .claude/memory src; echo m > .claude/memory/x; echo c > CLAUDE.md; echo s > .claude/settings.local.json; echo a > src/a; hookon
gitflow_init "chore: scaffold" >/dev/null 2>&1
chk "T39g opt-in init: root commit has .claude/memory/x and CLAUDE.md, not settings.local.json" 'git ls-tree -r main --name-only | grep -qx ".claude/memory/x" && git ls-tree -r main --name-only | grep -qx CLAUDE.md && ! git ls-tree -r main --name-only | grep -qx ".claude/settings.local.json"'
chk "T39h opt-in init: socle re-includes .claude/memory/" 'grep -qxF "!.claude/memory/" .gitignore'
chk "T39i opt-in socle re-includes the root CLAUDE.md only" 'grep -qxF "!/CLAUDE.md" .gitignore'

echo "T41 — gitignore.global (directory form) ignores Claude's files, a repo .gitignore re-includes"
newrepo gig; git config core.excludesFile "$HERE/../gitignore.global"
GIG_PATHS=".claude/memory/a x/.claude/memory/a .gstack/a graphify-out/a .ctx7-cache/a .superpowers/a .onboard-audit/a docs/superpowers/specs/a sub/CLAUDE.local.md CLAUDE.md sub/CLAUDE.md .claudeignore .graphifyignore"
for p in $GIG_PATHS; do
  chk "T41a $p ignored" "git check-ignore -q '$p'"
done
for p in src/a.c; do
  chk "T41b $p not ignored" "! git check-ignore -q '$p'"
done
for p in $GIG_PATHS; do mkdir -p "$(dirname "$p")"; echo m > "$p"; done
chk "T41h git status --porcelain empty with only Claude's files untracked" '[ -z "$(git status --porcelain)" ]'
for p in $GIG_PATHS; do rm -f "$p"; done; rm -rf .claude x sub .gstack graphify-out .ctx7-cache .superpowers .onboard-audit docs
printf '!.claude/\n.claude/*\n!.claude/memory/\n' > .gitignore
chk "T41c repo .gitignore !.claude/memory/ re-includes the memory file" '! git check-ignore -q .claude/memory/a'
printf '!CLAUDE.md\n' > .gitignore
chk "T41d repo .gitignore !CLAUDE.md re-includes root and nested CLAUDE.md" '! git check-ignore -q CLAUDE.md && ! git check-ignore -q sub/CLAUDE.md'
rm .gitignore; echo c > CLAUDE.md; git add -f CLAUDE.md; git -c core.hooksPath=/dev/null commit -q -m cm; echo more >> CLAUDE.md
chk "T41e tracked CLAUDE.md modification shows in status despite the ignore" 'git status --porcelain | grep -q "^ M CLAUDE.md"'
# T41f — an opted-in repo: the socle block written by reconcile, then the global file
newrepo gigo; git config claude.trackClaudeFiles true; gitflow_reconcile_gitignore >/dev/null 2>&1
gigo() { git -c core.excludesFile="$HERE/../gitignore.global" check-ignore -q "$1"; }
for p in .claude/memory/a .claude/tasks/t docs/superpowers/specs/s .claudeignore CLAUDE.md; do
  chk "T41f opted-in socle: $p not ignored" "! gigo '$p'"
done
for p in .claude/settings.local.json .claude/x/b .claude/CLAUDE.md sub/.claude/settings.local.json sub/.claude/agent-memory/m sub/.claude/x; do
  chk "T41f opted-in socle: $p still ignored" "gigo '$p'"
done
chk "T41f opted-in socle: nested sub/CLAUDE.md stays ignored (root-anchored re-include)" "gigo sub/CLAUDE.md"
echo
echo "==== RESULT: $PASS passed, $FAIL failed ===="
[ "$FAIL" -eq 0 ]
