# lib/settings-build.jq: active file = base + private file + what still waits
# for a decision. Places, secrets and texts: settings-report.jq.
# $mode "build". In: $b base, $p private, $a active, $r the reference a choice
# of the interface differs from, $h [past bases], $f [[keep|drop, name]];
# $new "true" without reference, then the private file wins; $linked "true";
# $self the script the printed commands run. Out: {refused}, {bad}, or
# {private, target, built, left, clean, waiting, divergences, code, head,
# rows, after, broken, behind, history}.
# $mode "reference". In: $a a file to keep, $b base, $r last result. Out: $a
# minus what neither of them nor the closed list knows.
include "settings-report";
def without($bad; $ref): reduce $bad[] as $k (.;
  ($ref | try getpath($k) catch null) as $v
  | if $v == null then delpaths([$k]) else setpath($k; $v) end);
# ── the private file ──
def may_keep($k; $v): $k != ["env"]
  and (treatment($k; $v) | IN("guarded", "ordinary"))
  and (secret_kept($k; $v) | not);
def refused_keep: .keep as $keep | if $keep == null then []
  elif ($keep | type) != "object" then ["keep"]
  else [kept[] as $k | select(may_keep($k; ($keep | at($k))[0]) | not)
    | "keep." + place_name($keep; $k)] end;
def refused: . as $p
  | [(keys_unsorted[] | select((types[.] // IN("enabledPlugins",
        "extraKnownMarketplaces", "permissions", "keep")) | not)
      | place_name($p; [.])),
    (.permissions | objects | keys_unsorted[] | select(. != "allow")
      | place_name($p; ["permissions", .]))]
  + refused_keep;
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
# Neither a secret-looking value nor a secret-looking name is ever stored.
def storable($k; $v): $v == []
  or ((secret_value($v[0]) or any($k[]; secret_text)) | not);
