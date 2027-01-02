# lib/settings-report.jq: what a place is, what looks like a secret, how a
# name is printed and how a difference is told. settings-build.jq includes it
# (jq -L) and says what a build gives. A "place" is a path: [key],
# ["env", name], [listed, name]. No value outside the closed list is printed.
def types: {model: "string", modelSettings: "object", effortLevel: "string",
  autoCompactWindow: "number", theme: "string", switchModelsOnFlag: "boolean",
  remoteControlAtStartup: "boolean", inputNeededNotifEnabled: "boolean",
  skipAutoPermissionPrompt: "boolean"};
def market($k): $k[0] == "extraKnownMarketplaces";
def plugin($k): $k[0] == "enabledPlugins" or market($k);
# The personal places a file holds, as paths, and the permissions it adds.
def places: [keys_unsorted[] | select(types[.]) | [.]]
  + [("enabledPlugins", "extraKnownMarketplaces") as $n
    | .[$n] | objects | keys_unsorted[] | [$n, .]];
def allows: [.permissions | objects | .allow | arrays | .[] | strings];
def maybe($k): if places | index([$k]) then [getpath($k)] else [] end;
def at($k): if ($k | length) == 1 then
    (if has($k[0]) then [.[$k[0]]] else [] end)
  else (.[$k[0]] | if type == "object" and has($k[1]) then [.[$k[1]]]
    else [] end) end;
# Order never counts, the interface rewrites the file with its own; but the
# arguments of a command are positions.
def canon: if type == "array" then map(canon) | sort
  elif type == "object" then with_entries(
    if .key == "args" then . else .value |= canon end)
  else . end;
# ── treatments ──
def ground: ["hooks", "autoMode", "disableAllHooks", "permissions"];
def listed($k): (types | has($k)) or $k == "enabledPlugins"
  or $k == "extraKnownMarketplaces";
def words: gsub("(?<a>[a-z0-9])(?<b>[A-Z])"; "\(.a) \(.b)")
  | gsub("(?<a>[A-Z])(?<b>[A-Z][a-z])"; "\(.a) \(.b)")
  | ascii_downcase | [splits("[^a-z0-9]+")];
def key_names: [.. | objects | keys[]];
def guard_words: ["allow", "deny", "disable", "skip", "strict", "blocked",
  "force", "hook", "permission", "sandbox", "credential", "auth", "mcp",
  "helper", "policy", "exclude", "secret", "token", "command", "mcpjson",
  "mode", "trust", "bypass"];
# No regex here: this runs for every key name of every file.
def singular: ., (select(endswith("s")) | .[:-1], .[:-2]),
  (select(. == "policies") | "policy");
def touches: any(words[] | singular; IN(guard_words[]));
# The only place that says which treatment a place gets.
def treatment($k; $v):
  if ground | index([$k[0]]) then "ground"
  elif listed($k[0]) then "listed"
  elif $k[0] == "env" or $k[0] == "statusLine"
    or any($k[], ($v | key_names[]); touches) then "guarded"
  else "ordinary" end;
# The places that belong to nobody: carried when unknown or changed.
def own: . as $f
  | [(keys_unsorted[] | select(. != "env") | [.]),
     (.env | objects | keys_unsorted[] | ["env", .])]
  | map(select(. as $k
    | treatment($k; ($f | at($k))[0]) | IN("guarded", "ordinary")));
def name: join(".");
# $x, $y: the values of a place, as at() gives them.
def may_touch($k; $x; $y): any($x[], $y[]; treatment($k; .) == "guarded");
def kept: [.keep | objects | to_entries[]
  | if .key == "env" and (.value | type) == "object"
    then .value | keys_unsorted[] | ["env", .] else [.key] end];
# A plugin the base enables may carry hooks: no value but true is taken for
# it, a list of versions neither.
def turned_off($k; $v): ($k | length) == 2 and getpath($k) == true
  and $v != [true];
# What the base (the input) keeps for itself: that, and its marketplaces.
def held($k; $v): turned_off($k; $v)
  or (market($k) and getpath($k) != null);
def hooks_of: [.hooks | objects | to_entries[] | .key as $e | .value[]?
  | objects | del(.hooks) as $g | .hooks[]? | [$e, $g, .]];
