#!/usr/bin/env bash
# lib/tests/settings-callers.test.sh: what calls lib/settings-build.sh and what
# reads the active file, on a throwaway HOME and repository. link.sh and
# session-start.sh run whole; the installers and doctor.sh by their extracted
# parts. Every value here is invented.
set -u
unset SESSION_START_RUNNING CLAUDE_PROFILE CLAUDE_PROFILE_SETTINGS
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
WORK="$(mktemp -d)" || exit 1; trap 'rm -rf "$WORK"' EXIT
pass=0; fail=0
check() { if [ "$2" = "$3" ]; then pass=$((pass+1)); else fail=$((fail+1));
  printf 'FAIL %s: got[%s] want[%s]\n' "$1" "$2" "$3"; fi; }
has() { case "$1" in *"$2"*) echo yes ;; *) echo no ;; esac; }

# ── fixture: a repository with the real scripts, the rest stubbed ──
R="$WORK/repo"; mkdir -p "$R/lib" "$R/hooks" "$R/skills" "$WORK/stub" \
  "$WORK/cwd"
cp "$ROOT"/lib/settings-* "$ROOT/lib/detect-plugins.sh" "$R/lib/"
cp "$ROOT/link.sh" "$R/"; cp "$ROOT/hooks/session-start.sh" "$R/hooks/"
echo ':' > "$R/lib/gitflow.sh"; echo ':' > "$R/lib/tools.sh"
echo 'link_gstack_helpers() { echo 0; }' > "$R/lib/gstack-links.sh"
# rtk reports no config path: nothing outside the fake HOME is linked
printf '#!/bin/sh\nexit 0\n' > "$WORK/stub/rtk"; chmod +x "$WORK/stub/rtk"
BASE='{"permissions":{"allow":["a1"],"deny":["d1","d2"],"ask":["k1"],
"defaultMode":"auto"},"model":"base","autoMemoryEnabled":false,
"hooks":{"Stop":[{"hooks":[{"type":"command","command":"stop.sh"}]}]},
"enabledPlugins":{"p@m":true},"autoMode":{"hard_deny":["h1"]}}'
commit() {   # <jq program>: a new base, committed
  jq "$1" <<<"$BASE" > "$R/settings.json"
  git -C "$R" add -A && git -C "$R" -c user.name=t -c user.email=t@t.invalid \
    commit -qm t --allow-empty
}
N=0
fresh() {   # [link | built]: a new HOME
  N=$((N+1)); H="$WORK/h$N"; C="$H/.claude"; mkdir -p "$C"
  A="$C/settings.json"; P="$C/settings.personal.json"
  case "${1:-}" in
    link) ln -s "$R/settings.json" "$A" ;;
    built) build ;;
  esac
}
build() {
  HOME="$H" bash "$R/lib/settings-build.sh" build "$@" >/dev/null 2>&1
}
edit() { jq "$1" "$A" > "$H/t" && cat "$H/t" > "$A"; }
kind_of() { if [ -L "$A" ]; then echo link; elif [ -f "$A" ]; then echo file
  else echo none; fi; }
same() { jq -n --slurpfile x "$1" --slurpfile y "$2" '$x == $y'; }
git init -q -b main "$R"; commit .
# A PATH that holds what the scripts call, but no jq.
NOJQ="$WORK/nojq"; mkdir "$NOJQ"
for t in bash sh cat head tail sed grep awk tr cut git mktemp rm ln mkdir \
  readlink dirname basename timeout ls find wc sort date uname perl cksum cmp \
  cp mv chmod stat iconv env rmdir; do
  p="$(command -v "$t")" && ln -s "$p" "$NOJQ/$t"
done

# ── link.sh, run whole ──
link() {   # [PATH]
  OUT="$(HOME="$H" PATH="${1:-$WORK/stub:$PATH}" "$BASH" "$R/link.sh" 2>&1)"
  RC=$?; REST="$(has "$OUT" 'Next: bash install-plugins.sh')"
}
fresh; link
check L1-new-machine "$RC:$REST:$(kind_of):$(same "$A" "$R/settings.json")" \
  0:yes:file:true
fresh built; edit '.invented = 1'; link
check L2-waits "$RC:$REST:$(has "$OUT" 'waiting for your decision'):$(has \
  "$OUT" 'still waits')" 1:yes:yes:yes
fresh built; echo '{"hooks":{}}' > "$P"; cp "$A" "$H/before"; link
check L3-refused "$RC:$REST:$(has "$OUT" 'holds what it may not'):$(has "$OUT" \
  'not rebuilt'):$(cmp "$A" "$H/before")" 1:yes:yes:yes:
