#!/usr/bin/env bash
# lib/tests/settings-first.test.sh: the first build of an existing
# configuration waits for a preview and "build --first", whatever calls it. A
# throwaway HOME and repository; every value is invented. link.sh runs whole,
# the installers by the part that calls it. Groups run at the same time, six at
# most.
set -u
unset SESSION_START_RUNNING CLAUDE_PROFILE CLAUDE_PROFILE_SETTINGS
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
WORK="$(mktemp -d)" || exit 1; trap 'rm -rf "$WORK"' EXIT
pass=0; fail=0
check() { if [ "$2" = "$3" ]; then pass=$((pass+1)); else fail=$((fail+1));
  printf 'FAIL %s: got[%s] want[%s]\n' "$1" "$2" "$3"; fi; }
has() { case "$1" in *"$2"*) echo yes ;; *) echo no ;; esac; }
BASE='{"env":{"E":"1"},"permissions":{"allow":["a1"],"deny":["d1","d2"],
"ask":["k1"],"defaultMode":"auto"},"model":"base","theme":"dark",
"hooks":{"Stop":[{"hooks":[{"type":"command","command":"stop.sh"}]}]},
"enabledPlugins":{"p@m":true},"autoMode":{"hard_deny":["h1"]}}'
# A PATH that holds what the scripts call, but no jq.
NOJQ="$WORK/nojq"; mkdir "$NOJQ"
for t in bash sh cat head tail sed grep awk tr cut git mktemp rm ln mkdir \
  readlink dirname basename timeout ls find wc sort date uname perl cksum cmp \
  cp mv chmod stat iconv env rmdir; do
  p="$(command -v "$t")" && ln -s "$p" "$NOJQ/$t"
done
mkdir "$WORK/stub"
printf '#!/bin/sh\nexit 0\n' > "$WORK/stub/rtk"; chmod +x "$WORK/stub/rtk"
# An rtk and a claude that write in the settings file, as the real ones do.
mkdir "$WORK/writers" "$WORK/rtkonly"
cat > "$WORK/rtkonly/rtk" <<'RTK'
#!/bin/sh
[ "$1" = init ] || exit 0
: > "$HOME/rtk-ran"
echo '{"written":"by rtk"}' > "$HOME/.claude/settings.json"
RTK
cp "$WORK/rtkonly/rtk" "$WORK/writers/rtk"
{ printf '#!/bin/sh\njq=%q\n' "$(command -v jq)"; cat <<'CLAUDE'
case "$1 $2" in "plugin install"|"plugin enable") ;; *) exit 0 ;; esac
: > "$HOME/claude-ran"; f="$HOME/.claude/settings.json"
[ -e "$f" ] || echo '{}' > "$f"
"$jq" '.enabledPlugins["w@x"] = true' "$f" > "$HOME/claude-t"
cat "$HOME/claude-t" > "$f"
CLAUDE
} > "$WORK/writers/claude"
chmod +x "$WORK/rtkonly/rtk" "$WORK/writers/rtk" "$WORK/writers/claude"
HOOKED="$(jq '.hooks.PreToolUse = [{"matcher": "Bash", "hooks": [{"type":
  "command", "command": "bash ~/.claude/hooks/rtk-rewrite.sh"}]}]' <<<"$BASE")"
commit() {   # the base, committed
  jq . <<<"$BASE" > "$R/settings.json"
  git -C "$R" add -A && git -C "$R" -c user.name=t -c user.email=t@t.invalid \
    commit -qm t --allow-empty
}
repo() {   # <folder>: the real scripts, the rest stubbed; R
  R="$1"; mkdir -p "$R/lib" "$R/skills"
  cp "$ROOT"/lib/settings-* "$ROOT/lib/detect-plugins.sh" "$R/lib/"
  cp "$ROOT/link.sh" "$R/"; echo ':' > "$R/lib/gitflow.sh"
  echo ':' > "$R/lib/tools.sh"
  echo 'link_gstack_helpers() { echo 0; }' > "$R/lib/gstack-links.sh"
  git init -q -b main "$R"; commit
}
fresh() {   # <empty | linked | real | other>: a new HOME in that state
  N=$((N+1)); H="$G/h$N"; C="$H/.claude"; mkdir -p "$C"
  A="$C/settings.json"; P="$C/settings.personal.json"; S="$C/settings-backups"
  case "$1" in
    linked) ln -s "$R/settings.json" "$A"
      jq '.model = "mine"' <<<"$BASE" > "$R/settings.json" ;;
    real) jq '.model = "mine"' <<<"$BASE" > "$A" ;;
    other) echo '{"model":"mine"}' > "$H/other"; ln -s "$H/other" "$A" ;;
  esac
}
seen() { cp "$A" "$H/before"; LINK="$(readlink "$A")"; }
untouched() {
  cmp -s "$A" "$H/before" && [ "$(readlink "$A")" = "$LINK" ] && echo same
}
kind_of() { if [ -L "$A" ]; then echo link; elif [ -f "$A" ]; then echo file
  else echo none; fi; }
