# Migration guides

## `.claude/` restructure (2026-04-23)

The claude-config layout moved task tracking, memory registries, and audit
reports out of scattered roots (`tasks/`, `SEO.md`, `HARDEN.md`, etc.) into
a single governance root: `.claude/{tasks,memory,audits}/`.

This guide walks through the migration for **existing projects** that use
claude-config skills and were onboarded before this change.

---

### TL;DR — full migration in one block

Run from the project root. Inspect the output before committing.

```bash
# 1. Create the new directory layout
mkdir -p .claude/tasks .claude/memory .claude/audits

# 2. Move task files
[ -d tasks ] && {
  for f in tasks/*.md; do
    [ -f "$f" ] || continue
    case "$(basename "$f")" in
      LESSONS.md)
        # Deprecated - content goes into learnings.md (see step 3)
        mv "$f" .claude/tasks/LESSONS.legacy.md
        ;;
      AUDIT_GOOD.md|AUDIT_ISSUES.md|AUDIT_PROPOSALS.md|ONBOARD_REPORT.md)
        mv "$f" ".claude/audits/$(basename "$f")"
        ;;
      *)
        mv "$f" ".claude/tasks/$(basename "$f")"
        ;;
    esac
  done
  # Remove the empty tasks/ dir if nothing's left
  rmdir tasks 2>/dev/null
}

# 3. Move orphan audit reports from project root
for f in SEO.md GEO.md HARDEN.md VALIDATE.md BUGS-FOUND.md; do
  [ -f "$f" ] && mv "$f" ".claude/audits/$f"
done

# 4. Seed the 5 memory registries from the shipped templates
#    (only if they don't exist yet - never overwrite real content)
for reg in decisions learnings blockers journal evals; do
  target=".claude/memory/${reg}.md"
  src="$HOME/.claude/templates/memory/${reg}.md"
  if [ ! -f "$target" ] && [ -f "$src" ]; then
    cp "$src" "$target"
    echo "✅ Created $target"
  elif [ -f "$target" ]; then
    echo "⏭️  Kept existing $target"
  else
    echo "⚠️  Template missing: $src"
  fi
done

# 5. If LESSONS.legacy.md had useful entries, convert each one with
#    `bash ~/.claude/lib/memory.sh add learning --title … --body-file …`, then delete LESSONS.legacy.md

# 6. Update .gitignore - see "Gitignore patch" section below
#    (`bash ~/.claude/lib/gitflow.sh reconcile` appends only the missing
#    template lines and never rewrites project rules.)

# 7. Update CLAUDE.md - see "CLAUDE.md patch" section below

# 8. Verify
git status
git check-ignore -v .claude/memory/decisions.md .claude/tasks/TODO.md 2>&1
```

---

### Gitignore patch

If your project's `.gitignore` contains a bare `.claude/` rule, it will ignore
every memory/tasks/audit file you just created. Replace that line with:

```gitignore
# Local project config (per-machine)
.claude/*
!.claude/tasks/
!.claude/memory/
!.claude/audits/
!.claude/settings.json
!.claude/deploy/
# These stay ignored (per-machine state)
.claude/settings.local.json
.claude/agent-memory/
.claude/gstack/
.claude/deploy/PENDING.json
.claude/deploy/NEXT.sh
```

Verify after edit:

```bash
# These MUST be trackable (exit 1)
git check-ignore .claude/memory/decisions.md .claude/tasks/TODO.md .claude/audits/

# These MUST still be ignored (exit 0)
git check-ignore .claude/settings.local.json .claude/agent-memory/
```

---

### CLAUDE.md patch

If your project's `CLAUDE.md` references `tasks/LESSONS.md` / `tasks/TODO.md`,
update the `## Session start`, `## Workflow`, `## After code changes`, and
`## Task tracking` sections to use `.claude/tasks/TODO.md` and reference the
5 memory registries.

Fastest route: run `/onboard` on the project (safe, won't overwrite existing
CLAUDE.md — it will merge). Otherwise, apply this diff manually:

