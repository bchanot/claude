# Tool list and bun link Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: subagent-driven-development,
> task by task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** one list of the external tools of this configuration, read by `make
doctor`, the session start and `/orchestrate preflight`, and a `bun` that every
terminal, session, sub-agent and worktree finds.

**Architecture:** `lib/tools.sh` holds the table and answers a few verbs. Its
readers call it as a program, never source it, and none of them stops on its
failure. `link.sh` asks it for the links in `~/.local/bin`.

**Tech Stack:** bash 3.2, no dependency.

**Spec:** `.claude/tasks/plans/2026-12-26-tool-deps-spec.md`, approved by the
user on 2026-12-26 (python3 required, helpers not said at the session start).
Where the spec and this plan differ, § What the plan settles decides.

All the code below but Task 3 was run on 649301a on 2026-12-26: the suites named
here are green with it, shellcheck is silent.

## What the plan settles

- Verbs: `start`, `problems`, `all`, `link`. `link` makes both links, bun and
  rtk; `link.sh` is its only caller. The rtk bridge of `install-plugins.sh`
  goes: its Step 10 already runs `link.sh`.
- Levels: `ok`, `required`, `needed`, `unreachable`, `degraded`, `optional`. A
  tool whose packs are off is `optional`, and the row says when it is on the
  disk all the same.
- An optional tool off the PATH is not said at the session start nor in
  preflight: rustup leaves `cargo` there on purpose. The spec said "whatever the
  need".
- Doctor does not trust `~/.bun/bin` and `~/.cargo/bin` for bun and rtk: a
  terminal often has these folders on its PATH and the sessions have not. The
  session start judges its own PATH.
- A required tool that is there and does not run (`--version` fails) is red in
  doctor, any other one yellow.
- Packs unknown (`profile.sh` failed): a yellow row in doctor, packs off
  elsewhere.
- In doctor, the rows of § Prerequisites carry the names of the tools: `node
  24.22.2`, `python3 3.14.4`, `claude 2.1.358` where it said `Node.js`, `Python`,
  `Claude Code`. The versions stay, with the warning under Node 18. The rows of
  rtk, ctx7, gsd and graphify leave § Plugins: the table has them. Nothing reads
  these rows by name (searched in the repository).
- `timeout` alone counts, not `gtimeout`: `lib/gates.sh` calls `timeout`.
- The suites that need bun say `bun not on PATH: make doctor`, which tells "not
  installed" from "not linked".

## Global Constraints

- bash 3.2 (macOS), BSD and GNU tools, 25 logic lines per function, 80 columns.
- No new `shellcheck disable` but the SC1091 one of a sourced test helper.
- `lib/tools.sh` in its diagnosis: shell builtins only, no network, no
  `--version`, no model. Two exceptions, both in the approved spec: `profile.sh
  current --plain` where `PROFILE_PLAIN` is not set (doctor, preflight, never the
  session start), and the version of seven tools asked by `doctor.sh` itself.
- All well: not one byte more at the session start nor in `preflight`.
- Never `ln -f` in `~/.local/bin`; a file or a link that is not ours is kept.
- An optional or helper tool that is missing stops nothing; `make doctor` fails
  (exit 1) for a required one only.
- Suites use a throwaway HOME. No suite touches the real `~/.local/bin`. No
  script of this plan is run for real by an implementer: no `link.sh`, no
  `install-plugins.sh`, no `lib/tools.sh link` outside the suites.

## Review Focus

1. `PROFILE_PLAIN` set but empty (profile.sh failed): packs count as off, doctor
   says so. Tests: `bun-no-profile`, `all-no-packs` (Task 1).
2. An installer's own shell already has `~/.bun/bin` on its PATH: the link is
   made all the same. Test: `link-installer-path` (Task 1).
3. A relative link the user made to the same bun: silent, kept. Test:
   `link-relative-silent` (Task 1).
4. `lib/tools.sh` absent or broken: the session starts as before, preflight goes
   on, doctor says so. Tests: `SB12-no-lib`, `SB12-broken-lib`,
   `preflight-tools-broken`, `preflight-no-tools`, `doctor-no-answer` (Task 2).
5. A HOME with a space. Test: `link-made` (Task 1).

---

### Task 1: the table and its verbs

**Files:**
- Create: `lib/tools.sh` (mode 755), `lib/tests/tools-stub.sh` (mode 644),
  `lib/tests/tools.test.sh` (mode 644)

**Interfaces:**
- Produces: `bash lib/tools.sh start` and `problems` → nothing, or one line
  `tools: … → make doctor`; `all` → one line per tool: `ok\t<name>\t<need>\t<what
  stops>`, or `<level>\t<text>` with the level in `required needed unreachable
  degraded optional`; `link` → nothing or what was done. rc 0, or 2 on a wrong
  call. Reads `PROFILE_PLAIN` when set. `tools_stub <dir> [<name left out>]` for
  the suites.

**Suite:** `make test suite=lib/tests/tools.test.sh`

- [ ] **Step 1:** create `lib/tests/tools-stub.sh`:

````bash
#!/usr/bin/env bash
# lib/tests/tools-stub.sh — sourced by the suites that must not depend on the
# tools of the machine. Reads ROOT.

# tools_stub <dir> [<name left out>]: one mute program per row of lib/tools.sh
tools_stub() {
  local name
  mkdir -p "$1" || exit 1
  while read -r name; do
    [ "$name" != "${2:-}" ] || continue
    printf '#!/bin/sh\nexit 0\n' > "$1/$name" && chmod +x "$1/$name" || exit 1
  done < <(sed -n '/^TOOLS_TABLE=(/,/^)/p' "$ROOT/lib/tools.sh" \
    | sed -n "s/^  ['\"]\([^|]*\)|.*/\1/p")
  # a machine without timeout runs this one for real
  [ ! -e "$1/timeout" ] || printf '#!/bin/sh\nshift\nexec "$@"\n' > "$1/timeout"
}
````

  and `lib/tests/tools.test.sh`:

````bash
#!/usr/bin/env bash
# lib/tests/tools.test.sh — lib/tools.sh: levels, the one-line diagnosis, the
# rows of doctor, the bun and rtk links. Throwaway HOME, PATH made of stubs:
# nothing of the machine decides a verdict.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
LIB="$ROOT/lib/tools.sh"
WORK="$(mktemp -d)" || exit 1
WORK="$(cd "$WORK" && pwd -P)"
trap 'chmod u+w "$WORK"/*/.local 2>/dev/null; rm -rf "$WORK"' EXIT
pass=0; fail=0
check() {
  if [ "$2" = "$3" ]; then pass=$((pass+1)); echo "PASS $1"
  else fail=$((fail+1)); printf 'FAIL %s: got[%s] want[%s]\n' "$1" "$2" "$3"; fi
}
has() { case "$1" in *"$2"*) echo 1 ;; *) echo 0 ;; esac; }
exe() {
  mkdir -p "${1%/*}" && printf '#!/bin/sh\nexit 0\n' > "$1" && chmod +x "$1"
}
rows() { sed -n '/^TOOLS_TABLE=(/,/^)/p' "$LIB" | sed -n "s/^  ['\"]//p"; }
# shellcheck source=lib/tests/tools-stub.sh disable=SC1091
. "$ROOT/lib/tests/tools-stub.sh" || exit 1
ALL="$WORK/all"; N="$WORK/none"; tools_stub "$ALL"
# but <name> → a PATH with every tool but this one
but() { tools_stub "$WORK/but-$1" "$1"; echo "$WORK/but-$1"; }
# tl <home> <PATH> <plain> <verb>...: a run where only the stubs exist
tl() {
  local h="$1" p="$2" packs="$3"; shift 3
  HOME="$h" PATH="$p" PROFILE_PLAIN="$packs" "$BASH" "$LIB" "$@" 2>&1
}
GSTACK='pack-gstack-dev=on'
H="$WORK/h"; mkdir -p "$H"
B="$WORK/hb"; exe "$B/.bun/bin/bun"

