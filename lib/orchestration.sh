#!/usr/bin/env bash
# orchestration.sh — what skills/orchestrate asks Git and the machine. It
# READS the state file (.claude/tasks/orchestration.md), never writes it.
#
#   orchestration.sh preflight | claim | unclaim | worktrees | check
#   orchestration.sh snapshot <worktree> <lot> | hold <worktree> <lot>
#   orchestration.sh steps [<workflow>] | banner <root>
#
# check prints one gap per line, "<NAME> <lot|MAIN|-> <text>":
#   BAD_STATE NO_BRANCH STARTED MOVED NO_LOCK HELD NO_WORKTREE UNSAVED
#   OFF_BRANCH IN_OPERATION UNPUSHED NOT_MERGED MERGED BASE_MOVED CONFLICT
#   NO_WORKFLOW MISSING_STEP MISSING_CHECK PENDING STALE_PART
#   UNKNOWN_WORKTREE MAIN
#
# The worktree predicates, the push mode and `assemble` are those of
# lib/gitflow.sh, sourced by every verb but banner: banner runs at every
# session start and must cost nothing.

_ORCH_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ORCH_STATE=".claude/tasks/orchestration.md"
ORCH_STATES="available waiting-lot waiting-user preparing running review"
ORCH_STATES="$ORCH_STATES fixing paused ready integrated blocked dropped"

_orch_load() {
  # shellcheck source=lib/gitflow.sh disable=SC1091
  . "$_ORCH_DIR/gitflow.sh"
}

# ── workflow steps ───────────────────────────────────────────────────────────

# A lot id or a workflow name: it becomes a path component.
_orch_name() {
  case "$1" in ''|.|..|*[!A-Za-z0-9._-]*) return 1 ;; esac
}

_orch_skills() { echo "${ORCH_SKILLS:-$_ORCH_DIR/../skills}"; }

# _orch_headings <SKILL.md> → id, tab, title of each step heading outside
# fences. A repeated id is numbered: one ledger line never settles two steps.
# A fence closes on its own character, at least as many, with nothing after.
# rc 4 when one is left open, holds a step heading, or meets a marker that
# could have closed it but names a language: a later block's closing line ends
# a forgotten one, and the steps between would go unseen.
_orch_headings() {
  awk '
    { mark = $0; sub(/^[ \t]+/, "", mark); sub(/[ \t\r]+$/, "", mark)
      n = match(mark, /^(````*|~~~~*)/) ? RLENGTH : 0
      head = ($0 ~ /^(##|###|####)[ \t]+[Ss][Tt][Ee][Pp][ \t]/) }
    open != "" {
      if (head) lost = 1
      if (index(mark, open) == 1) {
        if (n == length(mark)) open = ""
        else if (substr(mark, n + 1) ~ /^[ \t]*[A-Za-z]/) lost = 1 }
      next }
    n { open = substr(mark, 1, n); next }
    !head { next }
    { rest = $0; sub(/\r$/, "", rest); gsub(/\t/, " ", rest)
      sub(/^#+ +[^ ]+ +/, "", rest); id = "?"
      if (match(rest, /^[A-Za-z0-9]+([.-][A-Za-z0-9]+)*/)) {
        word = substr(rest, 1, RLENGTH)
        if (word ~ /^([0-9]|[A-Za-z][0-9]*$)/) {
          id = word; rest = substr(rest, RLENGTH + 1) } }
      sub(/^ +/, "", rest); sub(/^(—|–|-|:|\.|\)) */, "", rest)
      sub(/ +$/, "", rest)
      if (seen[id]++) id = id "#" seen[id]
      print id "\t" rest }
    END { if (open != "" || lost) exit 4 }
  ' "$1"
}

# _orch_treated <workflow> <table>, headings on stdin. A row holds a whole
# title and applies to the one step with exactly that title, whatever its
# number; two steps with that title: to none. Without a row, a step is `moved`
# when its id is in one or its title starts like one, else `kept`.
_orch_treated() {
  W="$1" awk '
    FILENAME == ARGV[1] {
      if (split($0, c, "|") > 3) {
        gsub(/^[ \t]+|[ \t]+$/, "", c[2]); gsub(/ /, "", c[3])
        key = c[2]; sub(/[ \t].*/, "", key); used[key] = 1
        text = substr(c[2], length(key) + 1); sub(/^[ \t]+/, "", text)
        if (index(key, ENVIRON["W"] "/") == 1 && text != "")
          how[text] = c[3] }
      next }
    { split($0, h, "\t"); id[++n] = ENVIRON["W"] "/" h[1]; title[n] = h[2]
      times[h[2]]++ }
    END {
      for (i = 1; i <= n; i++) {
        t = title[i]; as = (id[i] in used) ? "moved" : "kept"
        for (text in how) if (index(t, text) == 1) as = "moved"
        if (t in how && times[t] == 1) as = how[t]
        print id[i] "\t" t "\t" as } }
  ' "$2" -
}

# _orch_steps_of <workflow> → "workflow/id", title, treatment; tab separated.
# rc 3 no such skill, rc 4 no step heading, rc 5 a code block not closed or
# holding a step heading.
_orch_steps_of() {
  local skills heads table rc=0
  skills="$(_orch_skills)"
  _orch_name "$1" && [ -f "$skills/$1/SKILL.md" ] || return 3
  heads="$(_orch_headings "$skills/$1/SKILL.md")" || rc=$?
  [ "$rc" -ne 4 ] || return 5
  [ -n "$heads" ] || return 4
  table="$skills/orchestrate/references/steps.md"
  [ -f "$table" ] || table=/dev/null
  _orch_treated "$1" "$table" <<<"$heads"
}

orch_steps() {                  # [<workflow>]
  local wf rc=0
  if [ $# -eq 0 ]; then
    for wf in feat bugfix hotfix ship-feature; do
      orch_steps "$wf" || return
    done
    return 0
  fi
  _orch_steps_of "$1" || rc=$?
  case "$rc" in
    3) echo "orchestration: unknown workflow: $1" >&2 ;;
    4) echo "orchestration: no STEP heading in workflow $1" >&2 ;;
    5) echo "orchestration: a code block is not closed, or holds a STEP" \
         "heading, in workflow $1" >&2
       rc=4 ;;
  esac
  return "$rc"
}

# ── repo and state file ──────────────────────────────────────────────────────

_orch_common() {
  git rev-parse --path-format=absolute --git-common-dir 2>/dev/null
}

# _orch_main_root [dir] → the main worktree, from any worktree of the repo
_orch_main_root() {
  local common
  common="$(git -C "${1:-.}" rev-parse --path-format=absolute \
              --git-common-dir 2>/dev/null)" || return 1
  case "$common" in
    */.git) echo "${common%/.git}" ;;
    *) git -C "${1:-.}" rev-parse --show-toplevel 2>/dev/null ;;
  esac
}

