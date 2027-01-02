#!/usr/bin/env bash
# ============================================================
# Claude Code — Config doctor
# Diagnoses symlinks, prerequisites, plugins, permissions,
# and token budget. Run after install or when something breaks.
# ============================================================
set -euo pipefail

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; BLUE='\033[0;34m'; NC='\033[0m'
ERRORS=0; WARNS=0

pass() { echo -e "  ${GREEN}✓${NC} $1"; }
fail() { echo -e "  ${RED}✗${NC} $1"; ERRORS=$((ERRORS + 1)); }
warn() { echo -e "  ${YELLOW}⚠${NC}  $1"; WARNS=$((WARNS + 1)); }
info() { echo -e "  ${BLUE}→${NC} $1"; }

REPO="$(cd "$(dirname "$0")" && pwd)"
VERSION=$(cat "$REPO/version.txt" 2>/dev/null || echo "unknown")

# Load shared detection library
# shellcheck source=lib/detect-plugins.sh disable=SC1091
source "$REPO/lib/detect-plugins.sh"
# shellcheck source=lib/gstack-playwright.sh disable=SC1091
source "$REPO/lib/gstack-playwright.sh"
# shellcheck source=lib/doctor-vendored.sh disable=SC1091
source "$REPO/lib/doctor-vendored.sh"
# shellcheck source=lib/doctor-skills.sh disable=SC1091
source "$REPO/lib/doctor-skills.sh"
# shellcheck source=lib/doctor-automem.sh disable=SC1091
source "$REPO/lib/doctor-automem.sh"
# shellcheck source=lib/higgsfield-skills.sh disable=SC1091
source "$REPO/lib/higgsfield-skills.sh"

echo ""
echo "═══ claude-config doctor (v${VERSION}) ═══"
echo ""

# ────────────────────────────────────────────────────────────
# 1. Core symlinks
# ────────────────────────────────────────────────────────────
echo "── Symlinks ──"
# Expected: CLAUDE.md, agents, skills, templates, lib, rules,
# hooks/session-start.sh
_EXPECTED_LINKS=7
_LINK_PASS=0

