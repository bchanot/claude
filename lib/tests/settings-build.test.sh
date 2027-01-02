#!/usr/bin/env bash
# lib/tests/settings-build.test.sh: lib/settings-build.sh and its callers on a
# throwaway HOME and a throwaway repository. Every value here is invented.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
WORK="$(mktemp -d)" || exit 1; trap 'rm -rf "$WORK"' EXIT
pass=0; fail=0
check() { if [ "$2" = "$3" ]; then pass=$((pass+1)); else fail=$((fail+1));
  printf 'FAIL %s: got[%s] want[%s]\n' "$1" "$2" "$3"; fi; }
has() { case "$1" in *"$2"*) echo yes ;; *) echo no ;; esac; }
R="$WORK/repo"; mkdir -p "$R/lib" "$WORK/bin" "$WORK/plain/lib"
for d in "$R" "$WORK/plain"; do cp "$ROOT"/lib/settings-* "$d/lib/"; done
BASE='{"env":{"E":"1"},"permissions":{"allow":["a1","a2"],"deny":["d1","d2"],
"ask":["k1"],"defaultMode":"auto"},"model":"base","theme":"dark","advisor":"x",
"hooks":{"Stop":[{"hooks":[{"type":"command","command":"stop.sh"}]}],
"SubagentStart":[{"hooks":[{"type":"command","command":"advisor.sh"}]}]},
"enabledPlugins":{"p@m":true,"o@m":false},"autoMode":{"hard_deny":["h1"]}}'
AFTER='del(.hooks.SubagentStart, .advisor) | .permissions.deny += ["d3"]'
commit() {   # <jq program>: a new base, committed
  jq "$1" <<<"$BASE" > "$R/settings.json"
  git -C "$R" add -A && git -C "$R" -c user.name=t -c user.email=t@t.invalid \
    commit -qm t --allow-empty
}
fresh() {   # [link]: a new HOME, linked as today or empty
  N=$((N+1)); H="$WORK/h$N"; C="$H/.claude"; mkdir -p "$C"
  A="$C/settings.json"; P="$C/settings.personal.json"; S="$C/settings-backups"
  [ "${1:-}" != link ] || ln -s "$R/settings.json" "$A"
}
# This suite speaks of a machine already migrated (the first build of one that
# is not: settings-first.test.sh). Marked just before a build, never through a
# linked backups folder.
migrated() {
  [ -L "$S" ] || { (umask 077; mkdir -p "$S" && echo 1 > "$S/migrated"); } \
    2>/dev/null
}
run() {
  case "${1:-build}" in build|-*) migrated ;; esac
  OUT="$(HOME="$H" bash "$R/lib/settings-build.sh" "$@" 2>&1)"; RC=$?
}
q() { jq -c "$1" "$A"; }                                 # read the active file
p() { jq -cS "${1:-.}" "$P"; }                           # the private one
edit() { jq "$1" "$A" > "$H/t" && cat "$H/t" > "$A"; }   # the interface
same() { jq -n --slurpfile x "$1" --slurpfile y "$2" '$x == $y'; }
real() { if [ -L "$A" ]; then echo link; else echo file; fi; }
OUT=""; RC=0; N=0; git init -q -b main "$R"; commit .
# A HOME that takes a build is prepared once per repository, then copied.
snapshot() {   # <name> <command…>
  local at="$R.snap-$1"; shift
  if [ -d "$at" ]; then fresh; cp -pR "$at/." "$C/"; return; fi
  "$@"; cp -pR "$C" "$at"
}
# ── what jq 1.6 refuses, and five parameters at most ──
FILTERS=("$ROOT"/lib/settings-{build,report,preview}.jq)
KEYWORDS='__loc__|and|as|catch|def|elif|else|end|foreach|if|import|include'
KEYWORDS="$KEYWORDS|label|not|or|reduce|then|try"
check Q1-no-keyword-bound "$(cat "${FILTERS[@]}" \
  | grep -cE "[\$]($KEYWORDS)([^A-Za-z0-9_]|\$)")" 0
check Q2-five-parameters "$(cat "${FILTERS[@]}" \
  | grep -cE '^def [a-z0-9_]+\(([^;)]*;){5}')" 0
# ── the same configuration as the link ──
fresh link
jq '.model = "mine" | del(.theme) | .autoCompactWindow = 5
  | .modelSettings.m1.autoCompactWindow = 7 | .enabledPlugins["o@m"] = true
  | .permissions.allow += ["Bash(mine)"]' <<<"$BASE" > "$WORK/dirty"
cat "$WORK/dirty" > "$R/settings.json"
run status; check K1-status-writes-nothing \
  "$RC:$(has "$OUT" 'still a link'):$(ls -A "$C")" 3:yes:settings.json
run build --keep 'Bash(mine)'
check K2-same "$RC:$(real):$(same "$A" "$WORK/dirty"):$(cmp \
  "$R/settings.json" "$WORK/dirty")" 0:file:true:
check K3-private "$(p)" '{"autoCompactWindow":5,"enabledPlugins":{"o@m":true},'\
'"model":"mine","modelSettings":{"m1":{"autoCompactWindow":7}},'\
'"permissions":{"allow":["Bash(mine)"]},"theme":null}'
commit .; run status; check K4-restored "$RC:$(same "$A" "$WORK/dirty")" 0:true
# ── the interface, the base, and both ──
edit '.model = "other" | .enabledPlugins["q@m"] = true | .theme = "light"
  | .permissions.allow = ["Bash(new)","a2","a1","Bash(mine)"]'
run status; check I1-a-choice-not-yet-taken-in "$RC:$(has "$OUT" \
  'not taken in')" 3:yes
run build --keep 'Bash(new)'
check I0-taken-in-and-said "$(has "$OUT" '(was "mine")')" yes
run build; commit '.model = "newer" | .env.E = "2"'
run status; check I2-behind "$RC:$(has "$OUT" 'would drop')" 4:no
run build; check I3-choices-over-base "$(q '[.model, .enabledPlugins["q@m"],
  .theme, .permissions.allow, .env.E]')" \
  '["other",true,"light",["a1","a2","Bash(mine)","Bash(new)"],"2"]'
edit 'del(.enabledPlugins["q@m"]) | .enabledPlugins["o@m"] = false'; run build
check I4-plugins-back-to-the-base "$(p .enabledPlugins)" '{}'
commit .; ln -sf "$R/settings.json" "$A"   # what the old link.sh does
edit '.model = "by-link"'; run build
check I5-choice-through-the-link "$(real):$(q .model)" 'file:"by-link"'
commit .; ln -sf "$R/settings.json" "$A"; run build
check I6-clean-link "$(q '[.model, .theme]')" '["by-link","light"]'
edit '.enabledPlugins["p@m"] = false'; run start
check I7-turned-off-named "$(has "$OUT" 'base enables p@m, you turned')" yes
run build; check I8-stays-on "$(q '.enabledPlugins["p@m"]'):$(p \
  .enabledPlugins):$(has "$OUT" 'enables p@m')" 'true:{}:yes'
cp "$P" "$WORK/p"
jq '.enabledPlugins["p@m"] = false' "$WORK/p" > "$P"; run status
check I9-nor-by-the-private-file "$RC:$(has "$OUT" 'base enables p@m')" 4:yes
cat "$WORK/p" > "$P"
# ── the Advisor base, an old session, what does not stay ──
edit '.advisor = "changed here" | .env.MINE = "hush" | .disableAllHooks = true
  | .hooks.Stop += [{"hooks":[{"type":"command","command":"mine.sh"}]}]'
run start; check A0-said-before "$(grep -c . <<<"$OUT"):$(has "$OUT" \
  env.MINE):$(has "$OUT" advisor):$(has "$OUT" hush)" 1:yes:yes:no
cp "$A" "$WORK/memory"; commit "$AFTER"
run status; check A1-missing \
  "$RC:$(has "$OUT" 'permissions.deny: 1 missing')" 3:yes
run start; check A2-start "$RC:$(grep -c 'make link' <<<"$OUT")" 0:1
gone='[.advisor, .hooks.SubagentStart, .env.MINE, .disableAllHooks,
  (.hooks.Stop | length), (.permissions.deny | length), .model]'
none='["changed here",null,"hush",null,1,3,"by-link"]'
run build; check A3-ground-wins-keys-carried "$RC:$(q "$gone")" "5:$none"
check A4-named "$(grep -cE '^  (protection  (env\.MINE|disableAllHooks|'\
'hooks\.Stop)|outside  advisor):' <<<"$OUT")" 4
numbered() { find "$S" -name '0*' ! -name '*.ref.json' | sort; }
refs() { find "$S" -name '0*.ref.json' | sort; }
check A6-saved "$(same "$(numbered | tail -n 1)" "$WORK/memory")" true
cat "$WORK/memory" > "$A"; run build
check A7-old-session "$(q "$gone")" "$none"
run build --drop advisor --drop env.MINE; run start
check A8-silent-once-decided "$RC:$OUT:$(q '[.advisor, .env.MINE]')" \
  '0::[null,null]'
# ── refused, ignored, Git ──
cp "$A" "$WORK/a"; cp "$P" "$WORK/p"
for bad in '{"permissions":{"deny":[]}}' '{"hooks":{}}' '{"model":'; do
  printf '%s' "$bad" > "$P"; run build; check "G1-refused $bad" \
    "$RC:$(has "$OUT" settings.personal):$(cmp "$A" "$WORK/a")" 1:yes:
done
cat "$WORK/p" > "$P"; edit '.theme = 3 | .enabledPlugins = "x"'; run build
check G2-wrong-type-in-the-active-file "$RC:$(q '[.theme, .enabledPlugins]'):$(
  grep -c 'ignored   active file' <<<"$OUT")" \
  '0:["light",{"p@m":true,"o@m":false}]:2'
echo '{"theme":3,"model":"kept","enabledPlugins":{"q@m":"x"}}' > "$P"
chmod 644 "$P"; run build
check G3-wrong-type-in-the-private-file "$RC:$(q '[.theme, .model]'):$(
  grep -c 'ignored   private file' <<<"$OUT"):$(p .theme):$(find "$C" -name \
  '*.json' -type f ! -perm 600)" '0:["dark","kept"]:2:3:'
edit '.disableAllHooks = true'; run status; check G9-hooks-off "$RC" 3
run build; printf '#!/bin/sh\necho "git: broken" >&2; exit 1' > "$WORK/bin/git"
chmod +x "$WORK/bin/git"; cp "$A" "$WORK/a"
OUT="$(PATH="$WORK/bin:$PATH" HOME="$H" bash "$R/lib/settings-build.sh" 2>&1)"
check G5-git-fails "$?:$(has "$OUT" 'git: broken'):$(cmp "$A" "$WORK/a")" 1:yes:
rm -f "$WORK/bin/git"; fresh; jq . <<<"$BASE" > "$WORK/plain/settings.json"
HOME="$H" bash "$WORK/plain/lib/settings-build.sh" >/dev/null
check G6-no-repository "$?:$(same "$A" "$WORK/plain/settings.json")" 0:true
printf '{"model":' > "$A"; run build
check G7-malformed "$RC:$(cat "$A")" '1:{"model":'
run undo; check G8-malformed-undo "$RC:$(q .model)" '0:"base"'
# ── a build cut before each of its renames, then an interface write or not ──
cat > "$WORK/bin/mv" <<'MV'
#!/bin/sh
if [ -z "${RACED:-}" ]; then echo x >> "$CUT"
  [ "$(grep -c . "$CUT")" -ne "$AT" ] || { kill -9 "$PPID"; exit 1; }
else case "$*" in *"${ON:-}"*)
  jq '.model = "raced"' "$RACED" > "$RACED.t"; cat "$RACED.t" > "$RACED" ;;
esac; fi
exec /bin/mv "$@"
MV
chmod +x "$WORK/bin/mv"
start() {   # link | real | built
  commit .; fresh; echo '{"theme":"copied"}' > "$P"
  local add='.model = "m" | .permissions.allow += ["Bash(invented one)"]'
  case "$1" in
    link) ln -s "$R/settings.json" "$A"; edit "$add" ;;
    real) echo '{"model":"m","theme":"default","junk":1,"permissions":
      {"allow":["Bash(invented one)"]}}' > "$A" ;;
    built) snapshot start run build; edit "$add"; commit "$AFTER" ;;
  esac
}
state() { echo "$(jq -cS . "$A") $(p)"; }
apart() {   # <name> <offset>: in a job, its own repository and HOME numbers
  R="$WORK/repo-$1"; mkdir -p "$R/lib"; N=$((N + $2))
  cp "$ROOT"/lib/settings-* "$R/lib/"
  git -C "$R" init -q -b main; commit .
}
cut_from() {   # <link | real | built> <late edit> <file of the result>
  local at want seen="" kept="" keep=(build --keep 'Bash(invented one)')
  start "$1"; run "${keep[@]}"; edit "$2"; run "${keep[@]}"; want="$(state)"
  for at in 1 2 3 4 5 6 7 8; do
    start "$1"; : > "$H/cut"; migrated
    (HOME="$H" CUT="$H/cut" AT=$at PATH="$WORK/bin:$PATH" bash \
      "$R/lib/settings-build.sh" "${keep[@]}"; :) >/dev/null 2>&1
    seen="$seen$(jq -r '.model' "$A")"; edit "$2"; run "${keep[@]}"
    [ "$(state)" = "$want" ] || seen="$seen!"
    kept="$kept$(jq -r 'if .permissions.allow | index(["Bash(invented one)"])
      then "" else "lost" end' "$A")"
  done
  printf '%s|%s' "$seen" "$kept" > "$3"
}
# ── carried until decided ──
MK='{"source":{"source":"github","repo":"invented/place"}}'
WITH='.extraKnownMarketplaces.bm = {"source":{"source":"directory",
  "path":"/invented/base"}}'