# _orch_rows <state file> → one line per lot, tab separated: lot state after
# branch start commit worktree agent workflow checks. rc 4 unreadable table.
# The last two may be missing: the gaps then name the lot, not the table.
_orch_rows() {
  local want="lot state after branch start commit worktree agent"
  awk -v want="$want workflow checks" '
    BEGIN { nw = split(want, w, " ") }
    /^## / { on = ($0 ~ /^## LOTS[ \t\r]*$/); next }
    !on || !/^\|/ { next }
    /^\|[-: |\t\r]*$/ { next }
    { line = $0; gsub(/[\t\r]/, " ", line); sub(/^\|/, "", line)
      sub(/\|[ ]*$/, "", line); n = split(line, c, "|")
      for (i = 1; i <= n; i++) gsub(/^ +| +$/, "", c[i]) }
    !head { head = n
      for (i = 1; i <= n; i++) col[c[i]] = i
      for (i = 1; i <= nw - 2; i++) if (!(w[i] in col)) bad = 1
      next }
    { if (n != head) { bad = 1; next }
      if (c[col["lot"]] !~ /^[A-Za-z0-9._-]+$/) { bad = 1; next }
      out = ""
      for (i = 1; i <= nw; i++) {
        v = (w[i] in col) ? c[col[w[i]]] : ""; if (v == "") v = "-"
        out = out (i > 1 ? "\t" : "") v }
      print out }
    END { if (bad || !head) exit 4 }
  ' "$1"
}

# _orch_trees → path, branch or `detached`, head of every LINKED worktree
_orch_trees() {
  git worktree list --porcelain | awk '
    /^worktree / { p = substr($0, 10); h = "-"; b = "detached"; n++ }
    /^HEAD / { h = $2 }
    /^branch / { b = substr($0, 8); sub("^refs/heads/", "", b) }
    /^$/ { if (n > 1) print p "\t" b "\t" h }'
}

_orch_real() { (CDPATH='' cd -- "$1" 2>/dev/null && pwd -P); }

# _orch_lot_of <rows> <path> <branch> → the lot naming that worktree, by the
# worktree column first, then by branch; `-` when none does
_orch_lot_of() {
  P="$2" B="$3" awk -F '\t' '
    $7 == ENVIRON["P"] && !t { t = $1 }
    $4 == ENVIRON["B"] && !b { b = $1 }
    END { print (t ? t : (b ? b : "-")) }' <<<"$1"
}

# _orch_lot_tree <row> → the lot's linked worktree. A recorded path that is
# not one gives nothing: falling back on the branch would hide the gap.
_orch_lot_tree() {
  local a key col=1 want
  IFS=$'\t' read -r -a a <<<"$1"
  key="${a[6]}"
  if [ "$key" != - ]; then key="$(_orch_real "$key")"
  else key="${a[3]}"; col=2; fi
  [ -n "$key" ] && [ "$key" != - ] || return 0
  want="$(_orch_trees | K="$key" awk -F '\t' -v c="$col" \
            '$c == ENVIRON["K"] { print $1; exit }')"
  [ ! -d "$want" ] || echo "$want"
}

# A submodule or nested repository ships its own files, and the parent calls
# them untracked. The deepest folder of the state file must be the checkout's.
_orch_foreign() {               # <main root>
  local dir="$1/.claude/tasks" top
  [ -d "$dir" ] || dir="$1/.claude"
  [ -d "$dir" ] || return 1
  top="$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null)" || return 0
  [ "$(_orch_real "$top")" != "$(_orch_real "$1")" ]
}

# A state file that a clone can ship arrives with its approvals. Prints why
# it is not read; rc 1 when it can be. Only "no such path" clears it.
_orch_refused() {               # <main root>
  local part rc=0
  for part in .claude .claude/tasks "$ORCH_STATE"; do
    [ ! -L "$1/$part" ] \
      || { echo "reached through a symbolic link"; return 0; }
  done
  ! _orch_foreign "$1" || { echo "belongs to another repository"; return 0; }
  git -C "$1" ls-files --error-unmatch -- ":(icase,top)$ORCH_STATE" \
    >/dev/null 2>&1 || rc=$?
  case "$rc" in
    1) return 1 ;;
    0) echo "tracked by git" ;;
    *) echo "its tracking cannot be read" ;;
  esac
}

_orch_commit() {
  [ "$1" != - ] || return 0
  git rev-parse -q --verify --end-of-options "$1^{commit}" 2>/dev/null
}

_orch_tip() {
  [ "$1" != - ] || return 0
  git rev-parse -q --verify "refs/heads/$1^{commit}" 2>/dev/null
}

_orch_short() { git rev-parse --short "$1" 2>/dev/null; }

_orch_in_develop() {
  git merge-base --is-ancestor "$1" "refs/heads/$GITFLOW_DEVELOP" 2>/dev/null
}

# `finish` merges with --no-ff: a tip on this line never held work.
_orch_on_develop_line() {       # <full sha>
  git rev-list --first-parent "refs/heads/$GITFLOW_DEVELOP" 2>/dev/null \
    | awk -v s="$1" '$0 == s { f = 1 } END { exit !f }'
}

# ── check ────────────────────────────────────────────────────────────────────

_orch_gap() { printf '%s %s %s\n' "$1" "$2" "$3"; }

_orch_gaps_branch() {
  local a tip
  IFS=$'\t' read -r -a a <<<"$1"
  tip="$(_orch_tip "${a[3]}")"
  if [ -z "$tip" ]; then
    case "${a[1]}" in
      running|review|fixing|paused|ready) ;;
      # start is taken before a dispatch: only commit, worktree and agent
      # say one happened
      waiting-user|blocked)
        [ "${a[5]}${a[6]}${a[7]}" != --- ] || return 0 ;;
      *) return 0 ;;
    esac
    _orch_gap NO_BRANCH "${a[0]}" "no local branch ${a[3]}"
    return 0
  fi
  case "${a[1]}" in
    integrated|dropped) return 0 ;;
    available|waiting-lot|preparing)  # died between dispatch and write
      _orch_in_develop "$tip" || _orch_gap STARTED "${a[0]}" \
        "${a[3]} already holds work, state says ${a[1]}" ;;
  esac
  [ "${a[5]}" != - ] && [ "$(_orch_commit "${a[5]}")" != "$tip" ] || return 0
  _orch_gap MOVED "${a[0]}" \
    "recorded ${a[5]}, tip is $(_orch_short "$tip"): checks are stale"
}

# _orch_unsaved_text <worktree> → "n modified, m untracked", or nothing
_orch_unsaved_text() {
  local hidden out
  hidden="$(_gitflow_wt_changed "$1")"
  [ -n "$hidden" ] || return 0
  out="$(git -C "$1" status --porcelain --untracked-files=all \
           --ignore-submodules=none 2>/dev/null)"
  [ -n "$out" ] || { printf '%s\n' "$hidden" | tr '\n' ' '; return 0; }
  printf '%s\n' "$out" | awk '/^\?\?/ { u++; next } { m++ }
    END { printf "%d modified, %d untracked\n", m, u }'
}

