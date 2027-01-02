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
# is <label> <got> <want>: exact comparison, the values read by the caller
is()   { if [ "$2" = "$3" ]; then ok "$1"; else no "$1 [ '$2' != '$3' ]"; fi; }
# truth <command>...: y when it succeeds, else n; joined, several conditions
# compare as one string
truth() { if "$@" >/dev/null; then printf y; else printf n; fi; }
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
# Machine-wide hooks as `make link` leaves them: a folder the lib fills, named
# by a global configuration of this suite. On, as on a set-up machine: the lib
# never points git at a repository's folder. A case turns them off itself.
MH="$WORK/machine/hooks"
mkdir -p "$WORK/machine" || exit 1
_gitflow_write_hook "$MH" >/dev/null || exit 1
printf '[core]\n\thooksPath = %s\n' "$MH" > "$WORK/machine/gitconfig"
machine_on()  { export GIT_CONFIG_GLOBAL="$WORK/machine/gitconfig"; }
machine_off() { export GIT_CONFIG_GLOBAL=/dev/null; }
local_value() { git config --local --get core.hooksPath; }
machine_on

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
newrepo fresh; echo scaffold > README.md; hookon; machine_off
gitflow_init "chore: scaffold" >/dev/null 2>&1
chk "main exists"        'git rev-parse --verify -q refs/heads/main >/dev/null'
chk "develop exists"     'git rev-parse --verify -q refs/heads/develop >/dev/null'
chk "root commit on main" '[ -n "$(git rev-parse -q --verify main)" ]'
chk "gitignore created"  '[ -f .gitignore ]'
chk "socle: !.claude/deploy/" 'grep -qxF "!.claude/deploy/" .gitignore'
chk "socle: !.claude/rules/" 'grep -qxF "!.claude/rules/" .gitignore'
chk "socle: re-ignore PENDING" 'grep -qxF ".claude/deploy/PENDING.json" .gitignore'
is "copy written, no local value" \
    "$(truth [ -x .githooks/pre-commit ])$(truth local_value)" yn
chk "tree CLEAN after init"  '[ -z "$(git status --porcelain)" ]'
chk "hook TRACKED in commit" 'git ls-files --error-unmatch .githooks/pre-commit >/dev/null 2>&1'
chk "socle IN root commit"   'grep -qxF ".claude/deploy/PENDING.json" < <(git show HEAD:.gitignore)'
newrepo fresh-mw; echo scaffold > README.md; hookon; machine_on
gitflow_init "chore: scaffold" >/dev/null 2>&1
chk "T2 machine-wide hooks: copy written, no local value" \
    '[ -x .githooks/pre-commit ] && ! local_value >/dev/null'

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
newrepo live; git symbolic-ref HEAD refs/heads/master
echo a > a.txt; printf 'node_modules/\n' > .gitignore; git add -A
git -c core.hooksPath=/dev/null commit -q -m "pre-existing on master"
hookon; machine_on                      # the live pre-commit: the machine-wide one
# shellcheck disable=SC2034
live_rc=0; GITFLOW_NO_PUSH=1 gitflow_init >/dev/null 2>&1 || live_rc=$?
chk "T2c init succeeds under the live hook (rc 0)" "[ $live_rc -eq 0 ]"
chk "T2c socle reached main via a merge commit"    'grep -q "Merge chore/gitflow-adopt" < <(git log main --oneline -1)'
chk "T2c .gitignore socle on main"                 'grep -qxF ".claude/deploy/PENDING.json" < <(git show main:.gitignore)'
chk "T2c hooks tracked on main"                    'grep -q "^.githooks/pre-commit$" < <(git ls-tree -r main --name-only)'
chk "T2c adoption branch deleted"                  '! git rev-parse --verify -q refs/heads/chore/gitflow-adopt >/dev/null'
chk "T2c develop created from main"                '[ "$(git rev-parse develop)" = "$(git rev-parse main)" ]'
chk "T2c repo hook active afterwards" \
    '! local_value >/dev/null && [ "$(git config --type=path core.hooksPath)" = "$MH" ]'
newrepo live-bare; echo a > a.txt; git add -A; git commit -q -m a; hookon
machine_off; gitflow_init >/dev/null 2>&1
is "T2c without machine-wide hooks → no local value" "$(truth local_value)" n
machine_on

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
newrepo finchore; echo a>a; hookon; gitflow_init >/dev/null 2>&1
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
newrepo recon; echo a>a; git add a; git commit -q -m a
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
newrepo hookmix; echo a>a; hookon; gitflow_init >/dev/null 2>&1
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
hookon; gitflow_install_hook   # write + activate BEFORE any commit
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
chk "T15 hooksPath unset"          '[ -z "$(git config --local core.hooksPath 2>/dev/null)" ]'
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
newrepo purgefeat; echo a>a; hookon; gitflow_init >/dev/null 2>&1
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
newrepo purgeoff; echo a>a; hookon; gitflow_init >/dev/null 2>&1
gitflow_start feature po >/dev/null 2>&1
mkdir -p docs/superpowers/specs; echo spec > docs/superpowers/specs/s.md
git add -A; git commit -q -m "feat + spec"
GITFLOW_PURGE_TRANSIENT=0 gitflow_finish >/dev/null 2>&1
chk "T17c opt-out keeps transient on develop TIP" '[ -n "$(git ls-tree -r develop --name-only -- docs/superpowers)" ]'

# T17d — chore is OUT of purge scope (only feature/bugfix originate artifacts)
newrepo purgechore; echo a>a; hookon; gitflow_init >/dev/null 2>&1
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
newrepo rec; echo a>a; hookon; machine_on; gitflow_init >/dev/null 2>&1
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
machine_off
newrepo plain; echo a>a; git add a; git commit -q -m a
chk "T20f non-gitflow repo → silent, no .githooks created" '[ -z "$(gitflow_reconcile_hooks 2>/dev/null)" ] && [ ! -d .githooks ]'

echo "T20g — reconcile-hooks: a clone that asks for the check and lacks it"
newrepo asks; echo '{"version": 1, "allow": []}' >.commit-check.json
_gitflow_write_hook .githooks "$PWD"; git add -A; git commit -q -m a
git clone -q "$WORK/asks" "$WORK/asks-clone"; cd "$WORK/asks-clone" || exit 1
git config user.email t@t; git config user.name t
machine_on
unchecked="commit check: not active in this clone"
unchecked="$unchecked → bash ~/.claude/lib/gitflow.sh install-hook"
chk "T20g a clone under machine-wide hooks is checked at once → silent" \
    '[ -z "$(gitflow_reconcile_hooks 2>/dev/null)" ]'
chk "T20h no local value is set" '! local_value >/dev/null'
mkdir -p "$WORK/idle-hooks"; printf '#!/bin/sh\n' >"$WORK/idle-hooks/pre-commit"
git config core.hooksPath "$WORK/idle-hooks"
chk "T20i a hook git will not run counts as none" \
    '[ "$(gitflow_reconcile_hooks 2>/dev/null)" = "$unchecked" ]'
git config gitflow.protect false
chk "T20l a foreign clone (gitflow.protect false) → silent" \
    '[ -z "$(gitflow_reconcile_hooks 2>/dev/null)" ]'
git config --unset gitflow.protect; git config --unset core.hooksPath
# the named command, from a subdirectory, then a real commit under a HOME of
# its own: the lib linked there, an empty private list
rm -f .githooks/pre-commit; mkdir -p sub "$WORK/h/.claude"
ln -s "$HERE" "$WORK/h/.claude/lib"
echo '{"version": 1, "projects": []}' >"$WORK/h/.claude/project-policy.json"
chmod 600 "$WORK/h/.claude/project-policy.json"
(cd sub && bash "$HERE/gitflow.sh" install-hook) >/dev/null 2>&1
chk "T20j after the named command → silent" \
    '[ -z "$(gitflow_reconcile_hooks 2>/dev/null)" ]'
chk "T20m run from a subdirectory → the root's hooks, none beside" \
    '[ -x .githooks/pre-commit ] && [ ! -e sub/.githooks ]'
printf '%s@%s\n' jeanne.martin orange.fr >private.txt; git add private.txt
refused=$(HOME="$WORK/h" GITFLOW_NO_PUSH=1 git commit -qm private 2>&1); rc=$?
is "T20n then a private value is refused" \
    "$(truth [ "$rc" != 0 ])$(truth grep -qF "private.txt:1 (email)" \
        <<<"$refused")" yy
newrepo loose; echo '{}' >.commit-check.json; hookon
chk "T20k the file untracked → silent" \
    '[ -z "$(gitflow_reconcile_hooks 2>/dev/null)" ]'
mkdir -p "$WORK/nowhere"; cd "$WORK/nowhere" || exit 1
said=$(bash "$HERE/gitflow.sh" install-hook 2>&1); rc=$?
is "T20o install-hook outside a repository → refused" \
    "$(truth [ "$rc" != 0 ])$(truth grep -qF "wants a git repository" \
        <<<"$said")" yy
chk "T20p and nothing is written" '[ -z "$(ls -A)" ]'

echo "T21 — pre-commit whitelist + per-repo protect opt-out"
newrepo wl; echo a>a; hookon; gitflow_init >/dev/null 2>&1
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
chk "T23k CLI: hooks verb lists the five hooks" \
    '[ "$(bash "$HERE/gitflow.sh" hooks | tr "\n" " ")" = "pre-commit post-commit post-merge reference-transaction commit-msg " ]'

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
vendorrepo vpc; git branch develop; git branch main; hookon; gitflow_install_hook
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
chk "T31g a non-ASCII path under .claude/ is blocked (pathspec, no quoting)" '! "$HOOKSH" .githooks/pre-commit 2>/dev/null'
git reset -q; rm -rf .claude
mkdir -p .Claude; echo m > .Claude/x; git add .Claude/x
chk "T31h .Claude/ (other case) is blocked" '! "$HOOKSH" .githooks/pre-commit 2>/dev/null'
git reset -q; rm -rf .Claude
mkdir -p src; echo c > src/a.c; git add src/a.c
chk "T31i an ordinary file on a patch branch still commits" 'GITFLOW_NO_PUSH=1 git commit -q -m c >/dev/null 2>&1'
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
vendorrepo vrt; git branch develop; hookon; gitflow_install_hook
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
vendorrepo vtr; hookon; gitflow_install_hook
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
newrepo vtrstd; echo a>a; git add a; git commit -q -m a; git branch develop; hookon; gitflow_install_hook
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
hookon; gitflow_install_hook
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
echo "T37 — assemble: same tree as the real finishes, run afterwards in the same repo"
# asmrepo <name> → main + develop (checked out) holding f, CHANGELOG.md, U.txt.
asmrepo() { newrepo "$1"; git symbolic-ref HEAD refs/heads/main; \
            printf '%s\n' 1 2 3 4 5 6 7 8 9 > f; echo top > CHANGELOG.md; echo top > U.txt; \
            git add -A; git commit -q -m base; git checkout -q -b develop; }
# lot <branch> <shell> → branch off develop, one commit of what <shell> wrote.
lot() { git checkout -q -b "$1" develop; eval "$2"; git add -A; git commit -q -m "$1"; git checkout -q develop; }
# asm_same <branch>... → assemble, THEN finish them in order, compare the trees.
asm_same() { local id br; id="$(gitflow_assemble "$@" 2>/dev/null)" || return 1; [ -n "$id" ] || return 1
             for br in "$@"; do git checkout -q "$br" && gitflow_finish >/dev/null 2>&1 || return 1; done
             [ "$(git rev-parse "$id^{tree}")" = "$(git rev-parse 'develop^{tree}')" ]; }
plan='docs/superpowers/plans/x.md'
mkplan="mkdir -p docs/superpowers/plans && echo p > $plan"
ren='git mv f g'; edit='sed "s/^5$/five/" f > f.n && mv f.n f'
asmrepo as1; lot feature/a 'echo a > a'; lot bugfix/b 'echo b > b'; lot chore/c 'echo c > c'
chk "T37a disjoint feature, bugfix, chore" 'asm_same feature/a bugfix/b chore/c'
asmrepo as2; lot feature/ren "$ren"; lot feature/edit "$edit"
chk "T37b rename, then an edit of the old name" 'asm_same feature/ren feature/edit && grep -qx five g && [ ! -e f ]'
asmrepo as3; lot feature/ren "$ren"; lot feature/edit "$edit"
chk "T37c edit, then a rename" 'asm_same feature/edit feature/ren && grep -qx five g && [ ! -e f ]'
asmrepo as4; echo 'U.txt merge=union' > .gitattributes; git add -A; git commit -q -m attrs
lot feature/a 'echo from-a >> U.txt'; lot feature/b 'echo from-b >> U.txt'
chk "T37d merge=union declared in develop" 'asm_same feature/a feature/b && grep -qx from-a U.txt && grep -qx from-b U.txt'
asmrepo as5
lot feature/attr 'echo "CHANGELOG.md merge=union" > .gitattributes; echo from-a > CHANGELOG.md'
lot feature/next 'echo from-b > CHANGELOG.md'
chk "T37e a lot adds the .gitattributes line the next lot depends on" \
    'asm_same feature/attr feature/next && grep -qx from-a CHANGELOG.md && grep -qx from-b CHANGELOG.md'
asmrepo as6; lot feature/p "$mkplan; echo a > a"; lot bugfix/q 'echo b > b'
chk "T37f a branch tracking a plan is purged like finish does" 'asm_same feature/p bugfix/q && [ ! -e "$plan" ] && [ -f a ]'
asmrepo as7; lot feature/done 'echo a > a'; git merge -q --no-ff -m m feature/done; lot feature/b 'echo b > b'
chk "T37g a branch already merged" 'asm_same feature/done feature/b'
asmrepo as8; lot feature/done "$mkplan"; git merge -q --no-ff -m m feature/done; lot feature/b 'echo b > b'
chk "T37h a merged branch that still tracks a plan" 'asm_same feature/done feature/b && [ ! -e "$plan" ]'
asmrepo as9; git branch feature/empty; lot feature/b 'echo b > b'
# shellcheck disable=SC2034  # read by the deferred chk evals
empty_err="$(gitflow_assemble feature/empty feature/b 2>&1 >/dev/null)"
chk "T37i a branch with no commit: noted on stderr" 'printf "%s" "$empty_err" | grep -qx "gitflow: feature/empty brings no commit"'
chk "T37j … and the same tree as the finishes" 'asm_same feature/empty feature/b'
asmrepo as10; lot feature/p "$mkplan"
chk "T37k GITFLOW_PURGE_TRANSIENT=0 keeps the plan, as finish does" \
    'GITFLOW_PURGE_TRANSIENT=0 asm_same feature/p && [ -f "$plan" ]'

echo "T38 — assemble: conflict → rc 4, files named, nothing on stdout"
asmrepo asc; lot feature/a 'echo from-a > CHANGELOG.md; echo a > U.txt'
lot feature/b 'echo from-b > CHANGELOG.md; echo b > U.txt'
# shellcheck disable=SC2034  # *_out/*_rc are read by the deferred chk evals
cf_out="$(gitflow_assemble feature/a feature/b 2>"$WORK/asc.err")"; cf_rc=$?
chk "T38a rc 4, stdout empty" "[ $cf_rc -eq 4 ] && [ -z \"\$cf_out\" ]"
chk "T38b branch and files named" \
    'grep -qx "gitflow: conflict merging feature/b → develop: CHANGELOG.md U.txt" "$WORK/asc.err"'

