# lib/settings-build.jq: active file = base + private file + what still waits
# for a decision. Places, secrets and texts: settings-report.jq.
# $mode "build" or "preview". In: $b base, $p private, $a active, $r the
# reference a choice of the interface differs from, $h [past bases], $f
# [[keep|drop, name]]; $new "true" without reference, then the private file
# wins; $linked "false", "shared" or "other" (the file a link leads to);
# $self the script the printed commands run. Out: {refused}, {bad}, or
# {private, target, built, left, odd, clean, waiting, divergences, code, head,
# said, spoken, rows, after, broken, behind, history}, and "preview"
# (settings-preview.jq) in that mode.
# $mode "reference". In: $a a file to keep, $b base, $r last result. Out: $a
# minus what neither of them nor the closed list knows.
include "settings-report";
include "settings-preview";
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
  | (($p | allows) - ($b | allows) | admitted($b)) as $more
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
  # A permission is never taken in: only --keep adds one. It still leaves
  # when the person removes it.
  | (($p | allows) - (if $new then [] else ($r | allows) - ($a | allows) end))
    as $allow
  | if $allow == ($p | allows) then . elif $allow == [] then del(.permissions)
    else .permissions = {allow: $allow} end;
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
  | if [.permissions | objects | .allow | arrays] != []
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
def asks_history($b; $a; $gn): ($gn | kept) as $kept
  | any(($a | own)[]; . as $k
    | ($b | at($k)) == [] and ($kept | index([$k]) | not))
  or ($a | allows) - ($b | allows) - ($gn | allows) != [];
# ── decisions of this run ──
# A permission is named by its place when its text looks like a secret.
def said_as($n; $seen): if ($n | secret_text | not) then $n | told
  else ($seen | index([$n])) as $i
    | if $i == null then "(name withheld)"
      else "permissions.allow, entry \($i + 1)" end end;
def stop_keeping($n): "\($n) is kept by your decision. To stop keeping it, "
  + "delete it in ~/.claude/settings.personal.json, or remove it from the "
  + "settings file, then build. Nothing written";
# A name that is no waiting place: a permission, or nothing known.
def bad_other($op; $n; $c): [$c.a | entries(.; "allow")[]] as $seen
  | said_as($n; $seen) as $as
  | if $op == "drop"
      and (any($c.gn | kept | .[]; name == $n)
        or ($c.gn | allows | index([$n])) != null)
    then stop_keeping($as)
    elif ($n | is_permission | not) then "unknown name: \($as), nothing written"
    elif $op == "keep" then ($n | refusal($c.b | guards)) as $why
      | if $why then "cannot keep \($as): \($why); nothing written"
        else empty end
    elif ($seen | index([$n])) != null then empty
    else "unknown name: \($as), nothing written" end;
def bad_one($op; $n; $c; $waiting): [$waiting[] | select(name == $n)] as $ks
  | ($ks != [] and (($c.ga | allows) - ($c.b | allows) | index([$n])) != null)
    as $both
  | if ($ks | length) > 1 or $both then "ambiguous name: \($n | told) is the "
      + "name of more than one waiting place, nothing written"
    elif $ks == [] then bad_other($op; $n; $c)
    elif $op == "keep"
      and any($ks[]; . as $k | may_keep($k; $c.ga | getpath($k)) | not)
    then "cannot keep \($n | told): a secret, or a key of the closed list; "
      + "nothing written"
    else empty end;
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
# The permissions --keep adds: the names that are no waiting place.
def asked($waiting): [.[] | select(.[0] == "keep") | .[1] as $n
  | select(all($waiting[]; name != $n)) | $n];
def allow_more($t): ($t - allows) as $more
  | if $more == [] then .
    else (if (.permissions | type) == "object" then .
        else .permissions = {} end)
      | .permissions.allow = allows + $more end;
# A container of the wrong type: nothing can be written inside it.
def odd: any(.a | misfits[];
  IN(["env"], ["permissions"], ["permissions", "allow"]));
# The active file, as it was, with what is about to leave the private one: its
# backup.
def left: ((.gp | kept) - (.np | kept)) as $gone
  | ((.gp | allows) - (.np | allows)) as $lost | . as $c
  | if $gone == [] and $lost == [] then null
    else reduce $gone[] as $k ($c.a;
        . as $now | try setpath($k; $c.gp.keep | getpath($k)) catch $now)
      | if $c | odd then . else allow_more($lost) end end;
# What the session start speaks of, for its digest: never printed.
def spoken($keys): . as $c
  | {moved: [(([$c.a, $c.t | atoms] | add | unique)[]) as $k
      | [$k, ($c.a | at($k) | canon), ($c.t | at($k) | canon)]
      | select(.[1] != .[2])],
    carried: [$keys[] as $k | $c.ga | at($k) | canon],
    kept: [($c.gn | kept)[] as $k | $c.b | at($k) | canon],
    wrong: [$c.p | misfits[] as $k | getpath($k)]};
# What a file holds that must not reach the shared, tracked one.
def leaks($b): . as $f
  | any(([$f | .. | strings] - [$b | .. | strings])[]; secret_text)
    or any((($f | key_names) - ($b | key_names))[]; secret_name);
# The base's own ground that differs: any of it rebuilds.
def ground_of: [ground_lists(.b; .a; .t; .r), ground_hooks(.b; .a; .r),
  ground_other(.b; .a), removed(.b; .ga; .r)];
def report($keys; $self): . as $c | ground_of as $ground
  | ((.t | canon) != (.a | canon)) as $moved
  | ($ground != [] or $moved) as $behind
  | divergences($ground; $keys; $behind; $linked != "false"; $h[0] // []) as $d
  | [$d | keep_all($self)] as $all
  | {waiting: ($keys | map(name)), carried: [$keys[] | place_name($c.ga; .)],
    divergences: $d, code: ($d | code),
    head: ($d | head($self; $behind; $keys != []; {})), $behind,
    said: ($d | head($self; $behind or $linked != "false"; $keys != [];
      plain_kinds)),
    spoken: spoken($keys),
    clean: ($keys == [] and ($moved | not) and ($c.a | leaks($c.b) | not)),
    rows: (mine(.b; .gn; .gp; .a | allows) + [$d[] | row($self)] + $all),
    after: (mine(.b; .gn; .gp; .t | allows)
      + [$d[] | select(.done | not) | .what = (.did // .what) | row($self)]
      + $all)}
  + if $mode != "preview" then {}
    else {preview: preview($keys; $d; $self; $behind; $linked)} end;
# The flags applied, then the result and all that is said about it.
def settle($all): . as $c
  | ($f | decided("keep"; $all)) as $yes
  | ($all - $yes - ($f | decided("drop"; $all))) as $keys
  | ($c | left) as $left | ($f | asked($all)) as $new_ones
  | .np |= (keep_now($c.ga; $yes) | allow_more($new_ones - ($c.b | allows)))
  | .gn |= (keep_now($c.ga; $yes) | allow_more($new_ones - ($c.b | allows)))
  | .dropped = ($f | decided("drop"; $all))
  | .t = (.gn as $gn | .b | give($gn) | carry($c.ga; $keys))
  | {private: .np, target: .t, $left, odd: ($left != null and ($c | odd)),
    built: (.b as $b | .t | without_carried($b; $keys)),
    history: (.gn as $gn | asks_history(.b; .ga; $gn)),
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
