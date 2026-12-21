# PLAN — permissions-defaults (/feat, 2026-12-21)

Contract: .claude/tasks/contracts/2026-12-21-permissions-defaults-2109.md
Request: the user chose "Règle + template". The template stops shipping the `npx` ask and the wildcard interpreter allows. Those allows do nothing under auto mode and drew the security-review alert. A path rule makes Claude report a permission finding to the user and never change a permission entry on its own. The user removes leftover entries by hand, from a list the main loop builds at report time (step R).

## Files
1. templates/settings/settings.json
   - Remove from `permissions.allow`: `Bash(python *)` (l.30), `Bash(python3 *)` (l.31), `Bash(php *)` (l.44), `Bash(node *)` (l.56), `Bash(ts-node *)` (l.57), `Bash(tsx *)` (l.58).
   - Remove `Bash(npx *)` (l.65) from `permissions.ask`.
   - Keep every other entry, in its order, in the file's existing 2-space JSON format. Nothing else changes.
   - It is the generators' main guard: the onboarder and the scaffolder both keep or filter template blocks.
2. rules/settings-permissions.md (new). It is a user-scope rule, deployed through the `~/.claude/rules` symlink.
   - Frontmatter, one line: `paths: ["**/settings.json", "**/settings.local.json"]`.
   - Body: a heading and about 5 lines, limited to `allow`, `ask` and `deny` entries.
   - Sentence A, verbatim and on one line: `Claude never adds, removes, moves, narrows or widens a permission entry on a finding alone.`
   - Sentence B: a security-review finding on a permission entry is reported to the user with the entry, the risk and the change it suggests, and the user decides, editing by hand or naming the change.
   - Sentence C, verbatim and on one line: `Claude adds no wildcard interpreter allow and no npx ask unless the user names it; such an entry already there stays until the user removes it or names its removal.`
   - Pointer: `~/.claude/templates/settings/SETTINGS.md` § Picking a tier.
   - No fix-loop clause and no citation list.
3. templates/settings/SETTINGS.md: append two sentences to the end of the `autoMode.allow` paragraph in § Picking a tier (l.104-111, ending "`node` cannot.").
   - Sentence 1, verbatim and on one line: `So the template ships none of the six wildcard interpreter allows (node, python, python3, php, ts-node, tsx) and no npx ask: outside auto those commands prompt, and npx falls to § Package installs.`
   - Sentence 2: `A security finding on a permission entry goes to the user (` + "`~/.claude/rules/settings-permissions.md`" + `).`
4. agents/onboarder.md PHASE 2 (l.65, 66, 70, 73):
   - "keep npm/node/ts-node/pnpm/yarn blocks" becomes "keep npm/pnpm/yarn blocks";
   - "keep python/pytest/ruff/uv/poetry blocks" becomes "keep pytest/ruff/uv/poetry blocks";
   - "keep wp-cli/composer/php blocks" becomes "keep wp-cli/composer blocks";
   - append to l.73 ("Add project-specific commands from `build_cmd`, `test_cmd`, `lint_cmd` in BRIEF."), before its final period: `; no wildcard interpreter allow (node, python, python3, php, ts-node, tsx) and no npx ask unless the user names one`.
5. agents/scaffolder.md, item **a** of its settings step (l.44). Append to that line, after "add docker cmds if DOCKER_RELEVANT": `; no wildcard interpreter allow (node, python, python3, php, ts-node, tsx) and no npx ask unless the user names one`. This is the 6th file; the user approved going over the /feat 5-file cap on 2026-12-21.
6. lib/tests/settings-template.test.sh (new), in the style of lib/tests/user-rules.test.sh (`check` helper, PASS/FAIL count, non-zero exit on failure).
   - T1: the template parses with `jq`.
   - T1c: the template has blank lines (block separators kept) and never two blank lines in a row (a removed whole block or entry leaves no empty block). A removal that empties a block deletes one of its two surrounding blank lines.
   - T1b: the kept entries. The template's `allow` equals the b88b209 allow minus the six removed entries, and its `ask` equals the b88b209 ask minus `Bash(npx *)` (`git show b88b209:templates/settings/settings.json`).
   - T2: no `.permissions.ask` entry matches `^Bash\(npx[ :]`.
   - T3: no `.permissions.allow` entry matches `^Bash\((node|python[0-9.]*|php|ts-node|tsx)[ :]`.
   - T4: positive control. The T2/T3 filters, run on a `printf` JSON fixture on stdin carrying `Bash(node *)`, `Bash(python3:*)` and `Bash(npx *)`, report all three.
   - T5: the rule's globs, read with `_rules_globs "$(_rules_frontmatter rules/settings-permissions.md)"` (sourcing lib/project-rules.sh), equal exactly `**/settings.json` and `**/settings.local.json`.
   - T6: the rule carries sentence A, sentence C, the phrase "is reported to the user" (sentence B), and the pointer `~/.claude/templates/settings/SETTINGS.md` (fixed strings).
   - T7: SETTINGS.md carries sentence 1 (the narrowed form) and `~/.claude/rules/settings-permissions.md` (fixed strings).
   - T8: agents/onboarder.md PHASE 2 has no "npm/node/ts-node", no "python/pytest" and no "composer/php".
   - T8b: agents/onboarder.md carries the same clause as T9.
   - T9: agents/scaffolder.md carries "no wildcard interpreter allow (node, python, python3, php, ts-node, tsx) and no npx ask unless the user names one".
   - The Makefile `SUITES` glob finds it; no Makefile change.