check_symlink() {
  local name="$1"
  local target="$HOME/.claude/$name"

  if [ ! -e "$target" ] && [ ! -L "$target" ]; then
    fail "$HOME/.claude/$name — MISSING"
    return
  fi

  # Broken symlink: points at a target that no longer exists.
  if [ -L "$target" ] && [ ! -e "$target" ]; then
    fail "$HOME/.claude/$name → $(readlink "$target") — BROKEN SYMLINK"
    return
  fi

  # Correctly wired iff the canonical path lands inside the repo. This is true
  # for a direct symlink (CLAUDE.md) AND for a real file reached
  # through a symlinked ANCESTOR dir (hooks/, skills/, agents/, lib/, templates/
  # are dir-level symlinks — their children are real files under $REPO). A stray
  # real copy in ~/.claude resolves to itself (outside $REPO) → still flagged as
  # drift. (LRN-047: the dir-symlink layout is legitimate, must not false-warn.)
  local real
  real=$(readlink -f "$target" 2>/dev/null) || real="$target"
  case "$real" in
    "$REPO"/*) pass "$HOME/.claude/$name"; _LINK_PASS=$((_LINK_PASS + 1)) ;;
    *) warn "$HOME/.claude/$name resolves to $real (outside repo — expected a link into $REPO)" ;;
  esac
}

check_symlink "CLAUDE.md"
# check_symlink only asserts the canonical path lands inside $REPO — after a
# `git pull` without `link.sh`, ~/.claude/CLAUDE.md can still resolve inside
# $REPO but at the wrong file (the project CLAUDE.md instead of
# CLAUDE.global.md), passing green while the global doctrine is silently gone.
_claude_md_target=$(readlink "$HOME/.claude/CLAUDE.md" 2>/dev/null || true)
if [ "$_claude_md_target" != "$REPO/CLAUDE.global.md" ]; then
  # shellcheck disable=SC2088  # literal label, not a tilde-expansion attempt
  warn "~/.claude/CLAUDE.md points to $_claude_md_target — expected \
$REPO/CLAUDE.global.md; run: bash link.sh"
fi
unset _claude_md_target
check_symlink "agents"
check_symlink "skills"
check_symlink "templates"
check_symlink "lib"
check_symlink "rules"
check_symlink "hooks/session-start.sh"
info "Symlinks: ${_LINK_PASS}/${_EXPECTED_LINKS} OK"
unset _EXPECTED_LINKS _LINK_PASS

echo ""

# ────────────────────────────────────────────────────────────
# 2. GStack submodule
# ────────────────────────────────────────────────────────────
echo "── GStack submodule ──"

GSTACK_DIR="$REPO/skills-external/gstack"
if [ -f "$GSTACK_DIR/.git" ] || [ -d "$GSTACK_DIR/.git" ]; then
  pass "Submodule initialized at skills-external/gstack"
  warn "GStack tracks branch = main (no commit hash pin). Review upstream before updating."
elif [ -d "$GSTACK_DIR" ]; then
  warn "skills-external/gstack exists but submodule not initialized — run: git submodule update --init"
else
  warn "GStack submodule missing — run: git submodule update --init"
fi

echo "── Packs ──"
_pc="$(bash "$REPO/lib/pack-census.sh" --installed 2>&1)" && _pc_rc=0 || _pc_rc=$?
while read -r _w; do [ -n "$_w" ] && warn "${_w#WARN }"; done < <(grep '^WARN' <<<"$_pc" || true)
while read -r _r; do [ -n "$_r" ] && fail "${_r#RED }"; done < <(grep '^RED' <<<"$_pc" || true)
if [ "$_pc_rc" -eq 0 ]; then
  pass "$(tail -1 <<<"$_pc")"
elif ! grep -q '^RED' <<<"$_pc"; then
  fail "pack census failed (rc=$_pc_rc)"
fi
unset _pc _pc_rc _w _r

echo ""

# ────────────────────────────────────────────────────────────
# 2b. Vendored skills (pinned externals: plugins.lock.json's
# managed_by:curl entries, git-tree entries via check_vendored_trees +
# link.sh's EXTERNAL_SKILLS array — the OTHER externals the GStack
# section above does not cover)
# ────────────────────────────────────────────────────────────
echo "── Vendored skills ──"
check_vendored_skills "$REPO" "$HOME/.claude"
check_vendored_trees "$REPO"

echo ""
echo "── Profiles ──"
if grep -q 'lib/cc\.sh' "$HOME/.bashrc" 2>/dev/null; then
  pass "\$HOME/.bashrc sources lib/cc.sh (cc <name> [profile])"
else
  warn "\$HOME/.bashrc does not source lib/cc.sh, add: [ -f \"\$HOME/.claude/lib/cc.sh\" ] && . \"\$HOME/.claude/lib/cc.sh\""
fi
if grep -Eq 'alias cc=|dtach_claude' "$HOME/.bashrc" 2>/dev/null; then
  warn "\$HOME/.bashrc still has alias cc= or dtach_claude: remove them, the alias shadows cc()"
fi

echo ""

# ────────────────────────────────────────────────────────────
# 2c. Mods (mods/<name>/ plugins, loaded through the tracked
# skills/<name> symlink as <name>@skills-dir). Fail-soft: a missing link
# is info (the user may have removed it on purpose), never an error.
# ────────────────────────────────────────────────────────────
echo "── Mods ──"

# Prints enabled|disabled|absent|unknown for $1 read from the JSON on stdin;
# always exits 0 so a bad payload cannot abort doctor under set -e.
mod_state() {
  python3 -c '
import json, sys
try:
    rows = json.load(sys.stdin)
    row = [r for r in rows if r.get("id") == sys.argv[1] + "@skills-dir"]
    print("absent" if not row else
          "enabled" if row[0].get("enabled") is True else "disabled")
except Exception:
    print("unknown")
' "$1" 2>/dev/null || true
}

_mods_list=""
if command -v claude &>/dev/null; then
  # Bounded: a hung CLI must not stall doctor (coreutils timeout; without
  # it the call runs unbounded, as before).
  _mods_timeout=""
  command -v timeout >/dev/null 2>&1 && _mods_timeout="timeout 60"
  if ! _mods_list=$($_mods_timeout claude plugin list --json 2>/dev/null); then
    warn "mods: claude plugin list failed or timed out — load state not checked"
    _mods_list=""
  fi
fi

_mods_seen=0
for _mod_manifest in "$REPO"/mods/*/.claude-plugin/plugin.json; do
  [ -f "$_mod_manifest" ] || continue
  _mods_seen=$((_mods_seen + 1))
  _mod=$(basename "$(dirname "$(dirname "$_mod_manifest")")")
  _mod_link="$HOME/.claude/skills/$_mod"
  if ! { [ -L "$_mod_link" ] || [ -e "$_mod_link" ]; }; then
    info "mod $_mod: not linked (skills/$_mod absent) — git checkout skills/$_mod if wanted"
    continue
  fi
  if [ "$_mod_link" -ef "$REPO/mods/$_mod" ]; then
    pass "mod $_mod: loading link ~/.claude/skills/$_mod"
  else
    warn "mod $_mod: ~/.claude/skills/$_mod does not resolve to $REPO/mods/$_mod"
  fi
  [ -n "$_mods_list" ] || continue
  case "$(printf '%s' "$_mods_list" | mod_state "$_mod")" in
    enabled) pass "mod $_mod: enabled as $_mod@skills-dir" ;;
    disabled) warn "mod $_mod: disabled (\"$_mod@skills-dir\": false in enabledPlugins)" ;;
    absent) warn "mod $_mod: not listed as @skills-dir — run: claude plugin validate mods/$_mod (policy, manifest or name conflict)" ;;
    *) warn "mod $_mod: claude plugin list output not understood" ;;
  esac