```diff
 ## Session start
-1. Read `tasks/LESSONS.md` — apply all lessons before touching anything.
-2. Read `tasks/TODO.md` — understand current state.
-3. If neither exists, create both before starting.
+1. Read `.claude/memory/` — the 5 registries (decisions, learnings, blockers, journal, evals).
+2. Read `.claude/tasks/TODO.md` — understand current state.
+3. If missing, create from `~/.claude/templates/memory/`.
```

Add a new section referencing the registries (full template in
`~/.claude/CLAUDE.md` — copy the `## Memory registries (.claude/memory/)` block).

---

### What gets committed vs ignored

| Path | Committed? | Reason |
|------|-----------|--------|
| `.claude/tasks/*.md` | ✅ yes | Shared project backlog |
| `.claude/memory/*.md` | ✅ yes | Shared decisions/learnings/blockers |
| `.claude/audits/*.md` | ✅ yes | Snapshot of project state — version-able |
| `.claude/settings.json` | ✅ yes | Shared project config |
| `.claude/deploy/*.md` | ✅ yes | Deploy runbook + incidents |
| `.claude/settings.local.json` | 🚫 no | Per-machine overrides |
| `.claude/agent-memory/` | 🚫 no | Per-session agent state |
| `.claude/deploy/PENDING.json`, `NEXT.sh` | 🚫 no | Per-deploy transient state |

---

### Post-migration sanity check

```bash
# 1. No legacy tasks/ dir left
[ -d tasks ] && echo "⚠️ tasks/ still exists" || echo "✅ tasks/ gone"

# 2. No orphan audit files at project root
for f in SEO.md GEO.md HARDEN.md VALIDATE.md BUGS-FOUND.md; do
  [ -f "$f" ] && echo "⚠️ $f still at root"
done

# 3. Structure in place
ls .claude/tasks .claude/memory .claude/audits

# 4. Git sees the new files as trackable
git status -u .claude/ --short
```

All four checks should be clean before committing the migration.

---

### If anything goes wrong

- The migration block only uses `mv`, not `rm` — nothing is deleted.
- Old `LESSONS.md` is preserved as `LESSONS.legacy.md` — review it, copy
  meaningful entries into `.claude/memory/learnings.md` (with `LRN-XXX` IDs),
  then delete.
- To undo: `git checkout .` before commit.

---

## Upgrading an existing machine to 2.0.0

2.0.0 removes components that 1.x installed. `make plugin` installs their replacements; the leftovers go by hand.

```bash
git pull --recurse-submodules
make plugin     # vendors the 7 superpowers skills (Step 8e), installs the Higgsfield and 21st CLIs (8.6, 8.7), re-runs link.sh (10)
claude plugin uninstall superpowers@superpowers-marketplace   # once, if the plugin is still cached
make doctor
```

- **Superpowers**: the plugin is gone. Its 7 wired skills are vendored at v6.4.1 and always on. The 8 other skills and the session-start injection are not replaced.
- **Magic MCP**: replaced by the `21st` CLI (`21st login`, no API key). If 1.x registered the `magic` server, remove it from `~/.claude.json` and drop `MAGIC_API_KEY` from `~/.claude/.env`. Nothing reads them any more.
- **Git hooks in every repo**: `link.sh` sets git's global `core.hooksPath` to `~/.claude/githooks`. Every repo on the machine now gets the gitflow pre-commit guard and pushes each commit as it lands. For a foreign clone: `git config gitflow.protect false` and `git config gitflow.autopush false`.
- **Default profile**: a project with no local profile runs the manifest defaults (= `full`). Check with `bash ~/.claude/lib/profile.sh current` from the project. Nine gstack skills (`ship`, `land-and-deploy`, `setup-deploy`, `autoplan`, `context-save`, `learn`, `careful`, `guard`, `design-shotgun`) left every profile and are denylisted.
- **Higgsfield**: installed, off by default. Nothing to do until you enable it.

### Profiles and packs (2026-11)

