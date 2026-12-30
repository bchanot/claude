# Provider gate Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: subagent-driven-development. Steps use checkbox (`- [ ]`) syntax.

**Goal:** No project content reaches a model of another provider without the user's agreement for that project; research stays open with generic questions.

**Architecture:** One private list outside every repository (`lib/project_policy.py`, shared with lot 4, byte-identical). A Python core splits a command into simple commands (`shell.py`), recognises calls from a versioned catalogue and decides (`gate.py`). Two entry points use it: the PreToolUse hook `hooks/provider-guard.sh`, with a shell filter that spares Python on ordinary commands, and the common launcher `lib/provider.sh`.

**Tech Stack:** bash 3.2-safe wrappers, Python 3 standard library.

**Spec:** `.claude/tasks/plans/2026-12-28-provider-gate-spec.md`

**Prepared files:** `<ROOT>/.claude/tasks/plans/2026-12-28-provider-gate/` holds the complete code (`files/`, same paths as in the repository) and `deepseek.patch`. The private list files are in `<ROOT>/.claude/tasks/plans/2026-12-28-measures-retention/files/lib/` (`project_policy.py`, `project-policy.sh`, `tests/project-policy.test.sh`, `tests/project_policy_test.py`): copy them **without any change**, lot 4 commits the same bytes. Written and run on fakes by the main loop. A change you find necessary is reported, with its reason.

## Global Constraints

- No provider is installed, activated or called. Fakes and a local server only; no real key, not even read.
- `settings.json` is not touched: the hook exists without effect until the user accepts the exact diff below, after lot 2 is merged. No suite asserts its wiring yet.
- Never read `~/.claude.json`, any `.env` or credential file, the real private list, a transcript.
- The gstack submodule is not modified (BDR-088). `skills/`, `agents/`, `mods/`, `CLAUDE.global.md` belong to lot 2, except `skills/deepseek-delegate/`.
- README, CHANGELOG, ARCHITECTURE, USAGE, `templates/settings/SETTINGS.md`, TODO, registries: lines returned in ENTRIES.
- Every suite sets its own HOME; token shapes are built at run time (BLK-041).
- A refusal names the class of the project and the way to authorise, never the project, never the text it refused.
- Forms refused on this machine, never to be written nor replaced: `export …`, `rmdir …`, `rm -r …`, `cp -r` to a variable path, `find … -exec`, `git config` outside a throwaway repository of a suite. Remove a file with `rm <file>`; a suite cleans up with Python `TemporaryDirectory` or a `trap` on its own `mktemp -d` folder, as the neighbouring suites do.
- Never read `~/.claude.json`, a `.env`, a credential file, a real transcript, `~/.local/share/`, the real private list.
- `lib/project_policy.py` and its three companion files are shared with the other lot and tested with every suite below: a red there is reported (NEED-DECISION), the file is never edited on the branch.
- Limits: 25 logic lines per function, 80 columns, 5 parameters. English code; `docs/PROVIDERS.md` in French.

**Order of the tasks:** 1, 2, 2b, 2c, 3, 4. The page edits asked by 2b and 2c are made in Task 4.

## Related memory opened late (2026-12-28)

- BDR-170, one table of external tools (`lib/tools.sh`): kept. That table says what this configuration needs installed; `catalog.json` says where data would go. No provider becomes a needed tool, no row is added.
- LRN-248, connectors: kept. `deniedMcpServers` and `disableClaudeAiConnectors` of a project still remove connectors before the hook sees them; both only restrict. The hook covers what no project setting says, an unlisted project first.

## Review Focus

1. An agent moves to an authorised project, or hands over a file of a client one: the strictest still decides. Pinned by `test_strictest_project_wins` and `test_files_of_another_project_count`.
2. A gstack preflight that mentions Codex without calling it: never refused. Pinned by `test_naming_a_provider_is_not_a_call`.
3. The checker crashes on an unusual command that names a provider: refused, and ordinary commands go on. Pinned by `test_a_failed_check_refuses`.
4. A provider added to the catalogue but not to the hook's first filter: would be silently open. Pinned by `test_the_first_filter_knows_the_whole_catalogue`.
5. The private list broken by hand (comma missing): everything is refused, research stays open. Pinned by `test_a_list_that_cannot_be_trusted_authorises_nothing` and `test_without_a_list_questions_stay_open`.

---

### Task 1: private project list (shared with lot 4)

**Files:** Create: `lib/project_policy.py`, `lib/project-policy.sh`. Test: `lib/tests/project-policy.test.sh`, `lib/tests/project_policy_test.py`

**Interfaces — Produces:** `load(path=None) -> list[dict]` (raises `PolicyError`), `entry_for(entries, root) -> dict | None`, `project_root(cwd) -> str`, `private_names(entries) -> list[str]`, `names_pattern(entries, free=(), roots=()) -> str`, `public_names(entries, root) -> set[str]`, `unnamed_warning(entries) -> str`.