done
[ "$_mods_seen" -gt 0 ] || info "no mods"
unset _mods_list _mods_seen _mod_manifest _mod _mod_link _mods_timeout

echo ""

# ── Playwright browsers (read-only report; NOT nested under gstack — 2 of
# the 3 registered installs are gsd-pi, not gstack) ──
echo "── Playwright browsers ──"
gstack_browsers_report || true

echo ""

# ────────────────────────────────────────────────────────────
# 3. Prerequisites
# ────────────────────────────────────────────────────────────
echo "── Prerequisites ──"

# Presence, need and repair come from lib/tools.sh. Here a tool that answers is
# run once: its version, or that it is there and does not work.
tool_row() {   # <name> <need> <what stops>
  local version="" major
  case "$1" in
    git|jq|python3|node|claude|gsd|cargo)
      if ! version="$("$1" --version </dev/null 2>/dev/null)"; then
        tool_broken "$@"; return
      fi
      version="$(sed -n '1s/^[^0-9]*\([0-9][^ ]*\).*/ \1/p' <<< "$version")" ;;
  esac
  major="${version# }"; major="${major%%.*}"
  if [ "$1" = node ] && [ "${major:-18}" -lt 18 ]; then
    warn "node$version: 18 or later is needed"
  else
    pass "$1$version"
  fi
}
tool_broken() {   # <name> <need> <what stops>
  local said
  said="$1 is there and does not run ($(type -P "$1")), stops: $3"
  if [ "$2" = core ]; then fail "$said"; else warn "$said"; fi
}
tool_rows() {
  local rows level text need stops
  if ! rows="$(bash "$REPO/lib/tools.sh" all 2>/dev/null)" \
    || [ -z "$rows" ]; then
    fail "lib/tools.sh gave no answer: the tools are not checked"
    return
  fi
  while IFS=$'\t' read -r level text need stops; do
    case "$level" in
      ok) tool_row "$text" "$need" "$stops" ;;
      required) fail "$text" ;;
      optional) info "$text" ;;
      *) warn "$text" ;;
    esac
  done <<< "$rows"
}
tool_rows

echo ""

# ────────────────────────────────────────────────────────────
# 4. Key plugins
# ────────────────────────────────────────────────────────────
echo "── Plugins ──"

if detect_superpowers; then
  pass "superpowers skills linked (brainstorming found); per-skill check under Vendored skills"
else
  fail "superpowers skills not linked — run: make plugin && make link"
fi

# Higgsfield is optional and off by default: info level, never a warning.
# The probe, not `command -v`: the npm shim can outlive its binary.
if higgsfield_cli_ok; then
  HF_VERSION="$(higgsfield version </dev/null 2>/dev/null \
    | awk 'NR==1 {print $2}' || true)"
  pass "Higgsfield CLI installed (${HF_VERSION:-version unknown})"
  if higgsfield_signed_in; then
    pass "Higgsfield session active"
  else
    info "Higgsfield not signed in (generation needs: higgsfield auth login)"
  fi
