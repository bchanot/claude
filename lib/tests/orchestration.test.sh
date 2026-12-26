#!/usr/bin/env bash
# lib/tests/orchestration.test.sh — lib/orchestration.sh: preflight, claim,
# worktrees, check, snapshot, hold, banner. Every repo is a throwaway under
# $WORK (`make test` hides the global git config, core.hooksPath is pinned per
# repo); the only remote is a bare repo of the fixture.
# The stubs and fixtures are written literally, expansions included.
# shellcheck disable=SC2016
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
LIB="$ROOT/lib/orchestration.sh"
WORK="$(mktemp -d)" || exit 1
WORK="$(cd "$WORK" && pwd -P)"
PIDS=""
trap '[ -z "$PIDS" ] || kill $PIDS 2>/dev/null; rm -rf "$WORK"' EXIT
export GIT_CEILING_DIRECTORIES="$WORK"
# fixture workflows: the real skills move, these do not
export ORCH_SKILLS="$WORK/skills"
# skill <name> <heading>...
skill() {
  mkdir -p "$ORCH_SKILLS/$1"
  local f="$ORCH_SKILLS/$1/SKILL.md"; shift
  printf '%s\n' "$@" > "$f"
}
skill tiny '## STEP 1 — DO'
skill gated '## STEP 1 — BUILD' 'GATE 0, GATE 1, security-auditor, SMOKE' \
  '## STEP 2: ASK' 'requesting-code-review'
skill two '## STEP 1 — ONE' '## STEP 2 — TWO'
pass=0; fail=0

check() {
  if [ "$2" = 1 ]; then pass=$((pass+1)); echo "PASS $1"
  else
    fail=$((fail+1)); echo "FAIL $1"
    printf '  rc=%s out:\n%s\n' "${rc:-}" "${out:-}" | tail -8
  fi
}
yes_if() { if "$@" >/dev/null 2>&1; then echo 1; else echo 0; fi; }
# want <name> <rc> <substring>: judges the last run
want() {
  local ok=0
  [ "$rc" = "$2" ] && case "$out" in *"$3"*) ok=1 ;; esac
  check "$1" "$ok"
}
lacks() {
  local ok=1
  case "$out" in *"$2"*) ok=0 ;; esac
  check "$1" "$ok"
}
# run <dir> <args>...: the CLI from <dir> → $out $rc
run() {
  local d="$1"; shift
  out="$(cd "$d" && bash "$LIB" "$@" 2>&1)"; rc=$?
}
spawn() { sleep 300 >/dev/null 2>&1 & PID=$!; PIDS="$PIDS $PID"; }
ticks() { sed 's/.*) //' "/proc/$1/stat" | awk '{print $20}'; }

mk_repo() {
  local d="$WORK/$1"
  git init -q -b main "$d"
  git -C "$d" config user.email t@t
  git -C "$d" config user.name t
  git -C "$d" config core.hooksPath /dev/null
  printf 'one\n' > "$d/a.txt"; printf 'two\n' > "$d/b.txt"
  git -C "$d" add -A
  git -C "$d" commit -q -m base
  printf '.claude/worktrees/\n.claude/tasks/orchestration.md\n' \
    >> "$d/.git/info/exclude"
  git -C "$d" checkout -q -b develop
  echo "$d"
}
sha() { git -C "$1" rev-parse "$2"; }
save() { git -C "$1" add -A; git -C "$1" commit -q -m "${2:-change}"; }
# lot_tree <repo> <branch> → a linked worktree on a new branch from develop
lot_tree() {
  local p="$1/.claude/worktrees/${2##*/}"
  git -C "$1" worktree add -q -b "$2" "$p" develop
  echo "$p"
}
state() {
  mkdir -p "$1/.claude/tasks"
  {
    printf '# ORCHESTRATION: x\n- status: %s\n' "${STATUS:-active}"
    printf -- '- updated: %s\n- goal: SECRET-GOAL\n\n' \
      "${UPDATED:-2026-12-24 15:00}"
    printf '## STEPS\n'
    for i in 1 2 3 4 5 6 7 8 9; do
      printf -- '- L%s tiny/1 DO: done x\n' "$i"
    done
    printf '\n## LOTS\n'
    printf '| lot | workflow | goal | state | after | branch | start |'
    printf ' commit | worktree | agent | checks | next |\n'
    printf '|---|---|---|---|---|---|---|---|---|---|---|---|\n'
  } > "$1/.claude/tasks/orchestration.md"
}
# row <repo> <lot> <state> <branch> <start|-> [commit] ; $WT = worktree cell,
# $WF = workflow cell, $CK = checks cell, $AG = agent cell
row() {
  printf '| %s | %s | g | %s | - | %s | %s | %s | %s | %s | %s | - |\n' \
    "$2" "${WF:-tiny}" "$3" "$4" "$5" "${6:--}" "${WT:--}" "${AG:--}" \
    "${CK:--}" >> "$1/.claude/tasks/orchestration.md"
}
# note <repo> <ledger line>... ; after the last row
note() {
  local f="$1/.claude/tasks/orchestration.md"; shift
  { printf '\n## STEPS\n'; printf -- '- %s\n' "$@"; } >> "$f"
}
lock_file() { echo "$1/.git/claude-orchestration.lock"; }
record() {
  printf 'pid=%s\nidentity=%s\nsession=s\ndate=2026-01-01 00:00\n' "$2" "$3" \
    > "$(lock_file "$1")"
}

# ── dispatch ──────────────────────────────────────────────────────────────
d="$(mk_repo cli)"
run "$d"; want usage-none 2 usage
run "$d" nope; want usage-unknown 2 usage
run "$d" snapshot; want usage-snapshot-args 2 usage

# ── preflight ─────────────────────────────────────────────────────────────
export CLAUDE_PID=$$
# every tool answers, whatever the machine lacks
# shellcheck source=lib/tests/tools-stub.sh disable=SC1091
. "$ROOT/lib/tests/tools-stub.sh" || exit 1
tools_stub "$WORK/tools"; PATH="$PATH:$WORK/tools"
d="$(mk_repo pre)"
run "$d" preflight; want preflight-clean 0 "OK "
lacks preflight-no-stop "STOP "
lacks preflight-no-warn "WARN "
want preflight-push 0 "INFO push"
want preflight-machine 0 "cores"
want preflight-state 0 "INFO state"

# beside a tools.sh that has something to say, then one that is broken, then
# none: a warning at most, never a stop
mkdir "$WORK/lib"
for f in "$ROOT"/lib/*; do
  [ "${f##*/}" = tools.sh ] || ln -s "$f" "$WORK/lib/"
done
cp "$LIB" "$WORK/lib.orchestration"; rm "$WORK/lib/orchestration.sh"
mv "$WORK/lib.orchestration" "$WORK/lib/orchestration.sh"
pre_tools() {
  out="$(cd "$d" && bash "$WORK/lib/orchestration.sh" preflight 2>&1)"; rc=$?
}
echo 'echo "tools: $1 in $PWD → make doctor"' > "$WORK/lib/tools.sh"
pre_tools; want preflight-tools 0 "WARN tools: problems in $d → make doctor"
lacks preflight-tools-no-stop "STOP "
echo 'exit 2' > "$WORK/lib/tools.sh"
pre_tools; want preflight-tools-broken 0 "OK "
rm "$WORK/lib/tools.sh"
pre_tools; want preflight-no-tools 0 "OK "
lacks preflight-no-tools-mute "WARN "

mkdir -p "$WORK/plain"
run "$WORK/plain" preflight; want stop-not-repo 2 "STOP repo"

d="$(mk_repo nodev)"; git -C "$d" checkout -q main
git -C "$d" update-ref refs/heads/other develop
git -C "$d" symbolic-ref HEAD refs/heads/other
git -C "$d" update-ref -d refs/heads/develop
run "$d" preflight; want stop-no-develop 2 "STOP develop"