# ── the line ──────────────────────────────────────────────────────────────
check all-well "$(tl "$H" "$ALL" "$GSTACK" problems)" ""
check python3-missing "$(tl "$H" "$(but python3)" "" start)" \
  "tools: python3 (missing: the verification gates) → make doctor"
check bun-needed "$(tl "$H" "$(but bun)" "$GSTACK" start)" \
  "tools: bun (missing: gstack, /memory-feedback, some tests) \
→ make doctor"
check bun-unreachable "$(tl "$B" "$(but bun)" "$GSTACK" start)" \
  "tools: bun (not on PATH: gstack, /memory-feedback, some tests) \
→ make doctor"
C="$WORK/hc"; exe "$C/.cargo/bin/cargo"; exe "$C/.cargo/bin/rtk"
check rtk-unreachable "$(tl "$C" "$(but rtk)" "" start)" \
  "tools: rtk (not on PATH: output compression) → make doctor"
# rustup leaves cargo there on purpose, and nothing needs it every day
check optional-unreachable-silent "$(tl "$C" "$(but cargo)" "" problems)" ""
check bun-pack-off "$(tl "$B" "$(but bun)" pack-gstack-dev=off start)" ""
check bun-no-profile "$(tl "$B" "$(but bun)" "" start)" ""
check bun-other-pack "$(tl "$B" "$(but bun)" xpack-gstack-dev=on start)" ""
check helper-not-at-start "$(tl "$H" "$(but semgrep)" "" start)" ""
check helper-in-problems "$(tl "$H" "$(but semgrep)" "" problems)" \
  "tools: semgrep (missing: half of the security gate) → make doctor"
check optional-silent "$(tl "$H" "$(but gh)" "" problems)" ""
# a PATH that leads nowhere: no program is needed to answer
check several "$(tl "$H" "$N" "" start)" "tools: git (missing), jq (missing), \
python3 (missing), node (missing), claude (missing) → make doctor"
out="$(tl "$H" "$N" "$GSTACK"$'\n'pack-design=on problems)"
check longest "$([ "${#out}" -le 160 ] && has "$out" '… → make doctor')" 1
D="$(but jq)"; mkdir -p "$D/jq"
check folder-is-no-tool "$(has "$(tl "$H" "$D" "" start)" 'jq (missing')" 1
D="$(but git)"; printf 'x' > "$D/git"
check not-executable-is-no-tool \
  "$(has "$(tl "$H" "$D" "" start)" 'git (missing')" 1
D="$(but node)"; ln -sf "$WORK/gone" "$D/node"
check dangling-is-no-tool "$(has "$(tl "$H" "$D" "" start)" 'node (missing')" 1

# ── the table ─────────────────────────────────────────────────────────────
PACKS="$(sed -n "s/^GSTACK_PACKS='\(.*\)'/\1/p" "$LIB")"
bad=""; known="$(bash "$ROOT/lib/profile.sh" current --plain)"
while IFS= read -r row; do
  row="${row/\$GSTACK_PACKS/$PACKS}"
  cells="${row//[^|]/}"; [ "${#cells}" = 4 ] || bad="$bad ${row%%|*}:cells"
  need="${row#*|}"; need="${need%%|*}"
  case "$need" in core|helper|optional) continue ;; esac
  for p in ${need//,/ }; do
    case "$known" in *"$p="*) ;; *) bad="$bad $p" ;; esac
  done
done < <(rows)
check table-sound "$bad" ""

# ── the rows of doctor ────────────────────────────────────────────────────
TAB="$(printf '\t')"
# line <text of tools.sh all> <name>: the row of this tool
line() { printf '%s\n' "$1" | grep -E "$TAB$2($TAB| )"; }
out="$(tl "$H" "$ALL:$H/.local/bin" "$GSTACK" all)"
check all-ok "$(printf '%s\n' "$out" | grep -vc "^ok$TAB")" 0
check all-lists "$(printf '%s\n' "$out" | wc -l | tr -d ' ')" \
  "$(rows | wc -l | tr -d ' ')"
check all-ok-row "$(line "$out" python3)" \
  "ok${TAB}python3${TAB}core${TAB}the verification gates"
out="$(tl "$H" "$(but python3):$H/.local/bin" "" all)"
check all-python3 "$(line "$out" python3)" "required${TAB}python3 not \
installed, stops: the verification gates: your package manager"
check all-no-packs "$(has "$out" "degraded${TAB}active packs unknown")" 1
out="$(tl "$B" "$(but bun)" "$GSTACK" all)"
BUN_ROW="unreachable${TAB}bun is in ~/.bun/bin only, not on every PATH, stops: \
gstack, /memory-feedback, some tests: make link"
check all-bun "$(line "$out" bun)" "$BUN_ROW"
check all-local-bin "$(has "$out" '.local/bin is not on the PATH')" 1
check all-packs-known "$(has "$out" 'active packs unknown')" 0
# a terminal that has the folder of the installer: the sessions have it not
out="$(tl "$B" "$(but bun):$B/.bun/bin" "$GSTACK" all)"
check all-bun-terminal "$(line "$out" bun)" "$BUN_ROW"
check start-bun-terminal \
  "$(tl "$B" "$(but bun):$B/.bun/bin" "$GSTACK" start)" ""
out="$(tl "$H" "$(but bun):$H/.local/bin" pack-gstack-dev=off all)"
check all-bun-off "$(line "$out" bun)" "optional${TAB}bun not installed \
(optional: gstack, /memory-feedback, some tests): make plugin"
out="$(tl "$B" "$(but bun)" pack-gstack-dev=off all)"
check all-bun-off-there "$(line "$out" bun)" "optional${TAB}bun is in \
~/.bun/bin only, not on every PATH (optional: gstack, /memory-feedback, some \
tests): make link"

# ── the link ──────────────────────────────────────────────────────────────
# lk <home> <PATH>: the real readlink, mkdir and ln behind the stubs
SYS="$WORK/sys"; mkdir "$SYS"
for t in readlink mkdir ln; do ln -s "$(command -v "$t")" "$SYS/$t"; done
lk() { tl "$1" "$2:$SYS" "" link; }
home() { exe "$WORK/$1/.bun/bin/bun"; echo "$WORK/$1"; }
target() { readlink "$1/.local/bin/bun" 2>/dev/null; }
L="$(home 'l 1')"
check link-made "$(lk "$L" "$N")" "🔗 bun linked: $L/.local/bin/bun"
check link-target "$(target "$L")" "$L/.bun/bin/bun"
check link-again-silent "$(lk "$L" "$N")" ""
check link-off-path "$(line "$(tl "$L" "$(but bun)" "$GSTACK" all)" bun \
  | grep -c ': add ~/.local/bin to the PATH$')" 1
L="$(home l2)"
check link-installer-path "$(has "$(lk "$L" "$L/.bun/bin")" 'bun linked')" 1
L="$(home l3)"; exe "$WORK/other/bun"
check link-elsewhere-silent "$(lk "$L" "$WORK/other")" ""
check link-elsewhere-none "$(target "$L")" ""
L="$(home l4)"; exe "$L/.local/bin/bun"; echo mine >> "$L/.local/bin/bun"
cp "$L/.local/bin/bun" "$WORK/before"
check link-foreign-said "$(has "$(lk "$L" "$N")" 'not our link: kept')" 1
check link-foreign-kept \
  "$(cmp "$L/.local/bin/bun" "$WORK/before" && echo same)" same
