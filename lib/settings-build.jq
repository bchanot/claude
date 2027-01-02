# lib/settings-build.jq: active file = base + private file + what still waits
# for a decision. Places, secrets and texts: settings-report.jq.
# $mode "build" or "preview". In: $b base, $p private, $a active, $r the
# reference a choice of the interface differs from, $h [past bases], $f
# [[keep|drop, name]]; $new "true" without reference, then the private file
# wins; $linked "false", "shared" or "other" (the file a link leads to);
# $self the script the printed commands run, $first " --first" while the first
# build waits, else "". Out: {refused}, {bad}, or
# {private, target, built, left, odd, clean, waiting, divergences, code, head,
# said, spoken, rows, after, broken, behind, history}, and "preview"
# (settings-preview.jq) in that mode.
# $mode "reference". In: $a a file to keep, $b base, $r last result. Out: $a
# minus what neither of them nor the closed list knows.
include "settings-report";
include "settings-preview";
# A list of rules keeps its strings; anything else takes the value of $ref, or
# leaves.
def without($bad; $ref): reduce ($bad | map(handled) | unique[]) as $k (.;
    if strings_list($k) and (getpath($k) | type) == "array"
    then setpath($k; getpath($k) | map(strings))
    else ($ref | try getpath($k) catch null) as $v
      | if $v == null then delpaths([$k]) else setpath($k; $v) end
    end)
  # Settings of no model left: not a choice of {}.
  | if any($bad[]; .[0] == "modelSettings" and length == 2)
      and .modelSettings == {} then del(.modelSettings) else . end;
# ── the private file ──
def may_keep($k; $v): $k != ["env"]
  and (treatment($k; $v) | IN("guarded", "ordinary"))
  and (secret_kept($k; $v) | not);
# What --keep takes: that, or a waiting plugin or marketplace.
def may_take($k; $v): if plugin($k) then secret_kept($k; $v) | not
  else may_keep($k; $v) end;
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
# A kept value follows the interface; removed there, its entry goes. One that
# may touch a protection follows --keep only (again, below).
def follow($a; $r; $now; $new): reduce kept[] as $k (.;
    ($a | at($k)) as $v
    | if $new or $v == ($r | at($k)) or $v == ($now | at($k))
        or may_touch($k; .keep | at($k); $v) then .
      elif $v == [] then delpaths([["keep"] + $k])
      elif secret_kept($k; $v[0]) then .
      else setpath(["keep"] + $k; $v[0]) end)
  | tidy;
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
          and (may_touch($k; $c.gn.keep | at($k); $c.ga | at($k)) | not)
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
# ── plugins and marketplaces the closed list may not take in ──
# Those of the active file that neither the base nor the private file gives so,
# changed since the last build.
def strange($c): [$c.ga | places[] | . as $k | select(plugin($k))
  | ($c.ga | at($k) | canon) as $v
  | select(($c.b | at($k)) == [] and ($c.r | at($k) | canon) != $v
      and ($c.gp | at($k) | canon) != $v)];
# Those neither the base lists nor the private file holds.
def loose($c): [$c.ga | places[] | . as $k | select(plugin($k)
  and ($c.b | at($k)) == [] and ($c.gp | at($k)) == [])];
# Of those, one the base gave once and retired, or one switched off, waits for
# a decision. A history that was not read may have retired any loose one.
def unlisted($c; $past): strange($c) as $new
  | (if $c.unread then loose($c) - $new else [] end) as $unseen
  | [($new + $unseen)[] as $k
    | ($c.ga | getpath($k)) as $v | (($c.gp | at($k)) == []) as $unheld
    | ($unheld and ($c.unread or any($past[]; at($k) != []))) as $old
    | ($k[0] == "enabledPlugins" and $v == false
        and ($unheld or ($c.new | not))) as $off
    # A null is never carried: Claude Code would load nothing of the file.
    | select(($old or $off) and $v != null and storable($k; [$v])) | $k];
# The private file keeps what it had at these places: nothing is taken in.
def as_before($p; $keys): reduce $keys[] as $k (.; ($p | maybe($k)) as $old
    | if $old != [] then setpath($k; $old[0])
      else delpaths([$k])
        | if .[$k[0]] == {} and ($p | has($k[0]) | not)
          then del(.[$k[0]]) else . end
      end);
