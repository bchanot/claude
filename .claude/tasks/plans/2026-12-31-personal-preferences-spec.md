# Personal preferences apart from the shared configuration: design

Status: proposed, waits for the user's answers (last section). Repository
`settings.json` is not edited by this lot.

## Goal
`~/.claude/settings.json` becomes a real file, built from the shared base (the
repository's `settings.json`) and the person's preferences. Same behaviour as
today for the user, key for key. A new machine works with the base alone.

## Today
The active file is a link to the repository's file: a choice made in the
interface dirties a public tracked file, blocks `git pull`, and lives nowhere
else. `link.sh` replaces a real file without a word. No way back exists.

## Design
| Piece | Where | Written by |
|---|---|---|
| Shared base | repository `settings.json` | reviewed commits only |
| Preferences | `~/.claude/settings.personal.json`, mode 600, never in Git | the tool below, or the person |
| Active file | `~/.claude/settings.json`, real | the tool below, and Claude Code itself |
| Last build | `~/.claude/settings.built.json` | the tool, to tell a change of the interface from a change of the base |

One script, `lib/settings-build.sh`, called by `link.sh`:
1. **Read** the base, the preferences, the active file and the last build. One is not valid JSON → stop, nothing written, the file named.
2. **Capture**: a personal key that differs between the active file and the last build was chosen in the interface: it goes to the preferences. Closed list: `model`, `modelSettings`, `effortLevel`, `theme`, `switchModelsOnFlag`, `remoteControlAtStartup`, `inputNeededNotifEnabled`, `skipAutoPermissionPrompt`, `feedbackDrafts`.
3. **Build**: base, then the preferences on top. The person always wins on these keys, and on these only: a preference file that names another key is refused, so that it can never remove a refusal or a hook.
4. **Any other difference** found in the active file (a plugin enabled, a permission added by hand, an unknown key): kept when it only adds; shown and not overwritten when it contradicts the base. Never dropped silently.
5. **Check** the result: valid, every `deny`, `ask` and hook of the base present. Then copy the old file aside, write beside, replace at once.

- `settings-build.sh status`: what differs, by key name; `--dry-run`: what would be written. No value printed for a key outside the closed list.
- `settings-build.sh undo`: puts back what was there before (the link, or the previous real file).
- `link.sh` never replaces a real file it did not build: first run on an existing one → copied aside, personal keys captured, the rest shown.
- First run here: the preferences come from the user's working copy of the tracked file, compared key for key; the tracked file itself is left as it is, the user restores it afterwards.
- `jq` missing at first link (new machine): the link is made as today, and the line says to run `make link` again once the tools are installed.
- Readers that assume one file (`statusline.sh`, `doctor.sh`, the installers' snapshot, MIGRATION recipes) read the active file, or say which one they read. `doctor` fails on a missing refusal or hook, warns on a base that moved since the last build. Session start: one line in that second case.

## Order with the other lots
Merged before the Advisor lot; right after that one, `make link` rebuilds (else the active file still calls a removed hook). `doctor.sh` and `link.sh`: after or beside `bugfix/hooks-location`, other sections.

## Way back
`settings-build.sh undo`, tried in a throwaway HOME, macOS forms included. Reverting the merge is enough only after `undo`: the old `link.sh` would replace the real file.

## Proof before the merge
Throwaway HOME only: same effective configuration as the link, key for key; interface change kept across two builds; malformed file; interrupted write; new machine without any private file; old `link.sh` run after the switch; undo. The user's own machine is switched by the user, after the merge, with the dry run read first.

## Choices for the user
1. Preferences in their own private file (recommended: they survive a rebuild and move to a new machine by one copy) or only inside the active file.
2. A change of the base that the active file has not taken yet: a line at session start and a failure of `make doctor` when a refusal or a hook is missing (recommended), or an automatic rebuild at session start.
3. `autoMode.environment` describes the user's workstation in a public base: moved to the preferences by a later lot, once the Advisor lot has freed `settings.json` (recommended).
