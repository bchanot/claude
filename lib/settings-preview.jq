# lib/settings-preview.jq: what a build would do, in plain words. Included by
# settings-build.jq. Input: the files and what they become, as for its report;
# $d the divergences. No value outside the closed list and the rule texts.
include "settings-report";
def word($v): if $v == [] then "not set" else shown($v[0]) end;
def switch($v): if $v == [] then "not set" elif $v[0] == false then "off"
  else "on" end;
def lost: "lost from your settings, the backup keeps it";
def title($t): if . == [] then empty else "\($t):", .[] end;
def rule: if secret_text then "(a rule that looks like a secret, not shown)"
  else printed end;
# ── protections ──
# A rule list of the base: what a build puts in. With no file yet, a count.
def coming($s; $in; $want; $have): ($want - $have) as $come
  | if .a == {} and $come != [] then "  \($in): \($come | length) rules of "
      + "the base, none is there yet"
    else $come[] | "  \($in): \(rule) (missing from your settings)" end;
def list_lines($s; $in; $out):
  [entries(.a; $s)[] | strings] as $have
  | [entries(.t; $s)[] | strings] as $want
  | coming($s; $in; $want; $have),
    (($have - $want)[] | "  \($out): \(rule) (not from the base)");
def allow_lines: [entries(.a; "allow")[] | strings] as $have
  | [.b | allows[]] as $want
  | coming("allow"; "will be allowed without a check"; $want; $have);
def hook_lines: . as $c | ($c.t | hooks_of) as $want
  | ($c.a | hooks_of) as $have | ([($want + $have)[] | .[0]] | unique)[] as $e
  | ($want - $have | map(select(.[0] == $e)) | length) as $come
  | ($have - $want | map(select(.[0] == $e)) | length) as $go
  | (if any($have[]; .[0] == $e) then $c.a else $c.t end) as $doc
  | place_name($doc; ["hooks", $e]) as $at
  | (if $come > 0 then "  will run again: \($come) of the base on \($at), "
      + "missing from your settings" else empty end),
    (if $go > 0 then "  will no longer run: \($go) on \($at), not from the base"
      + " (\(lost))" else empty end);
# What the lists and hooks above do not cover.
def other_lines($d): $d[] | select(.kind == "protection" and (.list | not)
    and (has("arg") | not))
  | if has("add") then "  no longer allowed without a check: \(.what)"
    else "  \(.place): \(.what)" + (if .what | startswith("differs")
      then "; the change by hand is lost, the backup keeps it" else "" end)
    end;
def protection_lines($d):
  list_lines("deny"; "will be refused"; "will no longer be refused"),
  list_lines("ask"; "will be asked first"; "will no longer be asked first"),
  allow_lines, hook_lines, other_lines($d);
# ── preferences, permissions, plugins, kept keys ──
def preference_lines($d): . as $c
  | ([.a, .t, .p, .np | places[]
      | select(.[0] != "enabledPlugins" and (market(.) | not))] | unique)[]
    as $k
  | ($c.a | at($k)) as $v | ($c.t | at($k)) as $w
  | place_name(if $w == [] then $c.a else $c.t end; $k) as $name
  | if ($v | canon) != ($w | canon)
    then "  \($name): \(word($v)) now, \(word($w)) after"
      + (if $w == [] then " (\(lost))" else "" end)
    elif ($c.p | maybe($k)) != ($c.np | maybe($k))
    then "  \($name): stays \(word($w)); your private file will record it"
    else empty end;
def permission_lines($d): . as $c | [$c.a | entries(.; "allow")[]] as $have
  | ((($c.t | allows) - ($c.b | allows))[] | . as $t
    | "  \(printed): "
      + (if $have | index([$t]) then "stays allowed without a check"
        else "will be allowed without a check" end)
      + (if $c.p | allows | index([$t]) then ""
        else ", kept from this build on" end)),
    ($d[] | select(.kind == "update" and .place == "permissions.allow")
      | "  \(.what)");