L="$(home l5)"; mkdir -p "$L/.local/bin"
ln -s "$WORK/gone" "$L/.local/bin/bun"
check link-dangling-said "$(has "$(lk "$L" "$N")" 'not our link: kept')" 1
check link-dangling-kept "$(target "$L")" "$WORK/gone"
L="$(home l6)"; lk "$L" "$N" >/dev/null; rm "$L/.bun/bin/bun"
check link-ours-gone "$(has "$(lk "$L" "$N")" 'which is gone: kept')" 1
check link-ours-gone-kept "$(target "$L")" "$L/.bun/bin/bun"
L="$(home l7)"; mkdir -p "$L/.local/bin"
ln -s ../../.bun/bin/bun "$L/.local/bin/bun"
check link-relative-silent "$(lk "$L" "$N")" ""
L="$WORK/l8"; mkdir -p "$L"
check link-no-bun "$(lk "$L" "$N")$(ls -A "$L")" ""
L="$(home l9)"; mkdir -p "$L/.local"; chmod 555 "$L/.local"
[ "$(id -u)" = 0 ] \
  || check link-not-writable "$(has "$(lk "$L" "$N")" 'cannot create')" 1
L="$WORK/l10"; exe "$L/.cargo/bin/rtk"
check link-rtk "$(lk "$L" "$N")" "🔗 rtk linked: $L/.local/bin/rtk"

# ── command line ──────────────────────────────────────────────────────────
bash "$LIB" nope >/dev/null 2>&1; check usage "$?" 2

echo "PASS=$pass FAIL=$fail"
[ "$fail" -eq 0 ]
````

  Run the suite: red, `lib/tools.sh` does not exist.

- [ ] **Step 2:** create `lib/tools.sh`, mode 755:

````bash
#!/usr/bin/env bash
# lib/tools.sh — the external tools this configuration needs: one table.
#
#   bash ~/.claude/lib/tools.sh start     session start: one line, or nothing
#                               problems  the same, helpers included
#                               all       doctor.sh: one line per tool
#                               link      link.sh: bun and rtk in ~/.local/bin
#
# Called, never sourced: a fault here stops none of its readers. The diagnosis
# runs shell builtins only: no process, no network, no --version.
# Active packs: PROFILE_PLAIN when set (the session start has it), else
# `profile.sh current --plain`. Unknown packs count as off.
set -uo pipefail

GSTACK_PACKS='pack-gstack-dev,pack-gstack-browser,pack-gstack-design'
# name|need|folder under $HOME its installer uses|what stops without it|get it
# need: core (every session), helper (always on, blocks nothing), optional, or
# the packs it serves.
TOOLS_TABLE=(
  'git|core||every branch and commit|your package manager'
  'jq|core||the guard hooks, the profiles|your package manager'
  'python3|core||the verification gates|your package manager'
  'node|core||npm tools, web checks|your package manager (18 or later)'
  'claude|core|.local/bin|headless checks, mods|https://code.claude.com'
  'timeout|helper||the time bounds of checks|coreutils'
  'rtk|helper|.cargo/bin|output compression|make plugin'
  'semgrep|helper|.local/bin|half of the security gate|make plugin'
  'gitleaks|helper||the secret scan of commits|your package manager'
  "bun|$GSTACK_PACKS|.bun/bin|gstack, /memory-feedback, some tests|make plugin"
  '21st|pack-design|.local/bin|the component catalog|make plugin'
  'npm|optional||installs of npm tools|your package manager'
  'shellcheck|optional|.local/bin|the lint of this repository|make plugin'
  'ctx7|optional|.local/bin|docs of fast libraries|npm install -g ctx7'
  'graphify|optional|.local/bin|the code graph|pipx install graphifyy'
  'gsd|optional|.local/bin|GSD milestones|npm install -g gsd-pi'
  'pipx|optional||installs of Python tools|your package manager'
  'cargo|optional|.cargo/bin|building RTK from source|https://rustup.rs'
  'gh|optional||GitHub pull requests|your package manager'
  'docker|optional||the docker part of disk-clean|your package manager'
)

pack_on() {   # <packs> <plain>: one of these packs is on
  local pack rest="$1,"
  while [ -n "$rest" ]; do
    pack="${rest%%,*}"; rest="${rest#*,}"
    case $'\n'"$2"$'\n' in *$'\n'"$pack=on"$'\n'*) return 0 ;; esac
  done
  return 1
}

# A row is left in NAME NEED DIR STOPS GET, not printed: reading a printed
# answer would start one process per tool at each session start.
read_row() {   # <row>
  local rest="$1"
  NAME="${rest%%|*}"; rest="${rest#*|}"
  NEED="${rest%%|*}"; rest="${rest#*|}"
  DIR="${rest%%|*}"; rest="${rest#*|}"
  STOPS="${rest%%|*}"; GET="${rest#*|}"
}

# `type -P` also answers for a file that cannot run, and leaves no folder out.
on_path() {   # <name> [<folder left out>]
  local dir rest="$PATH:"
  while [ -n "$rest" ]; do
    dir="${rest%%:*}"; rest="${rest#*:}"; dir="${dir:-.}"
    if [ ! -f "$dir/$1" ] || [ ! -x "$dir/$1" ]; then continue; fi
    if [ -z "${2:-}" ] || [ ! "$dir" -ef "$2" ]; then return 0; fi
  done
  return 1
}

# Installed into a folder that some shells have on their PATH and some have not
# (BLK-016): `link` gives these a place in ~/.local/bin.
linkable() { case "$NAME" in bun|rtk) return 0 ;; *) return 1 ;; esac; }

# → LEVEL of the row: ok, required, degraded (a helper), needed (its pack is
# on), unreachable (one of these, but in its folder), optional (its packs off
# included). FOUND: it is in its folder.
judge() {   # <plain> [<folder left out>]
  LEVEL=ok; FOUND=""
  if on_path "$NAME" "${2:-}"; then return; fi
  if [ -n "$DIR" ] && [ -f "$HOME/$DIR/$NAME" ] \
    && [ -x "$HOME/$DIR/$NAME" ]; then FOUND=1; fi
  LEVEL=optional
  case "$NEED" in
    core) LEVEL=required ;;
    helper) LEVEL=degraded ;;
    optional) ;;
    *) if pack_on "$NEED" "$1"; then LEVEL=needed; fi ;;
  esac
  if [ -n "$FOUND" ] && [ "$LEVEL" != optional ]; then LEVEL=unreachable; fi
}

# One tool at these levels: what stops. Several: their names. None: nothing.
tools_line() {   # <plain> <levels, blank separated>
  local row word names="" text="" count=0
  for row in "${TOOLS_TABLE[@]}"; do
    read_row "$row"; judge "$1"
    case " $2 " in *" $LEVEL "*) ;; *) continue ;; esac
    word="${FOUND:+not on PATH}"; word="${word:-missing}"
    count=$((count + 1)); text="$NAME ($word: $STOPS)"
    names="$names${names:+, }$NAME ($word)"
  done
  if [ "$count" -gt 1 ]; then text="$names"; fi
  if [ "${#text}" -gt 130 ]; then text="${text:0:129}…"; fi
  if [ -n "$text" ]; then printf 'tools: %s → make doctor\n' "$text"; fi
}

explain() {   # what doctor says of a row that is not ok
  local where="not installed" repair="$GET"
  if [ -n "$FOUND" ]; then
    where="is in ~/$DIR only, not on every PATH"
    repair="add ~/$DIR to the PATH"
    if linkable; then repair="make link"; fi
    if linkable && [ -e "$HOME/.local/bin/$NAME" ]; then
      repair="add ~/.local/bin to the PATH"
    fi
  fi
  if [ "$LEVEL" = optional ]; then where="$where (optional: $STOPS)"
  else where="$where, stops: $STOPS"; fi
  echo "$NAME $where: $repair"
}