_orch_gaps_lock() {             # <row> <worktree or nothing>
  local a lock="no worktree"
  IFS=$'\t' read -r -a a <<<"$1"
  case "${a[1]}" in running|fixing) ;; *) return 0 ;; esac
  [ -z "$2" ] || lock="lock: $(_gitflow_wt_lock "$2")"
  case "$lock" in
    "lock: live") return 0 ;;
    "lock: ours")
      _orch_gap HELD "${a[0]}" "held by the orchestrator, nothing shows an \
agent works there: ask the harness"
      return 0 ;;
  esac
  _orch_gap NO_LOCK "${a[0]}" \
    "no live agent lock ($lock): ask the harness before reassigning"
}

# What a worktree holds past the branch reaches no merge, in any open state.
# While an agent works, a detached or switched one also takes its next commit
# elsewhere.
_orch_gaps_off() {              # <row> <worktree>
  local a on tip head
  IFS=$'\t' read -r -a a <<<"$1"
  case "${a[1]}" in integrated|dropped) return 0 ;; esac
  tip="$(_orch_tip "${a[3]}")"
  [ -n "$tip" ] || return 0
  on="$(git -C "$2" symbolic-ref -q --short HEAD || echo detached)"
  head="$(git -C "$2" rev-parse -q --verify HEAD)"
  if [ -n "$head" ] && ! git merge-base --is-ancestor "$head" "$tip"; then
    _orch_gap OFF_BRANCH "${a[0]}" "its worktree is on $on at\
 $(_orch_short "$head"), which ${a[3]} does not contain"
    return 0
  fi
  case "${a[1]}" in running|fixing|paused) ;; *) return 0 ;; esac
  [ "$on" = "${a[3]}" ] || _orch_gap OFF_BRANCH "${a[0]}" \
    "its worktree is on $on, not ${a[3]}"
}

_orch_gaps_tree() {
  local a wt text
  IFS=$'\t' read -r -a a <<<"$1"
  wt="$(_orch_lot_tree "$1")"
  _orch_gaps_lock "$1" "$wt"
  if [ -z "$wt" ]; then
    case "${a[1]}:${a[6]}" in integrated:*|dropped:*|*:-) return 0 ;; esac
    _orch_gap NO_WORKTREE "${a[0]}" "${a[6]} is not a worktree"
    return 0
  fi
  _orch_gaps_off "$1" "$wt"
  text="$(_orch_unsaved_text "$wt")"
  [ -z "$text" ] || _orch_gap UNSAVED "${a[0]}" "$text"
  text="$(_gitflow_wt_operation "$wt" | tr '\n' ' ')"
  [ -z "$text" ] || _orch_gap IN_OPERATION "${a[0]}" "${text% }"
}

# The unpushed test for a branch no worktree holds: the predicate needs one.
_orch_branch_unpushed() {
  local n
  _gitflow_push_off && return 0
  git remote get-url origin >/dev/null 2>&1 || return 0
  n="$(git rev-list --count "refs/heads/$1" --not --remotes=origin --)" \
    || return 0
  [ "$n" -eq 0 ] || echo "$n commit(s) of $1 not on origin"
}

_orch_gaps_pushed() {
  local a wt text
  IFS=$'\t' read -r -a a <<<"$1"
  case "${a[1]}" in integrated|dropped) return 0 ;; esac
  [ -n "$(_orch_tip "${a[3]}")" ] || return 0
  wt="$(_orch_lot_tree "$1")"
  if [ -n "$wt" ] &&
     [ "$(git -C "$wt" symbolic-ref -q --short HEAD)" = "${a[3]}" ]; then
    text="$(_gitflow_wt_unpushed "$wt")"
  else
    text="$(_orch_branch_unpushed "${a[3]}")"
  fi
  [ -z "$text" ] || _orch_gap UNPUSHED "${a[0]}" "$text"
}

_orch_gaps_integrated() {
  local a ref
  IFS=$'\t' read -r -a a <<<"$1"
  ref="$(_orch_commit "${a[5]}")"
  [ -n "$ref" ] || ref="$(_orch_tip "${a[3]}")"
  if [ -z "$ref" ]; then
    _orch_gap NOT_MERGED "${a[0]}" "no commit to verify"
  elif ! _orch_in_develop "$ref"; then
    _orch_gap NOT_MERGED "${a[0]}" \
      "$(_orch_short "$ref") is not in $GITFLOW_DEVELOP"
  fi
}

# A lot still at its start commit is empty, not merged.
_orch_gaps_merged() {
  local a ref start
  IFS=$'\t' read -r -a a <<<"$1"
  ref="$(_orch_tip "${a[3]}")"
  [ -n "$ref" ] || ref="$(_orch_commit "${a[5]}")"
  start="$(_orch_commit "${a[4]}")"
  [ -n "$ref" ] && [ -n "$start" ] && [ "$ref" != "$start" ] || return 0
  _orch_in_develop "$ref" || return 0
  ! _orch_on_develop_line "$ref" || return 0
  _orch_gap MERGED "${a[0]}" \
    "$(_orch_short "$ref") is in $GITFLOW_DEVELOP, state says ${a[1]}"
}

# _orch_overlap <base> <tip> → files changed on develop AND by the branch
_orch_overlap() {
  awk 'NR == FNR { seen[$0] = 1; next }
       ($0 in seen) { n++; if (n <= 5) s = s (n > 1 ? ", " : "") $0 }
       END { if (n > 5) s = s " (+" (n - 5) " more)"; if (n) print s }' \
    <(git -c core.quotePath=false diff --name-only --no-renames \
        "$1" "refs/heads/$GITFLOW_DEVELOP") \
    <(git -c core.quotePath=false diff --name-only --no-renames "$1" "$2")
}

_orch_gaps_base() {
  local a tip base files
  IFS=$'\t' read -r -a a <<<"$1"
  case "${a[1]}" in integrated|dropped) return 0 ;; esac
  tip="$(_orch_tip "${a[3]}")"
  [ -n "$tip" ] && ! _orch_in_develop "$tip" || return 0
  base="$(git merge-base "refs/heads/$GITFLOW_DEVELOP" "$tip")" || return 0
  [ "$base" != "$(git rev-parse "refs/heads/$GITFLOW_DEVELOP")" ] || return 0
  files="$(_orch_overlap "$base" "$tip")"
  [ -z "$files" ] || _orch_gap BASE_MOVED "${a[0]}" "$files"
  gitflow_assemble "${a[3]}" >/dev/null 2>&1
  [ $? -ne 4 ] || _orch_gap CONFLICT "${a[0]}" \
    "${a[3]} does not merge into $GITFLOW_DEVELOP"
}

_orch_gaps_lot() {
  local a
  IFS=$'\t' read -r -a a <<<"$1"
  case " $ORCH_STATES " in
    *" ${a[1]} "*) ;;
    *) _orch_gap BAD_STATE "${a[0]}" "unknown state"; return 0 ;;
  esac
  _orch_gaps_branch "$1"
  _orch_gaps_tree "$1"
  _orch_gaps_pushed "$1"
  if [ "${a[1]}" = integrated ]; then _orch_gaps_integrated "$1"
  else _orch_gaps_merged "$1"; fi
  _orch_gaps_base "$1"
}

