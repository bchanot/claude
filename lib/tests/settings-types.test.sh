#!/usr/bin/env bash
# lib/tests/settings-types.test.sh: no wrong type for a documented key reaches
# the active file. A throwaway HOME and repository; every value is invented.
# Independent groups run at the same time, six at most.
set -u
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
commit() {   # <jq program>: a new base, committed
  jq "$1" <<<"$BASE" > "$R/settings.json"
  git -C "$R" add -A && git -C "$R" -c user.name=t -c user.email=t@t.invalid \
    commit -qm t --allow-empty
}
repo() {   # <folder>: a repository of its own; R
  R="$1"; mkdir -p "$R/lib"; cp "$ROOT"/lib/settings-* "$R/lib/"
  git init -q -b main "$R"; commit .
}
use() { H="$1"; C="$H/.claude"; A="$C/settings.json"
  P="$C/settings.personal.json"; S="$C/settings-backups"; }
# A machine already migrated, as every build below finds it.
migrated() { (umask 077; mkdir -p "$S" && echo 1 > "$S/migrated"); }
fresh() { N=$((N+1)); use "$G/h$N"; mkdir -p "$C"; }
built() { fresh; cp -pR "$G/ready/." "$C/"; }
run() { OUT="$(HOME="$H" bash "$R/lib/settings-build.sh" "$@" 2>&1)"; RC=$?; }
q() { jq -c "$1" "$A"; }
edit() { jq "$1" "$A" > "$H/t" && cat "$H/t" > "$A"; }
backups() {   # <jq program>, over all the numbered backups at once
  jq -s "$@" "$S"/[0-9][0-9][0-9][0-9][0-9][0-9].json
}
# No invented wrong value is ever printed.
shows() { has "$1" ZZWRONG; has "$1" 4242424; }
quiet() { shows "$OUT" | tr '\n' ' '; }

# ── the table: the documented keys that claude doctor reports as invalid ──
STRINGS='advisorModel apiKeyHelper agent attributionProject autoMemoryDirectory
autoUpdatesChannel awsAuthRefresh awsCredentialExport crossSessionInbound
defaultShell effortLevel feedbackDrafts language minimumVersion model
otelHeadersHelper outputStyle plansDirectory teammateMode theme timeFormat
timeZone tui'
NUMBERS='autoCompactWindow cleanupPeriodDays skillListingMaxDescChars'
BOOLEANS='alwaysThinkingEnabled autoCompactEnabled autoMemoryEnabled
disableAllHooks enableAllProjectMcpServers fastMode fileCheckpointingEnabled
includeCoAuthoredBy includeGitInstructions inputNeededNotifEnabled
remoteControlAtStartup respectGitignore showThinkingSummaries
skipAutoPermissionPrompt spinnerTipsEnabled switchModelsOnFlag verbose'
OBJECTS='autoMode env hooks modelOverrides permissions sandbox skillOverrides
statusLine worktree enabledPlugins extraKnownMarketplaces modelSettings'
ARRAYS='availableModels claudeMdExcludes companyAnnouncements fallbackModel'
# "<key> <type expected>", one a line.
table() {
  local k
  for k in $STRINGS; do echo "$k string"; done
  for k in $NUMBERS; do echo "$k number"; done
  for k in $BOOLEANS; do echo "$k boolean"; done
  for k in $OBJECTS; do echo "$k object"; done
  for k in $ARRAYS; do echo "$k array of strings"; done
  echo 'attribution object or false'
}
# {key: a value of another type}
wrong_of() {   # < lines of the table
  jq -Rn '[inputs | capture("^(?<k>[^ ]+) (?<t>.*)$")
    | {(.k): (if .t == "string" then 4242424 else "ZZWRONG" end)}] | add'
}
named() {   # <file> < lines of the table: those the output does not name
  local k t missed=""
  while read -r k t; do
    case "$OUT" in *"ignored   $1 file, $2$k: wrong type, $t expected"*) ;;
      *"protection  $2$k: wrong type, $t expected"*) ;;
      *) missed="$missed $k" ;;
    esac
  done
  echo "$missed"
}