# A tool that answers: ok, name, need, what stops. The others: level, text. The
# folder bun and rtk are installed into proves nothing here: doctor often runs
# in a terminal that has it, and the sessions have not.
tools_all() {   # <plain>
  local row skip
  for row in "${TOOLS_TABLE[@]}"; do
    read_row "$row"
    skip=""; if linkable; then skip="$HOME/$DIR"; fi
    judge "$1" "$skip"
    if [ "$LEVEL" = ok ]; then
      printf 'ok\t%s\t%s\t%s\n' "$NAME" "$NEED" "$STOPS"
    else printf '%s\t%s\n' "$LEVEL" "$(explain)"; fi
  done
  if [ -z "$1" ]; then
    printf 'degraded\t%s\n' "active packs unknown (profile.sh gave no answer): \
their tools are listed as optional"
  fi
  case ":$PATH:" in
    *":$HOME/.local/bin:"*) ;;
    *) printf 'degraded\t%s\n' "$HOME/.local/bin is not on the PATH: the \
links made there (bun, rtk) are not found" ;;
  esac
}

# ~/.local/bin/<name> → the file its installer left. Only into a free place, and
# never -f: a file born in between makes ln fail.
link_tool() {
  local src="$HOME/$DIR/$NAME" dst="$HOME/.local/bin/$NAME"
  if [ -L "$dst" ] && [ ! -e "$dst" ] && [ "$(readlink "$dst")" = "$src" ]; then
    echo "⚠️  $dst points to $src, which is gone: kept."
    echo "    Install $NAME again (make plugin), or remove the link."
  elif [ ! -f "$src" ] || [ ! -x "$src" ] || [ "$dst" -ef "$src" ]; then
    return 0
  elif [ -e "$dst" ] || [ -L "$dst" ]; then
    echo "⚠️  $dst exists and is not our link: kept."
    echo "    To use $src instead, move it away and run make link."
  elif on_path "$NAME" "$HOME/$DIR"; then
    return 0
  elif mkdir -p "$HOME/.local/bin" 2>/dev/null \
    && ln -s "$src" "$dst" 2>/dev/null; then
    echo "🔗 $NAME linked: $dst"
  else
    echo "⚠️  cannot create $dst: $NAME stays out of the PATH"
  fi
}

tools_link() {
  local row
  for row in "${TOOLS_TABLE[@]}"; do
    read_row "$row"
    if linkable; then link_tool; fi
  done
}

active_packs() {
  if [ -n "${PROFILE_PLAIN+set}" ]; then printf '%s\n' "$PROFILE_PLAIN"
  else
    bash "$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)/profile.sh" \
      -C "$PWD" current --plain 2>/dev/null
  fi
}

main() {
  local soon="required needed unreachable"
  case "$*" in
    start) tools_line "$(active_packs)" "$soon" ;;
    problems) tools_line "$(active_packs)" "$soon degraded" ;;
    all) tools_all "$(active_packs)" ;;
    link) tools_link ;;
    *) echo "usage: tools.sh {start|problems|all|link}" >&2; return 2 ;;
  esac
}
main "$@"
````

- [ ] **Step 3:** run the suite: `FAIL=0`. `shellcheck lib/tools.sh
  lib/tests/tools-stub.sh lib/tests/tools.test.sh`: silent.
- [ ] **Step 4:** commit the three files: `feat(tools): one table of the external
  tools, and what stops without each`

### Task 2: the three readers

**Files:**
- Modify: `hooks/session-start.sh`, `lib/orchestration.sh`, `doctor.sh` (§ 3
  Prerequisites, four blocks of § 4), `lib/detect-plugins.sh` (header only)
- Test: `lib/tests/session-banner.test.sh`, `lib/tests/session-digest.test.sh`,
  `lib/tests/orchestration.test.sh`, `lib/tests/tools.test.sh`

**Interfaces:**
- Consumes: the verbs and `tools_stub` of Task 1.

**Suites:** `lib/tests/session-banner.test.sh`,
`lib/tests/session-digest.test.sh`, `lib/tests/orchestration.test.sh`,
`lib/tests/orchestrate-flow.test.sh`, `lib/tests/tools.test.sh`

- [ ] **Step 1, tests.** In `session-digest.test.sh`, five counts of `make
  doctor` become counts of the banner's own row (`make doctor  full`): the new
  line names `make doctor` too, and these runs have few tools on their PATH.

````diff
diff --git a/lib/tests/orchestration.test.sh b/lib/tests/orchestration.test.sh
index fb62d12..765d74c 100644
--- a/lib/tests/orchestration.test.sh
+++ b/lib/tests/orchestration.test.sh
@@ -118,6 +118,10 @@ run "$d" snapshot; want usage-snapshot-args 2 usage
 
 # ── preflight ─────────────────────────────────────────────────────────────
 export CLAUDE_PID=$$
+# every tool answers, whatever the machine lacks
+# shellcheck source=lib/tests/tools-stub.sh
+. "$ROOT/lib/tests/tools-stub.sh" || exit 1
+tools_stub "$WORK/tools"; PATH="$PATH:$WORK/tools"
 d="$(mk_repo pre)"
 run "$d" preflight; want preflight-clean 0 "OK "
 lacks preflight-no-stop "STOP "
@@ -126,6 +130,26 @@ want preflight-push 0 "INFO push"
 want preflight-machine 0 "cores"
 want preflight-state 0 "INFO state"
 
+# beside a tools.sh that has something to say, then one that is broken, then
+# none: a warning at most, never a stop
+mkdir "$WORK/lib"
+for f in "$ROOT"/lib/*; do
+  [ "${f##*/}" = tools.sh ] || ln -s "$f" "$WORK/lib/"
+done
+cp "$LIB" "$WORK/lib.orchestration"; rm "$WORK/lib/orchestration.sh"
+mv "$WORK/lib.orchestration" "$WORK/lib/orchestration.sh"
+pre_tools() {
+  out="$(cd "$d" && bash "$WORK/lib/orchestration.sh" preflight 2>&1)"; rc=$?
+}
+echo 'echo "tools: $1 in $PWD → make doctor"' > "$WORK/lib/tools.sh"
+pre_tools; want preflight-tools 0 "WARN tools: problems in $d → make doctor"
+lacks preflight-tools-no-stop "STOP "
+echo 'exit 2' > "$WORK/lib/tools.sh"
+pre_tools; want preflight-tools-broken 0 "OK "
+rm "$WORK/lib/tools.sh"
+pre_tools; want preflight-no-tools 0 "OK "
+lacks preflight-no-tools-mute "WARN "
+
 mkdir -p "$WORK/plain"
 run "$WORK/plain" preflight; want stop-not-repo 2 "STOP repo"
 
diff --git a/lib/tests/session-banner.test.sh b/lib/tests/session-banner.test.sh
index 0a6b9eb..23962cf 100644
--- a/lib/tests/session-banner.test.sh
+++ b/lib/tests/session-banner.test.sh
@@ -136,6 +136,34 @@ ao="$(row '✅ ON' "$out")"; ao="${ao#*: }"; ao="${ao%│}"
 ao="${ao%"${ao##*[![:space:]]}"}"
 check SB7-empty-list-rtk-only "$ao" rtk
 
+# SB12: the line on the tools. All of them there: not a word. Then beside a
+# tools.sh that has something to say, one that is broken, none.
+# shellcheck source=lib/tests/tools-stub.sh
+. "$ROOT/lib/tests/tools-stub.sh" || exit 1
+tools_stub "$WORK/tools"
+out="$(PATH="$PATH:$WORK/tools" banner h1 pfull)"
+check SB12-all-well "$(grep -c '^tools:' <<<"$out")" 0
+mkdir -p "$WORK/sb12/hooks" "$WORK/sb12/lib"
+cp "$SS" "$WORK/sb12/hooks/" || exit 1
+for f in "$ROOT"/lib/*; do
+  [ "${f##*/}" = tools.sh ] || ln -s "$f" "$WORK/sb12/lib/"
+done
+# beside: the hook run from there → its output, then its return code
+beside() {
+  (cd "$WORK/pdev" && HOME="$WORK/h1" \
+    bash "$WORK/sb12/hooks/session-start.sh" </dev/null 2>/dev/null
+    echo "rc=$?")
+}
+none="$(beside)"
+check SB12-no-lib "$(has "$none" '🩺 make doctor')/${none##*$'\n'}" 1/rc=0
+echo 'exit 2' >"$WORK/sb12/lib/tools.sh"
+check SB12-broken-lib "$(beside)" "$none"
+cat >"$WORK/sb12/lib/tools.sh" <<'EOF'
+echo "tools: $1, $(head -1 <<<"$PROFILE_PLAIN")"
+EOF
+said="$(diff <(echo "$none") <(beside) | sed -n 's/^> //p')"
+check SB12-line "$said" "tools: start, profile=dev"
+
 # SB8: no hook run of this suite called the claude CLI (BLK-043)
 check SB8-no-claude-calls "$(claude_stub_calls)" 0
 