fresh; echo '{"hooks":{}}' > "$P"; link
check L4-refused-new-machine "$RC:$(kind_of):$(same "$A" "$R/settings.json")" \
  1:link:true
# A link to elsewhere holds no refusal: a refused build does not keep it.
migrated() {
  mkdir -p "$C/settings-backups" && echo 1 > "$C/settings-backups/migrated"
}
elsewhere() {   # a migrated HOME linked to another file, its build refused
  fresh; migrated; echo '{"model":"m"}' > "$H/other"; ln -s "$H/other" "$A"
  echo '{"hooks":{}}' > "$P"
}
elsewhere; link
check L9-refused-link-elsewhere "$RC:$REST:$(kind_of):$(same "$A" \
  "$R/settings.json"):$(cat "$H/other"):$(has "$OUT" "$H/other")" \
  '1:yes:link:true:{"model":"m"}:yes'
elsewhere; rm "$A"; ln -s "$R/settings.json" "$A"; link
check L10-refused-link-shared "$RC:$(kind_of):$(has "$OUT" 'pointed to')" \
  1:link:no
fresh; link "$NOJQ"
check L5-no-jq "$RC:$REST:$(kind_of):$(has "$OUT" 'jq not found')" \
  0:yes:link:yes
link "$NOJQ"; check L6-no-jq-again "$RC:$(kind_of)" 0:link
fresh built; cp "$A" "$H/before"; link "$NOJQ"
check L7-no-jq-real-file "$RC:$REST:$(kind_of):$(has "$OUT" \
  'not rebuilt'):$(cmp "$A" "$H/before")" 1:yes:file:yes:
# A link to elsewhere holds no refusal: the link to the repository replaces it.
fresh; migrated; echo '{"model":"m"}' > "$H/other"; ln -s "$H/other" "$A"
link "$NOJQ"
check L8-no-jq-link-elsewhere "$RC:$(kind_of):$(same "$A" \
  "$R/settings.json"):$(cat "$H/other")" '0:link:true:{"model":"m"}'

# ── the end of each installer, on a link.sh or a doctor.sh that fails ──
F="$WORK/flow"; mkdir -p "$F/lib" "$WORK/home"
cp "$ROOT/lib/settings-drift.sh" "$F/lib/"
stub() { printf 'echo %s-ran; exit %s\n' "$1" "$2" > "$F/$1.sh"; }
flow() {   # <script> <first line of its end>
  { printf 'set -euo pipefail; REPO=%q; HOME=%q\n' "$F" "$WORK/home"
    cat <<'SAY'
info() { :; }; ok() { echo "$1"; }; warn() { echo "$1"; }
SAY
    grep '^err()' "$ROOT/$1" | sed 's/[$]{RED}//;s/[$]{NC}//'
    cat <<'DRIFT'
. "$REPO/lib/settings-drift.sh"
DRIFT
    printf '%s\n' "${PRE:-}"
    sed -n "/^$2/,\$p" "$ROOT/$1"
  } > "$F/run.sh"; OUT="$(bash "$F/run.sh" 2>&1)"; RC=$?
  LAST="$(tail -n 1 <<<"$OUT")"; }
stub link 1; stub doctor 0; flow update-all.sh '# ── 10'
check U1-update-goes-on "$RC:$(has "$OUT" doctor-ran):$(has "$LAST" \
  link.sh)" 1:yes:yes
stub link 0; stub doctor 1; flow update-all.sh '# ── 10'
check U2-doctor-named "$RC:$(has "$LAST" doctor.sh):$(has "$LAST" \
  link.sh)" 1:yes:no
stub doctor 0; flow update-all.sh '# ── 10'
check U3-update-well "$RC:$LAST" 0:doctor-ran
stub link 1; flow install-plugins.sh '# STEP 10'
check P1-plugins-go-on "$RC:$(has "$OUT" 'Install Summary'):$(has "$LAST" \
  link.sh)" 1:yes:yes
stub link 0; flow install-plugins.sh '# STEP 10'
check P2-plugins-well "$RC:$(has "$OUT" 'link.sh failed')" 0:no
stub link 1; stub install-plugins 0; flow install.sh '# ── 5\. '
check I1-install-goes-on "$RC:$(has "$OUT" install-plugins-ran):$(has "$OUT" \
  'Bootstrap complete'):$(has "$LAST" 'link.sh')" 1:yes:no:yes
stub link 0; stub install-plugins 1; flow install.sh '# ── 5\. '
check I2-plugins-named "$RC:$(has "$LAST" install-plugins.sh):$(has "$LAST" \
  ' link.sh')" 1:yes:no