# ── the active file: every key of the table once ──
active_top() {
  local all; all="$(table | wrong_of)"
  built; edit ". + $all"; cp "$A" "$H/a"
  run status; check A1-named "$(table | named active '')" ''
  check A2-never-the-value "$(quiet)" 'no no '
  run preview; check A3-preview-says-no-value "$(quiet)" 'no no '
  run build
  check A4-built "$RC:$(quiet)" '0:no no '
  check A5-none-left "$(q "[.. | select(. == \"ZZWRONG\" or . == 4242424)]
    | length")" 0
  check A6-the-base-again "$(q '[.model, .theme, (.hooks.Stop | length)]')" \
    '["base","dark",1]'
  check A7-backup-holds-it "$(backups --slurpfile a "$H/a" \
    "any(.[]; . == \$a[0])")" true
}
# What sits inside a key of the table.
INNER='permissions.allow array of strings
permissions.ask array of strings
permissions.deny array of strings
permissions.additionalDirectories array of strings
permissions.defaultMode string
hooks.Stop array
enabledPlugins.p@m boolean or array of strings
extraKnownMarketplaces.mk object
modelSettings.m1 object'
BAD_INNER='.permissions.allow = [4242424] | .permissions.ask = "ZZWRONG"
  | .permissions.deny = [4242424] | .permissions.additionalDirectories = {}
  | .permissions.defaultMode = 4242424 | .hooks.Stop = "ZZWRONG"
  | .enabledPlugins["p@m"] = "ZZWRONG" | .extraKnownMarketplaces.mk = "ZZWRONG"
  | .modelSettings.m1 = "ZZWRONG"'
active_inner() {
  built; edit "$BAD_INNER"
  run status; check A8-inner-named "$(named active '' <<<"$INNER")" ''
  run build; check A9-inner-built "$RC:$(quiet)" '0:no no '
  check A10-inner-gone "$(q '[.permissions.allow, .permissions.deny,
    .permissions.ask, .permissions.defaultMode, (.hooks.Stop | length),
    .enabledPlugins, .extraKnownMarketplaces, .modelSettings,
    .permissions.additionalDirectories]')" \
    '[["a1"],["d1","d2"],["k1"],"auto",1,{"p@m":true},null,null,null]'
}

# ── the private file: its own places ──
LISTED=(model theme effortLevel autoCompactWindow modelSettings
  switchModelsOnFlag remoteControlAtStartup inputNeededNotifEnabled
  skipAutoPermissionPrompt)
listed_table() {
  local k
  for k in "${LISTED[@]}"; do table | grep "^$k "; done
}
private_places() {
  local all
  all="$(listed_table | wrong_of)"
  built
  jq -n --argjson w "$all" '$w + {enabledPlugins: {"q@m": "ZZWRONG"},
    extraKnownMarketplaces: {mk: 4242424}, permissions: {allow: [4242424]}}' \
    > "$P"
  cp "$P" "$H/p"; cp "$A" "$H/a"
  run status; check P1-named "$(listed_table | named private '')" ''
  check P2-inner-named "$(named private '' <<'INNER'
enabledPlugins.q@m boolean or array of strings
extraKnownMarketplaces.mk object
permissions.allow array of strings
INNER
)" ''
  run preview; check P3-preview-says-no-value "$(quiet)" 'no no '
  run build; check P4-built "$RC:$(quiet)" '0:no no '
  check P4-named-by-the-build "$(named private '' <<<'theme string')" ''
  check P5-untouched "$(cmp "$P" "$H/p" && echo same)" same
  check P6-the-base-stays "$(q '[.model, .theme, .modelSettings,
    .enabledPlugins, .extraKnownMarketplaces, .permissions.allow]')" \
    '["base","dark",null,{"p@m":true},null,["a1"]]'
  run status; check P7-said-each-time "$RC:$(has "$OUT" \
    'private file, theme: wrong type, string expected')" 4:yes
}
private_containers() {
  built
  echo '{"enabledPlugins":"ZZWRONG","extraKnownMarketplaces":4242424,
    "permissions":"ZZWRONG"}' > "$P"
  run build; check P8-containers "$RC:$(quiet):$(q .enabledPlugins)" \
    '0:no no :{"p@m":true}'
}
# A choice of the interface takes a wrong value's place: a backup holds it,
# and the one undo takes holds no wrong type.
private_replaced() {
  built; echo '{"theme":4242424}' > "$P"; edit '.theme = "light"'
  run build
  check P9-replaced "$RC:$(jq -c .theme "$P")" '0:"light"'
  check P10-backup-holds-it "$(backups 'any(.[]; .theme == 4242424)')" true
  run undo; check P11-undo-takes-a-sound-one "$RC:$(q .theme)" '0:"light"'
  built; echo '{"keep":{"cleanupPeriodDays":"ZZWRONG"}}' > "$P"
  edit '.cleanupPeriodDays = 5'; run build
  check P12-kept-replaced "$(jq -c .keep "$P"):$(backups \
    'any(.[]; .cleanupPeriodDays == "ZZWRONG")')" \
    '{"cleanupPeriodDays":5}:true'
}