echo "T39 — assemble writes objects only: refs, status, index and worktrees unchanged"
asmrepo asro; lot feature/a "$mkplan; echo from-a > CHANGELOG.md"; lot feature/b 'echo from-b > CHANGELOG.md'
lot feature/c 'echo c > c'
echo staged > s; git add s; echo dirty >> f; echo loose > u
# status first: it may refresh the index file
asm_state() { git status --porcelain; git for-each-ref; cksum .git/index; git worktree list; }
asm_tmp="$WORK/asro-tmp"; mkdir -p "$asm_tmp"
before="$(asm_state)"
# shellcheck disable=SC2034  # read by the deferred chk evals
ro_id="$(TMPDIR="$asm_tmp" gitflow_assemble feature/a feature/c 2>/dev/null)"; ro_rc=$?
chk "T39a success changes nothing" "[ $ro_rc -eq 0 ] && [ -n \"\$ro_id\" ] && [ \"\$(asm_state)\" = \"\$before\" ]"
ro_rc=0; TMPDIR="$asm_tmp" gitflow_assemble feature/a feature/b >/dev/null 2>&1 || ro_rc=$?
chk "T39b a conflict changes nothing" "[ $ro_rc -eq 4 ] && [ \"\$(asm_state)\" = \"\$before\" ]"
chk "T39c the temporary index is removed" '[ -z "$(ls -A "$asm_tmp")" ]'

echo "T40 — assemble: deterministic, under its own identity"
# shellcheck disable=SC2034  # read by the deferred chk evals
id1="$(gitflow_assemble feature/a feature/c 2>/dev/null)"
sleep 1
chk "T40a two runs print the same id" '[ -n "$id1" ] && [ "$(gitflow_assemble feature/a feature/c 2>/dev/null)" = "$id1" ]'
chk "T40b one line on stdout, a merge commit of the source" \
    '[ "$(printf "%s\n" "$id1" | wc -l)" -eq 1 ] && [ "$(git log -1 --format=%s "$id1")" = "Merge feature/c into develop" ] && [ "$(git rev-parse "$id1^2")" = "$(git rev-parse feature/c)" ]'
chk "T40c author and committer are the assemble identity" \
    '[ "$(git log -1 --format="%an <%ae> %cn <%ce>" "$id1")" = "gitflow assemble <gitflow-assemble@localhost> gitflow assemble <gitflow-assemble@localhost>" ]'
chk "T40d dates are the source's committer date" \
    '[ "$(git log -1 --format="%ad %cd" "$id1")" = "$(git log -1 --format="%cd %cd" feature/c)" ]'
chk "T40e CLI verb prints the same id" '[ "$(bash "$HERE/gitflow.sh" assemble feature/a feature/c 2>/dev/null)" = "$id1" ]'

echo "T41 — assemble refusals: rc 2 (rc 1 without the git features), nothing on stdout"
git branch release/1.0 develop
# asm_refuses <rc> <branch>...
asm_refuses() { local want="$1" out rc=0; shift; out="$(gitflow_assemble "$@" 2>/dev/null)" || rc=$?
                [ "$rc" -eq "$want" ] && [ -z "$out" ]; }
chk "T41a release branch" 'asm_refuses 2 release/1.0'
chk "T41b unknown branch, after a good one" 'asm_refuses 2 feature/a feature/nope'
chk "T41c no argument" 'asm_refuses 2'
chk "T41d develop itself" 'asm_refuses 2 develop'
chk "T41e a revision is not a branch name" 'asm_refuses 2 "feature/a~0"'
# a git whose merge-tree fails stands for an old one
no_mergetree() { case "$*" in *merge-tree*) return 129 ;; *) command git "$@" ;; esac; }
chk "T41f git without the features → rc 1, named" \
    '(git() { no_mergetree "$@"; }; asm_refuses 1 feature/a && grep -q -- "--attr-source" < <(gitflow_assemble feature/a 2>&1))'
vendorrepo asv; git branch chore/x
chk "T41g vendor fork" 'asm_refuses 2 chore/x && grep -qi vendor < <(gitflow_assemble chore/x 2>&1)'

echo "T42 — assemble: a known origin/develop ahead is noted, never fetched"
asmrepo aso; lot feature/a 'echo a > a'
# shellcheck disable=SC2034  # read by the deferred chk evals
plain_id="$(gitflow_assemble feature/a 2>"$WORK/aso.err")"
chk "T42a level → no note" '[ ! -s "$WORK/aso.err" ]'
git update-ref refs/remotes/origin/develop "$(git commit-tree 'develop^{tree}' -p develop -m elsewhere)"
# shellcheck disable=SC2034  # read by the deferred chk evals
ahead_id="$(gitflow_assemble feature/a 2>"$WORK/aso.err")"
chk "T42b ahead → note on stderr" 'grep -q "origin/develop is 1 commit(s) ahead" "$WORK/aso.err"'
chk "T42c … and the same id" '[ -n "$plain_id" ] && [ "$ahead_id" = "$plain_id" ]'

echo "T43 — start in a linked worktree: from the local base, no checkout of it, no pull"
# strepo <name> → main + develop (2 commits) checked out, pushed to a bare
# origin; sets $st, $bare and $stwt, a detached worktree on an unrelated commit.
strepo() { newrepo "$1"; st="$WORK/$1"; bare="$st.git"; stwt="$st-wt"; git symbolic-ref HEAD refs/heads/main
           echo a > a; git add a; git commit -q -m a; git checkout -q -b develop; echo b > b; git add b; git commit -q -m b
           git init -q --bare "$bare"; git remote add origin "$bare"; git push -q origin main develop 2>/dev/null
           git worktree add -q --detach "$stwt" "$(git commit-tree 'HEAD^{tree}' -m unrelated)"; }
# st_start <arg>... → gitflow_start, stderr in $st_err, rc in $st_rc.
st_start() { st_rc=0; gitflow_start "$@" >/dev/null 2>"$WORK/st.err" || st_rc=$?
             # shellcheck disable=SC2034  # read by the deferred chk evals
             st_err="$(cat "$WORK/st.err")"; }
no_branch() { ! git rev-parse --verify -q "refs/heads/$1" >/dev/null; }
strepo st1; tip="$(git rev-parse develop)"; cd "$stwt" || exit 1
st_start feature x
chk "T43a branch at the local develop tip, checked out here" \
    "[ $st_rc -eq 0 ] && [ \"\$(git symbolic-ref --short HEAD)\" = feature/x ] && [ \"\$(git rev-parse HEAD)\" = $tip ]"
chk "T43b develop not moved, still checked out in the main worktree" \
    '[ "$(git rev-parse develop)" = "$tip" ] && [ "$(git -C "$st" symbolic-ref --short HEAD)" = develop ]'
chk "T43c push reached the bare origin, upstream is the branch itself" \
    '[ "$(git -C "$bare" rev-parse feature/x)" = "$tip" ] && [ "$(git rev-parse --abbrev-ref "@{u}")" = origin/feature/x ]'
echo dirt > loose
st_start feature dirty
chk "T43d untracked file → rc 2, no branch" "[ $st_rc -eq 2 ] && no_branch feature/dirty"
git config status.showUntrackedFiles no; st_start feature dirty2; git config --unset status.showUntrackedFiles
chk "T43e … even with status.showUntrackedFiles=no" "[ $st_rc -eq 2 ] && no_branch feature/dirty2"
rm -f loose; echo more >> a
st_start feature dirty3
chk "T43f modified file → rc 2, no branch" "[ $st_rc -eq 2 ] && no_branch feature/dirty3"
git checkout -q -- a
git update-ref refs/remotes/origin/develop "$(git commit-tree 'develop^{tree}' -p develop -m elsewhere)"
st_start feature late
chk "T43g origin/develop known ahead → note with the count, branch at the local tip" \
    "[ $st_rc -eq 0 ] && grep -q 'origin/develop is 1 commit(s) ahead' \"\$WORK/st.err\" && [ \"\$(git rev-parse HEAD)\" = $tip ]"

strepo st2; tip="$(git rev-parse develop)"; git checkout -q -b feature/lot; cd "$stwt" || exit 1
st_start bugfix y
chk "T43h develop free: neither checked out in the linked worktree nor moved" \
    "[ $st_rc -eq 0 ] && [ \"\$(git rev-parse develop)\" = $tip ] && ! git worktree list | grep -q '\\[develop\\]'"

echo "T44 — start --at: exactly there, only on the local base"
strepo st3; tip="$(git rev-parse develop)"; old="$(git rev-parse develop~1)"
side="$(git commit-tree 'develop^{tree}' -p develop -m side)"; git branch side "$side"; cd "$stwt" || exit 1
st_start feature attip --at "$tip"
chk "T44a --at the tip" "[ $st_rc -eq 0 ] && [ \"\$(git rev-parse feature/attip)\" = $tip ]"
st_start feature atold --at "$old"
chk "T44b --at an older ancestor" "[ $st_rc -eq 0 ] && [ \"\$(git rev-parse feature/atold)\" = $old ]"
st_start feature atside --at "$side"
chk "T44c commit of another branch → rc 2, named, nothing created" \
    "[ $st_rc -eq 2 ] && no_branch feature/atside && grep -qx 'gitflow_start: $side is not on develop, nothing created' \"\$WORK/st.err\""
st_start feature atnone --at deadbeef
chk "T44d unknown commit → rc 2" "[ $st_rc -eq 2 ] && no_branch feature/atnone"
st_start feature atbare --at
chk "T44e --at without a value → rc 2" "[ $st_rc -eq 2 ] && no_branch feature/atbare"
st_start feature atodd "$tip"
chk "T44f any other third argument → rc 2" "[ $st_rc -eq 2 ] && no_branch feature/atodd"
cd "$st" || exit 1; git checkout -q -b feature/here
st_start feature m-side --at "$side"
chk "T44g main checkout, refusal does not move the checkout" \
    "[ $st_rc -eq 2 ] && no_branch feature/m-side && [ \"\$(git symbolic-ref --short HEAD)\" = feature/here ]"
st_start feature m-old --at "$old"
chk "T44h main checkout --at an ancestor" \
    "[ $st_rc -eq 0 ] && [ \"\$(git symbolic-ref --short HEAD)\" = feature/m-old ] && [ \"\$(git rev-parse HEAD)\" = $old ]"
# elsewhere <repo-bare> → one more commit on origin's develop, printed
elsewhere() { git clone -q "$1" "$1-clone" 2>/dev/null && ( cd "$1-clone" && git config core.hooksPath /dev/null \
              && git config user.email o@o && git config user.name o && git checkout -q develop && echo z > z && git add z \
              && git commit -q -m elsewhere && git push -q origin develop 2>/dev/null && git rev-parse HEAD ); }
strepo st4; git branch -q -u origin/develop develop; far="$(elsewhere "$bare")"; git fetch -q origin
git checkout -q -b feature/here
st_start feature m-far --at "$far"
chk "T44i main checkout --at a commit the pull brings in" \
    "[ $st_rc -eq 0 ] && [ \"\$(git rev-parse feature/m-far)\" = $far ]"

strepo st6; git branch -q -u origin/develop develop; far="$(elsewhere "$bare")"; git fetch -q origin
echo d > d; git add d; git commit -q -m diverged; git checkout -q -b feature/here
st_start feature m-div --at "$far"
chk "T44j --at only on origin, local base diverged → rc 2, back where it was" \
    "[ $st_rc -eq 2 ] && no_branch feature/m-div && [ \"\$(git symbolic-ref --short HEAD)\" = feature/here ]"

echo "T45 — classic start from a subdirectory of the main checkout is unchanged"
strepo st5; git branch -q -u origin/develop develop; far="$(elsewhere "$bare")"
mkdir sub; cd sub || exit 1; echo more >> ../a
st_start feature from-sub
chk "T45a base pulled, dirty tree carried over" \
    "[ $st_rc -eq 0 ] && [ \"\$(git rev-parse develop)\" = $far ] && [ \"\$(git rev-parse feature/from-sub)\" = $far ] && grep -qx more ../a"

echo "T46 — worktree-remove: clean and pushed goes, the branch stays"
# wtrepo <name> → main + develop pushed to a bare origin, a usual ignore list,
# build/ and dist/ holding one tracked file each. Sets $wr and $wrbare.
wtrepo() { newrepo "$1"; wr="$WORK/$1"; wrbare="$wr.git"; wrn=0; git symbolic-ref HEAD refs/heads/main
           printf '%s\n' node_modules/ .env data.db build/ dist/ '*.pyc' '*.tsbuildinfo' > .gitignore
           mkdir build dist; echo k > build/keep; echo k > dist/keep; echo a > a
           git add .gitignore a; git add -f build/keep dist/keep; git commit -q -m a; git checkout -q -b develop
           git init -q --bare "$wrbare"; git remote add origin "$wrbare"; git push -q origin main develop 2>/dev/null; }
# wt_new → a pushed worktree of $wr, path (with a space) in $WT, branch $WB.
wt_new() { cd "$wr" || exit 1; wrn=$((wrn+1)); WB="feature/w$wrn"; WT="$wr-wt $wrn"
           git worktree add -q -b "$WB" "$WT" develop; git push -q origin "$WB" 2>/dev/null; }
# wt_rm <path> → gitflow_worktree_remove, output in $wr_err, rc in $wr_rc.
wt_rm() { wr_rc=0; gitflow_worktree_remove "$1" >"$WORK/wr.out" 2>&1 || wr_rc=$?
          wr_err="$(cat "$WORK/wr.out")"; }
# wt_kept <text>... → rc 5, the folder still there, every text in the output.
wt_kept() { local t; wt_rm "$WT"; [ "$wr_rc" -eq 5 ] && [ -d "$WT" ] || return 1
            for t in "$@"; do grep -qF -- "$t" "$WORK/wr.out" || return 1; done; }
wt_gone() { wt_rm "$WT"; [ "$wr_rc" -eq 0 ] && [ ! -e "$WT" ]; }
wt_locked() { [ -f "$(git -C "$WT" rev-parse --absolute-git-dir)/locked" ]; }
wt_mark() { git -C "$WT" rev-parse --path-format=absolute --git-path "$1"; }
wtrepo wr1; wt_new
chk "T46a clean and pushed → removed, unlisted, branch kept" \
    'wt_gone && ! git worktree list | grep -qF "$WT" && git rev-parse --verify -q "refs/heads/$WB" >/dev/null'
wt_new; mkdir -p "$WT/node_modules/pkg"; echo m > "$WT/node_modules/pkg/index.js"; echo c > "$WT/a.pyc"; echo t > "$WT/x.tsbuildinfo"
chk "T46b rebuildable ignored entries only → removed" 'wt_gone'