# "noted": the word is given, a plain file that holds 1.
noted() {
  if [ -f "$S/migrated" ] && [ ! -L "$S/migrated" ] \
    && [ "$(cat "$S/migrated")" = 1 ]
  then echo noted; else echo no; fi
}
run() { OUT="$(HOME="$H" bash "$R/lib/settings-build.sh" "$@" 2>&1)"; RC=$?; }
edit() { jq "$1" "$A" > "$H/t" && cat "$H/t" > "$A"; }
# The four lines of a build that waits.
waits() {
  printf '%s\n' 'settings: the first build on this machine waits for your '\
'decision' "  see what it would change: bash $(printf %q \
    "$R/lib/settings-build.sh") preview" "  then apply it: bash $(printf %q \
    "$R/lib/settings-build.sh") build --first (add your --keep and --drop)" \
    '  nothing has changed'
}

# ── build itself ──
gate() {
  local state
  for state in linked real other; do
    fresh "$state"; seen; run
    check "G1-$state" "$RC:$(untouched):$(ls -A "$C")" 6:same:settings.json
    check "G2-$state-four-lines" "$OUT" "$(waits)"
    run build --keep 'Bash(mine)'; check "G3-$state-with-a-flag" \
      "$RC:$(untouched)" 6:same
    commit
  done
}
first_word() {
  fresh real; seen
  run build --first
  check F1-no-preview "$RC:$(untouched):$(has "$OUT" \
    'settings: preview:'):$(has "$OUT" 'run it again to apply'):$(noted)" \
    1:same:yes:yes:no
  run build --first
  check F2-applied "$RC:$(kind_of):$(noted):$(jq -c .model "$P")" \
    '0:file:noted:"mine"'
  check F3-note-private "$(find "$S/migrated" -perm 600 | grep -c .)" 1
  run build --first; check F4-first-later "$RC" 0
  run; check F5-ordinary-build "$RC" 0
}
preview_dated() {
  fresh real; run preview; edit '.theme = "light"'; seen; run build --first
  check F6-content-changed "$RC:$(untouched):$(has "$OUT" \
    'run it again to apply')" 1:same:yes
  run build --first; check F7-then-applied "$RC:$(noted)" 0:noted
  fresh real; run preview; touch -t 200001010000 "$S/previewed"; seen
  run build --first
  check F8-a-day-old "$RC:$(untouched):$(noted)" 1:same:no
}
printed() {
  local line
  fresh real; edit '.mine = 1'; seen; run preview
  check C1-preview-writes-nothing "$RC:$(untouched):$(noted)" 5:same:no
  check C2-to-apply "$(has "$OUT" "to apply it: bash $(printf %q \
    "$R/lib/settings-build.sh") build --first")" yes
  line="$(grep -m1 -- '--keep' <<<"$OUT")"
  check C3-carries-first "$(has "$line" "build --first --keep 'mine'")" yes
  OUT="$(HOME="$H" bash -c "$line" 2>&1)"; RC=$?
  check C4-runs-as-printed "$RC:$(noted):$(jq -c .keep "$P")" \
    '0:noted:{"mine":1}'
  run preview; check C5-no-first-once-migrated "$(has "$OUT" --first)" no
}
said() {
  local how="first build waits: bash"
  fresh real
  run status; check D1-status "$RC:$(has "$OUT" "$how"):$(has "$OUT" \
    'make link')" 4:yes:no
  fresh linked; run start
  check D2-start "$(has "$OUT" "$how"):$(has "$OUT" 'make link')" yes:no
  run preview; run build --first; edit '.permissions.deny = []'; run status
  check D3-migrated-again "$(has "$OUT" 'make link'):$(has "$OUT" "$how")" \
    yes:no
  commit
}
# ── what is a new machine ──
starts() {   # <name> <kind after>
  run; check "M1-$1" "$RC:$(kind_of):$(noted)" "0:$2:noted"
}
new_machine() {
  fresh empty; starts no-file file
  fresh empty; ln -s "$H/nothing" "$A"; starts link-to-nothing file
  fresh empty; echo '{}' > "$A"; starts empty-object file
  fresh empty; jq -S '.permissions.deny |= reverse' <<<"$BASE" > "$A"
  starts base-content file
  fresh empty; ln -s "$R/settings.json" "$A"; starts base-by-link file
  fresh empty; echo '{"theme":"light"}' > "$A"; starts theme-only file
  check M2-theme-kept "$(jq -c .theme "$A" "$P" | tr '\n' ' '):$(has "$OUT" \
    'personal  theme: "light"')" '"light" "light" :yes'
}
not_new() {
  fresh empty; echo '{"theme":"light","model":"m"}' > "$A"; seen; run
  check M3-theme-and-more "$RC:$(untouched)" 6:same
  fresh empty; echo '{"theme":"light"}' > "$H/other"; ln -s "$H/other" "$A"
  seen; run; check M4-theme-through-a-link "$RC:$(untouched)" 6:same
  # the private file copied from another machine opens nothing by itself
  fresh empty; echo '{"model":"copied"}' > "$P"; run
  check M5-private-file-copied "$RC:$(jq -c .model "$A"):$(noted)" \
    '0:"copied":noted'
  fresh real; echo '{"model":"mine"}' > "$P"; seen; run
  check M6-private-file-on-an-old-one "$RC:$(untouched)" 6:same
  # a jq that gives no clear answer opens nothing
  mkdir "$G/mute"
  { printf '#!/bin/sh\ncase "$*" in *plain*) exit 0 ;; esac\n'
    printf 'exec %q "$@"\n' "$(command -v jq)"; } > "$G/mute/jq"
  chmod +x "$G/mute/jq"; fresh empty; echo '{}' > "$A"; seen
  OUT="$(HOME="$H" PATH="$G/mute:$PATH" bash "$R/lib/settings-build.sh" 2>&1)"
  check M7-no-answer "$?:$(untouched)" 6:same
}
waiting_too() {
  fresh real; edit '.mine = 1'; run preview; run build --first
  check W1-noted-with-a-key-waiting "$RC:$(noted)" 5:noted
  run; check W2-then-ordinary "$RC" 5
}
undone() {
  fresh linked; run preview; run build --first; run undo --first
  check U1-back-to-the-link "$RC:$(kind_of):$(noted)" 0:link:no
  seen; run; check U2-asks-again "$RC:$(untouched)" 6:same
  commit
  # a refusal gone: the build has something to put back, so something to undo
  fresh real; edit '.permissions.deny = ["d1"]'; run preview
  run build --first; run undo
  check U3-first-content "$RC:$(jq -c .permissions.deny "$A"):$(noted)" \
    '0:["d1"]:no'
  seen; run; check U4-asks-again "$RC:$(untouched)" 6:same
  fresh empty; run; edit '.permissions.deny = []'; run
  edit '.permissions.ask = []'; run; run undo
  check U5-not-the-first-state "$RC:$(noted)" 0:noted
}

