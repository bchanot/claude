# Tighten settings.json permissions for rtk (plan rtk-permissions r2).
# a) drop the dead rtk cat|head|tail allows (rtk rewrites them to rtk read)
# b) deny typed rtk git push|merge
# c) deny rtk + */rtk twins of every plain deny whose head keeps an rtk allow
# Run: jq -f tighten.jq settings.json > temp (never typed with a twin inline).

def inner: .[5:-1];                         # Bash(X) -> X
def head:                                   # first word, or "git <sub>"
  (split(" ") | map(select(. != ""))) as $w
  | ($w[0] // "") as $a
  | if $a == "git" then "git " + (($w[1] // "") | rtrimstr("*"))
    else ($a | rtrimstr("*")) end;
def plain: (startswith("rtk") or startswith("*") or startswith("/")) | not;
def addnew($items): . + ($items - .);

["Bash(rtk cat *)","Bash(*/rtk cat *)","Bash(rtk head *)",
 "Bash(*/rtk head *)","Bash(rtk tail *)","Bash(*/rtk tail *)"] as $dead
| ["Bash(rtk git push *)","Bash(*/rtk git push *)",
   "Bash(rtk git merge *)","Bash(*/rtk git merge *)"] as $pm
| .permissions.allow |= (. - $dead)
| ([.permissions.allow[]
    | select(startswith("Bash(rtk "))
    | inner | ltrimstr("rtk ") | head] | unique) as $heads
| .permissions.deny |= addnew($pm)
| .permissions.deny |= addnew(
    [ .[] | select(startswith("Bash(") and endswith(")"))
      | inner as $x
      | select(($x | plain) and (($x | head) as $h
          | ($heads | index($h)) != null
          and ($h != "git push") and ($h != "git merge")))
      | "Bash(rtk \($x))", "Bash(*/rtk \($x))" ])