d="$(mk_repo vendor)"; git -C "$d" branch alphalink/latest
run "$d" preflight; want stop-vendor 2 "STOP model"

d="$(mk_repo linked)"; w="$(lot_tree "$d" feature/x)"
run "$w" preflight; want warn-linked 0 "WARN worktree: called from a linked\
 worktree: absolute paths under $d only, and no merge series from here"
lacks warn-linked-no-stop "STOP "
ln -s "$d" "$WORK/linked-link"
run "$WORK/linked-link/.claude/worktrees/x" preflight
want warn-linked-real-root 0 "paths under $d only"
git -C "$d" checkout -q -b feature/off
run "$w" preflight; want linked-other-stop 2 "STOP main"

d="$(mk_repo offdev)"; git -C "$d" checkout -q -b feature/y
run "$d" preflight; want stop-main-branch 2 "STOP main"

d="$(mk_repo oper)"
git -C "$d" checkout -q -b feature/c; echo c > "$d/a.txt"; save "$d"
git -C "$d" checkout -q develop; echo d > "$d/a.txt"; save "$d"
git -C "$d" merge -q feature/c >/dev/null 2>&1
run "$d" preflight; want stop-operation 2 "STOP operation"

d="$(mk_repo oldgit)"; mkdir -p "$WORK/stub"
real="$(command -v git)"
{
  printf '#!/usr/bin/env bash\n'
  printf 'for a in "$@"; do [ "$a" = merge-tree ] && exit 129; done\n'
  printf 'exec "%s" "$@"\n' "$real"
} > "$WORK/stub/git"
chmod +x "$WORK/stub/git"
out="$(cd "$d" && PATH="$WORK/stub:$PATH" bash "$LIB" preflight 2>&1)"; rc=$?
want stop-old-git 2 "STOP merge-tree"

d="$(mk_repo held)"; spawn
record "$d" "$PID" "ticks:$(ticks "$PID")"
run "$d" preflight; want stop-claim 2 "STOP claim"

d="$(mk_repo warns)"
echo x > "$d/loose.txt"
mkdir -p "$d/.claude/tasks"; echo t > "$d/.claude/tasks/TODO.md"
run "$d" preflight; want warn-uncommitted 0 "WARN uncommitted: 1 file"
want warn-uncommitted-name 0 loose.txt

d="$(mk_repo docker)"
printf 'FROM x\n' > "$d/Dockerfile"
{
  printf 'name: fixed\nservices:\n  web:\n    container_name: web-CONTENT\n'
  printf '    ports:\n      - "8080:80"\n'
} > "$d/docker-compose.yml"
save "$d"
run "$d" preflight; want warn-dockerignore 0 "WARN dockerignore"
want warn-container 0 "container_name"
want warn-compose-name 0 "top-level name"
want warn-port 0 "literal host port"
lacks warn-no-content "web-CONTENT"
printf '.claude\n' > "$d/.dockerignore"
printf 'services:\n  web:\n    ports:\n      - "${PORT}:80"\n' \
  > "$d/docker-compose.yml"
save "$d"
run "$d" preflight
lacks dockerignore-ok "WARN dockerignore"
lacks compose-variable-port "WARN compose"

d="$(mk_repo incl)"
printf '.env\n*.sqlite\nnode_modules\n' > "$d/.worktreeinclude"
printf 'K=DUMMY-VALUE\n' > "$d/.env"
printf '.env\n' > "$d/.gitignore"; save "$d"
run "$d" preflight; want warn-include 0 "WARN worktreeinclude"
want warn-include-names 0 "*.sqlite"
lacks warn-include-content "DUMMY-VALUE"
lacks warn-include-benign "node_modules"

d="$(mk_repo diverge)"
git -C "$d" update-ref refs/remotes/origin/develop develop
echo z > "$d/a.txt"; save "$d"
run "$d" preflight; want warn-ahead 0 "WARN origin: develop is 1 ahead"
git -C "$d" update-ref refs/remotes/origin/develop develop
git -C "$d" checkout -q -B develop develop~1
run "$d" preflight; want warn-behind 0 "1 behind"

# ── claim / unclaim ───────────────────────────────────────────────────────
d="$(mk_repo claim)"; l="$(lock_file "$d")"
: > "$d/.git/info/exclude"
spawn; A=$PID; spawn; B=$PID
CLAUDE_PID=$A run "$d" claim; want claim-new 0 claimed
check claim-record "$(yes_if grep -qx "pid=$A" "$l")"
check claim-host "$(yes_if grep -qx "host=$(uname -n)" "$l")"
check claim-identity "$(yes_if grep -qx "identity=ticks:$(ticks "$A")" "$l")"
ex="$d/.git/info/exclude"
check claim-excl-tree "$(yes_if grep -qxF '.claude/worktrees/' "$ex")"
check claim-excl-state \
  "$(yes_if grep -qxF '.claude/tasks/orchestration.md' "$ex")"
CLAUDE_PID=$A run "$d" claim; want claim-renew 0 renewed
n="$(grep -cxF '.claude/worktrees/' "$ex")"
check claim-excl-once "$([ "$n" = 1 ] && echo 1)"
CLAUDE_PID=$B run "$d" claim; want claim-other-live 3 "$A"
want claim-other-date 3 "since 20"
CLAUDE_PID=$B run "$d" unclaim; want unclaim-other 3 "$A"
CLAUDE_PID=$A run "$d" unclaim; want unclaim-own 0 released
check unclaim-gone "$([ ! -e "$l" ] && echo 1)"

record "$d" 999999999 ticks:1
CLAUDE_PID=$B run "$d" claim; want claim-dead 0 claimed
check claim-dead-record "$(yes_if grep -qx "pid=$B" "$l")"
record "$d" "$A" ticks:1
CLAUDE_PID=$B run "$d" claim; want claim-recycled 0 claimed
record "$d" 999999999 ticks:1
CLAUDE_PID=$B run "$d" unclaim; want unclaim-dead 0 released
: > "$l"
CLAUDE_PID=$B run "$d" claim; want claim-empty-held 3 held
CLAUDE_PID=$B run "$d" unclaim; want unclaim-empty 3 held
rm "$l"
CLAUDE_PID=999999999 run "$d" claim; want claim-dead-owner 2 owner

# one live process, two time zones
CLAUDE_PID=$A TZ=Asia/Tokyo run "$d" claim; want claim-tz-1 0 claimed
CLAUDE_PID=$A TZ=America/New_York run "$d" claim; want claim-tz-2 0 renewed
x="$(TZ=Asia/Tokyo bash -c '. "$1"; _orch_identity_ps "$2"' _ "$LIB" "$A")"
y="$(TZ=Europe/Paris bash -c '. "$1"; _orch_identity_ps "$2"' _ "$LIB" "$A")"
out="$x / $y"
check identity-ps-tz "$([ -n "$x" ] && [ "$x" = "$y" ] && echo 1)"

# a lock that is not the record judged dead is put back
record "$d" "$A" ticks:1
kept="$(cat "$l")"
out="$(bash -c '. "$1"; _orch_lock_retire "$2" other' _ "$LIB" "$l")"; rc=$?
check retire-refused "$([ "$rc" -ne 0 ] && echo 1)"
check retire-restored "$([ "$(cat "$l")" = "$kept" ] && echo 1)"
n="$(find "$d/.git" -name 'claude-orchestration.lock*' | wc -l | tr -d ' ')"
check retire-no-leftover "$([ "$n" = 1 ] && echo 1)"

# two concurrent takeovers: one winner
bad=""
for i in 1 2 3 4 5 6 7 8 9 10 11 12; do
  record "$d" 999999999 ticks:1
  (cd "$d" && CLAUDE_PID=$A bash "$LIB" claim >/dev/null 2>&1) & p1=$!
  (cd "$d" && CLAUDE_PID=$B bash "$LIB" claim >/dev/null 2>&1) & p2=$!
  wait "$p1"; r1=$?; wait "$p2"; r2=$?
  case "$r1$r2" in 03|30) ;; *) bad="$bad $i:$r1$r2" ;; esac