echo "T47 — worktree-remove: locks"
wt_new; git worktree lock --reason "keep me" "$WT"
chk "T47a lock state other" '[ "$(_gitflow_wt_lock "$WT")" = other ]'
chk "T47b foreign lock → kept, named, still locked" 'wt_kept "keep me" && wt_locked'
wt_new
chk "T47c lock state none" '[ "$(_gitflow_wt_lock "$WT")" = none ]'
# the harness text; start is field 22 of /proc/<pid>/stat (1 where there is none)
start_ticks() { local s; s="$(cat "/proc/$1/stat" 2>/dev/null)" || { echo 1; return; }
                # shellcheck disable=SC2086  # the fields of /proc/<pid>/stat, split on purpose
                set -- ${s##*) }; echo "${20}"; }
agent_lock() { git worktree lock --reason "claude agent agent-a2013b82eeb82f7ff (pid $1 start $2)" "$WT"; }
ticks="$(start_ticks $$)"
wt_new; agent_lock $$ "$ticks"
chk "T47d running pid, same start → live, kept" '[ "$(_gitflow_wt_lock "$WT")" = live ] && wt_kept "lock" && wt_locked'
if [ -r "/proc/$$/stat" ]; then
  wt_new; agent_lock $$ 1
  chk "T47e running pid, another start → stale, removed" '[ "$(_gitflow_wt_lock "$WT")" = stale ] && wt_gone'
fi
sh -c 'exit 0' & dead=$!; wait "$dead"
wt_new; agent_lock "$dead" 5
chk "T47f process gone → stale, removed" '[ "$(_gitflow_wt_lock "$WT")" = stale ] && wt_gone'
wt_new; agent_lock "$dead" 5; echo u > "$WT/u"
chk "T47g stale lock, work left → kept, STILL locked" 'wt_kept "untracked" && wt_locked'
wt_new; git worktree lock --reason "orchestrate lot-1" "$WT"
chk "T47h ours → removed when nothing else stands" '[ "$(_gitflow_wt_lock "$WT")" = ours ] && wt_gone'
wt_new; git worktree lock --reason "orchestrate lot-2" "$WT"; echo u > "$WT/u"
chk "T47i ours, work left → kept, STILL locked" 'wt_kept "untracked" && wt_locked'
wt_new; git worktree lock "$WT"
chk "T47j a lock without a reason → other, kept" '[ "$(_gitflow_wt_lock "$WT")" = other ] && wt_kept "lock"'

echo "T48 — worktree-remove: operation in progress"
wt_new; cd "$wr" || exit 1; git checkout -q -b feature/other develop; echo o > o; git add o; git commit -q -m o; git checkout -q develop
git -C "$WT" merge -q --no-ff --no-commit feature/other >/dev/null 2>&1
chk "T48a merge in progress" 'wt_kept "merge in progress"'
for m in rebase-merge:rebase rebase-apply:rebase CHERRY_PICK_HEAD:cherry-pick REVERT_HEAD:revert BISECT_LOG:bisect sequencer:cherry-pick; do
  wt_new
  case "${m%%:*}" in *_*) git -C "$WT" rev-parse HEAD > "$(wt_mark "${m%%:*}")" ;; *) mkdir "$(wt_mark "${m%%:*}")" ;; esac
  chk "T48b ${m%%:*} → ${m##*:} in progress" 'wt_kept "${m##*:}" "in progress"'
done
wt_new
chk "T48c predicate silent when nothing runs" '[ -z "$(_gitflow_wt_operation "$WT")" ]'

echo "T49 — worktree-remove: unsaved files"
wt_new; echo more >> "$WT/a"
chk "T49a modified file" 'wt_kept "modified or untracked" " a"'
wt_new; echo u > "$WT/new file"
chk "T49b untracked file" 'wt_kept "new file"'
wt_new; echo u > "$WT/hidden-u"; git config status.showUntrackedFiles no
chk "T49c untracked file with status.showUntrackedFiles=no" 'wt_kept "hidden-u"'
git config --unset status.showUntrackedFiles
wt_new; git -C "$WT" update-index --assume-unchanged a; echo edit >> "$WT/a"
chk "T49d assume-unchanged edit" 'wt_kept "assume-unchanged" && grep -qx edit "$WT/a"'
wt_new; git -C "$WT" update-index --skip-worktree a; echo edit >> "$WT/a"
chk "T49e skip-worktree edit" 'wt_kept "skip-worktree"'
wt_new; echo SECRET=hunter2 > "$WT/.env"; echo d > "$WT/data.db"
chk "T49f ignored .env and data.db: kept, named one per line" \
    'wt_kept "ignored, not rebuildable: .env" "ignored, not rebuildable: data.db" && [ "$(grep -c KEPT "$WORK/wr.out")" -eq 2 ]'
chk "T49g names only, never content" '! grep -q hunter2 "$WORK/wr.out"'
wt_new; echo s > "$WT/build/.env"; echo d > "$WT/dist/data.db"
chk "T49h files beside a tracked one under build/ and dist/: kept" 'wt_kept "build/.env" "dist/data.db"'
wt_new; echo s > "$WT/.env"; echo u > "$WT/u"
chk "T49i two reasons → two lines" 'wt_kept "u" ".env" && [ "$(grep -c "^gitflow: KEPT " "$WORK/wr.out")" -eq 2 ]'
wt_new; mkdir -p "$WT/build/node_modules/pkg"; echo m > "$WT/build/node_modules/pkg/index.js"
chk "T49j a nested collapsed node_modules/ → removed" 'wt_gone'

echo "T50 — worktree-remove: detached HEAD"
wt_new; git -C "$WT" checkout -q --detach; echo h > "$WT/h"; git -C "$WT" add h; git -C "$WT" commit -q -m human
chk "T50a commit no branch holds → kept" 'wt_kept "detached"'
wt_new; cd "$wr" || exit 1; git checkout -q -b feature/asm develop; echo s > s; git add s; git commit -q -m s; git checkout -q develop
asm="$(gitflow_assemble feature/asm 2>/dev/null)"; git -C "$WT" checkout -q --detach "$asm"
chk "T50b detached on an assembled commit → removed" '[ -n "$asm" ] && wt_gone'
wtrepo wr2; wt_new; cd "$WT" || exit 1; echo l > l; git add l; git commit -q -m lot; git push -q origin "$WB" 2>/dev/null
echo s > .env; git switch -q --detach; cd "$wr" || exit 1
git checkout -q "$WB"; fin_rc=0; gitflow_finish >/dev/null 2>&1 || fin_rc=$?
chk "T50c freed lot merged by finish, ignored .env left → kept and named" \
    "[ $fin_rc -eq 0 ] && wt_kept '.env' && [ \"\$(grep -c KEPT \"\$WORK/wr.out\")\" -eq 1 ]"

echo "T51 — worktree-remove: commits origin does not have"
wt_new; echo n > "$WT/n"; git -C "$WT" add n; git -C "$WT" commit -q -m unpushed
chk "T51a unpushed commit, push on → kept" 'wt_kept "not on origin"'
git config gitflow.autopush false
chk "T51b manual push mode → removed" 'wt_gone'
git config --unset gitflow.autopush
wt_new; echo n > "$WT/n"; git -C "$WT" add n; git -C "$WT" commit -q -m unpushed; git remote remove origin
chk "T51c no origin → removed, branch keeps the commit" 'wt_gone && [ "$(git log -1 --format=%s "$WB")" = unpushed ]'

echo "T66 — worktree-remove: commits only the folder remembers"
# wt_detour <msg>... → commits on a detached HEAD, then back on the branch.
wt_detour() { local m; git -C "$WT" switch -q --detach
              for m in "$@"; do
                git -C "$WT" commit -q --allow-empty -m "$m"
              done
              left="$(git -C "$WT" rev-parse HEAD)"
              git -C "$WT" switch -q "$WB"; }
# kept_memory <n> → kept, <n> commits named as remembered by the folder only.
kept_memory() { wt_kept "$1 commit(s) only this worktree remembers (git -C " \
                  "${WT##*/} reflog)"; }
wtrepo wrmem; wt_new; wt_detour left
chk "T66a commit left by a switch → kept, counted, folder there" 'kept_memory 1'
git branch keep "$left"
chk "T66b the same commit put on a branch → removed" 'wt_gone'
wt_new; echo x > "$WT/x"; git -C "$WT" add x; git -C "$WT" commit -q -m x
git -C "$WT" commit -q --amend -m amended
git -C "$WT" commit -q --allow-empty -m y; git -C "$WT" reset -q --hard HEAD~1
git -C "$WT" push -q origin "$WB" 2>/dev/null
chk "T66c amended and reset on the branch → removed, no alarm" 'wt_gone'
wt_new; cd "$wr" || exit 1; git checkout -q -b feature/asm2 develop
echo s2 > s2; git add s2; git commit -q -m s2; git checkout -q develop
asm="$(gitflow_assemble feature/asm2 2>/dev/null)"
git -C "$WT" switch -q --detach "$asm"; git -C "$WT" switch -q "$WB"
chk "T66d an assembled commit left by a switch → removed" \
    '[ -n "$asm" ] && wt_gone'
wt_new
git -C "$WT" update-ref refs/worktree/x \
  "$(git -C "$WT" commit-tree -p HEAD -m private 'HEAD^{tree}')"
chk "T66e commit held only by refs/worktree/ → kept" 'kept_memory 1'
wt_new; wt_detour one; wt_detour two
chk "T66f two detours → 2" 'kept_memory 2'
wt_new; wt_detour old1 old2; git -C "$WT" switch -q --detach
git -C "$WT" commit -q --allow-empty -m own
chk "T66g detached on its own commit, older detour → both, told apart" \
    'wt_kept "detached HEAD, 1 commit(s) no branch holds" && kept_memory 2'
# a repository that keeps no log: nothing to remember, nothing invented
git config core.logAllRefUpdates false
wt_new; chk "T66h1 no log kept, nothing left → removed" 'wt_gone'
wt_new; git -C "$WT" switch -q --detach
git -C "$WT" commit -q --allow-empty -m nolog
chk "T66h2 no log kept, detached commit → the detached sentence alone" \
    '! [ -e "$(wt_mark logs/HEAD)" ] \
       && wt_kept "detached HEAD, 1 commit(s) no branch holds" \
       && [ "$(grep -c KEPT "$WORK/wr.out")" -eq 1 ]'
git config --unset core.logAllRefUpdates
# its own message: in the same second, `left` is the commit `keep` holds
wt_new; wt_detour manual; git config gitflow.autopush false
chk "T66i manual push mode, a commit left → kept" 'kept_memory 1'
git config --unset gitflow.autopush; git remote remove origin
chk "T66j no origin, a commit left → kept" 'kept_memory 1'
# git takes an empty committer email: such a commit counts like another
wtrepo wrmem2; wt_new; git -C "$WT" switch -q --detach
GIT_COMMITTER_EMAIL='' git -C "$WT" commit -q --allow-empty -m nomail
chk "T66k1 detached on a commit without committer email → kept" \
    'wt_kept "detached HEAD, 1 commit(s) no branch holds"'
git -C "$WT" switch -q "$WB"
chk "T66k2 the same commit left by a switch → kept" 'kept_memory 1'
if [ "$(id -u)" -ne 0 ]; then
  wt_new; wt_detour left; headlog="$(wt_mark logs/HEAD)"; chmod 000 "$headlog"
  chk "T66l HEAD log that cannot be read → kept, said" \
      'wt_kept "the log of its HEAD cannot be read"'
  chmod 644 "$headlog"
fi
# wt_rebase <msg> → develop moves, the branch of $WT is rebased on it.
wt_rebase() { git commit -q --allow-empty -m "$1"
              git -C "$WT" rebase -q develop >/dev/null 2>&1; }
wt_new; for f in r1 r2; do
  echo "$f" > "$WT/$f"; git -C "$WT" add "$f"; git -C "$WT" commit -q -m "$f"
done
wt_rebase moved1; wt_rebase moved2; git config gitflow.autopush false
chk "T66m branch rebased twice, branch alive → removed" 'wt_gone'
git config --unset gitflow.autopush
wt_new; git -C "$WT" switch -q --orphan lone
chk "T66n branch without a commit → kept, said, no fatal line" \
    'wt_kept "HEAD has no commit yet, what its log remembers cannot be" \
       && ! grep -q fatal "$WORK/wr.out"'
wt_new
git -C "$WT" update-ref refs/bisect/x \
  "$(git -C "$WT" commit-tree -p HEAD -m bisected 'HEAD^{tree}')"
chk "T66o commit held only by refs/bisect/ → kept" 'kept_memory 1'
if [ "$(id -u)" -ne 0 ]; then
  wt_new; stuck="$(git -C "$WT" rev-parse --absolute-git-dir)/stuck"
  mkdir "$stuck"; : > "$stuck/f"; chmod 500 "$stuck"; wt_rm "$WT"
  chk "T66p git fails on its records, folder gone → rc 1, not 'kept'" \
      '[ "$wr_rc" -eq 1 ] && [ ! -e "$WT" ] \
         && grep -qF "then failed on its own records" "$WORK/wr.out" \
         && ! grep -q kept "$WORK/wr.out"'
  chmod 755 "$stuck"
fi
# A list above the pipe size sends a here-string to a temporary file. One
# git process writes the branch log that makes it that long.
wtrepo wrmem3; wt_new; wt_detour left; git branch long
a="$(git rev-parse HEAD)"
b="$(git commit-tree -p HEAD -m b 'HEAD^{tree}')"
for ((i = 0; i < 850; i++)); do
  printf 'start\nupdate refs/heads/long %s\ncommit\n' "$b" "$a"
done | git update-ref -m x --stdin >/dev/null
# no file can grow past 1 KiB: the output goes through a pipe, to a cat
# the limit does not hold
(trap '' XFSZ; ulimit -f 1; rc=0
 bash "$HERE/gitflow.sh" worktree-remove "$WT" || rc=$?
 echo "rc=$rc") 2>&1 | cat >"$WORK/wr.out"
chk "T66q long branch logs, no temporary file to be had → kept, counted" \
    '[ "$(git log -g --format=%H long -- | wc -l)" -ge 1700 ] && [ -d "$WT" ] \
       && grep -qx rc=5 "$WORK/wr.out" \
       && grep -qF "1 commit(s) only this worktree remembers" "$WORK/wr.out"'

echo "T52 — worktree-remove: bad arguments → rc 2, nothing removed"
wtrepo wr3; wt_new; mkdir "$WT/dir" "$WORK/plain"
rc2() { wt_rm "$1"; [ "$wr_rc" -eq 2 ] && [ -n "$wr_err" ] && [ -d "$WT" ]; }
chk "T52a no path" 'rc2 ""'
chk "T52b the main worktree" 'rc2 "$wr" && grep -q "main worktree" "$WORK/wr.out" && [ -d "$wr/.git" ]'
chk "T52c a plain directory" 'rc2 "$WORK/plain"'
chk "T52d a subdirectory of a worktree" 'rc2 "$WT/build"'
chk "T52e a worktree of another repository" 'rc2 "$WORK/wr1-wt 3"'
cd "$WT/build" || exit 1
chk "T52f the current directory inside it" 'rc2 "$WT"'
cd "$wr" || exit 1; cp -R "$WT" "$WORK/copy"
chk "T52g a copy of the folder is not the worktree" 'rc2 "$WORK/copy" && [ -d "$WORK/copy" ]'
chk "T52h a bare call under set -u" 'bash "$HERE/gitflow.sh" worktree-remove >/dev/null 2>&1; [ $? -eq 2 ]'
gone="$WT"; mv "$WT" "$WT.moved"; wt_rm "$gone"
chk "T52i folder already gone → rc 2, said, record not pruned" \
    "[ $wr_rc -eq 2 ] && grep -q 'does not exist' \"\$WORK/wr.out\" && git worktree list | grep -qF \"\$gone\""