# ── link.sh, run whole ──
link() {   # <jq | nojq>
  local path="$WORK/stub:$PATH"
  [ "$1" = jq ] || path="$NOJQ"
  OUT="$(HOME="$H" PATH="$path" "$BASH" "$R/link.sh" 2>&1)"; RC=$?
}
said_how() {
  echo "$(has "$OUT" 'settings-build.sh preview'):$(has "$OUT" 'build --first')"
}
linked_whole() {   # <jq | nojq>
  local state
  for state in linked real other; do
    fresh "$state"; seen; link "$1"
    check "K1-$1-$state" "$RC:$(untouched):$(said_how):$(has "$OUT" \
      'Next: bash install-plugins.sh')" 1:same:yes:yes:yes
    check "K2-$1-$state-said-last" "$(has "$(tail -n 1 <<<"$OUT")" \
      'settings.json was left as it is')" yes
    commit
  done
}
link_jq() { linked_whole jq; }
link_nojq() { linked_whole nojq; }
link_rest() {
  fresh other; echo '{"hooks":{}}' > "$P"; seen; link jq
  check K3-refused-link-elsewhere "$RC:$(untouched):$(has "$OUT" \
    "$H/other")" 1:same:yes
  fresh real; run preview; run build --first; link jq
  check K4-then-ordinary "$RC:$(kind_of)" 0:file
  fresh empty; link nojq; check K5-new-without-jq "$RC:$(kind_of)" 0:link
  link nojq; check K6-and-again "$RC" 0
}