stub install-plugins 0; flow install.sh '# ── 5\. '
check I3-install-well "$RC:$(has "$OUT" 'Bootstrap complete')" 0:yes
# The plugins step installs jq: the link.sh that failed before it now passes.
once_bad() {   # link.sh fails the first time only
  echo "if [ -e '$F/seen' ]; then exit 0; else : > '$F/seen'; exit 1; fi" \
    > "$F/link.sh"
}
once_bad; flow install.sh '# ── 5\. '
check I4-later-success-clears "$RC:$(has "$OUT" 'Bootstrap complete')" 0:yes
rm -f "$F/seen"; once_bad; stub install-plugins 1; flow install.sh '# ── 5\. '
check I5-only-the-one-still-failing "$RC:$(has "$LAST" \
  install-plugins.sh):$(has "$LAST" ' link.sh')" 1:yes:no
rm -f "$F/seen"

# A restore that fails stops nothing, is named and ends non-zero.
PRE='drift_restore() { echo restore-tried; return 1; }'
stub link 0; stub doctor 0; flow update-all.sh '# ── 10'
check U4-update-restore-fails "$RC:$(has "$OUT" link-ran):$(has "$OUT" \
  doctor-ran):$(has "$LAST" 'not put back')" 1:yes:yes:yes
flow install-plugins.sh '# STEP 10'
check P3-plugins-restore-fails "$RC:$(has "$OUT" link-ran):$(has "$OUT" \
  'Install Summary'):$(has "$LAST" 'not put back')" 1:yes:yes:yes
PRE=""
trapped() {   # <script> <last command of the body> <restore status>: its trap
  { echo 'set -euo pipefail'
    echo "drift_restore() { echo restored; return $3; }"
    echo 'restore_curated_configs() { echo curated; }'
    grep -E '^ *trap .*drift_restore.* EXIT' "$ROOT/$1.sh"
    echo "$2"; } > "$F/trap.sh"; OUT="$(bash "$F/trap.sh" 2>&1)"; RC=$?
}
traps() { echo "$RC:$(has "$OUT" restored):$(has "$OUT" curated)"; }
trapped install-plugins 'exit 0' 1
check T1-trap-restore-fails "$(traps)" 1:yes:yes
trapped install-plugins 'false' 0; check T2-trap-early-end "$(traps)" 1:yes:yes
trapped install-plugins 'exit 3' 0; check T3-trap-keeps-code "$(traps)" \
  3:yes:yes
trapped install-plugins 'exit 0' 0; check T4-trap-well "$(traps)" 0:yes:yes
trapped update-all 'exit 0' 1; check T5-update-trap-fails "$(traps)" 1:yes:no
trapped update-all 'exit 3' 0; check T6-update-trap-keeps "$(traps)" 3:yes:no

# The plugin changes are put back before the build, and by an early exit too.
line() { grep -nE "$2" "$ROOT/$1.sh" | head -n 1 | cut -d: -f1; }
order() {   # <script>: saved before claude plugin, restored before link.sh
  local save change back run
  save="$(line "$1" '^ *drift_save$')"
  back="$(line "$1" '^ *drift_restore( +\|\|[^#]*)?( +#.*)?$')"
  change="$(line "$1" 'claude plugin (marketplace add|install|enable|update) ')"
  run="$(line "$1" '^ *bash "[$]REPO/link\.sh"')"
  [ "${save:-9999}" -lt "${change:-0}" ] && [ "${back:-9999}" -lt \
    "${run:-0}" ] && grep -qE "^ *trap .*drift_restore.* EXIT" "$ROOT/$1.sh" \
    && echo ok || echo "save=$save change=$change back=$back run=$run"
}
check W1-install-plugins-order "$(order install-plugins)" ok
check W2-update-order "$(order update-all)" ok
check W3-curated-still-guarded "$(grep -cE \
  '^ *trap .*drift_restore.*; restore_curated_configs.* EXIT' \
  "$ROOT/install-plugins.sh")" 1

# ── settings-drift.sh: plugins and marketplaces come back ──
drift() {   # <jq program, what claude plugin does>
  HOME="$H" bash -c "set -euo pipefail; . '$ROOT/lib/settings-drift.sh'
    drift_save
    jq '$1' '$A' > '$H/t' 2>/dev/null || jq -n '{} | $1' > '$H/t'
    cat '$H/t' > '$A'; drift_restore; drift_restore"
}
CLI='.enabledPlugins = {"new@x": true} | .model = "now"
  | .extraKnownMarketplaces.x = {"source": {"repo": "a/x"}}'