# ── kept keys that may touch a protection ──
# Changed or removed in the file since the last build: the kept value stays.
def again($c): [($c.gp | kept)[] as $k
  | ($c.gp.keep | at($k)) as $mine | ($c.ga | at($k)) as $v
  | select(($c.new | not) and may_touch($k; $mine; $v)
      and ($v | canon) != ($c.r | at($k) | canon)
      and ($v | canon) != ($mine | canon))
  | $k];
# ── decisions of this run ──
# A permission is named by its place when its text looks like a secret.
def said_as($n; $seen): if ($n | secret_text | not) then $n | told
  else ($seen | index([$n])) as $i
    | if $i == null then "(name withheld)"
      else "permissions.allow, entry \($i + 1)" end end;
def stop_keeping($n): "\($n) is kept by your decision. To stop keeping it, "
  + "delete it in ~/.claude/settings.personal.json, or remove it from the "
  + "settings file, then build. Nothing written";
# Why the key $n, left out for a wrong type, cannot be kept; else null.
def wrong_keep($n; $a): [$a | misfits[] | select(handled | name == $n)][0]
  | if . == null then null
    elif name == $n then "wrong type, \(expected(.)) expected"
    else "wrong type at \(name | told), \(expected(.)) expected" end;
# A name that is no waiting place: a permission, or nothing known.
def bad_other($op; $n; $c): [$c.a | entries(.; "allow")[]] as $seen
  | said_as($n; $seen) as $called
  | if $op == "drop"
      and (any($c.gn | kept | .[]; name == $n)
        or ($c.gn | allows | index([$n])) != null)
    then stop_keeping($called)
    elif $op == "keep" and wrong_keep($n; $c.a)
    then "cannot keep \($called): \(wrong_keep($n; $c.a)); nothing written"
    elif ($n | is_permission | not)
    then "unknown name: \($called), nothing written"
    elif $op == "keep" then ($n | refusal($c.b | guards)) as $why
      | if $why then "cannot keep \($called): \($why); nothing written"
        else empty end
    elif ($seen | index([$n])) != null then empty
    else "unknown name: \($called), nothing written" end;
def bad_one($op; $n; $c; $waiting): [$waiting[] | select(name == $n)] as $ks
  | ($ks != [] and (($c.ga | allows) - ($c.b | allows) | index([$n])) != null)
    as $both
  | if ($ks | length) > 1 or $both then "ambiguous name: \($n | told) is the "
      + "name of more than one waiting place, nothing written"
    elif $ks == [] then bad_other($op; $n; $c)
    elif $op == "keep"
      and any($ks[]; . as $k | may_take($k; $c.ga | getpath($k)) | not)
    then "cannot keep \($n | told): a secret, or a key of the closed list; "
      + "nothing written"
    else empty end;
def bad_flag($c; $waiting): . as $ops | [$ops[][1]] as $said
  | [($said | group_by(.)[] | select(length > 1)
      | "name given twice: \(.[0] | told), nothing written"),
    ($ops[] | .[0] as $op | bad_one($op; .[1]; $c;
      $waiting + (if $op == "keep" then $c.back else [] end)))][0];
def decided($op; $waiting): [.[] | select(.[0] == $op) | .[1] as $n
  | $waiting[] | select(name == $n)];
# A plugin or a marketplace goes to its own place in the private file.
def keep_now($a; $keys): reduce $keys[] as $k (.;
  setpath(if plugin($k) then $k else ["keep"] + $k end; $a | getpath($k)));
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
# What a build takes out of the private file where a wrong type stood: the
# active file, as it was, with it. It is numbered before the sound backups, so
# that undo does not take it.
def ignored: . as $c
  | [.p | misfits[] as $k
    | select(($c.np | try getpath($k) catch null) != ($c.p | getpath($k)))
    | $k | handled] | unique
  | if . == [] then null
    else reduce .[] as $k ($c.a; . as $now
      | try setpath(if $k[0] == "keep" then $k[1:] else $k end;
          $c.p | getpath($k)) catch $now) end;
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
  odd_hooks(.b; .a), ground_other(.b; .a), removed(.b; .ga; .r; .gn)];