# ── check: workflow, ledger, verdicts ────────────────────────────────────────

# _orch_ledger <state file> → lot, tab, the rest of its line; one line per
# entry of ## STEPS, file order.
_orch_ledger() {
  awk '
    /^## / { on = ($0 ~ /^## STEPS[ \t\r]*$/); next }
    on && /^- / { sub(/\r$/, ""); gsub(/\t/, " "); sub(/^- +/, "")
      lot = $0; sub(/ .*/, "", lot); sub(/^[^ ]+ +/, "")
      print lot "\t" $0 }
  ' "$1"
}

# _orch_unsettled <gap> <lot> <ledger> <steps> <marks> → a gap for each live
# step whose last line lacks one of <marks> or its text. A line is a step's
# when it starts with its id and WHOLE title: a renumbered or reworded step
# inherits no proof. `central` settles only a step whose treatment is central.
_orch_unsettled() {
  G="$1" L="$2" M=" $5 " awk -F '\t' '
    FILENAME == ARGV[1] { if ($1 == ENVIRON["L"]) line[++n] = $2; next }
    { pre = $1 ($2 == "" ? "" : " " $2) ":"; m = other = hint = ""; hit = 0
      for (i = 1; i <= n; i++) {
        s = line[i]
        if (s == pre || index(s, pre " ") == 1) { hit = 1
          m = (split(substr(s, length(pre) + 1), w, " ") > 1) ? w[1] : "" }
        else if ((index(s, $1 " ") == 1 || index(s, $1 ":") == 1) &&
            (match(s, /: +(open|done|skipped|central)( |$)/) ||
             match(s, /:( |$)/))) {
          other = substr(s, length($1) + 1, RSTART - length($1) - 1)
          sub(/^ +/, "", other); if (other == "") other = "nothing" } }
      if (!hit && other != "") hint = " (its ledger line names: " other ")" }
    !index(ENVIRON["M"], " " m " ") || (m == "central" && $3 != m) {
      print ENVIRON["G"] " " ENVIRON["L"] " " $1 " " $2 hint }
  ' <(printf '%s\n' "$3") <(printf '%s\n' "$4")
}

# _orch_gates <SKILL.md> → the check name of every `GATE <n>` stated by the
# workflow, or by the shared gate loop when the workflow names it
_orch_gates() {
  local files loop
  files=("$1")
  loop="$(_orch_skills)/../lib/verify-secure-loop.md"
  ! grep -qF verify-secure-loop.md "$1" || [ ! -f "$loop" ] \
    || files+=("$loop")
  # GATE is a word of its own: INVESTIGATE 3 and DELEGATE 4 are none
  grep -ohE '(^|[^A-Za-z])GATE [0-9]+(\.[0-9]+)?[A-Za-z]?' "${files[@]}" \
    | sed 's/.*GATE //; s/^0$/gate0/; s/^1$/verifier/; s/^2$/security/
           s/^[0-9]/gate&/'
}

# The verdicts a workflow asks for, told by the gate numbers and words of its
# live text.
_orch_needed_checks() {         # <SKILL.md>
  local pair
  { _orch_gates "$1"
    for pair in 'security:security-auditor' \
        'review:requesting-code-review' 'smoke:SMOKE'; do
      ! grep -qE "${pair#*:}" "$1" || echo "${pair%%:*}"
    done; } | awk '!seen[$0]++'
}

# The review is rerun only when it was red: an earlier commit still counts.
_orch_on_tip() {                # <name> <short sha> <tip>
  case "$2" in *[!0-9a-f]*) return 1 ;; esac
  [ "${#2}" -ge 7 ] || return 1
  case "$3" in "$2"*) return 0 ;; esac
  [ "$1" = review ] && git merge-base --is-ancestor "$2" "$3" 2>/dev/null
}

# _orch_verdict <name> <checks cell> <tip> → why the check does not count,
# nothing when it does
_orch_verdict() {
  local entry list why=absent
  IFS=', ' read -r -a list <<<"$2"
  for entry in ${list[@]+"${list[@]}"}; do
    case "$entry" in
      "$1":ok@*) ;;
      "$1":*) why="not ok"; continue ;;
      *) continue ;;
    esac
    ! _orch_on_tip "$1" "${entry#*@}" "$3" || return 0
    why="not on the tip"
  done
  echo "$why"
}

_orch_missing_checks() {        # <lot> <workflow> <checks cell> <branch>
  local tip name why
  tip="$(_orch_tip "$4")"
  [ -n "$tip" ] || return 0
  for name in $(_orch_needed_checks "$(_orch_skills)/$2/SKILL.md"); do
    why="$(_orch_verdict "$name" "$3" "$tip")"
    [ -z "$why" ] || _orch_gap MISSING_CHECK "$1" "$name: $why"
  done
}

_orch_row() {                   # <rows> <lot>
  L="$2" awk -F '\t' '$1 == ENVIRON["L"] { print; exit }' <<<"$1"
}

# A part past its parent's shared step must be in the parent's branch.
_orch_stale_part() {            # <part row> <parent row> <ledger>
  local a p ref ptip
  IFS=$'\t' read -r -a a <<<"$1"
  IFS=$'\t' read -r -a p <<<"$2"
  L="${p[0]}" K="${p[8]}/${a[8]##*/}" awk -F '\t' '
    $1 == ENVIRON["L"] && (index($2, ENVIRON["K"] " ") == 1 ||
        index($2, ENVIRON["K"] ":") == 1) { d = 0
      if (match($2, /: +(open|done|skipped|central)( |$)/))
        d = substr($2, RSTART, RLENGTH) ~ /done/ }
    END { exit !d }' <<<"$3" || return 0
  ptip="$(_orch_tip "${p[3]}")"
  ref="$(_orch_tip "${a[3]}")"
  [ -n "$ref" ] || ref="$(_orch_commit "${a[5]}")"
  [ -n "$ptip" ] && [ -n "$ref" ] || return 0
  git merge-base --is-ancestor "$ref" "$ptip" 2>/dev/null \
    || _orch_gap STALE_PART "${p[0]}" \
         "${a[0]}: $(_orch_short "$ref") is not in ${p[3]}"
}

# A part has no gate of its own: only its parent is judged.
_orch_gaps_part() {             # <row> <rows> <ledger>
  local a parent prow
  IFS=$'\t' read -r -a a <<<"$1"
  parent="${a[8]%%/*}"
  prow="$(_orch_row "$2" "$parent")"
  if [ -z "$prow" ]; then
    _orch_gap NO_WORKFLOW "${a[0]}" "part of $parent, which is no lot"
    return 0
  fi
  case "$(cut -f2 <<<"$prow")" in integrated|dropped) return 0 ;; esac
  _orch_stale_part "$1" "$prow" "$3"
}

