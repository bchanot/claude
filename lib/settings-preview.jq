# lib/settings-preview.jq: what a build would do, in plain words. Included by
# settings-build.jq. Input: the files and what they become, as for its report;
# $d the divergences. No value outside the closed list and the rule texts.
# A line is {at, line}: the place it speaks of, so that a place that moves and
# that no line names is said by rest_lines.
include "settings-report";
def word($v): if $v == [] then "not set" else shown($v[0]) end;
def switch($v): if $v == [] then "not set" elif $v[0] == false then "off"
  elif $v[0] != null and ($v[0] | type | IN("boolean", "array") | not)
  then "a value of a wrong type"
  else "on" end;
def lost: "lost from your settings, the backup keeps it";
def title($t): if . == [] then empty else "\($t):", .[].line end;
def rule: if secret_text then "(a rule that looks like a secret, not shown)"
  else printed end;
def line($at; $text): {$at, line: "  \($text)"};
def many($n; $one): "\($n) \($one)\(if $n == 1 then "" else "s" end)";
# Why a place moves: $v there now, $w after, $was in the last result. $mine:
# the private file may have held $v and lost it by hand, which no file tells
# apart from a change of the base.
def why($v; $w; $was; $mine):
  if ($v | canon) != ($was | canon)
  then if $v == [] then "removed by hand, the base puts it back"
    else (if $was == [] then "added" else "changed" end)
      + " by hand, lost, the backup keeps it" end
  elif $v == [] then "comes from the base"
  elif $mine then "changed since the last build, in the base or in your "
    + "private file" + if $w == [] then ": \(lost)" else "" end
  elif $w == [] then "the base retired it: \(lost)"
  else "the base changed it" end;
# No entry of the private file gives the place now ($g), and it could have
# given $v: not what the base keeps for itself, nor a secret.
def could_hold($k; $v; $g): $g == [] and $v != []
  and (.b | held($k; $v) | not) and (secret_value($v[0]) | not);
# ── protections ──
# A rule list of the base: what a build puts in. With no file yet, a count.
def coming($at; $will; $want; $have; $was): ($want - $have) as $come
  | if .a == {} and $come != [] then line($at; "\($will): "
      + "\(many($come | length; "rule")) of the base, none is there yet")
    else $come[] as $r | line($at; if $was | index([$r])
      then "\($will) again: \($r | rule) "
        + "(removed by hand, the base puts it back)"
      else "\($will): \($r | rule) (comes from the base)" end) end;
def going($at; $no; $want; $have; $was): ($have - $want)[] as $r
  | line($at; "\($no): \($r | rule) "
    + if $was | index([$r]) then "(the base retired it)"
      else "(added by hand, lost, the backup keeps it)" end);
def list_lines($s; $will; $no):
  [entries(.a; $s)[] | strings] as $have
  | [entries(.t; $s)[] | strings] as $want
  | [entries(.r; $s)[] | strings] as $was
  | coming("permissions.\($s)"; $will; $want; $have; $was),
    going("permissions.\($s)"; $no; $want; $have; $was);
def allow_lines: [entries(.a; "allow")[] | strings] as $have
  | [.b | allows[]] as $want | [entries(.r; "allow")[] | strings] as $was
  | coming("permissions.allow"; "will be allowed without a check"; $want;
      $have; $was);
def twice: length > (unique | length);
# What a list of rules holds that no line above can name.
def odd_lines($s): "permissions.\($s)" as $at
  | [entries(.a; $s)[]] as $have
  | ([$have[] | select(type != "string")] | length) as $bad
  | (if ($have | map(strings) | twice)
        and ([entries(.t; $s)[]] | twice | not)
      then line($at; "\($at): a rule written more than once will be written "
        + "once") else empty end),
    (if $bad > 0 then line($at; "\($at): \($bad) written there that cannot be "
        + "a rule will be left out, lost, the backup keeps it")
      else empty end);
def hooked($e): map(select(.[0] == $e));
def hook_line($n; $will; $of; $why): if $n == 0 then empty
  else line(.at; "\($will): \(many($n; "hook"))\($of) on \(.on) (\($why))") end;
def event_lines($e; $doc): place_name($doc; ["hooks", $e]) as $at
  | (if $e | secret_text then $at else $e | printed end) as $on
  | (.t | hooks_of | hooked($e)) as $want
  | (.a | hooks_of | hooked($e)) as $have
  | (.r | hooks_of | hooked($e)) as $was
  | ($want - $have) as $come | ($have - $want) as $go
  | {$at, $on}
  | hook_line($come - $was | length; "will run"; " of the base";
      "comes from the base"),
    hook_line(($come | length) - ($come - $was | length);
      "will run again"; " of the base";
      "removed by hand, the base puts it back"),
    hook_line(($go | length) - ($go - $was | length);
      "will no longer run"; ""; "the base retired it"),
    hook_line($go - $was | length; "will no longer run"; "";
      "added by hand, lost, the backup keeps it"),
    (if ($have | twice) and ($want | twice | not) then line($at;
      "\($at): a hook written more than once will be written once")
      else empty end);