- [ ] Copy the tests, run `make test suite=lib/tests/project-policy.test.sh`: FAIL. Copy the programs: `Ran 17 tests`, `OK`.
- [ ] `cmp` each of the four files with its source. Commit `feat(policy): private project list, unknown means strictest`.

### Task 2: gate, hook and launcher

**Files:** Create: `lib/provider/{shell,gate,cli}.py`, `lib/provider/catalog.json`, `lib/provider.sh`, `hooks/provider-guard.sh`. Test: `lib/tests/provider.test.sh`, `lib/tests/provider_test.py`

**Interfaces — Consumes:** Task 1. **Produces:** `provider.sh check <p> [--dir D]` (exit 0 allowed, 3 refused, one line on stdout), `run <p> [--dir D] [--timeout S] -- cmd` (the command is read too: another provider in it is refused), `list`, `doctor`; the hook reads the PreToolUse JSON on stdin, prints a deny decision or nothing, always exits 0.

- [ ] Copy the tests, run `make test suite=lib/tests/provider.test.sh`: FAIL.
- [ ] Copy the programs. Expected: `Ran 37 tests`, `OK`, under 40 s, no test skipped (the gstack submodule must be present in the worktree: `git submodule update --init skills-external/gstack` if it is empty; refused → report the skip).
- [ ] Flip tests, each restored: `Policy.allows` returns '' for a model → `test_calls_are_refused_without_an_agreement` and both `reaches` tests red; `kimi` removed from the hook's words → `test_the_first_filter_knows_the_whole_catalogue` red; `folders` without `CLAUDE_PROJECT_DIR` → `test_strictest_project_wins` red; `Finder.started` returning its words → `test_every_codex_call_site_is_recognised` red.
- [ ] `shellcheck hooks/provider-guard.sh lib/provider.sh lib/project-policy.sh`: silent.
- [ ] Commit `feat(providers): calls to another provider need the project's agreement`.

### Task 2b: findings of the confirmation pass [approved by the user 2026-12-28]