_orch_gaps_flow() {             # <row> <rows> <ledger>
  local a steps
  IFS=$'\t' read -r -a a <<<"$1"
  [ "${a[1]}" != dropped ] || return 0
  case "${a[8]}" in */*) _orch_gaps_part "$1" "$2" "$3"; return 0 ;; esac
  steps="$(_orch_steps_of "${a[8]}")" || {
    _orch_gap NO_WORKFLOW "${a[0]}" "no skill with steps: ${a[8]}"
    return 0
  }
  case "${a[1]}" in
    ready)
      _orch_unsettled MISSING_STEP "${a[0]}" "$3" "$steps" \
        "done skipped central"
      _orch_missing_checks "${a[0]}" "${a[8]}" "${a[9]}" "${a[3]}" ;;
    integrated)
      _orch_unsettled PENDING "${a[0]}" "$3" "$steps" "done skipped" ;;
  esac
}

_orch_gaps_unknown() {          # <rows>
  local path br head
  while IFS=$'\t' read -r path br head; do
    case "$br" in feature/*|bugfix/*|release/*|hotfix/*|chore/*) ;;
      *) continue ;;
    esac
    [ "$(_orch_lot_of "$1" "$path" "$br")" = - ] || continue
    _orch_gap UNKNOWN_WORKTREE - "$path on $br, no lot names it"
  done < <(_orch_trees)
}

# Changed paths of a checkout, the orchestrator's own folders aside.
_orch_changes() {
  git -C "$1" -c core.quotePath=false status --porcelain \
      --untracked-files=all 2>/dev/null \
    | sed 's/^...//; s/^"//; s/"$//' \
    | grep -vE '^\.claude/(tasks|worktrees)/'
}

_orch_gaps_main() {             # <main root>
  local br n op
  op="$(_gitflow_wt_operation "$1" | tr '\n' ' ')"
  [ -z "$op" ] || _orch_gap IN_OPERATION MAIN "${op% }"
  br="$(git -C "$1" symbolic-ref -q --short HEAD || echo detached)"
  [ "$br" = "$GITFLOW_DEVELOP" ] \
    || _orch_gap MAIN - "on $br, not $GITFLOW_DEVELOP"
  n="$(_orch_changes "$1" | grep -c .)"
  [ "$n" -eq 0 ] || _orch_gap MAIN - "$n changed file(s) in the main checkout"
}

_orch_gaps() {                  # <main root> <rows>
  local row ledger
  ledger="$(_orch_ledger "$1/$ORCH_STATE")"
  while IFS= read -r row; do
    [ -n "$row" ] || continue
    _orch_gaps_lot "$row"
    _orch_gaps_flow "$row" "$2" "$ledger"
  done <<<"$2"
  _orch_gaps_unknown "$2"
  _orch_gaps_main "$1"
}

orch_check() {
  local main rows out why
  main="$(_orch_main_root)" && [ -f "$main/$ORCH_STATE" ] \
    || { echo "orchestration: no state file" >&2; return 3; }
  ! why="$(_orch_refused "$main")" || {
    echo "orchestration: state file $why: it must stay local" >&2
    return 4
  }
  rows="$(_orch_rows "$main/$ORCH_STATE")" \
    || { echo "orchestration: unreadable LOTS table" >&2; return 4; }
  out="$(_orch_gaps "$main" "$rows")"
  [ -n "$out" ] || return 0
  printf '%s\n' "$out"
  return 2
}

# ── worktrees ────────────────────────────────────────────────────────────────

orch_worktrees() {
  local main rows="" path br head
  main="$(_orch_main_root)" \
    || { echo "orchestration: not a git repository" >&2; return 2; }
  [ ! -f "$main/$ORCH_STATE" ] \
    || rows="$(_orch_rows "$main/$ORCH_STATE")" || rows=""
  while IFS=$'\t' read -r path br head; do
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$path" "$br" "$(_orch_short "$head")" \
      "$(_gitflow_wt_lock "$path")" "$(_orch_dirty_count "$path")" \
      "$(_orch_lot_of "$rows" "$path" "$br")"
  done < <(_orch_trees)
}

_orch_dirty_count() {
  local out
  out="$(git -C "$1" status --porcelain --untracked-files=all 2>/dev/null)" \
    || { echo -; return 0; }
  printf '%s' "$out" | awk 'END { print NR }'
}

# ── claim ────────────────────────────────────────────────────────────────────

# TZ and locale pinned: two sessions must read the same text for one process.
_orch_identity_ps() {
  local s
  s="$(TZ=UTC LC_ALL=C ps -o lstart= -p "$1" 2>/dev/null)"
  [ -z "$s" ] || echo "lstart:$s"
}

# _orch_identity <pid> → what tells this process from a later one with the
# same pid; nothing when it does not run
_orch_identity() {
  local t=""
  if [ -r "/proc/$1/stat" ]; then
    t="$(sed 's/.*) //' "/proc/$1/stat" 2>/dev/null | awk '{ print $20 }')"
  fi
  if [ -n "$t" ]; then echo "ticks:$t"; else _orch_identity_ps "$1"; fi
}

# _orch_owner_pid → $CLAUDE_PID, else the nearest ancestor named claude
_orch_owner_pid() {
  local pid=$$ name
  [ -z "${CLAUDE_PID:-}" ] || { echo "$CLAUDE_PID"; return 0; }
  while :; do
    pid="$(ps -o ppid= -p "$pid" 2>/dev/null | tr -d ' ')"
    case "$pid" in ''|*[!0-9]*|0|1) return 1 ;; esac
    name="$(ps -o comm= -p "$pid" 2>/dev/null)"
    [ "${name##*/}" != claude ] || { echo "$pid"; return 0; }
  done
}

_orch_me() {                    # → "<pid> <identity>"
  local pid id
  pid="$(_orch_owner_pid)" || return 1
  case "$pid" in ''|*[!0-9]*) return 1 ;; esac
  id="$(_orch_identity "$pid")"
  [ -n "$id" ] || return 1
  echo "$pid $id"
}

_orch_field() { sed -n "s/^$2=//p" <<<"$1"; }

# _orch_lock_state <record> <me> → mine | live | dead | held (unreadable, or
# another machine's: its pid means nothing here)
_orch_lock_state() {
  local pid id host
  pid="$(_orch_field "$1" pid)"
  id="$(_orch_field "$1" identity)"
  host="$(_orch_field "$1" host)"
  case "$pid" in ''|*[!0-9]*) echo held; return 0 ;; esac
  [ -n "$id" ] || { echo held; return 0; }
  [ -z "$host" ] || [ "$host" = "$(uname -n)" ] || { echo held; return 0; }
  [ "$pid $id" != "$2" ] || { echo mine; return 0; }
  if [ "$(_orch_identity "$pid")" = "$id" ]; then echo live
  else echo dead; fi
}

_orch_held() {                  # <record> <lock path>
  local pid host
  pid="$(_orch_field "$1" pid)"
  host="$(_orch_field "$1" host)"
  if [ -z "$pid" ]; then
    echo "claim held: unreadable record $2" >&2
  elif [ -n "$host" ] && [ "$host" != "$(uname -n)" ]; then
    echo "claim held by pid $pid on host $host since\
 $(_orch_field "$1" date): remove $2 once that machine is gone" >&2
  else
    echo "claim held by pid $pid since $(_orch_field "$1" date)" >&2
  fi
  return 3
}