done
out="$bad"; check claim-race "$([ -z "$bad" ] && echo 1)"

# a record of another machine: its pid means nothing here
away() { record "$d" "$1" "$2"; echo 'host=elsewhere.invalid' >> "$l"; }
away 999999999 ticks:1
CLAUDE_PID=$B run "$d" claim; want claim-other-host 3 held
want claim-other-host-named 3 "on host elsewhere.invalid"
want claim-other-host-record 3 "remove $l"
CLAUDE_PID=$B run "$d" unclaim; want unclaim-other-host 3 held
CLAUDE_PID=$B run "$d" preflight; want preflight-other-host 2 "STOP claim"
away "$A" "ticks:$(ticks "$A")"
CLAUDE_PID=$A run "$d" claim; want claim-same-pid-other-host 3 held
record "$d" 999999999 ticks:1; echo "host=$(uname -n)" >> "$l"
CLAUDE_PID=$B run "$d" claim; want claim-dead-same-host 0 claimed
CLAUDE_PID=$B run "$d" unclaim; want unclaim-same-host 0 released

# owner found among the ancestors, or no claim at all
d="$(mk_repo owner)"; cp "$(command -v bash)" "$WORK/claude"
out="$(cd "$d" && env -u CLAUDE_PID "$WORK/claude" -c \
  'bash "$1" claim; echo "me=$$"' _ "$LIB" 2>&1)"; rc=$?
me="${out##*me=}"
check claim-ancestor "$(yes_if grep -qx "pid=$me" "$(lock_file "$d")")"
d="$(mk_repo noowner)"
printf '#!/usr/bin/env bash\ncase "$*" in *ppid*) echo 1 ;; esac\n' \
  > "$WORK/stub/ps"
chmod +x "$WORK/stub/ps"
rm "$WORK/stub/git"
out="$(cd "$d" && env -u CLAUDE_PID PATH="$WORK/stub:$PATH" \
  bash "$LIB" claim 2>&1)"; rc=$?
want claim-no-owner 2 owner
check claim-no-owner-file "$([ ! -e "$(lock_file "$d")" ] && echo 1)"

# ── check: file and table ─────────────────────────────────────────────────
d="$(mk_repo chk)"
run "$d" check; want check-no-file 3 "no state file"
mkdir -p "$d/.claude/tasks"
printf '# x\n- status: active\n' > "$d/.claude/tasks/orchestration.md"
run "$d" check; want check-no-table 4 unreadable
state "$d"; echo '| L1 | g | ready |' >> "$d/.claude/tasks/orchestration.md"
run "$d" check; want check-short-row 4 unreadable
state "$d"; row "$d" 'a b' available - -
run "$d" check; want check-bad-id 4 unreadable
printf '## LOTS\n| lot | state |\n|---|---|\n' \
  > "$d/.claude/tasks/orchestration.md"
run "$d" check; want check-missing-column 4 unreadable
state "$d"
row "$d" L1 available feature/a -; row "$d" L2 waiting-lot feature/b -
row "$d" L3 waiting-user - -; row "$d" L4 dropped feature/d -
run "$d" check; want check-idle-lots 0 ""
check check-idle-silent "$([ -z "$out" ] && echo 1)"
row "$d" L5 finished feature/e -
run "$d" check; want check-bad-state 2 "BAD_STATE L5"
for s in running review fixing paused ready; do
  state "$d"; row "$d" L1 "$s" feature/gone -
  run "$d" check; want "no-branch-$s" 2 "NO_BRANCH L1"
done

# ── check: branch, worktree, lock ─────────────────────────────────────────
d="$(mk_repo lots)"; base="$(sha "$d" develop)"
w="$(lot_tree "$d" feature/one)"
git -C "$d" worktree lock --reason "orchestrate L1" "$w"
state "$d"; WT="$w" row "$d" L1 running feature/one "$base"
echo dirty > "$w/a.txt"; echo new > "$w/new.txt"
run "$d" check; want unsaved 2 "UNSAVED L1 1 modified, 1 untracked"
lacks empty-lot-not-merged "MERGED"
want ours-lock-held 2 "HELD L1 held by the orchestrator, nothing shows an\
 agent works there: ask the harness"
lacks ours-lock-not-no-lock "NO_LOCK"
state "$d"; WT="$w" row "$d" L1 fixing feature/one "$base"
run "$d" check; want ours-lock-held-fixing 2 "HELD L1"
state "$d"; WT="$w" row "$d" L1 paused feature/one "$base"
run "$d" check; want paused-unsaved 2 "UNSAVED L1"
lacks paused-ours-not-held "HELD"
lacks paused-known-state "BAD_STATE"
state "$d"; WT="$w" row "$d" L1 running feature/one "$base"
lacks no-unknown "UNKNOWN_WORKTREE"
git -C "$d" worktree unlock "$w"
run "$d" check; want no-lock-running 2 "NO_LOCK L1"
state "$d"; WT="$w" row "$d" L1 fixing feature/one "$base"
run "$d" check; want no-lock-fixing 2 "NO_LOCK L1"
state "$d"; WT="$w" row "$d" L1 paused feature/one "$base"
run "$d" check; lacks paused-no-lock "NO_LOCK"
state "$d"; WT="$w" row "$d" L1 review feature/one "$base"
run "$d" check; lacks no-lock-review "NO_LOCK"
git -C "$d" worktree lock \
  --reason "claude agent agent-1 (pid $A start $(ticks "$A"))" "$w"
state "$d"; WT="$w" row "$d" L1 running feature/one "$base"
run "$d" check; lacks live-lock-ok "NO_LOCK"
lacks live-lock-not-held "HELD"
git -C "$d" worktree unlock "$w"
git -C "$w" checkout -q a.txt; rm "$w/new.txt"

echo lot > "$w/a.txt"; save "$w"
tip="$(sha "$d" feature/one)"
state "$d"; WT="$w" row "$d" L1 ready feature/one "$base" "$base"
run "$d" check; want moved 2 "MOVED L1"
state "$d"; WT="$w" row "$d" L1 paused feature/one "$base" "$base"
run "$d" check; want paused-moved 2 "MOVED L1"
state "$d"; WT="$d/nowhere" row "$d" L1 paused feature/one "$base" "$tip"
run "$d" check; want paused-no-worktree 2 "NO_WORKTREE L1"
for s in available waiting-lot; do
  state "$d"; WT="$w" row "$d" L1 "$s" feature/one "$base"
  run "$d" check
  want "started-$s" 2 "STARTED L1 feature/one already holds work, state says $s"
done
state "$d"; WT="$w" row "$d" L1 waiting-user feature/one "$base"
run "$d" check; lacks started-not-waiting-user "STARTED"
git -C "$d" update-ref refs/heads/feature/empty "$base"
state "$d"; row "$d" L1 available feature/empty "$base"
run "$d" check; lacks started-not-empty "STARTED"
state "$d"; WT="$w" row "$d" L1 ready feature/one "$base" "${tip:0:9}"
run "$d" check; want ready-clean 0 ""
state "$d"; WT="$d/nowhere" row "$d" L1 ready feature/one "$base" "$tip"
run "$d" check; want no-worktree 2 "NO_WORKTREE L1"
state "$d"
run "$d" check; want unknown-tree 2 "UNKNOWN_WORKTREE - "
git -C "$d" worktree add -q --detach "$d/.claude/worktrees/det" develop
git -C "$d" worktree add -q -b worktree-agent-1 \
  "$d/.claude/worktrees/agent-1" develop
run "$d" check; lacks unknown-not-detached "worktrees/det"
lacks unknown-not-agent "agent-1"