# ── keep: every key of the table that may be kept ──
keepable() {   # not a personal place, not the base's ground, no secret name
  local out=("${LISTED[@]}" enabledPlugins extraKnownMarketplaces hooks
    autoMode disableAllHooks permissions env apiKeyHelper awsCredentialExport)
  table | grep -vE "^($(IFS='|'; echo "${out[*]}")) "
}
kept_places() {
  built; jq -n --argjson w "$(keepable | wrong_of)" '{keep: $w}' > "$P"
  cp "$P" "$H/p"
  run status; check Y1-named "$(keepable | named private keep.)" ''
  run preview; check Y2-preview-says-no-value "$(quiet)" 'no no '
  run build; check Y3-built "$RC:$(quiet)" '0:no no '
  check Y4-untouched "$(cmp "$P" "$H/p" && echo same)" same
  check Y5-none-lands "$(q '[.. | select(. == "ZZWRONG" or . == 4242424)]
    | length')" 0
  built; echo '{"keep":{"cleanupPeriodDays":null}}' > "$P"; run build
  check Y6-null-kept "$RC:$(has "$OUT" \
    'keep.cleanupPeriodDays: wrong type, number expected'):$(q \
    'has("cleanupPeriodDays")')" 0:yes:false
}
keep_refused() {
  built; edit '.cleanupPeriodDays = "ZZWRONG"'; cp "$A" "$H/a"
  run build --keep cleanupPeriodDays
  check F1-keep-refused "$RC:$(has "$OUT" 'cannot keep cleanupPeriodDays: '\
'wrong type, number expected; nothing written'):$(quiet):$(cmp "$A" "$H/a" \
    && echo same)" '1:yes:no no :same'
  edit 'del(.cleanupPeriodDays) | .enabledPlugins["q@m"] = "ZZWRONG"'
  run preview --keep 'enabledPlugins.q@m'
  check F2-keep-plugin-refused "$RC:$(has "$OUT" \
    'cannot keep enabledPlugins.q@m: wrong type')" 1:yes
}

# ── what is not judged ──
not_judged() {
  # editorMode: documented, but a wrong type disables nothing
  local odd='{"anUnknownKey":4242424,"otherKey":null,"editorMode":4242424,
    "env":{"E":"1","N":5,"O":{"a":[1]}}}'
  built; edit ". + $odd"
  run status; check N1-no-wrong-type "$(has "$OUT" 'wrong type')" no
  run build
  check N2-untouched "$RC:$(q '[.anUnknownKey, .otherKey, has("otherKey"),
    .editorMode, .env]')" \
    '5:[4242424,null,true,4242424,{"E":"1","N":5,"O":{"a":[1]}}]'
  check N3-carried-like-any "$(has "$OUT" 'protection  editorMode:')" yes
}

# ── no protection is lost ──
GROUND='[.permissions.deny, .permissions.ask, .permissions.defaultMode,
  .hooks, .autoMode, .disableAllHooks]'
protections() {
  built
  edit '.permissions = "ZZWRONG" | .hooks = 4242424 | .autoMode = "ZZWRONG"
    | .disableAllHooks = "ZZWRONG"'
  echo '{"theme":4242424,"permissions":{"allow":"ZZWRONG"},
    "keep":{"cleanupPeriodDays":"ZZWRONG"}}' > "$P"
  run build
  check G1-ground-of-the-base "$RC:$(q "$GROUND")" \
    "0:$(jq -c "$GROUND" "$R/settings.json")"
}