def capture($b; $p; $a; $r; $new): ($b | give($p)) as $now
  | reduce (($a | places) + ($r | places) | unique)[] as $k (.;
      ($a | maybe($k)) as $v
      | if (if $new then $v != [] and $v != ($b | maybe($k))
              and ($p | maybe($k)) == []
            else $v != ($r | maybe($k)) and $v != ($now | maybe($k)) end)
          and storable($k; $v)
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
def missing($have): . as $b
  | [(("deny", "ask") as $k | ($b.permissions[$k] // [])
        - [$have.permissions | objects | .[$k] | arrays | .[]]
      | select(. != []) | "permissions.\($k)"),
    ((hooks_of - ($have | hooks_of)) | .[] | "hooks.\(.[0])"),
    ($have | select(.disableAllHooks == true) | "disableAllHooks"),
    (select(.permissions.defaultMode != $have.permissions.defaultMode)
      | "permissions.defaultMode"),
    (select(.autoMode != $have.autoMode) | "autoMode")];
# ── the reference of a backup ──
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
def unsecret: delpaths([places[] as $k
    | select(storable($k; [getpath($k)]) | not) | $k])
  | if (.permissions.allow | type) == "array"
    then .permissions.allow |= map(select(type != "string"
      or (secret_text | not))) else . end;
def reference($b; $r): . as $f | reduce closed[] as $k (sift($b; $r);
    [$f | try getpath($k) catch null][0] as $v
    | if $v == null then . else setpath($k; $v) end)
  | whole($f; $b; $r) | unsecret;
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
# A secret of a listed place is not stored: it stays where it is. But what the
# base holds follows the base.
def waits_listed($b; $a; $t): [($a | places)[] as $k | ($a | getpath($k)) as $v
  | select((storable($k; [$v]) | not) and $v != ($t | getpath($k))
      and ($b | held($k; [$v]) | not))
  | $k];
def asks_history($b; $a; $kept): any(($a | own)[]; . as $k
  | ($b | at($k)) == [] and ($kept | index([$k]) | not));
# ── decisions of this run ──
def bad_one($op; $n; $c; $waiting): [$waiting[] | select(name == $n)] as $ks
  | if ($ks | length) > 1 then "ambiguous name: \($n | told) is the name of "
      + "more than one waiting place, nothing written"
    elif $ks != [] then
      if $op == "keep"
        and any($ks[]; . as $k | may_keep($k; $c.ga | getpath($k)) | not)
      then "cannot keep \($n | told): a secret, or a key of the closed list; "
        + "nothing written"
      else empty end
    elif $op == "drop" and any($c.gn | kept | .[]; name == $n)
    then "\($n | told) is kept by your decision. To stop keeping it, delete "
      + "it under keep in ~/.claude/settings.personal.json, or remove the key "
      + "from the settings file, then build. Nothing written"
    else "unknown name: \($n | told), nothing written" end;
def bad_flag($c; $waiting): . as $ops | [$ops[][1]] as $said
  | [($said | group_by(.)[] | select(length > 1)
      | "name given twice: \(.[0] | told), nothing written"),
    ($ops[] | bad_one(.[0]; .[1]; $c; $waiting))][0];
def decided($op; $waiting): [.[] | select(.[0] == $op) | .[1] as $n
  | $waiting[] | select(name == $n)];
def keep_now($a; $keys): reduce $keys[] as $k (.;
  setpath(["keep"] + $k; $a | getpath($k)));
def carry($a; $keys): reduce $keys[] as $k (.; setpath($k; $a | getpath($k)));
# The last result never holds what is carried.
def without_carried($b; $keys): delpaths($keys)
  | if .env == {} and ($b | has("env") | not) then del(.env) else . end;
# The active file with what is about to leave the private one: its backup.
def left: ((.gp | kept) - (.np | kept)) as $gone | . as $c
  | if $gone == [] then null else reduce $gone[] as $k ($c.ga;
      setpath($k; $c.gp.keep | getpath($k))) end;
# What a file holds that must not reach the shared, tracked one.
def leaks($b): . as $f
  | any(([$f | .. | strings] - [$b | .. | strings])[]; secret_text)
    or any((($f | key_names) - ($b | key_names))[]; secret_name);
# The base's own ground that differs: any of it rebuilds.
def ground_of: [ground_lists(.b; .a; .t), ground_hooks(.b; .a),
  ground_other(.b; .a), removed(.b; .ga; .r)];
def report($keys; $self): . as $c | ground_of as $ground
  | ((.t | canon) != (.a | canon)) as $moved
  | ($ground != [] or $moved) as $behind
  | divergences($ground; $keys; $behind; $linked == "true") as $d
  | mine(.b; .gn; .gp) as $mine
  | {waiting: ($keys | map(name)), carried: [$keys[] | place_name($c.ga; .)],
    divergences: $d, code: ($d | code),
    head: ($d | head($self; $behind; $keys != [])), $behind,
    clean: ($keys == [] and ($moved | not) and ($c.a | leaks($c.b) | not)),
    rows: ($mine + [$d[] | row($self)]),
    after: ($mine + [$d[] | select(.done | not) | row($self)])};
# The flags applied, then the result and all that is said about it.
def settle($all): . as $c
  | ($f | decided("keep"; $all)) as $yes
  | ($all - $yes - ($f | decided("drop"; $all))) as $keys
  | ($c | left) as $left
  | .np |= keep_now($c.ga; $yes) | .gn |= keep_now($c.ga; $yes)
  | .t = (.gn as $gn | .b | give($gn) | carry($c.ga; $keys))
  | {private: .np, target: .t, $left,
    built: (.b as $b | .t | without_carried($b; $keys)),
    history: (.gn as $gn | asks_history(.b; .ga; $gn | kept)),
    broken: (. as $now | .b | missing($now.t))} + report($keys; $self);
def build($b; $p; $a; $r; $new): ($p | without($p | misfits; {})) as $gp
  | ($a | without($a | misfits; $r)) as $ga
  | ($p | capture($b; $gp; $ga; $r; $new)
    | follow($ga; $r; $b | give($gp); $new)) as $np
  | ($np | without(misfits; {})) as $gn
  | {$b, $p, $a, $ga, $r, $gp, $gn, $np, $new, t: ($b | give($gn))}
  | . as $c | ($h[0] // [] | . as $past | $c | waits_own($past))
    + waits_listed($b; $ga; $c.t) | . as $all
  | ($f | bad_flag($c; $all)) as $bad
  | if $bad then {$bad} else $c | settle($all) end;
if $mode == "reference" then $a[0] | reference($b[0] // {}; $r[0] // {})
else ($p[0] | refused) as $no | if $no != [] then {refused: $no}
  else build($b[0]; $p[0]; $a[0]; $r[0]; $new == "true") end end