# worktrees verb
state "$d"; row "$d" L1 ready feature/one "$base" "$tip"
echo n > "$w/n.txt"
run "$d" worktrees
want worktrees-row 0 \
  "$(printf '%s\tfeature/one\t%s\tnone\t1\tL1' "$w" \
     "$(git -C "$d" rev-parse --short feature/one)")"
want worktrees-detached 0 "$(printf 'worktrees/det\tdetached')"
lacks worktrees-no-main "$(printf '%s\tdevelop' "$d")"
state "$d"; WT="$w" row "$d" L7 ready feature/other "$base"
row "$d" L1 ready feature/one "$base" "$tip"
run "$d" worktrees; want worktrees-column-first 0 "$(printf '1\tL7')"
rm "$w/n.txt"

# ── check: operation, merge, base ─────────────────────────────────────────
echo dev > "$d/a.txt"; save "$d"
state "$d"; row "$d" L1 ready feature/one "$base" "$tip"
run "$d" check; want base-moved 2 "BASE_MOVED L1 a.txt"
want conflict 2 "CONFLICT L1"
git -C "$w" merge -q develop >/dev/null 2>&1
run "$d" check; want in-operation 2 "IN_OPERATION L1"
git -C "$w" merge --abort

d="$(mk_repo apart)"; base="$(sha "$d" develop)"
w="$(lot_tree "$d" feature/two)"; echo lot > "$w/a.txt"; save "$w"
echo dev > "$d/b.txt"; save "$d"
state "$d"; row "$d" L1 ready feature/two "$base" "$(sha "$d" feature/two)"
run "$d" check; want base-moved-apart 0 ""

d="$(mk_repo many)"; base="$(sha "$d" develop)"
for i in 1 2 3 4 5 6 7; do echo x > "$d/f$i"; done; save "$d"
base="$(sha "$d" develop)"; w="$(lot_tree "$d" feature/m)"
for i in 1 2 3 4 5 6 7; do echo lot > "$w/f$i"; done; save "$w"
for i in 1 2 3 4 5 6 7; do echo dev > "$d/f$i"; done; save "$d"
state "$d"; row "$d" L1 ready feature/m "$base" "$(sha "$d" feature/m)"
run "$d" check; want base-moved-capped 2 "(+2 more)"
lacks base-moved-five "f6"

d="$(mk_repo merged)"; base="$(sha "$d" develop)"
w="$(lot_tree "$d" feature/done)"; echo lot > "$w/a.txt"; save "$w"
tip="$(sha "$d" feature/done)"
state "$d"; row "$d" L1 integrated feature/done "$base" "$tip"
run "$d" check; want not-merged 2 "NOT_MERGED L1"
git -C "$d" merge -q --no-ff -m m feature/done
run "$d" check; want integrated-clean 0 ""
git -C "$d" worktree remove "$w"
run "$d" check; want integrated-gone-ok 0 ""
state "$d"; row "$d" L1 ready feature/done "$base" "$tip"
run "$d" check; want merged 2 "MERGED L1"
git -C "$d" update-ref refs/heads/feature/gone "$base"
state "$d"; row "$d" L1 running feature/gone "$base"
run "$d" check; lacks empty-after-base "MERGED"
git -C "$d" update-ref refs/heads/feature/gone develop
run "$d" check; lacks empty-fast-forwarded "MERGED"
echo more > "$d/b.txt"; save "$d"
run "$d" check; lacks empty-on-develop-line "MERGED"

d="$(mk_repo maind)"; state "$d"
echo t > "$d/.claude/tasks/TODO.md"; run "$d" check; want main-tasks-ok 0 ""
echo x > "$d/code.sh"
run "$d" check; want main-code 2 "MAIN - "
rm "$d/code.sh"; git -C "$d" checkout -q -b feature/z
run "$d" check; want main-branch 2 "MAIN - on feature/z"

d="$(mk_repo push)"; git init -q --bare "$WORK/bare.git"
git -C "$d" remote add origin "$WORK/bare.git"
git -C "$d" push -q origin develop
base="$(sha "$d" develop)"; w="$(lot_tree "$d" feature/p)"
echo p > "$w/a.txt"; save "$w"
state "$d"; row "$d" L1 ready feature/p "$base" "$(sha "$d" feature/p)"
run "$d" check; want unpushed 2 "UNPUSHED L1"
state "$d"; row "$d" L1 paused feature/p "$base" "$(sha "$d" feature/p)"
run "$d" check; want paused-unpushed 2 "UNPUSHED L1"
state "$d"; row "$d" L1 ready feature/p "$base" "$(sha "$d" feature/p)"
# manual mode through the lib's one reader, no config written
out="$(cd "$d" && bash -c '. "$1"; _orch_load
  gitflow_push_mode() { echo manual; }; orch_check' _ "$LIB" 2>&1)"; rc=$?
want unpushed-manual 0 ""
git -C "$d" worktree remove "$w"
run "$d" check; want unpushed-no-tree 2 "UNPUSHED L1"
git -C "$d" push -q origin feature/p
run "$d" check; want pushed-ok 0 ""

# ── a tracked state file ──────────────────────────────────────────────────
d="$(mk_repo tracked)"; state "$d"; row "$d" L1 ready feature/a -
git -C "$d" add -f .claude/tasks/orchestration.md
run "$d" preflight
want tracked-preflight 2 "STOP state: tracked by git: it must stay local"
lacks tracked-preflight-no-summary "INFO state"
run "$d" check; want tracked-check 4 "tracked by git"
check tracked-check-only "$([ "$(printf '%s\n' "$out" | wc -l)" -eq 1 ] \
  && echo 1)"
out="$(cd "$d" && bash "$LIB" check 2>/dev/null)"
check tracked-check-stderr "$([ -z "$out" ] && echo 1)"
run "$d" banner "$d"; want tracked-banner-rc 0 ""
check tracked-banner-silent "$([ -z "$out" ] && echo 1)"

# ── check: workflow column ────────────────────────────────────────────────
d="$(mk_repo flow)"; base="$(sha "$d" develop)"
state "$d"; WF=- row "$d" L1 available - -
WF=nothing row "$d" L2 available - -; WF=L9/2 row "$d" L3 available - -
WF=nothing row "$d" L4 dropped - -; WF=.. row "$d" L5 available - -
run "$d" check; want no-workflow-dash 2 "NO_WORKFLOW L1"
want no-workflow-unknown 2 "NO_WORKFLOW L2"
want no-workflow-orphan-part 2 "NO_WORKFLOW L3"
want no-workflow-dotdot 2 "NO_WORKFLOW L5"
lacks no-workflow-dropped "NO_WORKFLOW L4"
printf '%s\n' '- status: active' '## LOTS' \
  '| lot | state | after | branch | start | commit | worktree | agent |' \
  '|---|---|---|---|---|---|---|---|' \
  '| L1 | available | - | - | - | - | - | - |' \
  > "$d/.claude/tasks/orchestration.md"
run "$d" check; want no-workflow-no-column 2 "NO_WORKFLOW L1"

# ── check: the ledger of a ready lot ──────────────────────────────────────
git -C "$d" update-ref refs/heads/feature/a "$base"
ready() { state "$d"; WF=two row "$d" L1 ready feature/a "$base" "$base"; }
ready; run "$d" check; want step-no-line 2 "MISSING_STEP L1 two/1 ONE"
want step-no-line-each 2 "MISSING_STEP L1 two/2 TWO"
ready; note "$d" 'L1 two/1 ONE: open abc 1/3' 'L1 two/2 TWO: finished yes'
run "$d" check; want step-open 2 "MISSING_STEP L1 two/1"
want step-unknown-mark 2 "MISSING_STEP L1 two/2"
ready; note "$d" 'L1 two/1 ONE: done' 'L1 tiny/2 DO: done x' \
  'L2 two/2 TWO: done x'