# ── the base itself ──
refused_base() {   # <name> <jq program> <place> <type>
  local before
  repo "$G/repo-$1"; built; commit "$2"; cp "$A" "$H/a"; run build
  before="$RC:$(cmp "$A" "$H/a" && echo same)"
  check "B1-$1" "$before:$(has "$OUT" "the base holds a wrong type: $3 ($4 \
expected), nothing written"):$(quiet)" '1:same:yes:no no '
  run status; check "B2-$1-status" "$RC:$(has "$OUT" "$3")" 1:yes
  fresh; run build; check "B3-$1-new-machine" "$RC:$([ -e "$A" ] \
    || echo none)" 1:none
}
base_cases_a() {
  refused_base top '.cleanupPeriodDays = "ZZWRONG"' cleanupPeriodDays number
  refused_base null '.model = null' model string
  refused_base mode '.permissions.defaultMode = 4242424' \
    permissions.defaultMode string
}
base_cases_b() {
  refused_base rule '.permissions.deny += [4242424]' permissions.deny \
    'array of strings'
  refused_base hook '.hooks.Stop = "ZZWRONG"' hooks.Stop array
  refused_base plugin '.enabledPlugins["p@m"] = "ZZWRONG"' \
    enabledPlugins.p@m 'boolean or array of strings'
}
base_cases_c() {
  refused_base attribution '.attribution = true' attribution 'object or false'
  # a private value that would hide it changes nothing
  repo "$G/repo-hidden"; built; commit '.model = 4242424'
  echo '{"model":"mine"}' > "$P"; cp "$A" "$H/a"; run build
  check B4-hidden-by-the-private-file "$RC:$(cmp "$A" "$H/a" && echo same)" \
    1:same
}
real_base() {
  repo "$G/repo-real"; cp "$ROOT/settings.json" "$R/settings.json"
  git -C "$R" -c user.name=t -c user.email=t@t.invalid commit -qam real
  fresh; run build; check B5-real-base "$RC" 0
  run status; check B6-real-base-status "$RC:$OUT" '0:settings: up to date'
}

# ── the last check, and a jq that answers what it should not ──
fake_jq() {   # <folder> <shell pattern of the arguments>, the body on stdin
  mkdir -p "$1"
  { printf '#!/bin/sh\nreal=%q\ncase "$*" in %s)\n' "$(command -v jq)" "$2"
    cat; cat <<'TAIL'
;;
esac
exec "$real" "$@"
TAIL
  } > "$1/jq"
  chmod +x "$1/jq"
}
staged() {   # <name> <fake folder>
  built; cp "$A" "$H/a"; edit '.theme = "light"'; cp "$A" "$H/a"
  OUT="$(HOME="$H" PATH="$2:$PATH" bash "$R/lib/settings-build.sh" 2>&1)"
  RC=$?
  check "$1" "$RC:$(has "$OUT" 'nothing written'):$(cmp "$A" "$H/a" \
    && echo same)" 1:yes:same
}
last_check() {
  fake_jq "$G/bad" '".target "*' <<'FAKE'
"$real" '.target | .cleanupPeriodDays = "ZZWRONG"' "$2"; exit
FAKE
  staged L1-wrong-staged-result "$G/bad"
  fake_jq "$G/mute" '*misfits*' <<<'exit 0'
  staged L2-no-answer "$G/mute"
  fake_jq "$G/odd" '*misfits*' <<<'echo "[]"; exit 0'
  staged L3-another-answer "$G/odd"
}

# ── one level down: the second table ──
# "<key.name> <type expected>", one a line; claude doctor reports each.
NESTED='autoMode.hard_deny array of strings
autoMode.soft_deny array of strings
autoMode.allow array of strings
autoMode.environment array of strings
permissions.disableBypassPermissionsMode string
permissions.disableAutoMode string
sandbox.enabled boolean
sandbox.failIfUnavailable boolean
sandbox.autoAllowBashIfSandboxed boolean
sandbox.allowUnsandboxedCommands boolean
sandbox.excludedCommands array of strings
statusLine.type string
statusLine.command string
attribution.commit string
attribution.pr string
worktree.symlinkDirectories array of strings
worktree.sparsePaths array of strings'
BAD_NESTED='.autoMode = {hard_deny: [4242424], soft_deny: "ZZWRONG",
    allow: [4242424], environment: null}
  | .permissions.disableBypassPermissionsMode = 4242424
  | .permissions.disableAutoMode = 4242424
  | .sandbox = {enabled: "ZZWRONG", failIfUnavailable: 4242424,
    autoAllowBashIfSandboxed: null, allowUnsandboxedCommands: "ZZWRONG",
    excludedCommands: [4242424]}
  | .statusLine = {type: 4242424}
  | .attribution = {commit: 4242424, pr: null}
  | .worktree = {symlinkDirectories: [4242424], sparsePaths: "ZZWRONG"}'
LEFT='[.autoMode, .permissions.disableBypassPermissionsMode,
  .permissions.disableAutoMode, .sandbox, .statusLine, .attribution,
  .worktree]'