elif command -v higgsfield >/dev/null 2>&1; then
  info "Higgsfield CLI on PATH but its binary does not answer (run: npm install -g --allow-scripts=@higgsfield/cli @higgsfield/cli)"
else
  info "Higgsfield CLI not installed (optional — media generation: make plugin)"
fi

echo ""

# ────────────────────────────────────────────────────────────
# 5. Permissions check
# ────────────────────────────────────────────────────────────

# Under defaultMode auto the classifier reads `autoMode`, so a block scoped
# to ONE project feeds every other project false facts, and a list without
# "$defaults" silently drops the built-in rules. Neither is visible from the
# deny count. Emits TAG|message lines for the caller to dispatch.
inspect_automode() {
  REPO="$REPO" python3 - "$SETTINGS" <<'PY'
import json, os, re, sys

settings = json.load(open(sys.argv[1]))
mode = settings.get("permissions", {}).get("defaultMode")
block = settings.get("autoMode") or {}

if mode != "auto":
    sys.exit(print("INFO|defaultMode is %s, autoMode not consulted" % mode))
if not block:
    sys.exit(print("WARN|defaultMode is auto but no autoMode block set"))

sections = [k for k in ("allow", "soft_deny", "hard_deny", "environment")
            if k in block]
bare = [k for k in sections if "$defaults" not in block[k]]
if bare:
    print('WARN|autoMode.%s replaces the built-in entries (no "$defaults")'
          % ", ".join(bare))
else:
    print('PASS|autoMode: %s inherit "$defaults"' % ", ".join(sections))

repo, home = os.environ["REPO"], os.path.expanduser("~")
foreign = {q for entry in block.get("environment", [])
           for q in re.findall(r"`(/[^`]+)`", entry)
           if (p := q.rstrip("/")).startswith(home) and p != repo
           and os.path.isdir(os.path.join(p, ".git"))}
if foreign:
    print("WARN|autoMode.environment names another repo (%s); this file is "
          "user-scope and reaches every project" % ", ".join(sorted(foreign)))
else:
    print("PASS|autoMode.environment is not scoped to a foreign repo")
PY
}

check_automode() {
  local out tag msg
  if ! out=$(inspect_automode 2>/dev/null); then
    warn "Could not inspect the autoMode block"
    return
  fi
  while IFS='|' read -r tag msg; do
    case "$tag" in
      PASS) pass "$msg" ;;
      WARN) warn "$msg" ;;
      INFO) info "$msg" ;;
    esac
  done <<< "$out"
}

# The active file against what a build would give. `status` ends with 3 to 5 on
# a difference, 1 on a refusal: the kinds come from its rows, the places from
# its first line, "<kind>: places; <kind>: places".
settings_label() {  # <kind>
  case "$1" in
    protection) echo "protection missing or out of date" ;;
    outside) echo "outside change" ;;
    preference) echo "personal preference that cannot apply" ;;
    update) echo "ordinary update available" ;;
  esac
}

settings_has() {  # <kind> <status output>: does a row carry it
  local rows="$1  "
  [ "$1" != preference ] \
    || rows="$rows|ignored   |the base enables |not applied "
  grep -qE "^  ($rows)" <<<"$2"
}

# The head is one line, and a key name may hold "; outside: ": it is cut only
# at the kinds that do follow.
settings_places() {  # <kind> <head> <kinds that follow>
  local rest="; $2" next
  rest="${rest#*"; $1: "}"
  for next in $3; do rest="${rest%%"; $next: "*}"; done
  rest="${rest%; to decide: *}"
  rest="${rest%; first build waits: *}"
  printf '%s\n' "${rest%; make link}"
}

settings_command() {   # the script, quoted; info reads backslashes
  local at
  printf -v at %q "$REPO/lib/settings-build.sh"
  printf '%s\n' "${at//\\/\\\\}"
}