diff --git a/lib/tests/session-digest.test.sh b/lib/tests/session-digest.test.sh
index e5dbf5f..2fa163e 100644
--- a/lib/tests/session-digest.test.sh
+++ b/lib/tests/session-digest.test.sh
@@ -215,19 +215,19 @@ blk "$p" 1 open "Never shown"
 printf '#!/usr/bin/env bash\nexit 2\n' > "$WORK/sd9/lib/memory.sh"
 out=$(run "$p" - "$S9"); rc=$?
 check SD9a-exit2-rc "$rc" 0
-check SD9a-banner "$(printf '%s' "$out" | grep -c 'make doctor')" 1
+check SD9a-banner "$(printf '%s' "$out" | grep -c 'make doctor  full')" 1
 check SD9a-unknown "$(printf '%s\n' "$out" | grep -c -x -- '- open: unknown (memory.sh index failed)')" 1
 printf '#!/usr/bin/env bash\nprintf "| BLK-1 |\\n| BLK-2 | x\\n| BLK-3 | d | t | weird |\\ngarbage\\n"\n' \
   > "$WORK/sd9/lib/memory.sh"
 out=$(run "$p" - "$S9"); rc=$?
 check SD9b-malformed-rc "$rc" 0
-check SD9b-banner "$(printf '%s' "$out" | grep -c 'make doctor')" 1
+check SD9b-banner "$(printf '%s' "$out" | grep -c 'make doctor  full')" 1
 check SD9b-unknown "$(printf '%s\n' "$out" | grep -c -x -- '- open: unknown (memory.sh index failed)')" 1
 check SD9b-not-none "$(printf '%s\n' "$out" | grep -c -x -- '- open: none')" 0
 p=$(mkproj sd9d); mkdir "$p/.claude/memory/blockers.md"
 out=$(run "$p" -); rc=$?
 check SD9c-dir-rc "$rc" 0
-check SD9c-banner "$(printf '%s' "$out" | grep -c 'make doctor')" 1
+check SD9c-banner "$(printf '%s' "$out" | grep -c 'make doctor  full')" 1
 check SD9c-unknown "$(printf '%s\n' "$out" | grep -c -x -- '- open: unknown (memory.sh index failed)')" 1
 check SD9c-not-none "$(printf '%s\n' "$out" | grep -c -x -- '- open: none')" 0
 
@@ -279,7 +279,7 @@ done
 p=$(mkproj sd10); blk "$p" 1 open "Hidden"
 out=$(cd "$p" && PATH="$bin" bash "$SS" <"$WORK/resume.json" 2>/dev/null)
 check SD10-no-jq-no-digest "$(printf '%s' "$out" | grep -c 'memory digest:')" 0
-check SD10-no-jq-banner "$(printf '%s' "$out" | grep -c 'make doctor')" 1
+check SD10-no-jq-banner "$(printf '%s' "$out" | grep -c 'make doctor  full')" 1
 check SD10-jq-really-absent "$(PATH="$bin" command -v jq | wc -l | tr -d ' ')" 0
 
 # SD11: the digest section stays bash 3.2 safe (macOS)
@@ -302,7 +302,7 @@ out=$(run "$p" - "$S9"); rc=$?
 t1=$(now_ms)
 check SD12-hang-bounded "$([ $((t1 - t0)) -lt 3500 ] && echo yes || echo no)" yes
 check SD12-rc "$rc" 0
-check SD12-banner "$(printf '%s' "$out" | grep -c 'make doctor')" 1
+check SD12-banner "$(printf '%s' "$out" | grep -c 'make doctor  full')" 1
 check SD12-unknown "$(printf '%s\n' "$out" | grep -c -x -- '- open: unknown (memory.sh index failed)')" 1
 
 # SD16: a memory.sh whose `check` hangs costs under 3.5 s, exit 0
````

  In `tools.test.sh`, before `# ── the link ──…`:

````bash
# ── the section of doctor.sh ──────────────────────────────────────────────
# Run alone, on stubs that say a version: V before the mute ones, and of the
# real tools only what the section itself calls.
{
  echo 'set -euo pipefail'; printf 'REPO=%q\n' "$ROOT"
  cat <<'EOF'
pass() { echo "P $1"; }; fail() { echo "F $1"; }
warn() { echo "W $1"; }; info() { echo "I $1"; }
EOF
  sed -n '/^# 3\. Prerequisites/,/^# 4\. Key plugins/p' "$ROOT/doctor.sh"
  echo 'echo END'
} > "$WORK/doctor.sh"
sed "s|^REPO=.*|REPO=$WORK/nowhere|" "$WORK/doctor.sh" > "$WORK/lost.sh"
REAL="$WORK/real"; mkdir "$REAL"
for t in bash sed mktemp rm; do ln -s "$(command -v "$t")" "$REAL/$t"; done
# says <folder> <name> <sh body>: a stub that answers
says() {
  exe "$WORK/$1/$2"; printf '#!/bin/sh\n%s\n' "$3" > "$WORK/$1/$2"
}
says v git 'echo git version 2.50.1'
says old node 'echo v16.2.0'; says bad python3 'exit 1'; says bad cargo 'exit 1'
# doc <home> <PATH> [script]: its rows on the stubs
doc() {
  HOME="$1" PATH="$WORK/v:$2:$1/.local/bin:$REAL" PROFILE_PLAIN="$GSTACK" \
    "$BASH" "$WORK/${3:-doctor}.sh" 2>&1
}
row() { printf '%s\n' "$1" | grep -cFx -- "$2"; }
out="$(doc "$H" "$ALL")"
check doctor-git "$(row "$out" 'P git 2.50.1')" 1
check doctor-no-version-said "$(row "$out" 'P claude')" 1
check doctor-all-well "$(printf '%s\n' "$out" | grep -c '^[FWI] ')" 0
check doctor-every-tool "$(printf '%s\n' "$out" | grep -c '^P ')" \
  "$(rows | wc -l | tr -d ' ')"
