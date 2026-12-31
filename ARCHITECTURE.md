# Architecture — claude-config

Repo layout and structural principles. Command workflows live in
[`USAGE.md`](./USAGE.md); version history in [`CHANGELOG.md`](./CHANGELOG.md).

## Project layout

```
claude-config/
├── CLAUDE.global.md       # Global coding preferences — deployed as ~/.claude/CLAUDE.md
├── CLAUDE.md              # Project-scope instructions (this repo only)
├── README.md / USAGE.md / ARCHITECTURE.md / CHANGELOG.md / MIGRATION.md
├── version.txt            # Current release version
├── .env.example           # Placeholder template for ~/.claude/.env (secrets never committed)
├── settings.json          # Shared base of ~/.claude/settings.json: permissions (deny / ask / allow), autoMode tiers, hooks
├── install.sh             # Bootstrap: Claude Code CLI + auth + submodules + link + plugins
├── install-plugins.sh     # One-shot installer: prerequisites + all plugins
├── link.sh                # Symlinks this repo into ~/.claude/, builds its settings.json (lib/settings-build.sh), sets git's global core.hooksPath, links lib/rtk-config.toml to the path `rtk config` reports, links bun and rtk into ~/.local/bin
├── doctor.sh              # Setup diagnostic
├── update-all.sh          # One-command update for all components
├── Makefile               # Unified entry point: make install / doctor / update / test (make help)
├── plugins.lock.json      # Version pinning for non-marketplace dependencies and vendored skills
├── hooks/                 # Claude Code hooks: session start, statusline, RTK rewrite, ctx7 reminder, attention notify, unpushed-work guard, manual-mode push guard, system-dir extraction guard, unbounded poll-loop guard, shared-Git-state guard for /orchestrate sub-agents, external provider guard (provider-guard.sh, NOT wired in settings.json), instruction-load log, memory digest (open blockers, first unchecked TODO items, parked ones skipped, last journal line), memory feedback reminder, orchestration line, missing-tool line, inactive commit-check line and measures lines at session start, code-limits line-width signal, sub-agent advisor rule at spawn
├── githooks/              # Generated git hooks (pre-commit, post-commit, post-merge, reference-transaction, commit-msg), git's global core.hooksPath
├── .githooks/             # This repo's own copy of the same hooks; its pre-commit adds the content check asked for by .commit-check.json
├── .claude/rules/         # This repo's project path rules (paths: frontmatter), loaded on Read of a matching file
├── rules/                 # Rule files deployed to ~/.claude/rules (path-scoped or always-on)
├── docs/                  # Reference pages: ORCHESTRATE.md (which workflow can be an /orchestrate lot, and its limits), CONFIG-MERGE.md (merging this configuration while sessions are open), MEASURES.md (local measures, private project list, commit check), PROVIDERS.md (external providers per project, hook not wired)
├── agents/                # Execution units called by skills (never invoked directly)
├── skills/                # Entry points invoked via /skill-name
│   └── pack-<n>/          # Skills-dir packs: manifest + tracked symlinks into skills-external/ (seo, geo, web-validate, site-motion: real dirs)
├── mods/                  # Claude Code mods (function-hooks plugins), loaded through the skills/<name> symlink
├── skills-external/       # Vendored skill packs: gstack submodule, design skills, superpowers, agent-skills, MengTo scroll skills, Modern Web Guidance (mwg, chrome-extensions), 21st and Higgsfield packs (machine-owned copies gitignored)
├── templates/             # Per-project templates (CLAUDE.md, settings, memory registries, path-rule skeletons, deploy runbook, gitignore)
└── lib/                   # Shared libs: settings build (settings-build.sh: active settings.json = shared base + private file; preview, status, undo), gitflow, orchestration state (lib/orchestration.sh, read by /orchestrate), memory registry writer and reader (lib/memory.sh: add, status, journal; index, show, find, since), memory feedback reader (lib/memory-feedback/, bun), profiles (lib/profiles/*.json fragments, profile.sh, cc.sh), vendoring, route doctrine, gates, archetypes, architecture defaults, project-rule oracle, external tools table (lib/tools.sh, read by doctor.sh, link.sh, the session start and /orchestrate preflight), private project list reader (lib/project-policy.sh), commit content check (lib/commit-check.sh), local measures (lib/measures.sh), external provider check (lib/provider.sh, used by lib/deepseek-delegate.sh; its hook is not wired), tests
```

## Architecture principles

- `skills/` = entry points you invoke via `/skill-name`
- `agents/` = execution units called by skills (never invoked directly by user)
- `mods/` = Claude Code mods (function-hooks plugins); each loads through the tracked symlink `skills/<name>` as `<name>@skills-dir`, live at the next session; `mods/model-router/routing.json` (tracked) holds the phase table (tier, effort and the `about` line the first-use dialog shows), every skill and agent row and the first-use decisions; the mod also redirects a main-loop code write made outside a skill run to a skill (README, "Write guard"); `mods/memory/` is the capture mod (Bash failures and milestones in the plugin store, read by `memory_pending`) that also recalls registry entries and known errors
- `templates/` = symlinked to `~/.claude/templates/` — copy into projects via `/onboard` or manually
- **Graphify** builds a knowledge graph of any codebase (`/graphify query`), producing a navigable wiki in `graphify-out/wiki/`. This map helps Claude understand project structure, find relevant code faster, and reason across files. Essential for large-scope tasks (multi-file features, complex bugs, architectural changes). Small tasks should skip it and read files directly. Proposed only from 200 tracked code files: the session-start banner informs, the user decides; nothing builds a graph without that go. Where `graphify-out/graph.json` exists, the session-start hook prints the graphify usage rules.
