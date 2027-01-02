#!/usr/bin/env bash
# Symlink this repo into ~/.claude/
set -euo pipefail

REPO="$(cd "$(dirname "$0")" && pwd)"
CLAUDE="$HOME/.claude"
CHANGED=0

mkdir -p "$CLAUDE"

link_file() {
  local src="$1" dst="$2"
  if [ -L "$dst" ] && [ "$(readlink "$dst")" = "$src" ]; then
    return  # already correct
  fi
  ln -sf "$src" "$dst"
  CHANGED=$((CHANGED + 1))
}

link_file "$REPO/CLAUDE.global.md" "$CLAUDE/CLAUDE.md"

# settings.json is built, a real file. Without jq nothing can be built: the
# link brings the refusals and the hooks, unless a real file is in place.
SETTINGS_RC=0
# shellcheck source=lib/settings-files.sh
. "$REPO/lib/settings-files.sh"
MIGRATED="$CLAUDE/settings-backups/migrated"
# The note of settings-build.sh: a plain file that holds 1, and nothing else,
# gives the word. Without any note the content says whether a file is new.
migrated() {
  [ -f "$MIGRATED" ] && [ ! -L "$MIGRATED" ] \
    && [ "$(cat "$MIGRATED" 2>/dev/null)" = 1 ]
}
noted() { [ -e "$MIGRATED" ] || [ -L "$MIGRATED" ]; }

# A real file holding nothing of the person: {}, or what the first login leaves.
new_text() {   # <active file>
  local empty='^[{]("theme":"[^"\]*")?[}]$'
  [ ! -L "$1" ] && [[ "$(tr -d ' \t\r\n' < "$1")" =~ $empty ]]
}

# Without jq nothing is read: a configuration that exists is a file of its own,
# or not what is committed. It waits for its first build.
existing_config() {   # <active file>
  [ -e "$1" ] && ! migrated || return 1
  ! noted || return 0
  ! new_text "$1" || return 1
  [ "$1" -ef "$REPO/settings.json" ] && [ -e "$REPO/.git" ] || return 0
  ! git -C "$REPO" diff --quiet HEAD -- settings.json 2>/dev/null
}

say_first() {   # what to run once jq is there
  local self
  self="$(printf %q "$REPO/lib/settings-build.sh")"
  echo "⚠️  jq not found, and the first build on this machine waits for your" \
    "decision: install it, then bash $self preview, then bash $self" \
    "build --first"
}

# Claude Code loads nothing of a file that is no strict JSON or holds a wrong
# type: read as the build reads it. Only a clear answer says so: without a jq
# that reads, nothing can be said of it.
base_sound() {
  local to="$REPO/settings.json"
  [ "$(echo 1 | jq . 2>/dev/null)" = 1 ] || return 0
  jq -s . "$to" >/dev/null 2>&1 && strict_json "$to" || return 1
  [ "$(jq -r -L "$REPO/lib" 'include "settings-report";
    wrong_places == []' "$to" 2>/dev/null)" != false ]
}

link_base() {   # <active file>: where nothing is in place
  link_file "$REPO/settings.json" "$1"
  base_sound || echo "⚠️  $REPO/settings.json holds a wrong type or cannot be" \
    "read: Claude Code may not load it until the base is corrected"
}

# A refused build must not leave a machine without protections: a link to
# another file than the repository's is replaced. Before the first build, such
# a link is the person's configuration, and stays; and a base that would not
# load takes the place of nothing.
replace_elsewhere() {   # <active file>
  if [ -e "$1" ] && ! migrated; then
    echo "⚠️  $1 points to $(readlink "$1"): left as it is, the" \
      "protections of $REPO/settings.json are not in it until the first build"
    return
  fi
  if [ -e "$1" ] && ! base_sound; then
    echo "⚠️  $1 points to $(readlink "$1"): left as it is," \
      "$REPO/settings.json holds a wrong type or cannot be read: correct it," \
      "then make link"
    return
  fi
  echo "⚠️  $1 pointed to $(readlink "$1"): now a link to" \
    "$REPO/settings.json, the other file is not touched"
  link_base "$1"
}

# A real file left alone may lack what the base refuses.
say_unprotected() {   # <active file>
  local until="the first build"
  case "$SETTINGS_RC" in 0|5) return 0 ;; 6) ;;
    *) until="a build goes through" ;; esac
  [ -f "$1" ] && [ ! -L "$1" ] || return 0
  echo "⚠️  $1: left as it is, the protections of $REPO/settings.json may be" \
    "missing in it until $until"
}

link_settings() {
  local dst="$CLAUDE/settings.json"
  if command -v jq >/dev/null 2>&1; then
    bash "$REPO/lib/settings-build.sh" build || SETTINGS_RC=$?
  elif existing_config "$dst"; then
    say_first; SETTINGS_RC=6
  elif [ -f "$dst" ] && [ ! -L "$dst" ]; then
    echo "⚠️  jq not found: $dst not rebuilt, install it, then make link"
    SETTINGS_RC=1
  else
    # A link to elsewhere would keep that file's lack of protections.
    link_file "$REPO/settings.json" "$dst"
    echo "⚠️  jq not found: settings.json linked, not built: install it," \
      "then make link"
  fi
  # Nor with no file at all.
  if [ -L "$dst" ] && [ ! "$dst" -ef "$REPO/settings.json" ]; then
    replace_elsewhere "$dst"
  elif [ ! -e "$dst" ]; then link_base "$dst"; fi
  say_unprotected "$dst"
}
link_settings

