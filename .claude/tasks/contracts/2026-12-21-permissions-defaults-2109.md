# CONTRACT — permissions-defaults
- date: 2026-12-21 | flow: feat | branch: feature/permissions-defaults
- status: active
- run-base: b88b209b274f6cc884ca82d828c6cdcc94d9efa6

## REQUEST (verbatim — IMMUTABLE)
pour les permission, faire en sorte de les retirer deja dans claude et la config global, et faire en sorte de ne plus les remettre par defaut. donne moi quoi enlever.

(choice at the 2026-12-21 question "Pour que les règles ask sur node, python3, npx, npm run et make ne reviennent plus par défaut, que change-t-on dans la config ?": "Règle + template (Recommandé)" = "Nouvelle règle chargée quand Claude ouvre un fichier settings : une alerte de sécurité sur une permission t'est signalée, jamais convertie en ask par Claude. Le template retire npx de ask et les allow d'interpréteurs (node, python3...), sans effet en mode auto et source de l'alerte.")

## CLARIFICATIONS
Q: never edit the global settings.json (~/.claude/settings.json → this repo's settings.json, user's uncommitted changes) / A: standing constraint; the user removes entries by hand from the list Claude gives
Q: sport's node/python3/npx/npm run/make asks / A: already removed by the user (sport 52a8865, 2026-12-21); the hand list covers what remains
Q: which wildcard interpreter allows leave the template? / A: all six: `Bash(python *)`, `Bash(python3 *)`, `Bash(php *)`, `Bash(node *)`, `Bash(ts-node *)`, `Bash(tsx *)` (outside auto mode these commands then prompt; accepted) [gated 2026-12-21]
Q: rule file name / A: rules/settings-permissions.md [gated 2026-12-21]
Q: scaffolder gap (agents/scaffolder.md "add stack-specific cmds" can re-add an interpreter allow) / A: 6th file, a one-line default in agents/scaffolder.md, over the /feat 5-file cap [gated 2026-12-21]
Q: working tree / A: the uncommitted settings.json and mods/model-router/routing.json predate run-base, belong to the user and are outside DIFF; DIFF = the six FILE SCOPE paths (rules/settings-permissions.md and the test are new, untracked)
Q: reads / A: never read ~/.claude.json or any .env, never print settings env values

## ACCEPTANCE CRITERIA
1. templates/settings/settings.json has no `Bash(npx *)` in `permissions.ask`; every other ask entry is kept.
   CHECK: f=templates/settings/settings.json; jq -e '.permissions.ask | index("Bash(npx *)") | not' "$f" >/dev/null && [ "$(git show b88b209:$f | jq -c '.permissions.ask - ["Bash(npx *)"]')" = "$(jq -c '.permissions.ask' "$f")" ] && echo C1-OK
   EXPECT: C1-OK
   EVIDENCE: MET exit=0 marker-found :: C1-OK
2. templates/settings/settings.json `permissions.allow` carries none of the six wildcard interpreter allows settled in CLARIFICATIONS; every other allow entry is kept, in order, and the file is valid JSON.
   CHECK: f=templates/settings/settings.json; set='["Bash(python *)","Bash(python3 *)","Bash(php *)","Bash(node *)","Bash(ts-node *)","Bash(tsx *)"]'; [ "$(git show b88b209:$f | jq -c --argjson s "$set" '[.permissions.allow[] | select(. as $e | $s | index($e))] | length')" = 6 ] && [ "$(git show b88b209:$f | jq -c --argjson s "$set" '.permissions.allow - $s')" = "$(jq -c '.permissions.allow' "$f")" ] && echo C2-OK
   EXPECT: C2-OK
   EVIDENCE: MET exit=0 marker-found :: C2-OK
3. A new user-scope rule rules/settings-permissions.md with a one-line JSON `paths:` frontmatter `["**/settings.json", "**/settings.local.json"]` says, for `allow`/`ask`/`deny` entries: a security-review finding on a permission entry is reported to the user, who decides; "Claude never adds, removes, moves, narrows or widens a permission entry on a finding alone."; "Claude adds no wildcard interpreter allow and no npx ask unless the user names it; such an entry already there stays until the user removes it or names its removal." It parses as a path rule; the always-on rule set is unchanged. Load on those files is judged by reading the globs (gitignore semantics, current-project tree); a load proof needs a session (LRN-232).
4. agents/onboarder.md PHASE 2 stack lines no longer name node, ts-node, python or php blocks to keep; agents/onboarder.md's project-commands line and agents/scaffolder.md's settings step say no wildcard interpreter allow and no npx ask unless the user names one.
5. templates/settings/SETTINGS.md states why the template ships none of the six wildcard interpreter allows and no `npx` ask, and points at the rule.
6. lib/tests/settings-template.test.sh locks: the template's kept allow and ask entries against b88b209 and the prefix-regex absence of the removed ones (with a positive control); the rule's exact globs, its two verbatim sentences, "is reported to the user" and its SETTINGS.md pointer; the SETTINGS.md sentence and rule pointer; the onboarder stack lines and its no-interpreter clause; the scaffolder line; the template's blank-line block layout (blocks still separated by one blank line, never two in a row). Each lock fails when its text is reverted.
7. Full suite green.
   CHECK: out=$(PATH="$HOME/.bun/bin:$PATH" make test 2>&1); rc=$?; [ $rc -eq 0 ] && printf '%s\n' "$out" | tail -1 | grep -qx 'all suites green' && echo C7-OK
   EXPECT: C7-OK
   EVIDENCE: MET exit=0 marker-found :: C7-OK

## FILE SCOPE
templates/settings/settings.json
templates/settings/SETTINGS.md
rules/settings-permissions.md
agents/onboarder.md
agents/scaffolder.md
lib/tests/settings-template.test.sh