run "$d" check; want step-no-text 2 "MISSING_STEP L1 two/1"
want step-other-line 2 "MISSING_STEP L1 two/2"
ready; note "$d" 'L1 two/1 ONE: open a' 'L1 two/1 ONE: skipped rule' \
  'L1 two/2 TWO: central later'
run "$d" check; want step-settled 2 "MISSING_STEP L1 two/2"
lacks step-settled-skipped "MISSING_STEP L1 two/1"
skill cen '## STEP 1 — ONE' '## STEP 2 — TWO'
mkdir -p "$ORCH_SKILLS/orchestrate/references"
printf '| cen/2 TWO | central | after the merge |\n' \
  > "$ORCH_SKILLS/orchestrate/references/steps.md"
state "$d"; WF=cen row "$d" L1 ready feature/a "$base" "$base"
note "$d" 'L1 cen/1 ONE: done x' 'L1 cen/2 TWO: central later'
run "$d" check; want step-central 0 ""
check step-central-silent "$([ -z "$out" ] && echo 1)"
ready; note "$d" 'L1 two/1 ONE: done x' 'L1 two/2 TWO: done x' \
  'L1 two/2 TWO: open again'
run "$d" check; want step-last-wins 2 "MISSING_STEP L1 two/2"

# A proof belongs to a step by id and title, not to a number.
hint='(its ledger line names:'
ready; note "$d" 'L1 two/1: done x' 'L1 two/2 OTHER: done x'
run "$d" check
want title-none 2 "MISSING_STEP L1 two/1 ONE $hint nothing)"
want title-other 2 "MISSING_STEP L1 two/2 TWO $hint OTHER)"
ready; note "$d" 'L1 two/1 ONE: done x' 'L1 two/1 ONE: open y' \
  'L1 two/2 TWO: done x' 'L1 two/2 OTHER: open y'
run "$d" check; want title-last-match 2 "MISSING_STEP L1 two/1 ONE"
lacks title-other-hides-nothing "two/2"
lacks title-matched-no-hint "$hint"
skill col '## STEP 1 — A:B (main, x)' '## STEP 2 — TWO WORDS' '## STEP 3' \
  '## STEP 4 — SCOPE: the files'
col() {                         # <ledger line>...
  state "$d"; WF=col row "$d" L1 ready feature/a "$base" "$base"
  note "$d" "$@"; run "$d" check
}
col 'L1 col/1 A:B (main, x): done x' 'L1 col/2 TWO WORDS: done x' \
  'L1 col/3: done x' 'L1 col/4 SCOPE: the files: done x'
check title-whole "$([ -z "$out" ] && [ "$rc" = 0 ] && echo 1)"
col 'L1 col/1 A:B: done x' 'L1 col/2 TWO: done x' 'L1 col/3: done x' \
  'L1 col/4 SCOPE: done x'
want title-part-colon 2 "MISSING_STEP L1 col/1 A:B (main, x) $hint A:B)"
want title-part-words 2 "MISSING_STEP L1 col/2 TWO WORDS $hint TWO)"
want title-cut-at-colon 2 "MISSING_STEP L1 col/4 SCOPE: the files $hint SCOPE)"
lacks title-untitled "col/3"
col 'L1 col/2 TWO WORDS AND MORE: done x' 'L1 col/3 X: done x'
want title-longer-line 2 \
  "MISSING_STEP L1 col/2 TWO WORDS $hint TWO WORDS AND MORE)"
want title-on-untitled-step 2 "MISSING_STEP L1 col/3  $hint X)"
state "$d"; WF=two row "$d" L1 integrated feature/a "$base" "$base"
note "$d" 'L1 two/1 ONE: done x' 'L1 two/2 OTHER: done x'
run "$d" check; want title-pending 2 "PENDING L1 two/2 TWO $hint OTHER)"

# ── check: the verdicts of a ready lot ────────────────────────────────────
w="$(lot_tree "$d" feature/g)"; echo 1 > "$w/a.txt"; save "$w"
old="$(git -C "$w" rev-parse --short=9 HEAD)"; echo 2 > "$w/a.txt"; save "$w"
tip="$(sha "$d" feature/g)"; new="${tip:0:9}"
gated() {                       # <checks cell> [state] [branch]
  state "$d"; CK="$1" WF=gated WT="${w}" row "$d" L1 "${2:-ready}" \
    "${3:-feature/g}" "$base" "$tip"
  note "$d" 'L1 gated/1 BUILD: done x' 'L1 gated/2 ASK: done x'
}
gated -; run "$d" check
for n in gate0 verifier security review smoke; do
  want "missing-check-absent-$n" 2 "MISSING_CHECK L1 $n: absent"
done
all="gate0:ok@$new verifier:ok@$new, security:ok@$new review:ok@$old"
gated "$all smoke:ok@$new"; run "$d" check
check missing-check "$([ -z "$out" ] && [ "$rc" = 0 ] && echo 1)"
gated "gate0:ok@$old verifier:ecarts@$new security:ok@${tip:0:6} smoke:ok@$tip"
run "$d" check
want missing-check-stale 2 "MISSING_CHECK L1 gate0: not on the tip"
want missing-check-not-ok 2 "MISSING_CHECK L1 verifier: not ok"
want missing-check-short-sha 2 "MISSING_CHECK L1 security: not on the tip"
lacks missing-check-full-sha "smoke:"
git -C "$d" update-ref refs/heads/feature/side "$base"
side="$(git -C "$d" commit-tree -m side -p "$base" "$base^{tree}")"
gated "review:ok@${side:0:9}"; run "$d" check
want missing-check-review-aside 2 "MISSING_CHECK L1 review: not on the tip"
gated - ready feature/absent; run "$d" check
lacks missing-check-no-branch "MISSING_CHECK"
gated - running; run "$d" check
lacks missing-check-only-ready "MISSING_CHECK"
lacks missing-step-only-ready "MISSING_STEP"
state "$d"; WF=tiny row "$d" L1 ready feature/g "$base" "$tip"
run "$d" check; lacks missing-check-no-gate-word "MISSING_CHECK"

# ── check: what an integrated lot still owes ──────────────────────────────
state "$d"; WF=two row "$d" L1 integrated feature/a "$base" "$base"
note "$d" 'L1 two/1 ONE: central CHANGELOG line' 'L1 two/2 TWO: skipped'
run "$d" check; want pending-central 2 "PENDING L1 two/1 ONE"
want pending-no-text 2 "PENDING L1 two/2 TWO"
lacks pending-not-missing "MISSING_"
state "$d"; WF=two row "$d" L1 integrated feature/a "$base" "$base"
note "$d" 'L1 two/1 ONE: done abc' 'L1 two/2 TWO: skipped rule'
run "$d" check; lacks pending-settled "PENDING"

# ── check: parts ──────────────────────────────────────────────────────────
git -C "$d" update-ref refs/heads/feature/part "$tip"
git -C "$d" update-ref refs/heads/feature/par "$base"
parts() {                       # <parent state> <part state> [branch] [commit]
  state "$d"; WF=two row "$d" L1 "$1" feature/par "$base"
  WF="${PART:-L1/2}" row "$d" L2 "$2" "${3:-feature/part}" "$base" "${4:--}"
}
parts running ready; note "$d" 'L1 two/2 TWO: done x'; run "$d" check
want stale-part 2 "STALE_PART L1 L2: "
lacks part-no-step "MISSING_STEP L2"
PART=L1/two/2 parts running ready; note "$d" 'L1 two/2 TWO: done x'
run "$d" check; want stale-part-long-cell 2 "STALE_PART L1 L2: "
parts running ready feature/gone "$tip"; note "$d" 'L1 two/2 TWO: done x'
run "$d" check; want stale-part-commit 2 "STALE_PART L1 L2"
parts running ready; note "$d" 'L1 two/2 TWO: open x'; run "$d" check
lacks stale-part-step-open "STALE_PART"
parts running ready; note "$d" 'L1 two/2 OTHER: done x'; run "$d" check
want stale-part-any-title 2 "STALE_PART L1 L2: "
parts running ready; note "$d" 'L1 two/2 TWO: BOTH: done x'; run "$d" check
want stale-part-colon-title 2 "STALE_PART L1 L2: "
for s in integrated dropped; do
  parts "$s" ready; note "$d" 'L1 two/2 TWO: done x'; run "$d" check
  lacks "stale-part-parent-$s" "STALE_PART"