got() { jq -cS '[.enabledPlugins, .extraKnownMarketplaces, .model]' "$A"; }
fresh built; drift "$CLI"
check R1-file "$(got)" '[{"p@m":true},null,"now"]'
# The model is not the CLI's: it is taken in, the two others are not.
build; check R2-only-the-rest-taken-in "$(jq -c . "$P")" '{"model":"now"}'
fresh link; cp "$R/settings.json" "$H/repo"; drift "$CLI"
check R3-link "$(kind_of):$(got)" 'link:[{"p@m":true},null,"now"]'
cp "$H/repo" "$R/settings.json"
fresh link; jq -c . "$R/settings.json" > "$WORK/compact"
cp "$WORK/compact" "$R/settings.json"
HOME="$H" bash -c ". '$ROOT/lib/settings-drift.sh'; drift_save; drift_restore"
check R4-not-rewritten-when-nothing-moved \
  "$(cmp "$R/settings.json" "$WORK/compact" && echo same)" same
commit .
fresh built; edit '.extraKnownMarketplaces.mine = {"source": {"repo": "a/m"}}'
drift "$CLI"; check R5-marketplaces-as-they-were \
  "$(jq -c '.extraKnownMarketplaces | keys' "$A")" '["mine"]'
fresh; drift "$CLI"
check R6-no-file-before "$(got)" '[null,null,"now"]'
undone() {   # <what runs between save and restore> [PATH of the restore]
  OUT="$(HOME="$H" bash -c "set -euo pipefail
    . '$ROOT/lib/settings-drift.sh'; drift_save; $1
    PATH='${2:-$PATH}'; drift_restore || echo told" 2>&1)"
}
said_told() { echo "$(has "$OUT" 'plugin changes not put back'):$(has "$OUT" \
  told)"; }
moving="jq '.enabledPlugins = {} | .moved = 1' \
  \"\$HOME/.claude/settings.json\" \
  > \"\$HOME/t\"; cat \"\$HOME/t\" > \"\$HOME/.claude/settings.json\""
read -r keeping <<'KEEP'
cp "$HOME/.claude/settings.json" "$HOME/before"
KEEP
# A jq that writes a cut file and says it went well.
mkdir "$WORK/cutjq"
cat > "$WORK/cutjq/jq" <<'CUT'
#!/bin/sh
for a; do case "$a" in *reduce*) printf '{"model":'; exit 0 ;; esac; done
CUT
printf 'exec %q "$@"\n' "$(command -v jq)" >> "$WORK/cutjq/jq"
chmod +x "$WORK/cutjq/jq"
left() { find "$R" "$C" -name '*.restore*' | grep -c .; }
fresh built; undone "$moving; $keeping" "$WORK/cutjq:$PATH"
check R7-cut-file-not-taken "$(cmp "$A" "$H/before" && echo same):$(said_told
  ):$(left)" same:yes:yes:0
fresh link; cp "$R/settings.json" "$H/before"
undone "$moving" "$WORK/cutjq:$PATH"
cp "$H/before" "$H/linked"
jq '.enabledPlugins = {} | .moved = 1' "$H/linked" > "$H/before"
check R7-nor-through-a-link "$(kind_of):$(same "$A" "$H/before"):$(said_told
  ):$(left)" link:true:yes:yes:0
commit .
# A write that lands between the read and the rename is kept, and that is said.
mkdir "$WORK/racejq"
cat > "$WORK/racejq/jq" <<'RACE'
#!/bin/sh
for a; do case "$a" in *reduce*)
  "$REAL" "$@"; rc=$?
  "$REAL" '.model = "raced"' "$HOME/.claude/settings.json" > "$HOME/raced"
  cat "$HOME/raced" > "$HOME/.claude/settings.json"; exit "$rc" ;;
esac; done
exec "$REAL" "$@"
RACE
chmod +x "$WORK/racejq/jq"
for how in built link; do
  fresh "$how"
  REAL="$(command -v jq)" undone "$moving" "$WORK/racejq:$PATH"
  check "R14-write-meanwhile-$how" "$(jq -c '[.enabledPlugins, .model]' \
    "$A"):$(said_told):$(left)" '[{},"raced"]:yes:yes:0'
  commit .