KB='.statusLine = {"type":"command","command":"sl.sh"} | .cleanup = 30'
first_built() { fresh link; run build; }
built() {   # the base of these groups, a HOME built from its link
  commit "$KB"; snapshot built first_built
}
waits() {   # <kind>: the places of that kind, in the order of the names
  sed -n "s/^  $1  \([^:]*\):.*/\1/p" <<<"$OUT" | LC_ALL=C sort -u \
    | tr '\n' ' '
}
keys() { q '[.mine, .cleanup, .permissions.deny[2]]'; }
carried_checks() {
built; edit '.mine = "ZZ_value1"'; commit "$KB | .permissions.deny += [\"d9\"]"
run build
check K10-refusal-lands-key-carried "$RC:$(keys)" '5:["ZZ_value1",30,"d9"]'
check K11-never-stored "$(p 'has("keep")'):$(jq -c 'has("mine")' \
  "$C/settings.built.json"):$(has "$OUT" ZZ_value1)" false:false:no
run build; a="$RC:$(waits outside)"; commit "$KB | .env.E = \"2\""; run build
check K12-asked-again "$a|$RC:$(waits outside):$(q .mine)" \
  '5:mine |5:mine :"ZZ_value1"'
run status; check K13-status "$RC:$(waits outside):$(has "$OUT" ZZ_value1)" \
  '5:mine :no'
run build --keep mine
check K14-keep "$RC:$(p .keep):$(q .mine)" '0:{"mine":"ZZ_value1"}:"ZZ_value1"'
edit '.mine = "ZZ_value2"'; run build; commit "$KB | .env.E = \"3\""; run build
check K15-kept-follows "$RC:$(p .keep.mine):$(q '[.mine, .env.E]')" \
  '0:"ZZ_value2":["ZZ_value2","3"]'
run status; check K16-kept-listed "$RC:$(has "$OUT" \
  'kept      mine: kept by your decision'):$(has "$OUT" ZZ_value)" 0:yes:no
edit 'del(.mine)'; run build
check K17-removed-there "$RC:$(p 'has("keep")'):$(q 'has("mine")'):$(has \
  "$OUT" 'no longer kept')" 0:false:false:yes
edit '.mine = "ZZ_value1"'; cp "$A" "$H/with"; run build --drop mine
a="$RC:$(q 'has("mine")'):$(same "$(numbered | tail -n 1)" "$H/with")"
cat "$H/with" > "$A"; run build
check K18-drop-then-asked "$a:$RC:$(waits outside)" '0:false:true:5:mine '
commit "$KB | .env.E = \"3\" | .mine = \"ZZ_value1\""; run build; a="$RC"
run status; check K19-moved-to-the-base "$a:$RC:$(p 'has("keep")')" 0:0:false
# an ordinary base key with another value
built; edit '.cleanup = 7'; run build
check K20-changed-base-key "$RC:$(q .cleanup):$(waits outside):$(jq -c \
  'has("cleanup")' "$C/settings.built.json")" '5:7:cleanup :false'
commit "$KB | .cleanup = 31"; run build
check K21-still-carried "$RC:$(q .cleanup)" 5:7
run build --drop cleanup; check K22-base-again "$RC:$(q .cleanup)" 0:31
edit 'del(.cleanup)'; run build
check K23-removed-base-key-comes-back "$RC:$(q .cleanup):$(has "$OUT" \
  'update  cleanup: removed by hand')" 0:31:yes
# a kept value the base also sets
edit '.cleanup = 7'; run build --keep cleanup; run status
check K24-kept-over-base "$RC:$(q .cleanup):$(has "$OUT" \
  'preference  cleanup: kept')" 4:7:yes
}
# ── the ground of the base ──
ground_checks() {
ground='[.hooks, .autoMode, .disableAllHooks, .permissions]'
built; cp "$A" "$H/base"
edit '.autoMode = {"hard_deny":[],"allow":["ZZ_auto"]} | .disableAllHooks = true
  | .permissions.defaultMode = "bypassPermissions" | .permissions.ask = []
  | .permissions.allow = ["a1"]
  | .permissions.additionalDirectories = ["/ZZ_folder"]
  | .permissions.deny = ["d1","ZZ_deny"] | del(.hooks.Stop)
  | .hooks.PreToolUse = [{"hooks":[{"type":"command","command":"ZZ_hook"}]}]'
run status; a="$RC:$(waits protection):$(has "$OUT" ZZ_)"
check G12-both-ways-said "$(grep -c -e 'deny: 1 missing' \
  -e 'deny: 1 not from the base' <<<"$OUT")" 2
check G10-ground-named "$a" '3:autoMode disableAllHooks hooks.PreToolUse '\
'hooks.Stop permissions.additionalDirectories permissions.allow '\
'permissions.ask '\
'permissions.defaultMode permissions.deny :no'
run build; check G11-ground-is-the-base "$RC:$(jq -c "$ground" "$A")" \
  "0:$(jq -c "$ground" "$H/base")"
# ── names that may touch a protection ──
built
GUARDED=(allowThing denyList disableThing skipIt strictKnown blocked_x
  forceLogin hooksExtra permissionX sandbox credentialStore authMethod
  mcpServers apiKeyHelper policies excludes secrets tokenX commandX
  enableMcpjsonServers defaultMode trustX bypassX outer MCPServers allTokens)
HARMLESS=(allowedThings includeCoAuthoredBy modelling tokenizer authored)
for k in "${GUARDED[@]}" "${HARMLESS[@]}"; do
  edit ".[\"$k\"] = 1"
done
# The documented ones of these names take a value of their type.
edit '.sandbox = {"a":1} | .apiKeyHelper = "1" | .includeCoAuthoredBy = true'
# statusLine is guarded by its name, even with no word of the list in it.
edit '.outer = {"a":[{"enableSandbox":1}]} | .env.MINE = "1"
  | .statusLine = {"type":"other","command":"sl.sh"}'
sorted() { printf '%s\n' "$@" | LC_ALL=C sort | tr '\n' ' '; }
want="$(sorted "${GUARDED[@]}" env.MINE statusLine)"
run status; check W1-guarded-names "$RC:$(waits protection)" "3:$want"
check W2-harmless-names "$(waits outside)" "$(sorted "${HARMLESS[@]}")"
run build; check W3-carried "$RC:$(q '[.sandbox, .env.MINE, .statusLine.type,
  .includeCoAuthoredBy]')" '5:[{"a":1},"1","other",true]'
built; edit '.env.MINE = "ZZ_env" | .statusLine.command = "ZZ_line"'
run build --keep env.MINE --keep statusLine
check W4-kept "$RC:$(p .keep)" '0:{"env":{"MINE":"ZZ_env"},'\
'"statusLine":{"command":"ZZ_line","type":"command"}}'
run status; check W5-kept-still-said "$RC:$(grep -c \
  'kept by your decision, may touch a protection' <<<"$OUT"):$(has \
  "$OUT" ZZ_)" \
  4:2:no
# a container of the wrong type: said by the tool, never by jq
fresh; echo '{"permissions":["x"],"model":"m"}' > "$A"; run build
check W6-wrong-permissions "$RC:$(has "$OUT" 'jq: '):$([ -e \
  "$S/first.ref.json" ] && [ -e "$S/000001.ref.json" ] && echo refs)" 0:no:refs
echo '{"permissions":["x"]}' > "$P"; run build --keep 'Bash(y)'
check W7-wrong-permissions-private "$RC:$(has "$OUT" 'jq: ')" 0:no
}
refused() {   # <name> <text expected> <flag…>: nothing written
  local n="$1" t="$2"; shift 2; run build "$@"
  check "$n" "$RC:$(has "$OUT" "$t"):$(cmp "$A" "$H/a" && echo same):$([ -e \
    "$P" ] && p 'has("keep")')" 1:yes:same:false
}
# ── what keep may not hold, and flags refused ──
refusal_checks() {
built; edit '.mine = 1 | .env.MINE = "1" | .["Bash(two)"] = 1
  | .permissions.allow += ["Bash(two)"]'; cp "$A" "$H/a"
refused D20-key-and-permission 'ambiguous name' --keep 'Bash(two)'
# an escape: a newline would be refused by the shape of the rule anyway
refused D21-control-character 'cannot keep' --keep $'Bash(a\x1bb)'
refused D22-invisible 'cannot keep Bash(a\u200bb)' \
  --keep $'Bash(a\xe2\x80\x8bb)'
refused D10-unknown-name 'unknown name' --keep nothing
refused D11-closed-name 'unknown name' --keep model
refused D12-ground-name 'unknown name' --drop hooks
refused D13-twice 'given twice' --keep mine --keep mine
refused D14-both 'given twice' --keep mine --drop mine
refused D15-one-bad-of-two 'unknown name' --keep mine --drop nothing
refused D16-no-name 'usage' --keep
cp "$P" "$WORK/p"
for bad in model enabledPlugins extraKnownMarketplaces permissions hooks \
  autoMode disableAllHooks env; do
  printf '{"keep":{"%s":{}}}' "$bad" > "$P"
  [ "$bad" != env ] || echo '{"keep":{"env":"ZZ_flat"}}' > "$P"
  run build; check "D17-file-keep-$bad" "$RC:$(has "$OUT" "keep.$bad"):$(cmp \
    "$A" "$H/a" && echo same):$(has "$OUT" ZZ_)" 1:yes:same:no
done
echo '{"keep":"ZZ_flat"}' > "$P"; run build
check D18-keep-not-an-object "$RC:$(has "$OUT" keep):$(has "$OUT" ZZ_)" 1:yes:no
for bad in '{"mine":"password=ZZ_hand000"}' '{"env":{"A_TOKEN":"ZZ_hand000"}}' \
  '{"mine":{"a":[{"privateKey":"ZZ_hand000"}]}}'; do
  printf '{"keep":%s}' "$bad" > "$P"; run build
  check "D19-secret-by-hand $bad" "$RC:$(has "$OUT" keep.):$(has "$OUT" \
    ZZ_hand):$(cmp "$A" "$H/a" && echo same)" 1:yes:no:same
done
cat "$WORK/p" > "$P"
}
# ── no secret in the private file, nor in any output ──
secret_checks() {
leaks() {   # files that hold one, the active file and the backups apart
  grep -rl ZZSECRET "$C" 2>/dev/null | grep -v -e "^$S/" -e "^$A\$" | grep -c .
}
built
edit '.mine = "sk-ZZSECRET1abcdefghijklmnop" | .svc.password = "ZZSECRET2"
  | .permissions.allow += ["Bash(x --token=ZZSECRET3abc)"]
  | .extraKnownMarketplaces.mk = {"source":{"source":"git",
    "url":"https://bob:ZZSECRET4@example.invalid/r.git"}}
  | .theme = "password=ZZSECRET5" | .env.API_TOKEN = "ZZSECRET6"
  | .modelSettings.m1.note = "Authorization: Bearer ZZSECRET7abc"'
run status; all="$OUT"
check S1-status "$RC:$(has "$OUT" 'permissions.allow, entry 3')" 3:yes
run preview; all="$all$OUT"
check S11-preview "$(has "$OUT" 'Protections:'):$(has "$OUT" ZZSECRET)" yes:no
run start; all="$all$OUT"; run build; all="$all$OUT"
check S2-build "$RC:$(has "$all" ZZSECRET):$(leaks)" 5:no:0
check S3-permission-left-out "$(q '.permissions.allow'):$(q '[.theme, .mine]' \
  | grep -c ZZSECRET)" '["a1","a2"]:1'
check S4-private-holds-none "$(p)" '{}'
check S10-references-hold-none "$(grep -l ZZSECRET "$C/settings.built.json" \
  "$S"/*.ref.json | grep -c .)" 0
check S5-no-command-to-keep "$(has "$OUT" '--keep'):$(has "$OUT" \
  'shell environment')" no:yes
cp "$A" "$H/a"
for name in mine svc theme env.API_TOKEN modelSettings \
  extraKnownMarketplaces.mk; do
  refused "S6-keep-refused-$name" 'cannot keep' --keep "$name"
done
run build --drop mine --drop svc --drop theme --drop env.API_TOKEN \
  --drop modelSettings --drop extraKnownMarketplaces.mk
check S7-dropped "$RC:$(grep -c ZZSECRET "$A"):$(leaks)" 0:0:0
# a secret the person wrote in the private file: not printed, left there
echo '{"permissions":{"allow":["Bash(y token=ZZSECRET8xyz)"]},
  "model":"token=ZZSECRET9xyz"}' > "$P"; run build; all="$OUT"; run status
check S8-hand-private "$(has "$all$OUT" ZZSECRET):$(q .permissions.allow):$(
  p .permissions.allow | grep -c ZZSECRET8)" 'no:["a1","a2"]:1'
# a kept value that turns into a secret is carried, the old one stays stored
built; edit '.mine = "plain"'; run build --keep mine
edit '.mine = "secret: ZZSECRET10"'; run build
check S9-kept-turns-secret "$RC:$(p .keep.mine):$(q .mine):$(has "$OUT" \
  ZZSECRET)" '5:"plain":"secret: ZZSECRET10":no'
}
# ── what the history of the base holds ──
history_checks() {
commit "$KB | .gone = \"ZZ_old\" | .env.GONE = \"ZZ_old\""; commit "$KB"
old='.gone = "ZZ_old" | .env.GONE = "ZZ_old"'
fresh; jq "$KB | $old" <<<"$BASE" > "$A"; run build
check H1-base-held-it "$RC:$(q '[.gone, .env.GONE]')" '0:[null,null]'
fresh; jq "$KB | $old | .gone = \"new\"" <<<"$BASE" > "$A"; run build
check H2-never-held "$RC:$(q '[.gone, .env.GONE]'):$(waits outside)" \
  '5:["new",null]:gone '
git clone -q --depth 2 "file://$R" "$WORK/shallow"; mkdir -p "$WORK/shallow/lib"
cp "$R"/lib/settings-* "$WORK/shallow/lib/"
fresh; jq "$KB | $old" <<<"$BASE" > "$A"; migrated
OUT="$(HOME="$H" bash "$WORK/shallow/lib/settings-build.sh" 2>&1)"
check H3-shallow-asks "$?:$(q .gone)" '5:"ZZ_old"'
}
# ── one file with everything at once, and its printed commands ──
everything_checks() {
built; commit "$KB | .permissions.deny += [\"d9\"] | .cleanup = 31"
edit ".mine = \"ZZ_mine\" | .cleanup = 30 | .[\"it's mine\"] = 1
  | .env.MINE = \"ZZ_env\""
jq '.cleanup = 29' "$A" > "$H/t"; cat "$H/t" > "$A"; cp "$A" "$H/all"
run status; check E1-status "$RC:$(waits protection):$(waits outside)" \
  "3:env.MINE permissions.deny :cleanup it's mine mine "
run build; check E2-build "$RC:$(q '[.permissions.deny[2], .mine, .cleanup,
  .env.MINE]'):$(has "$OUT" ZZ_)" '5:["d9","ZZ_mine",29,"ZZ_env"]:no'
obey --keep; run status
check E3-keep-as-printed "$RC:$(p '.keep | keys | length')" 4:4
cat "$H/all" > "$A"; echo '{}' > "$P"; obey --drop; run status
check E4-drop-as-printed "$RC:$(q '[.mine, .cleanup, .env.MINE]')" \
  '0:[null,31,null]'
# ── kinds ──
built; edit '.env = "ZZ_flat"'; run status
check T10-env-wrong-type "$RC:$(has "$OUT" 'ignored   active file, env'):$(has \
  "$OUT" ZZ_)" 4:yes:no
built; commit "$KB | .theme = \"light\""; run status
check T11-base-moved "$RC:$(has "$OUT" 'update  theme')" 4:yes
}
# ── names: shared, secret-looking, with a newline ──
obey() {   # <flag>: every printed command with it, as printed
  local line cmd=""; run status
  while IFS= read -r line; do
    case "$line" in "    bash "*" build $1 "*) cmd="$line" ;;
      *) [ -z "$cmd" ] || cmd="$cmd"$'\n'"$line" ;;
    esac
    case "$cmd" in *"'") OUT="$(HOME="$H" bash -c "$cmd" 2>&1)"; cmd="" ;; esac
  done <<<"$OUT"
}
names_checks() {
built; edit '.["env.MINE"] = "plain" | .env.MINE = "password=ZZSECRET1"
  | .["extraKnownMarketplaces.mk"] = 1 | .extraKnownMarketplaces.mk =
    {"source":{"url":"https://bob:ZZSECRET2@example.invalid/r"}}'
cp "$A" "$H/a"
refused Y1-shared-name-keep 'ambiguous name' --keep env.MINE
refused Y2-shared-name-drop 'ambiguous name' --drop env.MINE
refused Y3-shared-with-a-listed-place 'ambiguous name' \
  --keep extraKnownMarketplaces.mk
run status; check Y4-no-command-for-them "$(has "$OUT" "--keep 'env.MINE'"
  ):$(has "$OUT" 'same name')" no:yes
# a key name that looks like a secret
built; edit '.["password=ZZNAME11111"] = 1
  | .env["token=ZZNAME22222"] = "v"
  | .enabledPlugins["token=ZZNAME33333"] = true
  | .extraKnownMarketplaces["password=ZZNAME44444"] = {"source":{}}
  | .theme = 3 | .modelSettings = {"secret=ZZNAME55555":1}
  | .hooks["password=ZZNAME12121"] = [{"hooks":[{"command":"x"}]}]'
run status; all="$OUT"; run start; all="$all$OUT"
run preview; all="$all$OUT"
check Y11-preview-withholds "$(has "$OUT" ZZNAME):$(has "$OUT" \
  'hooks, key')" no:yes
run build; all="$all$OUT"; run build --drop 'password=ZZNAME66666'
all="$all$OUT"
check Y5-name-withheld "$(has "$all" ZZNAME):$(has "$all" \
  'top level, key'):$(has "$all" 'env, key')" no:yes:yes
check Y9-hook-event-withheld "$(has "$all" 'hooks, key')" yes
check Y6-name-never-stored "$(grep -c ZZNAME "$P" "$C/settings.built.json" \
  | tr '\n' ' ')" "$P:0 $C/settings.built.json:0 "
for bad in '{"password=ZZNAME77777":1}' '{"keep":{"token=ZZNAME88888":1}}' \
  '{"enabledPlugins":{"password=ZZNAME99999":"x"}}'; do
  printf '%s' "$bad" > "$P"; run status
  check "Y7-private-name $bad" "$(has "$OUT" ZZNAME):$(has "$OUT" \
    'name withheld')" no:yes
done
# a name with a newline or a quote: the printed command names that key
built; edit '.["two\nlines'"'"'"] = 1 | .["zero\u200bwide"] = 1'
run status; all="$OUT"
check Y10-invisible-escaped "$(has "$all" 'zero\u200bwide'):$(has "$all" \
  $'zero\xe2\x80\x8b')" yes:no
