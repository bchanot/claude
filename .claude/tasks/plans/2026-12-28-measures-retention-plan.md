# Measures and retention Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: subagent-driven-development. Steps use checkbox (`- [ ]`) syntax.

**Goal:** Keep text-free measures of Claude Code sessions on this machine, report transcripts that outlive the retention target, and stop private measure data before it is published.

**Architecture:** Three small Python programs behind shell entry points, no dependency. `lib/project_policy.py` reads the private project list (shared with lot 3, byte-identical file). `lib/measures/` turns transcripts into numbers in one private SQLite file. `lib/commit_check.py` judges the added lines of a commit and is called by the pre-commit hook of the one repository that tracks `.commit-check.json`.

**Tech Stack:** bash 3.2-safe wrappers, Python 3 standard library, SQLite, Git.

**Spec:** `.claude/tasks/plans/2026-12-28-measures-retention-spec.md`

**Prepared files:** `<ROOT>/.claude/tasks/plans/2026-12-28-measures-retention/` holds the complete code (`files/`, same paths as in the repository), `gitflow.patch` and `tests-and-banner.md`. Written and run on dummy data by the main loop. Copy them as they are; a change you find necessary is reported, with its reason.

## Global Constraints

- No real transcript, no file of `~/.local/share/claude-context-performance`, no private project list is read by a test or by an executor. The comparison with the lot 1 reference is run by the main loop, on this machine only.
- Nothing deletes a transcript.
- `settings.json` is not touched. `skills/`, `agents/`, `mods/`, `lib/memory-feedback/`, `lib/effort-shift.md`, `CLAUDE.global.md` belong to lot 2.
- README, CHANGELOG, ARCHITECTURE, USAGE, TODO, registries: lines returned in ENTRIES, never edited.
- Fixtures with a path, id, mail or secret shape are built at run time (BLK-041). Every suite sets its own HOME (LRN-340).
- The pre-commit hook of every other repository stays byte-identical, the machine-wide `githooks/pre-commit` included: the block is only emitted for a root given explicitly.
- `.githooks/pre-commit` is only ever the output of `gitflow.sh emit-hook pre-commit .`, never edited by hand (LRN-114, LRN-200). `githooks/pre-commit` does not change. If that regeneration is refused by a guard: STATUS NEED-DECISION, the user runs it.
- Limits: 25 logic lines per function, 80 columns, 5 parameters.
- Forms refused on this machine, never to be written nor replaced: `export …`, `rmdir …`, `rm -r …`, `cp -r` to a variable path, `find … -exec`, `git config` outside a throwaway repository of a suite. Remove a file with `rm <file>`; a suite cleans up with Python `TemporaryDirectory` or a `trap` on its own `mktemp -d` folder, as the neighbouring suites do.
- Never read `~/.claude.json`, a `.env`, a credential file, a real transcript, `~/.local/share/`, the real private list.
- `lib/project_policy.py` and its three companion files are shared with the other lot and tested with every suite below: a red there is reported (NEED-DECISION), the file is never edited on the branch.
- English code and comments; `docs/MEASURES.md` is in French like the other pages of `docs/`.

**Order of the tasks:** 1, 2, 2b, 3, 3b, 3c, 3d, 4. The page edits asked by 2b, 3b and 3c are made in Task 4.

## Review Focus

1. A transcript being written while it is read (last line cut): the reading keeps every whole record. Pinned by `test_broken_lines_do_not_stop_the_reading`.
2. A session that moved from a personal project to a client one: never in the shared report. Pinned by `test_a_session_that_touched_a_client_is_never_shared`.
3. A repository whose user has `diff.noprefix`, an external diff or colours: the check still sees the added lines. Pinned by `test_odd_paths_and_git_settings`.
4. The switch file removed in the same commit as a leak: still checked. Pinned by `test_removing_the_switch_does_not_skip_the_check`.
5. Two `collect` at the same time (session start in two terminals): the second gives way, no row twice. Pinned by `test_a_second_reading_gives_way`.
6. A real SQLite or gzip file, for which git shows no line. Pinned by `test_real_binary_files`.

---

### Task 1: private project list

**Files:**
- Create: `lib/project_policy.py`, `lib/project-policy.sh`
- Test: `lib/tests/project-policy.test.sh`, `lib/tests/project_policy_test.py`

**Interfaces — Produces:** `load(path=None) -> list[dict]` (raises `PolicyError`), `entry_for(entries, root) -> dict | None`, `project_root(cwd) -> str` ('' outside a repository), `private_names(entries) -> list[str]`, `names_pattern(entries, free=(), roots=()) -> str`, `unnamed_warning(entries) -> str`, `git(cwd, *args) -> str`, `default_path() -> str`. Command: `project-policy.sh init | check | class [folder]`.