mv "$gone.moved" "$gone"

echo "T53 — worktree-remove: other forms of the path, git's refusal, CLI"
wtrepo wr4; wt_new
chk "T53a relative path" 'wt_rm "../wr4-wt 1"; [ $wr_rc -eq 0 ] && [ ! -e "$WT" ]'
wt_new; ln -s "$WT" "$WORK/wr4-link"
chk "T53b through a symlink" 'wt_rm "$WORK/wr4-link"; [ $wr_rc -eq 0 ] && [ ! -e "$WT" ]'
wt_new; other_wt="$WT"; wt_new; cd "$other_wt" || exit 1
chk "T53c run from another linked worktree" 'wt_gone'
cd "$wr" || exit 1; wt_new; git worktree lock --reason "orchestrate lot-3" "$WT"
# stands for any refusal of git itself (a submodule, say)
no_remove() { case "$*" in *"worktree remove"*) return 128 ;; *) command git "$@" ;; esac; }
chk "T53d git refuses → rc 1, folder and lock still there" \
    '(git() { no_remove "$@"; }; wt_rm "$WT"; [ "$wr_rc" -eq 1 ]) && [ -d "$WT" ] && [ "$(_gitflow_wt_lock "$WT")" = ours ]'
wt_new
chk "T53e CLI verb" 'bash "$HERE/gitflow.sh" worktree-remove "$WT" >/dev/null 2>&1 && [ ! -e "$WT" ]'
chk "T53f usage line lists the three forms" \
    'u="$(bash "$HERE/gitflow.sh" nope 2>&1)"; [[ "$u" == *"start <type> <name> [--at <commit>]"* && "$u" == *"worktree-remove <path>"* && "$u" == *"assemble <br>..."* ]]'

echo "T54 — a git without --path-format: the main checkout is not linked"
strepo st7; mkdir "$WORK/oldgit"
# echoes the option it does not know, then relative paths, rc 0 (git < 2.31)
printf '%s\n' '#!/bin/sh' \
  'case "$*" in *--path-format=absolute*)' \
  "  printf '%s\\n' --path-format=absolute .git .git; exit 0 ;; esac" \
  "exec \"$(command -v git)\" \"\$@\"" > "$WORK/oldgit/git"
chmod +x "$WORK/oldgit/git"
chk "T54a main checkout under an old git → not linked" \
    '! (PATH="$WORK/oldgit:$PATH"; _gitflow_in_linked_worktree)'

echo "T55 — start --at: an option is no commit"
strepo st8; st_start feature atopt --at --all
chk "T55a --at --all → rc 2, nothing created" \
    "[ $st_rc -eq 2 ] && no_branch feature/atopt && grep -q 'nothing created' \"\$WORK/st.err\""

echo "T56 — worktree-remove: the rebuildable folders that go are named"
wtrepo wr5; wt_new
chk "T56a no ignored folder → nothing said" \
    'wt_gone && ! grep -q "removed with it" "$WORK/wr.out"'
wt_new; mkdir -p "$WT/node_modules/pkg"; echo hunter3 > "$WT/node_modules/pkg/secretname"
echo c > "$WT/a.pyc"
chk "T56b one folder: named, not its content, not a lone file" \
    'wt_gone && grep -qx "gitflow: removed with it (rebuildable): node_modules/" "$WORK/wr.out" && ! grep -qE "hunter3|secretname|a\.pyc" "$WORK/wr.out"'
wt_new
for f in node_modules/pkg/index.js build/.cache/x build/.next/x build/coverage/lcov.info \
         build/target/x.o build/venv/pyvenv.cfg dist/.turbo/x; do
  mkdir -p "$(dirname "$WT/$f")"; echo x > "$WT/$f"; done
chk "T56c every one is named, none only counted" \
    'wt_gone && grep -qx "gitflow: removed with it (rebuildable): build/.cache/, build/.next/, build/coverage/, build/target/, build/venv/, dist/.turbo/, node_modules/" "$WORK/wr.out"'
wt_new; mkdir -p "$WT/node_modules/pkg"; echo m > "$WT/node_modules/pkg/index.js"; echo u > "$WT/u"
chk "T56d kept worktree → nothing announced as removed" \
    'wt_kept "untracked" && ! grep -q "removed with it" "$WORK/wr.out"'

echo "T57 — worktree-remove: a build folder is looked into before it goes"
# bdrepo: wtrepo whose build folders hold nothing tracked (git lists them
# whole), plus a committed README.md and a tracked file under `-d/`.
bdrepo() { wtrepo "$1"; cd "$wr" || exit 1
           printf '%s\n' coverage/ .next/ .cache/ target/ venv/ .venv/ .output/ \
             .astro/ .turbo/ data/ .mypy_cache/ >> .gitignore
           git rm -q build/keep dist/keep; echo readme-text > README.md
           mkdir ./-d; echo k > ./-d/keep; git add .gitignore README.md ./-d/keep
           git commit -q -m build; git push -q origin develop 2>/dev/null; }
# wt_put <path>... → a new worktree holding these files, content `x`.
wt_put() { local f; wt_new; for f in "$@"; do wt_add "$f" x; done; }
wt_add() { mkdir -p -- "$(dirname -- "$WT/$1")"; printf '%s\n' "$2" > "$WT/$1"; }
# wt_bin <path> [bytes] → an executable holding these bytes, else an ELF's.
wt_bin() { local elf='\0177ELF'; wt_add "$1" x
           printf '%b' "${2-$elf}" > "$WT/$1"; chmod +x "$WT/$1"; }
# wt_doubt <path>... → kept, each path named as perhaps not rebuildable.
wt_doubt() { local p; wt_kept "perhaps not rebuildable" || return 1
             for p in "$@"; do
               grep -qxF -- "gitflow: KEPT $WT: perhaps not rebuildable: $p" \
                 "$WORK/wr.out" || return 1
             done; }
# one <path> → that file alone keeps the worktree and is still there.
one() { wt_put "$1"; wt_doubt "$1" && [ -f "$WT/$1" ]; }
bdrepo bd1
for f in build/.env dist/data.sqlite3 build/notes.md build/script.py \
         dist/credentials.json dist/config.local.js "build/Rapport été.docx" \
         coverage/export.csv .next/standalone/.env .cache/x.key dist/.ENV \
         dist/secrets .output/deploy.yaml .astro/dump.sql .turbo/id_rsa \
         -d/build/.env build/-n.db "build/a\"b 'c.md"; do
  chk "T57a $f → kept, named" 'one "$f"'
done
wt_put target/debug/app target/CACHEDIR.TAG target/notes.md
chmod +x "$WT/target/debug/app"
chk "T57b a loose file directly in cargo's target/" 'wt_doubt target/notes.md'
wt_put target/debug/app target/CACHEDIR.TAG target/private.db
chk "T57c the same with a database → kept" 'wt_doubt target/private.db'
wt_new; wt_bin dist/tool
chk "T57d an executable without extension goes" 'wt_gone'
wt_put dist/id_rsa; wt_bin dist/tool; chmod +x "$WT/dist/id_rsa"
chk "T57e an executable key stays doubtful" \
    'wt_doubt dist/id_rsa && ! grep -q "dist/tool" "$WORK/wr.out"'
wt_put node_modules/pkg/.env.example node_modules/pkg/test/key.pem \
       node_modules/.package-lock.json node_modules/.yarn-integrity \
       node_modules/.yarn-state.yml node_modules/.modules.yaml \
       node_modules/.pnpm-workspace-state.json \
       node_modules/.pnpm-workspace-state-v1.json
chk "T57f packages and their manager's files go" 'wt_gone'
chk "T57g a plain file directly in node_modules/" 'one node_modules/notes.txt'
wt_put node_modules/pkg/.git/HEAD node_modules/@s/p/.git/HEAD
chk "T57h a clone inside node_modules/" \
    'wt_doubt node_modules/pkg/.git node_modules/@s/p/.git'
wt_put .cache/repo/.git/HEAD
chk "T57i a clone inside a cache" 'wt_doubt .cache/repo/.git'
wt_put venv/lib/a.py
chk "T57j venv/ without pyvenv.cfg" 'wt_doubt venv/'
wt_put venv/pyvenv.cfg venv/.env
chk "T57k venv/ with a .env beside pyvenv.cfg" 'wt_doubt venv/.env'
wt_put .venv/pyvenv.cfg .venv/data/x
chk "T57l .venv/ with a folder of its own" 'wt_doubt .venv/data/'
wt_put venv/pyvenv.cfg venv/bin/python venv/lib/site/.env venv/include/a.h \
       venv/share/x venv/.gitignore venv/.lock venv/CACHEDIR.TAG
ln -s lib "$WT/venv/lib64"
chk "T57m an ordinary venv goes" 'wt_gone'
wt_put dist/index.html dist/assets/app-3f2a.js dist/assets/app.css \
       dist/logo.png dist/manifest.json dist/robots.txt dist/types.d.ts \
       dist/app.js.LICENSE.txt dist/libx.so.1.2 dist/LICENSE \
       build/node_modules/pkg/.env build/env/pyvenv.cfg \
       build/env/lib/site/.env .next/cache/blob __pycache__/a.pyc
chk "T57n an ordinary web build goes" 'wt_gone'
wt_new; wt_add dist/README.md readme-text
chk "T57o a copy of a committed file goes" 'wt_gone'
chk "T57p the same name, another content → kept" 'one dist/README.md'
wt_put build/real.js; echo outside > "$WORK/outside.db"
ln -s "$WORK/outside.db" "$WT/build/data.db"; ln -s "$wr" "$WT/build/main"
chk "T57q symbolic links: only the link goes" \
    'wt_gone && [ "$(cat "$WORK/outside.db")" = outside ] && [ -f "$wr/a" ]'
wt_put build/$'x\n.js'
chk "T57r a newline in a name → more doubt" 'wt_doubt build/'
if [ "$(id -u)" -ne 0 ]; then
  wt_put build/sub/a.js; chmod 000 "$WT/build/sub"
  chk "T57s an unreadable folder → kept" 'wt_doubt build/'
  chmod 755 "$WT/build/sub"
fi
wt_new; for i in 1 2 3 4 5 6 7 8 9 10 11 12; do
  wt_add "dist/n$i.csv" "hunter$i-content"; done