# ── the installers: the part that ends in link.sh ──
flow() {   # <script> <first line of its end> <jq | nojq>
  local path="$WORK/stub:$PATH"
  [ "$3" = jq ] || path="$NOJQ"
  printf 'exit 0\n' > "$R/doctor.sh"
  printf 'exit 0\n' > "$R/install-plugins.sh"
  { printf 'set -euo pipefail; REPO=%q\n' "$R"
    cat <<'SAY'
info() { :; }; ok() { echo "$1"; }; warn() { echo "$1"; }
SAY
    grep '^err()' "$ROOT/$1" | sed 's/[$]{RED}//;s/[$]{NC}//'
    cat <<'DRIFT'
. "$REPO/lib/settings-drift.sh"
DRIFT
    sed -n "/^$2/,\$p" "$ROOT/$1"
  } > "$R/run.sh"
  OUT="$(HOME="$H" PATH="$path" "$BASH" "$R/run.sh" 2>&1)"; RC=$?
}
installer() {   # <script> <first line of its end>
  local tool state
  for tool in jq nojq; do
    for state in linked real other; do
      fresh "$state"; seen; flow "$1" "$2" "$tool"
      check "P1-$1-$tool-$state" "$RC:$(untouched):$(said_how)" 1:same:yes:yes
      commit
    done
  done
}
make_update() { installer update-all.sh '# ── 10'; }
make_plugin() { installer install-plugins.sh '# STEP 10'; }
make_install() { installer install.sh '# ── 5\. '; }
# make link is link.sh itself, checked above.
make_link() { check Z1-make-link "$(grep -A1 '^link:' "$ROOT/Makefile" \
  | grep -c 'bash link.sh')" 1; }

# ── install-plugins.sh: its RTK, plugin and link steps, in their order ──
steps() {   # <jq | nojq>
  local path="$WORK/writers:$PATH" script="$ROOT/install-plugins.sh"
  [ "$1" = jq ] || path="$WORK/rtkonly:$NOJQ"
  { printf 'set -euo pipefail; REPO=%q\n' "$R"
    cat <<'SAY'
info() { :; }; ok() { echo "$1"; }; warn() { echo "$1"; }; err() { echo "$1"; }
pinned_version() { echo latest; }
. "$REPO/lib/settings-drift.sh"; drift_save
trap 'drift_restore || true' EXIT
SAY
    sed -n '/^if command -v rtk &>\/dev\/null; then$/,/^# STEP 4/p' "$script"
    sed -n '/^install_plugin() {$/,/^}$/p;/^enable_plugin() {$/,/^}$/p' \
      "$script"
    grep -E '^(install|enable)_plugin +"security-guidance"' "$script"
    sed -n '/^# STEP 10/,$p' "$script"
  } > "$R/steps.sh"
  OUT="$(HOME="$H" PATH="$path" "$BASH" "$R/steps.sh" 2>&1)"; RC=$?
}
hooked() {   # the base carries the RTK hook, the files of the person do not
  jq . <<<"$HOOKED" > "$R/settings.json"
  git -C "$R" add -A && git -C "$R" -c user.name=t -c user.email=t@t.invalid \
    commit -qm hooked --allow-empty
}
rtk_ran() { if [ -e "$H/rtk-ran" ]; then echo ran; else echo skipped; fi; }
rtk_waiting() {
  local state
  for state in linked real other; do
    hooked; fresh "$state"; chmod 640 "$A"; seen; steps jq
    check "T1-$state" "$(rtk_ran):$RC:$(untouched)" skipped:1:same
    check "T2-$state-claude-wrote-and-rights-stay" "$([ -e \
      "$H/claude-ran" ] && echo ran):$(find -L "$A" -perm 640 \
      | grep -c .)" ran:1
  done
}
rtk_new() {
  local how
  hooked; fresh empty; steps jq
  check T3-no-file "$(rtk_ran):$RC:$(kind_of):$(jq -c .written "$A")" \
    skipped:0:file:null
  for how in '{}' '{"theme":"light"}'; do
    fresh empty; echo "$how" > "$A"; steps jq
    check "T4-jq-$how" "$(rtk_ran):$RC:$(jq -c .written "$A")" skipped:0:null
    fresh empty; echo "$how" > "$A"; seen; steps nojq
    check "T5-no-jq-$how" "$(rtk_ran):$RC:$(untouched):$(has "$OUT" \
      'not rebuilt'):$(has "$OUT" 'first build')" skipped:1:same:yes:no
  done
  commit; fresh empty; steps nojq
  check T6-base-without-the-hook "$(rtk_ran)" ran
}

