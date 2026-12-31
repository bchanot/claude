# lib/settings-build.jq: active file = base + private file + what still waits
# for a decision. A "place" is a path: [key], ["env", name], [listed, name].
# $mode "build". In: $b base, $p private, $a active, $r the reference a choice
# of the interface differs from, $h [past bases], $f [[keep|drop, name]];
# $new "true" without reference, then the private file wins; $linked "true";
# $self the script the printed commands run. Out: {refused}, {bad}, or
# {private, target, built, waiting, divergences, code, head, rows, broken,
# behind, history}. No value outside the closed list is ever printed.
# $mode "reference". In: $a a file to keep, $b base, $r last result. Out: $a
# minus what neither of them nor the closed list knows.
def types: {model: "string", modelSettings: "object", effortLevel: "string",
  autoCompactWindow: "number", theme: "string", switchModelsOnFlag: "boolean",
  remoteControlAtStartup: "boolean", inputNeededNotifEnabled: "boolean",
  skipAutoPermissionPrompt: "boolean"};
def market($k): $k[0] == "extraKnownMarketplaces";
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
# Order never counts: the interface rewrites the file with its own.
def canon: walk(if type == "array" then sort else . end);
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
# ── secrets ──
# Shapes of lib/provider/questions.py (SECRET, IN_PLACE, ASSIGNED), same
# thresholds; then any word that names a secret, before 8 characters.
def token_shapes: "\\b(sk-[A-Za-z0-9_-]{20,}|[rs]k_live_\\w{16,}|"
  + "gh[oprsu]_\\w{30,}|sb_secret_\\w{20,}|SG\\.[\\w-]{16,}\\.[\\w-]{16,}|"
  + "github_pat_\\w{30,}|glpat-[\\w-]{18,}|AKIA[0-9A-Z]{16}|"
  + "xox[abprs]-[\\w-]{10,}|AIza[\\w-]{30,}|"
  + "eyJ[\\w-]{10,}\\.eyJ[\\w-]{10,}\\.)|-----BEGIN [A-Z ]*PRIVATE KEY";
def secret_text: test(token_shapes)
  or test("[a-z][a-z0-9+.-]*://[^\\s/:@\"']*:[^\\s/@?#\"']{3,}@"; "i")
  or test("(token|secret|password|passwd|api[ _-]?key|bearer|authorization)"
    + "[\"']?(\\s*[=:]\\s*|\\s+)[\"']?(?!\\$)[^\\s\"']{8,}"; "i");
def secret($v): any($v | .. | strings; secret_text);
# No plural of "token": MAX_OUTPUT_TOKENS counts, it opens nothing.
def secret_name: (words) as $w
  | any($w[]; IN("token", "secret", "secrets", "password", "passwords",
      "passwd", "credential", "credentials"))
    or any(ascii_downcase, ($w | join("_"));
      test("apikey|api_key|private_key")) or secret_text;
# A value that would be stored under keep: its key names count too.
def secret_kept($k; $v): secret($v)
  or any($k[], ($v | key_names[]); secret_name);
def shown($v): if secret($v) then "(looks like a secret, not shown)"
  else $v | tojson end;
# Task 2b replaces this one: which added permissions are applied.
def admitted: map(select(secret_text | not));
# ── the private file ──
def kept: [.keep | objects | to_entries[]
  | if .key == "env" and (.value | type) == "object"
    then .value | keys_unsorted[] | ["env", .] else [.key] end];
def may_keep($k; $v): $k != ["env"]
  and (treatment($k; $v) | IN("guarded", "ordinary"))
  and (secret_kept($k; $v) | not);
def refused_keep: .keep as $keep | if $keep == null then []
  elif ($keep | type) != "object" then ["keep"]
  else [kept[] as $k | select(may_keep($k; ($keep | at($k))[0]) | not)
    | "keep." + ($k | name)] end;
def fits($k): type as $t | if ($k | length) == 1 then types[$k[0]] == $t
  elif market($k) then $t == "object"
  else $t == "boolean" or $t == "array" end;
def misfits: . as $f | def wrong($k; $t): [$f | try getpath($k) catch null
    | select(. != null and type != $t) | $k];
  wrong(["enabledPlugins"]; "object") + wrong(["permissions"]; "object")
  + wrong(["env"]; "object")
  + wrong(["permissions", "allow"]; "array")
  + wrong(["extraKnownMarketplaces"]; "object")
  + [places[] as $k | select(getpath($k) | . != null and (fits($k) | not))
    | $k];