obey --keep; run status
check Y8-newline-as-printed "$RC:$(p '.keep | keys | length'):$(p \
  '.keep | has("two\nlines'"'"'") and has("zero\u200bwide")')" 0:2:true
}
# ── what leaves keep, and how a kept key is told ──
keeps_checks() {
built; edit '.mine = "ZZ_v"'; run build; n="$(numbered | grep -c .)"
run build --keep mine
check V1-backup-on-a-decision "$(($(numbered | grep -c .) - n))" 1
cp "$A" "$H/a"
run build --drop mine
check V2-drop-on-a-kept-key "$RC:$(has "$OUT" 'kept by your decision'):$(has \
  "$OUT" settings.personal.json):$(cmp "$A" "$H/a" && echo same)" 1:yes:yes:same
edit 'del(.mine)'; run build
check V3-backup-before-it-leaves "$(has "$OUT" 'no longer kept'):$(jq -c \
  .mine "$(numbered | tail -n 1)")" 'yes:"ZZ_v"'
run undo; check V4-undo-brings-it-back "$RC:$(q .mine)" '0:"ZZ_v"'
# texts after a build
built; edit '.model = "z" | .permissions.allow += ["a1"]'; run status
a="$(has "$OUT" 'not taken in')"; run build
check V5-no-late-text-after-a-build "$a:$(has "$OUT" 'not taken in'):$(has \
  "$OUT" 'not what a build gives')" yes:no:no
# what the undo took back is not applied, whatever the private file holds
built; run build --keep 'Bash(undone)'; run undo; run status
check V6-not-applied-after-undo "$(has "$OUT" 'Bash(undone): a build adds it'
  ):$(has "$OUT" 'Bash(undone) (skips')" yes:no
}
# ── what looks like a secret, the base's own, the way back's command ──
shapes_checks() {
built; edit '.modelSettings.m1.apiKey = "ZZSECRETa"
  | .extraKnownMarketplaces.mk = {"source":{"source":"git","url":"u",
    "headers":{"Authorization":"ZZSECRETb"}}}
  | .a = {"SVCPassword":"ZZSECRETc"} | .b = {"dbCredentials":"ZZSECRETd"}'
run build; all="$OUT"; run status; all="$all$OUT"
check Z1-names-in-listed-places "$(p):$(has "$all" ZZSECRET):$(q \
  '[.modelSettings.m1.apiKey, (.extraKnownMarketplaces | keys)]')" \
  '{}:no:["ZZSECRETa",["mk"]]'
check Z2-plural-and-acronym "$(has "$all" "--keep 'a'"):$(has "$all" \
  "--keep 'b'"):$(has "$all" "--drop 'a'"):$(has "$all" "--drop 'b'")" \
  no:no:yes:yes
# a place the base holds follows the base, secret or not
commit "$KB | $WITH"; fresh link; run build
edit '.extraKnownMarketplaces.bm = {"source":{"source":"git",
  "url":"https://bob:ZZSECRETe@example.invalid/x"}}
  | del(.env.E, .statusLine)'
run status
check Z3-base-entries-removed-by-hand "$RC:$(waits protection)" \
  '3:env.E statusLine '
run build; check Z4-base-marketplace-wins \
  "$RC:$(q .extraKnownMarketplaces.bm.source.path):$(has "$OUT" ZZ_)" \
  '0:"/invented/base":no'
edit '.permissions.allow += ["Bash(gh auth token refresh)"]'; run status
check Z5-a-command-is-no-secret "$(has "$OUT" 'looks like a secret')" no
# a plugin the base turns on takes no other value than true
local off
for off in '[]' '["9.9.9"]'; do
  commit "$KB"; built; edit ".enabledPlugins[\"p@m\"] = $off"; run status
  a="$RC:$(has "$OUT" 'base enables p@m, you turned')"; run build
  check "Z9-base-plugin $off" "$a:$(q '.enabledPlugins["p@m"]'):$(p \
    .enabledPlugins)" '4:yes:true:{}'
  echo "{\"enabledPlugins\":{\"p@m\":$off}}" > "$P"; run status
  a="$RC:$(has "$OUT" 'your private file turns it off')"; run build
  check "Z10-private-plugin $off" "$a:$(q '.enabledPlugins["p@m"]')" \
    4:yes:true
done
# the order inside a hook counts, in the base's ground and in a guarded key
commit "$KB | .statusLine.args = [\"1\",\"2\"]
  | .hooks.Stop[0].hooks[0]
    += {args:[\"a\",\"b\"],allowedEnvVars:[\"X\",\"Y\"]}"
for turned in args allowedEnvVars; do
  fresh link; run build
  edit ".hooks.Stop[0].hooks[0].$turned |= reverse"
  run status; a="$RC"; run build; run status
  check "Z6-order-in-a-hook $turned" "$a:$RC" 3:0
done
edit '.statusLine.args |= reverse'; run status
check Z7-order-in-a-guarded-key "$RC:$(waits protection)" '3:statusLine '
# the way back never copies carried keys or a secret into the tracked file
for held in carried secret; do
  commit .; fresh link; edit '.model = "mine"'; run build
  if [ "$held" = carried ]; then edit '.mine = "ZZ_c"'
  else echo '{"model":"token=ZZSECRETf1"}' > "$P"; fi
  run build; commit .; run undo --first
  check "Z8-no-command-with-$held" "$(has "$OUT" '  cp '):$(has "$OUT" \
    'by hand'):$(has "$OUT" 'applied: model'):$(has "$OUT" ', mine'):$(has \
    "$OUT" ZZ_)" "no:yes:yes:$([ "$held" = carried ] && echo yes || echo no):no"
done
}
# ── added permissions ──
allowed() { q .permissions.allow; }
perm_checks() {
local one='Bash(npm test)' two="Bash(it's here)" both
both="$(jq -cn '$ARGS.positional' --args "$one" "$two")"
built; jq '.permissions.allow += $ARGS.positional' "$A" --args "$one" "$two" \
  'Bash(*)' > "$H/t"; cat "$H/t" > "$A"
run status; check P10-left-out-named "$RC:$(has "$OUT" \
  "$one: added without your decision, left out"):$(has "$OUT" \
  'Bash(*): added without your decision, left out; cannot be kept: a whole')" \
  3:yes:yes
cp "$A" "$H/memory"; run build
check P11-not-applied "$RC:$(allowed):$(p):$(has "$OUT" "--keep '$one'")" \
  '0:["a1","a2"]:{}:yes'
cat "$H/memory" > "$A"; obey --keep
check P12-one-command-keeps-all "$(p .permissions.allow)" "$both"
run build; run build; run status
check P13-kept-and-listed "$RC:$(has "$OUT" \
  "permissions.allow: $one (skips the auto mode check)")" 0:yes
cp "$A" "$H/memory"; cp "$A" "$H/a"
refused P14-drop-on-a-kept-one 'kept by your decision' --drop "$two"
refused P15-a-whole-tool 'a whole tool' --keep 'Bash(*)'
refused P16-unknown-still 'unknown name' --drop 'Bash(never seen)'
refused P17-a-secret 'looks like a secret' \
  --keep 'Bash(x --token=ZZSECRET99abc)'
check P17-not-printed "$(has "$OUT" ZZSECRET)" no
# removed by the person, then written back by an old session
local n; n="$(numbered | grep -c .)"
edit '.permissions.allow -= ["Bash(npm test)"]'; run build
check P18-removed-there-leaves "$(p .permissions.allow):$(($(numbered \
  | grep -c .) - n)):$(jq '.permissions.allow | index(["Bash(npm test)"])
  != null' "$(numbered | tail -n 1)")" "[\"Bash(it's here)\"]:1:true"
check P23-removed-named "$(has "$OUT" \
  "$one: removed in the interface: no longer kept")" yes
cat "$H/memory" > "$A"; run status
check P19-written-back "$RC:$(has "$OUT" "$one: added without"):$(has "$OUT" \
  'removed from the base')" 3:yes:no
run build; check P20-and-removed "$(has "$(allowed)" npm):$(has "$(p)" npm)" \
  no:no
# a kept one the base has since come to refuse
commit "$KB | .permissions.deny += [\"Bash(it*)\",\"mcp__srv\"]
  | .permissions.allow += [\"Bash(of the base)\"]"; run build
a="$(has "$OUT" 'not applied')"; run build
check P21-refused-since "$a:$(has "$OUT" 'not applied'):$(allowed):$(has \
  "$(p)" here)" 'yes:yes:["a1","a2","Bash(of the base)"]:yes'
run status; check P22-and-said "$RC" 3
cp "$A" "$H/a"
refused P24-whole-mcp-server 'meets a refusal' --keep mcp__srv__tool
cp "$P" "$H/pp"; run build --keep 'Bash(of the base)'
check P25-base-permission-not-stored "$RC:$(cmp "$P" "$H/pp" \
  && echo same)" 0:same
}
# ── an old session writes its memory back ──
old_checks() {
built; cp "$A" "$R/memory"
local less="$KB | .permissions.allow -= [\"a2\"]"
commit "$less"; run build; check O1-gone "$(allowed)" '["a1"]'
cat "$R/memory" > "$A"; run status
check O2-named "$RC:$(has "$OUT" \
  'a2: added without your decision, left out, removed from the base')" 3:yes
run start; a="$(has "$OUT" 'removed from the base')"; run start
check O3-at-each-opening "$a:$(has "$OUT" 'removed from the base')" yes:yes
run build; check O4-removed-never-stored "$(allowed):$(p)" '["a1"]:{}'
# with a refusal and a hook the base added since, and an unknown key
commit "$less | .permissions.deny += [\"d9\"] | .hooks.PreToolUse =
  [{\"hooks\":[{\"type\":\"command\",\"command\":\"g.sh\"}]}]"; run build
jq '.mine = 1' "$R/memory" > "$A"; run status
check O5-all-at-once "$RC:$(waits protection):$(waits outside)" \
  '3:hooks.PreToolUse permissions.allow permissions.deny :mine '
run build; check O6-all-at-once-built "$RC:$(q '[.permissions.allow,
  .permissions.deny[2], (.hooks.PreToolUse | length), .mine]'):$(p)" \
  '5:[["a1"],"d9",1,1]:{}'
# the first build, from the link
commit "$less"; fresh; cat "$R/memory" > "$R/settings.json"
ln -s "$R/settings.json" "$A"; run status
check O7-first-named "$RC:$(has "$OUT" 'removed from the base')" 3:yes
run build; check O8-first-removed "$(allowed):$(p)" '["a1"]:{}'
}
# ── the preview ──
tree() {   # every file but the preview's digest, with its content
  (cd "$C" && find . ! -name previewed | sort \
    && find . -type f ! -name previewed | sort \
    | while IFS= read -r f; do cksum "$f"; done)
}
says() {   # <text…>: how many of them the output holds
  local t n=0
  for t in "$@"; do [ "$(has "$OUT" "$t")" = no ] || n=$((n + 1)); done
  echo "$n"
}
told() { if [ -e "$S/previewed" ]; then echo kept; else echo gone; fi; }
rich() {   # a kept key, then the base moves and the file is changed by hand
  commit "$KB | .permissions.allow += [\"Bash(retired one)\"]"
  fresh link; run build
  edit '.myKey = "ZZ_kept"'; run build --keep myKey
  commit "$KB | .permissions.deny += [\"d9\"] | .cleanup = 31"
  edit '.permissions.deny -= ["d1"] | .model = "invented-model"
    | .hooks.PreToolUse = [{"hooks":[{"type":"command","command":"ZZ_hook"}]}]
    | .otherKey = "ZZ_other" | .permissions.allow += ["Bash(npm test)"]'
}
headings() {   # the section titles of the output, on one line
  grep -E '^[A-Z][A-Za-z ]*:$' <<<"$OUT" \
    | tr '\n' ' '
}
preview_checks() {
rich; local before commands after
before="$(tree)"; run preview
check V10-writes-its-digest-only "$RC:$(told):$([ "$(tree)" = "$before" ] \
  && echo same):$(find "$S/previewed" -perm 600 | grep -c .)" 5:kept:same:1
check V11-first-line "${OUT%%$'\n'*}" "settings: preview: a build would go \
through; still waiting for your decision: otherKey; 2 added permissions \
are left out unless you keep them"
check V12-sections "$(headings)" \
  'Protections: Preferences: Kept keys: Base update: To decide: '
check V13-protections "$(says \
  'will be refused again: d1 (removed by hand, the base puts it back)' \
  'will be refused: d9 (comes from the base)' \
  'will no longer run: 1 hook on PreToolUse (added by hand, lost' \
  'no longer allowed without a check: Bash(npm test): added without' \
  'no longer allowed without a check: Bash(retired one) (the base retired')" 5
check V14-values "$(says 'model: stays "invented-model"; your private file' \
  'myKey: kept by your decision' 'cleanup: takes the base' \
  'otherKey: not what the base gives'):$(has "$OUT" ZZ_)" 4:no
check V25-each-thing-said-once "$(says '1 missing' \
  'not from the base: left out')" 0
commands="$(grep '^    bash' <<<"$OUT")"
run status
check V15-same-commands "$commands" "$(grep '^    bash' <<<"$OUT")"
run build
after="$(q '[.permissions.deny, .permissions.allow, (.hooks | has(
  "PreToolUse")), .model, .cleanup, .myKey, .otherKey]')"
check V16-the-build-does-it "$RC:$(told):$after" '5:gone:[["d1","d2","d9"],'\
'["a1","a2"],false,"invented-model",31,"ZZ_kept","ZZ_other"]'
# what moved since the preview stops one build, and only one
run preview; edit '.theme = "light"'; cp "$A" "$H/a"; run build
check V17-active-changed "$RC:$(says 'changed since' 'preview: a build' \
  'theme: stays "light"'):$(cmp "$A" "$H/a" && echo same):$(told)" 1:3:same:kept
run build; check V18-then-goes-through "$RC:$(told)" 5:gone
run preview; echo '{"theme":"light","model":"by-hand","keep":{"myKey":1}}' \
  > "$P"; run build
check V19-private-changed "$RC:$(says 'changed since')" 1:1
run preview; commit "$KB | .cleanup = 32"; run build
check V20-base-moved "$RC:$(says 'changed since')" 1:1
# other flags do not count, an old preview neither, an undo clears it
run preview --keep otherKey
check V21-with-a-flag "$RC:$(says 'otherKey: kept by your decision, whatever' \
  'from this build on' 'nothing waits')" 0:3
run build; check V22-flags-alone-go-through "$RC:$(says 'changed since')" 5:0
run preview; touch -t 200001010000 "$S/previewed"; edit '.theme = "dark"'
run build; check V23-old-preview-ignored "$RC:$(says 'changed since')" 5:0
run preview; run undo; check V24-undo-clears-it "$RC:$(told)" 0:gone
}
preview_edges_checks() {
built; run preview
check V30-nothing "$RC:$OUT" "0:settings: preview: a build would go through \
and change nothing; nothing waits for a decision"
echo '{"theme":null}' > "$P"
edit '.disableAllHooks = true
  | .enabledPlugins = {"p@m":false,"o@m":false,"q@m":true}'
run preview
check V31-lost-and-plugins "$RC:$(says \
  'disableAllHooks: no hook runs now; after, they run again' \
  '(changed by hand, lost, the backup keeps it)' \
  'theme: "dark" now, not set after' 'enabledPlugins.p@m: off now, on after' \
  'enabledPlugins.q@m: on, added by you' 'Plugins and marketplaces:' \
  'base enables p@m, you turned it off')" 0:7
check V38-new-plugin-said-once "$(grep -c 'enabledPlugins\.q@m' <<<"$OUT"):$(
  says 'not read here; your private file records it from this build on')" 1:1
built; run build --keep 'Bash(mine)'
edit '.permissions.allow -= ["Bash(mine)"]'
run preview --keep 'Bash(more)'
check V32-permissions "$RC:$(says 'Your permissions:' \
  'Bash(more): will be allowed without a check, kept from this build on' \
  'Bash(mine): removed in the interface: no longer kept')" 0:3
fresh; run preview
check V33-new-machine "$RC:$(says 'will be refused: 2 rules of the base' \
  'will be asked first: 1 rule of'):$(has "$OUT" 'refused: d1')" 0:2:no
check V40-new-machine-reasons "$(says \
  'will run: 1 hook of the base on Stop (comes from the base)' \
  'permissions.defaultMode: now you are asked'):$(has "$OUT" 'by hand')" 2:no
echo '{"hooks":{}}' > "$P"; run preview
check V34-would-be-refused "$RC:$(says 'a build would be refused:' hooks)" 1:2
echo '{}' > "$P"; run preview --keep nothing
check V35-bad-flag "$RC:$(says 'a build would be refused: unknown name')" 1:1
# a line that names a loss: the first one does not say that nothing waits
local first='settings: preview: a build would go through'
local loses="$first; something there now would be lost, see below"
built; edit '.permissions.deny += ["dz"]'; run preview
check V39-lost-by-hand "${OUT%%$'\n'*}" "$loses"
built; edit '.permissions.allow += ["Bash(*)"]'; run preview
check V39-left-out-for-good "${OUT%%$'\n'*}" "$loses"
built; edit '.mine = 1'; run preview --drop mine
check V39-dropped "${OUT%%$'\n'*}" "$loses"
}