out="$(doc "$B" "$(but bun)")"
check doctor-bun "$(row "$out" "W ${BUN_ROW#*"$TAB"}")" 1
out="$(doc "$H" "$(but python3)")"
check doctor-python3-missing "$(row "$out" "F python3 not installed, stops: \
the verification gates: your package manager")" 1
check doctor-optional "$(row "$(doc "$H" "$(but gh)")" "I gh not installed \
(optional: GitHub pull requests): your package manager")" 1
out="$(doc "$H" "$WORK/bad:$ALL")"
check doctor-python3-broken "$(row "$out" "F python3 is there and does not run \
($WORK/bad/python3), stops: the verification gates")" 1
check doctor-cargo-broken "$(row "$out" "W cargo is there and does not run \
($WORK/bad/cargo), stops: building RTK from source")" 1
check doctor-broken-goes-on "$(row "$out" END)" 1
out="$(doc "$H" "$WORK/old:$ALL")"
check doctor-node-old "$(printf '%s\n' "$out" | grep ' node')" \
  'W node 16.2.0: 18 or later is needed'
out="$(doc "$H" "$ALL" lost)"
check doctor-no-answer \
  "$(row "$out" 'F lib/tools.sh gave no answer: the tools are not checked')" 1
check doctor-no-answer-goes-on "$(row "$out" END)" 1
````

  Run the suites. Red: `SB12-line`, `preflight-tools`, the `doctor-*` cases. The
  other `SB12-*` and `preflight-*` ones are green before and after: they hold
  that nothing else moves.

- [ ] **Step 2, the readers:**

````diff
diff --git a/doctor.sh b/doctor.sh
index b7907ca..02ce4ef 100644
--- a/doctor.sh
+++ b/doctor.sh
@@ -234,49 +234,46 @@ echo ""
 # ────────────────────────────────────────────────────────────
 echo "── Prerequisites ──"
 
-if command -v git &>/dev/null; then
-  pass "git $(git --version | awk '{print $3}')"
-else
-  fail "git not found"
-fi
-
-if command -v node &>/dev/null; then
-  NODE_VER=$(node --version | sed 's/v//' | cut -d. -f1)
-  if [ "$NODE_VER" -ge 18 ]; then
-    pass "Node.js $(node --version)"
+# Presence, need and repair come from lib/tools.sh. Here a tool that answers is
+# run once: its version, or that it is there and does not work.
+tool_row() {   # <name> <need> <what stops>
+  local version="" major
+  case "$1" in
+    git|jq|python3|node|claude|gsd|cargo)
+      if ! version="$("$1" --version </dev/null 2>/dev/null)"; then
+        tool_broken "$@"; return
+      fi
+      version="$(sed -n '1s/^[^0-9]*\([0-9][^ ]*\).*/ \1/p' <<< "$version")" ;;
+  esac
+  major="${version# }"; major="${major%%.*}"
+  if [ "$1" = node ] && [ "${major:-18}" -lt 18 ]; then
+    warn "node$version: 18 or later is needed"
   else
-    warn "Node.js $(node --version) — need >=18"
+    pass "$1$version"
   fi
-else
-  fail "Node.js not found"
-fi
-
-if command -v jq &>/dev/null; then
-  pass "jq $(jq --version 2>/dev/null | sed 's/^jq-//')"
-else
-  fail "jq not found: statusline, rtk-rewrite, code-limits and push-guard hooks require it"
-fi
-
-if command -v cargo &>/dev/null; then
-  pass "Cargo $(cargo --version | awk '{print $2}')"
-else
-  # Cargo does NOT gate RTK: RTK ships as a prebuilt binary and detect_rtk finds
-  # it via ~/.cargo/bin or ~/.local/bin (RTK status is shown under Plugins).
-  # Cargo is only the Rust toolchain to BUILD RTK from source → optional, info.
-  info "Cargo not found (optional — only needed to build RTK from source)"
-fi
-
-if command -v python3 &>/dev/null; then
-  pass "Python $(python3 --version | awk '{print $2}')"
-else
-  warn "Python3 not found"
-fi
-
-if command -v claude &>/dev/null; then
-  pass "Claude Code $(claude --version 2>/dev/null | head -1 || echo 'installed')"
-else
-  fail "Claude Code not found — install from https://code.claude.com"
-fi
+}
+tool_broken() {   # <name> <need> <what stops>
+  local said
+  said="$1 is there and does not run ($(type -P "$1")), stops: $3"
+  if [ "$2" = core ]; then fail "$said"; else warn "$said"; fi
+}
+tool_rows() {
+  local rows level text need stops
+  if ! rows="$(bash "$REPO/lib/tools.sh" all 2>/dev/null)" \
+    || [ -z "$rows" ]; then
+    fail "lib/tools.sh gave no answer: the tools are not checked"
+    return
+  fi
+  while IFS=$'\t' read -r level text need stops; do
+    case "$level" in
+      ok) tool_row "$text" "$need" "$stops" ;;
+      required) fail "$text" ;;
+      optional) info "$text" ;;
+      *) warn "$text" ;;
+    esac
+  done <<< "$rows"
+}
+tool_rows
 
 echo ""
 
@@ -285,36 +282,12 @@ echo ""
 # ────────────────────────────────────────────────────────────
 echo "── Plugins ──"
 
-if detect_rtk; then
-  pass "RTK installed"
-else
-  warn "RTK not installed — run install-plugins.sh"
-fi
-
 if detect_superpowers; then
   pass "superpowers skills linked (brainstorming found); per-skill check under Vendored skills"
 else
   fail "superpowers skills not linked — run: make plugin && make link"
 fi
 
-if detect_context7; then
-  pass "Context7 CLI (ctx7) installed"
-else
-  info "Context7 CLI not installed (optional — needed for fast-evolving libs: npm install -g ctx7)"
-fi
-
-if detect_gsd; then
-  pass "GSD v2 installed ($(gsd --version 2>/dev/null | head -1 || echo 'gsd'))"
-else
-  info "GSD v2 not installed (optional — run: npm install -g gsd-pi)"
-fi
-
-if detect_graphifyy; then
-  pass "Graphifyy installed (graphify CLI)"
-else
-  info "Graphifyy not installed (optional — codebase knowledge graph: pipx install graphifyy)"
-fi
-
 # Higgsfield is optional and off by default: info level, never a warning.
 # The probe, not `command -v`: the npm shim can outlive its binary.
 if higgsfield_cli_ok; then
diff --git a/hooks/session-start.sh b/hooks/session-start.sh
index 2947492..9cc605f 100644
--- a/hooks/session-start.sh
+++ b/hooks/session-start.sh
@@ -296,6 +296,11 @@ printf "│  🎛 %-46s│\n" "$PROFILE_ROW"
 echo "│  🩺 make doctor  full diagnostic                  │"
 echo "└───────────────────────────────────────────────────┘"
 [ -n "$EFFORT_WARN" ] && printf '%s\n' "$EFFORT_WARN"
+# External tools: one line when one that matters is missing, else nothing.
+# PROFILE_PLAIN is exported above.
+_tl_lib="$(dirname "${BASH_SOURCE[0]}")/../lib/tools.sh"
+if [ -r "$_tl_lib" ]; then bash "$_tl_lib" start 2>/dev/null; fi
+unset _tl_lib
 # graphify usage (BDR-125 phase 1): the rules left CLAUDE.global.md, which
 # keeps the 200-file threshold and a one-line reminder; they print where a
 # graph exists.
diff --git a/lib/detect-plugins.sh b/lib/detect-plugins.sh
index d695044..b8b465a 100644
--- a/lib/detect-plugins.sh
+++ b/lib/detect-plugins.sh
@@ -1,7 +1,8 @@
 #!/usr/bin/env bash
 # ============================================================
-# lib/detect-plugins.sh — Single source of truth for plugin detection
+# lib/detect-plugins.sh — what is on, for the banner: plugins, packs, CLIs
 # Sourced by: session-start.sh, doctor.sh, agents/status-reporter.md
+# Which external tool is needed, by whom, and how to get it: lib/tools.sh.
 #
 # detect_* return 0 (detected) or 1 (not detected), silently — callers
 # handle messaging. list_on_plugins prints to stdout.
diff --git a/lib/orchestration.sh b/lib/orchestration.sh
index 065eee0..94dde2c 100644
--- a/lib/orchestration.sh
+++ b/lib/orchestration.sh
@@ -965,6 +965,11 @@ _orch_state_summary() {         # <main root>
   echo "$status, $(printf '%s' "$rows" | awk 'END { print NR }') lot(s)"
 }
 