def without($bad; $ref): reduce $bad[] as $k (.;
  ($ref | try getpath($k) catch null) as $v
  | if $v == null then delpaths([$k]) else setpath($k; $v) end);
def refused: (keys - (types | keys)
    - ["enabledPlugins", "extraKnownMarketplaces", "permissions", "keep"])
  + [.permissions | objects | keys[] | select(. != "allow")
    | "permissions." + .]
  + refused_keep;
# A plugin the base enables may carry hooks: no private entry turns it off.
def turned_off($k; $v): ($k | length) == 2 and getpath($k) == true
  and ($v == [] or $v[0] == false or $v[0] == null);
# What the base (the input) keeps for itself: that, and its marketplaces.
def held($k; $v): turned_off($k; $v)
  or (market($k) and getpath($k) != null);
def give($p): . as $b | reduce ($p | places)[] as $k (.;
    ($p | getpath($k)) as $v | if $b | held($k; [$v]) then .
      elif $v == null then delpaths([$k]) else setpath($k; $v) end)
  | reduce ($p | kept)[] as $k (.; setpath($k; ($p.keep | at($k))[0]))
  | (($p | allows | admitted) - ($b | allows)) as $more
  | if $more == [] then . else .permissions.allow += $more end;
# A place set as in the base needs no entry; a null key means "removed".
def store($k; $v; $b): if ($k | length) == 1 then setpath($k; $v[0])
  else (if (.[$k[0]] | type) == "object" then . else .[$k[0]] = {} end)
    | if $v == [] or $v == ($b | maybe($k)) or ($b | held($k; $v))
      then delpaths([$k]) else setpath($k; $v[0]) end end;
def capture($b; $p; $a; $r; $new): ($b | give($p)) as $now
  | reduce (($a | places) + ($r | places) | unique)[] as $k (.;
      ($a | maybe($k)) as $v
      | if (if $new then $v != [] and $v != ($b | maybe($k))
              and ($p | maybe($k)) == []
            else $v != ($r | maybe($k)) and $v != ($now | maybe($k)) end)
          and ($v == [] or (secret($v[0]) | not))
        then store($k; $v; $b) else . end)
  | (($p | allows) - (if $new then [] else ($r | allows) - ($a | allows) end)
      + (($a | allows) - ($r | allows) - ($now | allows) | admitted))
    as $allow
  | if $allow == ($p | allows) then . else .permissions = {allow: $allow} end;
def tidy: if .keep.env == {} then del(.keep.env) else . end
  | if .keep == {} then del(.keep) else . end;
# A kept value follows the interface; removed there, its entry goes.
def follow($a; $r; $now; $new): reduce kept[] as $k (.;
    ($a | at($k)) as $v
    | if $new or $v == ($r | at($k)) or $v == ($now | at($k)) then .
      elif $v == [] then delpaths([["keep"] + $k])
      elif secret_kept($k; $v[0]) then .
      else setpath(["keep"] + $k; $v[0]) end)
  | tidy;
def hooks_of: [.hooks | objects | to_entries[] | .key as $e | .value[]?
  | objects | del(.hooks) as $g | .hooks[]? | [$e, $g, .]];