# A backups folder that is a link: nothing is written through it. The real one
# is moved aside, only to a name that does not exist, in this throwaway HOME.
preview_link_checks() {
built
if [ ! -e "$H/aside" ] && [ ! -L "$H/aside" ]; then
  mv "$S" "$H/aside"; mkdir "$H/other-place"; ln -s "$H/other-place" "$S"
fi
run preview
check V36-linked-folder "$([ -L "$S" ] && echo link):$RC:$(says \
  'a build would be refused:' 'is a link'):$(has "$OUT" \
  'would go through'):$(ls -A "$H/other-place")" link:1:2:no:
echo there > "$H/other-place/said"; run start
check V37-nor-removed-through-it "$(cat "$H/other-place/said")" there
}
preview_reason_checks() {
built
commit "$KB | .permissions.defaultMode = \"plan\" | del(.hooks.SubagentStart)
  | .permissions.deny = [\"d1\"]"
run preview
check V41-mode-and-retired "$(says \
  'will no longer run: 1 hook on SubagentStart (the base retired it)' \
  'permissions.defaultMode: now the auto mode check judges what no rule' \
  'after, sessions start in plan mode and write nothing (the base changed' \
  'will no longer be refused: d2 (the base retired it)'):$(has "$OUT" \
  'by hand')" 4:no
run status; check V48-status-names-the-retired "$(says \
  'permissions.deny: 1 the base retired' \
  'hooks.SubagentStart: 1 the base retired'):$(has "$OUT" \
  'not from the base')" 2:no
built; run build --keep 'Bash(it)'
commit "$KB | .permissions.deny += [\"Bash(it*)\"]"; run preview
check V42-private-one-not-applied "$(says \
  'no longer allowed without a check: Bash(it): not applied')" 1
built; edit '.permissions.allow += ["Bash(one)"]'; run preview
check V43-one-left-out "${OUT%%$'\n'*}" "settings: preview: a build would go \
through; no key waits; 1 added permission is left out unless you keep it"
commit "$KB"; fresh; jq . "$R/settings.json" > "$H/other"
ln -s "$H/other" "$A"; run preview
check V44-another-link "$(says 'a link to another file'):$(has "$OUT" \
  'shared file')" 1:no
built; edit '.theme = "a\u200bb\u202ec"'; run preview
check V45-invisible-value "$(says 'a\u200bb\u202ec'):$(has "$OUT" \
  $'a\xe2\x80\x8b')" 1:no
built; run preview; edit '.permissions.deny |= reverse'; run build
check V46-a-reorder-is-no-change "$RC:$(says 'changed since')" 0:0
built; edit '.mine = 1'; run build --keep mine
edit 'del(.mine) | .theme = 3'; run build
check V47-backup-keeps-the-wrong-type "$(jq -c '[.theme, .mine]' \
  "$(numbered | tail -n 1)")" '[3,1]'
}
# ── what the preview's digest and the two state files guard ──
guard_checks() {
built; run preview; jq '.mine = 1' "$C/settings.built.json" > "$H/t"
cp "$H/t" "$C/settings.built.json"; run build
check G50-last-result-in-the-digest "$RC:$(says 'changed since')" 1:1
built; run preview; ln -sf "$R/settings.json" "$A"; run build
check G51-link-state-in-the-digest "$RC:$(says 'changed since')" 1:1
built; run preview; a="$(told)"; run undo --first
check G52-undo-first-clears-it "$a:$RC:$(told)" kept:0:gone
built; run preview; edit '.mine = 1'; run start
chmod 644 "$S/previewed" "$S/said"; run preview; edit '.other = 1'; run start
check G53-state-rights "$(find "$S/previewed" "$S/said" -perm 600 \
  | grep -c .)" 2
check G54-digests-only "$(cat "$S/previewed" "$S/said" \
  | grep -c -v '^[0-9]* [0-9]*$')" 0
}
# ── the preview against the build, case by case ──
# What a build changed, place by place, against what the preview named.
cat > "$WORK/truth.jq" <<'TRUTH'
def atoms: . as $f | [keys_unsorted[] as $n
  | if ($n | IN("permissions", "hooks", "env", "enabledPlugins",
        "extraKnownMarketplaces")) and ($f[$n] | type) == "object"
    then $f[$n] | keys_unsorted[] | [$n, .] else [$n] end];
def at($k): if ($k | length) == 1 then
    (if has($k[0]) then [.[$k[0]]] else [] end)
  else (.[$k[0]] | if type == "object" and has($k[1]) then [.[$k[1]]]
    else [] end) end;
def norm: walk(if type == "array" then sort else . end);
def moved($x; $y): [([$x, $y | atoms] | add | unique)[] as $k
  | select(($x | at($k) | norm) != ($y | at($k) | norm)) | $k | join(".")];
def entries: . as $p
  | [(del(.keep) | atoms[]) as $k | [($k | join(".")), ($p | at($k) | norm)]]
  + [.keep // {} | to_entries[]
    | if .key == "env" then .value | to_entries[] | ["env.\(.key)", .value]
      else [.key, .value] end];
def private_moved($x; $y): ($x | entries) as $a | ($y | entries) as $b
  | [(($a - $b) + ($b - $a))[] | .[0]] | unique;
def places($l): $l[2:] as $t
  | if $t | startswith("rewritten: ")
    then $t[11:] | split(" (")[0] | split(", ")
    elif $t | test("^(will|no longer) ")
    then if $t | contains("be refused") then ["permissions.deny"]
      elif $t | contains("asked first") then ["permissions.ask"]
      elif $t | contains("allowed without") then ["permissions.allow"]
      else [$t | capture(" on (?<e>[^ ]+) \\(") | "hooks.\(.e)"] end
    else [$t | split(": ")[0] | split(", entry ")[0]] end;
def named: reduce (split("\n")[]) as $l ({s: "", any: [], act: [], priv: []};
  if $l | test("^[A-Z][A-Za-z ]*:$") then .s = $l
  elif .s == "" or .s == "To decide:" or ($l | startswith("  ") | not)
    or ($l | startswith("  settings.json: ")) then .
  else (if .s == "Your permissions:" then ["permissions.allow"]
      else places($l) end) as $p
    | .any += $p
    | if $l | test("will |after|takes the base|you drop it|comes back|"
        + "puts it back|no longer allowed|rewritten|left out")
      then .act += $p else . end
    | if $l | test("your private file records|leaves your private file|"
        + "from this build on|no longer kept|records the new value")
      then .priv += $p else . end end);
($said | named) as $n | moved($a[0]; $z[0]) as $act
| private_moved($p[0]; $q[0]) as $priv
| {unsaid: ($act - $n.any), untrue: (($n.act | unique) - $act),
   private_unsaid: ($priv - $n.any),
   private_untrue: (($n.priv | unique) - $priv)}
| with_entries(select(.value != [])) | if . == {} then empty else . end
TRUTH
held() {   # <file> <copy>: a missing one reads as {}
  if [ -e "$1" ]; then cp -L "$1" "$2"; else echo '{}' > "$2"; fi
}
truth() {   # <case> <flag…>: preview, build, then compare
  local n="$1" got; shift
  held "$A" "$H/t-a"; held "$P" "$H/t-p"
  run preview "$@"; printf '%s\n' "$OUT" > "$H/t-said"
  run build "$@"
  held "$A" "$H/t-z"; held "$P" "$H/t-q"
  got="$(jq -nc --rawfile said "$H/t-said" --slurpfile a "$H/t-a" \
    --slurpfile z "$H/t-z" --slurpfile p "$H/t-p" --slurpfile q "$H/t-q" \
    -f "$WORK/truth.jq" 2>&1)"
  [ "$(has "$OUT" 'a build ')" = no ] || got="${got}future tense after build"
  check "T-$n" "$got" ""
  cases=$((cases + 1))
}
TB="$KB | $WITH"
on() {   # [jq program]: a built HOME on the table's base, edited by hand
  commit "$TB"; snapshot table first_built
  [ -z "${1:-}" ] || edit "$1"
}
moved_on() { on; commit "$TB | $1"; }   # <jq program>: the base moves
hand='{"hooks":[{"type":"command","command":"mine.sh"}]}'
mk='.extraKnownMarketplaces.mk = {"source":{"source":"git","url":"u"}}'
truth_base() {
  commit "$TB"; fresh; truth new-machine
  fresh link; truth still-a-link
  fresh link; edit '.model = "z" | .permissions.deny = ["d1"] | .mine = 1'
  truth link-changed-by-hand
  on; truth nothing-to-do
  moved_on '.permissions.deny += ["d9"]'; truth base-adds-a-refusal
  moved_on 'del(.hooks.SubagentStart)'; truth base-retires-a-hook
  moved_on '.permissions.defaultMode = "plan"'; truth base-changes-the-mode
  moved_on '.permissions.allow = ["a1"]'; truth base-retires-a-permission
  moved_on '.permissions.deny = ["d1"] | .theme = "light" | .cleanup = 31
    | .env.E = "2" | .autoMode = {"hard_deny":["h2"]}'
  truth base-changes-values
  moved_on '.enabledPlugins["n@m"] = true | del(.enabledPlugins["o@m"])
    | .extraKnownMarketplaces.bn = {"source":{}} | .newKey = 1'
  truth base-adds-a-plugin-and-a-marketplace
}
truth_ground() {
  on 'del(.hooks.Stop, .env.E, .statusLine, .cleanup, .autoMode,
    .permissions.defaultMode) | .permissions.deny = ["d2"]
    | .permissions.ask = []'
  truth ground-removed-by-hand
  on ".disableAllHooks = true | .permissions.deny += [\"dz\"]
    | .permissions.ask += [\"kz\"] | .hooks.PreToolUse = [$hand]
    | .permissions.additionalDirectories = [\"/z\"]
    | .permissions.defaultMode = \"bypassPermissions\"
    | .autoMode.allow = [\"z\"]"
  truth ground-added-by-hand
  on '.permissions.deny += ["d1"] | .permissions.ask += ["k1"]
    | .hooks.Stop += .hooks.Stop | .permissions.allow += ["a1"]'
  truth duplicated-rules
  check T-duplicate-lines "$(grep -c -e 'a rule written more than once' \
    -e 'a hook written more than once' "$H/t-said")" 4
  on '.permissions.deny += [5] | .permissions.allow += [7]
    | .hooks.Stop = "x"'
  truth malformed-rules
  check T-not-a-rule-lines \
    "$(grep -c 'cannot be a rule will be left out' "$H/t-said")" 2
  on '.hooks.PreToolUse = []'; truth an-empty-event
  check T-fallback-line \
    "$(grep -c 'rewritten: hooks.PreToolUse' "$H/t-said")" 1
}
truth_keys() {
  on '.mine = "v"'; run build --keep mine; commit "$TB | .mine = \"b\""
  truth kept-and-the-base-moves
  on '.mine = "v"'; run build --keep mine; edit '.mine = "w"'
  truth kept-changed-in-the-interface
  on '.mine = "v"'; run build --keep mine; edit 'del(.mine)'
  truth kept-removed-in-the-interface
  on '.mine = 1 | .sandbox = 1 | .env.MINE = "x" | .cleanup = 7'
  commit "$TB | .env.E = \"2\""; truth carried-keys
  on '.mine = 1 | .cleanup = 7'; truth dropped --drop mine --drop cleanup
  on '.theme = "password=ZZSECRETt" | .mine = "token=ZZSECRETu"
    | .permissions.allow += ["Bash(x --token=ZZSECRETv)"]'
  truth secret-looking
  check T-secret-not-printed "$(has "$OUT" ZZSECRET):$(has "$(cat \
    "$H/t-said")" ZZSECRET)" no:no
}
truth_permissions() {
  on '.permissions.allow += ["Bash(npm test)","Bash(*)"]'; truth left-out
  on '.permissions.allow += ["Bash(npm test)"]'
  truth kept-by-flag --keep 'Bash(npm test)' --keep 'Bash(new one)'
  on; run build --keep 'Bash(mine)'
  edit '.permissions.allow -= ["Bash(mine)"]'; truth removed-in-the-interface
  on; run build --keep 'Bash(mine)'; echo '{}' > "$P"
  truth removed-from-the-private-file
  on; run build --keep 'Bash(it)'
  commit "$TB | .permissions.deny += [\"Bash(it*)\"]"; truth refused-since
}
truth_personal() {
  on "$mk"; truth marketplace-added
  on '.enabledPlugins["q@m"] = true'; truth plugin-added
  on "$mk | .enabledPlugins[\"q@m\"] = true"; run build
  edit 'del(.extraKnownMarketplaces.mk, .enabledPlugins["q@m"])'
  truth marketplace-and-plugin-removed
  on '.model = "z" | del(.theme) | .modelSettings.m1.autoCompactWindow = 3'
  truth choices-of-the-interface
  on; echo '{"model":"hand","theme":null,"enabledPlugins":{"r@m":true}}' > "$P"
  truth private-file-edited
  on '.enabledPlugins["p@m"] = false | del(.enabledPlugins["o@m"])'
  truth base-plugin-turned-off
  on '.extraKnownMarketplaces.bm.source.path = "/elsewhere"'
  truth base-marketplace-changed
}
truth_odd() {
  on '.theme = 3 | .enabledPlugins = "x" | .permissions.ask = "x"'
  truth wrong-types
  on '.env = "flat"'; truth env-wrong-type
  on '.permissions = "x"'; truth permissions-wrong-type
  on; rm "$C/settings.built.json"
  edit '.model = "z" | del(.permissions.deny[0])'; truth no-last-result
}
truth_versions() {   # a list of versions as a plugin's value
  on '.enabledPlugins["p@m"] = []'; truth base-plugin-emptied
  on '.enabledPlugins["p@m"] = ["9.9.9"]'; truth base-plugin-versions
  on '.enabledPlugins["o@m"] = ["1"] | .enabledPlugins["q@m"] = ["2"]'
  truth plugins-added-with-versions
  on; echo '{"enabledPlugins":{"p@m":["9"],"q@m":["1"]}}' > "$P"
  truth versions-in-the-private-file
}
truth_meets() {   # where the base, the file and the private file meet
  commit "$TB"; fresh
  jq '.model = "theirs" | .theme = "light"' "$R/settings.json" > "$A"
  echo '{"model":"mine","theme":null,"enabledPlugins":{"r@m":true}}' > "$P"
  truth real-file-private-conflict-no-last-result
  on '.env.E = "mine" | .env.MINE = "x" | .statusLine.command = "mine.sh"'
  run build --keep env.E --keep env.MINE --keep statusLine
  commit "$TB | .env.E = \"3\" | .env.MINE = \"b\"
    | .statusLine.command = \"b.sh\""
  truth kept-env-and-status-line-base-moves
  commit "$TB | .gone = \"old\" | .env.GONE = \"old\""; fresh link; run build
  commit "$TB"; truth base-key-retired-through-history
  on '.autoCompactWindow = 5 | .theme = "light"
    | .enabledPlugins["q@m"] = true'
  run build
  commit "$TB | .autoCompactWindow = 9 | .theme = \"blue\"
    | .enabledPlugins[\"q@m\"] = false"
  truth base-starts-setting-a-private-place
  on; echo '{"model":"base","theme":"dark","enabledPlugins":{"p@m":true},
    "permissions":{"allow":["a1"]}}' > "$P"
  truth private-entry-equal-to-the-base
}
# What a base gave once: two plugins and a marketplace.
ONCE='.enabledPlugins["old@m"] = true | .enabledPlugins["was@m"] = false
  | .extraKnownMarketplaces.gone = {"source":{"source":"git","url":"u"}}'
written_back() {   # <base>: built with what it gave, retired, then written back
  commit "$1 | $ONCE"; fresh link; run build; cp "$A" "$H/memory"
  commit "$1"; run build; cat "$H/memory" > "$A"
}
guarded_kept() {   # <jq program>: kept env and statusLine, then that edit
  on '.env.MINE = "v" | .statusLine.command = "v.sh"'
  run build --keep env.MINE --keep statusLine; edit "$1"
}
truth_decide() {
  written_back "$TB"; truth retired-written-back
  written_back "$TB"
  truth retired-written-back-decided --keep 'enabledPlugins.old@m' \
    --drop 'enabledPlugins.was@m'
  commit "$TB | $ONCE"; commit "$TB"; fresh
  jq "$TB | $ONCE" <<<"$BASE" > "$A"; truth retired-at-the-first-build
  fresh; jq "$TB | $ONCE" <<<"$BASE" > "$A"
  truth retired-at-the-first-build-decided --keep 'enabledPlugins.old@m' \
    --drop 'enabledPlugins.was@m' --drop extraKnownMarketplaces.gone
  on '.enabledPlugins["z@m"] = false'; truth plugin-switched-off
  on '.enabledPlugins["z@m"] = false'
  truth plugin-switched-off-kept --keep 'enabledPlugins.z@m'
  on; echo '{"enabledPlugins":{"z@m":true}}' > "$P"; run build
  edit '.enabledPlugins["z@m"] = false'; truth own-plugin-switched-off
  guarded_kept '.env.MINE = "w" | .statusLine.command = "w.sh"'
  truth kept-guarded-changed
  guarded_kept '.env.MINE = "w"'
  truth kept-guarded-taken --keep env.MINE
  guarded_kept 'del(.env.MINE, .statusLine)'; truth kept-guarded-removed
  on '.hooks.New = 0 | .hooks.Stop += [0]'; truth malformed-hooks-added
}
truth_history() {
  written_back "$TB"; edit '.enabledPlugins["q@m"] = true'
  PATH="$WORK/nolog:$PATH" truth history-not-read
  check T-history-line "$(grep -c "$UNREAD" "$H/t-said")" 1
  written_back "$TB"
  PATH="$WORK/nocat:$PATH" truth history-not-read-decided \
    --keep 'enabledPlugins.old@m' --drop 'enabledPlugins.was@m'
  written_back "$TB"; printf '{"cut' > "$R/settings.json"
  git -C "$R" -c user.name=t -c user.email=t@t.invalid commit -qam bad
  commit "$TB"; truth one-bad-past-version
}
truth_lost() {   # a loss with no key to decide: the first line does not deny it
  local n said=""
  on '.permissions.deny += ["dz"]'; truth lost-nothing-waits
  said="$said$(head -n 1 "$H/t-said" | grep -c 'nothing')"
  on '.permissions.allow += ["Bash(*)"]'; truth left-out-nothing-waits
  said="$said$(head -n 1 "$H/t-said" | grep -c 'nothing')"
  on '.mine = 1'; truth dropped-nothing-waits --drop mine
  said="$said$(head -n 1 "$H/t-said" | grep -c 'nothing')"
  check T-first-line-after-a-loss "$said" 000
}
truth_checks() {
  local cases=0
  truth_base; truth_ground
  echo "$cases" > "$WORK/cases-truth"
}
truth_more_checks() {
  local cases=0
  truth_keys; truth_permissions; truth_personal; truth_odd
  truth_versions; truth_meets; truth_decide; truth_history; truth_lost
  echo "$cases" > "$WORK/cases-truth_more"
}
# ── the session start says an ordinary thing once ──
words() {   # <kind>: the plain words of make doctor
  bash -c "$(sed -n '/^settings_label() {/,/^}$/p' "$ROOT/doctor.sh")
    settings_label $1"
}
start_said_checks() {
local a b
built; commit "$KB | .theme = \"one\""; run start; a="$(has "$OUT" theme)"
run start; a="$a:$OUT"; commit "$KB | .theme = \"two\""; run start
check N46-a-second-value-is-said "$a:$(has "$OUT" theme)" yes::yes
run build; b="$([ -e "$S/said" ] || echo gone)"
commit "$KB | .theme = \"one\""; run start
check N47-again-after-a-build "$b:$(has "$OUT" theme)" gone:yes
run undo; check N51-undo-forgets "$([ -e "$S/said" ] || echo gone)" gone
commit "$KB"; fresh link; run start; a="$OUT"; run start
check N48-link-before-any-build "$a|$OUT" \
  "⚠️  settings: $(words update): still a link; make link|"
built; commit "$KB | .theme = \"one\""; run start
check N49-words-update "$OUT" \
  "⚠️  settings: $(words update): settings.json, theme; make link"
built; edit '.mine = 1'; run start
check N49-words-outside "$(has "$OUT" "settings: $(words outside): mine")" yes
echo '{"model":5}' > "$P"; edit 'del(.mine)'; run start
check N49-words-preference "$(has "$OUT" "settings: $(words preference):")" yes
edit '.permissions.deny = []'; run start
check N49-words-protection "$(has "$OUT" "settings: $(words protection):")" yes
echo '{"hooks":{}}' > "$P"; run start
check N49-words-invalid "$(has "$OUT" 'settings: invalid configuration:')" yes
}
start_checks() {
built; edit '.mine = 1'; local a
run start; a="$(has "$OUT" mine)"; run start
check N40-once "$a:$RC:$OUT:$(find "$S/said" -perm 600 | grep -c .)" yes:0::1
run build --drop mine; run start; edit '.mine = 1'; run start
check N42-again-after-up-to-date "$(has "$OUT" mine)" yes
edit '.other = 1'; run start; a="$(has "$OUT" other)"; run start
check N41-again-on-new-content "$a:$OUT" yes:
if [ "$(id -u)" -ne 0 ]; then
  rm -f "$S/said"; chmod 500 "$S"; run start; a="$(has "$OUT" mine)"; run start
  chmod 700 "$S"
  check N43-speaks-when-it-cannot-keep "$a:$(has "$OUT" mine):$RC" yes:yes:0
fi
edit '.permissions.deny = []'; run start; a="$(has "$OUT" protection)"
run start; check N44-protection-every-time "$a:$(has "$OUT" protection)" yes:yes
echo '{"hooks":{}}' > "$P"; run start; a="$(has "$OUT" 'may not')"; run start
check N45-invalid-every-time "$a:$(has "$OUT" 'may not')" yes:yes
}

# ── a jq that exits 0 and says nothing, or not the result ──
mute() {   # <name> <argument it answers itself> <what it then does>
  mkdir -p "$WORK/$1"
  cat > "$WORK/$1/jq" <<'HEAD'
#!/bin/sh
for a; do case "$a" in
HEAD
  { printf '%s) %s; exit 0 ;; esac; done\n' "$2" "$3"
    printf 'exec %q "$@"\n' "$(command -v jq)"; } >> "$WORK/$1/jq"
  chmod +x "$WORK/$1/jq"
}
muted() {   # <fake> <verb>: a built HOME with a choice and a base that moved
  built; echo '{"model":"mine"}' > "$P"; run build
  commit "$KB | .permissions.deny += [\"d9\"]"
  cp "$A" "$H/a"; cp "$P" "$H/p"
  OUT="$(HOME="$H" PATH="$WORK/$1:$PATH" bash \
    "$R/lib/settings-build.sh" "$2" 2>&1)"; RC=$?
  got="$RC:$(cmp "$A" "$H/a" && echo same):$(cmp "$P" "$H/p" && echo same)"
}
silent_checks() {
local got
mute all-mute '*' ':'; mute no-result .target ':'
mute hollow .target 'echo "{}"'
muted all-mute build
check G60-jq-says-nothing "$got:$(has "$OUT" 'jq is required')" 1:same:same:yes
muted no-result build
check G61-no-result "$got:$(has "$OUT" 'nothing written')" 1:same:same:yes
muted hollow build
check G62-result-without-refusals "$got:$(has "$OUT" \
  'refusals of the base')" 1:same:same:yes
built; echo '{"model":"mine"}' > "$P"; run build; cp "$P" "$H/p"
OUT="$(HOME="$H" PATH="$WORK/all-mute:$PATH" bash \
  "$R/lib/settings-build.sh" undo 2>&1)"; RC=$?
check G63-undo-with-a-mute-jq "$RC:$(cmp "$P" "$H/p" && echo same):$(has \
  "$OUT" 'not taken in')" 0:same:yes
}
# ── an entry of the private file deleted by hand, or the base ──
either_checks() {
local why='changed since the last build, in the base or in your private file'
built; echo '{"theme":"mine","enabledPlugins":{"q@m":true}}' > "$P"
run build; echo '{}' > "$P"; run preview
check V60-private-entry-deleted "$(says \
  "theme: \"mine\" now, \"dark\" after ($why)" \
  "enabledPlugins.q@m: on now, not set after ($why: lost"):$(has "$OUT" \
  'the base changed it'):$(has "$OUT" 'the base retired it')" 2:no:no
built; edit '.cleanup = 7'; run build --keep cleanup; echo '{}' > "$P"
run preview
check V61-kept-entry-deleted "$(says \
  "cleanup: takes the base's new value ($why)")" 1
commit "$KB | $WITH"; fresh link; run build
commit "$KB | $WITH | .extraKnownMarketplaces.bm.source.path = \"/moved\""
run preview
check V62-only-the-base-could "$(says \
  'extraKnownMarketplaces.bm: its address will change (the base changed it)')" 1
}

# ── what an old session writes back, a plugin switched off ──
gone() { q '[.enabledPlugins["old@m"], .enabledPlugins["was@m"],
  .extraKnownMarketplaces.gone.source.url]'; }
NAMES='enabledPlugins.old@m enabledPlugins.was@m extraKnownMarketplaces.gone '
retired_checks() {
written_back "$KB"; run status
check R20-written-back-named "$RC:$(waits outside)" "5:$NAMES"
run preview
check R21-preview "$(says "--keep 'enabledPlugins.old@m'" \
  "--drop 'extraKnownMarketplaces.gone'"):$(has "$OUT" 'added by you')" 2:no
run start; check R22-start "$(has "$OUT" enabledPlugins.old@m)" yes
run build; check R23-carried-not-stored "$RC:$(p):$(gone)" \
  '5:{}:[true,false,"u"]'
run build; check R24-asked-again "$RC:$(waits outside)" "5:$NAMES"
run build --keep 'enabledPlugins.old@m' --drop 'enabledPlugins.was@m' \
  --keep extraKnownMarketplaces.gone
check R25-decided "$RC:$(gone):$(p '[.enabledPlugins,
  .extraKnownMarketplaces.gone.source.url, .keep]')" \
  '0:[true,null,"u"]:[{"old@m":true},"u",null]'
run status; check R26-then-silent "$RC" 0
# chosen by the person, in the private file: not concerned
commit "$KB | $ONCE"; fresh link
echo '{"enabledPlugins":{"old@m":true}}' > "$P"; run build; commit "$KB"
run build; check R27-the-persons-own-stays "$RC:$(q \
  '.enabledPlugins["old@m"]')" 0:true
# the first build: asked too, whatever value the base held
fresh; jq "$KB | $ONCE" <<<"$BASE" > "$A"; run preview
check R28-first-build-preview "$RC:$(says "--keep 'enabledPlugins.old@m'" \
  "--drop 'extraKnownMarketplaces.gone'"):$(has "$OUT" 'lost')" 5:2:no
run build; check R29-first-build "$RC:$(waits outside):$(gone):$(p)" \
  "5:$NAMES:[true,false,\"u\"]:{}"
run build --keep 'enabledPlugins.old@m' --drop 'enabledPlugins.was@m' \
  --drop extraKnownMarketplaces.gone
check R31-first-build-decided "$RC:$(gone):$(p .enabledPlugins)" \
  '0:[true,null,null]:{"old@m":true}'
fresh; jq "$KB | .enabledPlugins[\"old@m\"] = [\"2\"]" <<<"$BASE" > "$A"
run build; check R30-first-build-other-value "$RC:$(waits outside):$(p)" \
  '5:enabledPlugins.old@m :{}'
}
# ── a history of the base that cannot be read ──
failing() {   # <name> <tool> <argument it fails on>
  mkdir -p "$WORK/$1"
  cat > "$WORK/$1/$2" <<'HEAD'
#!/bin/sh
for a; do case "$a" in
HEAD
  { printf '%s) exit 1 ;; esac; done\n' "$3"
    printf 'exec %q "$@"\n' "$(command -v "$2")"; } >> "$WORK/$1/$2"
  chmod +x "$WORK/$1/$2"
}
cut_history() {   # the fakes: git log, git cat-file, the reading of the versions
  failing nolog git log; failing nocat git cat-file; failing noread jq -Rs
}
with() {   # <fake> <verb…>
  local front="$WORK/$1"; shift
  OUT="$(HOME="$H" PATH="$front:$PATH" bash "$R/lib/settings-build.sh" \
    "$@" 2>&1)"; RC=$?
}
UNREAD='the history of the base was not read'
lines() { grep -c "$UNREAD" <<<"$OUT"; }
ALL='enabledPlugins.old@m enabledPlugins.q@m enabledPlugins.was@m '
ALL="${ALL}extraKnownMarketplaces.gone "
unread_checks() {
local how
written_back "$KB"; edit '.enabledPlugins["q@m"] = true'; cp "$A" "$H/a"
for how in nolog nocat noread; do
  with "$how" status
  check "U20-$how-all-wait" "$RC:$(waits outside):$(lines):$(has "$OUT" \
    'retired since')" "5:$ALL:1:no"
done
with nolog preview; check U21-preview "$RC:$(lines):${OUT%%:*}" 5:1:settings
with nolog build; check U22-build "$RC:$(lines):$(p):$(same "$A" "$H/a")" \
  '5:1:{}:true'
git clone -q --depth 1 "file://$R" "$R.shallow"; mkdir -p "$R.shallow/lib"
cp "$R"/lib/settings-* "$R.shallow/lib/"
OUT="$(HOME="$H" bash "$R.shallow/lib/settings-build.sh" status 2>&1)"
check U23-shallow "$?:$(waits outside):$(lines)" "5:$ALL:1"
run status; check U24-read-says-nothing "$RC:$(waits outside):$(lines)" \
  "5:$NAMES:0"
with nolog build --keep 'enabledPlugins.q@m' --keep 'enabledPlugins.old@m' \
  --drop 'enabledPlugins.was@m' --drop extraKnownMarketplaces.gone
check U25-decided "$RC:$(p .enabledPlugins):$(q '.enabledPlugins["was@m"]')" \
  '0:{"old@m":true,"q@m":true}:null'
with nolog status; check U26-the-persons-own-never-waits "$RC:$(lines)" 0:0
# retired since the last build, the file not touched: it cannot be seen
commit "$KB | $ONCE"; fresh link; run build; commit "$KB"; with nolog build
check U27-not-dropped "$RC:$(waits outside):$(gone)" \
  "5:$NAMES:[true,false,\"u\"]"
# one version that is no JSON does not hide the others
written_back "$KB"; printf '{"cut' > "$R/settings.json"
git -C "$R" -c user.name=t -c user.email=t@t.invalid commit -qam bad
commit "$KB"; run status
check U28-one-bad-version "$RC:$(waits outside):$(lines)" "5:$NAMES:0"
}
off_checks() {
local mod='enabledPlugins.model-router@skills-dir' set
set='.enabledPlugins["model-router@skills-dir"]'
built; edit "$set = false"; run status
check F20-switched-off-waits "$RC:$(waits outside)" "5:$mod "
run build; check F21-carried "$RC:$(q "$set"):$(p)" 5:false:{}
run build --keep "$mod"
check F22-kept "$RC:$(q "$set"):$(p .enabledPlugins)" \
  '0:false:{"model-router@skills-dir":false}'
# one of the person's own, switched off in the interface
built; echo '{"enabledPlugins":{"z@m":true}}' > "$P"; run build
edit '.enabledPlugins["z@m"] = false'; run status
check F23-own-one-waits "$RC:$(waits outside)" '5:enabledPlugins.z@m '
run build; check F24-private-keeps-true "$RC:$(q '.enabledPlugins["z@m"]'):$(p \
  '.enabledPlugins["z@m"]')" 5:false:true
run build --drop 'enabledPlugins.z@m'
check F25-dropped "$RC:$(q '.enabledPlugins["z@m"]')" 0:true
# a real file at the first build, and a private file that says so itself
fresh; jq "$KB | $set = false" <<<"$BASE" > "$A"; run build
check F26-first-build "$RC:$(q "$set"):$(p)" 5:false:{}
built; echo '{"enabledPlugins":{"z@m":false}}' > "$P"; run build
check F27-written-by-hand "$RC:$(q '.enabledPlugins["z@m"]')" 0:false
}
# ── a kept key that may touch a protection asks again ──
held_now() { q '[.env.MINE, .statusLine.command, .mine]'; }
again_checks() {
built; edit '.env.MINE = "one" | .statusLine.command = "one.sh" | .mine = "one"'
run build --keep env.MINE --keep statusLine --keep mine
edit '.env.MINE = "two" | .statusLine.command = "two.sh" | .mine = "two"'
cp "$A" "$H/memory"; run status
check K30-named "$RC:$(waits protection):$(has "$OUT" \
  'mine: kept value changed'):$(has "$OUT" two)" \
  '3:env.MINE statusLine :yes:no'
run preview; check K31-preview "$(says "--keep 'env.MINE'" \
  'your kept value comes back')" 2
run start; check K32-start "$(has "$OUT" env.MINE)" yes
run build; check K33-kept-value-stays "$RC:$(held_now)" \
  '0:["one","one.sh","two"]'
check K34-private "$(p '[.keep.env.MINE, .keep.statusLine.command,
  .keep.mine]')" '["one","one.sh","two"]'
check K35-new-one-backed-up-and-said "$(jq -r .env.MINE \
  "$(numbered | tail -n 1)"):$(has "$OUT" 'the new one is in the backup')" \
  two:yes
cat "$H/memory" > "$A"; run build --keep env.MINE --keep statusLine
check K36-taken-by-keep "$RC:$(held_now):$(p .keep.env.MINE)" \
  '0:["two","two.sh","two"]:"two"'
edit 'del(.env.MINE)'; run status
check K37-removal-named "$RC:$(waits protection)" '3:env.MINE '
run build; check K38-removal-does-not-follow "$RC:$(q .env.MINE):$(p \
  .keep.env.MINE)" '0:"two":"two"'
}
# ── a malformed hook, a name no command can carry, marks nobody sees ──
odd_checks() {
built; edit '.hooks.New = 0'; run status
check H20-malformed-hook "$RC:$(waits protection)" '3:hooks.New '
run build; check H21-left-out "$RC:$(q '.hooks | has("New")')" 0:false
built; edit '.hooks.Stop += [0]'; run status
check H22-beside-the-base-one "$RC:$(waits protection)" '3:hooks.Stop '
built; edit '.["a\u0000b"] = 1 | .env["c\u0000d"] = "x"'; run status
check N60-no-command-for-a-nul "$RC:$(grep -c -e '--keep' -e '--drop' \
  <<<"$OUT"):$(has "$OUT" 'a\u0000b'):$(has "$OUT" 'c\u0000d')" 3:0:yes:yes
run preview; check N61-nor-in-the-preview "$(grep -c -e '--keep' <<<"$OUT")" 0
check N62-marks-nobody-sees "$(jq -rn -L "$ROOT/lib" 'include "settings-report";
  [4447,4448,6155,12644,65024,65039,65440,917505,917631,917760,917999]
  | map(select(unseen | not)) | tojson')" '[]'
built; edit '.theme = "a\udb40\udc41b\u3164c\ufe0f"'; run preview
check N63-escaped "$(says 'a\udb40\udc41b\u3164c\ufe0f')" 1
check N64-shell-word "$(eval "printf %s $(jq -rn -L "$ROOT/lib" \
  'include "settings-report"; "x\udb40\udc41y" | quoted')")" \
  $'x\xf3\xa0\x81\x81y'
}
# ── secret shapes, the list of lib/provider/questions.py ──
shape_checks() {
local yes no long=abcdefghij0123456789ABCD
yes=("Authorization: Basic dXNlcjppbnZlbnRlZHBhc3M="
  "Authorization: token $long" "\"Authorization\": \"Basic $long\""
  "authorization=token $long" "Authorization: Bearer abcd1234"
  "password=\"abc'defgh1\"" "secret: 'abc\"defgh1'")
no=("Authorization: Basic short" "Authorization: token \$TOKEN"
  "gh auth token refresh" "the authorization of a basic request")
check S20-shapes-seen "$(jq -rn -L "$ROOT/lib" 'include "settings-report";
  [$ARGS.positional[] | select(secret_text | not)] | tojson' \
  --args "${yes[@]}")" '[]'
check S21-shapes-left "$(jq -rn -L "$ROOT/lib" 'include "settings-report";
  [$ARGS.positional[] | select(secret_text)] | tojson' --args "${no[@]}")" '[]'
}
# ── what strict JSON refuses ──
strict() {   # <text>: what the check of lib/settings-files.sh says of it
  printf '%s' "$1" > "$H/s"
  if bash -c '. "$0"; strict_json "$1"' "$ROOT/lib/settings-files.sh" "$H/s"
  then echo yes; else echo no; fi
}
strict_checks() {
local t said=""
built
for t in 030 .5 5. +1 nan NaN Infinity -Infinity -nan 01.5 1.e3 '[1,01]'; do
  said="$said$(strict "{\"a\":$t}")"
done
check J1-refused "$said" nononononononononononono
check J2-strings-are-not-concerned "$(strict \
  '{"030":"nan .5 \" +1 \\","b":[-0.5e+10,0,true,false,null],"c":"\\\" 01"}