def plugin_lines: . as $c
  | ([.a, .t | .enabledPlugins | objects | keys[]] | unique)[] as $n
  | ["enabledPlugins", $n] as $k
  | ($c.a | at($k)) as $v | ($c.t | at($k)) as $w
  | (switch($w) == "on" and switch($c.b | at($k)) != "on") as $added
  | select($v != $w or $added)
  | "  \(place_name($c.t; $k)): "
    + (if switch($v) == switch($w) then switch($w)
      else "\(switch($v)) now, \(switch($w)) after" end)
    + (if $added then ", added by you: a plugin may carry hooks, not read here"
      else "" end);
def market_lines: . as $c
  | ([.a, .t | .extraKnownMarketplaces | objects | keys[]] | unique)[] as $n
  | ["extraKnownMarketplaces", $n] as $k
  | ($c.a | at($k)) as $v | ($c.t | at($k)) as $w
  | select(($v | canon) != ($w | canon))
  | "  \(place_name(if $w == [] then $c.a else $c.t end; $k)): "
    + (if $w == [] then "will be removed (\(lost))"
      elif $v == [] then "will be added" else "its address changes" end);
def kept_line($k): . as $c | treatment($k; $c.gn.keep | getpath($k)) as $h
  | "  \(place_name($c.gn.keep; $k)): kept by your decision, whatever the base "
    + "says"
    + (if $c.p | kept | index([$k]) then "" else ", from this build on" end)
    + (if $h == "guarded" then ", may touch a protection" else "" end)
    + (if ($c.a | at($k)) != ($c.t | at($k))
      then "; your kept value comes back" else "" end);
def kept_lines($d): ((.gn | kept)[] as $k | kept_line($k)),
  ($d[] | select(.kind == "update" and .place != "permissions.allow"
      and (.what | startswith("removed in the interface")))
    | "  \(.place): \(.what)");
# ── base update, key names only ──
def update_what($k): . as $c | ($c.a | at($k)) as $v | ($c.t | at($k)) as $w
  | if $c.dropped | index([$k])
    then "you drop it: " + (if $w == [] then lost
      else "the base's value comes back, yours is \(lost)" end)
    elif $w == [] then "will be removed: \(lost)"
    elif $v == [] then "will be added, from the base"
    else "takes the base's new value; the one there now stays in the backup"
    end;
def update_lines($keys): . as $c
  | ((([$c.a, $c.t | own] | add | unique) - $keys - [$c.gn | kept[]])[]) as $k
  | ($c.a | at($k)) as $v | ($c.t | at($k)) as $w
  | select(($v | canon) != ($w | canon))
  # Removed by hand, the base's env entries and statusLine: said above.
  | select(($k[0] | IN("env", "statusLine") | not) or $v != []
      or ($c.r | at($k)) == [])
  | "  \(place_name(if $w == [] then $c.a else $c.t end; $k)): "
    + ($c | update_what($k));
# ── to decide, and the first line ──
def decide_lines($d; $self):
  ($d[] | select(has("arg")) | "  \(.place): \(.what)", commands($self)),
  ([$d[] | .add | strings] | if . == [] then empty
    else (.[] | "  \(printed): left out unless you keep it") end),
  ($d | keep_all($self));
def first_line($keys; $d; $changes):
  [.ga as $doc | $keys[] | place_name($doc; .)] as $wait
  | ([$d[] | .add | strings] | length) as $out
  | "settings: preview: a build would go through"
    + (if $changes then "" else " and change nothing" end)
    + (if $wait == [] then "; nothing waits for a decision"
      else "; still waiting for your decision: \($wait | join(", "))" end)
    + (if $out == 0 then ""
      else "; \($out) added permission(s) stay out until you keep them" end);
def preview($keys; $d; $self; $behind; $linked):
  ($behind or $linked or (.np | canon) != (.p | canon)) as $changes
  | [first_line($keys; $d; $changes),
    ([protection_lines($d)] | title("Protections")),
    ([preference_lines($d),
      ($d[] | select(.kind == "preference") | "  \(.place): \(.what)")]
      | title("Preferences")),
    ([permission_lines($d)] | title("Permissions added")),
    ([plugin_lines, market_lines] | title("Plugins added")),
    ([kept_lines($d)] | title("Kept keys")),
    ([(if $linked then "  settings.json: a link to the shared file today, a "
        + "real file after" else empty end), update_lines($keys)]
      | title("Base update")),
    ([decide_lines($d; $self)] | title("To decide"))];