# ── link.sh on the two starts of a real file without jq ──
plain_new() {
  local how
  for how in '{}' ' { "theme" : "light" } '; do
    fresh empty; printf '%s\n' "$how" > "$A"; seen; link nojq
    check "J1-$how" "$RC:$(untouched):$(has "$OUT" 'not rebuilt'):$(has \
      "$OUT" 'first build')" 1:same:yes:no
  done
  fresh empty; printf '{"theme":"light",\n "model":"m"}\n' > "$A"; link nojq
  check J2-theme-and-more "$(has "$OUT" 'first build')" yes
  fresh empty; echo '{"theme":"light"}' > "$H/other"; ln -s "$H/other" "$A"
  seen; link nojq
  check J3-theme-through-a-link "$(untouched):$(has "$OUT" 'first build')" \
    same:yes
}
may_miss() { has "$OUT" "the protections of $R/settings.json may be missing"; }
link_says() {
  local tool
  for tool in jq nojq; do
    fresh real; link "$tool"; check "J4-$tool-real-waits" "$(may_miss)" yes
  done
  fresh linked; link jq; check J5-the-shared-link "$(may_miss)" no
  commit
}

# ── a base with a wrong type, through link.sh ──
noted_as() { mkdir -p "$S" && echo "$1" > "$S/migrated"; }
wrong_base() {
  jq '.cleanupPeriodDays = "x"' <<<"$BASE" > "$R/settings.json"
  git -C "$R" -c user.name=t -c user.email=t@t.invalid commit -qam wrong
}
link_wrong_base() {
  wrong_base
  fresh other; noted_as 1; seen; link jq
  check B1-link-elsewhere-stays "$RC:$(untouched):$(has "$OUT" \
    "$H/other"):$(has "$OUT" 'holds a wrong type')" 1:same:yes:yes
  fresh empty; link jq
  check B2-no-file "$RC:$(kind_of):$(has "$OUT" \
    'Claude Code may not load it until')" 1:link:yes
  fresh empty; ln -s "$H/nothing" "$A"; link jq
  check B3-link-to-nothing "$(kind_of):$([ "$A" -ef "$R/settings.json" ] \
    && echo ours):$(has "$OUT" 'may not load it')" link:ours:yes
  commit
  fresh empty; echo '{"hooks":{}}' > "$P"; link jq
  check B4-a-sound-base-says-nothing "$(has "$OUT" 'may not load it')" no
}

# ── the word taken back by an undo ──
note() { cat "$S/migrated" 2>/dev/null; }
restored() { git -C "$R" checkout -q settings.json; }
taken_back() {
  fresh linked; run preview; run build --first
  check N1-noted-one "$(note)" 1
  run undo --first; check N2-noted-undone "$RC:$(note)" 0:undone
  restored; seen; run
  check N3-link-looks-new "$RC:$(untouched)" 6:same
  link jq; check N4-link-sh "$RC:$(untouched)" 1:same
  link nojq; check N5-link-sh-no-jq "$RC:$(untouched):$(has "$OUT" \
    'first build')" 1:same:yes
  run preview; run build --first; check N6-noted-again "$RC:$(note)" 0:1
  run undo --first; rm "$A"; run
  check N7-no-file-needs-no-word "$RC:$(kind_of):$(note)" 0:file:1
  fresh empty; echo '{"theme":"light"}' > "$A"; run; run undo --first; seen
  run; check N8-theme-only-after-undo "$RC:$(untouched)" 6:same
  link nojq; check N9-theme-only-no-jq "$(untouched):$(has "$OUT" \
    'first build')" same:yes
  fresh other; noted_as undone; seen; link jq
  check N10-link-elsewhere-waits "$RC:$(untouched)" 1:same
}