Run on every machine that pulls this version (the live tree may still be in
an old profile). Run steps 1 and 2 before any commit on that machine: the
removed `.gitignore` lines expose the old links as untracked files. Step 3
is the only one that removes a real directory (`make plugin` replaces
`skills-external/impeccable` on a refresh); steps 1 and 2 use `mv`, never
`rm -r`.

1. From the clone root. `~/.claude` is a real directory of symlinks into
   the clone, not the clone itself, so resolve the root first. `git pull
   --autostash` (a plain `git pull` aborts when `settings.json` is modified
   locally and the incoming commits touch it; autostash keeps what the
   interface wrote there while `~/.claude/settings.json` was a link), then restore from HEAD the user-scope plugins the old
   `profile.sh` had toggled (`enabledPlugins`) and `skillOverrides`. Never
   `git checkout -- settings.json`: it would drop your UI writes.

   ```bash
   ep= next=
   root="$(dirname "$(readlink -f ~/.claude/CLAUDE.md)")"
   [ -n "$root" ] && [ -f "$root/lib/profile.sh" ] && cd "$root" \
     || { echo "no clone root"; false; } \
     && git pull --autostash \
     && ep="$(mktemp)" \
     && git show HEAD:settings.json \
       | jq -e '{enabledPlugins, skillOverrides}
         | select((.enabledPlugins | type) == "object")' > "$ep" \
     && next="$(mktemp)" \
     && jq --slurpfile ep "$ep" '.enabledPlugins = $ep[0].enabledPlugins
         | if $ep[0].skillOverrides == null then del(.skillOverrides)
           else .skillOverrides = $ep[0].skillOverrides end' \
       settings.json > "$next" \
     && jq -e . "$next" >/dev/null && [ -s "$next" ] \
     && cp "$next" settings.json
   rm -f "$ep" "$next"
   ```

   Every command is chained with `&&` so that a failed step never reaches
   `cp`, which writes the tracked `settings.json`, the live one while
   `~/.claude/settings.json` is still a link; a failure prints `no clone root` or stops the chain
   without closing your shell. `ep= next=` comes first so the final `rm -f`
   never removes a file an earlier run named. The first `jq -e` produces
   nothing, and fails, when HEAD's `enabledPlugins` is not an object (a
   null would wipe every plugin); a HEAD without `skillOverrides` removes
   the key instead of writing a null. `jq -e .` and `[ -s ]` refuse an
   invalid or empty result (an empty file would drop the plugins, the deny
   rules and the hooks).

   If the autostash pop conflicts, `settings.json` holds conflict markers:
   the second `jq` then fails closed and nothing is copied. Resolve the
   markers (`git stash list` shows the kept stash) before re-running step 1.

2. Old layout. List the flat links first, then remove the links of
   `skills-disabled/` and the links of `skills/` that are not kept
   (model-router, darwin-skill, the seven superpowers, the agent-skills
   trio). If `skills/impeccable` or `skills-disabled/impeccable` is a real
   directory, `mv` it to `skills-external/impeccable` (never `rm`). It
   re-derives `$root`, so it also runs in a new shell; `mkdir -p
   skills-disabled` lets a machine that never had that dir pass the same
   chain, and `rmdir` removes it at the end. The trailing slash and
   `-mindepth 1` keep `find` from matching the start point, which is itself
   a symlink in `~/.claude`.

   ```bash
   root="$(dirname "$(readlink -f ~/.claude/CLAUDE.md)")"
   [ -f "$root/lib/profile.sh" ] && cd "$root" \
     || { echo "no clone root"; false; } \
     && mkdir -p skills-disabled skills-external \
     && find skills/ skills-disabled/ -mindepth 1 -maxdepth 1 -type l \
     && for d in skills skills-disabled; do
          if [ -d "$d/impeccable" ] && [ ! -L "$d/impeccable" ] \
              && [ ! -e skills-external/impeccable ]; then
            mv "$d/impeccable" skills-external/impeccable
          fi
        done \
     && find skills-disabled/ -mindepth 1 -maxdepth 1 -type l -delete \
     && find skills/ -mindepth 1 -maxdepth 1 -type l \
          ! -name model-router ! -name darwin-skill \
          ! -name observability-and-instrumentation \
          ! -name deprecation-and-migration ! -name ci-cd-and-automation \
          ! -name brainstorming ! -name writing-plans \
          ! -name subagent-driven-development ! -name test-driven-development \
          ! -name requesting-code-review ! -name using-git-worktrees \
          ! -name writing-skills -delete \
     && rmdir skills-disabled && rm -f .active-profile
   ```