# _orch_lock_retire <lock> <record judged> → remove the lock only if it still
# is that record; anything else moved aside is put back. rc 1 not removed.
_orch_lock_retire() {
  local aside="$1.aside.$$.$RANDOM" rc=0
  mv "$1" "$aside" 2>/dev/null || return 1
  if [ "$(cat "$aside" 2>/dev/null)" != "$2" ]; then
    ln "$aside" "$1" 2>/dev/null
    rc=1
  fi
  rm -f "$aside"
  return "$rc"
}

# _orch_publish <full record file> <lock> <me>. `ln` fails when the lock
# exists, so nobody ever reads a half written one.
_orch_publish() {
  local rec
  ln "$1" "$2" 2>/dev/null && { echo "claimed"; return 0; }
  rec="$(cat "$2" 2>/dev/null)"
  case "$(_orch_lock_state "$rec" "$3")" in
    mine) mv -f "$1" "$2" || return 1
          echo "renewed" ;;
    dead) if ! { _orch_lock_retire "$2" "$rec" && ln "$1" "$2" 2>/dev/null; }
          then echo "claim held: taken over by another session" >&2; return 3
          fi
          echo "claimed" ;;
    *) _orch_held "$rec" "$2" ;;
  esac
}

# Local ignore lines: no project file changes.
_orch_exclude() {               # <main root> <git common dir>
  local file="$2/info/exclude" entry probe
  mkdir -p "$2/info" || return 1
  for entry in .claude/worktrees/ "$ORCH_STATE"; do
    probe="$entry"
    case "$entry" in */) probe="${entry}probe" ;; esac
    git -C "$1" check-ignore -q --no-index "$probe" && continue
    [ ! -s "$file" ] || [ -z "$(tail -c 1 "$file")" ] || echo >> "$file"
    echo "$entry" >> "$file"
  done
}

orch_claim() {
  local common me tmp rc=0
  common="$(_orch_common)" \
    || { echo "orchestration: not a git repository" >&2; return 2; }
  me="$(_orch_me)" || {
    echo "claim: no owner process (CLAUDE_PID or a claude ancestor)" >&2
    return 2
  }
  tmp="$(mktemp "$common/claude-orchestration.lock.XXXXXX")" || return 1
  {
    printf 'pid=%s\nidentity=%s\nhost=%s\n' "${me%% *}" "${me#* }" "$(uname -n)"
    printf 'session=%s\ndate=%s\n' "${CLAUDE_CODE_SESSION_ID:--}" \
      "$(date '+%Y-%m-%d %H:%M')"
  } > "$tmp"
  _orch_publish "$tmp" "$common/claude-orchestration.lock" "$me" || rc=$?
  rm -f "$tmp"
  [ "$rc" -ne 0 ] || _orch_exclude "$(_orch_main_root)" "$common"
  return "$rc"
}

orch_unclaim() {
  local lock rec
  lock="$(_orch_common)" \
    || { echo "orchestration: not a git repository" >&2; return 2; }
  lock="$lock/claude-orchestration.lock"
  [ -e "$lock" ] || { echo "no claim"; return 0; }
  rec="$(cat "$lock" 2>/dev/null)"
  case "$(_orch_lock_state "$rec" "$(_orch_me)")" in
    mine|dead) _orch_lock_retire "$lock" "$rec" \
                 || { echo "claim held: it just changed" >&2; return 3; }
               echo "released" ;;
    *) _orch_held "$rec" "$lock" ;;
  esac
}

# ── preflight ────────────────────────────────────────────────────────────────

_orch_say() { printf '%s %s: %s\n' "$1" "$2" "$3"; }

_orch_pre_branches() {          # <main root>
  local br
  if [ "$(gitflow_model)" = vendor ]; then
    _orch_say STOP model "vendor fork, assemble is not available"
  else
    _orch_say OK model standard
  fi
  if git show-ref --verify -q "refs/heads/$GITFLOW_DEVELOP"; then
    _orch_say OK develop "local $GITFLOW_DEVELOP"
  else
    _orch_say STOP develop "no local $GITFLOW_DEVELOP"
  fi
  br="$(git -C "$1" symbolic-ref -q --short HEAD || echo detached)"
  if [ "$br" = "$GITFLOW_DEVELOP" ]; then
    _orch_say OK main "main checkout on $br"
  else
    _orch_say STOP main "main checkout on $br, not $GITFLOW_DEVELOP"
  fi
}

_orch_pre_git() {               # <main root>
  local op
  if _gitflow_in_linked_worktree; then
    # every verb reads the main checkout; only the merge series must run there
    _orch_say WARN worktree "called from a linked worktree: absolute paths \
under $(_orch_real "$1") only, and no merge series from here"
  else
    _orch_say OK worktree "called from the main checkout"
  fi
  op="$(_gitflow_wt_operation "$1" | tr '\n' ' ')"
  if [ -n "$op" ]; then _orch_say STOP operation "${op% }"
  else _orch_say OK operation none; fi
  git rev-parse -q --verify HEAD >/dev/null || return 0
  if git --attr-source=HEAD merge-tree --write-tree HEAD HEAD \
       >/dev/null 2>&1; then
    _orch_say OK merge-tree available
  else
    _orch_say STOP merge-tree "git lacks --write-tree or --attr-source (2.41)"
  fi
}

_orch_pre_claim() {             # <git common dir>
  local lock="$1/claude-orchestration.lock" rec
  [ -e "$lock" ] || { _orch_say OK claim free; return 0; }
  rec="$(cat "$lock" 2>/dev/null)"
  case "$(_orch_lock_state "$rec" "$(_orch_me)")" in
    mine) _orch_say OK claim "held by this session" ;;
    dead) _orch_say INFO claim "left by a dead session" ;;
    *) _orch_say STOP claim "$(_orch_held "$rec" "$lock" 2>&1)" ;;
  esac
}

_orch_pre_uncommitted() {       # <main root>
  local files n
  files="$(_orch_changes "$1")"
  [ -n "$files" ] || { _orch_say OK uncommitted none; return 0; }
  n="$(printf '%s\n' "$files" | grep -c .)"
  _orch_say WARN uncommitted \
    "$n file(s): $(printf '%s\n' "$files" | sed -n '1,5p' | tr '\n' ' ')"
}

_orch_files() {                 # <main root> <name regex>
  git -C "$1" -c core.quotePath=false ls-files --cached --others \
      --exclude-standard 2>/dev/null | grep -E "$2"
}

_orch_pre_docker() {            # <main root>
  local re='^(\*\*/|/)?\.claude(/(worktrees/?|\*\*?)?)?[[:space:]]*$'
  [ -n "$(_orch_files "$1" '(^|/|\.)Dockerfile(\.[^/]*)?$')" ] || return 0
  grep -qE "$re" "$1/.dockerignore" 2>/dev/null && return 0
  _orch_say WARN dockerignore \
    "a Dockerfile, and .dockerignore does not list .claude"
}