done
fresh built; undone "$moving" "$NOJQ"
check R8-no-jq-is-said "$(said_told)" yes:yes
fresh built; undone ':' "$NOJQ"
check R9-no-jq-nothing-moved "$(said_told):$OUT" no:no:
fresh; : > "$A"
undone "echo '{\"enabledPlugins\":{}}' > \"\$HOME/.claude/settings.json\""
check R10-empty-saved-is-said "$(said_told)" yes:yes
fresh built; chmod 644 "$A"; (umask 022; drift "$CLI")
check R11-the-new-file-is-private "$(find "$A" -perm 600 | grep -c .)" 1
# Through a link: one rename on the file it leads to, never a write in place.
inode() { find "$1" -prune -exec ls -i {} + | awk '{print $1}'; }
fresh link; chmod 644 "$R/settings.json"; before="$(inode "$R/settings.json")"
drift "$CLI"
check R12-linked-file-renamed "$(kind_of):$(got):$([ "$(inode \
  "$R/settings.json")" = "$before" ] || echo renamed):$(find \
  "$R/settings.json" -perm 644 | grep -c .):$(left)" \
  'link:[{"p@m":true},null,"now"]:renamed:1:0'
commit .
fresh; mkdir "$H/real"; jq . "$R/settings.json" > "$H/real/settings.json"
ln -s real/settings.json "$H/hop"; ln -s ../hop "$A"
before="$(inode "$H/real/settings.json")"; drift "$CLI"
check R13-relative-chain "$(kind_of):$([ -L "$H/hop" ] && echo link):$([ \
  "$(inode "$H/real/settings.json")" = "$before" ] || echo renamed):$(got)" \
  'link:link:renamed:[{"p@m":true},null,"now"]'

# Every copy sits in one private folder, nothing at a name another can guess.
mkdir "$WORK/shared" "$WORK/spy"
cat > "$WORK/spy/jq" <<'SPY'
#!/bin/sh
for a; do case "$a" in *reduce*)
  { find "$TMPDIR" -mindepth 1 -maxdepth 1 ! -name '*.seen' | grep -c .
    find "$TMPDIR" -mindepth 1 -maxdepth 1 -type d -perm 700 | grep -c .
    find "$TMPDIR" -mindepth 2 -type f ! -perm 600 | grep -c .
    find "$TMPDIR" -mindepth 2 -type f | grep -c .; } > "$HOME/spied" ;;