3. From `$root`: `make link` (link.sh no longer links the design and scroll skills flat, and now builds `settings.json`: read "Personal preferences" first),
   `make plugin` (fills `skills-external/`; impeccable ends in
   `skills-external/impeccable`).
4. `~/.bashrc`: delete `dtach_claude()` and `alias cc='dtach_claude'` (the
   alias would shadow the function and drop the profile argument); add
   `[ -f "$HOME/.claude/lib/cc.sh" ] && . "$HOME/.claude/lib/cc.sh"`. New
   shell. `cc <name>` behaves as before; `cc <name> web` starts a conversation
   under `lib/profiles/web.json`.
5. Per project: `bash ~/.claude/lib/profile.sh set <profile>` then
   `/reload-plugins`. `lib/toggle-external.sh` is gone (`profile.sh enable
   higgsfield` replaces it).
6. `make doctor` until no warn; `make test`.

## Memory registries v2 (2026-10-28)

A v2 registry is the same `.claude/memory/<name>.md` file, versioned and pushed with the code, with `format: 2` in its frontmatter and no `## Index`. The session banner line `registry v1: N file(s) (memory.sh check)` flags a project still on v1. v1 stays readable and writable (lenient), and the `check --staged` chokepoint skips it.

To migrate, run `bash ~/.claude/lib/memory.sh -C <project> upgrade` on a clean `.claude/memory`, then commit through `/commit-change` when headings were rewritten (memory-commit refuses heading rewrites by design). `upgrade` refuses a registry with duplicate IDs or a non-table Index and leaves the file untouched: a human renumbers or converts first. A v1 blocker closure is carried over only from a `Status`/`Statut` label holding a single closed word that is not negated (`Status: not resolved yet` holds none). A blocker or decision whose `## Index` cell disagrees with a one-word `Status`/`Statut` label in its body keeps the body word, written as its dated `upgrade` status line, and stderr names the dropped Index cell; an Index `superseded` or `deprecated` still wins. A blocker the v1 reader closed through prose, a mixed or a negated Status line is named with its v1 line and the whole run is refused (rc 2, file untouched). Record its real status with `bash ~/.claude/lib/memory.sh -C <project> status <ID> "<word>, …"` (the leading word decides), then re-run `upgrade`.

## Auto memory off (2026-10-29)

`settings.json` now sets `"autoMemoryEnabled": false`, so Claude Code no longer loads `~/.claude/projects/<slug>/memory/`. Anything left there is knowledge no session reads. `make doctor` (section "Auto memory") counts the project dirs that still hold files. For each one, move what is worth keeping into that project's registries with `bash ~/.claude/lib/memory.sh -C <project> add <kind> --title … --body-file …` (give `--body-file` an absolute path: `-C` changes into the project before the file is read), then delete the leftover dir by hand.

## Claude.ai-synced skills off (2026-11-09)

`settings.json` now sets the claude.ai-synced skills to `"off"` in `skillOverrides`. The change was measured on Claude Code 2.1.319: run `claude --version` on a machine before pulling it there. A project that uses one of those skills brings it back with `{"skillOverrides": {"<name>": "on"}}` in its `.claude/settings.local.json`.

## Upgrading to 3.0.0

3.0.0 removes the typed `/effort-*` commands and narrows what Claude runs without asking. Run the machine steps of "Profiles and packs (2026-11)" in the 2.0.0 section first: they cover the pull, `make link`, `make plugin` and `make doctor`. Then check the items below.