')" yes
cp "$A" "$H/a"
echo '{"autoCompactWindow":030}' > "$P"; run build
check J3-private "$RC:$(has "$OUT" settings.personal):$(cmp "$A" "$H/a" \
  && echo same)" 1:yes:same
run start; check J4-said-at-the-start "$(has "$OUT" 'invalid configuration')" \
  yes
rm -f "$P"; printf '{"mine":.5}' > "$A"; cp "$A" "$H/a"; run build
check J5-active "$RC:$(has "$OUT" 'not a valid JSON'):$(cmp "$A" "$H/a" \
  && echo same)" 1:yes:same
cp "$R/settings.json" "$H/base"; printf '{"cleanup":+1}' > "$R/settings.json"
git -C "$R" -c user.name=t -c user.email=t@t.invalid commit -qam t
fresh; run build
check J6-base "$RC:$(has "$OUT" 'base is not'):$(real)" 1:yes:file
# large: many short strings, many escapes, a long list of numbers
jq -nc '{a: [range(200000) | "q\"\\"], b: [range(200000)]}' > "$H/large"
local begin=$SECONDS
check J7-large "$(bash -c '. "$0"; strict_json "$1" && echo yes' \
  "$ROOT/lib/settings-files.sh" "$H/large"):$((SECONDS - begin < 20))" yes:1
}
# ── the state files and the start ──
state_checks() {
built; echo there > "$H/target"; chmod 644 "$H/target"
ln -s "$H/target" "$S/previewed"; ln -s "$H/target" "$S/said"; run preview
check V70-nothing-through-a-link "$(cat "$H/target"):$(find "$H/target" \
  -perm 644 | grep -c .):$(has "$OUT" 'not recorded')" there:1:yes
edit '.mine = 1'; run start
check V71-said-not-written-through "$(cat "$H/target"):$(has "$OUT" mine)" \
  there:yes
# both reference files gone, the active file real
built; rm "$C/settings.built.json" "$S/first.json"
edit '.permissions.deny = []'; run start
check N70-backups-folder-left "$(has "$OUT" protection)" yes
fresh; jq '.permissions.deny = []' <<<"$BASE" > "$A"; run start
check N71-untouched-machine "$OUT" ""
echo '{}' > "$P"; run start
check N72-private-file-there "$(has "$OUT" protection)" yes
}
# ── when the history counts as read ──
past_checks() {
local side='.enabledPlugins["side@m"]' new='enabledPlugins.q@m '
failing mute jq "'.history == true'"
# a version git cannot give: the history is not read
mkdir "$WORK/lost"
{ printf '#!/bin/sh\ncase "$*" in *cat-file*)\n'
  printf '  { cat; echo %040d:settings.json; } | exec %q "$@" ;;\nesac\n' 0 \
    "$(command -v git)"
  printf 'exec %q "$@"\n' "$(command -v git)"; } > "$WORK/lost/git"
chmod +x "$WORK/lost/git"
written_back "$KB"; edit '.enabledPlugins["q@m"] = true'
with lost status
check G72-missing-version "$RC:$(waits outside):$(lines)" "5:$ALL:1"
# skipped only on a clear false: an answer that does not come is not one
written_back "$KB"; with mute status
check G73-no-clear-false "$RC:$(waits outside)" "5:$NAMES"
# a side branch whose change a merge threw away is history too
commit "$KB"; git -C "$R" checkout -q -b side; commit "$KB | $side = true"
git -C "$R" checkout -q main; commit "$KB | .env.E = \"main\""
git -C "$R" -c user.name=t -c user.email=t@t.invalid \
  merge -q -s ours side -m m
fresh link; run build; edit "$side = true"; run status
check G74-full-history "$RC:$(waits outside)" '5:enabledPlugins.side@m '
# so is what only the resolution of a merge held
local evil='.enabledPlugins["evil@m"]'
commit "$KB"; git -C "$R" checkout -q -b merged; commit "$KB | .env.E = \"m1\""
git -C "$R" checkout -q main; commit "$KB | .env.E = \"m2\""
git -C "$R" -c user.name=t -c user.email=t@t.invalid \
  merge -q --no-commit -s ours merged >/dev/null
commit "$KB | $evil = true"; commit "$KB"
fresh link; run build; edit "$evil = true"; run status
check G77-merge-result "$RC:$(waits outside)" '5:enabledPlugins.evil@m '
# and what only the first commit held, whatever the person's log.showRoot says
R="$R.root"; mkdir -p "$R/lib"; cp "$ROOT"/lib/settings-* "$R/lib/"
git -C "$R" init -q -b main; commit "$KB | $evil = true"; commit "$KB"
git -C "$R" config log.showRoot false
fresh link; run build; edit "$evil = true"; run status
check G78-first-commit "$RC:$(waits outside)" '5:enabledPlugins.evil@m '
R="${R%.root}"
# a copy of the tree without .git has no history to read, not an empty one
mkdir -p "$R.bare/lib"; cp "$R"/lib/settings-* "$R.bare/lib/"
commit "$KB"; cp "$R/settings.json" "$R.bare/"
fresh; jq '.enabledPlugins["q@m"] = true' "$R/settings.json" > "$A"
OUT="$(HOME="$H" bash "$R.bare/lib/settings-build.sh" status 2>&1)"
check G75-no-git-not-read "$?:$(waits outside):$(lines)" "5:$new:1"
fresh; OUT="$(HOME="$H" bash "$R.bare/lib/settings-build.sh" build 2>&1)"
check G76-no-git-new-machine "$?:$(lines):$(real)" 0:0:file
}