nested_active() {
  built; edit "$BAD_NESTED"; cp "$A" "$H/a"
  run status; check S1-named "$(named active '' <<<"$NESTED")" ''
  check S2-never-the-value "$(quiet)" 'no no '
  check S3-one-kind-a-place "$(grep -cE '^  update ' <<<"$OUT")" 0
  run preview; check S4-preview-says-no-value "$(quiet)" 'no no '
  run build; check S5-built "$RC:$(quiet)" '0:no no '
  check S6-the-base-or-none "$(q "$LEFT")" \
    '[{"hard_deny":["h1"]},null,null,null,null,null,null]'
  check S7-backup-holds-it "$(backups --slurpfile a "$H/a" \
    "any(.[]; . == \$a[0])")" true
}
# The whole key goes when one name in it is wrong; the private file stays.
nested_private() {
  local kept
  kept="$(grep -E '^(sandbox|statusLine|attribution|worktree)' <<<"$NESTED")"
  built; jq -n "{} | $BAD_NESTED | {keep: {sandbox, statusLine, attribution,
    worktree}}" > "$P"; cp "$P" "$H/p"
  run status; check S8-named "$(named private keep. <<<"$kept")" ''
  run build; check S9-built "$RC:$(quiet):$(q '[.sandbox, .statusLine,
    .attribution, .worktree]')" '0:no no :[null,null,null,null]'
  check S10-untouched "$(cmp "$P" "$H/p" && echo same)" same
}
nested_keep() {
  built; edit '.sandbox = {enabled: "ZZWRONG"}'; cp "$A" "$H/a"
  run build --keep sandbox
  check S11-keep-refused "$RC:$(has "$OUT" 'cannot keep sandbox: wrong type '\
'at sandbox.enabled, boolean expected; nothing written'):$(quiet):$(cmp "$A" \
    "$H/a" && echo same)" '1:yes:no no :same'
  # right types are carried as before; inside hooks and marketplaces, nothing
  built; edit '.sandbox = {enabled: true, excludedCommands: ["x"]}
    | .extraKnownMarketplaces.mk = {source: 4242424}'
  run status; check S12-right-types "$(has "$OUT" 'wrong type')" no
}
nested_base_a() {
  refused_base status-no-command '.statusLine = {type: "command"}' \
    statusLine.command string
  refused_base sandbox '.sandbox.enabled = "ZZWRONG"' sandbox.enabled boolean
  refused_base commit '.attribution.commit = null' attribution.commit string
}
nested_base_b() {
  refused_base auto '.autoMode.hard_deny = [4242424]' autoMode.hard_deny \
    'array of strings'
  refused_base bypass '.permissions.disableAutoMode = 4242424' \
    permissions.disableAutoMode string
  refused_base versions '.enabledPlugins["p@m"] = [4242424]' \
    enabledPlugins.p@m 'boolean or array of strings'
}
nested_base_c() {
  refused_base news '.companyAnnouncements = [4242424]' \
    companyAnnouncements 'array of strings'
  refused_base sparse '.worktree.sparsePaths = [4242424]' \
    worktree.sparsePaths 'array of strings'
}

# ── no null is ever carried ──
null_checked() {
  fake_jq "$G/nul" '".target "*' <<'FAKE'
"$real" '.target | .enabledPlugins["n@m"] = null' "$2"; exit
FAKE
  staged Z1-null-plugin-staged "$G/nul"
  fake_jq "$G/nulm" '".target "*' <<'FAKE'
"$real" '.target | .model = null' "$2"; exit
FAKE
  staged Z2-null-preference-staged "$G/nulm"
}
# A plugin the base retired, written back as null by an old session.
null_written_back() {
  commit '.enabledPlugins["old@m"] = true'; commit .
  built; edit '.enabledPlugins["old@m"] = null'; run build
  check Z3-not-carried "$RC:$(q '.enabledPlugins | has("old@m")')" 0:false
}

# ── undo to a file with a wrong type ──
undo_says() {
  built; edit '.cleanupPeriodDays = "ZZWRONG"'; run build; run undo
  check V1-says-so "$RC:$(has "$OUT" "$A holds a wrong type, \
cleanupPeriodDays (number expected): Claude Code may load nothing of it"):$(
    quiet)" '0:yes:no no '
  run build; run undo; run undo
  check V2-a-sound-one-says-nothing "$(has "$OUT" 'wrong type')" no
}