+_orch_pre_tools() {             # <main root>
+  local line
+  line="$(cd "$1" && bash "$_ORCH_DIR/tools.sh" problems 2>/dev/null)"
+  [ -z "$line" ] || _orch_say WARN tools "${line#tools: }"
+}
 _orch_pre_info() {              # <main root>
   local why
   _orch_say INFO push "$(gitflow_push_mode 2>/dev/null)"
@@ -986,6 +991,7 @@ _orch_pre_all() {               # <main root>
   _orch_pre_compose "$1"
   _orch_pre_include "$1"
   _orch_pre_origin
+  _orch_pre_tools "$1"
   _orch_pre_info "$1"
 }
 
````

  The functions of `lib/detect-plugins.sh` all stay: the banner calls them by
  name (`detect_$plugin`).

- [ ] **Step 3:** the five suites are green. `shellcheck doctor.sh
  hooks/session-start.sh lib/orchestration.sh lib/detect-plugins.sh
  lib/tests/tools.test.sh lib/tests/orchestration.test.sh`: silent. `bash doctor.sh`
  in the worktree prints one line per tool under Prerequisites (it ends in rc 1
  there, as today: the submodules of a worktree are empty).
- [ ] **Step 4:** commit the eight files: `feat(tools): doctor, session start and
  /orchestrate read the same table`

### Task 3: bunx found where bun was linked

**Files:**
- Modify: `lib/gstack-playwright.sh`
- Test: `lib/tests/gstack-playwright.test.sh`

**Interfaces:**
- Produces: nothing new. `gstack_bump_playwright_if_unsupported` runs in the
  shell of `update-all.sh` and `install-plugins.sh`, just before gstack's
  `./setup`, which calls `bun`, then `bunx`.

**Suite:** `make test suite=lib/tests/gstack-playwright.test.sh`

- [ ] **Step 1, tests,** at the end of the test file, before its last `printf`
  line. In its header, `(T1..T28)` becomes `(T1..T29)`. Use the Edit tool.

````bash
# ── T29 — gstack's setup calls bun, then bunx: where the caller's shell finds
# them before and after the bump. P the PATH, H ~/.bun/bin, - nowhere ──
mk_gstack "$tmp/g29" 1.63.0 "x"
cat > "$tmp/t29.sh" <<EOF
#!/usr/bin/env bash
set -euo pipefail
source "$L"
gstack_pw_ostag() { :; }
where() {
  case "\$(command -v "\$1" || true)" in
    "\$ON"/*) printf P ;; "\$HOME"/*) printf H ;; ?*) printf X ;;
    *) printf - ;;
  esac
}
where bun; where bunx; printf '>'
gstack_bump_playwright_if_unsupported "$tmp/g29" >/dev/null
where bun; where bunx
EOF
# cell <name> <tools on the PATH> <tools in ~/.bun/bin>: before>after
cell() {
  local home="$tmp/home $1" on="$tmp/path $1" t
  mkdir -p "$home" "$on"
  for t in $3; do
    mkdir -p "$home/.bun/bin"; cp "$tmp/stubbin/bun" "$home/.bun/bin/$t"
  done
  for t in $2; do cp "$tmp/stubbin/bun" "$on/$t"; done
  [ "$2" != link ] || ln -sf "$home/.bun/bin/bun" "$on/bun"
  HOME="$home" ON="$on" PATH="$on:/usr/bin:/bin" "$BASH" "$tmp/t29.sh" 2>&1
}
check T29-both "$(cell both 'bun bunx' 'bun bunx')" 'PP>PP'
check T29-bun-only "$(cell bun-only bun 'bun bunx')" 'P->PH'
check T29-bun-linked "$(cell bun-linked link 'bun bunx')" 'P->PH'
check T29-bunx-only "$(cell bunx-only bunx 'bun bunx')" '-P>HH'
check T29-none "$(cell none '' 'bun bunx')" '-->HH'
check T29-both-elsewhere "$(cell both-elsewhere 'bun bunx' '')" 'PP>PP'
check T29-no-bunx "$(cell no-bunx bun '')" 'P->P-'
check T29-no-bunx-in-home "$(cell no-bunx-in-home link bun)" 'P->P-'
check T29-no-bun "$(cell no-bun bunx '')" '-P>-P'
check T29-nothing "$(cell nothing '' '')" '-->--'
````

  Run the suite: red on `T29-bun-only` and `T29-bun-linked` only, both
  `got[P->P-]`. The half before `>` proves what each cell claims to have.

- [ ] **Step 2, `gstack_bump_playwright_if_unsupported`:** its `if ! command -v
  bun` block becomes

````bash
  if ! command -v bun >/dev/null 2>&1; then
    export PATH="$HOME/.bun/bin:$PATH"
  elif ! command -v bunx >/dev/null 2>&1; then
    # ./setup calls bunx too; last, so the bun already found stays the one used
    export PATH="$PATH:$HOME/.bun/bin"
  fi
````

- [ ] **Step 3:** the suite, green. `shellcheck lib/gstack-playwright.sh
  lib/tests/gstack-playwright.test.sh`: nothing new against the version before.
- [ ] **Step 4:** commit the two files: `fix(gstack): look for bunx too when bun
  is already on the PATH`

---

### Task 4: the links, the installer, no silent skip

**Files:**
- Modify: `link.sh`, `install-plugins.sh`, `lib/tests/memory.test.sh`,
  `lib/tests/memory-feedback.test.sh`,
  `skills/prune-memory/tests/run-deterministic.sh`
- Test: `lib/tests/tools.test.sh`

**Interfaces:**
- Consumes: `link` of Task 1.

**Suites:** `lib/tests/tools.test.sh`, `lib/tests/rtk-config.test.sh`,
`lib/tests/higgsfield.test.sh`, then the three that need bun, each run twice:
with `~/.bun/bin` in front of the PATH (green), without (red, the message
named).

- [ ] **Step 1, tests,** in `tools.test.sh`, before `# ── command line ──…`:

````bash
# ── the installers ────────────────────────────────────────────────────────
check link-sh-asks \
  "$(grep -c '^bash .*/lib/tools\.sh" link ' "$ROOT/link.sh")" 1
check no-forced-link \
  "$(grep -c 'ln -sf.*\.local/bin' "$ROOT/install-plugins.sh")" 0
# the bun step alone, a bun already in its folder, then one that does not run
{
  cat <<'EOF'
info() { echo "$1"; }; ok() { echo "$1"; }; err() { echo "$1"; }
EOF
  sed -n '/# --- bun (required/,/# Bump gstack.s Playwright/p' \
    "$ROOT/install-plugins.sh"
} > "$WORK/bunstep.sh"
says net curl 'echo DOWNLOAD; exit 1'
bun_step() {
  HOME="$1" PATH="$WORK/net:$1/.local/bin:$REAL" "$BASH" "$WORK/bunstep.sh" 2>&1
}
says i1/.bun/bin bun 'echo 9.9'; says i2/.bun/bin bun 'exit 1'
check bun-not-downloaded "$(bun_step "$WORK/i1")" 'bun 9.9'
mkdir -p "$WORK/i2/.local/bin"
ln -s "$WORK/i2/.bun/bin/bun" "$WORK/i2/.local/bin/bun"
check bun-broken-downloaded "$(has "$(bun_step "$WORK/i2")" DOWNLOAD)" 1
````

  Red: `link-sh-asks`, `no-forced-link`, `bun-not-downloaded`.

- [ ] **Step 2, `link.sh` and `install-plugins.sh`:**

````diff
diff --git a/install-plugins.sh b/install-plugins.sh
index eb436a9..689bf26 100644
--- a/install-plugins.sh
+++ b/install-plugins.sh
@@ -327,7 +327,12 @@ fi
 
 if [ -d "$GSTACK_DIR" ]; then
   # --- bun (required by GStack ./setup) ---
-  if ! command -v bun &>/dev/null; then
+  # Its folder is on no PATH: look there before downloading it again. A bun that
+  # does not run is downloaded again.
+  if "$HOME/.bun/bin/bun" --version &>/dev/null; then
+    export PATH="$HOME/.bun/bin:$PATH"
+  fi
+  if ! bun --version &>/dev/null; then
     info "Installing bun (required by GStack)..."
     BUN_VERSION="1.3.10"
     tmpfile=$(mktemp)
@@ -412,19 +417,7 @@ else
     cargo install --git https://github.com/rtk-ai/rtk
   fi
 fi
-# PATH bridge: cargo installs to ~/.cargo/bin, which hand-managed shell
-# profiles routinely lose (LRN-036 class). This installer sources cargo env
-# so `command -v rtk` passes HERE — but Claude's tool shell never gets that
-# PATH: the rewrite hook then drops every COMPOUND rewrite (it can only
-# absolute-path the string head) and compression silently dies (measured:
-# 6/5070 commands compressed over 30 days). ~/.local/bin is on the standard
-# PATH — bridge with a symlink. Idempotent; -x on a broken link is false,
-# so a stale link self-repairs.
-if [ -x "$HOME/.cargo/bin/rtk" ] && [ ! -x "$HOME/.local/bin/rtk" ]; then
-  mkdir -p "$HOME/.local/bin"
-  ln -sf "$HOME/.cargo/bin/rtk" "$HOME/.local/bin/rtk"
-  ok "rtk bridged into ~/.local/bin (cargo bin dir is not on the tool-shell PATH)"
-fi
+# Its place in ~/.local/bin is made by link.sh (Step 10).
 # Only init if not already configured (avoids overwriting custom RTK config)
 if ! grep -q "rtk" "$HOME/.claude/settings.json" 2>/dev/null; then
   info "Configuring RTK PreToolUse hook (global)..."
diff --git a/link.sh b/link.sh
index b630ff1..799f3c5 100644
--- a/link.sh
+++ b/link.sh
@@ -192,6 +192,15 @@ link_rtk_config() {
 }
 link_rtk_config
 
+# ── bun and rtk: ~/.local/bin/<name> -> the folder of their installer ──
+# ~/.local/bin is where Claude Code itself is installed, so on the PATH of its
+# shells. ~/.bun/bin and ~/.cargo/bin are not: hand-managed shell profiles lose
+# them (LRN-036 class), an installer that sources them sees nothing wrong, and
+# Claude's tool shell never finds the tool (BLK-016: rtk compressed 6 of 5070
+# commands over 30 days). A file that is not ours is kept.
+bash "$REPO/lib/tools.sh" link \
+  || echo "⚠️  lib/tools.sh failed: bun and rtk links not checked"
+
 if [ "$CHANGED" -eq 0 ]; then
   echo "✅ All symlinks already up to date."
 else
````

- [ ] **Step 3, the three suites:**

````diff
diff --git a/lib/tests/memory-feedback.test.sh b/lib/tests/memory-feedback.test.sh
index fb87843..a674a65 100755
--- a/lib/tests/memory-feedback.test.sh
+++ b/lib/tests/memory-feedback.test.sh
@@ -4,6 +4,7 @@
 # Fails when bun is absent: it never passes vacuously.
 set -u
 ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
-command -v bun >/dev/null 2>&1 || { echo "FAIL bun not on PATH"; exit 1; }
+command -v bun >/dev/null 2>&1 \
+  || { echo "FAIL bun not on PATH: make doctor"; exit 1; }
 cd "$ROOT/lib/memory-feedback" || exit 1
 bun test 2>&1
diff --git a/lib/tests/memory.test.sh b/lib/tests/memory.test.sh
index cef66bf..a5a0584 100755
--- a/lib/tests/memory.test.sh
+++ b/lib/tests/memory.test.sh
@@ -891,7 +891,7 @@ console.log(a.size > 0 && diff.length === 0 ? "same" : `differ ${diff}`)
 ' 2>&1)
 check T18-entriesOf-vs-index-ids "$parity" same
 else
-  echo "SKIP T18-entriesOf-vs-index-ids (bun not on PATH)"
+  check T18-entriesOf-vs-index-ids "bun not on PATH: make doctor" same
 fi
 # T19 a path that looks like an awk assignment (x=1.md) is a file, not stdin
 printf 'x\n## sneaky\n' > 'x=1.md'
diff --git a/skills/prune-memory/tests/run-deterministic.sh b/skills/prune-memory/tests/run-deterministic.sh
index 016ca62..63cb0dc 100644
--- a/skills/prune-memory/tests/run-deterministic.sh
+++ b/skills/prune-memory/tests/run-deterministic.sh
@@ -218,7 +218,7 @@ rm -f "$FB10"
 out10="$(run10)"
 [ "$out10" = "no-feedback-run" ] || msg10="${msg10:-c: got: $out10}"
 
-# (d) the tag the block computes equals labels.ts tagOf (bun only)
+# (d) the tag the block computes equals labels.ts tagOf (needs bun)
 if command -v bun >/dev/null 2>&1; then
   labels10="$HERE/../../../lib/memory-feedback/labels.ts"
   bun10="import { tagOf } from '$labels10'; "
@@ -229,7 +229,7 @@ if command -v bun >/dev/null 2>&1; then
   has9 "$out10" "noisy${TAB}LRN-905" \
     || msg10="${msg10:-d: block tag differs from tagOf ($tag10 vs $TAG10)}"
 else
-  echo "RED-10d: SKIP (bun absent, tagOf comparison not run)"
+  msg10="${msg10:-d: bun not on PATH: make doctor}"
 fi
 
 # (e) memory.sh status with "<word>, promoted to": rc 0, the word stays,
````

- [ ] **Step 4:** the suites, as said above, results noted in the report.
  `shellcheck link.sh install-plugins.sh lib/tests/tools.test.sh`: silent.
  Neither script is run for real.
- [ ] **Step 5:** commit the six files: `feat(tools): make link gives bun and rtk
  a place on the PATH, a missing bun fails its suites`

---

## Measures and proofs, by the orchestrator

As the spec says, with `link` in place of `link bun`. The rtk link of this machine
is already ours: `link` says nothing of it.

## Order

1, 2, 3, 4, one after the other on the lot's branch: 3 comes before the link
exists. Task 4 leaves `make test` red
on a machine without bun on the PATH, this one until the link is made.

## Challenge, 2026-12-26

Three lenses, no BLOCKER, seven MAJOR (one point found by two lenses), all closed: optional tools never said at
start (§ What the plan settles); a green row for a tool only a terminal finds
(`all-bun-terminal`); a green row for a tool that does not run (`tool_broken`);
packs unknown not said (`all-no-packs`), found twice; `session-digest` turned red
(Task 2 Step 1); `doctor-git` that could not fail (whole rows, stubs that answer).
MINOR folded in: level `off` removed, rtk bridge removed, positive tokens in the
tests, Node said once, header of `detect-plugins.sh`, table cut short, bare calls
in `link.sh`, a file without the right to run, a damaged bun, /memory-feedback in
the bun row, `make doctor` in the suites' message, SC2016, lint of the suites.
MINOR dropped: `gtimeout` as an equal of `timeout` (`lib/gates.sh` needs
`timeout`); a line when `link` declines because another folder already gives the
tool (the spec wants it silent); the name of the profile that doctor judged (its
section on packs already lists the ones that are on). To tell the user: on another machine, `make
link` makes bun reachable for gstack too, whose telemetry, sync and update
settings are worth a look first.

Confirmation pass: one MAJOR, below; its three MINOR are folded in (a damaged bun
found through its link, tests on the real `/usr/bin`, the repair said when only
`~/.local/bin` is off the PATH).

"Linking `bun` without `bunx` breaks gstack's setup during `make update`, on any
machine that has `~/.bun/bin` off the PATH and no `bunx` link": deferred to the
user, who reopened it on 2026-12-26. Closed by Task 3, no `bunx` link made.