# Anything but a plain file holding 1: the configuration waits, new-looking or
# not.
odd_note() {   # <kind>: that note beside a theme-only file
  fresh empty; echo '{"theme":"light"}' > "$A"; mkdir -p "$S"
  case "$1" in
    empty) : > "$S/migrated" ;;
    other) echo yes > "$S/migrated" ;;
    padded) echo '1 ' > "$S/migrated" ;;
    link) echo 1 > "$H/one"; ln -s "$H/one" "$S/migrated" ;;
    dangling) ln -s "$H/nothing" "$S/migrated" ;;
    folder) mkdir "$S/migrated" ;;
    unreadable) echo 1 > "$S/migrated"; chmod 000 "$S/migrated" ;;
  esac
  seen
}
odd_notes() {
  local kind
  for kind in empty other padded link dangling folder unreadable; do
    odd_note "$kind"; run; check "O1-$kind-build" "$RC:$(untouched)" 6:same
    link jq; check "O2-$kind-link-sh" "$RC:$(untouched)" 1:same
    link nojq; check "O3-$kind-link-sh-no-jq" "$(untouched):$(has "$OUT" \
      'first build')" same:yes
  done
  odd_note link; run preview; run build --first; run undo --first
  check O4-undo-writes-a-plain-note "$RC:$([ -L "$S/migrated" ] \
    || cat "$S/migrated"):$(cat "$H/one")" 0:undone:1
}

# ── the first build killed at each rename ──
mkdir "$WORK/killmv"
{ printf '#!/bin/sh\nmv=%q\n' "$(command -v mv)"; cat <<'MV'
echo x >> "$HOME/renames"; n=$(grep -c . "$HOME/renames")
[ "$n:before" != "$AT:$WHEN" ] || { kill -9 "$PPID"; exit 1; }
"$mv" "$@"; rc=$?
[ "$n:after" != "$AT:$WHEN" ] || kill -9 "$PPID"
exit "$rc"
MV
} > "$WORK/killmv/mv"; chmod +x "$WORK/killmv/mv"
begin() {   # <linked | real>: that start, changed, previewed
  fresh "$1"; jq '.mine = 1 | .theme = "light"
    | .permissions.deny = ["d1"]' "$A" > "$H/t"
  cat "$H/t" > "$A"; run preview
}
first_killed() {   # <at> <before | after>
  (HOME="$H" AT="$1" WHEN="$2" PATH="$WORK/killmv:$PATH" bash \
    "$R/lib/settings-build.sh" build --first; :) >/dev/null 2>&1
}
result() { jq -cS . "$A" "$P" | tr '\n' ' '; }
cut_first() {   # <linked | real>
  local want at when n bad=""
  begin "$1"; first_killed 0 before; want="$(result)"
  n="$(grep -c . "$H/renames")"
  for at in $(seq "$n"); do
    for when in before after; do
      commit; begin "$1"; first_killed "$at" "$when"
      run preview; run build --first
      [ "$RC:$(result):$(note)" = "5:$want:1" ] || bad="$bad $at-$when"
    done
  done
  check "X1-$1-renames" "$([ "$n" -ge 4 ] && echo some)" some
  check "X2-$1-same-result" "$bad" ''
}
cut_linked() { cut_first linked; }
cut_real() { cut_first real; }

# ── a jq that fails on the digest ──
no_digest() {
  mkdir "$G/nod"
  { printf '#!/bin/sh\ncase "$*" in *%s*) exit 1 ;; esac\n' \
      "'\"settings-report\"; canon '"
    printf 'exec %q "$@"\n' "$(command -v jq)"; } > "$G/nod/jq"
  chmod +x "$G/nod/jq"
  fresh real; PATH="$G/nod:$PATH" run preview; edit '.theme = "light"'; seen
  PATH="$G/nod:$PATH" run build --first
  check H1-gate "$RC:$(untouched)" 1:same
  fresh real; run preview; run build --first
  PATH="$G/nod:$PATH" run preview; edit '.theme = "light"'; seen
  PATH="$G/nod:$PATH" run
  check H2-stale-preview "$RC:$(untouched)" 1:same
}

# ── doctor.sh: its settings part, extracted ──
doctor_says() {
  { echo 'set -euo pipefail'; printf 'REPO=%q\n' "$R"
    cat <<'VERBS'
pass() { printf "pass %s\n" "$1"; }
fail() { printf "fail %s\n" "$1"; }
warn() { printf "warn %s\n" "$1"; }
info() { printf "info %s\n" "$1"; }
VERBS
    sed -n '/^settings_label() {/,/^echo "── Permissions ──"$/p' \
      "$ROOT/doctor.sh" | sed '$d'
    echo check_settings
  } > "$G/doctor.sh"
  fresh real; OUT="$(HOME="$H" bash "$G/doctor.sh" 2>&1)"
  check R1-doctor "$(has "$OUT" 'make link'):$(grep -c \
    '^info apply: .*settings-build.sh preview' <<<"$OUT")" no:1
  check R2-places-without-the-command "$(grep -c \
    '^warn .*first build waits' <<<"$OUT")" 0
}

