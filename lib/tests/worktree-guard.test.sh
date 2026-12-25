#!/usr/bin/env bash
# lib/tests/worktree-guard.test.sh
# hooks/worktree-guard.sh: during an orchestration, a sub-agent is refused the
# git calls that change what the worktrees share (A) or another checkout of
# the same repository (B); silent everywhere else. The refused commands are
# only text given to the hook, none is run. Also locks the settings wiring.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
H="$ROOT/hooks/worktree-guard.sh"
WORK=$(mktemp -d) || exit 1
trap 'rm -rf "$WORK"' EXIT
WORK=$(cd "$WORK" && pwd -P)
export GITFLOW_NO_PUSH=1
pass=0; fail=0
check() { if [ "$2" = "$3" ]; then pass=$((pass+1)); else fail=$((fail+1));
  printf 'FAIL %s: got[%s] want[%s]\n' "$1" "$2" "$3"; fi; }

# ── fixtures: a claimed repository with two worktrees, and two others ──
new_repo() { # new_repo <folder>
  git init -q -b develop "$1"
  git -C "$1" -c user.name=t -c user.email=t@t.invalid \
    commit -q --allow-empty -m init
}
M="$WORK/app"; A="$M/.claude/worktrees/a"; B="$M/.claude/worktrees/b"
FREE="$WORK/free"; FA="$FREE/.claude/worktrees/a"; T="$WORK/throwaway"
SP="$WORK/with space"; SA="$SP/.claude/worktrees/a"
for r in "$M" "$FREE" "$T" "$SP"; do new_repo "$r"; done
git -C "$M" worktree add -q -b wa "$A"
git -C "$M" worktree add -q -b wb "$B"
git -C "$FREE" worktree add -q -b wa "$FA"
git -C "$SP" worktree add -q -b wa "$SA"
mkdir -p "$A/sub"
: > "$M/.git/claude-orchestration.lock"
: > "$SP/.git/claude-orchestration.lock"