settings_kinds() {  # <head> <status output>: one verdict per kind with a row
  local kind places said found=""
  for kind in protection outside preference update; do
    ! settings_has "$kind" "$2" || found="$found $kind"
  done
  for kind in $found; do
    places="$(settings_places "$kind" "$1" "${found#*"$kind"}")"
    # pass, warn and fail read backslashes: a name keeps its own.
    said="settings: $(settings_label "$kind"): ${places//\\/\\\\}"
    if [ "$kind" = protection ]; then fail "$said"; else warn "$said"; fi
  done
  [ -n "$found" ] || fail "settings: not checked: ${1//\\/\\\\}"
  case "$1" in *"; make link" | *"; make link; to decide: "*)
    info "apply: make link" ;;
    *"; first build waits: "*)
      info "apply: bash $(settings_command) preview, then" \
        "build --first" ;;
  esac
  info "details and decisions: bash $(settings_command) status"
}

settings_added() {  # <status output>: what comes on top of the base
  local line left='^  protection  permissions\.allow: \(.*: added without \)'
  while IFS= read -r line; do info "${line//\\/\\\\}"; done < <(sed -n \
    -e "s/$left/added permission: \\1/p" \
    -e 's/^  personal  permissions\.allow: /added permission: /p' \
    -e 's/^  personal  enabledPlugins\./added plugin: /p' \
    -e 's/^  kept  *//p' <<<"$1")
}

check_settings() {
  local out head code=0
  if ! command -v jq >/dev/null 2>&1; then
    fail "settings: not checked: jq is missing"
    return 0
  fi
  out="$(bash "$REPO/lib/settings-build.sh" status 2>&1)" || code=$?
  head="$(grep '^settings: ' <<<"$out" | head -n 1)" || head=""
  head="${head#settings: }"
  case "$code:$head" in
    *:) fail "settings: not checked: no answer (exit $code)" ;;
    0:*) pass "settings: $head" ;;
    1:*) fail "settings: invalid configuration: ${head//\\/\\\\}" ;;
    [345]:*) settings_kinds "$head" "$out" ;;
    *) fail "settings: not checked: no answer (exit $code)" ;;
  esac
  settings_added "$out"
}

echo "── Permissions ──"
check_settings

SETTINGS="$HOME/.claude/settings.json"
if [ -f "$SETTINGS" ] || [ -L "$SETTINGS" ]; then
  if grep -q '"disableBypassPermissionsMode"' "$SETTINGS" 2>/dev/null; then
    pass "Bypass mode disabled"
  else
    warn "disableBypassPermissionsMode not found in settings"
  fi

  DENY_COUNT=$(python3 -c "
import json
with open('$SETTINGS') as f:
    d = json.load(f)
print(len(d.get('permissions',{}).get('deny',[])))
" 2>/dev/null || echo "?")

  if [ "$DENY_COUNT" = "?" ]; then
    warn "Could not parse deny count (python3 unavailable or JSON parse error)"
  else
    info "Deny rules in the active file: $DENY_COUNT"
  fi

  check_automode
else
  fail "$HOME/.claude/settings.json not found"
fi

echo ""

# ────────────────────────────────────────────────────────────
# 5b. Git hooks (BDR-095): global core.hooksPath + generated githooks/
# ────────────────────────────────────────────────────────────
echo "── Git hooks ──"
_gh_cfg=$(git config --global core.hooksPath 2>/dev/null || true)
# literal tilde accepted: git expands it itself (see link.sh)
# shellcheck disable=SC2088
if [ "$_gh_cfg" = '~/.claude/githooks' ] || [ "$_gh_cfg" = "$HOME/.claude/githooks" ]; then
  pass "global core.hooksPath → $_gh_cfg (machine-wide; a repository's own setting wins)"
else
  warn "global core.hooksPath is '${_gh_cfg:-unset}' — expected ~/.claude/githooks (run: make link); until then not covered machine-wide: commit on main or develop, content check before a commit, automatic push, veto on the deletion of main and develop"
fi
while IFS= read -r _h; do   # hook set owned by lib/gitflow.sh
  if [ ! -f "$REPO/githooks/$_h" ]; then
    warn "githooks/$_h missing (run: make link)"
  elif ! diff -q <(bash "$REPO/lib/gitflow.sh" emit-hook "$_h" 2>/dev/null) "$REPO/githooks/$_h" >/dev/null 2>&1; then
    warn "githooks/$_h lags lib/gitflow.sh (run: make link)"
  else
    pass "githooks/$_h matches lib/gitflow.sh"
  fi
done < <(bash "$REPO/lib/gitflow.sh" hooks)
# which hooks run in the repository doctor is started from (read only)
_hs_rc=0
_hs=$(bash "$REPO/lib/gitflow.sh" hooks-status 2>/dev/null) || _hs_rc=$?
case "$_hs_rc" in
  0) pass "hooks of this repository: nothing to do" ;;
  1) warn "hooks of this repository: see the next line below" ;;
  *) info "not in a git repository: no hooks to report" ;;