## Step R (main loop, after the gates, read-only)
- Sweep with `find ~/Documents -maxdepth 4 -path '*/.claude/settings*.json'`, plus the repo-root settings.json (the global file). Read `permissions.allow` and `ask` only, through jq, never env.
- Asks matching node, python, python3, php, ts-node, tsx, npx, npm run or make, in the `Bash(x *)` or `Bash(x:*)` spelling: listed to remove. These are the prompts.
- Allows: the six wildcard interpreters, `npx` allows, and stdin or inline interpreter allows (`Bash(python3 -)`, `Bash(python3 -I -c ' *)`, `Bash(php -r ' *)`) are listed, marked optional (same alert class), with the trade-off (it silences the alert, but outside auto mode those commands then prompt). `npm run` and `make` allows are never listed, since the template keeps them.
- Global file: state what was found (expected: nothing to remove). Flag its BDR-136 guard asks as entries to keep.

## Edge cases
- The repo-root settings.json is the live global file, dirty with the user's changes (BDR-131). It is never edited, staged or restored, and the test never reads it.
- The template's other deny and ask rows stay untouched. The shell-form and merge-gate asks (BDR-136) live in the global file.
- Rule reach, stated limits:
  - Path globs match the current project's tree (rules-maintenance), so the rule loads when Claude Reads a project's settings files or this repo's.
  - It does not load from another project's session that Reads `~/.claude/settings.json`, nor on a Write of a new file, nor when a file is rewritten through Bash or jq (LRN-238).
  - It does not reach the onboarder or scaffolder through the template. Their guard is the template content plus their own lines (files 4 and 5).
  - In future runs, a security-auditor BLOCK on a permission row still goes to the fix executor (lib/verify-secure-loop.md). This change adds no carve-out to the lib.
  - The globs also fire on `.vscode/settings.json` and app settings files. The body is tiny, so this is accepted.
- Residual alert sources the template keeps: `npm run *`, `make *` (hit in sport b4f7cf5), `yarn *`, `pnpm *` (dlx), `uv *`, `wp *`, `dart *`, `flutter *`, `go run *`, `cargo run*`. These are named in the final report; no template change without the user.
- Security finding on these removals in this run: a REPORTED item goes to the user (lib/verify-secure-loop.md § DONE). A BLOCK whose fix would undo C1 or C2 stops the main loop for the human before any fix dispatch, citing the human-gated contract (the user's "Règle + template" answer). It never goes to a fix executor, and the entry is never re-added.
- Classifier refusal: if the auto-mode classifier refuses the executor's template edit, the executor stops and reports. The main loop gives the user the removal as exact line deletions that keep the blank-line blocks (never a jq rewrite), then runs the tests. No retry.
- The global autoMode carries the npx `allow` (declared package) and the `soft_deny` (undeclared), so undeclared npx stays guarded under auto.
- Citers: only SETTINGS.md:109 (a general statement, which stays), the onboarder stack lines (file 4) and the scaffolder line (file 5).

## Tests
- `make test suite=lib/tests/settings-template.test.sh`: red first (T1b, T2, T3, T5-T9 fail on b88b209; T1 and T1c pass), then green.
- `make test suite=lib/tests/user-rules.test.sh`: the always-on set is unchanged.
- `make test suite=lib/tests/doctrine-citers.test.sh`.
- The full suite runs in GATE 0 (contract C7).

## Disposition
- honors BDR-131: the root settings.json is never touched.
- honors BDR-145 / EVAL-024 A1: entries already present stay until the user removes them (sentence C, step R); the template removal is the user's explicit choice.
- honors BDR-085 / BDR-120: one path rule, the always-on set unchanged.
- honors BDR-069 / BDR-100: the citers (SETTINGS.md, onboarder stack lines) move in the same change.
- honors BDR-092 / LRN-256: npx falls to the global autoMode allow and soft_deny.
- honors BDR-136: the shell-form and merge-gate asks stay out of scope.
- honors BLK-040: classifier refusal → stop and report (edge case).