(cd "$WT" && cksum dist/*) > "$WORK/sum"
chk "T57t 12 doubtful files: 10 named, 2 counted" \
    'wt_kept "perhaps not rebuildable: 2 more" && [ "$(grep -c "rebuildable: dist/n" "$WORK/wr.out")" -eq 10 ]'
chk "T57u names only; every file byte for byte" \
    '! grep -q content "$WORK/wr.out" && [ "$(cd "$WT" && cksum dist/*)" = "$(cat "$WORK/sum")" ]'
wt_put build/.env; wt_add .env s
chk "T57v its counter is apart from the ignored files" \
    'wt_kept "ignored, not rebuildable: .env" "perhaps not rebuildable: build/.env"'
# listed <path>... → in a cache, where only the name counts, each one is named.
listed() { wt_put "$@"; wt_doubt "$@"; }
chk "T57y names of configurations and secrets, in any folder" \
    'listed .cache/.env.prod .cache/a.env .cache/.npmrc .cache/.netrc .cache/.pgpass .cache/.htpasswd .cache/id_ed25519.pub .cache/id_ecdsa .cache/Secrets.YML .cache/credentials'
chk "T57z names of databases, documents and archives" \
    'listed .cache/x.sqlite-wal .cache/a.db-journal .cache/c.local.js .cache/s.tar.xz .cache/p.PDF .cache/k.kdbx .cache/service-account.json .cache/d.bak .cache/n.ipynb .cache/password.txt'
wt_put .cache/secret.js .cache/password.py .cache/blob .cache/env.d/a .cache/a.log
chk "T57za an ordinary cache goes" 'wt_gone'
wt_put build/config.json dist/app.settings.json
chk "T57zd a configuration in an output folder" \
    'wt_doubt build/config.json dist/app.settings.json'
wt_put .next/tsconfig.json .astro/settings.json
chk "T57ze the same names in a framework's cache go" 'wt_gone'
wt_put node_modules/.git/HEAD
chk "T57zf node_modules/ that is itself a clone" 'wt_doubt node_modules/.git'
wt_put dist/Makefile dist/_headers dist/.nojekyll dist/CMakeCache.txt \
       dist/llms.txt dist/a.LICENSE.txt dist/a.tsbuildinfo coverage/lcov.info
chk "T57zb files a build is known to write go" 'wt_gone'
wt_put build/a.js; chmod 000 "$WT/build"
if [ "$(id -u)" -ne 0 ]; then
  chk "T57zc an unreadable build folder → kept" 'wt_doubt build/'
fi
chmod 755 "$WT/build"
# copies <n> → a worktree holding <n> copies of README.md under dist/
copies() { local i=0; wt_new; mkdir "$WT/dist"
           while [ "$i" -lt "$1" ]; do i=$((i+1))
             printf 'readme-text\n' > "$WT/dist/r$i.md"; done; }
# one_doubt → kept, a single file named.
one_doubt() { wt_kept "perhaps not rebuildable" \
  && [ "$(grep -c "perhaps not rebuildable" "$WORK/wr.out")" -eq 1 ]; }
copies 2000
chk "T57w 2000 copies are all cleared" 'wt_gone'
copies 2001
chk "T57x beyond 2000 a file stays doubtful" 'one_doubt'

echo "T58 — worktree-remove: an inspection that did not finish keeps all"
# stub <tool> <sh body> → a stand-in for <tool>.
stub() { mkdir -p "$WORK/stub-$1"
         printf '#!/bin/sh\n%s\n' "$2" > "$WORK/stub-$1/$1"
         chmod +x "$WORK/stub-$1/$1"; }
# stubbed <tool> [text] → removal with that stand-in first in PATH: kept, the
# text in the output, build/.env still there.
stubbed() { local PATH="$WORK/stub-$1:$PATH"
            wt_kept "${2:-$unseen}" && [ -f "$WT/build/.env" ]; }
# git_stub <pattern> <command> → a git that runs <command> on such a call.
git_stub() { stub git "case \"\$*\" in *\"$1\"*) $2;; esac
exec $realgit \"\$@\""; }
unseen="perhaps not rebuildable: the build folders could not be looked into"
unread_kept() { wt_kept "git could not read every ignored folder"; }
realgit="$(command -v git)"
stub awk 'exit 1'; wt_put build/.env
chk "T58a awk fails" 'stubbed awk'
stub awk 'cat >/dev/null; kill -9 $$'; wt_put build/.env
chk "T58b awk is killed" 'stubbed awk'
stub awk "case \"\$*\" in *'body = 1'*) exit 2;; esac
exec $(command -v awk) \"\$@\""
wt_put build/.env
chk "T58c awk fails on its last call only" 'stubbed awk'
stub find 'exit 1'; wt_put build/.env
chk "T58d find fails" 'stubbed find'
stub sed 'exit 1'; wt_put build/.env
chk "T58e sed fails" 'stubbed sed'
wt_new; git -C "$WT" update-index --assume-unchanged a; echo mine > "$WT/a"
chk "T58f sed fails: a hidden change is not lost" \
    'PATH="$WORK/stub-sed:$PATH" wt_kept "hidden files could not be listed" && [ "$(cat "$WT/a")" = mine ]'
git_stub hash-object 'exit 1'; wt_put build/.env
cp "$WT/README.md" "$WT/build/README.md"
chk "T58g git hash-object fails" 'stubbed git'
git_stub ls-tree 'exit 1'; wt_put build/.env
chk "T58h git ls-tree fails" 'stubbed git'
git_stub "ls-files --others" 'exit 1'; wt_put build/.env
chk "T58i the ignored listing fails" \
    'PATH="$WORK/stub-git:$PATH" unread_kept && [ -f "$WT/build/.env" ]'
git_stub "ls-files --others" "echo 'warning: could not open directory' >&2"
wt_new
chk "T58j git warns and goes on" \
    'PATH="$WORK/stub-git:$PATH" unread_kept'
if [ "$(id -u)" -ne 0 ]; then
  wt_put data/x.db build/a.js dist/b.js; chmod 000 "$WT/data"
  chk "T58k an unreadable ignored folder: kept, nothing deleted" \
      'unread_kept && [ -f "$WT/build/a.js" ] && [ -f "$WT/dist/b.js" ] && [ -f "$WT/a" ] && [ -f "$WT/README.md" ]'
  chmod 755 "$WT/data"
fi

# this grep fails only as the blank-line filter once used here: every other
# call passes, so nothing else keeps the worktree.
stub grep "case \"\$*\" in '-v ^\$') exit 1 ;; esac
exec $(command -v grep) \"\$@\""
stub awk 'exit 1'
for t in grep awk; do
  wt_new; git -C "$WT" switch -q --detach
  echo own > "$WT/own"; git -C "$WT" add own; git -C "$WT" commit -q -m own
  chk "T58l $t fails: a commit no branch holds is not lost" \
      'PATH="$WORK/stub-$t:$PATH" gitflow_worktree_remove "$WT" > "$WORK/wr.out" 2>&1; [ $? -eq 5 ] && command grep -q "commit(s) no branch holds" "$WORK/wr.out" && [ -f "$WT/own" ]'
done

echo "T59 — worktree-remove: node_modules, venvs and cargo, wherever they sit"
wt_put build/env/pyvenv.cfg build/env/.env
chk "T59a a .env in a venv under build/" 'wt_doubt build/env/.env'
wt_put build/t/py/pyvenv.cfg build/t/py/bin/python build/t/py/lib/a/.env
chk "T59b an ordinary venv under build/ goes" 'wt_gone'
wt_put .cache/x/pyvenv.cfg .cache/x/data/y
chk "T59c a venv in a cache, a folder of its own" 'wt_doubt .cache/x/data/'
wt_put dist/pyvenv.cfg dist/notes.txt
chk "T59d a top folder that is a venv" 'wt_doubt dist/notes.txt'
chk "T59e a loose file in node_modules under build/" \
    'one build/node_modules/notes.db'
wt_put build/node_modules/pkg/.git/HEAD
chk "T59f a clone in node_modules under build/" \
    'wt_doubt build/node_modules/pkg/.git'
wt_put node_modules/a/b/c/d/.git/HEAD
chk "T59g a clone deep inside node_modules/" \
    'wt_doubt node_modules/a/b/c/d/.git'
wt_put build/node_modules/.package-lock.json build/node_modules/@s/p/key.pem \
       build/node_modules/a/node_modules/x.db
chk "T59h packages under build/ go" 'wt_gone'
wt_put venv/pyvenv.cfg venv/bin/python
chk "T59i a venv goes with the quoting of bash 4.2" \
    'BASH_COMPAT=42 bash "$HERE/gitflow.sh" worktree-remove "$WT" >"$WORK/wr.out" 2>&1 && [ ! -e "$WT" ]'
# cargo_put <path>... → a cargo target as a build leaves it, plus these.
cargo_put() { local d=target/debug f=target/debug/.fingerprint/password-hash-1a2b
  wt_put target/.rustc_info.json "$f/lib-password_hash" \
    "$f/lib-password_hash.json" "$d/deps/libpassword_hash-1.rlib" \
    "$d/build/x/out/gen.rs" "$d/incremental/secret-1/q.bin" \
    "$d/.cargo-lock" target/tmp/run/out.o "$@"; }
cargo_put target/tmp/test.db
chk "T59j a database in cargo's tmp/ → kept, it alone" \
    'one_doubt && wt_doubt target/tmp/test.db'
cargo_put
chk "T59q a cargo target with no CACHEDIR.TAG goes" 'wt_gone'
cargo_put target/notes.md
chk "T59k a note directly in it" 'wt_doubt target/notes.md'
cargo_put target/debug/prod.db
chk "T59l a database below it" 'wt_doubt target/debug/prod.db'
cargo_put target/debug/api-token.json
chk "T59m a secret's name below it" 'wt_doubt target/debug/api-token.json'
wt_put build/target/.rustc_info.json build/target/debug/deps/x.rlib \
       build/target/debug/build/x/out/gen.rs
chk "T59n a cargo target under build/ goes" 'wt_gone'
wt_put build/CACHEDIR.TAG build/notes.md
chk "T59o CACHEDIR.TAG outside target/ relaxes nothing" \
    'wt_doubt build/notes.md'
chk "T59p a target/ with no tag is judged as output" 'one target/gen.rs'

echo "T60 — worktree-remove: names"
chk "T60a more personal names" \
    'listed .cache/.envrc .next/.env-prod .cache/.env_local .cache/id_dsa .cache/a.p8 .cache/a.ppk .cache/a.tfstate .cache/a.tfstate.1'
wt_put .cache/repo.git/HEAD .cache/repo.git/config
chk "T60b a bare clone" 'wt_doubt .cache/repo.git/'
chk "T60c more words for a secret" \
    'listed .cache/passwd .cache/serviceAccountKey.json .cache/app-firebase-adminsdk-x1.json .cache/service_account.json .cache/token.json .cache/private-key.json .cache/apikey.txt .cache/api_key'
chk "T60d compressed personal files" \
    'listed dist/backup.sql.gz .cache/backup.sql.zst dist/prod.dump.bz2 dist/clients.csv.gz dist/clients.csv.xz dist/a.db.br.gz .cache/x.pem.lz4 .cache/s.tar.gz'
wt_put dist/app.js.gz dist/app.css.br dist/app.js.zst dist/index.html.xz \
       dist/logo.svg.gz.br .next/cache/webpack/a.pack.gz
chk "T60e compressed products go" 'wt_gone'
chk "T60f an archive alone" 'one dist/pkg-0.1.tar.gz'
wt_put dist/pkg-0.1.tar.gz dist/pkg-0.1-py3-none-any.whl
chk "T60g the same beside its wheel goes" 'wt_gone'
wt_put dist/pkg-0.2.tar.gz dist/pkg-0.1-py3-none-any.whl
chk "T60h beside the wheel of another version" \
    'wt_doubt dist/pkg-0.2.tar.gz'
chk "T60i json, xml, properties of no known name" \
    'listed dist/export.json dist/dump.xml build/app.properties'
wt_put dist/.vite/manifest.json dist/assets-manifest.json dist/stats.json \
  coverage/coverage-final.json build/compile_commands.json \
  .output/public/_payload.json .output/nitro.json dist/latest.json \
  dist/search-index.json dist/pagefind-entry.json dist/3f2a-9c1e.json \
  dist/sitemap-0.xml dist/rss.xml dist/atom.xml dist/feed.xml \
  coverage/coverage.xml coverage/clover.xml coverage/cobertura-coverage.xml \
  build/junit.xml build/TEST-a.B.xml dist/browserconfig.xml \
  build/pom.properties
chk "T60j json and xml a build is known to write go" 'wt_gone'
wt_put build/backup-db; printf '#!/bin/sh\n' > "$WT/build/backup-db"
chmod +x "$WT/build/backup-db"
chk "T60k an executable script without extension" \
    'wt_doubt build/backup-db'
wt_put dist/tool; printf '\177ELF\0\0\n' > "$WT/dist/tool"
chmod +x "$WT/dist/tool"
chk "T60l a binary without extension goes" 'wt_gone'
wt_new; mkdir "$WT/dist"; i=0
while [ "$i" -lt 2001 ]; do i=$((i+1)); printf '\177ELF' > "$WT/dist/t$i"; done
chmod +x "$WT"/dist/t*
chk "T60m past 2000 an executable is not read, and stays" 'one_doubt'
cm=build/CMakeFiles
wt_put build/CMakeCache.txt build/Makefile build/cmake_install.cmake \
  build/CTestTestfile.cmake build/install_manifest.txt build/.ninja_deps \
  build/.ninja_log build/compile_commands.json build/app.dir/a.o \
  "$cm/CMakeConfigureLog.yaml" "$cm/TargetDirectories.txt" \
  "$cm/cmake.check_cache" "$cm/progress.marks" "$cm/Makefile2" \
  "$cm/3.28.3/CMakeDetermineCompilerABI_C.bin" \
  "$cm/3.28.3/CompilerIdC/CMakeCCompilerId.c" \
  "$cm/app.dir/compiler_depend.ts" "$cm/app.dir/compiler_depend.internal" \
  "$cm/app.dir/password.c.o.d"
chk "T60n a cmake build goes" 'wt_gone'
wt_put "$cm/x.db"
chk "T60o a database under CMakeFiles/" 'wt_doubt "$cm/x.db"'
wt_put build/.ninja_log build/CMakeConfigureLog.yaml
chk "T60p the same names away from CMakeFiles/" \
    'wt_doubt build/.ninja_log build/CMakeConfigureLog.yaml'

echo "T61 — worktree-remove: cargo's tmp/, secret words in a cargo target"
cargo_put target/tmp/api-token.json
chk "T61a a secret's name in cargo's tmp/" \
    'wt_doubt target/tmp/api-token.json'
cargo_put target/tmp/clone/.git/HEAD
chk "T61b a clone in cargo's tmp/" 'wt_doubt target/tmp/clone/.git'
cargo_put
for f in debug/token-cli release/password-manager debug/examples/secret_box; do
  wt_bin "target/$f"
done
chk "T61c a crate named after a secret: its binaries go" 'wt_gone'
cargo_put target/debug/secrets target/tmp/api_key
chmod +x "$WT/target/tmp/api_key"
chk "T61f such a name that is no binary stays" \
    'wt_doubt target/debug/secrets target/tmp/api_key'
cargo_put target/debug/apikey.cfg target/release/password.txt
chk "T61d the same words with a data extension stay" \
    'wt_doubt target/debug/apikey.cfg target/release/password.txt'
cargo_put target/tmp/run/build/api-token.json
chk "T61g a folder named build/ in cargo's tmp/ is no intermediate" \
    'wt_doubt target/tmp/run/build/api-token.json'
chk "T61h what no build writes, below a cargo target" \
    'cargo_put target/debug/config.json target/release/settings.json target/debug/notes.md target/tmp/config.json target/tmp/notes.md target/recording/run.json target/debug/draft.rs && wt_doubt target/debug/config.json target/release/settings.json target/debug/notes.md target/tmp/config.json target/tmp/notes.md target/recording/run.json target/debug/draft.rs'
cargo_put target/debug/app.d target/debug/libapp.rlib target/debug/app.pdb \
  target/debug/.cargo-build-lock target/debug/.cargo-artifact-lock \
  target/wasm32-unknown-unknown/CACHEDIR.TAG \
  target/wasm32-unknown-unknown/release/app.wasm target/doc/.lock \
  target/doc/index.html target/doc/static.files/SourceSerif4-LICENSE-a.md \
  target/doc/static.files/COPYRIGHT-b.txt target/doc/app/all.html \
  target/criterion/sum/new/estimates.json target/criterion/report/index.html \
  target/rust-analyzer/flycheck0/stderr target/nextest/ci/junit.xml \
  target/debug/app.dSYM/Contents/Info.plist
wt_bin target/debug/app; wt_bin target/debug/examples/demo-1a2b
chk "T61i an ordinary cargo target goes" 'wt_gone'
chk "T61j cargo's names outside a cargo target" \
    'listed dist/doc/CLIENT-NOTICE.txt build/criterion/run.json dist/flycheck0/stderr build/a.dSYM/Contents/notes.md'
chk "T61e no extension outside a cargo target stays" \
    'listed dist/password-manager .cache/token'

echo "T62 — worktree-remove: an executable without extension is a binary"
for s in '\0177ELF' '\0317\0372\0355\0376' '\0316\0372\0355\0376' \
         '\0376\0355\0372\0317' '\0376\0355\0372\0316' \
         '\0312\0376\0272\0276'; do
  wt_new; wt_bin dist/tool "$s"
  chk "T62a signature $s → goes" 'wt_gone'
done
for s in 'SQLite format 3' '' '\0177EL' '\0\0177ELF' '\n\0177ELF' \
         '\0312\0376'; do
  wt_new; wt_bin dist/blob "$s"
  chk "T62b starts '$s' → kept" 'wt_doubt dist/blob && [ -f "$WT/dist/blob" ]'
done

echo "T63 — worktree-remove: a hexadecimal json name holds a letter"
chk "T63a digits only → kept" \
    'listed dist/2026-12-25.json build/20261225.json .output/1-2.json'
wt_put dist/3f2a9c1e.json build/DEADBEEF.json .output/0a.json
chk "T63b a hash goes" 'wt_gone'

echo "T64 — worktree-remove: products known by where they sit"
cmk=build/CMakeFiles/x tmp=build/Testing/Temporary
for f in .output/server/package.json dist/_app/version.json \
         .output/public/_app/version.json build/DartConfiguration.tcl \
         $tmp/LastTest.log $tmp/Sub/CTestCostData.txt \
         .turbo/cache/1a2b3c4d5e6f7a8b.tar.zst .mypy_cache/3.12/cache.db \
         .mypy_cache/3.12/cache.0.db dist/pagefind/fragment/en_1a.pf_fragment \
         dist/pagefind/pagefind.en_1a.pf_meta \
         dist/pagefind/index/en_1a.pf_index; do
  wt_put "$cmk" "$f"
  chk "T64a $f goes" 'wt_gone'
done
chk "T64b the same names elsewhere → kept" \
    'listed dist/server/package.json .output/package.json dist/version.json \
       dist/_app/x/version.json build/DartConfiguration.tcl $tmp/LastTest.log \
       dist/en_1a.pf_meta'
chk "T64c other archives and databases stay" \
    'listed .cache/1a2b.tar.zst .turbo/cache/backup.tar.zst .cache/cache.db \
       .turbo/cache/20261224.tar.zst .mypy_cache/cache.backup.db \
       .mypy_cache/mine.db .mypy_cache/mycache.db'
wt_put "$cmk" $tmp/x.db $tmp/.env $tmp/api-token.json
chk "T64d personal and secret names still count in Testing/Temporary" \
    'wt_doubt $tmp/x.db $tmp/.env $tmp/api-token.json'
wt_put "$cmk" build/Testing/Last.log build/Temporary/a.log
chk "T64e only what is below Testing/Temporary" \
    'wt_doubt build/Testing/Last.log build/Temporary/a.log'

echo "T65 — worktree-remove: a folder git could not empty keeps the worktree"
# ro_kept <text> → kept for a read-only folder, <text> ending its line.
ro_kept() { wt_kept "read-only folder, git could not remove it: $1"; }
if [ "$(id -u)" -ne 0 ]; then
  for d in . -d dist/sub node_modules/pkg; do
    wt_put dist/a.js dist/sub/b.js node_modules/pkg/i.js
    chmod 555 "$WT/$d"
    chk "T65a $d read-only → kept, named, nothing deleted" \
        'ro_kept "$d" && [ -f "$WT/a" ] && [ -f "$WT/dist/a.js" ]'
    chmod 755 "$WT/$d"
  done
  chk "T65b writable again → goes" 'wt_gone'
  wt_new; for i in 1 2 3 4 5 6 7 8 9 10 11 12; do wt_add "dist/d$i/a.js" x
    chmod 555 "$WT/dist/d$i"; done
  chk "T65c 12 read-only folders: 10 named, 2 counted" \
      'ro_kept "2 more" \
         && [ "$(grep -c "remove it: dist/d" "$WORK/wr.out")" -eq 10 ]'
  for i in 1 2 3 4 5 6 7 8 9 10 11 12; do chmod 755 "$WT/dist/d$i"; done
fi
stub find 'exit 1'; wt_new
chk "T65d find fails on a clean worktree → kept" \
    'PATH="$WORK/stub-find:$PATH" \
       wt_kept "could not all be checked for write permission"'

echo "T66 — hooks: where a repository's hooks run"
# own_repo <name> <second-line>: a repository with a .githooks of its own,
# committed; each hook there leaves <name>.ran when git runs it
own_repo() { local h; newrepo "$1"; hookon; mkdir .githooks
  for h in pre-commit post-checkout; do
    printf '#!/bin/sh\n%s\ntouch "%s"\n' "$2" "$WORK/$1.ran" > ".githooks/$h"
    chmod +x ".githooks/$h"
  done
  echo a > a; git add -A; git commit -q -m a; rm -f "$WORK/$1.ran"; }
own_state() { cksum .git/config .githooks/*; }
ours_said="gitflow hooks do not run here"
link_said="git hooks: machine-wide hooks missing or old → make link"
moved_said="git hooks: now run from the machine-wide folder"
all_four="commit on main or develop, content check before a commit,"
all_four="$all_four automatic push, veto on the deletion of main and develop"
off_said="git hooks: protections that do not run here until make link is run"
off_said="$off_said in the configuration repository: $all_four"
# said_off <output>: what does not run, then how to install, each on its line
said_off() { truth grep -qxF "$off_said" <<<"$1"
  truth grep -qxF "$link_said" <<<"$1"; }
for st in off on; do
  "machine_$st"
  own_repo "own-$st" '# the project hook'
  before="$(own_state)"
  gitflow_reconcile_hooks >/dev/null 2>&1; git status >/dev/null 2>&1
  chk "T66a ($st) a project's own hooks folder is left as it is" \
      '[ "$(own_state)" = "$before" ] && ! local_value >/dev/null'
  git checkout -q -b visit
  chk "T66a ($st) its hooks do not run" '[ ! -e "$WORK/own-$st.ran" ]'
  own_repo "marked-$st" '# generated by gitflow_init'
  gitflow_reconcile_hooks >/dev/null 2>&1; git checkout -q -b visit
  chk "T66a ($st) a pre-commit with our header: no local value" \
      '! local_value >/dev/null && [ ! -e "$WORK/marked-$st.ran" ]'

  own_repo "setup-$st" '# the project hook'
  before="$(cksum .githooks/pre-commit .githooks/post-checkout)"
  b_out="$(gitflow_init 2>&1)"; b_rc=$?
  now="$(cksum .githooks/pre-commit .githooks/post-checkout)"
  is "T66b ($st) init completes, the project's files untouched" \
      "$b_rc $(truth git rev-parse -q --verify refs/heads/develop
        )$(truth [ "$now" = "$before" ])" "0 yy"
  is "T66b ($st) the file left alone is counted, nothing activated" \
      "$(truth grep -qF \
          "1 file(s) of .githooks/ are not ours, left as they are" \
          <<<"$b_out")$(truth local_value)" yn
  [ "$st" = on ] || is "T66b (off) what does not run is said, and make link" \
      "$(said_off "$b_out")" yy
  git checkout -q -b visit
  is "T66b ($st) no file of the project runs" \
      "$(truth [ -e "$WORK/setup-$st.ran" ])" n
done

# the lib never points git at a repository's folder, however whole that folder
# is, the copy it has just written included
machine_off
newrepo whole; echo a>a; hookon
w_rc=0; w_out="$(gitflow_init 2>&1)" || w_rc=$?
is "T66m init ends well, sets nothing, says what does not run" \
    "$w_rc $(truth local_value)$(said_off "$w_out")" "0 nyy"
is "T66m the copy is written and whole" "$(_gitflow_hooks_gaps .githooks)" ""
w_rc=0; w_out="$(gitflow_install_hook 2>&1)" || w_rc=$?
is "T66m install-hook says the same, sets nothing, rc 1" \
    "$w_rc $(truth local_value)$(said_off "$w_out")" "1 nyy"
gitflow_reconcile_hooks >/dev/null 2>&1
is "T66m a session start sets nothing" "$(truth local_value)" n
newrepo asks-off; echo '{"version": 1, "allow": []}' >.commit-check.json
git add -A; git commit -q -m a; hookon
is "T66n the check that will not run names the install that brings it" \
    "$(truth grep -qxF "commit check: not active in this clone → make link in\
 the configuration repository" <<<"$(gitflow_reconcile_hooks 2>/dev/null)")" y

machine_on
newrepo added; echo a>a; hookon; gitflow_init >/dev/null 2>&1
git checkout -q -b feature/adds
printf '#!/bin/sh\ntouch "%s"\n' "$WORK/added.ran" > .githooks/post-checkout
chmod +x .githooks/post-checkout; git add -A; git commit -q -m adds
git checkout -q develop; gitflow_reconcile_hooks >/dev/null 2>&1
rm -f "$WORK/added.ran"; git checkout -q feature/adds
chk "T66c a checkout runs no file of .githooks/" \
    '[ -x .githooks/post-checkout ] && [ ! -e "$WORK/added.ran" ]'
machine_off

newrepo entries; echo a>a; hookon; gitflow_init >/dev/null 2>&1
out="$WORK/outside"; mkdir -p "$out/dir" "$out/linked"; echo keep > "$out/file"
rm -f .githooks/post-commit .githooks/post-merge \
  .githooks/reference-transaction .githooks/commit-msg
ln -s "$out/file" .githooks/post-commit
ln -s "$out/dir" .githooks/post-merge
ln -s "$out/gone" .githooks/commit-msg
mkdir .githooks/reference-transaction
echo "# stale" >> .githooks/pre-commit
d_out="$(gitflow_reconcile_hooks 2>/dev/null)"
untouched='[ "$(cat "$out/file")" = keep ] && [ -z "$(ls -A "$out/dir")" ] && [ ! -e "$out/gone" ] && [ -z "$(ls -A .githooks/reference-transaction)" ]'
chk "T66d session start leaves links and folders as they are" "$untouched"
is "T66d the entries left alone are counted" \
    "$(truth grep -qF "4 file(s) of .githooks/ are not ours" <<<"$d_out")" y
gitflow_install_hook >/dev/null 2>&1
chk "T66d install-hook leaves them too" "$untouched"
newrepo linkdir; echo a>a; hookon; ln -s "$out/linked" .githooks
d_out="$(gitflow_install_hook 2>&1)"
is "T66d a linked .githooks is not used" \
    "$(truth [ -z "$(ls -A "$out/linked")" ])$(truth local_value
      )$(truth grep -qF "is a link" <<<"$d_out")" yny
_gitflow_write_hook "$out/linked" >/dev/null
echo "# stale" >> "$out/linked/post-commit"
d_before="$(cksum "$out/linked"/*)"
gitflow_reconcile_hooks >/dev/null 2>&1
now="$(cksum "$out/linked"/*)"
is "T66d a linked .githooks is not refreshed either" \
    "$(truth [ "$now" = "$d_before" ])$(truth local_value)" yn

# set_before: the value an earlier lib left in a repository
set_before() { git config core.hooksPath .githooks; }
# moved_repo <name>: set up as before (relative value), an origin, a linked
# worktree at "<name> wt"; then the machine-wide hooks are there
moved_repo() { newrepo "$1"; echo a>a; hookon; machine_off
  gitflow_init >/dev/null 2>&1; set_before; git init -q --bare "$WORK/$1.git"
  git remote add origin "$WORK/$1.git"; git push -q origin main develop 2>/dev/null
  git worktree add -q "$WORK/$1 wt" -b feature/linked develop; machine_on; }
# protects <bare> <base> <branch>: in the current checkout
protects() { git checkout -q "$2" 2>/dev/null; echo x >> a; git add a
  if git commit -q -m x 2>/dev/null; then return 1; fi
  git restore --staged a; git checkout -q -- a
  git checkout -q -b "$3"; echo y > "y-${3##*/}"; git add -A; git commit -q -m y 2>/dev/null
  [ "$(git rev-parse HEAD)" = "$(git -C "$1" rev-parse "$3")" ] || return 1
  ! git update-ref -d refs/heads/develop >/dev/null 2>&1; }