# ── link.sh judges the base as the build does ──
link_strict_base() {
  printf '{"cleanupPeriodDays":030}\n' > "$R/settings.json"
  git -C "$R" -c user.name=t -c user.email=t@t.invalid commit -qam strict
  fresh other; noted_as 1; seen; link jq
  check B5-not-strict-json "$RC:$(untouched):$(has "$OUT" \
    'holds a wrong type or cannot be')" 1:same:yes
  echo '{' > "$R/settings.json"; fresh empty; link jq
  check B6-no-json "$(kind_of):$(has "$OUT" 'may not load it')" link:yes
  commit; mkdir "$G/mute"
  { printf '#!/bin/sh\ncase "$*" in *wrong_places*) exit 0 ;; esac\n'
    printf 'exec %q "$@"\n' "$(command -v jq)"; } > "$G/mute/jq"
  chmod +x "$G/mute/jq"
  fresh other; noted_as 1; echo '{"hooks":{}}' > "$P"
  OUT="$(HOME="$H" PATH="$G/mute:$WORK/stub:$PATH" bash "$R/link.sh" 2>&1)"
  check B7-no-answer-blames-nothing "$(kind_of):$([ "$A" -ef \
    "$R/settings.json" ] && echo ours):$(has "$OUT" 'wrong type')" link:ours:no
}
refused_says() {
  local tool
  for tool in jq nojq; do
    fresh real; noted_as 1; echo '{"hooks":{}}' > "$P"; link "$tool"
    check "J6-$tool-refused-real" "$(may_miss):$(has "$OUT" \
      'until a build goes through')" yes:yes
  done
}

# ── a digest that says nothing ──
mute_digest() {
  mkdir "$G/nod"
  { printf '#!/bin/sh\ncase "$*" in *%s*) exit 0 ;; esac\n' \
      "'\"settings-report\"; canon '"
    printf 'exec %q "$@"\n' "$(command -v jq)"; } > "$G/nod/jq"
  chmod +x "$G/nod/jq"
  fresh real; PATH="$G/nod:$PATH" run preview; edit '.theme = "light"'; seen
  PATH="$G/nod:$PATH" run build --first
  check H3-empty-answer-no-digest "$RC:$(untouched)" 1:same
}

# ── undo to the first state, killed before its last rename ──
killed_undo() {   # <linked | real>
  mkdir -p "$G/kill"
  { printf '#!/bin/sh\nmv=%q\n' "$(command -v mv)"; cat <<'MV'
for last; do :; done
[ "$last" != "$HOME/.claude/settings.json" ] || { kill -9 "$PPID"; exit 1; }
exec "$mv" "$@"
MV
  } > "$G/kill/mv"; chmod +x "$G/kill/mv"
  fresh "$1"; [ "$1" = linked ] || edit '.permissions.deny = ["d1"]'
  run preview; run build --first; seen
  (HOME="$H" PATH="$G/kill:$PATH" bash "$R/lib/settings-build.sh" undo --first
    :) >/dev/null 2>&1
  check "N11-$1-noted-first" "$(untouched):$(note)" same:undone
  run; check "N12-$1-next-build-waits" "$RC:$(untouched)" 6:same
  commit
}
killed_undos() { killed_undo linked; killed_undo real; }

# ── a named pipe where a note goes: nothing is written nor read through it ──
limited() {   # <verb…>: 124 when it hangs
  OUT="$(HOME="$H" timeout 20 bash "$R/lib/settings-build.sh" "$@" 2>&1)"; RC=$?
}
pipes() {
  fresh real; mkdir -p "$S"; mkfifo "$S/previewed"; limited preview
  check Q1-preview "$RC:$([ -p "$S/previewed" ] && echo pipe):$(has "$OUT" \
    'preview not recorded')" 0:pipe:yes
  limited build --first; check Q2-gate-does-not-hang "$RC" 1
  rm "$S/previewed"; mkfifo "$S/migrated"; limited build
  check Q3-note-pipe-waits "$RC" 6
  rm "$S/migrated"; run preview; run build --first; rm -f "$S/said"
  mkfifo "$S/said"; edit '.invented = 1'; limited start
  check Q4-said "$RC:$([ -p "$S/said" ] && echo pipe)" 0:pipe
}