def missing($have): . as $b
  | [(("deny", "ask") as $k | ($b.permissions[$k] // [])
        - [$have.permissions | objects | .[$k] | arrays | .[]]
      | select(. != []) | "permissions.\($k)"),
    ((hooks_of - ($have | hooks_of)) | .[] | "hooks.\(.[0])"),
    ($have | select(.disableAllHooks == true) | "disableAllHooks"),
    (select(.permissions.defaultMode != $have.permissions.defaultMode)
      | "permissions.defaultMode"),
    (select(.autoMode != $have.autoMode) | "autoMode")];
# Entry by entry: a value is known when the base or the last result has it.
def sift($b; $r):
  if type == "array" then [.[] | . as $x
      | select(any($b, $r; type == "array" and index([$x]) != null))]
  elif type == "object" then with_entries(.key as $k | .value as $v
    | [($b, $r) | objects | select(has($k)) | .[$k]] as $old
    | if $old == [] then empty elif any($old[]; . == $v) then .
      elif ($v | type) == "object" or ($v | type) == "array"
      then .value |= sift($old[0]; $old[1]) else empty end)
  else . end;
def closed: (types | keys | map([.]))
  + [["enabledPlugins"], ["extraKnownMarketplaces"], ["permissions", "allow"]];
# A place of nobody is known when its whole value is.
def whole($f; $b; $r): reduce ($f | own)[] as $k (.; ($f | at($k)) as $v
  | if $v == ($b | at($k)) or $v == ($r | at($k)) then setpath($k; $v[0])
    else delpaths([$k]) end);
# The reference becomes the last result: no secret goes in it.
def unsecret: delpaths([places[] as $k | select(secret(getpath($k))) | $k])
  | if (.permissions.allow | type) == "array"
    then .permissions.allow |= map(select(type != "string"
      or (secret_text | not))) else . end;
def reference($b; $r): . as $f | reduce closed[] as $k (sift($b; $r);
    [$f | try getpath($k) catch null][0] as $v
    | if $v == null then . else setpath($k; $v) end)
  | whole($f; $b; $r) | unsecret;
# A base plugin the person turned off: the active value is not the last result.
def turned($b; $a; $r): [$b.enabledPlugins // {} | keys[]
  | ["enabledPlugins", .] as $k | ($a | maybe($k)) as $v
  | select($v != ($r | maybe($k)) and ($b | turned_off($k; $v))) | $k[1]];
def personal($b; $gn; $gp): [($gn | places)[] as $k
  | select(market($k) and ($b | held($k; [$gn | getpath($k)])) | not)
  | ($gp | maybe($k)) as $old
  | "personal  \($k | join("."))"
    + (if market($k) then (if $old == [] then " (new)" else "" end)
      else ": " + shown($gn | getpath($k))
        + (if $old == ($gn | maybe($k)) then "" elif $old == [] then " (new)"
          else " (was \(shown($old[0])))" end) end)]
  + [$gn | allows | select(. != []) | "personal  permissions.allow: \(length)"];
# ── what waits for a decision ──
# Input: {b, p, a, ga, r, gp, gn, np, t, new}, the files and what they became;
# ga is $a without its wrong types, t what a build gives with nothing carried.
# A key the base has no more leaves unasked only with a value its history holds.
def waits_own($h): . as $c | ($c.gn | kept) as $kept
  | [($c.ga | own)[] as $k | ($c.ga | at($k) | canon) as $v
    | ($c.r | at($k) | canon) as $was
    | select(if $kept | index([$k])
        then ($c.new | not) and $v != $was and $v != ($c.t | at($k) | canon)
        elif ($c.b | at($k)) == []
        then any($h[]; (at($k) | canon) == $v) | not
        else $v != ($c.b | at($k) | canon) and $v != $was end)
    | $k];
# A secret of a listed place is not stored: it stays where it is.
def waits_listed($a; $t): [($a | places)[] as $k | ($a | getpath($k)) as $v
  | select(secret($v) and $v != ($t | getpath($k))) | $k];
def asks_history($b; $a; $kept): any(($a | own)[]; . as $k
  | ($b | at($k)) == [] and ($kept | index([$k]) | not));
# ── decisions of this run ──
def told: if secret_text then "(name withheld)" else @sh end;
def bad_flag($a; $waiting): ($waiting | map(name)) as $names
  | . as $ops | [$ops[][1]] as $said
  | [($said | group_by(.)[] | select(length > 1)
      | "name given twice: \(.[0] | told), nothing written"),
     ($ops[] | .[0] as $op | .[1] as $n
      | ($waiting | map(select(name == $n))[0]) as $k
      | if $k == null then "unknown name: \($n | told), nothing written"
        elif $op == "keep" and (may_keep($k; ($a | getpath($k))) | not)
        then "cannot keep \($n | told): a secret, or a key of the closed "
          + "list; nothing written"
        else empty end)][0];
def decided($op; $waiting): [.[] | select(.[0] == $op) | .[1] as $n
  | $waiting[] | select(name == $n)];
def keep_now($a; $keys): reduce $keys[] as $k (.;
  setpath(["keep"] + $k; $a | getpath($k)));
def carry($a; $keys): reduce $keys[] as $k (.; setpath($k; $a | getpath($k)));
# The last result never holds what is carried.
def without_carried($b; $keys): delpaths($keys)
  | if .env == {} and ($b | has("env") | not) then del(.env) else . end;
# ── divergences: {kind, place, what, choices}, then row, head ──
def div($kind; $place; $what): {$kind, $place, $what, choices: []};
def entries($a; $k): $a.permissions | objects | .[$k] | arrays // [];
def counted($place; $miss; $extra):
  (if $miss > 0 then div("protection"; $place;
    "\($miss) missing: the base puts it back") else empty end),
  (if $extra > 0 then div("protection"; $place;
    "\($extra) not from the base: left out") else empty end);
def ground_lists($b; $a; $t):
  ((("deny", "ask") as $s | [entries($a; $s)[]] as $have
    | ($b.permissions[$s] // []) as $base
    | counted("permissions.\($s)"; $base - $have | length;
      $have - $base | length)),
  ([entries($a; "allow")[]] as $have
    | counted("permissions.allow"; ($b | allows) - $have | length;
      $have - ($t | allows) | map(select(type != "string"
        or (secret_text | not))) | length)));
def ground_hooks($b; $a): ($b | hooks_of) as $base | ($a | hooks_of) as $have
  | ([($base + $have)[] | .[0]] | unique)[] as $e
  | counted("hooks.\($e)"; $base - $have | map(select(.[0] == $e)) | length;
      $have - $base | map(select(.[0] == $e)) | length);
def ground_other($b; $a): (([$b, $a | .permissions | objects | keys[]]
    | unique - ["deny", "ask", "allow"]
    | map(["permissions", .]))
    + [["autoMode"], ["disableAllHooks"]])[] as $k
  | select(($b | at($k) | canon) != ($a | at($k) | canon))
  | div("protection"; $k | name; "differs from the base: the base wins");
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
def carried($a; $k): treatment($k; $a | getpath($k)) as $how
  | secret_kept($k; $a | getpath($k)) as $hidden
  | div(if $how == "guarded" then "protection" else "outside" end; $k | name;
    (if $hidden then "looks like a secret, left as it is: move it to your "
        + "shell environment, then drop it"
      elif $how == "guarded"
      then "may touch a protection, left as it is until you decide"
      else "not what the base gives, left as it is until you decide" end))
  | .choices = if $hidden then ["drop"] else ["keep", "drop", "base"] end;
def wrong_type($where; $bad): $bad[] | div("preference"; name; "wrong type")
  | .row = "ignored   \($where) file, \(.place): wrong type";
def plugin_notes($b; $gn; $off): ($off[] | div("preference";
      "enabledPlugins.\(.)";
      "the base enables \(.), you turned it off: say so in the project, or "
      + "change the base") | .row = .what
      | .head = "the base enables \(.place | ltrimstr("enabledPlugins.")), "
        + "you turned it off"),
  (($gn | places)[] as $k | ($gn | getpath($k)) as $v
    | select($b | held($k; [$v]))
    | if market($k) then select($v != ($b | getpath($k)))
        | div("preference"; $k | name; "the base sets it")
        | .row = "not applied \(.place): the base sets it"
      else select($off | index([$k[1]]) | not)
        | div("preference"; $k | name; "the base enables \($k[1]), your "
          + "private file turns it off: not applied")
        | .row = .what | .head = .what end);
def kept_notes($b; $gn; $was): ($gn | kept) as $now
  | ($now[] as $k | ($b | at($k)) as $base
    | select($base != [] and $base != ($gn.keep | at($k)))
    | div("preference"; $k | name;
      "kept by your decision, the base sets another value: yours is applied")),
  ((($was | kept) - $now)[] | div("update"; name;
    "removed in the interface: no longer kept"));
# The places a build would change that nothing above explains.
def moved($a; $r; $t; $told):
  (([$a, $t | (own, places)] | add | unique)[]) as $k
  | ($a | at($k) | canon) as $v | ($t | at($k) | canon) as $w
  | select($v != $w and ($told | index([$k | name]) | not))
  | div("update"; $k | name;
    if $w == [] then "a build removes it"
    elif $v != [] then "a build changes it"
    elif ($r | at($k)) != [] then "removed by hand: a build puts it back"
    else "a build adds it" end);
def updates($told; $behind):
  (if $linked == "true" then div("update"; "settings.json"; "still a link")
    | .head = .what else empty end),
  moved(.ga; .r; .t; $told),
  (if (.np | canon) != (.p | canon) then div("update"; "private file";
    "choices of the interface not taken in yet") else empty end),
  (if $behind and $told == [] then div("update"; "settings.json";
    "not what a build gives") else empty end);
def commands($self): . as $d | .choices[]
  | if . == "base" then "    or set it in the base, by a commit"
    else "    bash \($self | @sh) build --\(.) \($d.place | @sh)" end;
def row($self): "  " + (.row // "\(.kind)  \(.place): \(.what)"),
  commands($self);
def kinds: ["protection", "outside", "preference", "update"];
def code: map(.kind) as $k | if $k | index(["protection"]) then 3
  elif $k | index(["outside"]) then 5 elif $k == [] then 0 else 4 end;
def head($self; $behind; $waiting): . as $all
  | if . == [] then "up to date" else
    ([kinds[] as $k | [$all[] | select(.kind == $k) | .head // .place]
      | select(. != []) | "\($k): \(unique | join(", "))"] | join("; "))
    + (if $behind then "; make link" else "" end)
    + (if $waiting then "; to decide: bash \($self | @sh) status" else "" end)
  end;
def mine($b; $gn; $gp): [personal($b; $gn; $gp)[],
  (($gn | kept)[] as $k | "kept      \($k | name): kept by your decision"
    + (if treatment($k; $gn.keep | getpath($k)) == "guarded"
      then ", may touch a protection" else "" end))];
def divergences($keys): . as $c | .b as $b
  | [ground_lists($b; $c.a; $c.t), ground_hooks($b; $c.a),
    ground_other($b; $c.a), secrets($c.a; $c.gn; $c.t),
    ($keys[] as $k | carried($c.ga; $k)),
    wrong_type("active"; $c.a | misfits),
    wrong_type("private"; $c.p | misfits),
    plugin_notes($b; $c.gn; turned($b; $c.ga; $c.r)),
    kept_notes($b; $c.gn; $c.gp)]
  | . + [. as $first | $c
    | updates($first | map(.place); ($c.t | canon) != ($c.a | canon))];
# The flags applied, then the result and all that is said about it.
def settle($all): . as $c
  | ($f | decided("keep"; $all)) as $yes
  | ($all - $yes - ($f | decided("drop"; $all))) as $keys
  | .np |= keep_now($c.ga; $yes) | .gn |= keep_now($c.ga; $yes)
  | .t = (.gn as $gn | .b | give($gn) | carry($c.ga; $keys))
  | divergences($keys) as $d | ((.t | canon) != (.a | canon)) as $behind
  | {private: .np, target: .t, built: (.b as $b | .t
      | without_carried($b; $keys)),
    waiting: ($keys | map(name)), divergences: $d, code: ($d | code),
    head: ($d | head($self; $behind; $keys != [])), $behind,
    history: (.gn as $gn | asks_history(.b; .ga; $gn | kept)),
    broken: (. as $now | .b | missing($now.t)),
    rows: (mine(.b; .gn; .gp) + [$d[] | row($self)])};
def build($b; $p; $a; $r; $new): ($p | without($p | misfits; {})) as $gp
  | ($a | without($a | misfits; $r)) as $ga
  | ($p | capture($b; $gp; $ga; $r; $new)
    | follow($ga; $r; $b | give($gp); $new)) as $np
  | ($np | without(misfits; {})) as $gn
  | {$b, $p, $a, $ga, $r, $gp, $gn, $np, $new, t: ($b | give($gn))}
  | . as $c | ($h[0] // [] | . as $past | $c | waits_own($past))
    + waits_listed($ga; $c.t) | . as $all
  | ($f | bad_flag($ga; $all)) as $bad
  | if $bad then {$bad} else $c | settle($all) end;
if $mode == "reference" then $a[0] | reference($b[0] // {}; $r[0] // {})
else ($p[0] | refused) as $no | if $no != [] then {refused: $no}
  else build($b[0]; $p[0]; $a[0]; $r[0]; $new == "true") end end