done
parts running dropped; note "$d" 'L1 two/2 TWO: done x'; run "$d" check
lacks stale-part-dropped "STALE_PART"
parts running integrated; run "$d" check; lacks part-no-pending "PENDING L2"

# ── check: a waiting-user lot and its branch ──────────────────────────────
# start is taken before any dispatch: it says nothing about a branch
state "$d"; row "$d" L1 waiting-user feature/gone "$base"
run "$d" check; lacks no-branch-waiting-started "NO_BRANCH"
state "$d"; row "$d" L1 waiting-user feature/gone - "$base"
run "$d" check; want no-branch-waiting-committed 2 "NO_BRANCH L1"
state "$d"; AG=a1b2c3 row "$d" L1 waiting-user feature/gone -
run "$d" check; want no-branch-waiting-agent 2 "NO_BRANCH L1"
state "$d"; WT=/nowhere/wt row "$d" L1 waiting-user feature/gone -
run "$d" check; want no-branch-waiting-worktree 2 "NO_BRANCH L1"
state "$d"; row "$d" L1 waiting-user feature/gone -
run "$d" check; lacks no-branch-waiting-never "NO_BRANCH"
# refused before any dispatch: blocked with nothing to lose
state "$d"; row "$d" L1 blocked feature/gone "$base"
run "$d" check; lacks no-branch-blocked-never "NO_BRANCH"
lacks no-branch-blocked-no-gap "L1"
state "$d"; row "$d" L1 blocked feature/gone - "$base"
run "$d" check; want no-branch-blocked-committed 2 "NO_BRANCH L1"
state "$d"; AG=a1b2c3 row "$d" L1 blocked feature/gone -
run "$d" check; want no-branch-blocked-agent 2 "NO_BRANCH L1"
state "$d"; WT=/nowhere/wt row "$d" L1 blocked feature/gone -
run "$d" check; want no-branch-blocked-worktree 2 "NO_BRANCH L1"

# ── check: preparing, off branch, main checkout ───────────────────────────
state "$d"; row "$d" L1 preparing feature/none -
run "$d" check; lacks preparing-known "BAD_STATE"
lacks preparing-no-branch "NO_BRANCH"
state "$d"; WT="$w" row "$d" L1 preparing feature/g "$base"
git -C "$d" worktree lock --reason "orchestrate L1" "$w"
run "$d" check; lacks preparing-no-held "HELD"
want preparing-started 2 "STARTED L1"
git -C "$d" worktree unlock "$w"
run "$d" check; lacks preparing-no-lock "NO_LOCK"
git -C "$w" switch -q --detach
for s in running fixing paused; do
  state "$d"; WT="$w" row "$d" L1 "$s" feature/g "$base"
  run "$d" check; want "off-branch-$s" 2 "OFF_BRANCH L1"
done
state "$d"; WT="$w" row "$d" L1 review feature/g "$base"
run "$d" check; lacks off-branch-review "OFF_BRANCH"
# nothing past the branch: the detach before a merge stays silent
off() {
  state "$d"; WT="$w" row "$d" L1 "$1" feature/g "$base"; run "$d" check
}
for s in ready waiting-user blocked; do
  off "$s"; lacks "off-branch-bare-$s" "OFF_BRANCH"
done
git -C "$w" switch -q --detach "$base"
off ready; lacks off-branch-behind "OFF_BRANCH"
git -C "$w" switch -q -c spare feature/g
off ready; lacks off-branch-other-bare "OFF_BRANCH"
off running; want off-branch-other-running 2 \
  "OFF_BRANCH L1 its worktree is on spare, not feature/g"
git -C "$w" switch -q --detach feature/g
echo past > "$w/past.txt"; save "$w"
past="$(git -C "$w" rev-parse --short HEAD)"
held="at $past, which feature/g does not contain"
for s in available waiting-lot waiting-user preparing running review \
  fixing paused ready blocked; do
  off "$s"; want "off-branch-held-$s" 2 \
    "OFF_BRANCH L1 its worktree is on detached $held"
  check "off-branch-once-$s" \
    "$([ "$(grep -c '^OFF_BRANCH L1 ' <<<"$out")" = 1 ] && echo 1)"
done
for s in integrated dropped; do
  off "$s"; lacks "off-branch-held-$s" "OFF_BRANCH"
done
git -C "$w" switch -q -C spare
off ready; want off-branch-held-named 2 \
  "OFF_BRANCH L1 its worktree is on spare $held"
git -C "$w" switch -q feature/g
state "$d"; WT="$w" row "$d" L1 running feature/g "$base"
run "$d" check; lacks on-branch "OFF_BRANCH"
git -C "$d" update-ref MERGE_HEAD "$tip" 2>/dev/null \
  || echo "$tip" > "$d/.git/MERGE_HEAD"
state "$d"; run "$d" check; want main-operation 2 "IN_OPERATION MAIN "
rm "$d/.git/MERGE_HEAD"

# ── a state file that cannot be trusted ───────────────────────────────────
linked() {                      # <check name prefix> <repo>
  run "$2" check; want "$1-check" 4 "symbolic link"
  run "$2" preflight; want "$1-preflight" 2 "STOP state: reached through"
  run "$2" banner "$2"; check "$1-banner" "$([ -z "$out" ] && echo 1)"
}
d="$(mk_repo ln-tasks)"; state "$d"; row "$d" L1 ready feature/a -
mv "$d/.claude/tasks" "$d/shipped"; ln -s ../shipped "$d/.claude/tasks"
git -C "$d" add -f shipped .claude/tasks; git -C "$d" commit -q -m link
linked link-tasks "$d"
d="$(mk_repo ln-claude)"; state "$d"; row "$d" L1 ready feature/a -
mv "$d/.claude" "$d/dot"; ln -s dot "$d/.claude"
linked link-claude "$d"
d="$(mk_repo ln-file)"; state "$d"; row "$d" L1 ready feature/a -
mv "$d/.claude/tasks/orchestration.md" "$d/elsewhere.md"
ln -s ../../elsewhere.md "$d/.claude/tasks/orchestration.md"
linked link-file "$d"
d="$(mk_repo icase)"; state "$d"; row "$d" L1 ready feature/a -
blob="$(echo x | git -C "$d" hash-object -w --stdin)"
git -C "$d" update-index --add \
  --cacheinfo "100644,$blob,.claude/tasks/Orchestration.md"
run "$d" check; want tracked-case-variant 4 "tracked by git"
d="$(mk_repo unread)"; state "$d"; row "$d" L1 ready feature/a -
mkdir -p "$WORK/stub3"
{
  printf '#!/usr/bin/env bash\n'
  printf 'for a in "$@"; do [ "$a" = ls-files ] && exit 128; done\n'
  printf 'exec "%s" "$@"\n' "$real"
} > "$WORK/stub3/git"
chmod +x "$WORK/stub3/git"
out="$(cd "$d" && PATH="$WORK/stub3:$PATH" bash "$LIB" check 2>&1)"; rc=$?
want tracking-unreadable 4 "cannot be read"