esac
[ "$_hs_rc" -gt 1 ] || printf '%s\n' "$_hs" | sed 's/^/    /'
info "other repositories: bash ~/.claude/lib/gitflow.sh hooks-status <repository>..."
unset _gh_cfg _h _hs _hs_rc
echo ""

# ────────────────────────────────────────────────────────────
# 5c. Scratchpad (BLK-021): Claude's tool outputs live under $TMPDIR; on a
# tmpfs with a per-user quota (systemd mounts /tmp with usrquota and caps
# each user at 80% of its size) one fat probe kills every session's shell.
# ────────────────────────────────────────────────────────────
echo "── Scratchpad ──"
_sp="${TMPDIR:-/tmp}"
_sp_fs=$(findmnt -no FSTYPE -T "$_sp" 2>/dev/null || echo "?")
_sp_opts=$(findmnt -no OPTIONS -T "$_sp" 2>/dev/null || true)
if [ "$_sp_fs" = tmpfs ] && printf '%s' "$_sp_opts" | grep -q usrquota; then
  warn "TMPDIR=$_sp is a tmpfs with a per-user quota — every session's shell dies when it fills (BLK-021). Launch claude with TMPDIR=\$HOME/.cache/claude-tmp"
else
  pass "TMPDIR=$_sp on $_sp_fs (no per-user tmpfs quota in the way)"
fi
unset _sp _sp_fs _sp_opts
echo ""

# ────────────────────────────────────────────────────────────
# 5d. Auto memory (BDR-125 phase 1): "autoMemoryEnabled": false, so a file
# left under ~/.claude/projects/<slug>/memory/ is never loaded again.
# ────────────────────────────────────────────────────────────
echo "── Auto memory ──"
if jq -e '.autoMemoryEnabled == false' "$HOME/.claude/settings.json" \
  >/dev/null 2>&1; then
  pass "active settings.json: autoMemoryEnabled false"
else
  warn "active settings.json: autoMemoryEnabled is not false — the \
auto-memory section loads every session (BDR-125 phase 1)"
fi
_am=$(automem_leftover_dirs "$HOME/.claude/projects")
if [ "$_am" -gt 0 ]; then
  warn "auto memory: $_am project dir(s) still hold files under ~/.claude/projects/*/memory/ (never loaded) — migrate them to the project registries, then remove them by hand"
else
  pass "auto memory: no leftover file under ~/.claude/projects/*/memory/"
fi
unset _am
echo ""

# ────────────────────────────────────────────────────────────
# 6. Token budget estimate
# ────────────────────────────────────────────────────────────
echo "── Token budget estimate ──"
# The passive footprint (CLAUDE.global.md + skill descriptions + plugin session-injects)
# loads into the CONTEXT WINDOW every session — it competes with the ~200k default
# context, NOT a per-session token quota (the old "~11k/5h budget" denominator was
# a category error → false "92% CRITICAL", LRN-047). Measured ~11.4k post-audit
# 2026-07-02 (LRN-088); the chars/4 sum below is a coarse proxy of that footprint.
# Thresholds: WARNING >15% of context (~30k), CRITICAL >25% (~50k).

CLAUDE_MD_CHARS=$(wc -c < "$REPO/CLAUDE.global.md" 2>/dev/null || echo 0)
CLAUDE_MD_TOKENS=$((CLAUDE_MD_CHARS / 4))

# Skill descriptions across the whole live catalog — every SKILL.md
# reachable through ~/.claude/skills/*/SKILL.md and
# ~/.claude/skills/pack-*/skills/*/SKILL.md, symlinks included
# (lib/doctor-skills.sh; catches a `|`/`>` block-scalar description that
# the old `grep '^description:' | head -1` counted as 0 chars, and a
# symlinked skill dir that the old `find -maxdepth 2` without `-L` missed).
read -r SKILL_COUNT SKILL_DESC_CHARS \
  < <(skill_catalog_stats "$HOME/.claude/skills")
SKILL_DESC_TOKENS=$((SKILL_DESC_CHARS / 4))