- **Effort commands removed**: `/effort-low` through `/effort-max` no longer exist, nor do `lib/effort-pins.sh`, `lib/effort-pins.txt` and `lib/model-check.sh`. Type `ultrathink` in a prompt to raise one turn's effort, or `/route effort=max` to hold it until `/route clear`. The model-router rows now set each skill's model and effort. With the router off, a skill that goes through `lib/model-gate.md` stops and names `/route on`.
- **Profiles**: `skills-disabled/`, `lib/toggle-external.sh`, the `.profile` files, `.active-profile` and `make profile-reset` are gone. A profile is now a `lib/profiles/<name>.json` settings fragment; `backend` became `dev` and `web-full` became `full`. Re-set each project with `bash ~/.claude/lib/profile.sh set <profile>`, and turn Higgsfield on with `bash ~/.claude/lib/profile.sh enable higgsfield`.
- **Code edits run inside a skill**: model-router redirects a main-loop Edit or Write of a code file (config included) to `/hotfix`, `/feat`, `/bugfix` or `/ship-feature`. Markdown, `.txt`, `docs/` and the project's `.claude/` stay free, sub-agents write freely, and a typed `/route` lifts the redirect.
- **Merges ask**: `gitflow.sh finish` and `git merge` raise a permission prompt every time, `/close` and `/capitalize` included. Declining stops the flow with "nothing merged, branch kept". `sh -c` and its flag forms (`bash -lc`, `dash -c`), a bare `bash` or `sh` fed by a heredoc, `bash <(…)` and `/bin/sh`, `/bin/bash`, `/usr/bin/env sh|bash` ask too.
- **`gitflow.*` keys are yours alone**: Claude can no longer read or write them through `git config`, `git -c` or the git config env overrides, nor Edit `.git/config`, `.gitconfig` or `~/.config/git/config`. A custom skill that read `gitflow.autopush` through `git config` calls `bash ~/.claude/lib/gitflow.sh push-mode` instead; it prints `auto`, `manual` or `invalid`.
- **Commits on `main` and `develop`**: the pre-commit exemption shrank from all of `.claude/**` to `.claude/memory/`, `.claude/tasks/`, `.claude/audits/`, `.claude/deploy/` and `.githooks/`. A commit there that touches `.claude/rules/`, `.claude/settings.json`, agents or skills is blocked: branch first. The global hooks update at `make link`, a project's own `.githooks/` at its next session start.
- **Invalid `gitflow.autopush` value**: anything but unset, `true` or `false` now pushes nothing, where it used to push. `bash ~/.claude/lib/gitflow.sh push-mode` prints `invalid` in that case; fix the value by hand. A project with committed `.githooks/` keeps its old hooks until a session start rewrites them: commit that refresh so other clones get it.

Also part of 3.0.0, each with its own section above: "Memory registries v2" (optional), "Auto memory off" and "Claude.ai-synced skills off" (check `claude --version` before pulling).

## Personal preferences

`~/.claude/settings.json` is no longer a link to the clone. `make link` builds it, a real file: the `settings.json` of the clone's last commit, plus `~/.claude/settings.personal.json`, plus what still waits for your decision. A change of the shared file therefore acts after `make link`, and only once committed.

### First time on a machine

Where a `settings.json` with a content of its own is already in place, nothing builds it before your word. `make link`, `make update`, `make plugin`, `make install` and a plain `build` leave it byte for byte as it is, name the two commands below and end with 1 (`build` alone: 6). `start`, `status` and `make doctor` name `preview` in that state. A new machine needs neither: no file or a link to nothing, `{}`, the content of the base itself, or a file of its own holding only `theme` (what the first login may write; it is kept). After an `undo` to the very first state none of this applies: an existing file waits again, whatever it holds.

Close the other sessions, get the code (`git pull`, or `make update`, which stops at the settings and does the rest), then, from the clone (`cd "$(dirname "$(readlink -f ~/.claude/CLAUDE.md)")"`):