n=0
for form in relative main-absolute linked-absolute gone-absolute; do
  n=$((n+1)); moved_repo "old$n"
  case "$form" in
    relative)        v=.githooks ;;
    main-absolute)   v="$WORK/old$n/.githooks" ;;
    linked-absolute) v="$WORK/old$n wt/.githooks" ;;
    gone-absolute)   v="$WORK/elsewhere/old$n/.githooks" ;;
  esac
  git config core.hooksPath "$v"
  e_out="$(gitflow_reconcile_hooks 2>/dev/null)"
  is "T66e ($form) the value the lib set is removed, said" \
      "$(truth local_value)|$e_out" "n|$moved_said"
  chk "T66e ($form) second run silent" '[ -z "$(gitflow_reconcile_hooks 2>/dev/null)" ]'
  chk "T66e ($form) main checkout: base refused, push, deletion refused" \
      'protects "$WORK/old$n.git" main feature/after-main'
  cd "$WORK/old$n wt" || exit 1
  chk "T66e ($form) linked worktree: the same" \
      'protects "$WORK/old$n.git" develop feature/after-linked'
done

# kept <label> <line>: session start keeps the local value and says <line>
kept() { local was out; was="$(local_value)"
  out="$(gitflow_reconcile_hooks 2>/dev/null)"
  is "$1" "$(local_value)|$out" "$was|$2"; }
newrepo nomachine; echo a>a; hookon; machine_off; gitflow_init >/dev/null 2>&1
set_before
kept "T66f machine-wide hooks absent → value kept, said" "$link_said"
# other_machine <name>: a second machine-wide folder, to be spoiled
other_machine() { _gitflow_write_hook "$WORK/$1/hooks" >/dev/null
  printf '[core]\n\thooksPath = %s\n' "$WORK/$1/hooks" > "$WORK/$1/gitconfig"
  export GIT_CONFIG_GLOBAL="$WORK/$1/gitconfig"; }
other_machine old-mh; echo "# old" >> "$WORK/old-mh/hooks/post-merge"
kept "T66f machine-wide hooks old → value kept, said" "$link_said"
other_machine flat-mh; chmod -x "$WORK/flat-mh/hooks/commit-msg"
kept "T66f machine-wide hooks not executable → value kept, said" "$link_said"
other_machine part-mh; rm -f "$WORK/part-mh/hooks/reference-transaction"
kept "T66f machine-wide hooks incomplete → value kept, said" "$link_said"
machine_off

newrepo custom; echo a>a; git add a; git commit -q -m a; git branch develop
mkdir -p "$WORK/custom-hooks"; printf '#!/bin/sh\n' > "$WORK/custom-hooks/pre-commit"
chmod +x "$WORK/custom-hooks/pre-commit"
git config core.hooksPath "$WORK/custom-hooks"
for st in off on; do
  "machine_$st"
  kept "T66g ($st) a user's own value: session start says nothing" ""
  g_out="$(gitflow_install_hook 2>&1)"; g_rc=$?
  is "T66g ($st) install-hook leaves it, says so, rc 1" \
      "$g_rc $(truth grep -qF "$ours_said" <<<"$g_out") $(local_value)" \
      "1 y $WORK/custom-hooks"
  g_rc=0; g_out="$(gitflow_init 2>&1)" || g_rc=$?
  is "T66g ($st) init leaves it too" \
      "$g_rc $(truth grep -qF "$ours_said" <<<"$g_out") $(local_value)" \
      "1 y $WORK/custom-hooks"
done
machine_on
own_repo unmarked '# the project hook'; git config core.hooksPath .githooks
kept "T66g no marker: a value set by the user stays; no gitflow hook runs, said" \
     "git hooks: this repository uses its own (core.hooksPath), gitflow hooks do not run here"
newrepo unproven; echo a>a; git add a; git commit -q -m a
git config core.hooksPath "$WORK/no/such/.githooks"
kept "T66g a form of the lib without proof → kept, said" \
     "git hooks: this repository uses its own (core.hooksPath), gitflow hooks do not run here"

moved_repo shared; printf '#!/bin/sh\n' > "$WORK/shared wt/.githooks/pre-commit"
chk "T66g one worktree with its own pre-commit: the shared value is custom" \
    '[ "$(_gitflow_hooks_case "$WORK/shared")" = custom ]'
kept "T66g … and it is kept" ""
echo "# stale" >> .githooks/post-merge
s_before="$(cksum .githooks/*)"
s_out="$(gitflow_reconcile_hooks 2>/dev/null)"
now="$(cksum .githooks/*)"
is "T66j a folder the custom value names is not refreshed" \
    "$(truth [ "$now" = "$s_before" ])$(truth [ -z "$s_out" ])" yy