# Fakes that several groups run are written once, before the jobs: one job
# rewriting what another is running makes both fail now and then.
cut_history
# Each group in a job, its own repository and HOME, beside the cut builds.
GROUPS_RUN='carried ground refusal secret history everything names
  keeps shapes perm old preview preview_edges preview_link start
  preview_reason guard truth truth_more start_said silent either
  retired unread off again odd shape strict state past'
group_job() {   # <name> <offset>: one group, counted from zero into its file
  apart "$1" "$2"; pass=0; fail=0; "${1}_checks"
  echo "$pass $fail" > "$WORK/count-$1"
}
job=30
for g in $GROUPS_RUN; do
  job=$((job + 1))
  group_job "$g" $((job * 1000)) > "$WORK/said-$g" 2>&1 &
done
job=6
for from in link real built; do for late in . '.theme = "late"'; do
  job=$((job + 1))
  (apart "c$job" $((job * 1000)); cut_from "$from" "$late" "$WORK/c1-$job") &
done; done
wait
job=6
for from in link real built; do for late in . '.theme = "late"'; do
  job=$((job + 1)); got="$(cat "$WORK/c1-$job" || echo missing)"
  # Real file, cut before anything says it was read: the private file wins.
  case "$from$late" in real.t*) want='m!m!m!m!m!m!mm' ;;
    *) want=mmmmmmmm ;; esac
  check "C1-cut $from $late" "${got%|*}" "$want"
  check "C4-permission-kept $from $late" "${got#*|}" ""
done; done
start built; OUT="$(RACED="$A" PATH="$WORK/bin:$PATH" HOME="$H" bash \
  "$R/lib/settings-build.sh" 2>&1)"
check C2-changed-meanwhile "$?:$(has "$OUT" 'run it again')" 1:yes; run build
check C3-then-taken "$RC:$(q '[.model, .advisor]')" '0:["raced",null]'
# ── the way back ──
commit .; fresh link; edit '.model = "day-one"'; cp "$A" "$WORK/dirty"
run build; run undo
check U1-undo "$RC:$(real):$(same "$A" "$WORK/dirty")" 0:file:true
run build; edit '.model = "later"'; run undo
check U2-choice-kept "$(p .model):$(q .model)" '"later":"day-one"'
run build; run undo; run build; check U3-build-again "$(q .model)" '"later"'
edit '.model = "day-one"'; run build; run undo --first
check U4-first-same-content \
  "$RC:$(real):$(q .model):$(has "$OUT" 'no longer')" '0:link:"day-one":no'
run build; edit '.theme = "light"'; run build; commit .; run undo --first
check U5-first-after-restore "$(real):$(q .model):$(has "$OUT" \
  'no longer applied: model, theme. To')" 'link:"base":yes'
eval "$(grep '^  cp ' <<<"$OUT")"
check U6-the-command-said "$(q '[.model, .theme]')" '["day-one","light"]'
commit .; fresh; echo '{"mine":1}' > "$A"; run build; cp "$S/first.json" "$H/f"
for i in 1 2 3 4 5 6 7 8 9 10 11 12; do commit ".env.N=$i"; run build; done
check U7-ten-backups "$(numbered | sed 's/.*\/0*//' \
  | tr '\n' ' '):$(cmp "$S/first.json" "$H/f")" \
  '4.json 5.json 6.json 7.json 8.json 9.json 10.json 11.json 12.json 13.json :'
check U7-references-rotate-too "$(refs | sed 's/\.ref\.json$/.json/')" \
  "$(numbered)"
check U7-first-reference "$(jq -c . "$S/first.ref.json")" '{}'
run undo --first; check U8-first-real-file "$(real):$(q .)" 'file:{"mine":1}'
# ── a base on, then the way the tests break things ──
valid() { if jq -es 'length == 1 and (.[0] | type) == "object"' "$1" \
  >/dev/null 2>&1; then echo yes; else echo no; fi; }
allvalid() { local f n=yes; for f in "$S"/first.json "$S"/[0-9]*.json; do
  [ ! -e "$f" ] || [ "$(valid "$f")" = yes ] || n=no; done; echo "$n"; }
skipped=0; ME="$(id -u)"
skip() { skipped=$((skipped+1)); echo "SKIP $1: root is not refused"; }
first_ready() { fresh link; edit '.model = "mine"'; run build; }
ready() {   # a built HOME with one backup, and a base that has moved since
  commit .; snapshot ready first_ready
  cp "$A" "$H/previous"; commit '.env.E = "2" | .theme = "light"'
}
NEWER="$WORK/newer"; ready; run build; cp "$A" "$NEWER"
via() {   # <PATH prefix> <verb…>: the builder with fake tools first
  local front="$1"; shift
  OUT="$(HOME="$H" PATH="$front:$PATH" "$BASH" "$R/lib/settings-build.sh" \
    "$@" 2>&1)"; RC=$?
}
NOJQ="$WORK/nojq"; mkdir "$NOJQ"
for t in bash cp mv ln chmod mkdir mktemp rm find sort tail basename dirname \
  cmp cat git readlink id; do ln -s "$(command -v "$t")" "$NOJQ/$t"; done
nojq() { OUT="$(HOME="$H" PATH="$NOJQ" "$BASH" "$R/lib/settings-build.sh" \
  "$@" 2>&1)"; RC=$?; }
REALJQ="$(command -v jq)"; mkdir "$WORK/badgit" "$WORK/badfilter"
printf '#!/bin/sh\necho "git: broken" >&2\nexit 1\n' > "$WORK/badgit/git"
cat > "$WORK/badfilter/jq" <<'BAD'
#!/bin/sh
for a; do [ "$a" != -f ] || exit 3; done
BAD
printf 'exec %q "$@"\n' "$REALJQ" >> "$WORK/badfilter/jq"
mkdir "$WORK/badln"; printf '#!/bin/sh\nexit 1\n' > "$WORK/badln/ln"
chmod +x "$WORK/badgit/git" "$WORK/badfilter/jq" "$WORK/badln/ln"
# ── the way back needs a backup, nothing else ──
unchecked() { find "$S" -name 'unchecked-*' ! -name '*.ref.json' | grep -c .; }
broken() {   # <how>: undo is run with that broken
  case "$1" in
    nojq) nojq undo ;;
    git) via "$WORK/badgit" undo ;;
    filter) via "$WORK/badfilter" undo ;;
    refused) echo '{"hooks":{}}' > "$P"; run undo ;;
    malformed) printf '{"model":' > "$P"; run undo ;;
    empty) : > "$P"; run undo ;;
    linked) mv "$P" "$H/p"; ln -s "$H/p" "$P"; run undo ;;
    activebad) printf '{"model":' > "$A"; run undo ;;
    activegone) rm -f "$A"; run undo ;;
  esac
}
# A choice that cannot be taken in: two ways stand for the rest.
for how in nojq filter malformed activebad activegone; do
  ready; run build; broken "$how"
  check "F1-undo-$how" "$RC:$(same "$A" "$H/previous"):$(allvalid)" 0:true:yes