1. `bash ~/.claude/lib/settings-build.sh preview` writes no setting. Read it.
2. Decide what it asks (next heading), then `bash ~/.claude/lib/settings-build.sh build --first`, with your `--keep` and `--drop` in the same command. It needs a preview less than a day old of the same content; without one it shows it, writes nothing and asks to be run again. `make link` works as usual afterwards.
3. `make doctor`. Compare if you like: `diff <(jq -S . settings.json) <(jq -S . ~/.claude/settings.json)`.
4. Only once the active file is a file of its own: `[ ! -L ~/.claude/settings.json ] && git restore settings.json`.
5. `claude doctor`, which starts no session and calls no model, says whether Claude Code accepts the whole file. The build does not call it: it ends with 0 even on a refused value, its text may change and it uses the network.
6. Restart the sessions.

A first build that was killed (power cut, `kill -9`) is finished the same way: run `preview`, then `build --first` again.

On a machine where the interface had changed the model and theme, added a plugin and a permission, an unknown key and a variable, and where a refusal had gone, the preview reads (invented values):

```text
settings: preview: a build would go through; still waiting for your decision: spinnerTipsEnabled, env.EDITOR_HINT; 1 added permission is left out unless you keep it
Protections:
  will be refused again: Bash(rm -rf *) (removed by hand, the base puts it back)
  no longer allowed without a check: Bash(make test *): added without your decision, left out
Preferences:
  autoCompactWindow: stays 200000; your private file records it from this build on
  model: stays "sonnet"; your private file records it from this build on
  theme: stays "light"; your private file records it from this build on
Plugins and marketplaces:
  enabledPlugins.notes@example: on, added by you: a plugin may carry hooks, not read here; your private file records it from this build on
Base update:
  settings.json: a link to the shared file today, a real file after
To decide:
  spinnerTipsEnabled: not what the base gives, left as it is until you decide
    bash '/home/me/claude/lib/settings-build.sh' build --first --keep 'spinnerTipsEnabled'
    bash '/home/me/claude/lib/settings-build.sh' build --first --drop 'spinnerTipsEnabled'
    or set it in the base, by a commit
  env.EDITOR_HINT: may touch a protection, left as it is until you decide
    bash '/home/me/claude/lib/settings-build.sh' build --first --keep 'env.EDITOR_HINT'
    bash '/home/me/claude/lib/settings-build.sh' build --first --drop 'env.EDITOR_HINT'
    or set it in the base, by a commit
  Bash(make test *): left out unless you keep it
    bash '/home/me/claude/lib/settings-build.sh' build --first --keep 'Bash(make test *)'
settings: to apply it: bash /home/me/claude/lib/settings-build.sh build --first
```

The first line says whether a build would go through and what would still wait. Each section names what moves and why; `lost` means the value leaves your settings and the backup keeps it. `preview` ends with 0, 5 (something would still wait) or 1 (a build would be refused, with the reason). If the private file, the active file or the base moves in the 24 hours after a preview, the next build writes nothing, shows the new preview and ends with 1; run it again.

### Deciding

```bash
bash ~/.claude/lib/settings-build.sh build --first --keep 'env.EDITOR_HINT' \
  --keep 'Bash(make test *)' --drop spinnerTipsEnabled
```

It applies at once; the flags repeat, and `preview` accepts them too. `--first` is only needed for the first build of a machine and does nothing later. A `build --keep` or `--drop` that was killed: run `build`. It finishes the work when the decision was already recorded, and asks again when the kill came before that. `build` and `undo` run one at a time: a second one writes nothing, ends with 1 and names the process that holds `~/.claude/settings-build.lock`. The next one takes over the lock of a killed run. If the process it names is no build or undo (after a power cut, its number may belong to another program), remove that file. A run killed while it took over a lock may also leave `~/.claude/settings-build.lock.N`, N being the number of the dead process: the next one then stops and names it. Check that no build or undo runs, then remove both. The lock serves one machine: two containers or computers that share one home folder are not protected from each other. `make link` alone decides nothing. A key nobody decided stays exactly as it is in the active file and is asked again. `--keep` of a key or of `env.NAME` records it in the private file, over whatever the base says; to stop keeping it, delete it there, then build. `--drop` acts once.