# Plugin passive cost estimates (tokens) — session-start injections and
# hook prompts that never show up as a skill description above. gstack,
# context7 (find-docs) and graphifyy dropped 2026-09-28 (skill-catalog
# prune); superpowers dropped the same day (tier 2, vendored instead):
# their skills sit under ~/.claude/skills and are already counted by the
# stats above — a separate constant here double-counted them.
PLUGIN_TOKENS=0
if detect_uiux_pro_max 2>/dev/null; then PLUGIN_TOKENS=$((PLUGIN_TOKENS + 670)); fi

TOTAL_TOKENS=$((CLAUDE_MD_TOKENS + SKILL_DESC_TOKENS + PLUGIN_TOKENS))
CONTEXT_WINDOW=200000   # Claude Code default context window (conservative; 1M is opt-in)
PCT=$((TOTAL_TOKENS * 100 / CONTEXT_WINDOW))

echo ""
echo "  CLAUDE.global.md:    ~${CLAUDE_MD_TOKENS}t"
echo "  Skill descriptions:  ~${SKILL_DESC_TOKENS}t  (${SKILL_COUNT} skills)"
echo "  Plugin passive cost: ~${PLUGIN_TOKENS}t  (active plugins)"
echo "  ─────────────────────────────────────────"
info "  Total:               ~${TOTAL_TOKENS}t  (re-measure after a catalog change; LRN-088)"
info "  Context window:      ${CONTEXT_WINDOW}t  (default; 1M opt-in)"
info "  Usage:               ~${PCT}% of context"
echo ""

if [ "$PCT" -gt 25 ]; then
  warn "CRITICAL: ~${PCT}% of the ${CONTEXT_WINDOW}t context — /plugin-check to disable unused plugins"
elif [ "$PCT" -gt 15 ]; then
  warn "WARNING: ~${PCT}% of the ${CONTEXT_WINDOW}t context — consider disabling unused toggle plugins"
else
  pass "Budget: ~${PCT}% of context (comfortable)"
fi

# Per-file breakdown (skill bodies — loaded on demand, shown for awareness)
if [ "$TOTAL_TOKENS" -gt 2000 ]; then
  info "Skill/agent bodies (loaded on demand, >200t each):"
  for f in "$HOME/.claude/skills/"*/SKILL.md "$HOME/.claude/agents/"*.md; do
    [ -f "$f" ] || continue
    size=$(wc -c < "$f" 2>/dev/null || echo 0)
    tokens=$((size / 4))
    if [ "$tokens" -gt 200 ]; then
      label=$(basename "$(dirname "$f")" 2>/dev/null)
      [ "$label" = "." ] && label=$(basename "$f")
      info "  ~${tokens}t  ${label}"
    fi
  done
fi

echo ""

# ────────────────────────────────────────────────────────────
# 7. File consistency
# ────────────────────────────────────────────────────────────
echo "── Consistency ──"

# Check gstack shared infrastructure symlinks
if [ -L "$HOME/.claude/skills/gstack/bin" ]; then
  pass "gstack/bin/ symlink OK"
else
  warn "gstack/bin/ symlink missing — run: bash link.sh"
fi
if [ -L "$HOME/.claude/skills/gstack/browse/dist" ]; then
  pass "gstack/browse/dist/ symlink OK"
else
  warn "gstack/browse/dist/ symlink missing — run: bash link.sh"
fi

# BDR-019 (2026-06-09) stripped disable-model-invocation repo-wide so the
# model/orchestrators can self-route. The old check required the key on
# every owned skill — permanent false-warn since. Inverted: warn if any
# owned skill REintroduces the key (regression watch on BDR-019).
PRESENT_DMI=()
for f in "$HOME/.claude/skills/"*/SKILL.md "$REPO"/skills/pack-*/skills/*/SKILL.md; do
  [ -f "$f" ] || continue
  dir=$(dirname "$f")
  # Skip external skills (symlinked directory or symlinked SKILL.md — not owned by this repo)
  [ -L "$dir" ] && continue
  [ -L "$f" ] && continue
  name=$(basename "$dir")
  if grep -q "disable-model-invocation" "$f" 2>/dev/null; then
    PRESENT_DMI+=("$name")
  fi
done
if [ ${#PRESENT_DMI[@]} -eq 0 ]; then
  pass "No owned skill carries disable-model-invocation (BDR-019)"
else
  warn "Owned skills reintroduce disable-model-invocation (BDR-019 regression): ${PRESENT_DMI[*]}"
fi

# Check expected skills are present. Repo-owned skills only: gstack skills
# ship in three packs (pack-gstack-dev/-browser/-design; on by manifest
# default = full, off per project or conversation by a profile) and live
# under skills/pack-gstack-*/skills/<n>, while the check below reads
# $HOME/.claude/skills/<n>/SKILL.md, so they are excluded here.
EXPECTED_SKILLS=(
  "analyze" "doc" "init-project" "onboard" "plugin-check"
  "refactor" "ship-feature" "status"
)
MISSING_SKILLS=()
for skill in "${EXPECTED_SKILLS[@]}"; do
  if [ ! -f "$HOME/.claude/skills/${skill}/SKILL.md" ]; then
    MISSING_SKILLS+=("${skill}/")
  fi