# What of the base's (the input) protections $have does not hold.
def missing($have): . as $b
  | [(("deny", "ask") as $k | ($b.permissions[$k] // [])
        - [$have.permissions | objects | .[$k] | arrays | .[]]
      | select(. != []) | "permissions.\($k)"),
    ((hooks_of - ($have | hooks_of)) | .[] | "hooks.\(.[0])"),
    ($have | select(.disableAllHooks == true) | "disableAllHooks"),
    (select(.permissions.defaultMode != $have.permissions.defaultMode)
      | "permissions.defaultMode"),
    (select(.autoMode != $have.autoMode) | "autoMode")];
# ── types ──
# The documented top-level keys, their JSON type only: a word a later version
# adds is not refused, and a key that is not here is not judged.
# Source: Claude Code 2.1.358, "claude doctor" on invented settings files in a
# throwaway CLAUDE_CONFIG_DIR, one wrong type per key; redo it that way. Here:
# the keys it reports as invalid. Left out since it does not object to them:
# bashOutputMaxChars, disabledMcpjsonServers, editorMode,
# enabledMcpjsonServers, forceLoginMethod, maxEffortLevel, maxProseWidth,
# preferredNotifChannel, promptCacheTtl, viewMode. It does not object to
# autoCompactWindow, effortLevel and theme either: they stay, as the personal
# places (types) judge them.
def known_types: {"string": "advisorModel apiKeyHelper agent
    attributionProject autoMemoryDirectory autoUpdatesChannel awsAuthRefresh
    awsCredentialExport crossSessionInbound defaultShell effortLevel
    feedbackDrafts language minimumVersion model otelHeadersHelper
    outputStyle plansDirectory teammateMode theme timeFormat timeZone tui",
  "number": "autoCompactWindow cleanupPeriodDays skillListingMaxDescChars",
  "boolean": "alwaysThinkingEnabled autoCompactEnabled autoMemoryEnabled
    disableAllHooks enableAllProjectMcpServers fastMode
    fileCheckpointingEnabled includeCoAuthoredBy includeGitInstructions
    inputNeededNotifEnabled remoteControlAtStartup respectGitignore
    showThinkingSummaries skipAutoPermissionPrompt spinnerTipsEnabled
    switchModelsOnFlag verbose",
  "object": "autoMode env hooks modelOverrides permissions sandbox
    skillOverrides statusLine worktree enabledPlugins extraKnownMarketplaces
    modelSettings",
  "array of strings": "availableModels claudeMdExcludes companyAnnouncements
    fallbackModel",
  "object or false": "attribution"}
  | [to_entries[] | .key as $t | .value | splits("[ \n]+") | {(.): $t}] | add;
# One level down, the same source and the same rule; "*" stands for any name.
# statusLine takes both of its names: without one it is refused too. Nothing is
# judged inside a hook nor a marketplace: only that entry is ignored.
def inner_types: {
  "autoMode": {hard_deny: "array of strings", soft_deny: "array of strings",
    allow: "array of strings", environment: "array of strings"},
  "sandbox": {enabled: "boolean", failIfUnavailable: "boolean",
    autoAllowBashIfSandboxed: "boolean", allowUnsandboxedCommands: "boolean",
    excludedCommands: "array of strings"},
  "statusLine": {type: "string", command: "string"},
  "attribution": {commit: "string", pr: "string", sessionUrl: "boolean"},
  "worktree": {symlinkDirectories: "array of strings",
    sparsePaths: "array of strings", baseRef: "string"},
  "skillOverrides": {"*": "string"}};
def inner($k; $n): (inner_types[$k // ""] // {}) | .[$n // ""] // .["*"];
def strings_list($k): ($k | length) == 2 and $k[0] == "permissions"
  and ($k[1] | IN("allow", "ask", "deny", "additionalDirectories"));
# The type expected at a place; null: not judged, as what sits inside env.
def expected($k): if ($k | length) == 1 then known_types[$k[0]]
  elif strings_list($k) then "array of strings"
  elif $k[0] == "permissions" and ($k[1] | IN("defaultMode",
    "disableBypassPermissionsMode", "disableAutoMode")) then "string"
  elif $k[0] == "hooks" then "array"
  elif $k[0] == "enabledPlugins" then "boolean or array of strings"
  elif $k[0] == "extraKnownMarketplaces" or $k[0] == "modelSettings"
  then "object"
  elif $k[0] == "keep" and ($k | length) == 2 then known_types[$k[1]]
  elif $k[0] == "keep" then inner($k[1]; $k[2])
  else inner($k[0]; $k[1]) end;
def all_strings: type == "array" and all(.[]; type == "string");
def fits_type($t): type as $y
  | if $t == null then true
    elif $t == "array of strings" then all_strings
    elif $t == "boolean or array of strings"
    then $y == "boolean" or all_strings
    elif $t == "object or false" then $y == "object" or . == false
    else $y == $t end;
# The names of the second table that the object at $k holds, or must hold.
def inner_places($k): (getpath($k) | objects) as $o
  | inner_types[$k[-1]] as $t
  | (if $t["*"] then $o else $t end | keys_unsorted[]) as $n
  | select($k[-1] == "statusLine" or ($o | has($n))) | $k + [$n];
def judged: . as $f | [keys_unsorted[] | [.]]
  + [("permissions", "hooks", "enabledPlugins", "extraKnownMarketplaces",
      "modelSettings", "keep") as $n
    | .[$n] | objects | keys_unsorted[] | [$n, .]]
  + [((keys_unsorted[] | [.]), (.keep | objects | keys_unsorted[]
      | ["keep", .]))
    | select(inner_types[.[-1]]) as $k | $f | inner_places($k)];
# What the tool leaves out for a wrong place: that place, but statusLine goes
# whole.
def handled: if length > 1 and .[-2] == "statusLine" then .[:-1] else . end;
# Every place that holds a wrong type, a null included.
def wrong_places: . as $f | [judged[] as $k
  | select($f | getpath($k) | fits_type(expected($k)) | not) | $k];
# But a personal place set to null says "removed": no wrong type.
def misfits: . as $f | places as $listed | wrong_places
  | map(select(. as $k
    | ($f | getpath($k)) != null or ($listed | index([$k])) == null));
def left_out($k; $ref): ($ref | try getpath($k) catch null) as $v
  | if $v == null then delpaths([$k]) else setpath($k; $v) end;
# A list keeps its right entries; anything else, and a list with none, takes the
# value of $ref or leaves. A key of the second table emptied that way goes too.
def without($bad; $ref): reduce ($bad | map(handled) | unique[]) as $k (.;
    (if expected($k) == "array of strings" and (getpath($k) | type) == "array"
      then getpath($k) | map(strings) else [] end) as $right
    | if $right != [] then setpath($k; $right)
      else left_out($k; $ref)
        | if ($k | length) > 1 and inner_types[$k[-2]] != null
            and getpath($k[:-1]) == {}
          then left_out($k[:-1]; $ref) else . end
      end)
  # Settings of no model left: not a choice of {}.
  | if any($bad[]; .[0] == "modelSettings" and length == 2)
      and .modelSettings == {} then del(.modelSettings) else . end;
# A base plugin the person turned off: the active value is not the last result.
def turned($b; $a; $r): [$b.enabledPlugins // {} | keys[]
  | ["enabledPlugins", .] as $k | ($a | maybe($k)) as $v
  | select($v != ($r | maybe($k)) and ($b | turned_off($k; $v))) | $k[1]];
# ── secrets ──
# Shapes of lib/provider/questions.py (SECRET, IN_PLACE, ASSIGNED), same
# thresholds: a word that names a secret, then "=" or ":" and 8 characters. A
# space only after bearer and authorization: "gh auth token …" is a command.
# After "authorization", a "basic" or "token" scheme takes 24 characters.
def token_shapes: "\\b(sk-[A-Za-z0-9_-]{20,}|[rs]k_live_\\w{16,}|"
  + "gh[oprsu]_\\w{30,}|sb_secret_\\w{20,}|SG\\.[\\w-]{16,}\\.[\\w-]{16,}|"
  + "github_pat_\\w{30,}|glpat-[\\w-]{18,}|AKIA[0-9A-Z]{16}|"
  + "xox[abprs]-[\\w-]{10,}|AIza[\\w-]{30,}|"
  + "eyJ[\\w-]{10,}\\.eyJ[\\w-]{10,}\\.)|-----BEGIN [A-Z ]*PRIVATE KEY";
def secret_text: test(token_shapes)
  or test("[a-z][a-z0-9+.-]*://[^\\s/:@\"']*:[^\\s/@?#\"']{3,}@"; "i")
  or test("((token|secret|password|passwd|api[ _-]?key)[\"']?\\s*[=:]\\s*"
    + "|(bearer|authorization)[\"']?(\\s*[=:]\\s*|\\s+))"
    + "[\"']?(?!\\$)[^\\s\"']{8,}"; "i")
  # a value in quotes may hold the other quote
  or test("(token|secret|password|passwd|api[ _-]?key)[\"']?\\s*[=:]\\s*"
    + "(\"(?!\\$)[^\\s\"]{8,}\"|'(?!\\$)[^\\s']{8,}')"; "i")
  or test("authorization[\"']?(\\s*[=:]\\s*|\\s+)[\"']?(basic|token)\\s+"
    + "[\\w.~+/=-]{24,}"; "i");
def secret($v): any($v | .. | strings; secret_text);
# No plural of "token": MAX_OUTPUT_TOKENS counts, it opens nothing.
def secret_name: (words) as $w
  | any($w[]; IN("token", "secret", "secrets", "password", "passwords",
      "passwd", "credential", "credentials", "authorization"))
    or any(ascii_downcase, ($w | join("_"));
      test("apikey|api_key|private_key")) or secret_text;
# A value, by its strings and by the key names inside it, at any depth.
def secret_value($v): secret($v) or any($v | key_names[]; secret_name);
# A value that would be stored under keep: the names of its place count too.
def secret_kept($k; $v): secret_value($v) or any($k[]; secret_name);
# ── added permissions ──
# A code point nobody sees: control, direction or zero-width mark, Hangul
# filler, variation selector, Unicode tag.
def unseen: . < 32 or (. >= 127 and . <= 159) or . == 173 or . == 1564
  or . == 4447 or . == 4448 or (. >= 6155 and . <= 6159)
  or (. >= 8203 and . <= 8207) or (. >= 8232 and . <= 8238)
  or (. >= 8288 and . <= 8303) or . == 12644 or . == 65279 or . == 65440
  or (. >= 65024 and . <= 65039) or (. >= 917504 and . <= 917999);
def controls: any(explode[]; unseen);
def hex2: "0123456789abcdef" as $h | (. / 16 | floor) as $a | (. % 16) as $b
  | $h[$a:$a + 1] + $h[$b:$b + 1];
def u4: "\\u" + (((. / 256) | floor | hex2) + ((. % 256) | hex2));
# Past U+FFFF, JSON text takes a surrogate pair.
def escaped: if . < 65536 then u4 else (. - 65536) as $c
  | ((55296 + ($c / 1024 | floor)) | u4) + ((56320 + $c % 1024) | u4) end;
# jq leaves most unseen marks as they are: escaped here, in JSON text.
def visible: if controls | not then . else explode
  | map(if unseen then escaped else [.] | implode end) | add end;
def shown($v): if secret_value($v) then "(looks like a secret, not shown)"
  else $v | tojson | visible end;
# "Tool" or "Tool(spec)", a final ":*" read as " *"; anything else is null.
def parsed: if type != "string" or controls then null else
  [capture("^(?<tool>[A-Za-z][A-Za-z0-9_-]*)(\\((?<spec>.+)\\))?$")][0]
  | if . == null then .
    else .spec |= (if . == null then . else sub(":\\*$"; " *") end) end end;
# Stricter than what is read in the base: one rule, a tool name as written.
def well_formed: test("^([A-Z]|mcp__)")
  and (test("\\)[ \t,;]*[A-Za-z][A-Za-z0-9_-]*\\(") | not);
# A final " *" also covers the text without it.
def glob_re: endswith(" *") as $open
  | (if $open then .[:-2] else . end)
  | "^" + (gsub("(?<c>[\\\\.+?^$|()\\[\\]{}])"; "\\\(.c)")
    | gsub("\\*"; ".*")) + (if $open then "( .*)?$" else "$" end);
# The refusals and questions of the base (the input), ready to be compared.
def guards: [.permissions | objects | (.deny, .ask) | arrays | .[] | parsed
  | values | .re = (.spec | if . == null then . else glob_re end)];
# As written, either way: one covers the other.
def meets($p; $g): ($p.tool == $g.tool or ($p.tool
    | startswith($g.tool + "__")))
  and ($g.spec == null or $p.spec == null or ($p.spec | test($g.re))
    or ($g.spec | test($p.spec | glob_re)));
def one_tool: test("^mcp__[A-Za-z0-9_-]+?__[A-Za-z0-9_-]+$");
# Why the spec of a rule is too wide to be kept, or null.
def too_wide: if test("^[ *:]*$") then "a whole tool"
  elif contains("*") | not then null
  else split("*")[0] as $before
    | if $before | test("^ *$") then "it begins with a wildcard"
      elif $before | test("^([./]+|~/?)$")
      then "it reaches too wide: only a root stands before the wildcard"
      else null end end;
# Why this permission cannot be added to the base of $guards, or null.
def refusal($guards): if type != "string" then "not a permission"
  elif secret_text then "it looks like a secret"
  else . as $text | parsed as $p
    | if $p == null or ($text | well_formed | not) then "not a permission"
      elif $p.spec == null and ($text | one_tool | not) then "a whole tool"
      else ($p.spec | if . == null then null else too_wide end)
        // (if any($guards[]; meets($p; .))
          then "it meets a refusal or a question of the base" else null end)
      end end;
# Of a list from the private file, what may be added to the base $b.
def admitted($b): if . == [] then . else ($b | guards) as $g
  | map(select(refusal($g) == null)) end;
def is_permission: test("^[A-Z][A-Za-z]*$") or contains("(")
  or startswith("mcp__") or startswith("*");
# ── printed names: every name goes through here ──
def printed: if controls | not then . else tojson | .[1:-1] | visible end;
def told: if secret_text then "(name withheld)" else printed end;
# A place of $doc, by its position when one of its names looks like a secret.
def place_name($doc; $k):
  ([range($k | length) | select($k[.] | secret_text)][0]) as $i
  | if $i == null then $k | map(printed) | join(".")
    else (if $i == 0 then "top level"
        else $k[:$i] | map(printed) | join(".") end) as $in
      | ([$doc | getpath($k[:$i]) | objects | keys_unsorted][0] // []
        | index([$k[$i]]) // 0) as $n
      | "\($in), key \($n + 1) (name withheld)" end;
# Every wrong place of a file, with the type expected there.
def wrong_list: . as $f | [wrong_places[] as $k
    | "\(place_name($f; $k)) (\(expected($k)) expected)"] | join(", ");
def utf8: if . < 128 then [.]
  elif . < 2048 then [192 + (. / 64 | floor), 128 + . % 64]
  elif . < 65536
  then [224 + (. / 4096 | floor), 128 + ((. / 64 | floor) % 64), 128 + . % 64]
  else [240 + (. / 262144 | floor), 128 + ((. / 4096 | floor) % 64),
    128 + ((. / 64 | floor) % 64), 128 + . % 64] end;
# One shell word that names the same text; $'…' keeps it on one line, its
# bytes spelled out for bash 3.2.
def quoted: if controls then "$'" + ([explode[]
    | if . == 92 then "\\\\" elif . == 39 then "\\'" elif . == 10 then "\\n"
      elif . == 13 then "\\r" elif . == 9 then "\\t"
      elif unseen then utf8 | map("\\x" + hex2) | add
      else [.] | implode end] | add) + "'"
  else @sh end;
# ── divergences: {kind, place, what, choices}, then arg, row, head, done ──
def div($kind; $place; $what): {$kind, $place, $what, choices: []};
def entries($a; $k): $a.permissions | objects | .[$k] | arrays // [];
# $gone: what the base does not give any more, of which $was held before.
def counted($place; $miss; $gone; $was):
  ($gone - ($gone - $was) | length) as $retired
  | (($gone | length) - $retired) as $extra
  # .list: the preview names these itself.
  | ((if $miss > 0 then div("protection"; $place;
      "\($miss) missing: the base puts it back") else empty end),
    (if $retired > 0 then div("protection"; $place;
      "\($retired) the base retired: left out") else empty end),
    (if $extra > 0 then div("protection"; $place;
      "\($extra) not from the base: left out") else empty end))
  | .list = true;
def ground_lists($b; $a; $t; $r):
  ((("deny", "ask") as $s | [entries($a; $s)[]] as $have
    | ($b.permissions[$s] // []) as $base
    | counted("permissions.\($s)"; $base - $have | length;
      $have - $base; [entries($r; $s)[]])),
  ([entries($a; "allow")[]] as $have
    | counted("permissions.allow"; ($b | allows) - $have | length;
      $have - ($t | allows) | map(select(type != "string")); [])));
# Permissions the active file adds that the private file does not hold: each
# one by its text, with "add" when a --keep would take it, "why" when the last
# result held it.
def added($b; $a; $gn; $past; $r):
  ([$a | entries(.; "allow")[] | strings]
      - ($b | allows) - ($gn | allows)) as $more
  # The base's rules are only read when something was added.
  | (if $more == [] then [] else $b | guards end) as $g
  | range($more | length) as $i | $more[$i] as $t
  | select(($more[:$i] | index([$t]) | not) and ($t | secret_text | not))
  | ($t | refusal($g)) as $why
  | any($past[]; [.permissions | objects | .allow | arrays
      | index([$t])][0] != null) as $gone
  | div("protection"; "permissions.allow"; "\($t | printed): added without "
      + "your decision, left out"
      + (if $gone then ", removed from the base" else "" end)
      + (if $why then "; cannot be kept: \($why)" else "" end))
  | .add = (if $why then null else $t end) | .text = ($t | printed)
  | if [entries($r; "allow")[]] | index([$t]) then .why = (if $gone
      then "the base retired it"
      else "no longer given by the base nor your private file" end)
    else . end
  | if $gone then .head = "a permission removed from the base" else . end;
# The private file's own, when they may not be added.
def not_applied($b; $gn): (($gn | allows) - ($b | allows)) as $own
  | (if $own == [] then [] else $b | guards end) as $g
  | $own[] | select(secret_text | not)
  | . as $t | refusal($g) as $why | select($why)
  | div("protection"; "private permissions.allow";
    "\($t | printed): not applied, \($why)") | .text = ($t | printed);
def ground_hooks($b; $a; $r): ($b | hooks_of) as $base
  | ($a | hooks_of) as $have
  |([($base + $have)[] | .[0]] | unique)[] as $e
  | (if any($have[]; .[0] == $e) then $a else $b end) as $doc
  | counted(place_name($doc; ["hooks", $e]); $base - $have
      | map(select(.[0] == $e)) | length;
      $have - $base | map(select(.[0] == $e)); $r | hooks_of);
def hook_list: type == "array" and all(.[]; type == "object"
  and (.hooks | type == "array" and all(.[]; type == "object")));
# What was added that is no hook: hooks_of does not see it, nothing counts it.
def odd_hooks($b; $a): ($b | hooks_of) as $base | ($a | hooks_of) as $have
  | (($base - $have) + ($have - $base) | map(.[0])) as $counted
  | $a.hooks | objects | to_entries[] | .key as $e
  | select((.value | hook_list | not) and ($counted | index([$e])) == null)
  | ($b.hooks[$e] | . != null and (hook_list | not)) as $base_too
  | div("protection"; place_name($a; ["hooks", $e]);
    if $base_too then "not a list of hooks in the base: fix it by a commit"
    else "not a list of hooks, added by hand: left out" end);
def ground_other($b; $a): (([$b, $a | .permissions | objects | keys[]]
    | unique - ["deny", "ask", "allow"]
    | map(["permissions", .]))
    + [["autoMode"], ["disableAllHooks"]])[] as $k
  | select(($b | at($k) | canon) != ($a | at($k) | canon))
  | div("protection"; place_name($a; $k);
    "differs from the base: the base wins") | .list = true;
# The base's env entries and statusLine guard too: removed by hand, not late.
# A kept one is told by back_note.
def removed($b; $a; $r; $gn): ($gn | kept) as $kept | ($b | own)[] as $k
  | select(($k[0] == "env" or $k[0] == "statusLine")
    and ($kept | index([$k])) == null
    and ($a | at($k)) == [] and ($r | at($k)) != [])
  | div("protection"; place_name($b; $k);
    "removed by hand: the base puts it back");
def secret_entries($list; $in; $where; $what):
  $list | to_entries[] | .key as $i | .value as $v
  | select(($v | type) == "string" and ($in | index([$v]) | not)
    and ($v | secret_text))
  | div("protection"; "\($where), entry \($i + 1)";
    "looks like a secret, \($what)");
def secrets($a; $gn; $t):
  secret_entries([entries($a; "allow")[]]; $t | allows;
    "permissions.allow"; "left out: move it to your shell environment"),
  secret_entries($gn | allows; []; "private permissions.allow";
    "not applied");
def carried_what($how; $blind; $hidden; $v; $unread):
  if $blind then "its name looks like a secret: remove it from the settings "
    + "file by hand"
  elif $hidden then "looks like a secret, left as it is: move it to your "
    + "shell environment, then drop it"
  elif $how == "guarded"
  then "may touch a protection, left as it is until you decide"
  elif $how != "listed"
  then "not what the base gives, left as it is until you decide"
  elif $v == false
  then "switched off, no plugin of the base: left as it is until you decide"
  elif $unread
  then "not in the base, whose history was not read: left as it is until you "
    + "decide"
  else "given once by the base and retired since, left as it is until you "
    + "decide" end;
# An argument cannot hold NUL: a command would name another key.
def unsayable($k): any($k[]; explode | index(0) != null);
# $shared: another waiting place answers to the same name, no flag can pick.
def carried($doc; $k; $shared; $unread): ($doc | getpath($k)) as $v
  | treatment($k; $v) as $how
  | any($k[]; secret_text) as $blind
  | secret_kept($k; $v) as $hidden
  | div(if $how == "guarded" then "protection" else "outside" end;
    place_name($doc; $k); carried_what($how; $blind; $hidden; $v; $unread)
    + (if $shared then "; another place has the same name: rename or remove "
        + "one by hand" else "" end)
    + (if unsayable($k) then "; no command can carry its name: change the "
        + "settings file by hand" else "" end))
  | .arg = ($k | name)
  | .choices = if $blind or $shared or unsayable($k) then []
    elif $hidden then ["drop"] else ["keep", "drop", "base"] end;
# A kept key that may touch a protection, changed or removed in the file: the
# build puts the kept value back, a new one waits for a new --keep.
def back_note($c; $k): ($c.ga | at($k)) as $v
  | (if $v == [] then "removed from" else "changed in" end
      + " the settings file") as $how
  | div("protection"; place_name($c.gn.keep; $k);
      "\($how): your kept value comes back")
  | .list = true
  | .did = "\($how): your kept value is back"
    + (if $v == [] then "" else ", the new one is in the backup" end)
  | if $v == [] or secret_kept($k; $v[0]) or unsayable($k) then .
    else .arg = ($k | name) | .choices = ["keep"] end;
# The place and the type expected, never the value.
def mistyped($doc; $k): "\(place_name($doc; $k)): wrong type, "
  + "\(expected($k)) expected";
# A key of the second table of which nothing is left: $k is one of its names.
def emptied($doc; $bad; $k): ($k | length) > 1 and inner_types[$k[-2]] != null
  and ($doc | without($bad; {}) | getpath($k[:-1])) == null;
# The closed list of the private file holds preferences; elsewhere a wrong
# place may leave a protection out: the base's ground, statusLine, or a name.
# A preference of the closed list stays one, whatever its name says.
def wrong_kind($where; $doc; $k):
  (if $k[0] == "keep" then $k[1:] else $k end) as $p
  | if ($where == "active" or $k[0] == "keep") and (listed($p[0]) | not)
      and ((ground | index([$p[0]])) != null or $p[0] == "statusLine"
        or any($p[], ($doc | getpath($k) | key_names[]); touches))
    then "protection" else "preference" end;
def wrong_type($where; $doc; $bad): $bad[] as $k
  | emptied($doc; $bad; $k) as $all
  | div(wrong_kind($where; $doc; $k); place_name($doc; $k);
      "wrong type, \(expected($k)) expected")
  | .row = "ignored   \($where) file, \(mistyped($doc; $k))"
    + (if $all then ", the whole key is left out" else "" end)
  # The key that leaves with it is told too.
  | .whole = place_name($doc; if $all then $k[:-1] else $k | handled end);
def plugin_notes($b; $gn; $off): ($off[] | . as $p | div("preference";
      place_name($b; ["enabledPlugins", $p]);
      "the base enables \($p | told), you turned it off: say so in the "
      + "project, or change the base") | .row = .what
      | .head = "the base enables \($p | told), you turned it off"),
  (($gn | places)[] as $k | ($gn | getpath($k)) as $v
    | select($b | held($k; [$v]))
    | if market($k) then select($v != ($b | getpath($k)))
        | div("preference"; place_name($gn; $k); "the base sets it")
        | .row = "not applied \(.place): the base sets it"
      else select($off | index([$k[1]]) | not)
        | div("preference"; place_name($gn; $k); "the base enables "
          + "\($k[1] | told), your private file turns it off: not applied")
        | .row = .what | .head = .what end);
def kept_notes($b; $gn; $was): ($gn | kept) as $now
  | ($now[] as $k | ($b | at($k)) as $base
    | select($base != [] and $base != ($gn.keep | at($k)))
    | div("preference"; place_name($gn; $k);
      "kept by your decision, the base sets another value: yours is applied")),
  ((($was | kept) - $now)[] as $k | div("update"; place_name($was.keep; $k);
    "removed in the interface: no longer kept")),
  (($was | kept)[] as $k | select($now | index([$k]))
    | select(($gn.keep | at($k) | canon) != ($was.keep | at($k) | canon))
    | div("update"; place_name($gn.keep; $k);
      "kept value changed in the interface: your private file follows")),
  ((($was | allows) - ($gn | allows))[] | div("update"; "permissions.allow";
    "\(told): removed in the interface: no longer kept"));
# .done: what a build settles, left out of what it prints afterwards.
def late($place; $what): div("update"; $place; $what) | .done = true;
# The places a build would change that nothing above explains. .did: the same,
# said once the build has run.
def moved($a; $r; $t; $told):
  (([$a, $t | (own, places)] | add | unique)[]) as $k
  | ($a | at($k) | canon) as $v | ($t | at($k) | canon) as $w
  | place_name(if $v == [] then $t else $a end; $k) as $place
  | select($v != $w and ($told | index([$place]) | not))
  | (if $w == [] then ["a build removes it", "removed"]
    elif $v != [] then ["a build changes it", "changed"]
    elif ($r | at($k)) != []
    then ["removed by hand: a build puts it back", "removed by hand: put back"]
    else ["a build adds it", "added"] end) as [$will, $did]
  | div("update"; $place; $will) | .did = $did;
def updates($told; $behind; $linked):
  (if $linked then late("settings.json"; "still a link") | .head = .what
    else empty end),
  moved(.ga; .r; .t; $told),
  (if (.np | canon) != (.p | canon) then late("private file";
    "choices of the interface not taken in yet") else empty end),
  (if $behind and $told == [] then late("settings.json";
    "not what a build gives") else empty end);
# $run: {at: the script, first: " --first" while the first build waits}.
def commands($run): . as $d | .choices[]
  | if . == "base" then "    or set it in the base, by a commit"
    else "    bash \($run.at | @sh) build\($run.first) --\(.) "
      + ($d.arg | quoted) end;
def row($run): "  " + (.row // "\(.kind)  \(.place): \(.what)"),
  commands($run);
def kinds: ["protection", "outside", "preference", "update"];
def code: map(.kind) as $k | if $k | index(["protection"]) then 3
  elif $k | index(["outside"]) then 5 elif $k == [] then 0 else 4 end;
# The words make doctor uses for the kinds (its settings_label).
def plain_kinds: {protection: "protection missing or out of date",
  outside: "outside change", update: "ordinary update available",
  preference: "personal preference that cannot apply"};
# $words: a name for each kind, else the kind itself (doctor.sh reads those).
def head($run; $behind; $waiting; $words): . as $all
  | if . == [] then "up to date" else
    ([kinds[] as $k | [$all[] | select(.kind == $k) | .head // .place]
      | select(. != []) | "\($words[$k] // $k): \(unique | join(", "))"]
      | join("; "))
    + (if $behind | not then "" elif $run.first == "" then "; make link"
      else "; first build waits: bash \($run.at | @sh) preview" end)
    + (if $waiting then "; to decide: bash \($run.at | @sh) status" else "" end)
  end;
def allow_line($has): . as $t | "personal  permissions.allow: \(printed)"
  + (if $has | index([$t]) then " (skips the auto mode check)"
    else ": a build adds it (it will then skip the auto mode check)" end);
# $has: the permissions the file in question holds.
def personal($b; $gn; $gp; $has): [($gn | places)[] as $k
  | select(market($k) and ($b | held($k; [$gn | getpath($k)])) | not)
  | ($gp | maybe($k)) as $old
  | "personal  \(place_name($gn; $k))"
    + (if market($k) then (if $old == [] then " (new)" else "" end)
      else ": " + shown($gn | getpath($k))
        + (if $old == ($gn | maybe($k)) then "" elif $old == [] then " (new)"
          else " (was \(shown($old[0])))" end) end)]
  + [($gn | allows) - ($b | allows) | admitted($b) | .[] | allow_line($has)];
def mine($b; $gn; $gp; $has): [personal($b; $gn; $gp; $has)[],
  (($gn | kept)[] as $k | "kept      \(place_name($gn.keep; $k)): kept by your "
    + "decision" + (if treatment($k; $gn.keep | getpath($k)) == "guarded"
      then ", may touch a protection" else "" end))];
# One command that keeps every permission that can be.
def keep_all($run): [.[] | .add | strings] | if . == [] then empty
  else "    bash \($run.at | @sh) build\($run.first) "
    + (map("--keep \(quoted)") | join(" ")) end;
# Input: the files and what they became. $ground: what of the base's own
# differs. $keys: the places that wait. $past: the history of the base.
def divergences($ground; $keys; $behind; $linked; $past): . as $c | .b as $b
  | [$keys[] | name] as $names
  | [$ground[],
    added($b; $c.a; $c.gn; $past; $c.r),
    not_applied($b; $c.gn),
    secrets($c.a; $c.gn; $c.t),
    ($keys[] as $k | ($k | name) as $n
      | carried($c.ga; $k; [$names[] | select(. == $n)] | length > 1;
        $c.unread)),
    ($c.back[] as $k | back_note($c; $k)),
    wrong_type("active"; $c.a; $c.a | misfits),
    wrong_type("private"; $c.p; $c.p | misfits),
    plugin_notes($b; $c.gn; turned($b; $c.ga; $c.r)),
    kept_notes($b; $c.gn; $c.gp)]
  | . + [. as $first | $c
    | updates($first | map(.place, (.whole // empty)); $behind; $linked)];