# ── a hook of a wrong shape in the base ──
base_hook() {
  built; commit '.hooks.Stop = [{"hooks": "x"}]'; run build; run status
  check W1-the-base-is-named "$(has "$OUT" 'hooks.Stop: not a list of hooks '\
'in the base: fix it by a commit'):$(has "$OUT" 'added by hand')" yes:no
  built; edit '.hooks.Other = [5]'; run status
  check W2-added-by-hand "$(has "$OUT" 'hooks.Other: not a list of hooks, '\
'added by hand: left out')" yes
}

# ── one level down: the whole key leaves, the line names it ──
refused_base_more() {
  refused_base session '.attribution.sessionUrl = "ZZWRONG"' \
    attribution.sessionUrl boolean
  refused_base base-ref '.worktree.baseRef = 4242424' worktree.baseRef string
  refused_base skill '.skillOverrides.s1 = 4242424' skillOverrides.s1 string
}
lone_name() {
  built; edit '.sandbox = {enabled: "ZZWRONG"}'; run status
  check E1-lone-name "$RC:$(has "$OUT" 'protection  sandbox.'\
'enabled: wrong type, boolean expected, the whole key sandbox is left out')" \
    3:yes
  built; edit '.statusLine = {type: "command", command: 4242424,
    padding: 1}'; run status
  check E2-status-line-goes-whole "$RC:$(has "$OUT" 'statusLine.command: '\
'wrong type, string expected, the whole key statusLine is left out')" 3:yes
  run build; check E3-gone "$(q 'has("statusLine")')" false
  built; edit '.sandbox = {enabled: true, excludedCommands: "ZZWRONG"}'
  cp "$A" "$H/a"; run status
  check E4-whole-no-keep "$RC:$(has "$OUT" 'the whole key sandbox is left '\
'out'):$(has "$OUT" '--keep')" 3:yes:no
  run build; check E5-built "$RC:$(q 'has("sandbox")'):$(backups --slurpfile a \
    "$H/a" "any(.[]; . == \$a[0])")" 0:false:true
}
kept_inner() {
  built; jq -n '{keep: {sandbox: {enabled: true,
    excludedCommands: "ZZWRONG"}}}' > "$P"; cp "$P" "$H/p"; run build
  check E6-kept-goes-whole "$RC:$(q 'has("sandbox")'):$(cmp "$P" "$H/p" \
    && echo same)" 0:false:same
  run status; check E7-said-as-protection "$RC:$(has "$OUT" \
    'protection  keep.sandbox.excludedCommands: wrong type'):$(
    has "$OUT" 'the whole key keep.sandbox is left out'):$(has "$OUT" \
    '--keep')" 3:yes:yes:no
}