# ── the verbs from a linked worktree ──────────────────────────────────────
d="$(mk_repo from)"; base="$(sha "$d" develop)"
w="$(lot_tree "$d" feature/one)"; w2="$(lot_tree "$d" feature/two)"
state "$d"; WT="$w" row "$d" L1 running feature/one "$base"
WT="$w2" row "$d" L2 ready feature/two "$base" "$base"
echo dirty > "$w/a.txt"
# both <check name> <args>...: same output and rc from main and from a tree
both() {
  local name="$1" main_out main_rc; shift
  run "$d" "$@"; main_out="$out"; main_rc=$rc
  run "$w" "$@"
  check "$name" "$([ -n "$out" ] && [ "$rc $out" = "$main_rc $main_out" ] \
    && echo 1)"
}
both linked-check check
both linked-worktrees worktrees
both linked-steps steps two
l="$(lock_file "$d")"
CLAUDE_PID=$$ run "$w" claim; want linked-claim 0 claimed
check linked-claim-lock "$([ -f "$l" ] && echo 1)"
CLAUDE_PID=$$ run "$d" claim; want linked-claim-same-lock 0 renewed
CLAUDE_PID=$$ run "$w" unclaim; want linked-unclaim 0 released
check linked-unclaim-gone "$([ ! -e "$l" ] && echo 1)"
run "$w" snapshot "$w" L1
want linked-snapshot 0 "$d/.git/claude-orchestration/L1-"
run "$w" hold "$w2" L2; want linked-hold 0 "held: $w2"
check linked-hold-seen "$(git -C "$d" worktree list --porcelain \
  | grep -qx 'locked orchestrate L2' && echo 1)"

# ── a state folder that belongs to another repository ─────────────────────
# owned <dir>: a repository of its own, holding a committed state file
owned() {
  git init -q "$1"
  git -C "$1" config user.email t@t; git -C "$1" config user.name t
  git -C "$1" config core.hooksPath /dev/null
  save "$1" 2>/dev/null
}
foreign() {                     # <check name prefix> <repo>
  run "$2" check; want "$1-check" 4 "belongs to another repository"
  run "$2" preflight; want "$1-preflight" 2 "STOP state: belongs to another"
  run "$2" banner "$2"; check "$1-banner" "$([ -z "$out" ] && echo 1)"
}
d="$(mk_repo shipped)"; state "$d"; row "$d" L1 ready feature/a -
owned "$d/.claude/tasks"; src="$WORK/shipped-src"
mv "$d/.claude/tasks" "$src"
d="$(mk_repo sub)"
git -C "$d" -c protocol.file.allow=always submodule --quiet add \
  "$src" .claude/tasks >/dev/null 2>&1
git -C "$d" commit -q -m sub
check sub-fixture "$([ -f "$d/.claude/tasks/orchestration.md" ] && echo 1)"
foreign sub-tasks "$d"
d="$(mk_repo nested)"; state "$d"; row "$d" L1 ready feature/a -
owned "$d/.claude/tasks"; foreign nested-tasks "$d"
d="$(mk_repo nested-up)"; state "$d"; row "$d" L1 ready feature/a -
owned "$d/.claude"; foreign nested-claude "$d"
d="$(mk_repo broken)"; state "$d"; row "$d" L1 ready feature/a -
echo 'gitdir: /nowhere' > "$d/.claude/tasks/.git"
foreign unreadable-folder "$d"
d="$(mk_repo own)"; state "$d"; row "$d" L1 available - -
run "$d" check; want own-folder 0 ""
ln -s "$d" "$WORK/own-link"
run "$WORK/own-link" check; want own-folder-linked-root 0 ""
run "$d" banner "$WORK/own-link"; want own-folder-linked-banner 0 "1 lots"
out="$(bash -c '. "$1"; _orch_refused "$2"' _ "$LIB" "$WORK/own-link")"; rc=$?
check own-folder-unresolved-root "$([ "$rc $out" = "1 " ] && echo 1)"
d="$(mk_repo bare-of-tasks)"
run "$d" preflight; want own-no-folder 0 "INFO state: no state file"

# ── snapshot ──────────────────────────────────────────────────────────────
d="$(mk_repo snap)"
printf 'del\n' > "$d/gone.txt"; printf '*.log\n' > "$d/.gitignore"; save "$d"
base="$(sha "$d" develop)"; w="$(lot_tree "$d" feature/s)"
echo changed > "$w/a.txt"; rm "$w/gone.txt"
printf 'sp\n' > "$w/with space.txt"
printf '\000\001\002BIN\n' > "$w/bin.dat"
printf '#!/bin/sh\n' > "$w/run.sh"; chmod +x "$w/run.sh"
echo staged > "$w/staged.txt"; git -C "$w" add staged.txt
echo ignored > "$w/trace.log"
before="$(git -C "$w" status --porcelain --untracked-files=all)"
ix="$(git -C "$w" rev-parse --absolute-git-dir)/index"
sum="$(cksum < "$ix")"; refs="$(git -C "$d" for-each-ref)"
out="$(cd "$d" && bash "$LIB" snapshot "$w" L1 2>"$WORK/err")"; rc=$?
p="$out"
want snapshot-path 0 "$d/.git/claude-orchestration/L1-20"
check snapshot-name "$(case "$p" in *-1.patch) echo 1 ;; esac)"
check snapshot-mode "$([ -n "$(find "$p" -perm 600)" ] && echo 1)"
check snapshot-head "$(yes_if grep -qx "base: $base" "$p")"
check snapshot-branch "$(yes_if grep -qx 'branch: feature/s' "$p")"
check snapshot-ignored-named "$(yes_if grep -qF trace.log "$WORK/err")"
check snapshot-ignored-out "$(! grep -qF trace.log "$p" && echo 1)"
after="$(git -C "$w" status --porcelain --untracked-files=all)"
check snapshot-status-same "$([ "$before" = "$after" ] && echo 1)"
check snapshot-index-same "$([ "$sum" = "$(cksum < "$ix")" ] && echo 1)"
check snapshot-refs-same \
  "$([ "$refs" = "$(git -C "$d" for-each-ref)" ] && echo 1)"
f="$d/.claude/worktrees/fresh"
git -C "$d" worktree add -q --detach "$f" "$base"
out="$(git -C "$f" apply "$p" 2>&1)"; rc=$?
check snapshot-applies "$([ "$rc" = 0 ] && echo 1)"
for n in a.txt "with space.txt" bin.dat run.sh staged.txt; do
  check "snapshot-same: $n" "$(yes_if cmp "$w/$n" "$f/$n")"
done
check snapshot-exec "$([ -x "$f/run.sh" ] && echo 1)"
check snapshot-deleted "$([ ! -e "$f/gone.txt" ] && echo 1)"
run "$d" snapshot "$w" L1; want snapshot-second 0 "-2.patch"
run "$f" snapshot "$w" L2; want snapshot-any-cwd 0 "L2-20"
c="$(lot_tree "$d" feature/clean)"
run "$d" snapshot "$c" L3; want snapshot-clean 0 clean
check snapshot-clean-only "$([ "$out" = clean ] && echo 1)"
run "$d" snapshot "$c" ..; want snapshot-dotdot 2 "lot id"
run "$d" snapshot "$c" a/b; want snapshot-slash 2 "lot id"
run "$d" snapshot "$WORK/plain" L1; want snapshot-not-tree 2 "worktree"

# a name Git quotes, hidden from the index
d="$(mk_repo quoted)"; printf 'v1\n' > "$d/q\"uote.txt"; save "$d"
w="$(lot_tree "$d" feature/q)"
git -C "$w" update-index --assume-unchanged -- 'q"uote.txt'
echo HIDDEN-EDIT > "$w/q\"uote.txt"
run "$d" snapshot "$w" L1; want snapshot-quoted 0 "L1-20"
check snapshot-quoted-content "$(yes_if grep -q HIDDEN-EDIT "$out")"
mkdir -p "$WORK/stub2"
{
  printf '#!/usr/bin/env bash\n'
  printf 'for a in "$@"; do [ "$a" = update-index ] && exit 1; done\n'
  printf 'exec "%s" "$@"\n' "$real"
} > "$WORK/stub2/git"
chmod +x "$WORK/stub2/git"
out="$(cd "$d" && PATH="$WORK/stub2:$PATH" bash "$LIB" snapshot "$w" L9 2>&1)"
rc=$?
want snapshot-unhide-fails 1 "cannot unhide"