def hook_lines: . as $c | ($c.a | hooks_of) as $have
  | ([(($c.t | hooks_of) + $have)[] | .[0]] | unique)[] as $e
  | $c | event_lines($e;
    if any($have[]; .[0] == $e) then $c.a else $c.t end);
# The mode in our own words: its value is never printed.
def mode_says: if . == [] then "you are asked before what no rule allows"
  else (.[0] | if type == "string" then . else "" end) as $m
    | {default: "you are asked before what no rule allows",
       acceptEdits: "file edits go through without asking",
       plan: "sessions start in plan mode and write nothing",
       auto: "the auto mode check judges what no rule allows",
       dontAsk: "what no rule allows is refused",
       bypassPermissions: "everything goes through without any check"}[$m]
      // "a mode this tool does not know" end;
def ground_words($k; $v; $w):
  if $k == ["permissions", "defaultMode"]
  then "now \($v | mode_says); after, \($w | mode_says)"
  elif $k == ["disableAllHooks"]
  then if $w == [true] then "after, no hook runs at all"
    elif $v == [true] then "no hook runs now; after, they run again"
    else "after, as the base says" end
  elif $k == ["autoMode"]
  then "after, the auto mode check follows the instructions of the base only"
  elif $w == [] then "will be removed"
  elif $v == [] then "will be added, from the base"
  else "will take what the base says" end;
# The single places of the base's own ground.
def ground_lines: . as $c
  | (([$c.a, $c.t | .permissions | objects | keys[]] | unique
      - ["deny", "ask", "allow"] | map(["permissions", .]))
    + [["autoMode"], ["disableAllHooks"]])[] as $k
  | ($c.a | at($k)) as $v | ($c.t | at($k)) as $w
  | select(($v | canon) != ($w | canon))
  | place_name(if $w == [] then $c.a else $c.t end; $k) as $at
  | line($at; "\($at): \(ground_words($k; $v; $w)) "
    + "(\(why($v; $w; $c.r | at($k); false)))");
