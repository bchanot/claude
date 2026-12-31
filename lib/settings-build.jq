# lib/settings-build.jq: active file = base + private file, nothing else.
# $mode "build". In: $b base, $p private, $a active, $r the reference a choice
# of the interface differs from; $new "true" when there is none, then a key
# already in the private file wins. Out: {refused}, or {private, target, rows,
# notes, missing, broken, behind, drops, off}. Only personal values are shown.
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
def fits($k): type as $t | if ($k | length) == 1 then types[$k[0]] == $t
  elif market($k) then $t == "object"
  else $t == "boolean" or $t == "array" end;
def misfits: . as $f | def wrong($k; $t): [$f | try getpath($k) catch null
    | select(. != null and type != $t) | $k];
  wrong(["enabledPlugins"]; "object") + wrong(["permissions"]; "object")
  + wrong(["permissions", "allow"]; "array")
  + wrong(["extraKnownMarketplaces"]; "object")
  + [places[] as $k | select(getpath($k) | . != null and (fits($k) | not))
    | $k];
def without($bad; $ref): reduce $bad[] as $k (.;
  ($ref | try getpath($k) catch null) as $v
  | if $v == null then delpaths([$k]) else setpath($k; $v) end);
def refused: (keys - (types | keys)
    - ["enabledPlugins", "extraKnownMarketplaces", "permissions"])
  + [.permissions | objects | keys[] | select(. != "allow")
    | "permissions." + .];
# A plugin the base enables may carry hooks: no private entry turns it off.
def turned_off($k; $v): ($k | length) == 2 and getpath($k) == true
  and ($v == [] or $v[0] == false or $v[0] == null);
# What the base (the input) keeps for itself: that, and its marketplaces.
def held($k; $v): turned_off($k; $v)
  or (market($k) and getpath($k) != null);
def give($p): . as $b | reduce ($p | places)[] as $k (.;
    ($p | getpath($k)) as $v | if $b | held($k; [$v]) then .
      elif $v == null then delpaths([$k]) else setpath($k; $v) end)
  | (($p | allows) - ($b | allows)) as $more
  | if $more == [] then . else .permissions.allow += $more end;
# A place set as in the base needs no entry; a null key means "removed".
def store($k; $v; $b): if ($k | length) == 1 then setpath($k; $v[0])
  else (if $k[0] != "enabledPlugins" or (.enabledPlugins | type) == "object"
      then . else .enabledPlugins = {} end)
    | if $v == [] or $v == ($b | maybe($k)) or ($b | held($k; $v))
      then delpaths([$k]) else setpath($k; $v[0]) end end;
def capture($b; $p; $a; $r; $new): ($b | give($p)) as $now
  | reduce (($a | places) + ($r | places) | unique)[] as $k (.;
      ($a | maybe($k)) as $v
      | if (if $new then $v != [] and $v != ($b | maybe($k))
              and ($p | maybe($k)) == []
            else $v != ($r | maybe($k)) and $v != ($now | maybe($k)) end)
        then store($k; $v; $b) else . end)
  | (($p | allows) - (if $new then [] else ($r | allows) - ($a | allows) end)
      + (($a | allows) - ($r | allows) - ($now | allows))) as $allow
  | if $allow == ($p | allows) then . else .permissions = {allow: $allow} end;
def leaves($k): if type == "object" then to_entries[] | .key as $n
    | .value | leaves($k + [$n]) else {key: ($k | tojson), value: .} end;
# What this file holds and $t does not: [{key, n}].
def lost($t): ([$t | leaves([])] | from_entries) as $in | [leaves([])
  | .key as $k | .value as $v | $in[$k] as $w
  | {key: ($k | fromjson | join(".")), n: (if ($in | has($k) | not) then 1
      elif ($v | type) == "array" and ($w | type) == "array"
      then $v - $w | length elif $v != $w then 1 else 0 end)}
  | select(.n > 0)];
def hooks_of: [.hooks | objects | to_entries[] | .key as $e | .value[]?
  | objects | del(.hooks) as $g | .hooks[]? | [$e, $g, .]];
def missing($have): . as $b
  | [(("deny", "ask") as $k | ($b.permissions[$k] // [])
        - [$have.permissions | objects | .[$k] | arrays | .[]]
      | select(. != []) | "permissions.\($k): \(length)"),
    ((hooks_of - ($have | hooks_of)) | group_by(.[0])[]
      | "hooks.\(.[0][0]): \(length)"),
    ($have | select(.disableAllHooks == true) | "disableAllHooks: 1")];
# Order never counts: the interface rewrites the file with its own.
def canon: walk(if type == "array" then sort else . end);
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
def reference($b; $r): . as $f | reduce closed[] as $k (sift($b; $r);
    [$f | try getpath($k) catch null][0] as $v
    | if $v == null then . else setpath($k; $v) end);
# A base plugin the person turned off: the active value is not the last result.
def turned($b; $a; $r): [$b.enabledPlugins // {} | keys[]
  | ["enabledPlugins", .] as $k | ($a | maybe($k)) as $v
  | select($v != ($r | maybe($k)) and ($b | turned_off($k; $v))) | $k[1]];
def notes($b; $gn; $off): [$off[] | "the base enables \(.), you turned it off:"
      + " say so in the project, or change the base"]
  + [($gn | places)[] as $k | ($gn | getpath($k)) as $v
    | select($b | held($k; [$v]))
    | if market($k) then select($v != ($b | getpath($k)))
        | "not applied \($k | join(".")): the base sets it"
      else select($off | index([$k[1]]) | not) | "the base enables \($k[1]), "
        + "your private file turns it off: not applied" end];
def personal($b; $gn; $gp): [($gn | places)[] as $k
  | select(market($k) and ($b | held($k; [$gn | getpath($k)])) | not)
  | ($gp | maybe($k)) as $old
  | "personal  \($k | join("."))"
    + (if market($k) then (if $old == [] then " (new)" else "" end)
      else ": " + ($gn | getpath($k) | tojson)
        + (if $old == ($gn | maybe($k)) then "" elif $old == [] then " (new)"
          else " (was \($old[0] | tojson))" end) end)]
  + [$gn | allows | select(. != []) | "personal  permissions.allow: \(length)"];
def build($b; $p; $a; $r; $new): ($p | misfits) as $pbad
  | ($a | misfits) as $abad
  | ($p | without($pbad; {})) as $gp | ($a | without($abad; $r)) as $ga
  | ($p | capture($b; $gp; $ga; $r; $new)) as $np
  | ($np | without(misfits; {})) as $gn | ($b | give($gn)) as $t
  | turned($b; $ga; $r) as $off | notes($b; $gn; $off) as $notes
  | [$a | lost($t)[].key] as $gone | [$a | lost($r)[].key] as $mine
  | {private: $np, target: $t, behind: (($t | canon) != ($a | canon)),
    drops: ($gone - ($gone - $mine) - ($off | map("enabledPlugins." + .))),
    off: $off, notes: $notes,
    missing: ($b | missing($a)), broken: ($b | missing($t)),
    rows: ([($abad[] | "ignored   active file, \(join(".")): wrong type"),
      ($pbad[] | "ignored   private file, \(join(".")): wrong type")]
      + personal($b; $gn; $gp) + $notes
      + ($a | lost($t) | map("not kept  \(.key): \(.n)"))
      + ($t | lost($a) | map("comes in  \(.key): \(.n)")))};
if $mode == "reference" then $a[0] | reference($b[0] // {}; $r[0] // {})
else ($p[0] | refused) as $no | if $no != [] then {refused: $no}
  else build($b[0]; $p[0]; $a[0]; $r[0]; $new == "true") end end