OUT=""; RC=0; AGENT=a1; TOOL=Bash
run() { # run <cwd> <cmd>
  OUT=$(printf '%s' "$2" | jq -Rs --arg c "$1" --arg a "$AGENT" \
    --arg t "$TOOL" '{tool_name:$t,cwd:$c,tool_input:{command:.}}
      + (if $a == "" then {} else {agent_id:$a} end)' \
    | bash "$H" 2>/dev/null); RC=$?
}
decision() { printf '%s' "$OUT" \
  | jq -r '.hookSpecificOutput.permissionDecision // "none"' 2>/dev/null; }
deny() { run "$1" "$2"; check "deny[${1#"$WORK"/}][$2]" \
  "$RC $(decision)" "0 deny"; }
allow() { run "$1" "$2"; check "allow[${1#"$WORK"/}][$2]" \
  "$RC [$OUT]" "0 []"; }
denyl() { local l; while IFS= read -r l; do deny "$1" "$l"; done; }
allowl() { local l; while IFS= read -r l; do allow "$1" "$l"; done; }

# ── A: shared state, from the agent's own worktree ──
denyl "$A" <<'EOF'
git stash
git stash push -u -m x
git stash pop
git stash apply
git stash drop
git stash clear
git worktree add ../x
git worktree remove ../b
git worktree prune
git branch -d wb
git branch -D wb
git branch --delete wb
git branch -f wb HEAD
git branch --force wb HEAD
git branch -m wb wc
git branch -M wb wc
git branch --move wb wc
git branch -c wb wc
git branch -C wb wc
git branch -rd origin/wb
git update-ref refs/heads/wb HEAD
git symbolic-ref -d HEAD
git symbolic-ref HEAD refs/heads/wb
git checkout -B wb
git switch -C wb
git switch --force-create wb
git switch --ignore-other-worktrees wb
git checkout --ignore-other-worktrees wb
git tag -d v1
git tag --delete v1
git tag -f v1
git tag --force v1
git rebase --update-refs develop
git fetch origin develop:develop
git fetch . wb:wa
git pull origin develop:develop
git pull --rebase origin wb:develop
git push origin HEAD:develop
git push origin :wb
git push origin +wa
git push origin 'HEAD:develop'
git push --delete origin wb
git push -d origin wb
git push --force
git push -f
git push -uf origin wa
git push --force-with-lease
git push --force-with-lease=wa origin wa
git push --mirror
git push --prune origin
git config user.name x
git config --global user.name x
git config --unset user.name
git config --add a.b c
git config set a.b c
git remote add o2 https://example.invalid/x
git remote remove origin
git remote rm origin
git remote rename origin o
git remote set-url origin https://example.invalid/x
git remote set-head origin -a
git remote prune origin
git gc
git prune
git reflog expire --all
git reflog delete HEAD@{0}
git pack-refs --all
EOF

# ── A: around the call ──
denyl "$A" <<'EOF'
npm test && git stash
npm test; git stash
npm test || git stash
(git stash)
npm test | git stash
LC_ALL=C git stash
command git stash
rtk git stash
/usr/bin/git stash
git -c a.b=c stash
git --no-pager stash
git stash >/dev/null 2>&1
if true; then git stash; fi
EOF
deny "$A" 'npm test
git stash'
deny "$A" 'git \
  stash'
deny "$A/sub" 'git stash'

# ── A: aimed at a worktree from elsewhere ──
deny "$M" "cd $A && git stash"
deny "$M" "cd '$A' && git stash"
deny "$M" "cd \"$A\" && git stash"
deny "$M" "cd .claude/worktrees/a && git stash"
deny "$M" "cd -- .claude/worktrees/a; git stash"
deny "$M" "git -C $A stash"
deny "$M" "git -C \"$A\" branch -D wb"
deny "$M" "git -C .claude/worktrees -C a stash"
deny "$A" "cd $M && git stash"
deny "$A" "git -C $M branch -D wb"
deny "$M" "cd \"$SA\" && git stash"
deny "$SA" 'git stash'

# ── B: another checkout of the same repository, from a worktree ──
while IFS= read -r l; do
  deny "$A" "git -C $M $l"
  deny "$A" "cd $B && git $l"
done <<'EOF'
add x
commit -m x
restore x
reset HEAD~1
checkout wb
switch wb
clean -n
rm x
mv x y
merge wb
rebase wb
cherry-pick wb
revert HEAD
am x.patch
apply x.patch
pull
EOF
deny "$A" "cd ../b && git add x"
deny "$A" "cd \"$M\" && git checkout wb"
deny "$A/sub" "git -C $M add x"

# ── A: what a prune, an upstream or an object rewrite takes from others ──
denyl "$A" <<'EOF'
git fetch --prune
git fetch -p
git fetch -qp origin
git fetch --prune-tags origin
git fetch -P origin
git pull --prune
git pull -p origin wa
git remote update --prune
git remote update -p
git remote -v update -p origin
git remote set-branches origin wa
git branch --unset-upstream wb
git branch -u origin/wa wb
git branch -uorigin/wa wb
git branch --set-upstream-to origin/wa wb
git branch --set-upstream-to=origin/wa wb
git replace HEAD HEAD~1
git replace -d HEAD
git repack -ad
git maintenance run
git maintenance start
git notes add -m x
git notes append -m x
git notes copy HEAD~1 HEAD
git notes edit
git notes merge other
git notes remove HEAD
git notes prune
git notes --ref x add -m y
EOF
deny "$M" "git -C $A branch -u origin/wa wb"
allowl "$A" <<'EOF'
git pull --rebase
git pull -Xpatience origin wa
git fetch
git fetch origin wb
git push -u origin wa
git remote update
git branch -u origin/wa
git branch -u origin/wa wa
git branch --set-upstream-to origin/wa
git branch --set-upstream-to=origin/wa wa
git branch --unset-upstream
git branch --unset-upstream wa
git replace -l
git replace --list
git notes
git notes list
git notes show HEAD
git notes --ref x list
EOF

# ── the neighbours that must pass, from the agent's own worktree ──
allowl "$A" <<'EOF'
git status
git stash list
git stash show
git stash create
git worktree list
git branch
git branch -a
git branch -vv
git branch new
git branch --show-current
git branch --contains HEAD
git branch --merged develop
git switch wa
git switch -c x
git switch --detach
git checkout -b x
git checkout -- file
git checkout wa
git symbolic-ref HEAD
git symbolic-ref --short HEAD
git tag
git tag -l
git tag v1
git config --get user.name
git config user.name
git config get user.name
git config --list
git config -l
git config --worktree a.b c
git fetch
git fetch -q origin
git fetch origin develop
git fetch https://example.invalid/x develop
git pull
git pull origin develop
git push
git push -q origin HEAD
git push -u origin wa
git push -o ci.skip origin wa
git remote
git remote -v
git remote show origin
git remote get-url origin
git reflog
git reflog show wa
git add x
git commit -m "explain git stash"
git commit -m "a; git stash"
git commit -qm 'git branch -D x'
git restore x
git reset HEAD~1
git merge develop
git merge --no-ff wb
git rebase develop
git cherry-pick wb
git diff develop...HEAD
git show develop:x
grep "git stash" file
grep -n 'git branch -D' file
echo 'git branch -D x'
echo git stash
cat .gitignore
ls # git stash
bash ~/.claude/lib/gitflow.sh start feature x --at 1234567
EOF
allow "$A" "cd $A && git add x"
allow "$A" "cd sub && git add x"
allow "$A" "git -C $A commit -m x"
allow "$A" "git -C $M status"
allow "$A" "git -C $M log --oneline"
allow "$A" "cd $B && git diff"

# ── silence: conditions not met ──
allow "$M" 'git stash'
allow "$M" 'git checkout wb'
allow "$T" 'git stash'
allow "$A" "cd $T && git stash"
allow "$A" "cd $T && git config user.name x"
allow "$A" "git -C $T branch -D x"
allow "$A" "git -C $T add x"
allow "$FA" 'git stash'
allow "$FA" "git -C $FREE add x"
allow "$A" 'npm test'
AGENT=""
allow "$A" 'git stash'
allow "$A" "git -C $M checkout wb"
AGENT=a1
TOOL=Monitor
deny "$A" 'git stash'
allow "$A" 'git status'
TOOL=Read
allow "$A" 'git stash'
TOOL=Bash

# ── a redirection glued to a word, or before the subcommand ──
deny "$A" 'git stash>/dev/null'
deny "$A" 'git stash>>log'
deny "$A" 'git 2>/dev/null stash'
deny "$A" 'git > log stash'
deny "$A" '2>/dev/null git stash'
deny "$A" '> log git stash'
allow "$A" '2>/dev/null git status'
deny "$A" 'git branch -D x>/dev/null'
allow "$A" 'git stash list>/dev/null'
allow "$A" 'git status>/dev/null'
for c in '2>&1 git stash' '>&2 git stash' 'git 2>&1 stash' \
         'git &>/dev/null stash' 'git stash &>/dev/null' 'git stash>&2' \
         'git status & git stash' 'git status 2>&1 && git stash'; do
  deny "$A" "$c"
done
for c in 'git status 2>&1' 'git log &>/dev/null' '2>&1 git diff'; do
  allow "$A" "$c"
done
allow "$A" 'git log 2>/dev/null'
# an escaped < or > is a character: the & after it ends the command
deny "$A" 'echo a\>& git stash'
deny "$A" 'git log --format=%an\<%ae\>& git stash'
allow "$A" 'git log --format="<%ae>" 2>&1'
# a redirection glued to a cd path does not hide the change of folder
deny "$A" 'cd ../../..>&2 && git add x'
deny "$A" 'cd ../../..>/dev/null && git add x'
# every form of the operator, glued or not, leaves the words around it whole
denyl "$A" <<'EOF'
git -C ../../..>/dev/null stash
git>/dev/null stash
cd 2>/dev/null ../../..&&git stash
cd >/dev/null ../../.. && git add x
git -C ../../..>/dev/null add x
>|/dev/null git stash
10>/dev/null git stash
<> /dev/null git stash
{fd}>/dev/null git stash
git stash>&2
git stash 2>&1|cat
EOF
mkdir -p "$A/x>y"
deny "$A" 'cd "x>y" && git stash'
deny "$A" 'cd x\>y && git stash'
allowl "$A" <<'EOF'
git log >out 2>&1
git diff >&2
git log --format="%an>x" 2>&1
git config user.name 0<& 3
git show HEAD:a <&3
echo a >& git stash
EOF

# ── history rewritten for every branch ──
deny "$A" 'git filter-branch --all'
deny "$A" 'git -C . filter-branch -f HEAD'
deny "$A" 'git filter-repo --path src'

# ── MISSES written in the header: known, not covered ──
allow "$A" 'bash -c "git stash"'
# shellcheck disable=SC2016  # text given to the hook, never expanded here
allow "$A" 'x="git stash"; $x'
# shellcheck disable=SC2016  # text given to the hook, never expanded here
allow "$A" 'echo "$(git stash)"'
allow "$A" "xargs git stash"
allow "$A" "cd /nonexistent; git stash"
# shellcheck disable=SC2016  # text given to the hook, never expanded here
allow "$A" 'cd "$d" && git add x'
allow "$M" 'git stash'

# ── a claim left by a dead session: inactive only when that is certain ──
LOCK="$M/.git/claude-orchestration.lock"
record() { # record <pid> <host>: the lines orchestration.sh publishes
  printf 'pid=%s\nidentity=ticks:1\nhost=%s\nsession=s\ndate=%s\n' \
    "$1" "$2" '2026-01-01 00:00' > "$LOCK"
}
sleep 0 & GONE=$!; wait "$GONE"
record "$GONE" "$(uname -n)"; allow "$A" 'git stash'
record "$GONE" ''; allow "$A" 'git stash'
record "$GONE" elsewhere.invalid; deny "$A" 'git stash'
record "$$" "$(uname -n)"; deny "$A" 'git stash'
record 1 "$(uname -n)"; deny "$A" 'git stash'   # another user's process
record '' "$(uname -n)"; deny "$A" 'git stash'
record 'x1' "$(uname -n)"; deny "$A" 'git stash'
: > "$LOCK"; deny "$A" 'git stash'

# ── plumbing ──
run "$A" 'git stash'
check deny-shape "$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput
  | .hookEventName + " " + .permissionDecision')" "PreToolUse deny"
r=$(printf '%s' "$OUT" \
  | jq -r '.hookSpecificOutput.permissionDecisionReason')
check reason-instead "$(printf '%s' "$r" | grep -c 'git show <commit>')" 1
check reason-report "$(printf '%s' "$r" | grep -c 'never work around')" 1
run "$A" 'git branch -D secretname'
check reason-no-echo "$(printf '%s' "$OUT" | grep -c secretname)" 0
BASH_BIN=$(command -v bash)
mkdir -p "$WORK/shim"
ln -s "$(command -v cat)" "$WORK/shim/cat"
err=$(printf '{"agent_id":"a","cwd":"%s","tool_name":"Bash",%s}' "$A" \
  '"tool_input":{"command":"git stash"}' \
  | PATH="$WORK/shim" "$BASH_BIN" "$H" 2>&1 >"$WORK/o"); rc=$?
check nojq "$rc [$(cat "$WORK/o")] [$err]" \
  "0 [] [worktree-guard: jq missing, guard inactive]"
out=$(printf 'not json git "agent_id"' | bash "$H" 2>/dev/null)
check badjson "$? [$out]" "0 []"
out=$(printf '{}' | bash "$H" 2>/dev/null); check nocmd "$? [$out]" "0 []"
check syntax "$(bash -n "$H" 2>&1; echo $?)" 0
check untouched "$(git -C "$M" branch --format='%(refname:short)' \
  | tr '\n' ' ')$(git -C "$M" stash list)" "develop wa wb "

# ── wiring (last): settings.json carries the entry ──
check wiring-entry "$(jq -e '[.hooks.PreToolUse[]
  | select(.matcher=="Bash|Monitor")
  | .hooks[] | select(.command=="bash ~/.claude/hooks/worktree-guard.sh"
      and .timeout==10)] | length==1' "$ROOT/settings.json" 2>&1)" true

printf 'PASS=%s FAIL=%s\n' "$pass" "$fail"; [ "$fail" -eq 0 ]