done
for how in nojq filter malformed; do
  ready; run build
  case "$how" in
    nojq) nojq undo --first ;;
    filter) via "$WORK/badfilter" undo --first ;;
    malformed) printf '{"model":' > "$P"; run undo --first ;;
  esac
  case "$how" in nojq) want=0:file ;; *) want=0:link ;; esac
  check "F2-first-$how" "$RC:$(real)" "$want"
done
ready; run build; printf '{"model":' > "$P"; run undo
check F3-said "$(has "$OUT" 'not taken in')" yes
run undo --first; run undo --first
check F4-first-twice "$RC:$(real)" 0:link
ready; run build; nojq build; a="$RC:$(has "$OUT" 'jq is required')"
nojq status; b="$RC"; nojq start
check F5-jq-still-required "$a:$b:$RC:$(same "$A" "$NEWER")" 1:yes:1:1:true
# ── an active file that cannot be checked ──
ready; run build; printf '{"model":' > "$A"; run undo
check F6-raw-kept \
  "$(cat "$S/unchecked-1"):$(has "$OUT" "$S/unchecked-1")" '{"model"::yes'
run undo
check F7-twice-over-malformed "$RC:$(valid "$A"):$(allvalid):$(cat \
  "$S/unchecked-1"):$(unchecked)" '0:yes:yes:{"model"::1'
# Without jq the second undo refuses: nobody could check what was put aside.
# With jq it gives back what was live, byte for byte, and the last result.
twice() {   # <name>
  cp "$A" "$H/live"; cp "$C/settings.built.json" "$H/last"
  nojq undo; a="$RC"; cp "$A" "$H/put"; nojq undo
  check "F8-nojq-twice $1" "$a:$RC:$(cmp -s "$A" "$H/put" && echo \
    untouched):$(has "$OUT" "$S/unchecked-1"):$(unchecked)" 0:1:untouched:yes:1
  [ "$1" != malformed ] || return 0
  run undo
  check "F8-jq-gives-it-back $1" "$RC:$(cmp -s "$A" "$H/live" && echo \
    back):$(cmp -s "$C/settings.built.json" "$H/last" && echo \
    same):$(unchecked)" 0:back:same:1
}
for how in carried edited; do for held in valid refused; do
  ready; run build
  case "$how" in carried) edit '.mine = 1'; run build ;;
    edited) edit '.model = "only-here"' ;; esac
  [ "$held" = valid ] || echo '{"hooks":{}}' > "$P"
  twice "$how-$held"
done; done
ready; run build; printf '{"model":' > "$A"; twice malformed
ready; run build; printf '{"model":' > "$A"; nojq undo; run undo
check F8-malformed-not-handed-to-jq "$RC:$(valid "$A")" 0:yes
skipped_one="$S/unchecked-1 cannot be read as settings, the last numbered"
check F8-malformed-said "$(has "$OUT" "$skipped_one backup is taken instead")" \
  yes
ready; run build; printf '{"model":' > "$A"; nojq undo
OUT="$(HOME="$H" bash "$R/lib/settings-build.sh" undo 2>&1 >/dev/null)"; RC=$?
check F8-malformed-said-on-stderr "$RC:$(has "$OUT" \
  'cannot be read as settings')" 0:yes
ready; run build; edit '.model = "only-here"'; nojq undo; run build; run undo
check F8-a-build-forgets-it "$RC:$(q .model)" '0:"mine"'
ready; run build; edit '.model = "x"'; cp "$A" "$H/x"; nojq undo
edit '.model = "y"'; cp "$A" "$H/y"; nojq undo --first
check F8-never-overwritten "$(cmp "$S/unchecked-1" "$H/x" && echo x):$(cmp \
  "$S/unchecked-2" "$H/y" && echo y):$(has "$OUT" unchecked-2)" x:y:yes
ready; run build; printf '{"model":' > "$A"; cp "$A" "$H/before"
via "$WORK/badln" undo
check F13-not-kept-not-replaced "$RC:$(cmp "$A" "$H/before" && echo same)" \
  1:same
# ── after undo, the reference says nothing of what a hand added ──
commit .; fresh; echo '{"mine":1,"model":"m"}' > "$A"; run build; run undo
check F9-reference "$(jq -cS . "$C/settings.built.json")" '{"model":"m"}'
run status; check F10-hand-key-seen "$(has "$OUT" 'outside  mine:')" yes
commit .; fresh; echo '{"mine":1,"model":"m"}' > "$A"; run build; nojq undo
run status
check F11-nojq-hand-key-seen "$RC:$(has "$OUT" 'outside  mine:')" 3:yes
run start; check F12-nojq-start-speaks "$(has "$OUT" 'mine')" yes
# The filter fails: the reference of the last result is still that result.
commit .; fresh; echo '{"model":"m"}' > "$A"; run build
via "$WORK/badfilter" undo; run undo; commit '.theme = "light"'; run build
check F14-failed-filter-nothing-pinned "$RC:$(p 'has("theme")')" 0:false
# ── the reference saved with each backup ──
for way in run nojq; do
  ready; run build; "$way" undo; commit '.env.E = "3"'; run status
  check "B1-$way-not-a-change" "$(has "$OUT" 'would drop')" no
  run build
  check "B2-$way-nothing-pinned" "$RC:$(q .env.E):$(p)" \
    '0:"3":{"model":"mine"}'
done
ready; run build; edit '.mine = 1 | .env.MINE = "x"'; commit '.env.E = "3"'
run build; run undo; run status
check B3-hand-entries-still-seen "$(has "$OUT" 'protection  env.MINE:'
  ):$(has "$OUT" 'outside  mine:')" yes:yes
# Known to the base and to the last result alike: once; changed by hand: not.
ready; edit '.theme = "light"'; run build; run undo
check B4-reference-is-the-file "$(same "$C/settings.built.json" "$A")" true
commit .; fresh; echo '{"env":{"E":"hand"},"model":"m"}' > "$A"; run build
run undo
check B5-changed-value-left-out \
  "$(jq -c '.env | has("E")' "$C/settings.built.json")" false
ready; edit '.permissions.deny += ["hand"]'; run build; run undo
check B6-each-entry-once \
  "$(jq -c .permissions.deny "$C/settings.built.json")" '["d1","d2"]'
# A backup whose reference is gone: no reference at all, and said at the start.
ready; run build; rm -f "$S"/000*.ref.json; run undo
check B7-no-reference "$RC:$([ -e "$C/settings.built.json" ] || echo none)" \
  0:none
run start; check B8-start-still-speaks "$(has "$OUT" env.E)" yes
# ── you turned it off ──
commit '.enabledPlugins["p@m"] = false'; fresh link; run build; commit .
run status; check T1-not-the-person "$RC:$(has "$OUT" 'you turned')" 4:no
run build; echo '{"enabledPlugins":{"p@m":false}}' > "$P"; run status
check T2-the-private-file "$(has "$OUT" 'you turned'):$(has "$OUT" \
  'your private file turns it off')" no:yes
# ── marketplaces: added entries are personal ──
commit "$WITH"; fresh link
edit ".extraKnownMarketplaces.mk = $MK"; run build
check M1-added-kept "$RC:$(p .extraKnownMarketplaces.mk):$(q \
  .extraKnownMarketplaces.mk)" "0:$(jq -cS . <<<"$MK"):$(jq -c . <<<"$MK")"
check M2-name-only "$(has "$OUT" extraKnownMarketplaces.mk):$(has "$OUT" \
  invented/place)" yes:no
commit "$WITH | .env.E = \"2\""; run build
check M3-over-a-new-base "$(q '.extraKnownMarketplaces | keys')" '["bm","mk"]'
edit 'del(.extraKnownMarketplaces.bm)'; run build
check M4-base-one-comes-back "$(q '.extraKnownMarketplaces | keys'):$(p \
  '.extraKnownMarketplaces | keys')" '["bm","mk"]:["mk"]'
jq '.extraKnownMarketplaces.bm = {"source":{"source":"github",
  "repo":"invented/other"}}' "$P" > "$H/t"; cat "$H/t" > "$P"; run status
check M5-base-name-not-applied \
  "$RC:$(q .extraKnownMarketplaces.bm.source.path):$(has "$OUT" \
    'extraKnownMarketplaces.bm: the base sets it')" \
  '4:"/invented/base":yes'
edit 'del(.extraKnownMarketplaces.mk)'; run build
check M6-removed-by-hand "$RC:$(q '.extraKnownMarketplaces | keys'):$(p \
  '.extraKnownMarketplaces | has("mk")')" '0:["bm"]:false'
jq 'del(.extraKnownMarketplaces.bm)' "$P" > "$H/t"; cat "$H/t" > "$P"
edit ".extraKnownMarketplaces.mk = $MK"; run build; commit .; run build
check M7-base-removes-its-own "$(q '.extraKnownMarketplaces | keys')" '["mk"]'
echo '{"extraKnownMarketplaces":{"x":"no"}}' > "$P"; run build
check M8-wrong-type "$RC:$(has "$OUT" 'ignored   private file')" 0:yes
# ── failures: the active file whole, and the way back ──
ready; rm -f "$P"; run build
check X1-no-private "$RC:$(valid "$A"):$(q .env.E)" '0:yes:"2"'
run undo; check X1-back "$RC:$(valid "$A"):$(q .env.E)" '0:yes:"1"'
for how in malformed empty; do
  ready; cp "$A" "$H/before"
  if [ "$how" = empty ]; then : > "$P"; else printf '{"model":' > "$P"; fi
  run build; check "X2-$how" "$RC:$(cmp "$A" "$H/before" && echo same)" 1:same
  run undo; check "X2-$how-back" "$RC:$(valid "$A")" 0:yes
done
if [ "$ME" -eq 0 ]; then skip X3-home; skip X4-backups; skip X5-unreadable; else
  ready; cp "$A" "$H/before"; chmod 500 "$C"
  run build; a="$RC:$(cmp "$A" "$H/before" && echo same)"
  run undo; b="$RC:$(cmp "$A" "$H/before" && echo same)"; chmod 700 "$C"
  check X3-home-not-writable "$a:$b" 1:same:1:same
  run undo; check X3-back "$RC:$(valid "$A")" 0:yes
  ready; chmod 500 "$S"; run build
  check X4-backups-not-writable "$RC:$(same "$A" "$NEWER"):$(find "$S" -prune \
    -perm 700 | grep -c .)" 0:true:1
  run undo; check X4-back "$RC:$(same "$A" "$H/previous")" 0:true
  ready; cp "$A" "$H/before"; chmod 000 "$A"; run build; chmod 600 "$A"
  check X5-unreadable "$RC:$(cmp "$A" "$H/before" && echo same)" 1:same
  chmod 000 "$A"; run undo
  check X5-back "$RC:$(valid "$A"):$(cmp "$S/unchecked-1" "$H/before" \
    && echo kept)" 0:yes:kept
fi
# A write that really fails: files capped at 1024 bytes, a base larger.
BIG='.env.BIG = ("x" * 5000)'
full() {   # <signal: die | error> <verb>
  OUT="$( (if [ "$1" = error ]; then trap '' XFSZ; fi; ulimit -f 1
    HOME="$H" "$BASH" "$R/lib/settings-build.sh" "$2") 2>&1)"; RC=$?; }
for sig in die error; do
  commit "$BIG"; fresh link; edit '.model = "mine"'; run build
  commit "$BIG | .env.E = \"2\""; cp "$A" "$H/before"
  full "$sig" build
  check "X6-full-$sig" "$([ "$RC" -ne 0 ] && echo failed):$(cmp "$A" \
    "$H/before" && echo same):$(allvalid)" failed:same:yes
  full "$sig" undo
  check "X7-full-undo-$sig" "$([ "$RC" -ne 0 ] && echo failed):$(cmp "$A" \
    "$H/before" && echo same):$(allvalid)" failed:same:yes
  run undo; check "X6-back-$sig" "$RC:$(valid "$A")" 0:yes