# _orch_compose_findings <file> → what would clash between two lots
_orch_compose_findings() {
  local q="[\"']?" port
  port="^[[:space:]]*(-[[:space:]]+$q(([0-9]{1,3}\.){3}[0-9]{1,3}:)?"
  port="${port}[0-9]+(-[0-9]+)?:[0-9]+|published:[[:space:]]*${q}[0-9]+)"
  grep -qE '^[[:space:]]+container_name:' "$1" && printf ' container_name'
  grep -qE '^name:' "$1" && printf ' top-level name'
  grep -qE "$port" "$1" && printf ' literal host port'
}

_orch_pre_compose() {           # <main root>
  local f found
  while IFS= read -r f; do
    [ -f "$1/$f" ] || continue
    found="$(_orch_compose_findings "$1/$f")"
    [ -z "$found" ] || _orch_say WARN compose "$f:$found"
  done < <(_orch_files "$1" '(^|/)(docker-)?compose[^/]*\.ya?ml$')
}

# .worktreeinclude holds file patterns: the matching ones are names, printed.
_orch_pre_include() {           # <main root>
  local re names
  [ -f "$1/.worktreeinclude" ] || return 0
  re='\.env|(^|/)env$|\.(key|pem|sqlite3?|db)($|[^a-z])|id_(rsa|ed25519)'
  names="$(grep -v '^[[:space:]]*#' "$1/.worktreeinclude" \
             | grep -iE "$re" | tr '\n' ' ')"
  [ -z "$names" ] || _orch_say WARN worktreeinclude \
    "copies secret or data files into worktrees: ${names% }"
}

_orch_pre_origin() {
  local counts ahead behind
  counts="$(git rev-list --left-right --count \
    "refs/heads/$GITFLOW_DEVELOP...refs/remotes/origin/$GITFLOW_DEVELOP" \
    2>/dev/null)" || return 0
  read -r ahead behind <<<"$counts"
  [ "$ahead $behind" != "0 0" ] || return 0
  _orch_say WARN origin "$GITFLOW_DEVELOP is $ahead ahead, $behind behind \
origin/$GITFLOW_DEVELOP"
}

_orch_machine() {
  local cores mem
  cores="$(nproc 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null)"
  mem="$(awk '/^MemAvailable:/ { printf "%d MiB", $2 / 1024 }' \
           /proc/meminfo 2>/dev/null)"
  echo "${cores:-?} cores, ${mem:-unknown} memory available"
}

_orch_state_summary() {         # <main root>
  local rows status
  [ -f "$1/$ORCH_STATE" ] || { echo "no state file"; return 0; }
  rows="$(_orch_rows "$1/$ORCH_STATE")" \
    || { echo "unreadable LOTS table"; return 0; }
  status="$(_orch_header "$1/$ORCH_STATE" status)"
  case "$status" in active|paused|closed) ;; *) status=unknown ;; esac
  echo "$status, $(printf '%s' "$rows" | awk 'END { print NR }') lot(s)"
}

_orch_pre_tools() {             # <main root>
  local line
  line="$(cd "$1" && bash "$_ORCH_DIR/tools.sh" problems 2>/dev/null)"
  [ -z "$line" ] || _orch_say WARN tools "${line#tools: }"
}
_orch_pre_info() {              # <main root>
  local why
  _orch_say INFO push "$(gitflow_push_mode 2>/dev/null)"
  _orch_say INFO machine "$(_orch_machine)"
  _orch_say INFO worktrees "$(_orch_trees | awk 'END { print NR }') linked"
  if why="$(_orch_refused "$1")"; then
    _orch_say STOP state "$why: it must stay local"
  else
    _orch_say INFO state "$(_orch_state_summary "$1")"
  fi
}

_orch_pre_all() {               # <main root>
  _orch_pre_branches "$1"
  _orch_pre_git "$1"
  _orch_pre_claim "$(_orch_common)"
  _orch_pre_uncommitted "$1"
  _orch_pre_docker "$1"
  _orch_pre_compose "$1"
  _orch_pre_include "$1"
  _orch_pre_origin
  _orch_pre_tools "$1"
  _orch_pre_info "$1"
}

orch_preflight() {
  local main out
  main="$(_orch_main_root)" \
    || { _orch_say STOP repo "not a git repository"; return 2; }
  out="$(_orch_pre_all "$main")"
  printf '%s\n' "$out"
  case $'\n'"$out" in *$'\n'"STOP "*) return 2 ;; esac
}

# ── snapshot and hold ────────────────────────────────────────────────────────

_orch_lot_id() {
  _orch_name "$1" \
    || { echo "orchestration: invalid lot id" >&2; return 2; }
}

# _orch_linked <path> → its real path when it is a linked worktree of the repo
_orch_linked() {
  local top
  top="$(_orch_real "$1")"
  if [ -z "$top" ] \
     || [ "$(git -C "$top" rev-parse --show-toplevel 2>/dev/null)" != "$top" ] \
     || ! _gitflow_wt_registered "$top" 2>/dev/null; then
    echo "orchestration: not a linked worktree: $1" >&2
    return 2
  fi
  echo "$top"
}

# Entries Git was told not to look at would be missing from the patch. -z:
# update-index silently fails on a name Git has quoted.
_orch_unhide() {                # <worktree>, GIT_INDEX_FILE set
  local entry path flag
  while IFS= read -r -d '' entry; do
    path="${entry:2}"
    flag=""
    case "$entry" in [a-z]\ *) flag=--no-assume-unchanged ;; esac
    [ -z "$flag" ] || git -C "$1" update-index "$flag" -- "$path" \
      || { echo "orchestration: cannot unhide $path" >&2; return 1; }
    case "$entry" in [Ss]\ *) ;; *) continue ;; esac
    [ -e "$1/$path" ] || continue
    git -C "$1" update-index --no-skip-worktree -- "$path" \
      || { echo "orchestration: cannot unhide $path" >&2; return 1; }
  done < <(git -C "$1" ls-files -v -z)
}

# `add -A` replaces a staged version the file on disk has left, or drops it
# with the file: that content is nowhere else.
_orch_staged_only() {           # <worktree>, GIT_INDEX_FILE set
  local entry
  while IFS= read -r -d '' entry; do
    case "$entry" in
      [AMT]D" "*) echo "not in the snapshot (staged only): ${entry:3}" ;;
      [AMT][MT]" "*)
        echo "not in the snapshot (staged version): ${entry:3}" ;;
    esac
  done < <(git -C "$1" status --porcelain -z --no-renames \
             --untracked-files=no)
}

# A patch carries a nested repository's commit id, never its files.
_orch_nested() {                # <worktree>, GIT_INDEX_FILE set
  local meta path
  while IFS= read -r -d '' meta && IFS= read -r -d '' path; do
    case "$meta" in :??????\ 160000\ *)
      echo "not in the snapshot (nested repository): $path" ;;
    esac
  done < <(git -C "$1" diff-index -z --ignore-submodules=none HEAD --)
}