esac; done
exec "$REAL" "$@"
SPY
chmod +x "$WORK/spy/jq"
planted() {   # <file | link>: something already at the old name of a copy
  OUT="$(HOME="$H" TMPDIR="$WORK/shared" REAL="$(command -v jq)" \
    PATH="$WORK/spy:$PATH" bash -c "set -euo pipefail
    . '$ROOT/lib/settings-drift.sh'; drift_save; $moving
    at=\"\$TMPDIR/\$(basename \"\$DRIFT\").seen\"
    echo theirs > \"\$HOME/theirs\"
    if [ $1 = link ]; then ln -s \"\$HOME/theirs\" \"\$at\"
    else echo theirs > \"\$at\"; fi
    drift_restore; echo \"left=\$(cat \"\$at\")\"" 2>&1)"
}
for how in file link; do
  fresh built; chmod 644 "$A"; planted "$how"
  check "R15-old-name-$how" "$(has "$OUT" left=theirs):$(cat "$H/theirs"):$(jq \
    -c .enabledPlugins "$A")" 'yes:theirs:{"p@m":true}'
  check "R16-one-private-folder-$how" "$(tr '\n' ' ' \
    < "$H/spied")" '1 1 0 2 '
  # Only what was planted is left, and that is not ours to remove.
  check "R17-removed-by-name-$how" "$(find "$WORK/shared" -mindepth 1 \
    ! -name '*.seen' | grep -c .)" 0
  rm -f "$WORK"/shared/*.seen
done
# A restore that fails removes its copies all the same.
fresh built; OUT="$(HOME="$H" TMPDIR="$WORK/shared" bash -c "
  . '$ROOT/lib/settings-drift.sh'; drift_save; $moving
  PATH='$NOJQ'; drift_restore" 2>&1)"
check R18-removed-after-a-failure "$(find "$WORK/shared" -mindepth 1 \
  | grep -c .)" 0

# Only plugins and marketplaces moved: the saved bytes are back, whatever the
# command line rewrote around them.
back_bytes() {   # <built | link>
  fresh "$1"; jq -c . "$A" > "$H/t" && cat "$H/t" > "$A"; chmod 640 "$A"
  cp "$A" "$H/before"
  undone "jq '.enabledPlugins = {\"new@x\": true} | .permissions.deny
    |= reverse' \"\$HOME/.claude/settings.json\" > \"\$HOME/t\"
    cat \"\$HOME/t\" > \"\$HOME/.claude/settings.json\""
  check "R19-bytes-back-$1" "$(kind_of):$(cmp "$A" "$H/before" && echo same
    ):$(find -L "$A" -perm 640 | grep -c .):$OUT:$(left)" \
    "$([ "$1" = link ] && echo link || echo file):same:1::0"
  commit .
}
back_bytes built; back_bytes link
fresh built; cp "$A" "$H/before"
undone "jq . \"\$HOME/.claude/settings.json\" | jq -c . > \"\$HOME/t\"
  cat \"\$HOME/t\" > \"\$HOME/.claude/settings.json\""
check R20-only-reformatted "$(cmp "$A" "$H/before" && echo same)" same
commit .

# A refusal written between the look at the file and its copy is not lost.
mkdir "$WORK/latejq"
cat > "$WORK/latejq/jq" <<'LATE'
#!/bin/sh
case "$*" in *canon*)
  "$REAL" "$@"; rc=$?
  if [ ! -e "$HOME/late" ]; then
    "$REAL" '.permissions.deny += ["d-late"]' "$HOME/.claude/settings.json" \
      > "$HOME/late"; cat "$HOME/late" > "$HOME/.claude/settings.json"
  fi
  exit "$rc" ;;
esac
exec "$REAL" "$@"
LATE
chmod +x "$WORK/latejq/jq"
for how in built link; do
  fresh "$how"
  REAL="$(command -v jq)" undone "jq '.enabledPlugins = {}' \
    \"\$HOME/.claude/settings.json\" > \"\$HOME/t\"
    cat \"\$HOME/t\" > \"\$HOME/.claude/settings.json\"" "$WORK/latejq:$PATH"
  check "R21-late-refusal-$how" "$(jq -c '[.enabledPlugins,
    (.permissions.deny | index("d-late") != null)]' "$A"):$(left)" \
    '[{"p@m":true},true]:0'
  commit .
done

# ── doctor.sh: its settings part, extracted ──
verbs() {   # doctor.sh's four verdicts, each saying its name
  cat <<'VERBS'
pass() { printf "pass %s\n" "$1"; }
fail() { printf "fail %s\n" "$1"; }
warn() { printf "warn %s\n" "$1"; }
info() { printf "info %s\n" "$1"; }
VERBS
}
{ echo 'set -euo pipefail'; printf 'REPO=%q\n' "$R"
  verbs
  sed -n '/^settings_label() {/,/^echo "── Permissions ──"$/p' \
    "$ROOT/doctor.sh" | sed '$d'
  echo 'check_settings; echo end'
} > "$WORK/doctor.sh"
doctor() {   # [PATH]
  OUT="$(HOME="$H" PATH="${1:-$PATH}" "$BASH" "$WORK/doctor.sh" 2>&1)"
  RC="$(grep -c '^end$' <<<"$OUT")"
}
of() { grep -c "^$1" <<<"$OUT"; }
verdicts() { grep -E '^(pass|fail|warn) ' <<<"$OUT" \
  | sed 's/^\([a-z]*\) settings: \([^:]*\).*/\1 \2/' | tr '\n' ';'; }
fresh built; doctor
check D1-well "$RC:$(verdicts)" '1:pass up to date;'
commit '.permissions.ask = ["k1"] | .model = "newer"'; doctor
check D2-update "$(verdicts)" 'warn ordinary update available;'
check D3-how "$(has "$OUT" 'make link'):$(has "$OUT" \
  "bash $R/lib/settings-build.sh status")" yes:yes
commit .
fresh link; doctor
check D4-link-today "$RC:$(verdicts)" '1:warn ordinary update available;'
fresh built; echo '{"model": 5}' > "$P"; doctor
check D5-preference "$(verdicts)" 'warn personal preference that cannot apply;'
fresh built; edit '.invented = "hush-value"'; doctor
check D6-outside "$(verdicts):$(has "$OUT" invented):$(has "$OUT" hush)" \
  'warn outside change;:yes:no'
fresh built; edit '.permissions.deny = ["d1"]'; doctor
check D7-protection "$RC:$(verdicts):$(has "$OUT" permissions.deny)" \
  '1:fail protection missing or out of date;:yes'
edit '.invented = 1'; doctor
check D8-one-line-a-kind "$(verdicts)" \
  'fail protection missing or out of date;warn outside change;'
fresh built; echo '{"hooks": {}}' > "$P"; doctor
check D9-invalid "$RC:$(verdicts):$(has "$OUT" 'may not: hooks')" \
  '1:fail invalid configuration;:yes'