done
# A tool that leaves a file cut short, and says so or not.
mkdir "$WORK/cutcp" "$WORK/cutjq"
cat > "$WORK/cutcp/cp" <<'CUT'
#!/bin/sh
echo x >> "$COUNT"
[ "$(grep -c . "$COUNT")" -eq "$AT" ] || exec "$REAL" "$@"
head -c $(($(wc -c < "$1") / 2)) "$1" > "$2"; exit "$CODE"
CUT
cat > "$WORK/cutjq/jq" <<'CUT'
#!/bin/sh
echo x >> "$COUNT"
[ "$(grep -c . "$COUNT")" -eq "$AT" ] || exec "$REAL" "$@"
out="$("$REAL" "$@")"; printf '%s' "$out" | head -c $((${#out} / 2))
exit "$CODE"
CUT
chmod +x "$WORK/cutcp/cp" "$WORK/cutjq/jq"
cut_build() {   # <tool> <call number> <exit code>
  : > "$H/count"
  COUNT="$H/count" AT="$2" CODE="$3" REAL="$(command -v "$1")" \
    via "$WORK/cut$1" build
}
after_cut() {   # says nothing when all is well
  cmp -s "$A" "$H/before" || [ "$(same "$A" "$NEWER" 2>/dev/null)" = true ] \
    || { echo "active"; return; }
  run build
  [ "$RC:$(same "$A" "$NEWER")" = 0:true ] || { echo rebuild; return; }
  run undo; [ "$RC:$(valid "$A"):$(allvalid)" = 0:yes:yes ] || echo back
}
cut_all() {   # <tool> <code> <last call> <first>: every other one, cut short
  local at got bad=""
  for ((at = $4; at <= $3; at += 2)); do
    ready; cp "$A" "$H/before"; cut_build "$1" "$at" "$2"
    got="$(after_cut)"; [ -z "$got" ] || bad="$bad $at/$2:$got"
  done
  printf '%s' "$bad" > "$WORK/bad-$1$2$4"
}
job=0
cut_job() {   # <tool> <code> <last call> <first>, in its own repository
  job=$((job + 1))
  (apart "$1$2$4" $((job * 1000 + 20000)); cut_all "$@") &
}
# Silent cuts at every call; one call that says it failed stands for that way.
for tool in cp jq; do
  ready; cp "$A" "$H/before"; cut_build "$tool" 0 0
  calls="$(grep -c . "$H/count")"
  check "X8-$tool-counted" "$([ "$calls" -gt 3 ] && echo yes)" yes
  cut_job "$tool" 0 "$calls" 1; cut_job "$tool" 0 "$calls" 2
  cut_job "$tool" 1 $((calls / 2)) $((calls / 2))
done
wait
for tool in cp jq; do
  check "X8-cut-short-$tool" "$(cat "$WORK/bad-$tool"* || echo missing)" ""
  check "X8-$tool-all-jobs" "$(find "$WORK" -name "bad-$tool*" \
    | grep -c .)" 3
done
# ── private rights, even where they were wider ──
loose() { find "$S" -type f ! -perm 600; find "$S" -prune ! -perm 700; }
ready; chmod 755 "$S"; chmod 644 "$S"/*.json; run build
check X9-rights "$RC:$(loose)" 0:
chmod 755 "$S"; chmod 644 "$S"/*.json; run build
check X10-rights-nothing-to-do "$RC:$(loose)" 0:
# ── the private file changed since it was read ──
commit .; fresh link; edit '.model = "m"'; run build; commit '.env.E = "2"'
cp "$A" "$H/before"
OUT="$(RACED="$P" PATH="$WORK/bin:$PATH" HOME="$H" "$BASH" \
  "$R/lib/settings-build.sh" 2>&1)"
check P1-private-changed "$?:$(has "$OUT" 'run it again'):$(cmp "$A" \
  "$H/before" && echo same):$(p .model)" '1:yes:same:"raced"'
run build; check P2-then-taken "$RC:$(q .model)" '0:"raced"'
# ── the way back to the link: only to a file that can be read as settings ──
lf() { echo "$(real) $(valid "$A")"; }                   # what is there now
linked() { commit .; fresh link; edit '.model = "mine"'; run build; }
linked; printf '<<<<<<< HEAD\n' > "$R/settings.json"; run undo --first
check N1-broken-target "$RC:$(lf):$(has "$OUT" 'no link')" '0:file yes:yes'
linked; rm "$R/settings.json"; run undo --first
check N2-absent-target "$RC:$(lf)" '0:file yes'
linked; nojq undo --first
check N3-nojq-known-target "$RC:$(real)" 0:link
# ── a backups folder that is a link ──
commit .; fresh link; mkdir "$H/elsewhere"; ln -s "$H/elsewhere" "$S"
run build; a="$RC:$(real):$(has "$OUT" 'is a link')"; run undo
check N4-backups-link "$a:$RC:$(has "$OUT" 'is a link'):$(ls -A \
  "$H/elsewhere")" 1:link:yes:1:yes:
# ── the link was to another file ──
commit .; fresh; jq '.model = "theirs"' <<<"$BASE" > "$H/other"
ln -s "$H/other" "$A"; run build; run undo --first
check N5-another-link "$RC:$(real):$(q .model):$([ -L "$S/first.link" ] \
  && echo linked)" '0:file:"theirs":'
# ── writes while something runs ──
mkdir "$WORK/racejq"
cat > "$WORK/racejq/jq" <<'RACE'
#!/bin/sh
"$REAL" "$@"; rc=$?
for a; do [ "$a" != -f ] || {
  "$REAL" '.model = "raced"' "$RACED" > "$RACED.t"; cat "$RACED.t" > "$RACED"
}; done
exit $rc
RACE
chmod +x "$WORK/racejq/jq"
racing() {   # <rename target that triggers the write> <verb…>
  local on="$1"; shift
  RACED="$A" ON="$on" via "$WORK/bin" "$@"
}
linked; racing settings-backups undo --first
check N6-write-before-the-link "$RC:$(real):$(has "$OUT" 'run it again'):$(q \
  .model)" '1:file:yes:"raced"'
ready; run build; racing settings-backups undo
check N17-write-before-restore "$RC:$(has "$OUT" 'run it again'):$(q .model)" \
  '1:yes:"raced"'
ready; run build; RACED="$A" REAL="$REALJQ" via "$WORK/racejq" undo
check N18-write-during-take-in "$RC:$(has "$OUT" 'not taken in'):$(cat \
  "$S"/0*[0-9].json | grep -c raced)" 0:yes:1
ready; run build; RACED="$A" REAL="$REALJQ" via "$WORK/racejq" build
check N19-write-nothing-to-build "$RC:$(has "$OUT" 'run it again')" 1:yes
# A write that lands while the link is being made is seen.
mkdir "$WORK/raceln"
cat > "$WORK/raceln/ln" <<'RACE'
#!/bin/sh
case "$*" in */link)
  "$REAL" '.model = "raced"' "$RACED" > "$RACED.t"; cat "$RACED.t" > "$RACED" ;;
esac
exec /bin/ln "$@"
RACE
chmod +x "$WORK/raceln/ln"
linked; RACED="$A" REAL="$REALJQ" via "$WORK/raceln" undo --first
check N27-write-while-linking "$RC:$(real):$(has "$OUT" 'run it again'):$(q \
  .model)" '1:file:yes:"raced"'
linked; echo '{"not":"known"}' > "$R/settings.json"; nojq undo --first
check N28-nojq-unchecked-target "$RC:$(real):$(has "$OUT" \
  'cannot be checked as settings'):$(has "$OUT" 'not readable')" 0:file:yes:no
commit .
# ── a build cut before the replace, then an undo ──
commit .; fresh; echo '{"mine":1,"model":"m"}' > "$A"; : > "$WORK/cut"; migrated
(CUT="$WORK/cut" AT=7 via "$WORK/bin" build; :) >/dev/null 2>&1
check N7-cut-reference "$(jq -c 'has("mine")' "$C/settings.built.json"):$(q \
  .mine)" false:1
run build; run undo; run status
check N7-still-seen "$(has "$OUT" 'outside  mine:')" yes
# Through the link the base is the reference: a last result that happens to
# match does not make a hand key known.
commit .; fresh link; edit '.mine = 1'
cp "$A" "$C/settings.built.json"; run build
check N7-filter-before-copy "$(jq -c 'has("mine")' "$S/first.ref.json")" false
commit .
# ── what is read back ──
ready; run build; last="$(numbered | tail -n 1)"
last="${last:-$WORK/none.json}"   # never a path relative to where it runs
printf '{"cut' > "${last%.json}.ref.json"; run undo
check N8-damaged-reference "$RC:$(same "$A" "$H/previous"):$(has "$OUT" \
  .ref.json):$([ -e "$C/settings.built.json" ] || echo none)" 0:true:yes:none
ready; run build; printf '{"cut' > "$(numbered | tail -n 1)"; cp "$A" "$H/a"
run undo; check N22-damaged-backup "$RC:$(has "$OUT" 'not valid'):$(cmp "$A" \
  "$H/a" && echo same)" 1:yes:same
ready; cp "$A" "$H/a"; run build --dry-run
a="$RC:$(has "$OUT" usage):$(cmp "$A" "$H/a" && echo same)"
run undo --first now
check N9-arguments "$a:$RC:$(has "$OUT" usage)" 1:yes:same:1:yes
# A file put back that may lack protections of the base is said, once.
may() { grep -c 'protections may be missing.*settings-build\.sh status' \
  <<<"$OUT"; }
ready; run build; run undo; check U9-whole-is-silent "$RC:$(may)" 0:0
ready; commit '.permissions.deny += ["d9"]'; run build; run undo
check U10-a-refusal-lacks "$RC:$(q '.permissions.deny | length'):$(may)" 0:2:1
commit .; fresh; echo '{"model":"m"}' > "$A"; run build; run undo --first
check U11-first-lacks "$RC:$(may)" 0:1
ready; run build; nojq undo; check U12-may-without-jq "$RC:$(may)" 0:1
ready; run build; via "$WORK/badgit" undo
check U13-may-without-git "$RC:$(may)" 0:1
linked; run undo --first; check U14-whole-link-is-silent "$(real):$(may)" link:0
commit .
ready; run build; rm "$S/first.json"; run undo --first
a="$RC:$(has "$OUT" 'first.json is missing')"; run undo
check N10-no-first "$a:$RC:$(same "$A" "$H/previous")" 1:yes:0:true
ready; rm "$S"/0*; run undo
check N11-only-first "$RC:$(has "$OUT" 'undo --first')" 1:yes
# ── an active file that is a link and cannot be copied ──
mkdir "$WORK/nocp"
cat > "$WORK/nocp/cp" <<'NOCP'
#!/bin/sh
[ "$1" != "$DENY" ] || exit 1
NOCP
printf 'exec %q "$@"\n' "$(command -v cp)" >> "$WORK/nocp/cp"
chmod +x "$WORK/nocp/cp"
ready; mv "$A" "$H/other"; ln -s "$H/other" "$A"; chmod 644 "$H/other"
DENY="$A" via "$WORK/nocp" undo
check N12-link-not-named "$RC:$(real):$(find "$H/other" -perm 644 \
  | grep -c .):$(unchecked)" 1:link:1:0
# ── without jq, what nobody checked is not put back ──
ready; run build; edit '.model = "only-here"'; nojq undo; cp "$A" "$H/put"
nojq undo
check Q26-refused "$RC:$(cmp "$A" "$H/put" && echo same):$(has "$OUT" \
  "$S/unchecked-1 was put aside unchecked and jq is missing")" 1:same:yes
check Q26-the-way-back "$(has "$OUT" 'Install jq, then run the same undo'):$(has \
  "$OUT" 'undo --first'):$(has "$OUT" "numbered backups are in $S")" yes:yes:yes
nojq undo --first; a="$RC:$(q .model)"; nojq undo
check Q26-backups-stay "$a:$RC:$(q .model)" '0:"mine":0:"mine"'
ready; run build; cp "$C/settings.built.json" "$S/unchecked-1"
echo unchecked-1 > "$S/redo"; nojq undo
check Q26-the-tools-own "$RC:$(cmp "$A" "$NEWER" && echo back)" 0:back
# ── the note of what was put aside: unchecked- and digits, nothing else ──
for name in unchecked-1.ref.json unchecked-x unchecked-; do
  ready; run build; echo '{"planted":1}' > "$S/$name"; echo "$name" > "$S/redo"
  run undo
  check "G70-redo $name" "$RC:$(same "$A" "$H/previous"):$(q .planted)" \
    0:true:null
done
# ── a last result that cannot be copied does not stop an undo ──
ready; run build; edit '.model = "only-here"'; : > "$S/unchecked-1.ref.json"
OUT="$(HOME="$H" DENY="$C/settings.built.json" PATH="$WORK/nocp:$NOJQ" \
  "$BASH" "$R/lib/settings-build.sh" undo 2>&1)"; RC=$?
check G71-undo-goes-on "$RC:$(same "$A" "$H/previous"):$(has "$OUT" \
  'no reference is kept'):$(unchecked)" 0:true:yes:1
check G71-no-stale-reference "$([ -e "$S/unchecked-1.ref.json" ] \
  || echo gone)" gone
# ── the printed command, with a path that needs quoting ──
commit .; fresh; H="$WORK/q'h"; C="$H/.claude"; mkdir -p "$C"
A="$C/settings.json"; P="$C/settings.personal.json"; S="$C/settings-backups"
ln -s "$R/settings.json" "$A"; edit '.model = "mine"'; run build; commit .
run undo --first; eval "$(grep '^  cp ' <<<"$OUT")"
check N13-quoted-command "$(q .model)" '"mine"'
commit .
# ── no active file: keys named, no command to run ──
linked; commit .; rm "$A"; run undo --first
check N25-no-command "$(has "$OUT" 'no longer applied: model'):$(has "$OUT" \
  '  cp ')" yes:no
# ── folders a killed run left ──
ready; for d in old123 new123; do mkdir "$C/.settings-build.$d"
  : > "$C/.settings-build.$d/active"; done
mkdir "$H/linked-to"; echo there > "$H/linked-to/file"
ln -s "$H/linked-to" "$C/.settings-build.lnk123"
touch -h -t 200001010000 "$C/.settings-build.lnk123"
mkdir "$C/.settings-build.kept-by-name"
touch -t 200001010000 "$C/.settings-build.old123" \
  "$C/.settings-build.kept-by-name"; run build
check N14-leftovers "$(cd "$C" && echo .settings-build.*)" \
  '.settings-build.kept-by-name .settings-build.lnk123 .settings-build.new123'
a="$([ -L "$C/.settings-build.lnk123" ] && echo link)"
check N14-link-and-target "$a:$(cat "$H/linked-to/file")" link:there
# ── guards on their own ──
ready; mv "$P" "$H/p"; ln -s "$H/p" "$P"; cp "$A" "$H/a"; run build
check N20-private-link "$RC:$([ -L "$P" ] && echo link):$(cmp "$A" "$H/a" \
  && echo same)" 1:link:same
for lost in .permissions.deny .permissions.ask .hooks \
  .permissions.defaultMode .autoMode; do
  sed "s/carry(\\\$c.ga; \\\$keys))/& | .t |= del($lost)/" \
    "$ROOT/lib/settings-build.jq" > "$WORK/plain/lib/settings-build.jq"
  fresh; echo '{"model":"m"}' > "$A"
  OUT="$(HOME="$H" bash "$WORK/plain/lib/settings-build.sh" 2>&1)"
  check "N21-lost $lost" "$?:$(has "$OUT" 'refusal would be lost'):$(q .)" \
    '1:yes:{"model":"m"}'
done
cp "$ROOT/lib/settings-build.jq" "$WORK/plain/lib/"
ready; run build; chmod 644 "$P" "$C/settings.built.json" "$A"; run build
check N23-rights-identical "$RC:$(find "$C" -maxdepth 1 -name '*.json' \
  -type f ! -perm 600)" 0:
ready; run build; edit '.model = "new"'; : > "$S/000003.ref.json"
via "$WORK/badfilter" undo
check N24-stale-reference "$(numbered | grep -c 000003):$([ -e \
  "$S/000003.ref.json" ] || echo gone)" 1:gone
ready; run build; edit '.permissions.ask = []'; run status
check N26-ask-missing "$RC:$(has "$OUT" 'permissions.ask: 1')" 3:yes
ready; echo '{"extraKnownMarketplaces":"x"}' > "$P"
edit ".extraKnownMarketplaces.mk = $MK"; run build
check M9-container-wrong-type "$RC:$(has "$OUT" \
  'ignored   private file, extraKnownMarketplaces'):$(p \
  '.extraKnownMarketplaces | keys')" '0:yes:["mk"]'
# ── an undo cut before each of its renames, then a build ──
# The base moved theme: whatever the cut, no old value gets pinned.
pinned() {   # <file of the result> <verb…>
  local at bad="" to="$1"; shift
  for at in 1 2 3 4 5 6 7; do
    case "$*" in *--first) linked; commit '.theme = "light"' ;; *) ready ;; esac
    run build; : > "$H/cut"
    (CUT="$H/cut" AT=$at via "$WORK/bin" "$@"; :) >/dev/null 2>&1
    run build
    [ "$RC:$(q .theme):$(p .theme)" = '0:"light":null' ] || bad="$bad $at"
  done
  printf '%s' "$bad" > "$to"
}
(apart undo 5000; pinned "$WORK/pin-undo" undo) &
(apart first 6000; pinned "$WORK/pin-first" undo --first) &
wait
check N16-undo-cut "$(cat "$WORK/pin-undo" || echo missing)" ""
check N16-first-cut "$(cat "$WORK/pin-first" || echo missing)" ""
# What the groups started beside the cut builds have to say.
wait
for g in $GROUPS_RUN; do
  cat "$WORK/said-$g"
  read -r p f < "$WORK/count-$g" || { p=0; f=1; echo "FAIL $g did not end"; }
  pass=$((pass + p)); fail=$((fail + f))
done
cases=$(($(cat "$WORK/cases-truth") + $(cat "$WORK/cases-truth_more")))
check T-table-size "$([ "$cases" -ge 20 ] && echo enough)" enough
echo "truth table: $cases cases"
# ── the real base, key for key ──
BASE="$(cat "$ROOT/settings.json")"; commit .; fresh link; run build
check R1-real-base "$RC:$(same "$A" "$R/settings.json"):$(p)" 0:true:{}
# ── added permissions against the real base ──
KEPT=('Bash(npm test)' 'Bash(docker ps)' 'Bash(cargo test *)'
  'Read(~/notes/**)' mcp__srv__tool 'Bash(echo "(x)")')
NOT=(Bash 'Bash(*)' 'Bash(* x)' 'Bash(git *)' 'Bash(rm *)' 'Bash(rm:*)'
  'Bash(rm -rf build)' 'Edit(**)' WebFetch 'Bash(x --token=ZZSECRET99abc)'
  'Bash(npm test' 'Edit(/**)' 'Read(~/**)' 'Read(//**)' 'Read(~*)' 'Bash(./*)'
  'Read(../**)' mcp__srv 'mcp__srv__*'
  # a final " *" also covers the text without it, either way
  'Bash(cat .env:*)' 'Bash(head .env *)' 'Bash(rm -rf)'
  'Bash(git push origin x)'   # only a question of the base covers it
  'Bash(npm test) Bash(x)' 'Bash(a), bash(b)' 'bash(ls)'
  $'Bash(ls\xe2\x80\x8b)' $'Bash(ls \xc2\x85x)')
check T20-table "$(jq -rn -L "$ROOT/lib" --slurpfile b "$R/settings.json" '
  include "settings-report"; ($b[0] | guards) as $g
  | [$ARGS.positional[] | select(refusal($g) == null)] | tojson' \
  --args "${NOT[@]}" "${KEPT[@]}")" \
  "$(jq -cn '$ARGS.positional' --args "${KEPT[@]}")"
gained() {   # what the active file allows beyond the base
  jq -c --slurpfile b "$R/settings.json" \
    '.permissions.allow - $b[0].permissions.allow' "$A"
}
jq '.permissions.allow += $ARGS.positional' "$A" --args "${NOT[@]}" \
  "${KEPT[@]}" > "$H/t"; cat "$H/t" > "$A"; run build
check T21-none-without-a-decision "$(gained):$(p)" '[]:{}'
flags=(); for t in "${KEPT[@]}"; do flags+=(--keep "$t"); done
run build "${flags[@]}"
want="$(jq -cn '$ARGS.positional | sort' --args "${KEPT[@]}")"
check T22-kept-by-flag "$RC:$(gained | jq -c sort)" "0:$want"
run build --keep 'Bash(git *)'
check T23-refused-by-flag "$RC:$(has "$OUT" 'cannot keep')" 1:yes
jq -n '{permissions: {allow: $ARGS.positional}}' --args "${NOT[@]}" \
  "${KEPT[@]}" > "$P"; run build
check T24-private-by-hand "$(gained | jq -c sort):$(has "$OUT" \
  'not applied'):$(has "$OUT" ZZ_)" "$want:yes:no"
printf 'PASS=%s FAIL=%s SKIP=%s\n' "$pass" "$fail" "$skipped"; [ "$fail" -eq 0 ]
