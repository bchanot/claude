#!/usr/bin/env bash
# worktree-guard.sh — PreToolUse (Bash|Monitor): a net against accidents
# between agents that work side by side in git worktrees of one repository.
# It only adds a refusal. It speaks when ALL of these hold, else exit 0:
#   1. tool Bash or Monitor, a command that holds the word git;
#   2. the payload has an agent_id (a sub-agent);
#   3. the payload cwd, or the folder a git call targets (after a literal
#      `cd <path>`, or `git -C <path>`), is under .claude/worktrees/<name>;
#   4. <git common dir of that target>/claude-orchestration.lock exists and
#      is not left by a dead session: it names this host (or none) and a
#      numeric pid `ps` no longer finds. Any doubt keeps the guard active.
# Refused: A. a change of shared state (stash, worktree, refs, config,
# remotes, notes, objects, another branch's upstream), wherever the agent
# stands; B. from a worktree only, a change of the work tree or history of
# another checkout of the same repository.
#
# Deny form: JSON on stdout, exit 0. Writes nothing, never prints the command
# back, reads nothing but git rev-parse and symbolic-ref, existence tests,
# the pid and host lines of the claim record, ps and uname. jq, awk or git
# missing, or an internal failure: one stderr warning, allow.
# Text matching, no shell parser: cd and -C arguments are kept, other quoted
# strings holding a space or a separator are blanked, the text is cut at
# ; & | ( ) backquote and newline, an & of a redirection aside.
#
# MISSES, those known: a script file; a command held in a variable; an alias;
# `bash -c`; a substitution inside double quotes; a heredoc body run by a shell
# behind quotes; git started by another program (xargs, timeout, env);
# --git-dir as the target; pushd; git after a `cd` that failed; a change in a
# folder named by a variable; what stands between two quotes of a heredoc body;
# an agent by path whose cwd is the main checkout and that forgets its `cd`,
# and class B for that agent; a git command given to `git submodule foreach`;
# `--autostash`; `git switch` to a branch of another lot no worktree holds; a
# prune asked by the configuration (`fetch.prune`, `-c fetch.prune=true`);
# `bisect`, `read-tree` and `submodule update` aimed at another checkout;
# `submodule init`, `sparse-checkout` and `branch --edit-description`, which
# write the shared configuration.
# ACCEPTED FALSE POSITIVES: an unquoted heredoc line that starts with a
# refused git command; a folder named by a variable (`cd "$d"`, `git -C "$d"`)
# is judged as the last known folder; a `cd` inside ( ) still counts after it;
# `git branch -vu <upstream>` on the agent's own branch; a branch given by a
# variable or a substitution with `-u`; a bare `git replace` or `git replace
# --format`; `--help` on a refused subcommand.
set -u

warn() { echo "worktree-guard: $1, guard inactive" >&2; exit 0; }

input=$(cat) || warn "payload unreadable"
case "$input" in *git*) ;; *) exit 0 ;; esac
case "$input" in *'"agent_id"'*) ;; *) exit 0 ;; esac
for t in jq awk git; do
  command -v "$t" >/dev/null 2>&1 || warn "$t missing"
done

fields=$(printf '%s' "$input" | jq -r '.agent_id // "", .cwd // "",
  .tool_name // "Bash", .tool_input.command // ""' 2>/dev/null) \
  || warn "payload not parsed"
{ IFS= read -r agent; IFS= read -r CWD; IFS= read -r tool
  cmd=$(cat); } <<<"$fields"
[ -n "$agent" ] && [ -n "$CWD" ] || exit 0
case "$tool" in Bash|Monitor) ;; *) exit 0 ;; esac
WORD='(^|[^[:alnum:]_])git([^[:alnum:]_]|$)'
[[ $cmd =~ $WORD ]] || exit 0