# Global git hooks (BDR-095): githooks/ is generated from lib/gitflow.sh so it
# never drifts from the per-repo .githooks/ the lib writes, and git's GLOBAL
# core.hooksPath points at ~/.claude/githooks → every repo on this machine is
# protected and auto-pushed, even one that never ran gitflow init. A repo's
# own local core.hooksPath still wins (git precedence), which is what the
# session-start reconcile is for.
# The tilde is stored literally on purpose: git expands `~` in core.hooksPath
# itself, so the setting stays valid on any machine and for any HOME.
# shellcheck disable=SC2088
_gh_before=$(git config --global core.hooksPath 2>/dev/null || true)
# shellcheck disable=SC2088
bash "$REPO/lib/gitflow.sh" global-hooks "$REPO/githooks" '~/.claude/githooks'
# shellcheck disable=SC2088
if [ "$_gh_before" != '~/.claude/githooks' ]; then
  echo "🪝 git config --global core.hooksPath ~/.claude/githooks (was: ${_gh_before:-unset})"
  CHANGED=$((CHANGED + 1))
fi
unset _gh_before

for item in hooks githooks agents skills lib templates rules; do
  target="$CLAUDE/$item"
  if [ -L "$target" ]; then
    if [ "$(readlink "$target")" = "$REPO/$item" ]; then
      continue  # already correct
    fi
    rm -f "$target"
  elif [ -d "$target" ]; then
    echo "⚠️  ~/.claude/$item is a real directory. Rename or remove it, then re-run link.sh."
    continue
  fi
  ln -sf "$REPO/$item" "$target"
  CHANGED=$((CHANGED + 1))
done

# GStack skills are tracked links under skills/pack-gstack-*/skills/<n>
# -> skills-external/gstack/<n> (packs, BDR-134),
# PLUS a shared helper tree at skills/gstack/ mirroring every asset the
# skills hardcode (bin/, browse/dist/, ETHOS.md, …) that a per-skill
# symlink never exposes — see lib/gstack-links.sh. The helper tree
# never contains a SKILL.md at any depth, so it never duplicates a
# per-skill entry the way a flat `skills/gstack -> skills-external/gstack`
# link used to (removed by the lib's own stale-symlink guard).
# shellcheck source=lib/gstack-links.sh disable=SC1091
source "$REPO/lib/gstack-links.sh"
if [ -d "$REPO/skills-external/gstack" ]; then
  n=$(link_gstack_helpers "$REPO/skills-external/gstack" \
    "$CLAUDE/skills/gstack")
  CHANGED=$((CHANGED + n))
else
  echo "⚠️  GStack submodule not found — run: git submodule update --init"
fi

# impeccable is NOT here: it lives in skills-external/impeccable (moved
# there by install-plugins.sh Step 8d) and pack-design links it.
# The design and scroll skills are pack symlinks now (skills/pack-*).
EXTERNAL_SKILLS=(observability-and-instrumentation deprecation-and-migration
  ci-cd-and-automation brainstorming writing-plans
  subagent-driven-development test-driven-development
  requesting-code-review using-git-worktrees writing-skills chrome-extensions)
for _ext_skill in "${EXTERNAL_SKILLS[@]}"; do
  if [ -d "$REPO/skills-external/$_ext_skill" ]; then
    if [ -L "$CLAUDE/skills/$_ext_skill" ] && [ "$(readlink "$CLAUDE/skills/$_ext_skill")" = "$REPO/skills-external/$_ext_skill" ]; then
      : # already correct
    else
      ln -sf "$REPO/skills-external/$_ext_skill" "$CLAUDE/skills/$_ext_skill"
      CHANGED=$((CHANGED + 1))
    fi
  else
    echo "⚠️  $_ext_skill not found — run: make plugin"
  fi
done

# External skills installed via `npx skills add` live under
# $HOME/.agents/skills/. We symlink them into $REPO/skills/ with
# absolute paths so the link stays valid regardless of where the
# repo is cloned (relative ../../ paths broke on repos deeper than
# one level below $HOME).
NPX_EXTERNAL_SKILLS=(darwin-skill)
for _ext in "${NPX_EXTERNAL_SKILLS[@]}"; do
  _target="$HOME/.agents/skills/$_ext"
  _link="$REPO/skills/$_ext"
  if [ ! -d "$_target" ]; then
    echo "⚠️  $_ext not installed at $_target — run: make plugin"
    continue
  fi
  if [ -L "$_link" ] && [ "$(readlink "$_link")" = "$_target" ]; then
    continue
  fi
  rm -f "$_link"
  ln -sf "$_target" "$_link"
  CHANGED=$((CHANGED + 1))
done