# _orch_patch <worktree> <temp index> <missed file> → everything not
# committed, ignored files aside; what a patch cannot hold goes to <missed>.
# The index is a copy, -p keeps its time (racy-git).
_orch_patch() {
  local index
  index="$(git -C "$1" rev-parse --path-format=absolute --git-path index)" \
    || return 1
  cp -p "$index" "$2" || return 1
  (
    export GIT_INDEX_FILE="$2"
    _orch_unhide "$1" || exit 1
    _orch_staged_only "$1" > "$3"
    git -C "$1" add -A >/dev/null || exit 1
    _orch_nested "$1" >> "$3"
    git -C "$1" diff-index -p --binary --full-index --cached HEAD --
  )
}

_orch_name_ignored() {          # <worktree>
  git -C "$1" -c core.quotePath=false ls-files --others --ignored \
      --exclude-standard --directory 2>/dev/null \
    | awk 'NR <= 10 { print "not in the snapshot (ignored): " $0 }
           END { if (NR > 10) print "and " (NR - 10) " more ignored" }' >&2
}

# _orch_reserve <dir> <lot> → a new empty patch file, never an existing one
_orch_reserve() {
  local n=1 file day
  day="$(date +%Y-%m-%d)"
  while [ "$n" -le 999 ]; do
    file="$1/$2-$day-$n.patch"
    (umask 077; set -C; : > "$file") 2>/dev/null && { echo "$file"; return 0; }
    n=$((n + 1))
  done
  return 1
}

_orch_store() {                 # <worktree> <lot> <patch>
  local dir file
  dir="$(_orch_common)/claude-orchestration"
  (umask 077; mkdir -p "$dir") || return 1
  file="$(_orch_reserve "$dir" "$2")" || return 1
  {
    echo "orchestration snapshot of $2"
    echo "branch: $(git -C "$1" symbolic-ref -q --short HEAD || echo detached)"
    echo "base: $(git -C "$1" rev-parse HEAD)"
    echo "date: $(date '+%Y-%m-%d %H:%M')"
    echo
    cat "$3"
  } >| "$file" || return 1
  echo "$file"
}

orch_snapshot() {
  local top tmp rc=0
  _orch_lot_id "$2" || return 2
  top="$(_orch_linked "$1")" || return 2
  tmp="$(mktemp -d)" || return 1
  if ! _orch_patch "$top" "$tmp/index" "$tmp/missed" > "$tmp/patch"; then
    echo "orchestration: snapshot of $top failed" >&2; rc=1
  elif [ -s "$tmp/patch" ]; then
    _orch_store "$top" "$2" "$tmp/patch" || rc=1
  elif [ -s "$tmp/missed" ]; then
    echo "incomplete"
  else
    echo "clean"
  fi
  [ ! -s "$tmp/missed" ] || cat "$tmp/missed" >&2
  _orch_name_ignored "$top"
  rm -f "$tmp/index" "$tmp/index.lock" "$tmp/patch" "$tmp/missed"
  rmdir "$tmp"
  return "$rc"
}

# A lock left by a dead agent refuses a new one, so it is dropped first.
orch_hold() {
  local top state
  _orch_lot_id "$2" || return 2
  top="$(_orch_linked "$1")" || return 2
  state="$(_gitflow_wt_lock "$top")"
  case "$state" in
    none) ;;
    stale|ours) git worktree unlock "$top" || return 1 ;;
    *) echo "orchestration: $state lock on $top, not touched" >&2; return 3 ;;
  esac
  git worktree lock --reason "orchestrate $2" "$top" || return 1
  echo "held: $top"
}

# ── banner ───────────────────────────────────────────────────────────────────

_orch_header() {                # <state file> <key>
  awk -v k="- $2:" 'index($0, k) == 1 {
    v = substr($0, length(k) + 1); gsub(/^[ \t]+|[ \t\r]+$/, "", v)
    print v; exit }' "$1"
}

# _orch_counts <rows> → "1 running, 2 ready", known states only
_orch_counts() {
  awk -F '\t' -v states="$ORCH_STATES" '
    { n[$2]++ }
    END { k = split(states, s, " ")
      for (i = 1; i <= k; i++) if (n[s[i]]) {
        out = out (out ? ", " : "") n[s[i]] " " s[i] }
      print out }' <<<"$1"
}

# _orch_banner_line <head> <counts> <tail> → 160 bytes at most
_orch_banner_line() {
  local LC_ALL=C counts="$2" room
  [ -n "$counts" ] || { echo "$1$3"; return 0; }
  room=$((160 - ${#1} - ${#3} - 3))
  if [ "${#counts}" -gt "$room" ]; then
    counts="${counts:0:$((room - 5))}"
    counts="${counts%,*}, ..."
  fi
  echo "$1 ($counts)$3"
}

# Only counted states and a well formed date leave the file: its free text
# must not reach a session's context.
_orch_banner_text() {           # <state file>
  local status rows date tail=" → /orchestrate resume" re
  status="$(_orch_header "$1" status)"
  case "$status" in active|paused) ;; *) return 0 ;; esac
  rows="$(_orch_rows "$1")" \
    || { echo "orchestration: $status, unreadable lots table$tail"; return 0; }
  date="$(_orch_header "$1" updated)"
  re='^[0-9]{4}-[0-9]{2}-[0-9]{2}( [0-9]{2}:[0-9]{2})?$'
  [[ ! $date =~ $re ]] || tail=", updated $date$tail"
  _orch_banner_line \
    "orchestration: $status, $(printf '%s' "$rows" \
      | awk 'END { print NR }') lots" \
    "$(_orch_counts "$rows")" "$tail"
}

orch_banner() {
  local main
  [ -n "${1:-}" ] || return 0
  main="$(_orch_main_root "$1")" || return 0
  [ -f "$main/$ORCH_STATE" ] && [ -r "$main/$ORCH_STATE" ] || return 0
  ! _orch_refused "$main" >/dev/null || return 0
  _orch_banner_text "$main/$ORCH_STATE"
}

# ── CLI dispatch (only when executed, not sourced) ───────────────────────────

_orch_usage() {
  echo "usage: orchestration.sh {preflight|claim|unclaim|worktrees|check|\
snapshot <worktree> <lot>|hold <worktree> <lot>|steps [<workflow>]|\
banner <root>}" >&2
  return 2
}

_orch_main() {
  local verb="${1:-}"
  [ $# -eq 0 ] || shift
  case "$verb" in banner|steps) ;; *) _orch_load ;; esac
  case "$verb" in
    preflight) orch_preflight ;;
    claim)     orch_claim ;;
    unclaim)   orch_unclaim ;;
    worktrees) orch_worktrees ;;
    check)     orch_check ;;
    steps)     [ $# -le 1 ] || { _orch_usage; return 2; }
               orch_steps "$@" ;;
    snapshot)  [ $# -eq 2 ] || { _orch_usage; return 2; }
               orch_snapshot "$1" "$2" ;;
    hold)      [ $# -eq 2 ] || { _orch_usage; return 2; }
               orch_hold "$1" "$2" ;;
    banner)    orch_banner "${1:-}" 2>/dev/null; return 0 ;;
    *)         _orch_usage ;;
  esac
}

if [ "${BASH_SOURCE[0]}" = "${0}" ]; then
  set -uo pipefail
  _orch_main "$@"
fi