A kept key follows the changes made in the interface, and each one is named. A kept key that may touch a protection (`sandbox`, `statusLine`, any `env.NAME`) does not: a new value, or its removal, is reported as `protection`, and the next build puts your kept value back. To take the new value, run `build --keep NAME` before that build; after it, the new value is only in the backup.

Two plugin cases wait for the same decision: `false` for a plugin the base does not list (a mod included), and a plugin or a marketplace the base once listed, written back after it was retired. `--keep 'enabledPlugins.NAME'` records it in the private file. At the first build of a machine, one that is active and that the base retired waits the same way. A plugin the base turns from on to off, written back on by an old session, is taken for your choice. When the history cannot be read (a shallow clone, a copy without `.git`, Git or `jq` failing on it), every plugin or marketplace that the base does not list and your private file does not hold waits, and `status`, `preview` and `build` say that the history was not read.

A permission added by hand waits for `--keep`, and a refusal or a question of the base always wins: a permission whose text covers a rule of the base, or is covered by one, cannot be kept, nor can a whole tool, a text that starts with a wildcard or a value that looks like a secret. Two patterns that merely cross can be kept, and the refusal of the base still wins on what it names. Other spellings of a refused act are not recognised: that decision is yours.

Claude Code loads nothing of a settings file that holds a value its schema rejects, refusals and hooks included, so the documented keys that `claude doctor` rejects on a wrong type are checked for their JSON type: text, number, boolean, object or list. One level down the same holds for the names of `autoMode`, `sandbox`, `attribution`, `worktree` and `statusLine` (which needs `type` and `command`), for each entry of `skillOverrides`, for `permissions.defaultMode`, `disableAutoMode` and `disableBypassPermissionsMode`, and for each plugin (boolean or list of texts). A value of the wrong type in the active or private file is left out, the base's value or none takes its place, and `preview`, `status` and the build name the place and the type expected, never the value. A backup keeps it. One level down, the whole key leaves with one wrong name or entry, what is right beside it included, and the line names the key and the place at fault; the base's own value of that key, if it has one, applies whole. A list of rules of `permissions` only loses its wrong entries. When the key may touch a protection the line begins with `protection`, `status` ends with 3 and `make doctor` fails. The private file is not rewritten for it, so it is said each time; `--keep` of such a value is refused. A `null` counts as wrong, except on a preference of the private file's own list, where it means "removed"; no `null` for a plugin or such a preference is ever written into the active file. A wrong type in the base stops the build with nothing written: fix it by a commit. Not checked: the accepted words (a `permissions.defaultMode`, a `worktree.baseRef` or a `skillOverrides` entry that Claude Code does not know still disables the file, as does a `statusLine.type` other than `command`), what is inside `env`, what is inside a hook or a marketplace (Claude Code ignores that entry only), `worktree.bgIsolation`, `worktree.location` and the other names one level down (`claude doctor` 2.1.358 does not report them), and a key added by a later version.

The three files (private, active and base) must be strict JSON: `030`, `.5`, `+1` or `nan` make a file invalid, even though `jq` reads them.

`make link` ends with 1 when the build leaves something waiting or is refused, after doing everything else. If it is refused on a machine already migrated and the active file was a link to some other file, that link now points at the clone's `settings.json`, the other file untouched and named in the output. Before the first build such a link is left in place and said: the protections of the base are not in it; a real file left alone, waiting or refused, is said the same way. A base that holds a wrong type, or is not one strict JSON object, never takes the place of a link to another file; where nothing is in place the link to the clone's file is made all the same, and the output says that Claude Code may not load it until the base is corrected. Without `jq` none of this can be seen.

### When `make doctor` names a kind

`bash ~/.claude/lib/settings-build.sh status` gives the detail. Exit codes: 0 up to date, 1 invalid, 3 protection, 5 a key waits, 4 the rest.