# While the first build waits, the commands say so and no make link is named.
def report($keys; $run): . as $c | ground_of as $ground
  | ((.t | canon) != (.a | canon)) as $moved
  | ($ground != [] or $moved) as $behind
  | ($run.first != "") as $waits
  | (divergences($ground; $keys; $behind; $linked != "false"; $h[0] // [])
    + if $waits
      then [late("settings.json"; "waits for your first build")] else [] end)
    as $d
  | [$d | keep_all($run)] as $all
  | {waiting: ($keys | map(name)), carried: [$keys[] | place_name($c.ga; .)],
    divergences: $d, code: ($d | code),
    head: ($d | head($run; $behind or $waits; $keys != []; {})), $behind,
    said: ($d | head($run; $behind or $waits or $linked != "false";
      $keys != []; plain_kinds)),
    spoken: spoken($keys),
    clean: ($keys == [] and ($moved | not) and ($c.a | leaks($c.b) | not)),
    rows: (mine(.b; .gn; .gp; .a | allows) + [$d[] | row($run)] + $all),
    after: (mine(.b; .gn; .gp; .t | allows)
      + [$d[] | select(.done | not)
        | if has("did") then .what = .did | .choices = [] else . end
        | row($run)]
      + $all)}
  + if $mode != "preview" then {}
    else {preview: preview($keys; $d; $run; $behind; $linked)} end;
# The flags applied, then the result and all that is said about it.
def wants_history: asks_history(.b; .ga; .gn) or strange(.) != []
  or loose(.) != [];
def settle($all): . as $c
  | ($f | decided("keep"; $all + $c.back)) as $yes
  | ($all - $yes - ($f | decided("drop"; $all))) as $keys
  | ($c | left) as $left | ($f | asked($all + $c.back)) as $new_ones
  | .np |= (keep_now($c.ga; $yes) | allow_more($new_ones - ($c.b | allows)))
  | .gn |= (keep_now($c.ga; $yes) | allow_more($new_ones - ($c.b | allows)))
  | .dropped = ($f | decided("drop"; $all))
  | .back -= $yes | .keys = $keys
  | .t = (.gn as $gn | .b | give($gn) | carry($c.ga; $keys))
  | {private: .np, target: .t, $left, odd: ($left != null and ($c | odd)),
    ignored: ignored,
    built: (.b as $b | .t | without_carried($b; $keys)),
    history: wants_history,
    broken: (. as $now | .b | missing($now.t))}
    + report($keys; {at: $self, $first});
# The files read, without their wrong types, and the private file to be.
def taken($past): . as $c | unlisted($c; $past) as $wait
  | .np = (.p | capture($c.b; $c.gp; $c.ga; $c.r; $c.new)
    | as_before($c.gp; $wait)
    | follow($c.ga; $c.r; $c.b | give($c.gp); $c.new))
  | .gn = (.np | without(misfits; {})) | .t = (.gn as $gn | .b | give($gn))
  | .back = again($c) | .wait = $wait;
def build($b; $p; $a; $last; $new): ($p | without($p | misfits; {})) as $gp
  | ($last | without(misfits; {})) as $r
  | ($a | without($a | misfits; $r)) as $ga
  | ($h[0] // []) as $past
  | {$b, $p, $a, $ga, $r, $gp, $new, unread: ($h[0] == false)} | taken($past)
  | . as $c | waits_own($past) + waits_listed($b; $ga; $c.t) + $c.wait
  | . as $all
  | ($f | bad_flag($c; $all)) as $bad
  | if $bad then {$bad, history: ($c | wants_history)}
    else $c | settle($all) end;
# A base with a wrong type builds nothing, whatever would hide it.
def base_wrong($b): $b | wrong_list | if . == "" then null
  else "the base holds a wrong type: \(.), nothing written" end;
if $mode == "reference" then $a[0] | reference($b[0] // {}; $r[0] // {})
else ($p[0] | refused) as $no | base_wrong($b[0]) as $bad
  | if $no != [] then {refused: $no}
    elif $bad then {$bad, history: false}
    else build($b[0]; $p[0]; $a[0]; $r[0]; $new == "true") end end