- [ ] Copy the two test files. Run `make test suite=lib/tests/project-policy.test.sh`. Expected: FAIL (`No module named 'project_policy'`).
- [ ] Copy the two program files. Same command. Expected: `Ran 17 tests`, `OK`.
- [ ] Flip test: in `entry_for`, make the personal entry cover what lies below it; the suite must go red on `test_personal_is_exact_client_covers_below`. Restore.
- [ ] Commit `feat(policy): private project list, unknown means strictest`.

### Task 2: measures

**Files:**
- Create: `lib/measures.sh`, `lib/measures/{names,extract,store,prices,indicators,cli}.py`, `lib/measures/prices.json`
- Modify: `hooks/session-start.sh` (see `tests-and-banner.md`)
- Test: `lib/tests/measures.test.sh`, `lib/tests/measures_test.py`, two cases in `lib/tests/session-banner.test.sh`

**Interfaces — Consumes:** Task 1 (`load`, `entry_for`, `git`). **Produces:** `measures.sh collect | report [--since D] [--json] [--share] | overdue [--days N] [--paths] | purge [--apply] | auto | banner`; `extract.Reader(path, ids, project, names).read() -> dict[table, rows]`, whose `lines()` the private replay overrides.

- [ ] Copy the two test files. Run `make test suite=lib/tests/measures.test.sh`. Expected: FAIL (no `measures.sh`).
- [ ] Copy the program files. Same command. Expected: `Ran 26 tests`, `OK`.
- [ ] Flip tests, each restored after: `Names.tool` returns its input → `test_no_witness_leaves` red; `pricer` falls back on Opus → `test_unknown_model_has_no_price` red; `Projects.__call__` hashes a client → `test_unlisted_and_client_get_a_random_id` red.
- [ ] Apply the `session-start.sh` edit and its two cases. Run `make test suite=lib/tests/session-banner.test.sh` and `make test suite=lib/tests/session-digest.test.sh`. Expected: both green.
- [ ] Commit `feat(measures): local text-free measures, overdue transcripts reported`.

### Task 3: commit check

**Files:**
- Create: `lib/commit_check.py`, `lib/commit-check.sh`, `.commit-check.json`
- Modify: `lib/gitflow.sh` (`gitflow.patch`), `lib/gitflow-test.sh` block T19 and `lib/tests/run-review-guards.sh` G5 (`tests-and-banner.md`), `.githooks/pre-commit` (regenerated)
- Test: `lib/tests/commit-check.test.sh`, `lib/tests/commit_check_test.py`

**Interfaces — Consumes:** Task 1. **Produces:** `commit-check.sh staged | range <a>..<b> | key <file>:<line>`; exit 0 clean or warnings, 1 refused, 2 the check could not run.

- [ ] Copy the test files. Run `make test suite=lib/tests/commit-check.test.sh`. Expected: FAIL.
- [ ] Copy the two programs. Same command. Expected: the `Hook` class is red (no block emitted), the rest is green.
- [ ] Apply `gitflow.patch` with `patch -p1`, copy `.commit-check.json`, then regenerate the one copy that changes: `bash lib/gitflow.sh emit-hook pre-commit . > .githooks/pre-commit`. Same command. Expected: `Ran 23 tests`, `OK`. `git diff --stat githooks/`: empty.
- [ ] Apply the T19 and G5 edits. Run `make test suite=lib/gitflow-test.sh`, `make test suite=lib/tests/precommit-failclosed.test.sh`, `make test suite=lib/tests/run-review-guards.sh`. Expected: green, G5 included.
- [ ] `bash lib/commit-check.sh range <START>..HEAD`. Expected: `0 commits stopped`. This branch must pass its own check, private shapes in the suites included.
- [ ] Flip tests, each restored: the `private-name` rule removed → red; `SOFT` always true → red; the block emitted without its condition → `test_other_repositories_keep_their_hook` red; `file_findings` returning nothing → `test_real_binary_files` red.
- [ ] Commit `feat(gitflow): this repository refuses private measure data in a commit`.

Never prove this task by a commit of the branch: the active hook is the one of the main checkout, on develop.

### Task 3b: findings of the confirmation pass [approved by the user 2026-12-28]