| `settings:` line | Level | What to do |
|---|---|---|
| `protection missing or out of date` | fail | `make link` puts the base's refusals, hooks and permission mode back and leaves unkept permissions out; a key that may touch a protection needs `--keep` or `--drop`; one left out for a wrong type is corrected in the file that holds it, its value is in the backup |
| `outside change` | warn | `--keep`, `--drop`, or a commit in the base |
| `personal preference that cannot apply` | warn | the line says which: wrong type of a key that touches no protection, a base plugin turned off, a marketplace or a kept key the base also sets; fix the private file or the base |
| `ordinary update available` | warn | `make link` |
| `invalid configuration` | fail | the line names the cause (unreadable JSON, a key the private file may not hold, a wrong type in the base, Git failing); fix it, then `make link` |

The session start says the same in one line: at every opening for protection and invalid, once per content for the others. It is a hook of the file it judges, so a malformed file, `disableAllHooks` or a lost `SessionStart` entry silence it: only `make doctor` reports those. Nothing is rebuilt silently: only a command you run builds.

### Undo

```bash
bash ~/.claude/lib/settings-build.sh undo          # the last backup
bash ~/.claude/lib/settings-build.sh undo --first  # the very first state
```

Both need neither `jq` nor Git, and leave the private file as it is (choices made in the interface are taken into it first, when that can be done). A second `undo` brings back what the first replaced. Without `jq`, a replaced file that the tool did not write is not put back, since nothing can check it: that second `undo` changes nothing, names the file and ends with 1. Install `jq` and run `undo` again. `undo --first` gives the link to the clone again where the machine started from it or from no file; after `git restore`, that link reads the committed file, so the output lists what no longer applies, with a `cp` command to put it back when the backup holds nothing that must stay out of the repository.

An `undo` that brings back the very first state also takes back your word: the next build waits for a `preview` and `build --first` again, whatever the file holds by then (after `git restore settings.json` too). An `undo` to a file that holds a wrong type says so. Otherwise an undo does not last past the next `make link`, `make update` or `make plugin` (or `make install`): each rebuilds from the base and the private file, and turns a link back into a real file. To stay on the old state, run none of them, or correct the private file first. Before going back to an older version of this repository, run `undo --first`: its `link.sh` replaces the real file with a link.

### A new machine

Without a private file, `make link` gives the base alone. To carry your choices: `make link` on the old machine, then copy `~/.claude/settings.personal.json` to the new one and `make link` there. Without `jq` nothing is built: `make link` links the clone's file, or leaves an existing real file and ends with 1; a file that is `{}` or holds only `theme` is not reported as an existing configuration. The note is `~/.claude/settings-backups/migrated`: a plain file holding `1` once a build has gone through, `undone` after an `undo` to the very first state. Anything else there (empty, another text, a link, a folder, an unreadable file) makes an existing configuration wait.

### What stays private

The private file, `~/.claude/settings.built.json` (the last result) and `~/.claude/settings-backups/` (`first.json`, never replaced, and the last ten) live outside the repository, files in mode 600, the folder in 700. The private file may hold `model`, `modelSettings`, `effortLevel`, `autoCompactWindow`, `theme`, `switchModelsOnFlag`, `remoteControlAtStartup`, `inputNeededNotifEnabled`, `skipAutoPermissionPrompt`, added `enabledPlugins`, `extraKnownMarketplaces` and `permissions.allow`, and `keep`; anything else is refused by name. No secret, key or token belongs there: put them in your shell environment. The tool refuses what looks like one, but it recognises shapes and proves nothing. Backups copy the active file as it was, including whatever it held.

### Several versions open at once

- All open sessions share one active file. A session reads refusals and hooks again at once but keeps its model.
- A session can write its whole memory of the file back. A retired permission or a protection that returns is reported and removed by the next build, and a retired plugin or marketplace waits for your decision. No preference of the private file's own list (model, model settings, effort, compaction window, theme and the interface switches) can be told apart from a choice: it is taken in.
- With one active file per session, several would each hold choices: which one is right needs a question, not a rule.
- The backups and `undo` serve that one file.