**Files:** Modify: `lib/provider/{shell,gate,cli}.py`, `lib/provider/catalog.json`, `lib/tests/provider_test.py`, `docs/PROVIDERS.md` (after Task 4's copy). Test first for each line: red, then the fix, then green.

MAJOR, each with its case:
- [ ] A client file handed over by `< file`, `-d @file`, `"$HOME/…"`, or a path relative to an earlier `cd` is not counted. Record `<` targets on the Command, strip a leading `@`, expand `$HOME`, resolve against the folders already seen. Cases in `test_files_of_another_project_count`.
- [ ] `graphify .` and `graphify <path>` (rewritten to `extract` by graphify), `python3 -m graphify extract`, and bedrock chosen from `AWS_PROFILE`, `AWS_REGION`, `AWS_DEFAULT_REGION`. Cases in `CALLS`.
- [ ] `given()` overwrites `self.design`: after `find -exec` or `run … --`, a later `$D variants` is missed. Keep the value already true. Case in `CALLS`.
- [ ] A client name or a personal path encoded in a URL (`+`, `%20`, `%2F`). Search `urllib.parse.unquote_plus(text)` too. Cases in `test_private_data_in_a_question`.
- [ ] `provider.sh run` ignores the folders and files named by its command. Judge `named_folders` too, refuse when one cannot be read. Launcher case with `-C <client>`.

MINOR, folded in:
- [ ] A question service is not refused for an unreadable folder; `run` uses `family_of` and gives the Finder `clean_env`.
- [ ] `started()`: only a bare name, without `/`; `[[`, `hash`, `diff` in PLAIN. `pytest tests/llm -q` and `[[ codex == "$x" ]]` in FREE.
- [ ] The program word and `~/.nvm` are left out of the cited paths.
- [ ] A denied provider gets its own closing sentence. `put` and `put_page` in the gbrain calls.
- [ ] Page: a variable or an array set in the same command, and a `case` inside `$( )`, are holes too.
- [ ] Order: the wiring is committed on develop together with the hook, before any branch switch.
- [ ] `make test suite=lib/tests/provider.test.sh`: green. Commit `fix(providers): files handed over, encoded names, graphify paths`.

### Task 2c: the user's precisions of 2026-12-28

**Files:** Modify: `lib/provider/{gate,cli}.py`, `lib/provider.sh` (usage only), `lib/tests/provider_test.py`, `docs/PROVIDERS.md` (after Task 4's copy). Test first for each line: red, then the change, then green.

- [ ] **`public_names` frees names, of this project only.** Today `Policy.question` drops the whole pattern: a public client could name every other one. Replace by `free` = the union of `project_policy.public_names(entries, root)` over `self.roots` when every entry found is marked, else empty, and `names_pattern(self.entries, free)`. For `own` (page of a client's own site): free only the names present in the host, not all. Cases, from a project marked `public_names`: its own name passes; another client's name is refused; a secret, a personal path, an internal address and a text over 1,000 characters are still refused; a model and a connector that are not listed are still refused.
- [ ] **`provider.sh show [folder]`: what this project may do, and why.** Output in fixed order, one fact per line: class and its reason (`client`, `personal`, `unknown: not in the private list`, `unknown: list unparsable`…); for each family `model`, `connector`, `question`, what is allowed, denied, or open; whether its own names are public; the unnamed-client warning; where to change it (`~/.claude/project-policy.json`, by the user). Every answer comes from `Policy.allows`, never from a second reading of the rules: a table test compares `show` with `check` for each provider of the catalogue, on a personal, a client, an unknown project and a broken list. No name or path of another project in the output. Exit 0. It is the answer to "why was I refused": the closing sentence of each refusal of `NEXT` names it.
- [ ] **Same answer wherever the project is opened.** One table test through the hook: main checkout, subfolder, linked worktree, worktree under `.claude/worktrees/`, a symbolic link to it, and two payloads with different `session_id`: same decision for an allowed provider and for a refused one. A folder whose `.git` file points at an allowed repository: refused as unknown. A subfolder that is another repository (nested, or a submodule) is judged by itself: unknown.
- [ ] **A sub-agent never has more than its parent.** The payload fields `agent_id`, `agent_type`, `session_id` change nothing in the decision; `CLAUDE_PROJECT_DIR` (the parent's project) is always among the folders judged, so an agent working in an allowed project under a refused parent stays refused, and an agent moved to a refused project under an allowed parent is refused. Cases for both.
- [ ] **A repository grants itself nothing in the list, and one that switches the hooks off is stopped where we still can.** `provider.sh check` and `run` (so DeepSeek too) refuse when `.claude/settings.json` or `.claude/settings.local.json` of a judged project holds `disableAllHooks: true`, or cannot be parsed, with that reason; `show` and `doctor` say it. The hook itself cannot: it no longer runs. Stated on the page, already there under « Trous connus ». Other cases: a committed `project-policy.json`, `.claude/project-policy.json`, `.claude/settings.json` with `permissions.allow`, and a `CLAUDE_PROJECT_DIR` or `HOME` written inside the command (`HOME=/x codex exec …`, `CLAUDE_PROJECT_DIR=/x codex exec …`): decision unchanged.
- [ ] **A folder of a listed project always counts.** `cli.belongs` drops a folder that is in no repository: a client folder without `.git`, or one for which git failed, is ignored when a command hands over one of its files. A folder also belongs when `project_policy.entry_for(entries, realpath(folder))` finds an entry. Case: `codex exec` with a file of a listed client folder that is no repository: refused, from an allowed project.
- [ ] **The project at hand protects its own name.** `Policy.question` passes `roots=self.roots` to `names_pattern`. Case: a question from a client repository four levels below its listed folder, with that repository's name: refused.
- [ ] **Security review of the first commits.** Test first for each:
  - a heredoc without quotes around its delimiter runs `$( )` and backticks: split them as in a double-quoted string (`cat <<EOF` holding `$(codex exec x)`: refused; the same with `<<'EOF'`: free);
  - a host is compared without regard to case, in `Finder.network` and in the first filter of the hook (`API.OpenAI.com`). The other words of the filter keep their case unless a test shows a miss; report how many more ordinary commands reach Python;
  - a command that names the private list is refused unless its program only reads (`cat grep rg jq ls stat head tail wc diff git test [ echo printf`, and `sed` or `awk` without in-place writing); a redirection to it stays refused. `awk -i inplace`, `dd of=`, `perl -i`: cases. `Edit` and `Write` are covered by the `permissions.deny` line of the later settings diff: say so on the page;
  - the host of a page is read with `urllib.parse.urlsplit(...).hostname`: `https://<client>@other.example/` frees nothing.
- [ ] **Left from group A's reviews.** Test first for each:
  - `cli.candidates` strips white space together with quotes (`-F 'a=@ FILE'`, `-F 'a=@F1, F2'`);
  - `clean_env` gives a provider other than bedrock no `AWS_*` name at all, keys and tokens included (a prefix, apart from graphify's detection list);
  - the hook judges the words after `provider.sh run <p> --` with the variables the launcher will keep (`dropped(<p>)`): with openai allowed, `AWS_REGION` and `OPENAI_API_KEY` in the session, `provider.sh run openai -- graphify extract .` passes; the same command without the launcher is refused as bedrock.
- [ ] `provider.sh doctor` prints `unnamed_warning` when there is one.
- [ ] Page: `show`; what `public_names` frees and what it never frees; a section « Agents et sessions » : what is enforced by the hook for sub-agents, and what is not (an agent run in the cloud, a new `claude` started by a command in another folder, an external agent: none inherits these controls).
- [ ] `make test suite=lib/tests/provider.test.sh`: green. Commit `feat(providers): effective rights shown, public names bound to their project`.

### Task 3: DeepSeek behind the check

**Files:** Modify: `lib/deepseek-delegate.sh`, `lib/tests/deepseek-delegate.test.sh` (`deepseek.patch`), `skills/deepseek-delegate/SKILL.md`

- [ ] Apply the test part of `deepseek.patch`; `make test suite=lib/tests/deepseek-delegate.test.sh`: the `P1`, `P2`, `P3` cases are red. Apply the rest: `PASS=202 FAIL=0`.
- [ ] In `SKILL.md`, Notes, replace nothing and add after the « Config, optional, per machine » item:

```markdown
- The project must allow it: `status` prints `off: deepseek … is not
  allowed for this project` until the user adds `"deepseek"` to the
  project's `providers` in `~/.claude/project-policy.json`
  (`docs/PROVIDERS.md`). Never edit that list, never move to another
  folder to get past it.
```

- [ ] Run `make test suite=lib/tests/doctrine-citers.test.sh`. Commit `feat(deepseek): refused in a project that did not allow it`.

### Task 4: documentation page

**Files:** Create: `docs/PROVIDERS.md`

- [ ] Copy the page. Check each claim about the code against the code; the dated trials and the replay counts are the main loop's, leave them.
- [ ] Commit `docs(providers): what is controlled, what rests on instructions, known holes`.
- [ ] Return in ENTRIES a TODO line: `/init-project` and `/onboard` propose a class for the project (personal, open source, client, confidential, unknown), after lots 2 and 3. Depends on `skills/init-project`, `skills/onboard` (lot 2). Criteria: the user confirms and the line is written by the user or on their word; nothing is read from the repository to widen rights; unknown stays the default; each class maps to written rules; an existing list keeps its meaning.
- [ ] Return in ENTRIES: CHANGELOG lines; README, USAGE and `SETTINGS.md` lines naming the page and the hook; one `doctor.sh` line that calls `lib/provider.sh doctor`; TODO: move `push-guard.sh` and `extract-guard.sh` to `lib/provider/shell.py`.

## Proposed diff of `settings.json`, for later

Not applied by this lot. Shown to the user again, as an exact diff on the file of that day, after lot 2 is merged.

```json
{"matcher": "Bash|Monitor|WebSearch|WebFetch|mcp__.*",
 "hooks": [{"type": "command", "command": "bash ~/.claude/hooks/provider-guard.sh",
            "timeout": 10, "onFailure": "block"}]}
```

in `hooks.PreToolUse`, and `"Edit(~/.claude/project-policy.json)"` in `permissions.deny`. Both add a restriction. `onFailure` was tried on 2.1.358: a hook that fails or times out then blocks the call.

**Order, by the user or on their word:** merge (from there `/deepseek-delegate` is off until allowed); `! bash ~/.claude/lib/project-policy.sh init`; list the projects by hand; smoke test of the installed hook, one refused and one ordinary command given on its stdin; then the wiring. **Way back:** a broken hook file would refuse every command of Claude, so the user restores `hooks/provider-guard.sh` or removes the entry, with `!` or an editor.

## Done by the main loop, not by an executor

- Trials on dummy sessions, sandboxed: hook active → refused; `disableAllHooks` in the repository's settings → **the hook is off**; hook failing or too slow → call goes through, blocked with `onFailure`; native network filter → every command fails on this machine; `permissions.deny` of a repository → refused; `permissions.allow` of a repository with the hook active → still refused.
- Local replay on the sessions still on disk: about 77,000 commands and 294 questions, counts only, false refusals only (same detector). **To run again on the branch tip**, after 2b and 2c.
- To do on the tip: time of the hook before and after 2b and 2c, from a main checkout and from a worktree (one more git call there).
- **Done 2026-12-28, on dummy sessions, sub-agents (CLI of this machine, fake local server):** the hook fires for a sub-agent, its payload carries `agent_id`, `CLAUDE_PROJECT_DIR` stays the project of the parent, in a worktree of its own too. Parent refused: sub-agent refused, in place, in its worktree, after a `cd` to an allowed project, and with an agent definition of the repository in `permissionMode: bypassPermissions`. Parent allowed: reached, in place and in a worktree (positive controls), and reached without the hook. Not covered: cloud agent, new `claude` session, external agent.

## Shown to the user at the validation gate

- Account connectors of claude.ai are judged in the hook; the approved design left them to native settings per project.
- A declared client name in a question is refused, except in a project marked `public_names`.