def unchecked: "no longer allowed without a check";
# What the lists, hooks and single places above do not cover.
def other_line($have):
  if .place == "private permissions.allow"
  then if (.text // null) as $t | $have | index([$t])
    then line("permissions.allow"; "\(unchecked): \(.what)")
    else line(.place; "\(.place): \(.what)") end
  elif has("add") then line("permissions.allow"; "\(unchecked): "
    + if .why then "\(.text) (\(.why))" else .what end)
  else line(.place | split(", entry ")[0]; "\(.place): \(.what)") end;
def other_lines($d): [.a | entries(.; "allow")[] | strings | printed] as $have
  | $d[] | select(.kind == "protection" and (.list | not)
      and (has("arg") | not))
  | other_line($have);
def protection_lines($d):
  list_lines("deny"; "will be refused"; "will no longer be refused"),
  list_lines("ask"; "will be asked first"; "will no longer be asked first"),
  allow_lines, odd_lines("deny", "ask", "allow"), hook_lines, ground_lines,
  other_lines($d);
# ── preferences, plugins, marketplaces ──
# Why a personal place moves: the run's own flag, the private file, or why.
def moved_why($k; $v; $w):
  if .dropped | index([$k]) then "you drop it, \(lost)"
  else (.gn | maybe($k)) as $g
    | if $g != [] and ($g == $w or ($g == [null] and $w == []))
        and (.b | held($k; $g) | not)
      then if ($v | canon) == (.r | at($k) | canon)
        then "from your private file"
        elif $v == [] then "removed by hand, your private file puts it back"
        else "changed by hand, lost, the backup keeps it" end
      else why($v; $w; .r | at($k); could_hold($k; $v; $g)) end end;
# A value of a wrong type is not shown, nor a place that holds one.
def worded($k; $v; $bad):
  if any($bad[]; .[:($k | length)] == $k) then "a value of a wrong type"
  else word($v) end;
def preference_lines: . as $c | (.a | misfits) as $bad
  | ([.a, .t, .p, .np | places[] | select(plugin(.) | not)] | unique)[] as $k
  | ($c.a | at($k)) as $v | ($c.t | at($k)) as $w
  | select(($v | canon) != ($w | canon))
  | place_name(if $w == [] then $c.a else $c.t end; $k) as $at
  | line($at; "\($at): \(worded($k; $v; $bad)) now, \(word($w)) after "
    + "(\($c | moved_why($k; $v; $w)))");
def added_plugin($k): $k[0] == "enabledPlugins"
  # One that waits is not added: "To decide" names it.
  and (.keys | index([$k])) == null
  and switch(.t | at($k)) == "on" and switch(.b | at($k)) != "on";
def recorded($k): (.np | maybe($k)) != []
  and (.p | maybe($k)) != (.np | maybe($k));
def plugin_lines: . as $c
  | ([.a, .t | .enabledPlugins | objects | keys[]] | unique)[] as $n
  | ["enabledPlugins", $n] as $k
  | ($c.a | at($k)) as $v | ($c.t | at($k)) as $w
  | ($c | added_plugin($k)) as $added
  | select($v != $w or $added)
  | place_name($c.t; $k) as $at
  | line($at; "\($at): "
    + (if $v == $w then switch($w)
      else "\(switch($v)) now, \(switch($w)) after "
        + "(\($c | moved_why($k; $v; $w)))" end)
    + (if $added then ", added by you: a plugin may carry hooks, not read here"
      else "" end)
    + (if $added and $v == $w and ($c | recorded($k))
      then "; your private file records it from this build on" else "" end));
def market_lines: . as $c
  | ([.a, .t | .extraKnownMarketplaces | objects | keys[]] | unique)[] as $n
  | ["extraKnownMarketplaces", $n] as $k
  | ($c.a | at($k)) as $v | ($c.t | at($k)) as $w
  | select(($v | canon) != ($w | canon))
  | place_name(if $w == [] then $c.a else $c.t end; $k) as $at
  | line($at; "\($at): "
    + (if $w == [] then "will be removed"
      elif $v == [] then "will be added" else "its address will change" end)
    + " (\($c | moved_why($k; $v; $w)))");
# Entries of the private file that move while the active file does not.
def private_line($k): . as $c | ($c.a | at($k)) as $v | ($c.t | at($k)) as $w
  | place_name(if $w == [] then $c.np else $c.t end; $k) as $at
  | (if $k[0] == "enabledPlugins" then switch($w)
    elif market($k) then "as it is" else word($w) end) as $stays
  | line($at; "\($at): "
    + if ($c.np | maybe($k)) != []
      then "stays \($stays); your private file records it from this build on"
      elif $w == [] then "removed in the interface: leaves your private file"
      else "stays \($stays); leaves your private file" end);
def private_lines($plugins): . as $c
  | ([.p, .np | places[] | select(plugin(.) == $plugins)] | unique)[] as $k
  | select(($c.a | at($k) | canon) == ($c.t | at($k) | canon)
      and ($c.p | maybe($k)) != ($c.np | maybe($k)))
  # A new plugin of yours: its own line says it.
  | select($c | (added_plugin($k) and recorded($k)) | not)
  | $c | private_line($k);
def note_lines($d): $d[] | select(.kind == "preference")
  | line(.place; "\(.place): \(.what)");
# ── permissions, kept keys ──
def permission_lines($d): . as $c | [$c.a | entries(.; "allow")[]] as $have
  | ((($c.t | allows) - ($c.b | allows))[] | . as $t
    | line("permissions.allow"; "\(printed): "
      + (if $have | index([$t]) then "stays allowed without a check"
        else "will be allowed without a check" end)
      + if $c.p | allows | index([$t]) then ""
        else ", kept from this build on" end)),
    ($d[] | select(.kind == "update" and .place == "permissions.allow")
      | line(.place; .what));
def kept_line($k): . as $c | treatment($k; $c.gn.keep | getpath($k)) as $h
  | place_name($c.gn.keep; $k) as $at
  | ($c.p.keep // {} | at($k)) as $old
  | line($at; "\($at): kept by your decision, whatever the base says"
    + (if $c.p | kept | index([$k]) then "" else ", from this build on" end)
    + (if $old != [] and $old != ($c.gn.keep | at($k))
      then "; your private file records the new value" else "" end)
    + (if $h == "guarded" then ", may touch a protection" else "" end)
    + (if ($c.a | at($k)) != ($c.t | at($k))
      then "; your kept value comes back" else "" end));
def kept_lines($d): ((.gn | kept)[] as $k | kept_line($k)),
  ($d[] | select(.kind == "update" and .place != "permissions.allow"
      and (.what | startswith("removed in the interface")))
    | line(.place; "\(.place): \(.what)"));
# ── base update, key names only ──
def update_what($k): . as $c | ($c.a | at($k)) as $v | ($c.t | at($k)) as $w
  | ($c.r | at($k)) as $was
  # A kept key leaves no trace once its entry is deleted.
  | ($c | could_hold($k; $v; [])) as $mine
  | if $c.dropped | index([$k])
    then "you drop it: " + (if $w == [] then lost
      else "the base's value comes back, yours is \(lost)" end)
    elif $w == [] then "will be removed (\(why($v; $w; $v; $mine)))"
    elif $v == [] then "will be added (\(why($v; $w; $was; $mine)))"
    else "takes the base's new value (\(why($v; $w; $was; $mine))); the one "
      + "there now stays in the backup" end;
def update_lines($keys; $named): . as $c
  | ((([$c.a, $c.t | own] | add | unique) - $keys - [$c.gn | kept[]])[]) as $k
  | ($c.a | at($k)) as $v | ($c.t | at($k)) as $w
  | select(($v | canon) != ($w | canon))
  | place_name(if $w == [] then $c.a else $c.t end; $k) as $at
  # Removed by hand, the base's env entries and statusLine: said above.
  | select($named | index([$at]) | not)
  | line($at; "\($at): \($c | update_what($k))");
def link_line($linked): if $linked == "false" then empty
  else line("settings.json"; "settings.json: a link to "
    + (if $linked == "shared" then "the shared file" else "another file" end)
    + " today, a real file after") end;
# ── what no line above names ──
def atoms: . as $f | [keys_unsorted[] as $n
  | if ($n | IN("permissions", "hooks", "env", "enabledPlugins",
        "extraKnownMarketplaces")) and ($f[$n] | type) == "object"
    then $f[$n] | keys_unsorted[] | [$n, .] else [$n] end];
def unnamed($named): . as $c
  | [(([$c.a, $c.t | atoms] | add | unique)[]) as $k
    | select(($c.a | at($k) | canon) != ($c.t | at($k) | canon))
    | place_name(if ($c.t | at($k)) == [] then $c.a else $c.t end; $k)
    | select(. as $at | $named | index([$at]) | not)];
def rest_lines($named; $behind): unnamed($named) as $rest
  | if $rest == [] and ($named != [] or ($behind | not)) then empty
    else line("rest"; "rewritten: "
      + (if $rest == [] then "settings.json" else $rest | join(", ") end)
      + " (the backup keeps what is there now)") end;
# ── to decide, and the first line ──
def decide_lines($d; $self):
  ($d[] | select(has("arg")) | "  \(.place): \(.what)", commands($self)),
  ([$d[] | .add | strings] | if . == [] then empty
    else (.[] | "  \(printed): left out unless you keep it") end),
  ($d | keep_all($self));
def left_out($n): if $n == 0 then ""
  else "; \(many($n; "added permission")) "
    + (if $n == 1 then "is left out unless you keep it"
      else "are left out unless you keep them" end) end;
def back_clause: .gn.keep as $doc
  | [.back[] | place_name($doc; .)]
  | if . == [] then ""
    else "; your kept value comes back for \(join(", "))" end;
# A line that names something lost: the first line never denies it above.
def names_loss: any(.prot, .pref, .perm, .plug, .kept, .upd | .[];
  .line | test("lost|left out"));
def first_line($keys; $d; $changes; $loses):
  [.ga as $doc | $keys[] | place_name($doc; .)] as $wait
  | ([$d[] | .add | strings] | length) as $out
  | "settings: preview: a build would go through"
    + (if $changes or $loses then "" else " and change nothing" end)
    + (if $wait != []
      then "; still waiting for your decision: \($wait | join(", "))"
      elif $out > 0 or .back != [] then "; no key waits"
      elif $loses then "; something there now would be lost, see below"
      else "; nothing waits for a decision" end)
    + left_out($out) + back_clause;
def sections($keys; $d; $linked):
  [protection_lines($d)] as $prot
  | [preference_lines, private_lines(false), note_lines($d)] as $pref
  | [permission_lines($d)] as $perm
  | [plugin_lines, market_lines, private_lines(true)] as $plug
  | [kept_lines($d)] as $kept
  | ($prot + $pref + $perm + $plug + $kept | map(.at)) as $named
  | [link_line($linked), update_lines($keys; $named)] as $upd
  | {$prot, $pref, $perm, $plug, $kept, $upd,
     named: ($named + ($upd | map(.at)))};
def preview($keys; $d; $self; $behind; $linked):
  ($behind or $linked != "false" or (.np | canon) != (.p | canon)) as $changes
  | sections($keys; $d; $linked) as $s
  | [first_line($keys; $d; $changes; $s | names_loss),
    ($s.prot | title("Protections")),
    ($s.pref | title("Preferences")),
    ($s.perm | title("Your permissions")),
    ($s.plug | title("Plugins and marketplaces")),
    ($s.kept | title("Kept keys")),
    ($s.upd | title("Base update")),
    ([rest_lines($s.named; $behind)] | title("Other changes")),
    ([decide_lines($d; $self)] | if . == [] then empty
      else "To decide:", .[] end)];