# hooks_listed: the names and sizes of .githooks/
hooks_listed() { ls -A .githooks; cksum .githooks/*; }
# nothing_written <label> <command>...: rc 1, .githooks/ as before
nothing_written() { local label="$1" before out rc=0; shift
  before="$(hooks_listed)"; out="$("$@" 2>&1)" || rc=$?
  is "$label" \
      "$rc $(truth grep -qF "$ours_said" <<<"$out")|$(hooks_listed)" \
      "1 y|$before"; }
n=0
for cmd in gitflow_install_hook gitflow_init; do
  for form in relative dotted absolute; do
    n=$((n+1)); own_repo "named$n" '# the project hook'
    case "$form" in
      relative) v=.githooks ;;
      dotted)   v=./.githooks/ ;;
      absolute) v="$WORK/named$n/.githooks" ;;
    esac
    git config core.hooksPath "$v"
    nothing_written "T66j ($form) $cmd writes nothing there" "$cmd"
  done
done

# without machine-wide hooks, no folder of a repository is activated, whatever
# it holds
machine_off
# half <name>: an initialised repository, no local value
half() { newrepo "$1"; echo a>a; hookon; gitflow_init >/dev/null 2>&1; }
# never_activated <label> [<PATH prefix>]: install-hook sets no value, says so
never_activated() { local out rc=0
  out="$(PATH="${2:+$2:}$PATH" gitflow_install_hook 2>&1)" || rc=$?
  is "$1" "$rc $(truth local_value)$(said_off "$out")" "1 nyy"; }
extra_hook() { printf '#!/bin/sh\n' > "$1"; chmod +x "$1"; }
half fb-extra; extra_hook .githooks/post-checkout
never_activated "T66i another hook file → never activated"
half fb-link; cp -p .githooks/post-commit "$WORK/fb-link.hook"
rm -f .githooks/post-commit; ln -s "$WORK/fb-link.hook" .githooks/post-commit
never_activated "T66i one of the five is a link → never activated"
half fb-wt; git worktree add -q "$WORK/fb-wt other" -b feature/w develop
extra_hook "$WORK/fb-wt other/.githooks/post-checkout"
never_activated "T66i another hook file in a linked worktree → never activated"
half fb-doc; echo notes > .githooks/README
never_activated "T66i a file git does not run → never activated"

newrepo ignore-link; echo a>a; git add a; git commit -q -m a; hookon
echo keep > "$WORK/linked-ignore"; ln -s "$WORK/linked-ignore" .gitignore
k_rc=0; k_out="$(gitflow_init 2>&1)" || k_rc=$?
is "T66k a linked .gitignore is refused, said" \
    "$k_rc $(truth grep -qF ".gitignore is a link" <<<"$k_out")" "1 y"
chk "T66k and nothing is written" \
    '[ "$(cat "$WORK/linked-ignore")" = keep ] && [ ! -e .githooks ] && ! local_value >/dev/null && ! git rev-parse -q --verify refs/heads/develop >/dev/null'

# the four words: main checkout, linked worktree, fresh clone
words() { local d; for d in "$WORK/four" "$WORK/four wt" "$WORK/four-clone"; do
    [ "$(cd "$d" && _gitflow_hooks_case "$d")" = "$1" ] || return 1; done; }
newrepo four; echo a>a; hookon; machine_off; gitflow_init >/dev/null 2>&1
git worktree add -q "$WORK/four wt" -b feature/w develop
git clone -q "$WORK/four" "$WORK/four-clone" 2>/dev/null
chk "T66t none: main, linked worktree, clone" 'words none'
machine_on
chk "T66t machine: main, linked worktree, clone" 'words machine'
git config core.hooksPath .githooks; git -C "$WORK/four-clone" config core.hooksPath .githooks
chk "T66t ours: main, linked worktree, clone" 'words ours'
git config core.hooksPath "$WORK/custom-hooks"
git -C "$WORK/four-clone" config core.hooksPath "$WORK/custom-hooks"
chk "T66t custom: main, linked worktree, clone" 'words custom'
machine_off

# way back: the lib of the commit this change starts from
oldlib="$WORK/oldlib"; mkdir -p "$oldlib" "$WORK/old-lib-mh/hooks"
if git -C "$HERE/.." show 8211210200f47cba215ea7fc24386150132718d9:lib/gitflow.sh \
     > "$oldlib/gitflow.sh" 2>/dev/null; then
  newrepo back; echo '{"version": 1, "allow": []}' >.commit-check.json
  hookon; machine_off; gitflow_init >/dev/null 2>&1
  machine_on; gitflow_reconcile_hooks >/dev/null 2>&1
  for h in "${GITFLOW_HOOKS[@]}"; do
    bash "$oldlib/gitflow.sh" emit-hook "$h" > "$WORK/old-lib-mh/hooks/$h"
    chmod +x "$WORK/old-lib-mh/hooks/$h"
  done
  printf '[core]\n\thooksPath = %s\n' "$WORK/old-lib-mh/hooks" > "$WORK/old-lib-mh/gitconfig"
  export GIT_CONFIG_GLOBAL="$WORK/old-lib-mh/gitconfig"
  bash "$oldlib/gitflow.sh" install-hook >/dev/null 2>&1
  printf '%s@%s\n' jeanne.martin orange.fr >private.txt; git add private.txt
  h_out="$(HOME="$WORK/h" GITFLOW_NO_PUSH=1 git commit -qm private 2>&1)"
  h_rc=$?
  is "T66h after a revert, install-hook brings the content check back" \
      "$(local_value) $(truth [ "$h_rc" -ne 0 ]
        )$(truth grep -qF "(email)" <<<"$h_out")" ".githooks yy"
  machine_off
else
  ok "T66h skipped (starting commit not in this clone)"
fi

echo "T67 — hooks-status: which hooks run, read only"
# status <label> <rc> <runs> <complete> <copy> <next> [<inactive>]: the report
# on the current repository
status() { local out rc=0 want off=""
  [ -z "${7:-}" ] || off="$(printf '\n  inactive : %s' "$7")"
  want="$(printf '%s\n  runs     : %s\n  complete : %s%s\n  copy     : %s\n  next     : %s' \
    "$(git rev-parse --show-toplevel)" "$3" "$4" "$off" "$5" "$6")"
  out="$(gitflow_hooks_status 2>&1)" || rc=$?
  is "$1" "$rc|$out" "$2|$want"
  [ "$out" = "$want" ] || printf '%s\n' "$out"; }
next_said() { gitflow_hooks_status 2>/dev/null | sed -n 's/^  next     : //p'; }
# forecast <label>: what the status announces is what the session start does
forecast() { local next was said now; next="$(next_said)"
  was="$(local_value)"; said="$(gitflow_reconcile_hooks 2>/dev/null)"
  now="$(local_value)"
  case "$next" in *"copy to refresh"*) is "$1: the copy is refreshed" \
    "$(truth grep -q "^gitflow hooks refreshed:" <<<"$said")" y ;; esac
  case "$next" in
    *"removes the local setting"*) is "$1: the setting is removed" \
      "$(truth [ -n "$was" ])$(truth [ -z "$now" ])" yy ;;
    *"run make link"*) is "$1: the setting is kept, make link said" \
      "$(truth [ "$now" = "$was" ]
        )$(truth grep -qxF "$link_said" <<<"$said")" yy ;;
    *) is "$1: the setting is kept" "$now" "$was" ;;
  esac
  [ "$next" != nothing ] || is "$1: silent" "$said" ""; }
# untouched_by_status <label> <dir>: names, sizes and times as before
untouched_by_status() { local before after
  touch "$WORK/stamp"; sleep 1
  before="$(ls -lAR "$2")"; gitflow_hooks_status >/dev/null 2>&1
  after="$(ls -lAR "$2")"
  is "$1" "$(truth [ "$before" = "$after" ]
    )$(truth [ -z "$(find "$2" -newer "$WORK/stamp")" ])" yy; }
all_five="missing: pre-commit post-commit post-merge reference-transaction commit-msg"
refresh="copy to refresh, then commit"
removes="session start removes the local setting"
own="your own setting, left alone"
theirs="the project's .githooks, set by gitflow"
install="run make link in the configuration repository"
stays="setting kept, $install"

machine_on
newrepo st-machine; echo a>a; hookon; gitflow_init >/dev/null 2>&1
status "T67a machine-wide, nothing to do" 0 machine-wide yes "up to date" nothing
untouched_by_status "T67a nothing changes on disk" "$PWD"
forecast "T67a forecast"
echo "# stale" >> .githooks/post-merge
status "T67b a copy that lags" 1 machine-wide yes behind "$refresh"
forecast "T67b forecast"

moved_repo st-ours; git config core.hooksPath .githooks; cd "$WORK/st-ours" || exit 1
status "T67c a value the lib set" 1 "$theirs" yes "up to date" "$removes"
untouched_by_status "T67c nothing changes on disk" "$PWD"
forecast "T67c forecast"
status "T67c then machine-wide" 0 machine-wide yes "up to date" nothing
git config core.hooksPath .githooks; cd "$WORK/st-ours wt" || exit 1
status "T67c linked worktree" 1 "$theirs" yes "up to date" "$removes"
git -C "$WORK/st-ours" config --unset core.hooksPath

machine_off
newrepo st-none; echo a>a; hookon; gitflow_init >/dev/null 2>&1; set_before
status "T67d no machine-wide hooks, value set" 1 "$theirs" yes "up to date" \
  "$stays"
forecast "T67d forecast"
git config --unset core.hooksPath
status "T67e no machine-wide hooks, no value" 1 nothing "$all_five" \
  "up to date" "$install" "$all_four"
forecast "T67e forecast"
other_machine st-old; echo "# old" >> "$WORK/st-old/hooks/post-merge"
status "T67f machine-wide hooks old" 1 machine-wide "old: post-merge" \
  "up to date" "$install"
forecast "T67f forecast"

machine_on
own_repo st-own '# the project hook'; git config core.hooksPath .githooks
status "T67g a project's own folder, named by the user" 1 "its own folder" \
  "missing: post-commit post-merge reference-transaction commit-msg; old: pre-commit" \
  "2 file(s) not ours" "$own" "$all_four"
untouched_by_status "T67g nothing changes on disk" "$PWD"
chk "T67g no hook runs, no file of the project is named" \
    '[ ! -e "$WORK/st-own.ran" ] && ! grep -q post-checkout < <(gitflow_hooks_status 2>&1)'
forecast "T67g forecast"
git config --unset core.hooksPath
status "T67h the same folder, not named" 0 machine-wide yes \
  "2 file(s) not ours" nothing
forecast "T67h forecast"

mkdir -p "$WORK/nowhere"
s_rc=0; s_out="$(bash "$HERE/gitflow.sh" hooks-status "$WORK/nowhere" \
    "$WORK/st-machine" 2>&1)" || s_rc=$?
is "T67i not a repository → said, rc 2, the others still done" \
    "$s_rc $(truth grep -qF "not a git repository" <<<"$s_out"
      )$(truth grep -qxF "  next     : nothing" <<<"$s_out")" "2 yy"
# the Git hooks section of doctor.sh, alone, with stand-ins for its printers
if [ -f "$HERE/../doctor.sh" ]; then
  { printf 'set -euo pipefail\nREPO=%q\n' "$HERE/.."
    printf '%s() { echo "%s $1"; }\n' pass pass warn warn info info
    sed -n '/^echo "── Git hooks ──"$/,/^echo ""$/p' "$HERE/../doctor.sh"
  } > "$WORK/doctor-hooks.sh"
  cd "$WORK/st-machine" || exit 1
  s_out="$(bash "$WORK/doctor-hooks.sh" 2>&1)"
  is "T67j doctor shows the current repository's status" \
      "$(truth grep -qF "pass hooks of this repository: nothing to do" \
          <<<"$s_out")$(truth grep -qF "runs     : machine-wide" <<<"$s_out"
        )$(truth grep -qF "gitflow.sh hooks-status <repository>" \
          <<<"$s_out")" yyy
  cd "$WORK/st-machine" || exit 1
  machine_off; s_out="$(bash "$WORK/doctor-hooks.sh" 2>&1)"; machine_on
  is "T67j without machine-wide hooks doctor says what does not run" \
      "$(truth grep -qF "inactive : $all_four" <<<"$s_out"
        )$(truth grep -qF "not covered machine-wide: $all_four" <<<"$s_out")" yy
  cd "$WORK/nowhere" || exit 1
  s_out="$(bash "$WORK/doctor-hooks.sh" 2>&1)"
  is "T67j outside a repository → said, doctor goes on" \
      "$(truth grep -qF "not in a git repository" <<<"$s_out")" y
else
  ok "T67j skipped (no doctor.sh next to the lib)"
fi
machine_off

echo "T68 — no machine-wide hooks: never activated, a value there is kept"
# side <name>: half <name> and a linked worktree at "<name> other"
side() { half "$1"
  git worktree add -q "$WORK/$1 other" -b feature/w develop; }
side fb-old; echo "# edited" >> "$WORK/fb-old other/.githooks/post-merge"
never_activated "T68a a worktree hook edited under our header → never activated"
side fb-more; extra_hook "$WORK/fb-more other/.githooks/post-checkout"
never_activated "T68b one more hook file in a worktree → never activated"
side fb-lwt; mv "$WORK/fb-lwt other/.githooks" "$WORK/fb-lwt.hooks"
ln -s "$WORK/fb-lwt.hooks" "$WORK/fb-lwt other/.githooks"
never_activated "T68c a linked .githooks in a worktree → never activated"
side fb-nodir; mv "$WORK/fb-nodir other/.githooks" "$WORK/fb-nodir.hooks"
never_activated "T68g a worktree without .githooks/ → never activated"
side fb-gone; rm -f "$WORK/fb-gone other/.githooks/pre-commit"
never_activated "T68h a worktree without its pre-commit → never activated"
side fb-noexec; chmod -x "$WORK/fb-noexec other/.githooks/pre-commit"
never_activated "T68i a pre-commit not executable → never activated"
half fb-nolist; mkdir -p "$WORK/no-list"
printf '#!/bin/sh\ncase "$*" in *"worktree list"*) exit 128 ;; esac\nexec "%s" "$@"\n' \
  "$(command -v git)" > "$WORK/no-list/git"
chmod +x "$WORK/no-list/git"
never_activated "T68j the worktree listing fails → never activated" \
  "$WORK/no-list"
half fb-source; git clone -q --bare "$WORK/fb-source" "$WORK/fb-bare.git"
git -C "$WORK/fb-bare.git" worktree add -q "$WORK/fb-bare wt" develop 2>/dev/null
cd "$WORK/fb-bare wt" || exit 1
never_activated "T68k a worktree of a bare repository → never activated"

# the value an earlier lib set is there already: kept, and said as it is
newrepo fb-kept; echo a>a; hookon; gitflow_init >/dev/null 2>&1; set_before
extra_hook .githooks/post-checkout
kept_said="git hooks: setting kept, git still runs the folder it names"
kept_said="$kept_said, 1 file(s) there are not ours"
m_rc=0; m_out="$(gitflow_install_hook 2>&1)" || m_rc=$?
is "T68d the value is kept, rc 1" "$m_rc $(local_value)" "1 .githooks"
is "T68d what still runs is said, and make link; nothing is called missing" \
    "$(truth grep -qxF "$kept_said" <<<"$m_out"
      )$(truth grep -qxF "$link_said" <<<"$m_out"
      )$(truth grep -q "do not run here" <<<"$m_out")" yyn
status "T68e hooks-status says the same" 1 "$theirs" yes \
  "up to date, 1 file(s) not ours" "$stays"
forecast "T68e forecast"
git config core.hooksPath "$WORK/elsewhere/fb-kept/.githooks"
m_rc=0; m_out="$(gitflow_install_hook 2>&1)" || m_rc=$?
is "T68f a folder that is gone: no hook said to run, all four said" \
    "$m_rc $(truth grep -qxF "git hooks: setting kept" <<<"$m_out"
      )$(said_off "$m_out")" "1 yyy"

# an older copy of ours is old, never someone else's file
kept_next="$refresh; $stays"
newrepo st-lag; echo a>a; hookon; gitflow_init >/dev/null 2>&1; set_before
echo "# older" >> .githooks/pre-commit; echo notes > .githooks/README
status "T68l an older copy of ours: old, not counted as not ours" 1 \
  "$theirs" "old: pre-commit" behind "$kept_next"
forecast "T68l forecast"
echo "# older" >> .githooks/pre-commit; extra_hook .githooks/post-checkout
status "T68m an older copy and one file of the project" 1 \
  "$theirs" "old: pre-commit" "behind, 1 file(s) not ours" "$kept_next"
forecast "T68m forecast"
# from a linked worktree, through install-hook: what runs there is said
git worktree add -q "$WORK/st-lag other" -b feature/w develop
extra_hook "$WORK/st-lag other/.githooks/post-checkout"
cd "$WORK/st-lag other" || exit 1
m_rc=0; m_out="$(gitflow_install_hook 2>&1)" || m_rc=$?
is "T68n in a worktree: setting kept, its file said" \
    "$m_rc $(local_value) $(truth grep -qxF "$kept_said" <<<"$m_out")" \
    "1 .githooks y"

echo "T70 — the setting git really uses decides"
machine_on
# planted <dir>: files of a project beside our pre-commit, each leaving a mark
planted() { local h; for h in post-checkout post-index-change \
    reference-transaction; do
    printf '#!/bin/sh\ntouch "%s"\n' "$WORK/planted.ran" > "$1/.githooks/$h"
    chmod +x "$1/.githooks/$h"
  done; rm -f "$WORK/planted.ran"; }
# released <label>: no file of the folder ran, the old setting is gone
released() { is "$1" "$(truth [ -e "$WORK/planted.ran" ])$(truth local_value)" \
    nn; }
newrepo pl-init; git symbolic-ref HEAD refs/heads/master
echo a>a; git add a; git commit -q -m a
_gitflow_write_hook .githooks >/dev/null; set_before; planted .
gitflow_init >/dev/null 2>&1
released "T70a init releases the old setting before it runs anything"
moved_repo pl-start; planted .
gitflow_start feature a >/dev/null 2>&1
released "T70b start releases it first"
moved_repo pl-fin; git config --unset core.hooksPath
gitflow_start feature b >/dev/null 2>&1; echo b>b; git add b
git commit -q -m b; set_before; planted .
gitflow_finish >/dev/null 2>&1
released "T70c finish releases it first"
moved_repo pl-del; git config --unset core.hooksPath
git branch -q feature/gone develop; set_before; planted .
gitflow_delete feature/gone >/dev/null 2>&1
released "T70d delete releases it first"
moved_repo pl-wtr; planted .
gitflow_worktree_remove "$WORK/pl-wtr wt" >/dev/null 2>&1
released "T70e worktree-remove releases it first"
moved_repo pl-dlv; planted .
gitflow_deliver 1.0 >/dev/null 2>&1
released "T70f deliver releases it first"
moved_repo pl-vnd; planted .
gitflow_init --vendor >/dev/null 2>&1
released "T70g init --vendor releases it first"
moved_repo pl-prg; planted .
_gitflow_purge_transient >/dev/null 2>&1
released "T70h purge-transient releases it first"
moved_repo pl-asm; git config --unset core.hooksPath
gitflow_start feature c >/dev/null 2>&1; echo c>c; git add c
git commit -q -m c; git checkout -q develop; set_before; planted .
GITFLOW_PURGE_TRANSIENT=1 gitflow_assemble feature/c >/dev/null 2>&1
released "T70y assemble releases it first"
moved_repo pl-inst; planted .
gitflow_install_hook >/dev/null 2>&1
released "T70i install-hook run first runs nothing of the folder"
moved_repo pl-rec; planted .
gitflow_reconcile_hooks >/dev/null 2>&1
released "T70j a session start run first runs nothing of the folder"

# a core.hooksPath from somewhere else than the repository's own file and the
# global file's own value
other="$WORK/other-hooks"; mkdir -p "$other"
held="git hooks: setting kept, the machine-wide folder is not proven to take"
held="$held over without it"
from() { echo "git hooks: core.hooksPath comes from another source ($1), left\
 alone"; }
# source_set <kind> <value> <gitdir prefix>: for the current checkout
source_set() { printf '[core]\n\thooksPath = %s\n' "$2" > "$WORK/src.cfg"
  case "$1" in
    includeif)
      printf '[core]\n\thooksPath = %s\n[includeIf "gitdir:%s/"]\n\tpath = %s\n' \
        "$MH" "$3" "$WORK/src.cfg" > "$WORK/src.global"
      export GIT_CONFIG_GLOBAL="$WORK/src.global" ;;
    include) git config include.path "$WORK/src.cfg" ;;
    worktree) git config extensions.worktreeConfig true
      git config --worktree core.hooksPath "$2" ;;
    system) machine_off; export GIT_CONFIG_SYSTEM="$WORK/src.cfg" ;;
  esac; }
source_off() { export GIT_CONFIG_SYSTEM=/dev/null; machine_on; }
source_name() { case "$1" in include*) echo "included file" ;;
  *) echo "$1" ;; esac; }
# same <listing>: y when .githooks/ is as <listing> says
same() { truth [ "$(cksum .githooks/*)" = "$1" ]; }
n=0
for kind in includeif include worktree system; do
  for at in main linked; do
    n=$((n+1)); moved_repo "src$n"
    [ "$at" = main ] || cd "$WORK/src$n wt" || exit 1
    git config --unset core.hooksPath; echo "# stale" >> .githooks/post-merge
    source_set "$kind" .githooks "$WORK/src$n"
    before="$(cksum .githooks/*)"
    s_out="$(gitflow_reconcile_hooks 2>/dev/null)"
    is "T70k ($kind, $at) session start names the source, writes nothing" \
      "$(truth grep -qxF "$(from "$(source_name "$kind")")" <<<"$s_out"
        )$(same "$before")" yy
    w_rc=0; gitflow_install_hook >/dev/null 2>&1 || w_rc=$?
    is "T70l ($kind, $at) install-hook rc 1, writes nothing" \
      "$w_rc $(same "$before")" "1 y"
    w_rc=0; s_out="$(gitflow_hooks_status 2>&1)" || w_rc=$?
    is "T70m ($kind, $at) hooks-status has something to say" \
      "$w_rc $(truth grep -qxF "  next     : nothing" <<<"$s_out")" "1 n"
    source_off
    n=$((n+1)); moved_repo "src$n"
    [ "$at" = main ] || cd "$WORK/src$n wt" || exit 1
    source_set "$kind" "$other" "$WORK/src$n"
    gitflow_reconcile_hooks >/dev/null 2>&1
    is "T70n ($kind, $at) the old setting stays" "$(local_value)" .githooks
    source_off
  done
done
# the other source serves the linked worktree only, asked from the main one
for kind in includeif worktree; do
  moved_repo "far-$kind"; cd "$WORK/far-$kind wt" || exit 1
  source_set "$kind" "$other" "$WORK/far-$kind/.git/worktrees"
  cd "$WORK/far-$kind" || exit 1
  kept "T70o ($kind) linked worktree only: kept, said" "$held"
  source_off
done
moved_repo src-if; source_set includeif "$other" "$WORK/src-if"
kept "T70p an included folder would take over: kept, said" "$held"
status "T70p hooks-status says the same" 1 "$theirs" yes "up to date" \
  "setting kept, the machine-wide folder would not take over"
forecast "T70p forecast"
source_off
moved_repo src-cmd
s_out="$(GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.hooksPath \
  GIT_CONFIG_VALUE_0="$other" gitflow_reconcile_hooks 2>/dev/null)"
is "T70q a value from the environment: named, the old setting stays" \
  "$(truth grep -qxF "$(from command)" <<<"$s_out") $(local_value)" \
  "y .githooks"
moved_repo src-oldgit; mkdir -p "$WORK/old-git"
printf '#!/bin/sh\ncase "$*" in *--show-scope*) exit 129 ;; esac\nexec "%s" "$@"\n' \
  "$(command -v git)" > "$WORK/old-git/git"
chmod +x "$WORK/old-git/git"
s_out="$(PATH="$WORK/old-git:$PATH" gitflow_reconcile_hooks 2>/dev/null)"
is "T70r a git that cannot tell the source: kept, said" \
  "$s_out $(local_value)" "$held .githooks"

moved_repo src-nolist
is "T70s without a worktree listing the value does not read as ours" \
  "$(PATH="$WORK/no-list:$PATH" _gitflow_hooks_case "$PWD")" custom
PATH="$WORK/no-list:$PATH" gitflow_reconcile_hooks >/dev/null 2>&1
is "T70s a failed worktree listing: not ours, kept" "$(local_value)" .githooks
git config core.hooksPath "$WORK/elsewhere/src-nolist/.githooks"
is "T70s the same for a folder that is gone" \
  "$(PATH="$WORK/no-list:$PATH" _gitflow_hooks_case "$PWD")" custom
PATH="$WORK/no-list:$PATH" gitflow_reconcile_hooks >/dev/null 2>&1
is "T70s the same with a folder that is gone" "$(local_value)" \
  "$WORK/elsewhere/src-nolist/.githooks"

moved_repo src-lock; : > .git/config.lock
s_out="$(gitflow_reconcile_hooks 2>/dev/null)"
stuck="git hooks: the local setting could not be removed"
is "T70t a removal that fails is said" \
  "$(truth grep -qxF "$stuck" <<<"$s_out") $(local_value)" "y .githooks"
w_rc=0; gitflow_start feature t >/dev/null 2>&1 || w_rc=$?
is "T70t start stops there" \
  "$w_rc $(truth git rev-parse -q --verify refs/heads/feature/t)" "1 n"
rm -f .git/config.lock

newrepo src-rel; echo a>a; _gitflow_write_hook .githooks >/dev/null
git config --unset core.hooksPath
printf '[core]\n\thooksPath = .githooks\n' > "$WORK/rel.global"
export GIT_CONFIG_GLOBAL="$WORK/rel.global"
s_out="$(gitflow_hooks_status 2>&1)"
is "T70u a relative global value is never called machine-wide" \
  "$(truth grep -qF "runs     : machine-wide" <<<"$s_out")" n
machine_on

newrepo src-doc; git config --unset core.hooksPath
source_set worktree "$other"
s_out="$(bash "$WORK/doctor-hooks.sh" 2>&1)"
is "T70v doctor gives no pass to a folder from another source" \
  "$(truth grep -qF "pass hooks of this repository" <<<"$s_out")" n

# nowhere to write: refused before anything is written
git init -q --bare "$WORK/init-bare.git"
newrepo init-dotgit
for d in "$WORK/init-bare.git" "$WORK/init-dotgit/.git"; do
  cd "$d" || exit 1
  git config user.email t@t; git config user.name t
  w_rc=0; w_out="$(gitflow_init 2>&1)" || w_rc=$?
  is "T70w init in ${d##*/}: refused, nothing written" \
    "$w_rc $(truth grep -qF "no work tree here" <<<"$w_out"
      )$(truth [ -e .gitignore ])" "1 yn"