# A key left out for a wrong type that may touch a protection fails.
left_out() {   # <name> <place named>
  doctor
  check "D9b-$1" "$(verdicts):$(has "$OUT" "$2")" \
    'fail protection missing or out of date;:yes'
}
fresh built; edit '.statusLine = {type: "command"}'
left_out status-line statusLine.command
fresh built; edit '.sandbox = {enabled: "x"}'; left_out sandbox sandbox.enabled
fresh built; edit '.apiKeyHelper = 5'; left_out helper apiKeyHelper
fresh built; echo '{"keep": {"sandbox": {"enabled": "x"}}}' > "$P"
left_out kept-sandbox keep.sandbox.enabled

fresh built; build --keep 'Bash(invented run)'
echo '{"permissions": {"allow": ["Bash(invented run)"]},
"enabledPlugins": {"mine@x": true}, "keep": {"env": {"INVENTED": "1"}}}' > "$P"
build; doctor
check D10-added-permission "$(has "$OUT" \
  'info added permission: Bash(invented run) (skips the auto mode check)')" yes
check D11-added-plugin "$(has "$OUT" 'info added plugin: mine@x: true')" yes
check D12-kept-key "$(has "$OUT" \
  'info env.INVENTED: kept by your decision')" yes
fresh built; edit '.permissions.allow += ["Bash(written back)"]'; doctor
check D15-left-out-permission-text "$(has "$OUT" \
  'info added permission: Bash(written back): added without')" yes
fresh built; edit '."zz; protection: a" = 1'; doctor
check D16-a-name-is-no-kind "$(verdicts):$(has "$OUT" \
  'outside change: zz; protection: a')" 'warn outside change;:yes'
fresh built; echo '{"enabledPlugins":{"p@m":false}}' > "$P"; doctor
check D17-plugin-row "$(has "$(verdicts)" \
  'warn personal preference that cannot apply;')" yes
commit '.extraKnownMarketplaces.bm = {"source":{}}'; fresh built
echo '{"extraKnownMarketplaces":{"bm":{"source":{"a":1}}}}' > "$P"; doctor
check D18-marketplace-row "$(has "$(verdicts)" \
  'warn personal preference that cannot apply;')" yes
commit '.permissions.allow += ["Bash(old one)"]'; fresh built; commit .; doctor
check D20-retired-permission-text "$(has "$OUT" \
  'info added permission: Bash(old one): added without your decision, left '\
'out, removed from the base')" yes
fresh built; edit '.enabledPlugins["z@m"] = false'; doctor
check D21-switched-off-waits "$(verdicts):$(has "$OUT" enabledPlugins.z@m)" \
  'warn outside change;:yes'
build --keep 'enabledPlugins.z@m'; doctor
check D22-kept-off-listed "$(has "$OUT" 'info added plugin: z@m: false')" yes
commit '.enabledPlugins["old@m"] = true'; fresh built; cp "$A" "$H/memory"
commit .; build; cat "$H/memory" > "$A"; doctor
check D23-retired-written-back "$(verdicts):$(has "$OUT" \
  enabledPlugins.old@m)" 'warn outside change;:yes'
fresh built; edit '.env.INVENTED = "one"'; build --keep env.INVENTED
edit '.env.INVENTED = "two"'; doctor
check D24-kept-guard-changed "$(verdicts):$(has "$OUT" env.INVENTED)" \
  'fail protection missing or out of date;:yes'
fresh built; echo '{"autoCompactWindow":030}' > "$P"; doctor
check D25-not-strict-json "$RC:$(verdicts)" '1:fail invalid configuration;'
fresh built
printf 'echo "settings: something odd"; exit 4\n' > "$R/lib/settings-build.sh"
doctor; check D19-unrecognised "$RC:$(verdicts):$(has "$OUT" 'something odd')" \
  '1:fail not checked;:yes'
echo 'exit 9' > "$R/lib/settings-build.sh"; doctor
check D13-no-answer "$RC:$(verdicts)" '1:fail not checked;'
cp "$ROOT/lib/settings-build.sh" "$R/lib/"; doctor "$NOJQ"
check D14-no-jq "$RC:$(of fail):$(has "$OUT" 'jq is missing')" 1:1:yes