**Files:** Modify: `lib/commit_check.py`, `lib/measures/{names,cli}.py`, their suites, `docs/MEASURES.md` (after Task 4's copy). Test first for each line.

MAJOR, each with its case:
- [ ] A listed client folder that is no repository, holding only `web/` and `api/`, yields no protected name, in silence. `project-policy.sh check` and `class` tell it (already in Task 1's files). The commit check prints `project_policy.unnamed_warning(entries)` on stderr, as a warning. Case with real folders.
- [ ] The way back fails when the list is unusable or `.commit-check.json` is malformed at HEAD. A removal-only commit is announced and needs no list; a malformed HEAD counts as no exemption when the staged file parses or is gone. The second commit (regenerated hook) is written in the way back.
- [ ] `iban` misses the compact French form and the Belgian and Dutch ones. `\b[A-Z]{2}\d{2}(?: ?[A-Z0-9]{4}){2,7}(?: ?[A-Z0-9]{1,3})?\b` plus the mod-97 check. Compact FR, DE, BE cases; history counted again.

MINOR, folded in:
- [ ] `purge` names the months the size limit would drop before `--apply`. A path that matches a private name is masked in every finding and in `range`.
- [ ] Published names come from `git ls-files`, plus the vendored names listed in the file.
- [ ] Page: hooks follow the branch of the main checkout. No session starts in the branch worktree before the merge; `git diff .githooks` before merging.
- [ ] The `range` self-check is run by the main loop on the branch tip, after Task 4.
- [ ] Suites green. Commit `fix(gitflow): clients without a protected name, way back, compact IBAN`.

### Task 2b: background reading, the user's precisions of 2026-12-28

**Files:** Modify: `lib/measures.sh`, `lib/measures/{cli,store}.py`, `lib/tests/measures_test.py`, `lib/tests/session-banner.test.sh`, `docs/MEASURES.md` (after Task 4's copy). Test first for each line. No new file in the repository.

- [ ] **Twice a day at most, whatever happens.** Today the age of the database decides: a reading that finds nothing, or fails, leaves it old and every session start launches another one. Use a stamp `last-auto` in the private folder. `measures.sh auto` tests it (12 h) before starting anything; `cli.py collect --auto` tests it again **under the lock**, then writes it, then reads. Cases: ten `auto` in parallel give one reading; a failed reading is not retried before 12 h; a reading with nothing new is not repeated; a manual `collect` always runs; before a first manual `collect`, `auto` creates nothing.
- [ ] **Only what changed.** A second `collect` reads zero file; one file touched, one file read. Pin the count that `collect` prints.
- [ ] **Interruption.** `TERM` and the 30 minute limit, during a pool reading (lower the pool threshold from the test): no child process survives 5 s, the lock is free, no half-read file is in the store, the next `collect` completes and gives the same rows as an uninterrupted one. Today `signal.alarm` kills the parent alone and may leave the workers. State on the page what a `KILL` leaves.
- [ ] **What it costs, kept locally.** At its end `collect` writes `last-read.json` (600, through `write_private`): end time, result, wall and CPU seconds (children included), peak memory, files read and unreadable, store size. `measures.sh status` prints it, with the next automatic reading, the last error if any, and the number of late transcripts; without a store it says so, exit 0. No path, no project name.
- [ ] **A known delay is not repeated.** One rule: `banner` prints the late-transcripts line when at least one late session is not in `late-known`, then writes the names of all the late files there (600). `late-known` lives in the private folder, which `store.folder` creates (700) when missing: this mark alone does not create a store, and `auto` stays inert without one. So the line shows from the first start, once, and again only for a new late session. `overdue` and `status` always tell everything. When `CLAUDE_CODE_ENTRYPOINT` starts with `sdk` (nobody reads the banner): nothing printed, nothing marked. The "no reading for 2 days" line is based on `last-read.json` and printed once a day at most. Cases: shown once then silent; a second late session shows it again; `sdk-cli` prints and marks nothing. The case of Task 2 « a HOME without `.local/share/claude-measures` stays without it » holds when no transcript is late.
- [ ] **No weight at start.** `auto` and `banner` never call a model or the network and print two lines at most; detailed figures only come from a command. Measure and report `hooks/session-start.sh` before and after, run from two throwaway copies (START and the branch), never from a hook wired in a session, 20 runs each on the same dummy HOME with 2,000 dummy transcripts: median and worst. More than 50 ms added on the median is a NEED-DECISION.
- [ ] `make test suite=lib/tests/measures.test.sh`, `make test suite=lib/tests/session-banner.test.sh`: green. Commit `feat(measures): bounded background reading, its cost, known delays not repeated`.

### Task 3c: the hook in a complete, isolated copy of the repository

**Files:** Create: `lib/tests/commit-check-integration.test.sh`. Run by `make test suite=…` only.

The suite makes one `mktemp -d` folder, a full `git clone --no-hardlinks` of its own repository at its current commit inside it, removes the clone's remote **before anything else**, and uses a dummy HOME whose `.claude` holds links to the clone's `lib` and `hooks` only and a dummy private list. `GITFLOW_NO_PUSH=1` in the suite. A full clone takes under one second here. `make test` empties the machine's Git settings, so no hook fires by itself: inside the clone only, the suite sets `git config core.hooksPath .githooks`, as `gitflow init` does for a repository (a throwaway repository, the one allowed use of `git config`). Nothing outside the temporary folder is written: the suite compares the tip, the refs and the status of the source repository before and after.

- [ ] Cases, each a real `git commit` in the clone: on a working branch an ordinary code commit passes; on `develop` it is still refused by the branch rule; a session identifier, a client name and a `.sqlite` file are refused, HEAD unchanged, value absent from the output; a home path in a test passes with a warning; an exemption mixed with another file is refused, alone it passes and is announced, then its line passes; the switch-off commit passes and announces itself, with a broken list too; list absent: refused, with the command to run; a commit in a second repository without `.commit-check.json` behaves as before.
- [ ] `emit-hook pre-commit .` in the clone equals `.githooks/pre-commit`.
- [ ] Print the time of ten ordinary commits, with the check and with the plain hook.
- [ ] If any guard refuses a step: STATUS NEED-DECISION with the exact command and its rule. No other form is tried.
- [ ] Commit `test(gitflow): the commit check in a full isolated clone`.

### Task 3d: small items left from group A's review

**Files:** `lib/measures.sh`, `lib/tests/measures_test.py`.

- [ ] `writable` asks git with the caller's `GIT_*` variables: with `GIT_DIR` in the session, no reading ever starts. Drop them for that call, in a subshell (`unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE`). Test first, with `GIT_DIR` set in the environment of the run.
- [ ] `test_hup_stops_a_reading_as_term_does` passes under `nohup` too: default HUP in the driver's plain branch.
- [ ] Pool proof: more than two members of the group, or the wording without "worker".
- [ ] Every `git` call of `measures_test.py` runs with the suite's own environment (dummy HOME, no `GIT_*`).
- [ ] `make test suite=lib/tests/measures.test.sh`: green. Commit `fix(measures): the session's git variables do not stop the reading`.

### Task 4: documentation page

**Files:** Create: `docs/MEASURES.md`

- [ ] Copy the page. Check each command and each number against the code; the history count is the main loop's, dated, leave it.
- [ ] Exemptions, on the page: how to trace them (`git log -p -- .commit-check.json`); **the limit**: an agent runs under the user's account, so it can write an entry and commit it. The tool makes it visible, alone in its commit, announced, never silent; it does not prove who agreed. Later evolution, not built: an exemption counts only if its commit is signed by a key whose passphrase or device the user alone holds, or is accepted on the Git server by a review the agent cannot give.
- [ ] Commit `docs(measures): local measures, retention limits, commit check`.
- [ ] Return in ENTRIES: one CHANGELOG line per task; README and USAGE lines naming the page.

## Done by the main loop, not by an executor

0. **Copies checked** 2026-12-28, after the last change of `project_policy.py`: project-policy 17, provider 37, measures 26, commit-check 23, deepseek 202, all green.

1. **Reference.** Private replay, before the merge, while the transcripts exist. Result of the prototype on 2026-12-28: the 82 indicators of the reference are given back exactly; every request and tool call of the 20 sessions still on disk are identical, 2 events and 1 agent more, 1 session gone. Run again after the revision of the code: same result. To run again on the branch tip.
2. **History.** `commit-check.sh range` over develop since 20 November: 3 commits of about 340 stopped, 17 warned, private names left out (no list yet). To count again with the real list, by the user or on their word.
3. **Activation, in this order, by the user or on their word:** merge; at once `! bash ~/.claude/lib/project-policy.sh init` (without the list, every ordinary commit in this repository is refused); list the projects by hand; first `measures.sh collect`, before the seven days pass; a trial commit. Way back: the commit that removes `.commit-check.json` alone.
4. `commit-check.sh range develop..<branch>` on each branch cut before the merge, lot 2 included.

## Out of this lot, follow-up approved by the user, tracked as lot L4S after lots 2 and 4

- `/bugfix` records the commit where a defect was born (criterion 8): `skills/bugfix/SKILL.md` belongs to lot 2.
- Removal of `lib/effort-audit.py`: its citer `lib/effort-shift.md` belongs to lot 2.

## Shown to the user at the validation gate

- A clock time or a home path in a test file is a warning, as under `.claude/`.
- A project that is not listed is not recognised by the commit check.
- Size limit of the measures: 800 MB. 62 MB seen for about 40 days, so about 570 MB a year.
- `hooks/session-start.sh`, `lib/tests/session-banner.test.sh` and `lib/tests/run-review-guards.sh` are touched: outside the file scope of the contract until the user agrees. The hook starts a background reading twice a day at most, after a first manual one, and prints a line when transcripts are late or readings stopped. The first line would show at once: one old session is late. Alternative: nothing at session start, both on demand.
- An exemption of the commit check is committed alone and announced, but no program can check the user's agreement. An `ask` rule on `.commit-check.json` is proposed with the later `settings.json` diff.
- Every stored column is kept, even without a reader today: a row not collected is lost with its transcript.