done
newrepo ignore-rec; echo keep > "$WORK/linked-rec"
ln -s "$WORK/linked-rec" .gitignore
w_rc=0; gitflow_reconcile_gitignore >/dev/null 2>&1 || w_rc=$?
is "T70x reconcile refuses a linked .gitignore" \
  "$w_rc $(cat "$WORK/linked-rec")" "1 keep"
machine_off

echo "T69 — provider keys refused at commit, the value never shown"
_gitflow_emit_hook pre-commit > "$WORK/key-hook"
# key-shaped values are built here, none is written in this file
body=abcDE12345; body="$body$body$body$body"
key="sk-$(printf ant)-api03-$body"
filler=xxxxxxxxxxxxxxxxxxxx
# staged <file> <line>: write and stage it
staged() { printf '%s\n' "$2" > "$1"; git add -- "$1"; }
keyrun() { k_rc=0; k_out="$("$HOOKSH" "$WORK/key-hook" 2>&1)" || k_rc=$?; }
# refused <label> <text naming the file>
refused() { keyrun
  is "$1" \
      "$k_rc $(truth grep -qF "provider key" <<<"$k_out"
        )$(truth grep -qF "$2" <<<"$k_out"
        )$(truth grep -qF "$body" <<<"$k_out")" "1 yyn"; }
passes() { keyrun
  is "$1" "$k_rc $(truth grep -q BLOCKED <<<"$k_out")" "0 n"; }
newrepo keys
staged conf.txt "token=$key"
refused "T69a the first commit of a repository" "a/conf.txt b/conf.txt"
git rm -qf --cached conf.txt; echo a > a; git add a; git commit -q -m a
for br in main feature/k; do
  git checkout -q -B "$br"
  staged conf.txt "token=$key"
  refused "T69b on $br" "a/conf.txt b/conf.txt"
  git rm -qf conf.txt
done
staged conf.txt "token=${key%?}"; passes "T69c 39 characters pass"
staged conf.txt "token=sk-$(printf ant)-api03-$filler$filler"
passes "T69d a long filler passes"
staged conf.txt "token=$key"; git commit -q -m conf
staged conf.txt "token=from-the-environment"
passes "T69e removing a key passes"
git commit -q -m gone
odd="o'dd name é.txt"; staged "$odd" "token=$key"
refused "T69f an odd file name" "dd name"
git rm -qf -- "$odd"
staged conf.txt "token=$key"
mkdir -p "$WORK/no-gitleaks"
for t in git sh sed grep; do
  ln -s "$(command -v "$t")" "$WORK/no-gitleaks/$t"
done
g_rc=0
g_out="$(PATH="$WORK/no-gitleaks" "$(command -v sh)" "$WORK/key-hook" 2>&1)" \
  || g_rc=$?
is "T69g refused without gitleaks" \
    "$g_rc $(PATH="$WORK/no-gitleaks" truth command -v gitleaks
      )$(truth grep -qF "provider key" <<<"$g_out")" "1 ny"
mkdir -p "$WORK/no-diff"
printf '#!/bin/sh\ncase "$*" in *" -U0 "*) exit 128 ;; esac\nexec "%s" "$@"\n' \
  "$(command -v git)" > "$WORK/no-diff/git"
chmod +x "$WORK/no-diff/git"
g_rc=0
g_out="$(PATH="$WORK/no-diff:$PATH" "$HOOKSH" "$WORK/key-hook" 2>&1)" || g_rc=$?
is "T69h an unreadable diff is refused" \
    "$g_rc $(truth grep -qF "cannot read the staged changes: BLOCKED" \
        <<<"$g_out")" "1 y"
git rev-parse HEAD > "$(git rev-parse --git-dir)/MERGE_HEAD"
passes "T69i a merge is not read"
rm -f "$(git rev-parse --git-dir)/MERGE_HEAD"

echo
echo "==== RESULT: $PASS passed, $FAIL failed ===="
[ "$FAIL" -eq 0 ]