# A clone whose path holds a space: the two printed commands quote it.
spaced() {
  local S2="$WORK/a clone" q
  mkdir -p "$S2/lib"; cp "$R"/lib/settings-* "$S2/lib/"
  printf -v q %q "$S2/lib/settings-build.sh"
  { echo 'set -euo pipefail'; printf 'REPO=%q\n' "$S2"
    verbs
    cat <<'INFO'
info() { echo -e "info $1"; }
INFO
    sed -n '/^settings_label() {/,/^echo "── Permissions ──"$/p' \
      "$ROOT/doctor.sh" | sed '$d'
    printf '%s\n' "settings_kinds \\" \
      "  'outside change: x; first build waits: y' '  outside  x'"
  } > "$WORK/spaced.sh"; OUT="$(bash "$WORK/spaced.sh" 2>&1)"
  check D26-apply-quoted "$(has "$OUT" "info apply: bash $q preview")" yes
  check D27-status-quoted "$(has "$OUT" "decisions: bash $q status")" yes
  printf '%s\n' "settings_kinds \\" \
    "  'update: x; first build waits: y' '  update  x'" > "$WORK/tail"
  sed '$d' "$WORK/spaced.sh" | sed '$d' > "$WORK/whole.sh"
  cat "$WORK/tail" >> "$WORK/whole.sh"; OUT="$(bash "$WORK/whole.sh" 2>&1)"
  check D28-whole-advice "$(grep -cxF \
    "info apply: bash $q preview, then build --first" <<<"$OUT")" 1
}
spaced

# ── doctor.sh: the old checks, and the active file elsewhere ──
check O1-no-link-check "$(grep -c '^check_symlink "settings.json"' \
  "$ROOT/doctor.sh"):$(grep -c '^_EXPECTED_LINKS=7$' "$ROOT/doctor.sh")" 0:1
check O2-tracked-file-not-read "$(grep -c '[$]REPO/settings\.json' \
  "$ROOT/doctor.sh")" 0
section() {   # <first line> <line after the last>
  { echo 'set -euo pipefail'; printf 'REPO=%q\n' "$R"
    verbs
    echo 'check_settings() { echo settings-checked; }; check_automode() { :; }'
    echo 'automem_leftover_dirs() { echo 0; }'
    sed -n "/^$1\$/,/^$2/p" "$ROOT/doctor.sh" | sed '$d'
  } > "$WORK/section.sh"; OUT="$(HOME="$H" bash "$WORK/section.sh" 2>&1)"
}
fresh built; commit '.autoMemoryEnabled = true'
section 'echo "── Permissions ──"' '# 5b\.'
check O3-permissions-section "$(of settings-checked):$(has "$OUT" \
  'info Deny rules in the active file: 2'):$(has "$OUT" committed)" 1:yes:no
section 'echo "── Auto memory ──"' '# 6\.'
check O4-auto-memory-of-the-active-file "$(has "$OUT" \
  'pass active settings.json: autoMemoryEnabled false')" yes
commit .

# ── hooks/session-start.sh, run whole ──
start() {   # [PATH]: LINES = its settings lines, SRC = its exit code
  OUT="$(cd "$WORK/cwd" && HOME="$H" PATH="${1:-$PATH}" \
    SESSION_START_OFFLINE=1 "$BASH" "$R/hooks/session-start.sh" \
    </dev/null 2>/dev/null)"; SRC=$?
  LINES="$(grep 'settings: ' <<<"$OUT")"
}
count() { grep -c 'settings: ' <<<"$OUT"; }
fresh built; start; check S1-well "$SRC:$(count)" 0:0
edit '.permissions.deny = ["d1"]'; start
check S2-protection "$SRC:$(count):$(has "$LINES" protection)" 0:1:yes
start; check S3-every-opening "$(count)" 1
fresh; echo '{"model":"m"}' > "$H/other"; ln -s "$H/other" "$A"; start
check S9-link-elsewhere "$SRC:$(count):$(has "$LINES" protection)" 0:1:yes
fresh built; edit '.invented = 1'; start
check S4-outside "$(count):$(has "$LINES" outside)" 1:yes
start; check S5-once "$(count)" 0
fresh built; start "$NOJQ"
check S6-no-jq "$SRC:$(count):$(has "$LINES" 'not checked')" 0:1:yes
echo 'exec sleep 30' > "$R/lib/settings-build.sh"
begin=$SECONDS; start
check S7-never-answers "$SRC:$(count):$(has "$LINES" 'not checked'):$((SECONDS \
  - begin < 15))" 0:1:yes:1
echo 'exit 1' > "$R/lib/settings-build.sh"; start
check S8-error "$SRC:$(count):$(has "$LINES" 'not checked')" 0:1:yes
cp "$ROOT/lib/settings-build.sh" "$R/lib/"

printf 'PASS=%s FAIL=%s\n' "$pass" "$fail"; [ "$fail" -eq 0 ]