# one line per simple command, its words separated by \037
IFS= read -r -d '' SPLIT <<'AWK' || true
{ s = s $0 "\n" }
END {
  n = length(s)
  for (i = 1; i <= n; i++) {
    c = substr(s, i, 1)
    if (c == "\\") {
      c = substr(s, ++i, 1)
      esc = i                       # an escaped < or > redirects nothing
      if (c != "\n") { word = word c; have = 1 }
    } else if (c == "'" || c == "\"") quoted()
    else if (c == "#" && !have) {
      while (i < n && substr(s, i + 1, 1) != "\n") i++
    } else if (c == " " || c == "\t") endword()
    else if (c == "&" && (substr(s, i + 1, 1) == ">" \
             || (i > 1 && i - 1 != esc \
                 && substr(s, i - 1, 1) ~ /[<>]/))) continue
    else if (index(";&|()`\n", c)) endline()
    else { word = word c; have = 1 }
  }
  endline()
}
function quoted(   j, d, body) {
  for (j = i + 1; j <= n; j++) {
    d = substr(s, j, 1)
    if (d == c) break
    if (c == "\"" && d == "\\") d = substr(s, ++j, 1)
    body = body d
  }
  have = 1
  if (j > n) { word = word c; return }
  i = j
  if (prev != "cd" && prev != "-C" && body ~ /[ \t\n;&|()`]/) body = "Q"
  gsub(/\n/, " ", body)
  word = word body
}
function endword() {
  if (!have) return
  line = line word "\037"; prev = word; word = ""; have = 0
}
function endline() {
  endword()
  if (line != "") print line
  line = ""; prev = ""
}
AWK

# join <base> <path as written>: the folder it names; base when not literal
join() {
  case "$2" in
    ''|-|*'$'*|*'*'*|*'?'*) printf '%s' "$1" ;;
    \~) printf '%s' "${HOME-}" ;;
    \~/*) printf '%s' "${HOME-}/${2#??}" ;;
    \~*) printf '%s' "$1" ;;
    /*) printf '%s' "$2" ;;
    *) printf '%s' "$1/$2" ;;
  esac
}

is_prefix() {
  case "$1" in
    [A-Za-z_]*=*|command|rtk|proxy|time|'!'|'{') return 0 ;;
    if|then|else|elif|do|while|until) return 0 ;;
  esac
  return 1
}

has() { # has <ERE>: one argument of the git call matches
  local a
  for a in ${ARGS[@]+"${ARGS[@]}"}; do
    [[ $a =~ $1 ]] && return 0
  done
  return 1
}

# POS = the arguments that are neither options nor an option's value
positionals() {
  local a skip=0
  POS=()
  for a in ${ARGS[@]+"${ARGS[@]}"}; do
    [ "$skip" = 0 ] || { skip=0; continue; }
    case "$SUB $a" in
      'config -f'|'config --file'|'config --blob'|'config --type') skip=1 ;;
      'config --default'|'config --comment'|'config --value') skip=1 ;;
      'branch -u'|'branch -qu'|'branch --set-upstream-to') skip=1 ;;
      'notes --ref') skip=1 ;;
      'push -o'|'push --push-option'|'push --repo') skip=1 ;;
      'push --receive-pack'|'fetch --upload-pack'|'fetch --depth') skip=1 ;;
      'fetch -j'|'fetch --jobs'|'fetch -o'|'symbolic-ref -m') skip=1 ;;
      'pull --upload-pack'|'pull --depth'|'pull -j'|'pull --jobs') skip=1 ;;
      'pull -s'|'pull --strategy'|'pull -X'|'pull -o') skip=1 ;;
      "$SUB -"*) ;;
      *) POS+=("$a") ;;
    esac
  done
}

refspec() { # a <src>:<dst> or +<src> argument after the remote
  local i=1
  positionals
  while [ "$i" -lt "${#POS[@]}" ]; do
    case "${POS[i]}" in *:*|+*) return 0 ;; esac
    i=$((i+1))
  done
  return 1
}

config_reads() {
  has '^(--worktree|--get.*|--list|-l)$' && return 0
  has '^(--unset.*|--add|--replace-all|--edit|-e)$' && return 1
  has '^--(rename|remove)-section$' && return 1
  positionals
  case "${POS[0]-}" in get|list) return 0 ;; esac
  [ "${#POS[@]}" -eq 1 ] && [[ ${POS[0]} == *.* ]]
}

# the upstream option with a branch name other than the folder's own
upstream_elsewhere() { # upstream_elsewhere <folder>
  local on p
  has '^(--unset-upstream|--set-upstream-to(=.*)?|-[qv]*u.*)$' || return 1
  positionals
  on=$(git -C "$1" symbolic-ref -q --short HEAD 2>/dev/null)
  for p in ${POS[@]+"${POS[@]}"}; do
    [ "$p" = "$on" ] || return 0
  done
  return 1
}

# -p and -P, alone or in a cluster; not inside the value of -X, -s, -o, -S, -j
PRUNE='^(--prune(-tags)?|-[^-XsoSj]*[pP][A-Za-z]*)$'

shared_refs() { # shared_refs <folder>
  case "$SUB" in
    branch)
      has '^(--(delete|force|move|copy)|-[A-Za-z]*[dDfmMcC][A-Za-z]*)$' \
        || upstream_elsewhere "$1" ;;
    checkout) has '^-[A-Za-z]*B' ;;
    switch) has '^(--force-create(=.*)?|-[A-Za-z]*C.*)$' ;;
    tag) has '^(--delete|--force|-[A-Za-z]*[df][A-Za-z]*)$' ;;
    rebase) has '^--update-refs$' ;;
    fetch|pull) has "$PRUNE" || refspec ;;
    push)
      has '^(--(delete|mirror|prune|force.*)|-[A-Za-z]*[fd][A-Za-z]*)$' \
        || refspec ;;
    symbolic-ref)
      has '^(-d|--delete)$' && return 0
      positionals; [ "${#POS[@]}" -ge 2 ] ;;
    *) return 1 ;;
  esac
}

remote_shared() {
  positionals
  case "${POS[0]-}" in
    add|remove|rm|rename|set-url|set-head|set-branches|prune) return 0 ;;
    update) has '^(--prune|-[A-Za-z]*p[A-Za-z]*)$' ;;
    *) return 1 ;;
  esac
}

notes_shared() {
  positionals
  case "${POS[0]-}" in
    add|append|copy|edit|merge|remove|prune) return 0 ;;
  esac
  return 1
}

# class A: the call changes state every worktree sees
shared() { # shared <folder>
  local first=${ARGS[0]-}
  has '^--ignore-other-worktrees$' && return 0
  case "$SUB" in
    update-ref|gc|prune|pack-refs|repack|maintenance) return 0 ;;
    filter-branch|filter-repo) return 0 ;;
    stash) case "$first" in list|show|create) return 1 ;; esac ;;
    worktree) [ "$first" != list ] ;;
    reflog) [ "$first" = expire ] || [ "$first" = delete ] ;;
    config) ! config_reads ;;
    remote) remote_shared ;;
    notes) notes_shared ;;
    replace) ! has '^(-l|--list)$' ;;
    *) shared_refs "$1" ;;
  esac
}

# class B candidates: the call changes the checkout it runs in
moves() {
  case "$SUB" in
    add|commit|restore|reset|checkout|switch|clean|rm|mv) return 0 ;;
    merge|rebase|cherry-pick|revert|am|apply|pull) return 0 ;;
  esac
  return 1
}

under() { case "$1/" in */.claude/worktrees/?*/*) return 0 ;; esac; return 1; }
real() { cd "$1" 2>/dev/null && pwd -P; }
top() { git -C "$1" rev-parse --show-toplevel 2>/dev/null; }
common() {
  local d
  cd "$1" 2>/dev/null || return 1
  d=$(git rev-parse --git-common-dir 2>/dev/null) || return 1
  real "$d"
}

# ps, not kill -0: another user's process runs too. ps must first see us.
dead_claim() { # dead_claim <record>: its process ran here and is gone
  local line pid="" host=""
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in
      pid=*) pid=${line#pid=} ;;
      host=*) host=${line#host=} ;;
    esac
  done 2>/dev/null <"$1"
  case "$pid" in ''|*[!0-9]*) return 1 ;; esac
  [ -z "$host" ] || [ "$host" = "$(uname -n)" ] || return 1
  ps -p "$$" >/dev/null 2>&1 || return 1
  ! ps -p "$pid" >/dev/null 2>&1
}

claimed() { # claimed <folder>: an orchestration holds its repository
  local c
  c=$(common "$1") || return 1
  [ -e "$c/claude-orchestration.lock" ] || return 1
  ! dead_claim "$c/claude-orchestration.lock"
}

at_stake_shared() { # <target>
  local t
  t=$(real "$1") || return 1
  claimed "$t" || return 1
  under "$t" || under "$CWD"
}

at_stake_other() { # <target>: same repository, not the agent's worktree
  local t mine theirs
  t=$(real "$1") || return 1
  mine=$(top "$CWD") || return 1
  under "$mine" || return 1
  claimed "$t" || return 1
  [ "$(common "$t")" = "$(common "$CWD")" ] || return 1
  theirs=$(top "$t") || return 1
  [ "$theirs" != "$mine" ]
}

deny() { # deny <what is shared or not yours>
  local r="worktree-guard: $1: commit on your own branch, read with \
\`git show <commit>:<path>\` or copy into a mktemp -d folder instead of the \
stash, and report the need in NOTES. Report this refusal, never work around \
it."
  jq -cn --arg r "$r" '{hookSpecificOutput:{hookEventName:"PreToolUse",
    permissionDecision:"deny",permissionDecisionReason:$r}}' \
    || warn "deny not written"
  exit 0
}

set_args() { # set_args <index>: ARGS = the words from there, no redirection
  local i=$1 word
  ARGS=()
  while [ "$i" -lt "${#W[@]}" ]; do
    case "${W[i]}" in
      '>'|'>>'|'<'|[0-9]'>'|[0-9]'>>') i=$((i+1)) ;;
      *'>'*|*'<'*)
        word=${W[i]%%[<>]*}
        case "$word" in ''|[0-9]) ;; *) ARGS+=("$word") ;; esac ;;
      *) ARGS+=("${W[i]}") ;;
    esac
    i=$((i+1))
  done
}

git_call() { # git_call <index of the first word after git>
  local i=$1 dir="$CUR"
  while :; do
    case "${W[i]-}" in
      -C) dir=$(join "$dir" "${W[i+1]-}"); i=$((i+2)) ;;
      -c|--git-dir|--work-tree|--namespace|--config-env) i=$((i+2)) ;;
      '>'|'>>'|'<'|[0-9]'>'|[0-9]'>>') i=$((i+2)) ;;
      -*|'>'*|'<'*|[0-9]'>'*) i=$((i+1)) ;;
      *) break ;;
    esac
  done
  SUB=${W[i]-}; SUB=${SUB%%[<>]*}
  [ -n "$SUB" ] || return 0
  set_args $((i+1))
  if shared "$dir" && at_stake_shared "$dir"; then
    deny "refs, stash, config and worktrees are shared with the agents \
working beside you"
  fi
  if moves && at_stake_other "$dir"; then
    deny "that checkout is not your worktree and others work in it"
  fi
}

segment() {
  local i=0 to
  while :; do
    case "${W[i]-}" in
      '>'|'>>'|'<'|[0-9]'>'|[0-9]'>>') i=$((i+2)); continue ;;
      '>'*|'<'*|[0-9]'>'*) i=$((i+1)); continue ;;
    esac
    is_prefix "${W[i]-}" || break
    i=$((i+1))
  done
  case "${W[i]-}" in
    cd)
      i=$((i+1))
      while [[ ${W[i]-} == -[PL-]* ]]; do i=$((i+1)); done
      to=${W[i]-}
      CUR=$(join "$CUR" "${to%%[<>]*}") ;; # a redirection glued to the path
    git|*/git) git_call $((i+1)) ;;
  esac
}

segments=$(printf '%s' "$cmd" | awk "$SPLIT") || warn "awk failed"
CUR="$CWD"
while IFS= read -r line; do
  IFS=$'\037' read -r -a W <<<"$line"
  [ "${#W[@]}" -eq 0 ] || segment
done <<<"$segments"
exit 0