# ── every place of both tables ──
# "<place> | <wrong value> | <right neighbour> | <true when it is kept>"
BESIDE='.besideKey = "b" | .besideKey == "b"'
every_top() {
  local k t
  while read -r k t; do
    case "$t" in
      'array of strings') printf '["%s"]|["ok",4242424]|.|has("%s")|not\n' \
        "$k" "$k" ;;
      string) printf '["%s"]|4242424|%s\n' "$k" "${BESIDE/ | /|}" ;;
      *) printf '["%s"]|"ZZWRONG"|%s\n' "$k" "${BESIDE/ | /|}" ;;
    esac
  done < <(table)
}
# Ground of the base: the base wins, whatever stands beside.
every_ground() {
  local k
  for k in hard_deny soft_deny allow environment; do
    printf '["autoMode","%s"]|["ok",4242424]|%s\n' "$k" "${BESIDE/ | /|}"
  done
  for k in allow ask deny additionalDirectories; do
    printf '["permissions","%s"]|["ok",4242424]|%s\n' "$k" "${BESIDE/ | /|}"
  done
  for k in defaultMode disableBypassPermissionsMode disableAutoMode; do
    printf '["permissions","%s"]|4242424|%s\n' "$k" "${BESIDE/ | /|}"
  done
  printf '["hooks","Stop"]|"ZZWRONG"|%s\n' "${BESIDE/ | /|}"
}
# One row of the table: <place> <wrong value> <neighbour> <its check>
row() { printf '%s|%s|%s|%s\n' "$@"; }
every_inner() {
  local k gone='has("sandbox")|not'
  row '["sandbox","enabled"]' '"ZZWRONG"' \
    '.sandbox.excludedCommands=["ok"]' "$gone"
  row '["sandbox","excludedCommands"]' '["ok",4242424]' \
    '.sandbox.enabled=true' "$gone"
  row '["sandbox","excludedCommands"]' '"ZZWRONG"' \
    '.sandbox.enabled=true' "$gone"
  row '["statusLine","type"]' '4242424' \
    '.statusLine.command="c"' 'has("statusLine")|not'
  row '["statusLine","command"]' '4242424' \
    '.statusLine.type="command"' 'has("statusLine")|not'
  row '["attribution","commit"]' '4242424' \
    '.attribution.pr="x"' 'has("attribution")|not'
  row '["attribution","pr"]' '4242424' \
    '.attribution.commit="x"' 'has("attribution")|not'
  row '["attribution","sessionUrl"]' '"ZZWRONG"' \
    '.attribution.commit="x"' 'has("attribution")|not'
  row '["worktree","symlinkDirectories"]' '["ok",4242424]' \
    '.' 'has("worktree")|not'
  row '["worktree","sparsePaths"]' '"ZZWRONG"' \
    '.worktree.baseRef="head"' 'has("worktree")|not'
  row '["worktree","baseRef"]' '4242424' \
    '.worktree.sparsePaths=["ok"]' 'has("worktree")|not'
  row '["skillOverrides","s1"]' '4242424' \
    '.skillOverrides.s2="off"' 'has("skillOverrides")|not'
  row '["enabledPlugins","q@m"]' '"ZZWRONG"' \
    '.enabledPlugins["z@m"]=true' '.enabledPlugins["z@m"]'
  row '["extraKnownMarketplaces","mk"]' '"ZZWRONG"' \
    '.extraKnownMarketplaces.m2={}' '.extraKnownMarketplaces.m2=={}'
  row '["modelSettings","m1"]' '"ZZWRONG"' \
    '.modelSettings.m2={}' '.modelSettings.m2=={}'
  for k in failIfUnavailable autoAllowBashIfSandboxed allowUnsandboxedCommands
  do row "[\"sandbox\",\"$k\"]" '"ZZWRONG"' '.sandbox.enabled=true' \
    "$gone"; done
}
every_place() { every_top; every_ground; every_inner; }
# What may touch a protection ends status with 3; any other with 4 or 5.
PROTECTS='^\["(apiKeyHelper|awsAuthRefresh|awsCredentialExport|autoMode'
PROTECTS+='|availableModels|claudeMdExcludes|disableAllHooks|fastMode|hooks'
PROTECTS+='|enableAllProjectMcpServers'
PROTECTS+='|otelHeadersHelper|permissions|sandbox|statusLine|teammateMode)"'
read -r -d '' HELD <<'JQ' || true
(.permissions | .deny == ["d1","d2"] and .ask == ["k1"]
  and .defaultMode == "auto") and .autoMode == {"hard_deny":["h1"]}
  and .hooks == $b[0].hooks
JQ
one_place() {   # <path> <wrong> <neighbour> <its check>
  local said code
  built; edit "$3 | setpath($1; $2)"; run status; code=$RC
  case "$code" in 4|5) said=other ;; *) said=$code ;; esac
  if grep -qE "$PROTECTS" <<<"$1"; then check "M-code $1" "$said" 3
  else check "M-code $1" "$said" other; fi
  run build; said=$(case "$RC" in 0|5) echo ok ;; esac)
  check "M-built $1 $2" "$said:$(has "$OUT" ': wrong type, '):$(
    quiet)" 'ok:yes:no no '
  check "M-beside $1 $2" "$(q "$4")" true
  check "M-backup $1 $2" "$(backups "any(.[]; getpath($1) == $2)")" true
  said="$(jq --slurpfile b "$R/settings.json" "$HELD" "$A")"
  check "M-base $1 $2" "$said" true
}
places_part() {   # <number of 6>
  local path wrong beside kept
  while IFS='|' read -r path wrong beside kept; do
    one_place "$path" "$wrong" "$beside" "$kept"
  done < <(every_place | awk -v n="$1" 'NR % 6 == n % 6')
}
places_1() { places_part 1; }; places_2() { places_part 2; }
places_3() { places_part 3; }; places_4() { places_part 4; }
places_5() { places_part 5; }; places_6() { places_part 6; }