done
if [ ${#MISSING_SKILLS[@]} -eq 0 ]; then
  pass "All ${#EXPECTED_SKILLS[@]} expected skills present (${EXPECTED_SKILLS[*]})"
else
  warn "Missing skills: ${MISSING_SKILLS[*]} — run: bash link.sh"
fi

# Check expected agents are present
EXPECTED_AGENTS=(
  "analyzer" "interviewer" "plugin-advisor" "doc-syncer"
  "refactorer" "scaffolder" "onboarder" "status-reporter"
)
MISSING_AGENTS=()
for agent in "${EXPECTED_AGENTS[@]}"; do
  if [ ! -f "$HOME/.claude/agents/${agent}.md" ]; then
    MISSING_AGENTS+=("${agent}.md")
  fi
done
if [ ${#MISSING_AGENTS[@]} -eq 0 ]; then
  pass "All 8 agents present (analyzer, interviewer, plugin-advisor, doc-syncer, refactorer, scaffolder, onboarder, status-reporter)"
else
  warn "Missing agents: ${MISSING_AGENTS[*]} — run: bash link.sh"
fi

# Check CRLF — portable: grep -P not available on macOS BSD grep
CRLF_FILES=()
for f in "$REPO"/*.md "$REPO"/agents/*.md "$REPO"/skills/*/SKILL.md "$REPO"/skills/pack-*/skills/*/SKILL.md; do
  [ -f "$f" ] || continue
  if grep -c $'\r' "$f" 2>/dev/null | grep -q "^[^0]"; then
    CRLF_FILES+=("$(basename "$f")")
  fi
done
if [ ${#CRLF_FILES[@]} -eq 0 ]; then
  pass "No CRLF line endings detected"
else
  warn "CRLF detected in: ${CRLF_FILES[*]}"
fi

echo ""

# ── seo-data (GSC/CrUX data layer) — non-fatal ──
ENVF="$HOME/.claude/.env"
if grep -qE '^[[:space:]]*(export[[:space:]]+)?CRUX_API_KEY=.' "$ENVF" 2>/dev/null; then
  pass "seo-data: CRUX_API_KEY present"
else
  warn "seo-data: CRUX_API_KEY absent in ~/.claude/.env — /seo FULL falls back to lab PageSpeed"
fi
STORE="$HOME/.claude/seo-data/tokens.json"
if [ -f "$STORE" ]; then
  N=$(python3 "$REPO/lib/seo-data/tokenstore.py" list --file "$STORE" 2>/dev/null | grep -o '"label"' | wc -l)
  pass "seo-data: $N Google account(s) connected"
else
  warn "seo-data: no Google account connected (run: make seo-connect) — GSC data disabled"
fi

# ────────────────────────────────────────────────────────────
# Summary
# ────────────────────────────────────────────────────────────
echo "═══════════════════════════════════════════"
if [ "$ERRORS" -gt 0 ]; then
  echo -e "${RED}  $ERRORS error(s)${NC}, ${YELLOW}$WARNS warning(s)${NC}"
  echo ""
  echo "  Fix: cd $REPO && bash link.sh && bash install-plugins.sh"
  exit 1
elif [ "$WARNS" -gt 0 ]; then
  echo -e "  ${GREEN}No errors${NC}, ${YELLOW}$WARNS warning(s)${NC}"
else
  echo -e "  ${GREEN}All checks passed ✓${NC}"
fi
echo ""