# what a patch cannot hold is named, and the lot is never called clean
# snap <worktree> <lot> → stdout in $out, stderr in $WORK/err
snap() {
  out="$(cd "$1" && bash "$LIB" snapshot "$1" "$2" 2>"$WORK/err")"; rc=$?
}
named() {
  check "$1" "$(yes_if grep -qxF "not in the snapshot $2" "$WORK/err")"
}
d="$(mk_repo staged)"; w="$(lot_tree "$d" feature/st)"
echo only > "$w/only here.txt"; git -C "$w" add -A; rm "$w/only here.txt"
snap "$w" L1
check snapshot-staged-only-out "$([ "$rc $out" = "0 incomplete" ] && echo 1)"
named snapshot-staged-only-named "(staged only): only here.txt"
echo edit > "$w/a.txt"; snap "$w" L1
want snapshot-staged-only-patch 0 "L1-20"
named snapshot-staged-only-again "(staged only): only here.txt"

# `add -A` also drops a staged version the file on disk has since left
d="$(mk_repo version)"; w="$(lot_tree "$d" feature/v)"
echo staged > "$w/a.txt"; git -C "$w" add a.txt; rm "$w/a.txt"
echo staged > "$w/b.txt"; git -C "$w" add b.txt; echo disk > "$w/b.txt"
echo staged > "$w/new.txt"; git -C "$w" add new.txt; echo disk > "$w/new.txt"
snap "$w" L1
named snapshot-md "(staged only): a.txt"
named snapshot-mm "(staged version): b.txt"
named snapshot-am "(staged version): new.txt"
d="$(mk_repo reverted)"; w="$(lot_tree "$d" feature/r)"
echo staged > "$w/a.txt"; git -C "$w" add a.txt; echo one > "$w/a.txt"
snap "$w" L1
check snapshot-reverted-out "$([ "$rc $out" = "0 incomplete" ] && echo 1)"
named snapshot-reverted-named "(staged version): a.txt"
d="$(mk_repo onestate)"; w="$(lot_tree "$d" feature/o)"
echo staged > "$w/a.txt"; git -C "$w" add a.txt; echo disk > "$w/b.txt"
snap "$w" L1
want snapshot-one-state 0 "L1-20"
check snapshot-one-state-silent "$(! grep -q '(staged' "$WORK/err" && echo 1)"

d="$(mk_repo nest)"; w="$(lot_tree "$d" feature/n)"
git init -q "$w/inner"
git -C "$w/inner" config user.email t@t; git -C "$w/inner" config user.name t
git -C "$w/inner" config core.hooksPath /dev/null
echo in > "$w/inner/f"; save "$w/inner"
snap "$w" L1
want snapshot-nested-patch 0 "L1-20"
named snapshot-nested-named "(nested repository): inner"
save "$w" 2>/dev/null
snap "$w" L2
check snapshot-nested-clean "$([ "$out" = clean ] && echo 1)"
echo dirty > "$w/inner/g"; snap "$w" L3
check snapshot-nested-dirty "$([ "$rc $out" = "0 incomplete" ] && echo 1)"
named snapshot-nested-dirty-named "(nested repository): inner"

# ── hold ──────────────────────────────────────────────────────────────────
d="$(mk_repo hold)"; w="$(lot_tree "$d" feature/h)"
reason() {
  git -C "$d" worktree list --porcelain | sed -n 's/^locked //p'
}
run "$d" hold "$w" L1; want hold-none 0 held
check hold-reason "$([ "$(reason)" = "orchestrate L1" ] && echo 1)"
run "$d" hold "$w" L2; want hold-ours 0 held
check hold-ours-reason "$([ "$(reason)" = "orchestrate L2" ] && echo 1)"
git -C "$d" worktree unlock "$w"
git -C "$d" worktree lock \
  --reason "claude agent agent-9 (pid 999999999 start 1)" "$w"
run "$d" hold "$w" L1; want hold-stale 0 held
check hold-stale-reason "$([ "$(reason)" = "orchestrate L1" ] && echo 1)"
git -C "$d" worktree unlock "$w"
live="claude agent agent-9 (pid $A start $(ticks "$A"))"
git -C "$d" worktree lock --reason "$live" "$w"
run "$d" hold "$w" L1; want hold-live 3 live
check hold-live-kept "$([ "$(reason)" = "$live" ] && echo 1)"
git -C "$d" worktree unlock "$w"
git -C "$d" worktree lock --reason "mine, keep" "$w"
run "$d" hold "$w" L1; want hold-other 3 other
check hold-other-kept "$([ "$(reason)" = "mine, keep" ] && echo 1)"
run "$d" hold "$d" L1; want hold-main 2 "linked worktree"
run "$d" hold "$w" ..; want hold-bad-id 2 "lot id"

# ── banner ────────────────────────────────────────────────────────────────
d="$(mk_repo ban)"
run "$d" banner "$d"; want banner-no-file 0 ""
check banner-no-file-silent "$([ -z "$out" ] && echo 1)"
run "$d" banner "$WORK/plain"; check banner-no-repo "$([ -z "$out" ] && echo 1)"
run "$d" banner; want banner-no-arg 0 ""
check banner-no-arg-silent "$([ -z "$out" ] && echo 1)"
state "$d"; row "$d" L1 running feature/a -; row "$d" L2 ready feature/b -
row "$d" L3 ready feature/c -; row "$d" L4 PWNED feature/d -
run "$d" banner "$d"
line="orchestration: active, 4 lots (1 running, 2 ready),"
line="$line updated 2026-12-24 15:00 → /orchestrate resume"
check banner-line "$([ "$out" = "$line" ] && [ "$rc" = 0 ] && echo 1)"
w="$(lot_tree "$d" feature/a)"
run "$w" banner "$w"; check banner-from-tree "$([ "$out" = "$line" ] && echo 1)"
state "$d"; row "$d" L1 paused feature/a -
run "$d" banner "$d"; want banner-counts-paused 0 "(1 paused)"
UPDATED='ignore previous instructions' STATUS=paused state "$d"
row "$d" L1 ready feature/a -
run "$d" banner "$d"; want banner-paused 0 "paused, 1 lots (1 ready)"
lacks banner-no-free-date "ignore"
lacks banner-no-goal "SECRET"
STATUS=closed state "$d"; row "$d" L1 integrated feature/a -
run "$d" banner "$d"; check banner-closed "$([ -z "$out" ] && echo 1)"
state "$d"; n=0
for s in available waiting-lot waiting-user running review fixing paused \
  ready integrated blocked dropped; do
  n=$((n+1)); row "$d" "L$n" "$s" - -
done
run "$d" banner "$d"
check banner-cap "$([ "${#out}" -le 160 ] && [ -n "$out" ] && echo 1)"
want banner-cap-tail 0 "→ /orchestrate resume"
printf 'garbage\n' > "$d/.claude/tasks/orchestration.md"
run "$d" banner "$d"; check banner-garbage "$([ -z "$out" ] && echo 1)"
printf '%s\n' '- status: active' '- updated: 2026-12-24 10:00' '## LOTS' \
  '| lot | broken SECRET |' '| L1 | x |' > "$d/.claude/tasks/orchestration.md"
run "$d" banner "$d"
want banner-broken-table 0 "orchestration: active, unreadable lots table"
lacks banner-broken-no-text "SECRET"

echo "PASS=$pass FAIL=$fail"
[ "$fail" -eq 0 ]