# ── one judge of the base: build and link.sh agree ──
# "<name>|<the text of the base>|<usable | unusable>"
BASES='empty||unusable
blank|   |unusable
list|[]|unusable
null|null|unusable
text|"x"|unusable
two|{} {}|unusable
octal|{"cleanupPeriodDays":030}|unusable
nan|{"a":nan}|unusable
cut|{|unusable
type|{"cleanupPeriodDays":"x"}|unusable
object|{"theme":"dark"}|usable'
base_is() {   # <text>: committed as it is
  printf '%s\n' "$1" > "$R/settings.json"
  git -C "$R" -c user.name=t -c user.email=t@t.invalid commit -qam base \
    --allow-empty
}
# Both set a global: fresh counts its machines, a subshell would not.
built_by() {   # ANSWER: what build says of this base
  fresh real; noted_as 1; seen; run
  case "$RC:$(untouched)" in
    1:same) ANSWER=unusable ;; 0:*|5:*) ANSWER=usable ;; *) ANSWER="$RC" ;;
  esac
}
linked_by() {   # ANSWER: link.sh on a link elsewhere, then on nothing
  fresh other; noted_as 1; seen; link jq
  ANSWER="$(untouched):$(has "$OUT" 'holds a wrong type or cannot be')"
  ANSWER+=":$(jq -c . "$H/other")"
  fresh empty; link jq
  ANSWER+=" $(kind_of):$(has "$OUT" 'may not load it')"
}
one_judge() {
  local name text want link_want
  while IFS='|' read -r name text want; do
    base_is "$text"
    link_want='same:yes:{"model":"mine"} link:yes'
    [ "$want" = unusable ] || link_want=':no:{"model":"mine"} file:no'
    built_by; check "U6-$name-build" "$ANSWER" "$want"
    linked_by; check "U6-$name-link-sh" "$ANSWER" "$link_want"
  done <<<"$BASES"
  commit
}
# A jq that answers nothing says nothing of the base: treated as none.
no_jq_answer() {
  mkdir "$G/dead"; printf '#!/bin/sh\nexit 1\n' > "$G/dead/jq"
  chmod +x "$G/dead/jq"
  base_is '[]'; fresh other; noted_as 1
  OUT="$(HOME="$H" PATH="$G/dead:$WORK/stub:$PATH" bash "$R/link.sh" 2>&1)"
  check U7-cannot-say "$([ "$A" -ef "$R/settings.json" ] && echo ours):$(has \
    "$OUT" 'wrong type')" ours:no
  commit
}

in_group() {   # <number> <function>: its own repository and machines
  G="$WORK/g$1"; N=0; pass=0; fail=0; mkdir -p "$G"; repo "$G/repo"; "$2"
  echo "$pass $fail" > "$G/count"
}
group() { in_group "$@" > "$WORK/out$1" 2>&1 & }
total() {   # the groups of one wave, waited for and counted
  local n a b
  wait
  for n in "$@"; do
    cat "$WORK/out$n"
    if read -r a b < "$WORK/g$n/count"; then
      pass=$((pass+a)); fail=$((fail+b))
    else fail=$((fail+1)); echo "FAIL group $n did not end"; fi
  done
}
group 1 gate; group 2 first_word; group 3 preview_dated; group 4 printed
group 5 said; group 6 new_machine
total 1 2 3 4 5 6
group 7 not_new; group 8 waiting_too; group 9 undone; group 10 link_jq
group 11 link_nojq; group 12 link_rest
total 7 8 9 10 11 12
group 13 make_update; group 14 make_plugin; group 15 make_install
group 16 make_link; group 17 doctor_says; group 18 rtk_waiting
total 13 14 15 16 17 18
group 19 rtk_new; group 20 plain_new; group 21 link_says
group 22 link_wrong_base; group 23 taken_back; group 24 cut_linked
total 19 20 21 22 23 24
group 25 cut_real; group 26 no_digest; group 27 odd_notes
total 25 26 27
group 28 link_strict_base; group 29 refused_says; group 30 mute_digest
group 31 killed_undos; group 32 pipes
total 28 29 30 31 32
group 33 one_judge; group 34 no_jq_answer
total 33 34

printf 'PASS=%s FAIL=%s\n' "$pass" "$fail"; [ "$fail" -eq 0 ]