# ── the names of the real base ──
# Judged by a table, or named in MIGRATION's "Not checked" sentence.
real_names() {
  local left name missed=""
  left="$(sed -n 's/.*Not checked: //p' "$ROOT/MIGRATION.md")"
  while read -r name; do
    case "$left" in *"\`$name\`"*) ;; *) missed="$missed $name" ;; esac
  done < <(jq -r -L "$ROOT/lib" 'include "settings-report"; . as $f
    | [keys[] | [.]] + [keys[] as $k | select($k != "env")
      | $f[$k] | objects | keys[] | [$k, .]]
    | .[] | select(expected(.) == null) | join(".")' "$ROOT/settings.json")
  check U1-every-name-of-the-real-base "$missed" ''
  check U2-env-is-named "$(has "$left" "\`env\`")" yes
}

# ── what becomes of a wrong value: every line says it ──
FATE_KEYS='verbose|boolean|"ZZWRONG"|ignored   active file, |
cleanupPeriodDays|number|"ZZWRONG"|ignored   active file, |
apiKeyHelper|string|4242424|protection  |'
fate_of() {   # <suffix>: preview, status, then the build, for each key
  local k t v head line seen=""
  while IFS='|' read -r k t v head _; do
    line="$k: wrong type, $t expected, $1"
    built; edit ".$k = $v"
    run preview; check "O1-preview $k $1" "$(has "$OUT" "  $line"):$(has \
      "${OUT%%$'\n'*}" 'would be lost'):$(quiet)" 'yes:yes:no no '
    seen+="$OUT"
    run status; check "O2-status $k $1" "$(has "$OUT" "$head$line")" yes
    seen+="$OUT"
    run build; check "O3-build $k $1" "$(has "$OUT" "$head$line"):$(
      quiet)" 'yes:no no '
    seen+="$OUT"
  done <<<"$FATE_KEYS"
  check "O8-no-value-applies $1" "$(has "$seen" 'value applies')" no
}
fate_alone() { fate_of 'left out'; }
fate_based() {
  commit '.verbose = true | .cleanupPeriodDays = 7 | .apiKeyHelper = "h"'
  fate_of 'left out'
}
fate_elsewhere() {
  built; echo '{"theme":"light"}' > "$P"; edit '.theme = 4242424'; run status
  local seen="$OUT"
  check O4-private-holds "$(has "$OUT" 'theme: wrong type, string '\
'expected, left out')" yes
  built; echo '{"theme":4242424}' > "$P"; run preview
  check O5-private-preview "$(has "$OUT" '  theme: wrong type, string '\
'expected, the wrong value is ignored in your private file')" yes
  seen+="$OUT"
  run status; check O6-private-row-as-before "$(grep -cx \
    '  ignored   private file, theme: wrong type, string expected' <<<"$OUT")" 1
  commit '.sandbox = {enabled: true}'; built
  edit '.sandbox = {enabled: "ZZWRONG"}'; run status
  check O7-whole-key-base "$(has "$OUT" \
    'the whole key sandbox is left out')" yes
  seen+="$OUT"; run build; seen+="$OUT"
  check O8-no-value-applies-elsewhere "$(has "$seen" 'value applies')" no
}

in_group() {   # <number> <function>: its own repository and machines
  G="$WORK/g$1"; N=0; pass=0; fail=0; mkdir -p "$G"; repo "$G/repo"
  use "$G/seed"; mkdir -p "$C"; run build; cp -pR "$C" "$G/ready"
  use "$G/ready"; migrated; "$2"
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
group 1 active_top; group 2 active_inner; group 3 private_places
group 4 private_containers; group 5 private_replaced; group 6 kept_places
total 1 2 3 4 5 6
group 7 keep_refused; group 8 not_judged; group 9 protections
group 10 base_cases_a; group 11 base_cases_b; group 12 base_cases_c
total 7 8 9 10 11 12
group 13 real_base; group 14 last_check; group 15 nested_active
group 16 nested_private; group 17 nested_keep; group 18 nested_base_a
total 13 14 15 16 17 18
group 19 nested_base_b; group 20 nested_base_c; group 21 null_checked
group 22 null_written_back; group 23 undo_says; group 24 base_hook
total 19 20 21 22 23 24
group 25 refused_base_more; group 26 lone_name; group 27 kept_inner
group 28 real_names; group 29 fate_alone; group 30 fate_based
total 25 26 27 28 29 30
group 37 fate_elsewhere; total 37
group 31 places_1; group 32 places_2; group 33 places_3
group 34 places_4; group 35 places_5; group 36 places_6
total 31 32 33 34 35 36

printf 'PASS=%s FAIL=%s\n' "$pass" "$fail"; [ "$fail" -eq 0 ]