# ── Local secrets: repo/.env -> ~/.claude/.env ──────────────
# Real key lives in ~/.claude/.env (source of truth, outside the repo so the
# secret never enters the git tree). The repo reaches it via a symlink that
# `source "$REPO/.env"` follows transparently. Never creates/copies/prints it.
link_env() {
  local home_env="$CLAUDE/.env" repo_env="$REPO/.env"
  if [ ! -f "$home_env" ]; then
    echo "⚠️  $home_env missing — create it (the repo never stores the secret):"
    echo "       cp \"$REPO/.env.example\" \"$home_env\" && \"\${EDITOR:-nano}\" \"$home_env\""
    return
  fi
  if [ -L "$repo_env" ]; then
    [ "$(readlink "$repo_env")" = "$home_env" ] && return
    ln -sf "$home_env" "$repo_env"; CHANGED=$((CHANGED + 1))
  elif [ ! -e "$repo_env" ]; then
    ln -sf "$home_env" "$repo_env"; CHANGED=$((CHANGED + 1))
  else
    echo "⚠️  $repo_env is a real file, not a symlink."
    echo "    If it holds your secret:  mv \"$repo_env\" \"$home_env\"  then re-run link.sh"
    echo "    Otherwise remove it so link.sh can link to $home_env."
  fi
}
link_env

# ── rtk config: lib/rtk-config.toml -> the path `rtk config` reports ──
# Never fails the script, never overwrites a user file, prints its own lines
# (the link lies outside ~/.claude/, so CHANGED is not touched).
rtk_config_bin() {
  local c
  if c="$(command -v rtk)"; then echo "$c"; return 0; fi
  for c in "$HOME/.cargo/bin/rtk" "$HOME/.local/bin/rtk"; do
    if [ -x "$c" ]; then echo "$c"; return 0; fi
  done
  return 0
}
link_rtk_config() {
  local src="$REPO/lib/rtk-config.toml" bin dst target err
  bin="$(rtk_config_bin)"
  if [ -z "$bin" ]; then
    echo "⚠️  rtk not found: rtk config not linked (make plugin links it, else re-run make link)"
    return 0
  fi
  dst="$("$bin" config 2>/dev/null | sed -n '1s/^Config: //p' || true)"
  case "$dst" in
    /*/config.toml) ;;
    *) echo "⚠️  rtk reports no config path: rtk config not linked"; return 0 ;;
  esac
  if [ -L "$dst" ]; then
    target="$(readlink "$dst")"
    # Only a dangling link to a moved checkout's rtk-config.toml is ours to replace.
    if [ "$target" != "$src" ] &&
       { [ -e "$dst" ] || [ "${target%/lib/rtk-config.toml}" = "$target" ]; }; then
      echo "⚠️  $dst exists (link to $target, not our link): kept."
      echo "    Merge its tables into lib/rtk-config.toml, move it away, re-run make link."
      return 0
    fi
  elif [ -e "$dst" ]; then
    echo "⚠️  $dst exists (real file, not our link): kept."
    echo "    Merge its tables into lib/rtk-config.toml, move it away, re-run make link."
    return 0
  fi
  if [ "$(readlink "$dst" 2>/dev/null || true)" != "$src" ]; then
    if ! { mkdir -p "$(dirname "$dst")" && ln -sf "$src" "$dst"; }; then
      echo "⚠️  cannot link $dst: rtk config not linked"
      return 0
    fi
    echo "🔗 rtk config linked: $dst"
  fi
  # A config rtk rejects costs default limits AND the recall marker: drop it.
  if ! err="$("$bin" config 2>&1 >/dev/null)"; then
    rm -f "$dst"
    echo "⚠️  rtk rejects lib/rtk-config.toml: link removed, rtk is back on its own defaults."
    echo "    ${err}"
    echo "    Fix lib/rtk-config.toml, then re-run make link."
  fi
  return 0
}
link_rtk_config

# ── bun and rtk: ~/.local/bin/<name> -> the folder of their installer ──
# ~/.local/bin is where Claude Code itself is installed, so on the PATH of its
# shells. ~/.bun/bin and ~/.cargo/bin are not: hand-managed shell profiles lose
# them (LRN-036 class), an installer that sources them sees nothing wrong, and
# Claude's tool shell never finds the tool (BLK-016: rtk compressed 6 of 5070
# commands over 30 days). A file that is not ours is kept.
bash "$REPO/lib/tools.sh" link \
  || echo "⚠️  lib/tools.sh failed: bun and rtk links not checked"

if [ "$CHANGED" -eq 0 ]; then
  echo "✅ All symlinks already up to date."
else
  echo "✅ $CHANGED symlink(s) updated in ~/.claude/"
fi
echo "   Next: bash install-plugins.sh"
# Said last, so that it is read: everything above was done all the same.
case "$SETTINGS_RC" in
  0) ;;
  5) echo "⚠️  settings.json written, something still waits, see above" >&2
    exit 1 ;;
  6) echo "❌ settings.json was left as it is: the first build on this machine" \
    "waits for your decision, see above" >&2; exit 1 ;;
  *) echo "❌ settings.json was not rebuilt, see above" >&2; exit 1 ;;
esac
