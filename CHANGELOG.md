# Changelog

All notable changes to claude-config will be documented in this file.

Format follows [Keep a Changelog](https://keepachangelog.com/) and this project adheres to [Semantic Versioning](https://semver.org/).

## [Unreleased]

The BDR-125 context queue is delivered: phases 0, 0b, 4a, 1, 5, 2 and 4b-4d shipped, their residuals fixed or closed with a stated reason. Memory recall gate 1 measured 57 % prompt precision (target 64 %); its fixes (idle 8 words, cap 2) shipped on 2026-11-12. Recall now ranks through `lib/memory.sh find`, and the next verdict waits for 20 labelled asks on that engine.

### Added
- **Re-read of a rejected major finding (`lib/rejected-findings.md`, `lib/rejections.sh`, agent `rejection-reviewer`)**: in the plan challenge, the code review and the subagent-driven-development reviews, a BLOCKER, MAJOR, CRITICAL or Important finding the main loop does not fix (refused, deferred, out of scope, downgraded, parked) is written with its reason and proof (the text of a security finding stays out of the ledger), then judged once by a fresh read-only agent: confirmed, upheld (fixed, never rejected again) or undecidable (you decide). One re-read per finding, two per run, one retry when the agent fails, then the finding stands. A kept BLOCKER still ends with you, and so does a rejected security finding unless the re-read upholds it (it is then fixed). Summaries show `Rejected (re-read)`, one line per finding with its verdict, its reason and its certainty (high, medium, low), and a MAJOR is counted like a BLOCKER
- **Commit check (`lib/commit-check.sh`, `.commit-check.json`)**: in a repository that tracks `.commit-check.json`, this one today, the pre-commit hook refuses private content: secrets (gitleaks, required), conversation records, session identifiers, protected names, emails, phone numbers, IBANs, data files. A home path or a clock time only warns under `.claude/` and in tests. Merges are not checked. The hook of every other repository is unchanged. A fresh clone runs `gitflow.sh install-hook`; until then the session start says the check is not active. What it does not see: `docs/MEASURES.md` (French)
- **Private project list (`lib/project-policy.sh` `init`, `check`, `class`)**: `~/.claude/project-policy.json`, outside every repository and edited by hand, says which projects are personal or client, their protected names and the providers each one allows. A project not listed is treated as the strictest case. Without a usable list, the commit check refuses every commit that adds or changes a file
- **Local measures (`lib/measures.sh` `collect`, `status`, `report`, `overdue`, `purge`)**: counts, durations, dates and models read from the session transcripts, without their text, kept in `~/.local/share/claude-measures`. Nothing is collected before a first `collect` by hand; then a session start runs one in the background, every 12 hours at most. The line on transcripts older than 7 days does not wait for it. No transcript is ever deleted
- **External provider check (`lib/provider.sh`, `docs/PROVIDERS.md`, French)**: `check`, `run`, `show`, `list` and `doctor` tell whether a project may call an external model, from the private list. The hook that would apply it to every call, `hooks/provider-guard.sh`, is shipped but NOT wired in `settings.json`, and stays so until its known gaps are closed
- **External tools table (`lib/tools.sh`)**: one table of the 20 tools this configuration uses, with who needs each one, what stops without it and how to get it. `make doctor` prints one line per tool. The session start prints one `tools:` line when a core tool (git, jq, python3, node, claude) or a tool of an active pack is missing, or when one of these or an always-on helper (rtk, semgrep, gitleaks, timeout) is installed but not on the PATH; otherwise nothing. `/orchestrate preflight` gives the same line, missing helpers included, as a `WARN`, never a `STOP`. Test: `lib/tests/tools.test.sh`
- **bun and rtk links (`link.sh`)**: `make link`, so `make plugin` and `make update` too, links `~/.local/bin/bun` and `~/.local/bin/rtk` to the files their installers leave in `~/.bun/bin` and `~/.cargo/bin`. A foreign file or link already there is kept and reported, and nothing is linked when the tool answers from another folder of the PATH. This replaces the rtk link of `install-plugins.sh`, made with `ln -sf`. Once bun is on the PATH, `make update` upgrades it instead of skipping it
- **`docs/CONFIG-MERGE.md`** (French): what an open session picks up when this repository changes branch or merges, and when, plus when and how to merge
- **/orchestrate skill**: several independent pieces of work on one project in parallel, a level above the workflows. Each lot is one full run of `/hotfix`, `/bugfix`, `/feat` or `/ship-feature` (live `SKILL.md`, its own questions and gates) on its own branch and worktree (`.claude/worktrees/`), with a ledger line per step. Questions are grouped by lot, the assembly is tested, merges wait for your go. "parallélise ce plan" shares out the tasks of an approved `/ship-feature` or `/init-project` plan. Verbs `plan`, `start`, `status`, `resume`, `pause`, `review`, `integrate`, `cleanup`, or plain words. Ceilings: 4 executors, 8 agents, 1 heavy suite. Usage: `USAGE.md`, Pattern G
- **`lib/orchestration.sh`** (`preflight`, `claim`, `unclaim`, `worktrees`, `check`, `snapshot`, `hold`, `banner`, `steps`): one live session per orchestration, every gap between the local state file `.claude/tasks/orchestration.md` and Git, unsaved work copied to a local patch before another agent takes over. The session banner prints one `orchestration:` line while a run is active or paused. `steps <workflow>` lists the steps of a workflow and how each one runs in a lot; a step or a numbered gate added to a workflow later is due with no edit
- **`gitflow.sh assemble <branch>...`**: prints the commit the ordered `finish` of these branches would produce on develop. Creates objects only: no ref, index, worktree or push. rc 4 names the conflicting files. Needs git 2.41 or later
- **`gitflow.sh worktree-remove <path>`**: removes a linked worktree only when nothing would be lost; otherwise rc 5 with every reason. Folders named like a build output are looked into: a file that may be personal, a configuration, a database, a secret or unique work keeps the worktree. Never `--force`
- **`AT: <commit>` key (`verifier`, `security-auditor`)** and **`LOT` mode (`feater`, `bugfixer`, `hotfixer`)**: work in an isolated worktree on one exact commit or one lot. Without the keys, that text is inactive. Active everywhere, classic runs included: `bugfixer` runs its negative control without `git stash`
- **Changed acceptance criteria are traced (`lib/contract-interview.md`, `verifier`), in every workflow**: a criterion whose meaning moves after it was written leaves a `CHANGED:` entry in the contract (old text, reason, who accepted it). The verifier compares the criteria with their first version in Git, when there is one, prints a `CHANGED CRITERIA:` line, and does not return `CONFORME` while a change is not accepted by the user: that criterion is `UNVERIFIABLE`. `/hotfix` keeps the trace, it dispatches no verifier
- **Guard on shared Git state (`hooks/worktree-guard.sh`, PreToolUse `Bash|Monitor`)**: while a live session holds an orchestration, a sub-agent working under `.claude/worktrees/` is refused the commands that touch what every worktree shares (stash, worktree and branch administration, refs, config, remotes, notes, object clean-up), and any change to another checkout of the repository. Text matching, it stops accidents and proves nothing. Classic runs and your own sessions never meet it
- **memory read verbs (`lib/memory.sh` `show`, `find`, `since`)**: `show <ID>…` prints entries in full; `find <word>… [--kind <kind>] [--limit <n>]` ranks the live entries by BM25 with a `scored S/L live …` coverage line and a `no hit for:` line; `since <YYYY-MM-DD> [--until <YYYY-MM-DD>]` lists journal lines, dated entries and merges day by day. Each prints at most `MEM_OUT_MAX` characters (28000; a whole number of 1 to 7 digits with no leading zero, any other value is one stderr line and rc 2 before any output); a cut `show` or `since` names the next call (`show` keeps 1600 characters for that line and lists the remaining IDs in argument order), a cut `find` marks its coverage line `(output cap)`. The pre-plan memory scan (`lib/analyze-before-plan.md`) of `/feat`, `/bugfix` and `/analyze` outside DEBUG mode runs in one `analyzer` sub-agent through `memory.sh index` and `show`, its `SELECTION:` line checked by the caller (one re-dispatch, then `memory scan failed`). `/capitalize` dedups through `find`, `show` and `since`, and `/hotfix`'s optional glance uses `index blocker`. `CLAUDE.global.md` Session start points past-work questions to `since|find|show` before git. The session digest skips unchecked TODO items whose text starts with `parked`.
- **poll-guard (`hooks/poll-guard.sh`, PreToolUse `Bash|Monitor`)**: refuses the poll loops that left sub-agents "waiting on 1 shell" for days. A Bash `until`/`while` + `sleep` loop with no time bound (no `$SECONDS` comparison, not started by `timeout N`) is denied (R2), and so is `pgrep -f`/`pkill -f` in a Monitor command or a loop (R1): the Bash tool runs `bash -c '<text>'`, so the pattern matches the loop's own shell and any sibling loop. The deny reason names the bounded form. Text matching only: a loop in a script file is missed, and prose holding a full loop is an accepted false positive. Test: `lib/tests/poll-guard.test.sh`.
- **/disk-clean**: `skills/disk-clean/scripts/scan.sh` reports rebuildable residue under a root, read-only (Rust `target/debug` with a busy check, `node_modules` with age, superseded Playwright browsers, Claude tmp dirs older than 2 days, docker reclaimable). The skill shows a table and asks per category (`AskUserQuestion`, multi-select) before anything goes. It runs only `cargo clean --manifest-path … --profile dev` (after checking `target_directory` stays in the project) and `docker builder prune -f`; everything else is printed as a `!` command for the user. Test: `lib/tests/disk-clean-scan.test.sh`.
- **/prune-memory feedback step (D)**: reads this repo's `Noisy:` and `Promotion candidates:` lines from `~/.claude/memory-feedback/FEEDBACK.md` (written by `/memory-feedback`). A noisy entry gets an inline rewrite of its title and lesson sentence, narrowed to its concrete trigger, committed as `chore(memory): noisy-rewrite <ID>`. A promotion candidate gets a mechanism proposal (rule line, hook, guard, test); on accept, a `<current status word>, promoted to <mechanism>` status line is recorded (a closed entry stays closed) and the mechanism is built in a separate `/feat`. Rows already rewritten or promoted are dropped. Cutoffs stay in `lib/memory-feedback/thresholds.ts`.
- **/memory-feedback advisor usage**: each run appends `## Advisor usage (<from> → <to>)` to `~/.claude/memory-feedback/FEEDBACK.md`: advisor calls served since the last run (first run: every transcript on disk), per caller (`main loop`, or the sub-agent type from its `.meta.json`, `sub-agent (unknown)` when absent or malformed) and model, with input tokens, deduped by `message.id`, all projects summed with no repo name. When the window starts before the 7-day transcript retention, a line says older calls may be missing. No transcript found, or messages that mention `advisor_message` but no longer parse, print a line in place of a false zero; a read failure prints `Unavailable: transcripts unreadable.`. `/memory-feedback` STEP 5 shows the table. New module `lib/memory-feedback/advisor.ts`; tests `lib/memory-feedback/advisor.test.ts`.
- **model-router advisor note (`lib/effort-shift.md` § Advisor, point 4 Per run)**: when the main loop loads a skill whose row is `plan` or `reflect`, typed or loaded by the model, the mod prepends a one-call-per-run advisor rule to the skill body; a sub-agent's load, a preloaded skill, any other row and `/route off` get none. That run makes one main-loop advisor call on its settled plan, diagnosis or fix before it executes or reports. A call made at another advisor point counts; only the placed-decision skip (`lib/challenge-plan.md` § SKIP) and the end-of-run skips waive it, and a skill loaded inside such a run makes none. Tests: `mods/model-router/hooks/register.test.ts` (advisor note: …).
- **Modern Web Guidance**: Google's guides (GoogleChrome/modern-web-guidance, tag v1.0.1, commit `64a6d70`) are vendored as a git-tree pin (`managed_by: git-tree` in `plugins.lock.json`) into `skills-external/mwg/`, with `chrome-extensions` into `skills-external/chrome-extensions/`. `make plugin` (install-plugins.sh Step 8e) and `make update` fetch them through `lib/vendor-skills.sh vendor_pinned_tree`; a failed fetch keeps the previous copy and warns. Licenses: Apache-2.0 (code), CC-BY 4.0 (guides).
- **`modern-web-guidance` skill** (always on): picks guides from the generated `mwg/INDEX.md` and reads them locally, Read only, no npx, no network. It runs first for front-end work (HTML, CSS, client-side JS, components, forms, layout, motion, Core Web Vitals, images, accessibility), and the answer that delivers a front-end change ends with one line, `Modern Web Guidance: <id>, <id>`.
- **chrome-extensions**: linked always on by `link.sh`.
- **doctor**: `check_vendored_trees` (lib/doctor-vendored.sh) warns when a git-tree copy under `skills-external/` is missing or its `.vendored-commit` differs from the pin, naming `make plugin`. A warning, never an error. `check_vendored_skills` skips the file check for a git-tree copy listed in `link.sh` and checks its symlink only once the copy exists, so a machine that has not fetched it yet gets that warning, not an error.
- **/deepseek-delegate skill**: hands one self-contained read-only task (`explore`, `reflect` or `verify`) to a DeepSeek agent in its own process, through a machine-local wrapper command (default `dsh-deepseek`), only when the user asks for DeepSeek by name. The engine `lib/deepseek-delegate.sh` (`status`, `run --kind <kind> <task-file>`) forces read-only flags, runs in an empty temporary directory with a filtered environment and a time bound (`timeoutSeconds`, 600 by default, 1..3600), and checks that the run completed. Exit codes: 0 ok, 2 usage, 3 off, 4 failed or incomplete, 124 timeout. The optional per-machine `~/.claude/deepseek-delegate.json` takes `enabled`, `command`, `timeoutSeconds` and `passEnv`. A broken file, the switch off or the wrapper absent turns the skill off, and Claude then does the task itself. The answer is untrusted text, checked against the code before it is relayed. Inside the worker, hooks and permission rules do not apply and the network is open, so what it reads leaves for the wrapper's endpoint. Not verified live: no wrapper existed on the build machine, and the skill carries a first-run checklist. Suite `lib/tests/deepseek-delegate.test.sh`; routing row `orchestrate`; a top-level skill in no pack.
- **gitflow vendor-fork mode (`lib/gitflow.sh`, `lib/gitflow-vendor.md`, `skills/gitflow/SKILL.md`)**: `gitflow.sh init --vendor` turns a clone of an external project into a vendor fork with DEP-14 bases `alphalink/latest` and `upstream/latest`, permanent patch branches `alphalink/{feature,bugfix,backport}/<name>`, no prod branch, and `release/*` refused. `gitflow.sh model` prints `vendor` or `standard` (vendor = the ref `alphalink/latest` exists). `gitflow.sh deliver <version>` puts the annotated tag `alphalink/<version>` on `alphalink/latest` without a merge and pushes it in auto-push mode. It refuses when the tag already exists here or on origin, when the base is behind origin, when nothing changed since the last delivery, or when `debian/changelog` names another version. In a vendor fork the pre-commit hook refuses staged `.claude/` and `docs/superpowers/`.
- **`commit-msg` git hook** (fifth generated hook): on a vendor patch branch it writes the `Alphalink: <type>/<name>` and `Gbp-Pq: Topic <type>/<name>` trailers, rewriting only the trailer block. It does nothing elsewhere and never fails a commit.
- **Tracked rtk config (`lib/rtk-config.toml`, `link.sh`)**: `make link` links the file to the path `rtk config` reports (usually `~/.config/rtk/config.toml`). `grep_max_per_file` goes from rtk's default 25 to 50; the 200-result total and the 80-char line cut stay rtk 0.50 limits. A real file or a foreign symlink already at that path is kept, with a warning to merge its tables into the tracked file; only a dangling link to a moved checkout's copy is replaced. When rtk rejects the file, link.sh removes its own link and rtk falls back to its defaults. `[limits]` must list all 5 keys, or rtk ignores the whole file. `rtk config recall` writes through the link into the tracked file: commit or revert. Test: `lib/tests/rtk-config.test.sh`.
- **`rules/settings-permissions.md`** (path rule, loads on `settings.json` and `settings.local.json`): a security finding on an `allow`, `ask` or `deny` entry is reported to the user with the entry, the risk and the change it suggests; the user decides. Claude never adds, removes, moves, narrows or widens a permission entry on a finding alone, and adds no wildcard interpreter allow and no npx ask unless the user names it. Such an entry already in a project stays until the user removes it or names its removal. Test: `lib/tests/settings-template.test.sh`.

### Changed
- **/deepseek-delegate**: runs only for a project whose entry in `~/.claude/project-policy.json` lists `deepseek` under `providers`; the project of the task file counts too. Otherwise `status` prints `off:` with the reason
- Code comments, examples and test fixtures name several projects by neutral designations
- **`make doctor`, Prerequisites**: the rows come from `lib/tools.sh`; rtk, ctx7, gsd and graphify move there from Plugins. A missing python3 is an error (it was a warning). An rtk found only in `~/.cargo/bin` is a warning (it passed), and so is a PATH without `~/.local/bin`. A git, jq, python3, node, claude, gsd or cargo that is there but does not run is reported: an error for the first five, a warning for the other two
- **Tests that need bun**: `lib/tests/memory.test.sh` (T18) and `skills/prune-memory/tests/run-deterministic.sh` (RED-10d) fail with `bun not on PATH: make doctor` where they used to skip
- **`gitflow.sh start`**: in a linked worktree the branch starts at the local base tip, the base is neither checked out nor pulled, and a dirty tree is refused. `--at <commit>` starts exactly there. In the main checkout, no change without `--at`
- **`settings.json`**: `worktree.baseRef` is `head`, so an isolated agent starts from the local commit instead of the remote default branch
- **memory recall engine**: the memory mod ranks its prompt recall candidates with `lib/memory.sh find` on the prompt's redacted content words, in place of its own BM25: one ranking for the CLI and the mod. The haiku rerank, the triggers and the 1500-character budget are unchanged. One `find` per recall prompt, run together with `index` when a milestone note is due; a `find` that fails or runs past its 2 s timeout injects nothing and logs one line. Prompt records that `find` ranked carry `engine: find`. Not compared with the earlier ranking before shipping: `/memory-feedback` gives the first figure. Tests: `mods/memory/hooks/register.test.ts` (FN1-FN8, IR10).
- **memory recall after a compaction**: an entry the prompt recall already gave in a session is no longer injected again after `/compact` in the same Claude Code process; `/clear`, a new session and a restart start over. In the last labelled sample, 42 of the 94 irrelevant entries were such repeats. The fresh trigger still fires after a compaction, on other entries, and the known-error line is unchanged. Tests: `mods/memory/hooks/register.test.ts` (IR6, CS1b, TE11).
- **Advisor calls made mandatory (`CLAUDE.global.md` § Workflow, `lib/effort-shift.md` § Advisor, `lib/challenge-plan.md`, `hooks/subagent-advisor.sh`, `agents/{plan-challenger,verifier,analyzer}.md`, `skills/{a11y,audit-delta,bugfix,feat,guardrails,hotfix,init-project,release-candidate,ship-feature,tour}/SKILL.md`, `mods/model-router/hooks/register.ts`)**: plan-challenger, verifier, a dispatched `analyzer` and an opus code review make exactly one advisor call per dispatch when the tool is listed (was: may call it once); a call that errors proceeds with no retry. Each ends its report with `ADVISOR: changed: <what> | no change | not called (absent | error)`, a trace for the transcript tally, never a gate. A challenged plan gets two main-loop calls: on the written plan before the challengers, and on the plan after the first synthesis when a lens returned a BLOCKER or MAJOR, none after the confirmation pass. The CHALLENGE SUMMARY `Advisor:` row prints `plan: …; synthesis: …`, with `not called (all SOLID)` for a synthesis call that was not due. The synthesis stays in the main loop; applying already-decided changes to a long plan file may go to a sonnet drafting dispatch. `/hotfix` makes its advisor call on every run, on the located fix when the challenge is skipped, and its summary gains an `ADVISOR` field. End-of-run `Advisor:` lines state the effect in the same grammar. The model-router advisor note adds that a challenge step makes its own calls. A session opened before the `advisorModel` setting may never list the tool: the main loop tells the user to type `/advisor` or relaunch. Test: `lib/tests/subagent-advisor.test.sh`.
- **Untyped dispatch models (`CLAUDE.global.md` § Workflow, `lib/model-gate.md`, `skills/{ship-feature,init-project,audit-delta}/SKILL.md`)**: every general-purpose dispatch carries an explicit `model` chosen by the nature of the work, never by the session model: judgment (review, verification, diagnosis) opus; fixes, HTML mockups, writing, plan drafting or prototyping from a closed brief, and collection sonnet; mechanical probes haiku; never fable. The `/tour` multi-project runner is the one exception (BDR-084). Under `/ship-feature` and `/init-project` the subagent-driven-development final whole-branch review, its re-reviews and its fix rounds run on sonnet, and the opus code review (STEP 6, STEP 10) follows. Test: `lib/tests/model-routing.test.sh`.
- **Advisor trigger (`CLAUDE.global.md` § Workflow, `README.md`, `USAGE.md`)**: the main loop also calls the advisor before handing the user a root-cause diagnosis or commands to run on their machine.
- **memory recall**: a prompt after 30 minutes idle now needs 8 content words, up from 5 (a context's first prompt or a design/analysis prompt still needs 5), and the haiku rerank keeps at most 2 entries, down from 3. Measured on the first feedback gate: idle precision 44 %, third pick 35 %.
- **memory digest TODO lines**: with no `## Actionable` (or `### Actionable`) section, the digest now shows the TODO file's first 3 unchecked top-level items instead of none, and items inside HTML comments are ignored. When the 800-character cap drops TODO lines, a `- todo: +N not shown, read .claude/tasks/TODO.md` line counts them. `/init-project`, `/onboard` and `/capitalize` seed new TODO files with a `## Actionable` section. The session-start doctrine (`CLAUDE.global.md`) now trusts the digest and reads `.claude/tasks/TODO.md` only when no digest prints or the task needs it.
- **Skill routing (`CLAUDE.global.md`)**: routing lines a skill's own description already covers move there (bugfix, feat/hotfix split, ship-feature, tour, reconcile, capitalize, close); the section keeps the gstack cases (investigate on explicit ask, gstack ship retired per BDR-105), the pack-off SEO/GEO/W3C line (`profile.sh enable seo|web-validate`), `cso` and media. `/bugfix` triggers gain "error", "500", "stack trace + fix"; `/ship-feature` gains "ship this feature".
- **model-router**: the `fable` alias resolves to `claude-fable-5-2` (was `claude-fable-5-1`); the alias table follows. Kit tests updated.
- **model-router**: the `opus` and `sonnet` aliases resolve to `claude-opus-5-6` and `claude-sonnet-5-6` (were `claude-opus-5-5` and `claude-sonnet-5-5`); `haiku` and `fable` are unchanged. Tests: `mods/model-router/hooks/register.test.ts`.
- **memory feedback**: precision, trigger precision and the miss share count only the asks ranked by `memory.sh find` (log records with `engine: find`; `labels.tsv` gains an `engine` column, a 12-column line reads as the earlier engine); their actions wait for 20 such asks (`Post-fix prompt asks: k/20 (find engine)` in FEEDBACK.md, one `NEW: post-fix prompt sample reached (find engine, k/20 asks)` line, `findAt` in `state.json`) and the session reminder keeps prompting until then. The third-pick signal is retired (recall keeps 2 picks). The reader holds one parsed transcript at a time; `labels.tsv` rows and `state.json` are validated on read. Rollback: code from before this change refuses a `labels.tsv` holding 13-column rows; strip the column with `cut -f1-12` on `~/.claude/memory-feedback/labels.tsv` and `labels.tsv.bak` first.
- **memory commit chokepoint**: `lib/memory.sh check --staged`, run by `lib/memory-commit.sh commit` before every memory commit (rc 6, registry unstaged), also refuses a staged v2 registry whose new `## ` entry does not carry the next free ID: the highest ID seen at any heading level, fenced or not, in HEAD and above the entry in the staged file, plus one, the same reading `add` uses. stderr: `memory: <file>:<line>: new entry <ID> is not the next free ID <PREFIX>-NNN`. A committed ID is never renamed: fix the uncommitted heading and every uncommitted mention of its ID (the `superseded by` line from `add --supersedes`, the journal line), or drop the new entry and re-add it with `memory.sh add`. Skipped when the registry is absent from HEAD, HEAD is v1 (an `upgrade` commit), HEAD has an open code fence, or HEAD has no well-formed `## ` entry. Tests: `lib/tests/memory.test.sh`.
- **model-router write guard fails closed**: when the guard's own check throws or times out, a main-loop Edit, Write or NotebookEdit of a code file outside a skill run is held with `model-router: the write guard failed (<kind>), so this write is held. Enter /hotfix, /feat, /bugfix or /ship-feature, or re-enter the skill you were running, then make this edit.` One log line per session: `model-router: write guard failed (<kind>): main-loop code writes are held until a skill runs`. Sub-agents, skill runs (typed, model-declared phase, typed `/route`) and `.md` / `.txt` files still pass; an error raised by a downstream tool is replayed as before. The guard used to let the write through on its own failure. Tests: `mods/model-router/hooks/register.test.ts` (GUARD: a failing guard …).
- **model-router: Fable leaves auto-routing**: the `best` and `big` tiers default to opus then sonnet (were fable>opus>sonnet and opus>fable>sonnet), so Opus is the strongest model the router routes to and Fable is the advisor (`advisorModel` in settings.json). Fable stays in the model table and first in the fallback rank, so a hand pick of fable ranks above opus. The first-use Change dialog offers opus, sonnet and haiku; the bare `/model` dialog still offers fable, labelled `fable (custom)`. The ask before Fable only fires when a machine override puts fable at the head of `best`: otherwise `/route ask-tier on` answers `(inert: best is not headed by fable)` and `/route show` prints `ask-tier: inert`. An agent on a best or big row keeps its opus frontmatter when Opus is down. The `tiers.best does not lead the fallback chain` log is gone; `routing.json` is unchanged. Tests: `mods/model-router/hooks/register.test.ts`; `lib/tests/effort-routing.test.sh` floors every row on its tier's head. The `/client-handover` skill-runner children and the `lib/model-gate.md` dispatch doctrine pin `model: "opus"` instead of `"fable"` (BDR-150: Fable is the advisor, never a dispatch target), and the model gate lets a sub-agent pass when the route answer says its model is `fixed at spawn`. Tests: `lib/tests/model-routing.test.sh` refuses any fable dispatch pin under agents/, skills/ and lib/; `lib/tests/effort-routing.test.sh` checks the 7 opus/effort="high" client-handover dispatches.
- **Advisor doctrine (`CLAUDE.global.md` § Workflow, `lib/effort-shift.md` § Advisor, `lib/challenge-plan.md`, `lib/verify-secure-loop.md`, `agents/plan-challenger.md`, `agents/verifier.md`, `agents/analyzer.md`, `skills/{feat,bugfix,hotfix,ship-feature,init-project,onboard,code-clean,harden,a11y,guardrails,audit-delta,tour,release-candidate}/SKILL.md`, `skills/pack-seo/skills/{seo,geo}/SKILL.md`, `skills/pack-web-validate/skills/web-validate/SKILL.md`)**: when a stronger model is needed (an approach to settle before building, a stuck problem, a long task before calling it done, a change to recommend to the doctrine, the architecture or a public interface), the main loop calls the advisor tool (Fable, settings `advisorModel`, set by `/advisor`), at least on the written plan before the plan challengers are dispatched (`lib/challenge-plan.md`, every skill that challenges a plan, once per skill run, not before a re-challenge: an answer that lands a real flaw revises the plan file as plain plan text with no advisor attribution, the advice never enters a challenger brief, and the CHALLENGE SUMMARY of every caller gains an `Advisor:` row (the plan change it drove, `called, no change` or `not called (absent | error | already called this run)`), each caller sending its route before the challenge with the first tool call of `lib/challenge-plan.md`; the ORCHESTRATOR PROTOCOL in `agents/plan-challenger.md` mirrors this advisor-first step and the row), once per verify-secure run at the first gate loop to fail twice (floor, conformity, security, or a second structural failure, counting main-loop calls since GATE 0 first ran; the advice stays in the main loop and never enters an executor brief; every cap or escalation STOP carries it and says whether it predates the last iteration), and before proposing a merge (`gitflow finish`) or calling a long task done: one end-of-run call per skill run, never skipped for an earlier plan or stuck call, except that audit-delta and tour skip it when the run applied no fix and feat and bugfix skip it when GATE 0 said MET, the verifier CONFORME and security PASS (not DEGRADED), each on its first attempt, their summary's `ADVISOR` field then reading `skipped (gates clean on first pass)`. It sits at the commit step of feat and bugfix and at the end step of ship-feature, init-project, a11y and guardrails: the main loop first prints the run's diff stat, the answer goes into the reply or finish proposal as an `Advisor:` line, or into the feat/bugfix summary's `ADVISOR` field, a fix it drives goes back through the gates, and a later merge proposal reuses the last run's answer, or its skip, and names any code commit made after it (doc and memory commits excepted). It also sits at the end of audit-delta and tour when the run applied a fix (tour: main loop only, never a runner), and at release-candidate STEP 4 before the go / hold ask. In those three the answer is reported only: a fix it calls for waits for a new run, and at the release gate it makes hold the recommended answer. The same six gate skills carry a `Stuck:` line that points at the verify-secure rule. Inside a skill run these points cover the triggers: no second call for the same recommendation. `plan-challenger`, `verifier` and `analyzer` make exactly one call when dispatched as a sub-agent and the tool is listed, late, before their verdict or report; the analyzer's output rests on the code it read, never on the advice alone, and advice proposing a design or a fix counts only where the brief asks for one. For the two gates advice only adds: the verifier may go back to a contract criterion and tags a resulting NOT-MET `(advisor-prompted)`, never clearing a gap on advice; the challenger never drops or lowers a finding on advice alone. Executors and every other sub-agent do not call it, even when the tool is listed. Advisor absent or erroring → proceed as written; advice waives no gate, cap or guard and, at a loop cap, feeds the STOP diagnosis. Fable on main comes only from a hand pick, a typed `/route model=fable`, a phase naming `model: fable` or a machine override that puts fable in a tier (BDR-150). Prose that still named Fable as the `audit` row head or a skill-runner pin (`agents/plan-challenger.md`, `lib/challenge-plan.md`, `lib/effort-shift.md`, `skills/tour/SKILL.md`) now says opus.
- **gates.sh timeout**: the default per-CHECK timeout (`GATES_TIMEOUT`) is 600 s, up from 120 s. A full `make test` (about 135 s) went NOT-MET on the timeout alone. A run lasts the sum of its CHECKs: a caller with a shorter limit (a foreground tool call stops at 600 s) runs it in the background, and a killed run writes nothing back, so the floor stays PENDING.
- **Done and triage levers (`lib/verify-secure-loop.md`, `lib/challenge-plan.md`, `agents/plan-challenger.md`, `lib/capitalize-commit.md`, `lib/contract-interview.md`, `skills/{ship-feature,init-project}/SKILL.md`, `agents/verifier.md`, `CLAUDE.global.md`)**: a run is done when its oracles are green (GATE 0 MET, verifier CONFORME and security PASS on the same diff); a later review reopens it only with reproducible evidence, a command that fails on HEAD or real output shown wrong. The post-gate code review (`/ship-feature` STEP 6, `/init-project` STEP 10) fixes a CRITICAL or Important finding only when it carries that evidence (it used to fix every CRITICAL): without it, one attempt at a failing command, else the finding is triaged as a MINOR; a security finding goes to the user. The review loop back to implementation applies to those items, capped at 2 cycles. A MINOR finding is folded into the plan before the dispatch or dropped as one `MINOR dropped: <finding>` line in the run report and plan file, never in TODO.md or a registry; a security finding is never dropped and goes to the user. A run that only places a decision the user already made skips the plan challenge and its advisor call and prints `Challenge: skipped (placed decision: …)`. A BLOCKER or MAJOR that the one confirmation challenger still lands on a point the revision touched is not revised a second time: it is tagged `[deferred <date>]` with the finding quoted. Every `[deferred]` point, from either pass, stops the run once at the end of the challenge step, before the caller's next step and whatever gate the caller holds later, with one batched question to the human (each finding quoted, each option's effect stated): keep (the plan runs as written), cut (the item leaves the plan, and the report or envelope the caller applies from) or reopen (the main loop revises it). After a cut or a reopen the run goes on with no further challenge unless the human asks for one; that one confirmation challenger's deferred points are asked once, with no challenger after them. A keep or cut answer is appended to the contract's CLARIFICATIONS as `[gated <date>]`, amending in the same entry every criterion that requires a cut item, and joins the CONSTRAINTS of every later challenge, so it is never re-asked. /hotfix asks the question itself, with no escalation; with no human reachable (a sub-agent run, headless) the run stops and hands the points back. This deferred stop is the challenge's one hard stop; otherwise it stays advisory. Before the first dispatch, right after the flow's branch step, the main loop records `- run-base: <sha>` in the contract (a value written before the branch step is replaced by `git rev-parse HEAD` after it) and dry-runs its CHECKs with `gates.sh run` on a `mktemp -d` copy. Every flow that writes a contract with `CHECK:` lines does this, whether or not it challenges its plan, `/ship-feature` and `/init-project` included (`lib/contract-interview.md` STEP 4); a flow's own positive control on the unfixed tree stands for the `gates.sh` half, and `- run-base:` is still recorded. A TODO loop notes its start SHA in TODO.md and runs that list plus user additions. The memory commit's message and its report line end with `· TODO +n / -m`, so `git log --oneline --grep '· TODO'` lists each run's movement; `TODO n/a` when the diff fails or the run base is not a 7-40 hex SHA (the diff now passes `--end-of-options` before it). The verifier counts run artifacts in scope: an added plan file, appended `MINOR dropped:` lines, the contract's `EVIDENCE:`, `- run-base:` and `[gated]` lines.
- **`rules/web-building.md`**: new "Modern Web Guidance first" section. Front-end work runs the `modern-web-guidance` skill first (a sub-agent reads its SKILL.md), and planning runs it before the plan closes. Where a guide and the rule disagree on platform usage, the guide wins; an executor whose closed plan contradicts a guide reports it as an open choice. The motion line keeps transform and opacity for continuous or scroll-linked motion and leaves other transitions to the guides. `/site-motion` reads the guide before choosing a library or technique.
- **model-router write guard**: a main-loop call to a reference skill (`modern-web-guidance`, `find-docs`), typed or loaded by the model, no longer opens the write guard.
- `gitflow.sh delete` and `finish` refuse `master` as well as `main`/`develop`, in any mode (rc 6). In a vendor fork, a patch branch is never deleted (rc 7).
- `CLAUDE.global.md` § Workflow: output cut by `[+N hidden: rtk recall H]` → run `rtk recall H` before concluding on it.
- **verify-secure first pass in parallel (`lib/verify-secure-loop.md` § FIRST PASS, `agents/{verifier,security-auditor}.md`, `skills/{feat,bugfix,guardrails,a11y,ship-feature,init-project}/SKILL.md`)**: once GATE 0 is MET for the run's first GATE 1 dispatch, the verifier and the security-auditor go out in one message on the same diff, and `/ship-feature` (STEP 6) and `/init-project` (STEP 10) send their opus code review in that same message. GATE 0 already ran the project suite, so the review and the auditor run none in that pass; the auditor brief stays scope only. On any red, the verdicts that go to the human are handled first, then one fix dispatch carries only the dev-fixable reds (ECARTS gap lines, the BLOCKING list, review CRITICAL or Important items with reproducible evidence). Re-loops replay GATE 0 → GATE 1 → GATE 2 one dispatch at a time, each verdict counting toward its own gate's cap; the review re-runs only if it was red. Tests: `lib/tests/loops-light.test.sh`, `lib/tests/gates.test.sh`, `lib/tests/contract-verifier.test.sh`.
- **Plan-challenger tool-call budget (`lib/challenge-plan.md` § BUDGET, `agents/plan-challenger.md`, `lib/effort-shift.md` § Advisor, `hooks/subagent-advisor.sh`)**: a challenger's advisor call is at most its 20th tool call; past it, it makes none (`ADVISOR: not called (budget)`). Measured 2026-12-21 on 314 advisor calls: 37 timeouts near 360 s with nothing returned, 1 of them before the 20th tool call. Every challenger brief carries `BUDGET` and a `SCOPE` path list. The confirmation challenger is briefed with `LENS: correctness` and a `CHANGED:` list of the revised sections. The SubagentStart hook adds "past a stated budget → no call". Tests: `lib/tests/plan-challenger.test.sh`, `lib/tests/subagent-advisor.test.sh`.
- **Implementer suites (`skills/{ship-feature,init-project}/SKILL.md`)**: each plan task names its suite (`make test suite=<file>` here, the project's equivalent elsewhere); implementer and fix-round briefs run only those suites, and the full suite runs once, in GATE 0. A task naming no suite and a fix round for a red suite criterion run the full suite; whole-branch fix rounds run the suites of the tasks their red items touch. This overrides the SDD implementer prompt's "run the full suite once before committing".
- **security-auditor makes no advisor call (`agents/security-auditor.md`, `CLAUDE.global.md` § Workflow, `lib/effort-shift.md` § Advisor, `README.md`, `USAGE.md`)**: the agent never calls the advisor; its output drops the `ADVISOR:` line, audit mode ends stdout with `REPORT_WRITTEN: <path>` as its last line, and the `advisor:<class>` added findings, `<rule>+advisor` raises and `; advisor <n> added/raised` PROOF suffix are gone. Test: `lib/tests/security-auditor.test.sh`.
- **Settings template (`templates/settings/settings.json`, `templates/settings/SETTINGS.md`, `agents/{onboarder,scaffolder}.md`)**: the template no longer ships the six wildcard interpreter allows (`Bash(node *)`, `Bash(python *)`, `Bash(python3 *)`, `Bash(php *)`, `Bash(ts-node *)`, `Bash(tsx *)`) nor the `Bash(npx *)` ask. Outside auto mode those commands prompt; npx falls to SETTINGS.md § Package installs (`autoMode.soft_deny` on a package absent from the manifest). The onboarder and scaffolder settings steps keep the npm/pnpm/yarn, pytest/ruff/uv/poetry and wp-cli/composer blocks and add no interpreter allow or npx ask unless the user names one. Test: `lib/tests/settings-template.test.sh`.

### Removed
- **Advisor**: Claude Code turns the tool off in January 2027. Its rules, the `advisorModel` setting, the SubagentStart hook, the model-router note and the `/memory-feedback` usage table are gone, with no call-for-call replacement. Nobody re-reads any more: the second failure of a gate, the whole diff at the end of a run (`/feat` and `/bugfix` with clean gates already skipped it), the release, a diagnosis or an architecture choice outside a workflow, a `/hotfix` on a fix without logic, a run of a planning or reflection skill that has no challenge step, commands handed to the user to run on their machine. The plan challengers keep their 20-call reading bound
- `hooks/design-toolchain-reminder.sh`, its `UserPromptSubmit` entry in `settings.json` (`ctx7-reminder` stays the only one) and its suite `lib/tests/design-toolchain-reminder.test.sh`. Measured 2026-10-31: 59 fires, 0 Reads of `rules/web-building.md`. Design routing stays with the `rules/web-building.md` path rule and the `CLAUDE.global.md` pointer. The fire log `~/.claude/logs/design-toolchain-fires.log` is left in place.
- `MEM_LEGACY_RE`, the environment override of `memory_legacy_status`'s v1 line selector announced in 3.0.0, and that function's `<end>` argument: the signature is now `memory_legacy_status <file> <ID> [<re>]` (third argument = line selector, the range end follows the ID's prefix). The decision selector `_MEM_LEGACY_BDR_RE` lives in `lib/memory.sh`; `RECONCILE_BDR_RE` is gone from `lib/reconcile.sh`. Test: `lib/tests/memory.test.sh` T15-env-selector-ignored.
- `settings.json` allows `rtk cat`, `rtk head`, `rtk tail` (and absolute-path forms): rtk 0.50 rewrites to `rtk read`, the rows matched nothing.

### Fixed
- `lib/floor-guard.sh` no longer writes the text of a file to the temporary folder: it goes from Git to the parser through a pipe, since behind an encrypting filter that copy was clear text. A Git that fails midway ends with rc 3, never `clean`. Memory no longer follows the size of most diffs; settings files, giant lines and lines holding a watched word are still kept. Slower on files full of watched words
- `install-plugins.sh`: a bun that runs is kept, on the PATH or in `~/.bun/bin`. It was downloaded again whenever that folder was not on the PATH. A bun that does not run is downloaded again. After installing rtk, the script adds `~/.cargo/bin` to its own PATH, so `rtk init` finds it with a system cargo too
- `lib/gstack-playwright.sh`: with bun on the PATH but not bunx, which gstack's `./setup` also calls, `~/.bun/bin` is added at the end of the PATH; the bun already found stays the one used. Test: `lib/tests/gstack-playwright.test.sh` T29
- `lib/floor-guard.sh` reads the diff as content: attributes (`-diff`, `binary`, a diff driver), Git settings (`diff.external`, `color.ui=always`, `diff.relative`…), a NUL byte, a carriage return or a line starting with `++` / `--` no longer take added or removed lines out of what it reads. Binary files are read too: a compiled program can raise a finding. Control characters in a reported line are printed as text
- `lib/floor-guard.sh` also judges the file on disk when Git stores another text (`working-tree-encoding`, `filter`, `ident`): what only the disk shows is reported as `on disk only, git stores other text`, without quoting the file and with no waiver. It starts no filter of the project, whatever `GIT_CONFIG` says, and never writes your index. A filter that cannot be turned off, or a file that cannot be read, ends with rc 3. A compiled file behind a filter can raise a false alarm
- `lib/floor-guard.sh` no longer reads the lines changed inside a submodule when `diff.submodule=diff` is set, since showing them starts the submodule's own programs: `clean` says nothing of a submodule's content, run the check inside it too. Temporary: an explicit refusal is planned. The other limits are listed at the top of the script
- `lib/floor-guard.sh` compares with the merge-base of the base and HEAD: a base that moved ahead no longer reports its new tests as deleted by the branch. A test really deleted, or lost while merging the base, is still reported. With several merge bases it compares from the tip of the base as before, and says so: a test added on the base since then is a false alarm there. A deleted test is also reported when it is empty or when its name holds a space, an accent, a quote or a backslash. A pathspec outside the repository, a diff that cannot be read, a list of changed files that cannot be written (full temporary folder), a new file or folder that cannot be read ends with rc 3, never `clean`: put a private folder in `.gitignore`, as `data/` rather than `data/*`. New files are read whatever their name; a long list no longer stops the parser
- `bugfixer`: its negative control no longer uses `git stash`, which every worktree of a repository shares
- `lib/source-scope.sh` skips `.claude`, so the worktrees under it are not counted as project code
- `settings.json` denies a docker mount of the host root in 7 spellings: `/:/` after a space (`-v`, `--volume`) or after `=` (`-v=`, `--volume=`), the attached `-v/:/`, and `--mount` with `source=/` or `src=/` followed by a comma or a space. Each shape is denied under any subcommand and four prefixes (`docker`, `rtk docker`, `*/rtk docker`, `*/docker`): 28 rows. The 3.0.0 row `Bash(docker run * -v /:/*)` needed a token before `-v`, so a plain `docker run -v /:/x img` passed, and `Bash(docker run -v /:*)` (legacy prefix syntax) matched nothing. Both stay until the next removal window. The `autoMode.soft_deny` docker entry now names `docker create`, `docker container run` and `docker compose up` next to `docker run`. Left to the classifier: attached flag clusters (`-itv/:/x`), a host path from a variable or a substitution, root aliases (`//`, `/.`, `/..`), upper-case mount keys and compose-file volumes. Test: `lib/tests/push-guard.test.sh` T41 locks the 28 rows.
- `lib/memory.sh index <kind>` exits 2 when the named registry exists but is not a readable regular file (directory, FIFO, dangling symlink, unreadable) or `.claude/memory` is not a searchable directory; `index` with no kind skips such a registry with a stderr line and exits 0. A non-regular `blockers.md` used to be skipped silently, so the session digest printed a false `- open: none`. The digest also prints `- open: unknown` on a `| BLK-` row it cannot parse.
- `cc <name> [profile]` (lib/cc.sh) raises the session's `oom_score_adj` to 500 before `exec claude` (raise-only, silent if the write fails). sshd's systemd override `OOMScoreAdjust=-1000` was inherited through tmux and dtach by every claude started with `cc`, so the OOM killer never picked a runaway session; `systemd-run --scope` rejects that property, hence the write inside the session (BLK-044). Test: `lib/tests/cc.test.sh` T7-oom.
- `lib/project-rules.sh` (`extract`, `emit`): the out-path check resolves the rule file's first existing parent physically and refuses (rc 2, `must stay under the project`) a path a symlinked component sends outside the project; 3.0.0 checked `..` lexically only. `emit` goes through the same check and reports `cannot create` or `not written` (no partial file) with rc 2 where it printed `emitted`. An `extract` that wrote the rule but fails to rewrite CLAUDE.md keeps the rule file and the rewritten text in a temp file and names both on stderr with the command to complete or abort; it used to delete both. `/onboard` and `/init-project` keep an existing rule on an rc 2 ending in ` exists` and stop on any other rc 2. Tests: `lib/tests/project-rules.test.sh` T9h (re-asserted), T9z3 to T9z13.
- `lib/memory.sh`: `memory_legacy_status` (the v1 status reader behind `memory.sh upgrade`, `/reconcile`, `/prune-memory`) ends an entry's range at the next heading of another entry of the same prefix, any level, outside a code fence, or at `## Index`: a `### BLK-` entry no longer lends its status to the `## BLK-` entry above, and a trailing `## Index` is no longer read. `memory.sh upgrade` on an entry with no strict status word writes the single word of its v1 `Status`/`Statut` label as the dated upgrade status line; when the `## Index` cell disagrees the body word wins and stderr says `kept body <word>, dropped Index <cell>` (the Index used to win); an Index `superseded`/`deprecated` still wins; a label without exactly one word is refused on a blocker and leaves the Index cell on a decision. Control characters from a v1 line or an Index cell print as `?`. `memory.sh journal` leaves exactly one blank line before a new date heading (a file ending with a blank line got two, one without a final newline got none). Tests: `lib/tests/memory.test.sh` T14l-gap, T15-statut-*, T15-bdr-*, T15-idx-*, T15-ctl-*, T15-trailing-index-not-read.
- `lib/pack-census.sh`: the retired gstack skill check matches `lib/gstack-removed.list` as fixed strings (`grep -qxF`); a pack entry name used to be read as a regex. A profile fragment carrying a top-level key other than `enabledPlugins`, `deniedMcpServers`, `disableClaudeAiConnectors` or `model` is now RED (`unknown top-level key(s) <keys>`) in `lib/pack-census-fragments.jq`. Test: `lib/tests/pack-census.test.sh` T13-unknown-key.
- `settings.json` denies more read and exec forms (28 entries): `awk`/`gawk`/`mawk` with `system (` (space before the paren), `-f` program files, `getline` and `| "` pipe-to-command; `cat` and `rtk read` (plus `*/rtk read` twins) on `.key`, `.pem`, `id_rsa` and `id_ed25519` without a directory prefix. Test: `lib/tests/push-guard.test.sh` T63 locks every row, T62 twins hold.
- Hooks: `hooks/code-limits.sh` keeps its per-session state in a private dir (`mkdir -m 700` without `-p`, else an existing dir is accepted only if it is ours, a directory and mode 700); `hooks/session-start.sh` bounds `memory.sh` and the feedback reminder with `timeout`, else `gtimeout`, else a perl alarm (stock macOS), never unbounded; each runner kills the command's whole process group at the deadline, and the perl one also TERMs a leftover after a normal exit; the gitflow pre-commit hook (generator `lib/gitflow.sh` and both copies) blocks when `git diff --cached` or its filter fails instead of letting the commit through. Tests: `lib/tests/code-limits.test.sh` T16, `lib/tests/session-digest.test.sh` SD19 and SD19b, new `lib/tests/precommit-failclosed.test.sh` PC1-PC4.
- `hooks/session-start.sh`: the memory digest prints `- open: none` when no blocker is open and `- open: unknown (memory.sh index failed)` when `memory.sh index blocker` fails or times out. Both cases used to print no blocker line, so a failed read looked like a clean slate. `lib/profile-state.jq` (`profile.sh current --plain`): a newline or CR in a printed value becomes a space, and a plugin id that does not match `\A[A-Za-z0-9._-]+@[A-Za-z0-9._-]+\z` is dropped, so a settings value can no longer forge a `plugin:` line. Tests: `lib/tests/session-digest.test.sh` SD9a-SD9d, SD12; `lib/tests/profile.test.sh` T28.
- doctor.sh: the user-scope residue check compares `enabledPlugins` and `skillOverrides` between HEAD and the working `settings.json` (it compared `enabledPlugins` only), so a UI write into user-scope `skillOverrides` that dirties the tracked file is now reported; the pass and skip lines name both keys. MIGRATION "Profiles and packs" step 1 restores both keys.
- `doctor.sh`: the `settings.json` model check passes on `opus[1m]`, the tracked default, and warns on any other value. It checked for `opus`, so a clean install warned on the tracked model.
- Agents and skills (77041e5): client-handover reads the project root through a quoted heredoc and refuses a root with control characters; `lib/plugin-gate.md` prints single-quoted remedies, never runs an unsafe root, checks against the git common dir and refuses `$HOME` (as `lib/profile.sh` now does); plugin-advisor recommends `minimal` only from project signals; onboard and tour use the packs vocabulary; graphify labels match the install trap.
- `mods/` type-check under `claude plugin validate --strict` (CLI 2.1.323 started type-checking mods): 17 sites narrowed, failure behaviour unchanged (6433e4d, BLK-049); the write guard has since moved to fail-closed (see Changed).
- model-router: a Skill call whose answer carries `isError` (refused or unknown skill) no longer opens the write guard for the rest of the session. Test: `mods/model-router/hooks/register.test.ts` (GUARD: an isError Skill answer leaves the latch closed).
- `settings.json`: the `autoMode.hard_deny` entry "Disarming the guardrails" now names turning a mod off as disarming: `"enabled": false` in `~/.claude/<mod>.json`, a mod's `enabledPlugins` entry set to false, or `profile.sh disable` of a mod. These switches turn off the model-router write guard and the memory mod; the user still sets them by hand.
- `lib/gates.sh` (GATE 0 floor): an unindented line under `## ACCEPTANCE CRITERIA` that starts with a digit but is not `N. text` (`1b.`, `1.1`, `2)`) is now a parse error, `malformed criterion label at line N`, and a second `CHECK:`, `EXPECT:` or `EVIDENCE:` on one criterion is one too, `second CHECK: at line N in criterion M`. Either gives `VERDICT: ERROR(n)` (rc 2) and no CHECK runs. An oracle under a label the parser missed used to overwrite the previous criterion's, so a failing criterion could read MET. A label that is not digit-led (indented, bullet) is caught only when the criterion before it already has that attribute; after a manual criterion its oracle is still absorbed. With no criterion parsed, the `no numbered criteria` error now ends with the first parse error. Test: `lib/tests/gates.test.sh`.
- `lib/gates.sh` (ABANDON): `ABANDON:` needs a numeric criterion id followed by whitespace or end of line. `ABANDON: 1b …` and `ABANDON: 1.1 …` used to abandon criterion 1 silently (the regex took the leading digits); they and an id-less `ABANDON: <reason>` are now a parse error, ``malformed ABANDON at line N (want `ABANDON: N reason`)``, verdict `ERROR(n)` (rc 2). An indented `ABANDON:` line, ignored before, now counts. Tests: `lib/tests/gates.test.sh` (5 cases).
- Security gate readers (`lib/verify-secure-loop.md`, `agents/security-auditor.md` ORCHESTRATOR PROTOCOL, `skills/hotfix/SKILL.md` STEP 4) no longer read `DEGRADED` as a value of the `SECURITY — VERDICT:` line. The auditor prints `VERDICT: PASS` on a scan without semgrep and reports DEGRADED on its `TOOL:` line, so the old `DEGRADED` branch never fired: a degraded scan read as a clean PASS, the checklist result and the `make plugin` hint were never surfaced, and hotfix's `SECURITY: DEGRADED (checklist only)` summary could not be reached. The `PASS` branch now reads the `TOOL:` line first, and a PASS with no `TOOL:` line is a structural failure (one fresh retry, then escalation). `lib/effort-shift.md` § Advisor names the `TOOL:` line in the feat/bugfix skip condition. The auditor's output format is unchanged. Test: `lib/tests/loops-light.test.sh` (DEGRADED on the TOOL line).
- **Advisor in sub-agents**: opus sub-agents, general-purpose ones included, called the `advisor` tool on their own: 30 calls, 7.1M input tokens. The tool is listed to every sub-agent, its own instructions ask for calls, and the rule in `CLAUDE.global.md` reached them only as an attachment. A new SubagentStart hook, `hooks/subagent-advisor.sh` (`settings.json`, timeout 5 s), tells every sub-agent at spawn not to call it unless its agent definition or its dispatcher's brief allows it, then exactly once when the tool is listed. The allowed set is plan-challenger, verifier, `analyzer` and an opus code review (`/ship-feature` STEP 6, `/init-project` STEP 10, a standalone subagent-driven-development final review), whose brief allows one call. plugin-advisor, security-auditor, seo-analyzer, geo-analyzer, doc-syncer, commit-changer and handover-doc-writer, and the opus briefs of `/onboard`, client-handover-writer and `/tour` Phase B, carry a never-call line. A standalone subagent-driven-development run dispatches every worker on sonnet, task reviews and fix rounds included. `Advisor:` rows gain `not called (sub-agent)`. Test: `lib/tests/subagent-advisor.test.sh`.
- `lib/gstack-playwright.sh` (`make plugin`, `make update`): the gstack Playwright bump also fires on any OS, macOS included, when the installed Playwright is below 1.60.0, which hangs at browser extraction on Node 24.16+ (gstack issue #1703). It used to return at once on a host without `/etc/os-release`, so macOS kept 1.58.2. The bump installs the exact version 1.65.0 (`bun add --exact`, one constant) where it asked for `playwright@latest`. Every path prints what it did: no bump needed with the version found, bumped to the new version, a failed `bun install`, or a bump that left the version unsafe. The edit leaves `package.json` and `bun.lock` modified in the submodule, which blocks a later `git submodule update --remote` there until it is discarded by hand. Not verified on macOS yet: the reported freeze at `Installing Playwright Chromium` is not confirmed solved. Tests: `lib/tests/gstack-playwright.test.sh` T18-T28.
- reference-transaction hook: when `git pack-refs` prunes the loose `main`/`develop` ref (same value already in `packed-refs`, no lock held), the prune is no longer vetoed as a deletion.
- `settings.json` denies a typed `rtk git push` and `rtk git merge` (bare and absolute-path forms); the rtk hook never emits either (push rc 3, merge rc 1), so only a typed form reaches the matcher. Adds the rtk twin (bare and absolute-path) of every plain deny whose command head keeps an rtk allow: `git branch` delete forms (`-D`, `--delete --force`, `-d`, `--delete`, `-dr`, `-rd`), protected-branch renames (`-m`/`-M` `main`/`develop`), `grep * .env`, `grep * .env.*`, `diff * .env*`: 30 rows. `lib/tests/push-guard.test.sh` T64 locks the push/merge rows, T65 censuses the twins, each with a positive control.
- `hooks/extract-guard.sh`: the refusal for a destination it cannot check (`$VAR`, `$(…)`, a glob or brace) now says only a literal path or a leading `$HOME` is read, never a variable, even one set earlier in the same command. Refused extractions were retried with a variable set in the same command and refused again. Verdicts unchanged. Tests: `lib/tests/extract-guard.test.sh` (2 new checks on the refusal text).

## [3.0.0] — 2026-11-12

### Added
- **Secure-by-default guardrails**: `rules/secure-by-default.md` (always on) makes six domains baseline on every project (the Supabase and cloud-function detail lives in the path rules `rules/supabase.md` and `rules/cloud-functions.md`), plus systematic API and access hygiene (auth on every route, CORS, secrets, passwords hashed with argon2id or bcrypt, never compared in clear, logged or hardcoded): hosting (rate limit, CDN and firewall, hard spend cap), Supabase (RLS on every table, owner-scoped policies, no service role key client-side), SMS and email (recorded consent, unsubscribe, STOP), cloud functions (no self-trigger, instance cap, budget stop), injection (bound values in raw escapes, `format()` for dynamic SQL, allowlisted filters, no shell into a DB tool), exposure (no data in the console, no production source map, no debug flag, no secret in hydrated state, data attributes, hidden fields or shipped comments). `/guardrails` audits them: a stdlib Python scanner (`skills/guardrails/scripts/scan.py`, FAIL / WARN / MANUAL, exit 1 on FAIL) then judgment, report in `.claude/audits/GUARDRAILS.md`. The security-auditor gate runs the scanner's `api` and `supabase` domains and blocks on FAIL. Items only a provider dashboard can set stay MANUAL, never claimed done. An optional read-only live probe (`skills/guardrails/scripts/probe.py`, `--live`) confirms a finding from outside on a target the user owns and names: anon-read, cross-user, no-auth route, CORS reflection and a capped rate-limit burst, verdicts OPEN / CLOSED / SKIPPED / ERROR. An `exposure` block in the plan adds three read-only probes, meant for a production build or a staging URL: a served or inline source map for the page's scripts, a stack trace in a 404 or a user-named error route, sensitive keys in a JSON response (identifier-shaped names printed, never values); a target the probe could not observe is SKIPPED or ERROR, never CLOSED, and every plan path must start with `/`. It sends GET, HEAD and OPTIONS only (one opt-in POST burst, capped at 25), requires `--authorized`, takes secrets from the environment never the command line, never follows a redirect to another host, and stops at a request budget. After the report, `/guardrails` proposes fixes (plan phase, so Fable when the router can switch), applies only the ones the user accepts through the `bugfixer` executor and the `lib/verify-secure-loop.md` gates, then re-scans: each accepted fix is a contract criterion whose oracle is the scanner (`--assert-absent RULE:path`, marker `GUARDRAILS-CLEAR`), and a full pass against the pre-fix baseline (`--baseline`, marker `GUARDRAILS-NO-NEW`) catches regressions; a live probe replays on the user's go; two rounds at most, residuals reported open; `--report-only` keeps the audit alone. Suites: `lib/tests/guardrails-scan.test.sh` (clean fixture plus one mutant per rule, check modes, `gates.sh` integration) and `lib/tests/guardrails-probe.test.sh` (probe logic against a localhost fixture server).
- **/a11y skill**: accessibility leaves `/guardrails` and becomes its own skill. Same A11Y-* rules (img alt, field label, click without keyboard, focus outline removed, positive tabindex) on the shared scan engine (`skills/guardrails/scripts/scanner.py`, a `Catalogue` per CLI; `skills/a11y/scripts/scan.py`, markers `A11Y-CLEAR` / `A11Y-NO-NEW`), a Tab-only walk of the main flow on `--live` through `/browse` (marked not done otherwise), report `.claude/audits/A11Y.md`, fixes proposed with the alt and label wording as the user's choice, applied through the bugfix circuit (`bugfixer`, verify-secure gates, `bugfix/a11y-<date>`), re-pass against a baseline. The keyboard, alt and label doctrine moves from `rules/secure-by-default.md` to the lazy `rules/a11y.md` (loads on UI files only; `rules/web-building.md` points at it). `/guardrails` scans `injection` (INJ-*) and `exposure` (EXP-*) instead, with per-language SQL patterns, shared `code_files` / `hits` / `dedupe_lines` / `client_reachable` helpers and a walker that lists files over 1 MB by path; `--domain a11y` is a usage error there. `/web-validate` keeps full WCAG conformance. Suite `lib/tests/a11y-scan.test.sh`; routing row `reflect`; a top-level skill in no pack, so on under every profile.
- **memory mod**: `mods/memory/`, a Claude Code mod, captures Bash failures (`Exit code N` whose last line is error-shaped (a word like error, fatal, cannot, denied, a shellcheck code), redacted at capture (env secrets, vendor key prefixes, `--token` flags, API-key headers and cookies, JSON/YAML password/token/secret pairs, a 40-hex URL user; residual `user:p@ss@host` partial), sub-agent ones marked) and milestones (a `feat`/`fix` commit, a `gitflow.sh finish`, a `make test` red then green) in the plugin `$.store` (3 sessions per project, 50 failures each, 1 MiB). One context note at the first prompt after a milestone; the `mcp__memory__memory_pending` tool lists milestones and failures as `NEW` or `known <ID>` against the BLK/LRN entries, and `/capitalize`, `/close` and the CAPITALIZE steps call it first. It never writes a registry. Off with `{"enabled": false}` in `~/.claude/memory.json`. Residuals: concurrent sessions last writer wins, non-Bash failures not captured, noise 83 % measured before the filter, cut by two thirds (`NOISE.md`).
- **memory recall**: the memory mod hands registry entries back. A composer prompt of 5 content words or more that opens a context, follows 30 minutes idle or holds a design or analysis word gets up to 3 live BDR, LRN or BLK entries (BM25 top 30, one haiku rerank bounded to 5 s), and a Bash failure matching a live BLK or LRN entry gets a `memory: known <ID>` line; 1500 characters per turn, each entry once per context, sub-agents on the error channel only. `hooks/session-start.sh` prints a `memory digest:` (open BLK from `memory.sh index blocker`, 3 Actionable TODO items, last journal line, 800 characters, TODO dropped first) on startup, clear and compact. `"recall": false` in `~/.claude/memory.json` cuts the injections; each one is logged under the `l:<root>` store key for phase 4d. Measured precision 54 to 61 % against the 64 % bar, so recall ships switchable.
- **/memory-feedback skill (phase 4d)**: labels the memory mod's recall injections relevant or irrelevant from the transcripts, with a 5-entry spot check by the user and a miss search on up to 5 asks. It reports prompt and tool precision, per-trigger and third-pick precision, the late share, rerank p90, misses, noisy and promotion candidates, and the two gates (prompt 20 asks or 35 days, tool 10 injections with one 35-day extension). Reader `lib/memory-feedback/reader.ts` (bun: `worksheet|apply|sample <dir>`), thresholds in `lib/memory-feedback/thresholds.ts`, local data in `~/.claude/memory-feedback/` (`labels.tsv` append-only plus `.bak`, `state.json`, `FEEDBACK.md`), never in git. A session-start banner line (`lib/memory-feedback-remind.sh`) prompts a run when none happened or the last is 5+ days old, and goes silent once both gates are recorded or with `"recall": false`. The memory mod's prompt-recall log records gain `cands` and `ms`. Routing row `memory-feedback: reflect`.
- **model-router mod**: `mods/model-router/`, a Claude Code mod (function-hooks plugin), routes every repo skill and agent from phase rows (`plan`, `reflect`, `orchestrate`, `escalate`, `judge`, `audit`, `implement`, `write`, `verify`, `explore`, `apply`, `mechanical`; built-ins Explore on sonnet/medium, Plan on opus/xhigh). A typed skill routes the main loop to its row, and a best-tier row holds across turns in a run slot until `/route clear`, `/route off`, a user `/model` or a typed skill on a non-best row. Agents get their row's model at spawn (within the tier, upward only) and its effort on every step; explicit Agent params win. Orchestrators declare their phases through the `mcp__model-router__route` tool. `ultrathink` in a prompt sets the turn's minimum effort and `/route effort=max` holds until `/route clear`; the built-in `/effort` is not a lever inside a run. `/route show` names the run slot (`main: run <phase>`), and a `null` row in the override drops a default row. The model gets a `route` tool and the user a `/route` command (`show|clear|off|on|reload|pending|ask on|off|forget <name|all|projects>|<phase>|model=<alias|id> effort=<level>|switch on|off|verbose on|off`). Optional per-machine config `~/.claude/model-router.json`, where `"enabled": false` turns it off on that machine. The spinner suffix and the status line show the route in force. It loads in every session through the tracked symlink `skills/model-router` (`model-router@skills-dir`). `make doctor` gains a Mods section; suite `make test suite=lib/tests/mods.test.sh`. Known limits: a main-loop switch (a `/model` hand pick excepted) runs only while the cold read it costs (the context minus what the target model's prompt cache holds) fits `upgradeMaxTokens` (200000) or `downgradeMaxTokens` (120000), and a downgrade also needs `mainModelSwitch` (on by default, off on any non-boolean value); the hooks send full model ids, so the `models` table has to follow new versions.
- **model-router first-use confirmation**: `mods/model-router/routing.json` (tracked) is the single source of the phase table and of every skill and agent row, and keeps the decisions: `confirmed`, `changed` (`from`/`to`), `projects` exceptions keyed by the origin remote reduced to `host/path` (credentials and local paths never stored), and `ask`. The first use of a rowed typed skill, a rowed agent spawn or a main-loop phase declared through the `route` tool opens a dialog with context: the skill's description (first sentence of its `SKILL.md` frontmatter) or the agent's, the phase with its `about` line (a new field on each of the 12 phases) and the model id and effort the next step really runs on. A row offers Later, Keep or Change; a main-loop phase Later or Keep. Change asks the model (fable, opus, sonnet, haiku with their tier), then the effort among those the phases of that model use (skipped when there is only one), then Everywhere or This project only; the pair maps to an existing phase (rows stay phase names, the same phase counts as Keep, a pair no phase offers is added by hand as a new phase). A skill-row change toasts the model and effort it now runs on, with the `/route switch on` hint when the main loop holds back a downgrade; a free-text answer counts as Later. One dialog at a time, never in headless (`-p`) runs or inside a sub-agent. Only a dialog answer, `/route ask on|off` or `/route forget` (which takes decisions back; a changed row returns to its shipped phase, the frontmatter floors stay yours to realign) writes the file (serialized, 64 KiB cap, never created when absent); each write asks you to commit it from the config repo. `/route pending` lists unconfirmed rows and phases. Layers: routing.json < `~/.claude/model-router.json` (its `ask` wins); a project's `.claude/model-router.json` is never read. Tests: `mods/model-router/hooks/register.test.ts`.
- **model-router `/model` scope**: a `/model <name>` typed in the composer, or a pick in the `/model` picker, with a model the table knows asks where it applies. The picker's switch is held first (PreModelSwitch deny; the engine prints that a hook blocked it); a pick while another dialog is open is refused with `answer the open dialog first`. This project writes the full id as `model` into the project's `.claude/settings.local.json` (created if absent, refused through a link) and sets a sticky model route. This conversation sets the sticky route only. Everywhere runs the native `/model` (user `settings.json`). Both non-native answers drop the run slot and keep a sticky effort. With the picker's Default, an unknown name, a headless run or another origin, the native command runs with no question. A model chosen in that dialog always switches: it bypasses the cold-read caps and the `mainUpgrade` / `mainModelSwitch` flags, and while it is marked down or outside a known window it waits and the automatic chain decides. A native switch or `/clear` drops it; `/route model=` keeps the caps. Known limits: the `/config` Model row still writes user `settings.json`; a dialog never answered has no timeout. Tests: `mods/model-router/hooks/register.test.ts`.
- **Manual-push mode**: `git config gitflow.autopush false` (human-set) now stops every push the gitflow lib makes, not only the post-commit / post-merge hooks. `gitflow start` and `finish` branch, commit and merge locally and push nothing; `gitflow delete` leaves the `origin/` copy in place and prints `git push origin --delete <br>` for the user to run. `hooks/unpushed-guard.sh` stays silent at turn end in this mode and opens each session with one `ℹ manual push mode:` line counting the commits no remote holds across every local branch; an unparseable or unreadable `gitflow.autopush` value is treated as manual push mode too, and that line names it. `hooks/push-guard.sh` (PreToolUse, `Bash|Monitor`) refuses any `git push` Claude types while `gitflow.autopush` reads false in the session cwd or in a literal `-C`/`cd` directory the command names (global config counts outside a repo); the refusal tells the user to run it with `! git push`. It reads the mode through the same lib verb as every other reader and fails closed: an unparseable or unreadable value reads as manual, and an internal error, a missing `lib/gitflow.sh`, more than 20 distinct directory tokens in one command (capped before any token is classified), a `cd`/`-C` directory token mixing quoted and unquoted parts, or a payload jq cannot parse whose raw text looks like a push refuse the push (these pathological cases fire in auto mode too). Directory tokens are read as whole shell words, adjacent quoted segments and backslash escapes included. Once the text looks like a push, the command is split into simple commands (quotes, escapes, separators, heredoc bodies dropped) and a push must be git's own subcommand in one of them: `grep "git push"`, `git log -S "git push"`, `git config --get push.default`, `git stash push`, a heredoc quoting a push or a commit message naming one are allowed; `bash -c` scripts are re-checked, wrappers (`sudo`, `env`, `eval`, `xargs`, `timeout`, `git subtree`...) and assignments keep the text verdict. The misses listed in its header fall to a new `autoMode.soft_deny` rule that no request in the turn clears. The session banner adds `🔒 push : manual (autopush=false) — ! git push` when the key reads false, and `🔒 push : manual (autopush bad) — ! git push` when the value is invalid. Skills read the mode through a new lib verb, `bash ~/.claude/lib/gitflow.sh push-mode`: it prints `auto`, `manual` or `invalid` (rc 0) and names an invalid value on stderr (printable characters only, 64 at most). It is the one reader a skill may call, since the `git config` read of the key is denied to Claude. Skills push nothing on their own, except the `/release-candidate` tag in auto-push mode on an explicit go. Every "on origin" or "not pushed" line they print comes from `git rev-list --count origin/<br>..<br>` read after the fact, with the complete `! git …` command when something is left for the user to push. An invalid value (anything but unset, true or false, or a read that fails) is manual push mode for every reader and is named where it is read (see Fixed). Tests: `lib/gitflow-test.sh` T11b (push-mode verb), T18m and T18q blocks, `lib/tests/unpushed-guard.test.sh` T10-T16, `lib/tests/push-guard.test.sh`.
- **extract-guard hook**: `hooks/extract-guard.sh` (PreToolUse, `Bash|Monitor`) refuses a package or archive extraction into `/` or a system directory (`/usr`, `/etc`, `/bin`, `/sbin`, `/lib*`, `/boot`, `/opt`, `/var`, `/srv`, `/root`, `/sys`, `/proc`, `/dev`; `/var/tmp` and `$HOME` stay free), after `dpkg -x` into `/` replaced the usr-merge `/bin` and `/lib` symlinks with real directories. Watched: `dpkg -x`, `dpkg-deb -x`/`-R`, `tar x` (`bsdtar`, `gtar` too), `unzip`, `cpio -i` and `-p`, recursive `cp`; the destination comes from `-C`/`--directory`, `unzip -d`, `cpio -D`, `cp -t` or the last argument, or from a `cd` before the command. Every quoted word holding a blank is re-scanned, so a script run through `ssh`, `vaas-cli ssh`, `bash -c`, `sudo sh -c` or `find -exec` is checked, as are `$(…)`, backticks and heredoc bodies. A destination it cannot resolve (`$VAR`, `$(…)`, a glob or brace) is refused, and so are a command over 64 KiB that names a watched tool, nesting deeper than three levels and an awk failure (fail closed). The refusal says to list the archive (`dpkg -c`, `tar tf`, `unzip -l`), extract into the literal path `mktemp -d` prints and use PATH or PYTHONPATH; a real system install is the user's to run with `!`. With jq, awk, grep, sed, tr or wc missing it warns once on stderr and allows. The misses listed in its header (a destination built outside the text, old-style `tar xfC`, archive members escaping a safe `-C`) fall to a new `autoMode.soft_deny` line. Doctrine bullet in `CLAUDE.global.md` § Destructive tools & data loss. Tests: `lib/tests/extract-guard.test.sh` (134 checks).

- **model-router prompt classifier**: a plain prompt typed in the composer (12 characters or more, not a slash command, not mid-turn, never under `-p` or in a sub-agent) that no keyword rule, skill, run slot, `/route` or floor covers is labelled by one call to the engine's small model (`design`, `analysis`, `coding`, `bookkeeping`, `chat`), bounded to 3 s. The label maps to plan, reflect, implement or apply and the turn takes that phase's route: its effort, and its model under the switch and the downgrade cap, never above the session model (an `ultrathink` floor raises the effort only, the guess's model holds); no dialog, no file write, gone at the end of the turn, replaced by any route call or typed skill, and dropped for that turn by a `/effort` typed between turns. Three failures in a row pause it for `cooldownMinutes` (one toast, `classifier: paused` in the status line). `"classify": false` in `~/.claude/model-router.json` and `/route classify on|off` turn it off; `/route show` prints `classify:`. The status line reads `route: classifier <phase>` and `/route verbose on` adds `(<phase>: classifier)`.
- **model-router cold-read caps**: both main-loop caps measure the cold read a switch costs, from a per-model record of main's last step, warm within the engine's prompt-cache TTL (`cache_ttl` 5m or 1h from main's model-switch events, 1 h before the first, kept across `/clear`; records cleared by `/clear` and `/route reload`), plus the submitted prompt the engine's usage may not count yet (code points / 3 of its text, context entries and a typed skill's body, added at the turn's first main step unless usage already grew by half of it; a `document` attachment blocks the switch for that step); `downgradeMaxTokens` (default 120000) joins `upgradeMaxTokens` (200000). A model-loaded helper skill inside a best-tier run moves effort only; main routed onto a model whose window the context outgrew returns to the session model. `/route show` prints `switch: on (downgrade, cap 120000 tokens cold, ttl 60 min)`, the status line shows ` · switch off` only when the switch is off, the skip line is logged once per cap crossing and the change toast names a cap hold. A built-in `general-purpose` agent that main spawns with no model while main sits below the session model starts on the session model instead of inheriting the lower one.
- **Phase 2 guards (BDR-125)**: the deterministic half of the gitflow and routing doctrine. Merge gate: `ask` rules on `git merge *`, `bash *gitflow.sh finish*` (it also asks on the quoted `bash "$HOME/.claude/lib/gitflow.sh" finish` every skill types) and `sh *gitflow.sh finish*`: every finish raises one permission prompt, `/close` and `/capitalize` 5C included; a declined prompt stops the flow with "nothing merged, branch kept". Shell forms: `ask` on `sh -c` and its flag forms (`sh -ec`, `bash -lc`, `dash -c`), a bare `bash`/`sh` fed by a heredoc, `bash <(…)`, `/bin/sh`, `/bin/bash`, `/usr/bin/sh`, `/usr/bin/bash`, `/usr/bin/env sh|bash`; `deny` on `awk *system(*`, the flag forms `head|tail|cat * .env*` and `* */.env*` (the plain deny missed `head -5 .env`), and an `rtk read` twin (relative and absolute) for every `cat|head|tail` deny, locked by a census (push-guard T62, T63). Each rule was proven in a saved headless bench in auto mode (`.claude/tasks/plans/2026-11-02-phase2-bench/`); `ask` raising a prompt in an interactive auto-mode session was checked by hand. Not covered by a static rule, written down as `autoMode.soft_deny` "Static rule blind spots": `$(…)` in command position, a quoted literal argument, inline interpreters and a sourced `gitflow_finish`; `git -C <dir> merge` escapes the merge `ask` and is not in that entry. A script piped into `bash -s` is refused by the existing deny `Bash(* | bash -*)`. Routing guard in model-router: a main-loop Edit, Write or NotebookEdit of a code file (config included; `.md`, `.txt`, the project's `.claude/` outside `worktrees/` and `docs/` are free) is redirected ("model-router: code is written inside a skill run. Enter /hotfix (≤2 files, obvious fix), /feat, /bugfix or /ship-feature, or re-enter the skill you were running, then make this edit") until a skill ran on the main loop in the session, a phase was declared this turn, or a typed `/route` holds; sub-agents write freely; `/route clear`, `/route off` and `/clear` re-arm it; a `/model` hand pick does not open it; a register.ts reload resets it. A new `autoMode.hard_deny` entry says a redirect is followed, never routed around, and `permissions.ask` is never edited to pass a gate. code-limits hook (PostToolUse, `Edit|Write`): the lines a file gained over 80 columns, in our code only (`lib/code-origin.sh`), once per file per session, as context, never a block; silent in a repo the origin check calls foreign, this one included unless `git config claude.origin ours`.
- **model-router ask before Fable**: before a route lifts the main loop, or a rowed agent, onto Fable from another model, the mod asks once per span with the origin (skill, agent, `route` tool, `/route`), the phase and its `about` line, the model and the effort: `Fable`, `Opus instead (big tier)` (the span resolves through the `big` tier at the phase's effort, offered only while Opus is up) or `Stop asking this session` (paused until `/clear`). A best-tier skill the model loads counts as a skill row; a spawn keeps one answer per agent type per session. Never headless (`-p`) or inside a sub-agent; a dismissed dialog runs Fable; no answer is written to `routing.json` (`confirmed` included). `routing.json` gains `askTier` (`best`, or `false` to turn it off; the machine config wins), set by `/route ask-tier on|off`; `/route show` prints `ask-tier:`. Known limit: when a Fable breaker hold or a cold-read cap lapses later, main upgrades without asking. Tests: `mods/model-router/hooks/register.test.ts` (TIER).
- **/explain-diff skill**: turns a change (commit, range, branch, merge, PR, staged or uncommitted work) into one self-contained HTML page saved outside the repo, under `~/Documents/explanations/<project>/YYYY-MM-DD-<slug>.html`. The page has a background, an intuition built on toy data with HTML diagrams, a code walkthrough grouped by concern and a 5-question interactive quiz. Adapted from Geoffrey Litt's explain-diff gist. A bundled template (light and dark, works offline) and a checker (`scripts/check_explanation.py`: file name, location, sections, quiz, code escaping, no ASCII art, no em-dash) hold every page to the same floor. Routing row `reflect`; profiles full, max and dev.
- **Project path rules (CLAUDE.md split)**: `lib/project-rules.sh` (`check`, `matches`, `sections`, `extract`, `emit`, optional `-C <dir>`) is the glob oracle for `.claude/rules/<name>.md` rules, one-line `paths:` frontmatter, loaded on Read of a matching file; suite `lib/tests/project-rules.test.sh`. `/onboard split` classifies an existing project CLAUDE.md section by section behind a gate and moves the path-bound ones into rules on a `chore/claude-md-split` branch. `extract` also moves a `###` subsection (heading passed as `'### <title>'`; a bare heading stays `##`), which ends at the next heading of level 3 or less outside a fence, and `sections --depth 3` lists each `##` section's subsections with their sizes, so `/onboard split` can move a path-bound subsection out of an always-on parent (one `### <title>` row; a row's parent is never itself a move row). `extract` refuses an absolute `<out>`, one with a `..` part, or one that already exists (a dangling symlink included), with rc 2 and the reason on stderr, and leaves the source CLAUDE.md untouched when the rule directory or file cannot be written. `/onboard` and `/init-project` emit `docker`, `testing` and `ci` rules from `templates/project-rules/` when their globs match. This repo's CLAUDE.md now keeps its header, Health Stack and a pointer; four sections load as path rules.
- **InstructionsLoaded logger**: `hooks/instructions-loaded.sh`, wired in `settings.json`, appends one JSON line per instruction file loaded to `~/.claude/logs/instructions-loaded.jsonl` (rotated above 5 MB), the proof that a path rule loaded.
- **Memory registries v2, single writer**: `lib/memory.sh` is the one writer and reader of the `.claude/memory/` registries (every verb takes an optional leading `-C <dir>`): `add <kind> --title … --body-file … [--status …] [--supersedes <ID>]` appends an entry with the next ID from the headings and prints only the new ID (a body line starting `## ` outside a code fence would split the entry and is refused, rc 2); `status <ID> <text>` appends a dated `**Status (<date>)**:` line; `journal <line>` appends under today's `## YYYY-MM-DD`; `index [<kind>]` prints ID, date, title and status from headings and bodies; `check [--staged]` verifies heading shape, unique IDs, no Index and no open fence (a v1 file is named, never failed); `upgrade` migrates v1 to v2 (Index-only dates and statuses become body lines, `format: 2` added, `## Index` removed, every v1 heading dialect becomes `## ID — title (date)`), after an oracle on IDs, check and blocker verdicts, else rc 2 with the file untouched (a duplicate ID, a non-table Index, or a blocker the v1 reader closed only through prose, a mixed or a negated Status line is refused and named with the `memory.sh status` remedy; a v1 closure is carried over only from a `Status`/`Statut` label holding one closed, non-negated word, at most one upgrade status line per entry). Writes run under a lock in the git common dir (a stale lock is stolen by one waiter at a time; a steal marker left empty over 60 s counts as a dead stealer and is cleared), on a verified backup restored on failure or signal. `templates/memory/` ships v2 templates; the session banner adds `registry v1: N file(s) (memory.sh check)` while a project registry is v1. Suite `lib/tests/memory.test.sh`.
- **Architecture defaults carrier**: `lib/architecture-defaults.md`, read before proposing a stack (new project, scaffolding, stack brainstorm, whole-project rewrite): public sites never SPA, Rust by default, web APIs versioned. Path rules `rules/supabase.md` and `rules/cloud-functions.md` hold the full Supabase and cloud-function domains. Suites `lib/tests/user-rules.test.sh` and `lib/tests/doctor-automem.test.sh`.
- **Packs**: nine skills-dir packs under `skills/pack-<n>/` (design, scroll3d, seo, web-validate, gstack-dev, gstack-browser, gstack-design, higgsfield, extras), each a manifest plus tracked symlinks into `skills-external/` (seo, geo, web-validate and site-motion are real directories inside their pack). The installers only fill `skills-external/`; a pack is on or off as a unit. `lib/pack-census.sh` checks the packs (every skill linked once, targets resolve, doc citers) and runs in `make test`.
- **Profiles as settings fragments**: `lib/profiles/<n>.json` replaces the flat-link profiles. `lib/profile.sh` verbs: `list`, `show`, `current` (`--plain` for hooks), `set`, `unset`, `enable`, `disable`, `diff`; `-C <dir>` targets a project, `make profile cmd="set X" dir=/path` and `make profile-current dir=/path`. A project with no local profile runs the manifest defaults (= `full`).
- Nine profiles: `full`, `max`, `minimal`, `dev`, `design`, `web`, `seo`, `qa`, `audit`. `backend` (= `dev`) and `web-full` (= `full`) were identical fragments and are gone; the census refuses two equal fragments.
- **`cc <name> [profile]`**: `lib/cc.sh`, sourced from `~/.bashrc`, starts a conversation under a profile fragment through `--settings`.
- The design gate, the plugin gate and advisor, the statusline, the session banner and `doctor.sh` read `profile.sh current --plain`. `doctor.sh` gains Packs and Profiles sections and checks that `cc.sh` is sourced.

### Changed
- **rtk hook passes rtk-ask commands through**: a command rtk's registry asks about (rc 3) now reaches Claude Code unrewritten, so the native `ask` and `deny` rules judge it as typed (a `rtk git push origin :ref` rewrite escaped both). Visible effect: `git push`, `git stash pop` and the install forms raise their native permission prompt. `/release-candidate` runs `gitflow.sh finish` and the tag in the main loop, the release-executor keeps the prep span only (a sub-agent cannot put the finish prompt to you, BLK-018). The ceiling doctrine is model-agnostic: the main loop writes no code outside a skill run.
- **model-router bare `/model` dialog**: a bare `/model` opens the router's dialog (model, variant, scope), so the scope question also comes when the pick is the current model (fable, opus, sonnet; a current haiku goes through `/model haiku`). Step 1 asks fable, opus, sonnet or `Other model (native picker)` (the native picker, run with the slot free so a pick inside it asks its scope); step 2 asks Standard or `[1m]`; step 3 is the existing scope question. Esc or free text changes nothing. Tests: `mods/model-router/hooks/register.test.ts`.
- Registries are written only through `lib/memory.sh`, never by Edit (`CLAUDE.global.md`, Memory registries); every CAPITALIZE step (`/feat`, `/bugfix`, `/hotfix`, `/ship-feature`, `/capitalize`, `/init-project`, `/onboard`, `commit-changer`) and the gated capitalize offers of `/tour`, `/deploy` and `/audit-delta` write through `lib/capitalize-commit.md` § WRITE.
- `lib/memory-commit.sh commit` runs `memory.sh check --staged` first: a staged v2 registry that removes or rewrites a line inside an entry, gains a duplicate ID, a bad heading or an open fence, or is deleted or downgraded is unstaged and refused with rc 6; a HEAD or staged blob git cannot read is refused too, and stderr names each memory path whose separate partial stage the refusal dropped, with its blob id and `git update-index --cacheinfo` restore command; v1 registries are skipped.
- `/prune-memory` drops its Index drift category (§ D): status fixes go through `memory.sh status`, merges through `memory.sh add --supersedes`, STEP 4 verifies with `memory.sh check` (`CHECK: OK`, was `INDEX SANITY: OK`).
- `lib/reconcile.sh` reads blocker status through the parser shared with `lib/memory.sh`: on v2, a heading `[tag]` or a labelled status line, last candidate wins, a status word negated in its clause (`not`, `no`, `never`, `pas`, at most one word between, no clause punctuation or arrow in between) does not count, resolved/superseded/deprecated closes the entry; the lexical reader is kept for v1. This repo's registries are upgraded to v2.
- `/prune-memory` reads decision and blocker statuses through one classifier, `reconcile_status_classify <file> <PREFIX>` in `lib/reconcile.sh` (`reconcile_blk_classify` stays as its BLK wrapper): a strict status word on v2, the single word of a status or statut label on v1, never the `## Index`, never a word in an entry's title or prose. Its obsolete candidates (a `proposed` decision older than 90 days, an `open` blocker matched by a commit of the last 30 days) come from those words only. A status no reader can map shows on an info-only `[Status unreadable]` count line with the `memory.sh status` command to set it; that line is never applied and is not part of `all`. `memory_legacy_status` (`lib/memory.sh`) accepts a `MEM_LEGACY_RE` override of its v1 line selector.
- impeccable is the Build path for all UI: it replaces `frontend-design` on the design gate's `# GATE-BLOCK:` list and leads the Build line of the design doctrine. `frontend-design` stays installed as the light path for a one-off visual. Detector rule count corrected 45 to 61 (BDR-119).
- model-router `verbose: true` logs transitions only: one line when main changes model or effort (`model-router: main: fable/high → fable/xhigh (plan: route tool)`), one hand-off line per dispatch and one per later effort move of an agent, each with its cause; the per-step, "answered by", spawn, route-tool and skill-path lines are gone. An agent answering on a model other than the planned one is said once. A non-boolean `verbose` falls back to `false`, said once.
- `verifier` and `security-auditor` run on a new `audit` phase (best/xhigh: Fable, Opus when Fable is down). Their frontmatter floor is `model: opus` (the verifier was `sonnet`): a fable floor would spawn the gates on a dead model during a credit outage. `judge` (big/xhigh, opus) keeps plan-challenger, analyzer and plugin-advisor. The `about` lines of `judge` and `verify` no longer claim audits or security review. The census `lib/tests/effort-routing.test.sh` floors a best-tier agent row on the tier's second alias (opus).
- `settings.json` session model `claude-fable-5-1[1m]` → `opus`: sessions start on Opus, and Fable is reached through the best-tier rows.
- Doctrine ceiling: the main loop on Fable writes no code past the `/hotfix` scope and hands larger work to `/feat` or `/bugfix` (Sub-agents rule in `CLAUDE.global.md`). README and the plan-challenge citers (`lib/challenge-plan.md`, `agents/plan-challenger.md`) now say the main loop runs on the `opus` session model and reaches Fable through best-tier rows.
- `/deploy` runs on the `verify` row (sonnet/xhigh, was `apply` sonnet/low). The row ships as such, its `changed` entry is dropped from `routing.json`, and the frontmatter floor follows (`effort: xhigh`).
- `lib/model-gate.md` calls the model-router `route` tool and takes its answer as the witness; with the mod off the gate stops and names `/route on`. The `model:` / `effort:` frontmatter of agents and skills is now the off-state floor, census-locked equal to the rows (`lib/tests/effort-routing.test.sh`; a row changed through the first-use dialog passes with a `WARN floor drift` line while its frontmatter still holds the shipped value). `analyzer` effort goes from high to xhigh. Built-in judgment dispatches carry an explicit `effort=`.
- `settings.json` denies every write form of the human-only `gitflow.*` keys (14 entries): any `git … config` spelling, section remove/rename, `git -c`, the git config env overrides, and Edit of `.git/config`, `.gitconfig` and `~/.config/git/config`. Side effect: Claude can no longer read `gitflow.autopush` through `git config` either; hooks and `lib/gitflow.sh` still read it. The `hard_deny` rule on routing around a guardrail now names PreToolUse hook refusals.
- `gitflow start` and `finish` warn on stderr when a base is behind origin and cannot fast-forward, instead of a silent `git pull --ff-only || true` (T18l, T18n).
- `/close` (`/capitalize` STEP 5C) no longer runs its own push of develop: `gitflow finish` already pushes develop in auto-push mode (BDR-095). The closing line reports the real state, read after the merge: pushed, manual push mode with the `! git push origin develop` to run, not on origin, push failed, or an invalid `gitflow.autopush` value named and treated as manual push mode. A finish whose merge landed but whose branch delete failed (rc 5/2/6) still reports the push state.
- `/client-handover` no longer asks "Push to origin now?" and no longer pushes: the hooks had already pushed in auto-push mode, and push-guard refuses it in manual mode. The agent reads the branch's ahead count after the fix-loop commits, at the deploy pause and before each end report. A pending push is handed to the user as `! git push -u origin <branch>` before the deploy pause, and both reports carry a `Push:` line. A branch name outside `^[A-Za-z0-9._/][A-Za-z0-9._/-]*$` is never interpolated into a command.
- `/release-candidate` STEP 6: in manual push mode, with an invalid mode value, or when main or develop is not on origin, Claude pushes nothing and prints one command for the user, `! git push --atomic origin main develop v<X.Y.Z>`. The tag-push question remains for auto-push mode with both branches on origin. The version must match `^[0-9]+\.[0-9]+\.[0-9]+$` before it enters a command or tag; `release-executor` checks it too and blocks on anything else.
- `/tour`: each summary row says `on origin` or `local only` with the `! git -C "<project>" push -u origin <branch>` to run. The tour never pushes or retries.
- model-router keyword prompt rules (`plan|design|architecture…`, `why|review|audit…`), the `ultrathink` floor and the derived `orchestrate` route of a main Agent dispatch set the turn's effort only, never a model: they no longer lift main above the session model, and a held best-tier run keeps its model. Fable on main comes only from a skill row, the `route` tool, a typed `/route` or a `/model` hand pick (BDR-123). Tests: `mods/model-router/hooks/register.test.ts`.
- `.gitignore` and `templates/gitignore/standard.gitignore` un-ignore `.claude/rules/` (`!.claude/rules/` after `.claude/*`); `lib/gitflow-test.sh` asserts the socle line.
- Context diet (BDR-125 phase 1): `CLAUDE.global.md` keeps one always-on line for the architecture defaults and points to `lib/architecture-defaults.md`. Design work moves to `rules/web-building.md` § "Design work — full toolchain", and `hooks/design-toolchain-reminder.sh` now tells the model to Read it and no longer fires on `<agent-message` hand-backs. API versioning moves to `rules/rest-api.md`. Graphify usage prints from `hooks/session-start.sh` only where `graphify-out/graph.json` exists. `rules/secure-by-default.md` keeps one line each for Supabase and cloud functions, telling to Read the path rule before writing a new file. Agent descriptions are 200 characters or fewer. Own gain about 2.8k tokens of always-on context (measured `/context` 30.5k to 26.2k).
- `settings.json` sets `"autoMemoryEnabled": false`. `make doctor` gains an Auto memory section (the setting, plus leftover files under `~/.claude/projects/*/memory/`) and checks the `~/.claude/rules` symlink (8 links). The session-start health check includes `rules`.
- `lib/tests/doctrine-citers.test.sh`: the file-citation census also reads nested `lib/<dir>/` paths, `~/.claude/` and `$HOME/.claude/` prefixes (mapped to this repo) and `templates/project-rules/`; a bare `.claude/rules/` citation resolves by citer (this repo's own rules from `.claude/rules/` or `rules/`, else `templates/project-rules/`); T6 also scans `templates/` and `.claude/rules/`, T3 keeps its roots.
- `link.sh` no longer links the design and scroll skills flat; impeccable moves to `skills-external/impeccable`. Docs and routing (`CLAUDE.global.md`, `/profile`, README, USAGE, ARCHITECTURE) speak packs.
- Measured headless on 2026-11-02: dev = `pack-gstack-dev`, 41 tools, 0 higgsfield (dev, qa and seo denied the connectors at the time); web = the six web packs, 199 tools, both connectors `connected` and 158 higgsfield tools listed in init; qa = `pack-gstack-browser pack-web-validate`; seo = qa + `pack-gstack-dev pack-seo`; qa and seo 41 tools, 0 higgsfield; reload canary in one flagless session (id `ee65507c-a958-411b-9580-8aca8105e326`): `/seo` unavailable on minimal, `profile.sh enable seo`, `/reload-plugins` -> "Reloaded: 3 plugins · 2 skills · 32 agents · 7 hooks", then `/seo` and `/pack-seo:seo` both load the SEO skill. `profile.sh current --plain` median 30 ms (target 50).
- Listing budget with the packs: measured headless on 2026-11-02 with `--model haiku` (name-only skills, entries 124 on full, 90 on dev): full default 58, 40000 11, 50000 0, 60000 0; dev default 9, 40000 and above 0. Set `SLASH_COMMAND_TOOL_CHAR_BUDGET=50000` in `settings.json` `env`, the smallest tested value with 0 name-only on full. Cost, estimated: full (48.5k - 30.3k bytes) / 4, about 4.5k tokens; dev 30.0k to 36.8k bytes, about 1.7k tokens. `env` is global, so every profile pays. Descriptions are no longer truncated at 50000 (natural size 48.5k). The default budget's absolute value was not read; it may depend on the model's context window.
- gitflow pre-commit (`lib/gitflow.sh`, generated `githooks/pre-commit` and per-repo `.githooks/pre-commit`) exempts on `main`/`develop` only staged paths under `.claude/memory/`, `.claude/tasks/`, `.claude/audits/`, `.claude/deploy/` and `.githooks/`, was all of `.claude/**`. A commit touching `.claude/rules/`, `.claude/settings.json`, agents or skills on a protected base is now blocked: branch first. Staged paths are listed with `--no-renames`, so a `git mv` from a blocked path into the allowlist is blocked too. Per-repo hooks pick it up at the next session start, the global ones at `make link`. Tests: `lib/gitflow-test.sh` T21d-T21h.
- `settings.json` gains `skillOverrides` setting the claude.ai-synced skills to `"off"`, global so a plain `claude` gets it too. Listed by name: a skill synced later stays listed until its name is added, and a same-named skill elsewhere is hidden too. A project re-enables one with `{"skillOverrides": {"<name>": "on"}}` in its `.claude/settings.local.json`. The reason is listing cost: every synced skill is listed in every session's context. Measured headless on the full profile on 2026-11-09, CLI 2.1.319: Skills 16.2k to 12.5k, total 32.2k to 28.5k. The listing budget is unchanged (40000 and 50000 give the same listing once the synced skills are off). `syncClaudeAiSkills: false` is not used: it moves the synced skills to `~/.claude/skills/.trash/`. Check `claude --version` on another machine before pulling.
- Profiles deny no claude.ai connector: the two higgsfield connectors were removed from the claude.ai account on 2026-11-09, so `deniedMcpServers` leaves `audit`, `dev`, `minimal`, `qa` and `seo`, and the pack census drops its connector rule. A project that ran `profile.sh set` with one of those five profiles before this change keeps the two entries in its `.claude/settings.local.json`, and no profile verb strips them any more: harmless while the connectors stay removed, delete them by hand before reconnecting either one. Reconnecting them for good: revert the merge of `chore/connector-deny-cleanup` into develop (`git revert -m 1 <merge>`), which restores the denies, their census rule and the docs.
- The plugin advisor speaks packs and profiles and emits tokens only; the plugin gate checks them against closed lists, shows what a profile set turns off and on, and applies at the git root only. A profile set is proposed only on a project without a profile; a hotfix request never changes the profile.
- The banner's OFF row disappears when every toggle is on; /onboard's ctx7 offer runs `npm install -g ctx7` only.
- Session start (`CLAUDE.global.md`): read `.claude/tasks/TODO.md` and apply the banner's `memory digest` (open blockers, last journal line; a `+N` line means read those entries in `blockers.md`; no digest, for a foreign repo or with the memory mod off, means list the open blockers by hand). Registries are read when the task needs them, and planning flows scan them per `lib/analyze-before-plan.md`; the full read of all five registries at every start is gone. The `/capitalize` auto-persisted closing line now points the next session at TODO.md and the startup digest.
- `rules/web-security.md` extends `~/.claude/rules/secure-by-default.md` (always on) and keeps only its own rules: RLS on every table, no IDOR, session cookie flags, upload type and size limits, forced HTTPS, security headers. Browser-side keys, server-side auth, password hashing (argon2id), minimal response fields and login rate limiting live only in secure-by-default.

### Removed
- `rules/default-language.md`: its content is `lib/architecture-defaults.md` § Default language.
- The five `effort-low` … `effort-max` skills, `lib/effort-pins.txt`, `lib/effort-pins.sh` and `lib/model-check.sh`, with their tests and the effort-pin re-apply steps of `install-plugins.sh` and `update-all.sh`. The model-router rows replace them. A typed `/effort-<level>` no longer exists: use `ultrathink` or `/route effort=max`. BREAKING: removed in 3.0.0.
- `skills-disabled/`, `lib/toggle-external.sh`, `.profile`, `.active-profile` and `make profile-reset`. `profile.sh enable higgsfield` replaces `toggle-external.sh`. Machine steps: MIGRATION.md, "Profiles and packs".
- The session banner's 💰 passive-cost row and its per-plan budget (Pro 11000, Max 20000 tokens), with the hand-copied per-plugin constants behind it (gstack 2750, ui-ux-pro-max 400, graphify 300, context7 200, plugin-dev 100) and `detect_plan` in `lib/detect-plugins.sh`, left without a caller. The constants went stale at the 2026-09-28 skill-catalog prune, which fixed only `doctor.sh`. `make doctor` is now the one place that measures the passive cost: the plugin advisor's `COST ESTIMATE` and the `/status` `Plugins ON:` line point to it and quote no per-plugin figure. `lib/tests/detect-plan.test.sh` becomes `lib/tests/hook-recursion-guard.test.sh` (the BLK-043 re-entry guard).
- plugin-dev from the banner and the advisor (dropped 2026-07-02), with `detect_plugin_dev`; the advisor's PLAN input and plan-budget WARN.

### Fixed
- `/guardrails` and the interviewer cite the secure-by-default, Supabase, cloud-function and a11y rules by their absolute `~/.claude/rules/<name>.md` path; run from a project repo, the bare `rules/<name>.md` path resolved against that project and missed the rule files.
- `/reconcile` no longer reports a v2 blocker as open because a status word appears in its title or prose (BLK-032..034).
- `/client-handover` §5 lists only open blockers: statuses come from `reconcile_blk_classify` (lib/reconcile.sh) at the project root instead of being parsed by hand, and a blocker whose status cannot be read stays out of §5 and is named in the final report (`Memory:` line, with the `memory.sh status` command that fixes it).
- model-router probes the model main is about to run on, moved to or kept (the session's own model included), before routing main to it: with a model out of usage credits, every new session and hold lapse used to route main there, or keep it there, and lose the turn to a 429. That model is tried once with a small completion bounded to 8 s; a timeout or error marks it down (reason `probe`) and the decision is taken again once. A model that answered is not probed again until marked down (kept across `/clear`). `"probe": false` in `~/.claude/model-router.json` turns it off; `/route show` prints `probe:`. When a lower model stands in for its tier's held head, the phase's own effort goes one notch up (reflect xhigh, plan max, orchestrate high on Opus); explicit and floor efforts are never raised. Tests: `mods/model-router/hooks/register.test.ts`.
- model-router residuals of waves 1-4 (2026-10-11): the kill switch fails closed (a `~/.claude/model-router.json` present but unreadable at first load, or an `enabled` that is not a boolean, turns the router off and says so; `/route reload` answers `config unreadable; previous config kept` instead of `config reloaded`); a prompt rule whose pattern nests quantifiers (`(a+)+$`) is dropped; a config file that is not a regular file reads as failed; every log of a caught error prints its kind and code only, never the message (a JSON parse error quotes the file); rejected table keys are masked in logs and model alias keys must be short printable names; `__proto__`, `constructor` and `prototype` are never read or written as keys; the agent offers map is capped like the descriptions; a `models` alias added without a `fallback` list is ranked at the end of the default chain (the upgrade gates now apply to it); a dated or variant id maps to its table id only at a `-` boundary (`claude-sonnet-5-50` no longer reads as sonnet); the status refresh and the main-decision log on the step path can no longer unroute a step; the route tool's failure answer says the route may be partly applied. `lib/tests/mods.test.sh` proves `claude plugin test` exists from its usage line (an unknown subcommand exits 0), `doctor.sh` bounds `claude plugin list --json` to 60 s, `update-all.sh` skips `@skills-dir` mods. Kit 428 → 431.
- model-router residuals of the confirmation waves: a failed `/route forget` or `/route ask` write logs its cause and answers a generic text; forget answers clean every file-sourced name, phase and key; a restore names a frontmatter file only for a valid skill name and refuses a `__proto__` row; `/route forget` never restores `changed.phases`; the dialog's Change offers and writes shipped phases only (a machine-only phase never reaches routing.json, and an alias no shipped phase uses says so); a failure after the user answered keeps the key asked instead of asking again at every use.
- `gitflow delete` (and `finish`) land on the base that contains the branch and drop the branch's upstream before `git branch -d`, so a branch whose upstream lags (manual-push mode) is deleted instead of refused by git (T18k).
- An invalid `gitflow.autopush` value (not a boolean, or a config read that fails) no longer pushes. The post-commit / post-merge hooks and every push site of `lib/gitflow.sh` (`start`, `finish`, the `origin/` cleanup of `delete`) read it as auto and pushed; they now push nothing and say why. Each hook run prints `gitflow post-commit: gitflow.autopush unreadable (git rc <n>) — NOT pushed, treated as manual push mode; fix the value by hand` (post-merge likewise), and the lib passes through the `push-mode` verb's line, `gitflow.sh push-mode: gitflow.autopush='<value>' is not a boolean (git rc <n>)`. A repo with its own committed `.githooks/` (onboarded projects) keeps running its old hooks, which still push on an invalid value, until a session start runs `reconcile-hooks` and rewrites them; commit that refresh so other clones get it. Tests: `lib/gitflow-test.sh` T18q block.
- `/guardrails` residuals. The live probe fails closed in more cases: every followed same-host redirect is charged to the request budget, and a budget that runs out mid-redirect reads ERROR; an anon-read or cross-user answer that is not a 200 or a refusal, or a 200 whose body is empty, over 1 MB or not JSON, reads SKIPPED instead of CLOSED; a rate-limit burst cut short by the budget or the transport reads SKIPPED; the source-map probe tries every candidate map of a script instead of stopping at the first it cannot confirm, and a `data:` map is OPEN whatever its encoding; the fields probe no longer flags metadata keys (`token_type`, `has_password`, `next_page_token`). The plan's Supabase `url` must be an http(s) url when tables or cross-user paths are set, `supabase.tables` must be a list of strings, and the `--authorized` refusal names both hosts. Scanner and probe text output strip control characters from file names and remote strings. Static rules lose false positives (hydrated state read per export chunk, webpack dev configs, `data-*` names with a UI suffix such as `-toggle` or `-strength`, GraphQL `_bool_exp` and capitalised types under `$where`) and gain detections: Go backtick SQL in `fmt.Sprintf`, `rf` / `fr` and triple-quoted Python f-strings, `sql.raw` / `db.raw` / `trx.raw`, an empty `.select()` on a users table, a hidden input spanning lines, a Rust `{}` argument to a DB shell tool, a large public `.map` whose head holds `"sources"`. Tests: `lib/tests/guardrails-scan.test.sh`, `lib/tests/guardrails-probe.test.sh`.
- `lib/tests/mods.test.sh` judges `claude plugin validate` by the exit code of `--strict` instead of scraping its output: per-file warnings exit 1 and fail the mod, and the advisory plugin-directory section that CLI 2.1.306 prints (`ICON_MISSING`, not blocking) no longer counts as a failure, as the old whole-output `warning` grep did. A failure prints the `✘` / `error:` lines and the `--strict` command to rerun. A positive control writes two scratch manifests in a temp dir and checks that `--strict` passes the clean one and fails the one with warnings, so the gate cannot pass vacuously.
- `settings.json` denies `Bash(rtk read * .env*)` and `Bash(*/rtk read * .env*)`: the `rtk read` twin of the flag-form `cat * .env*` deny was missing, so an `rtk read` with a flag before a root `.env` passed. push-guard T63 pins both.
- Two 2.0.0 deny entries never matched: `Bash(docker run * -v /:*)` and `Bash(git push * :*)`, mixed forms with a `*` before the trailing `:*`. The working forms `Bash(docker run * -v /:/*)` and `Bash(git push * :**)` were added (ac23cc6) and the dead ones dropped (12c3534). push-guard T42 forgives the two removals while `version.txt` is 3.0.0 or lower.
- `hooks/session-start.sh` bounds its `memory.sh check` with `timeout 2` when `timeout` is installed: a hung check no longer stalls every session start.
- `lib/memory.sh` reads a path shaped like an awk assignment (`x=1.md`, `a=b`) as a file: `add --body-file`, `check` and `upgrade` prefix it with `./`, where awk took it for a `var=value` operand and read stdin. Tests: `lib/tests/memory.test.sh` T19, T19b, T19c.
- Hook-running test suites source `lib/tests/claude-stub.sh`: a logging `claude` stub goes first on PATH and the suite exits if it is not the one resolved, so a hook run can no longer start a real session that re-runs the hook (fork bomb). Suite `lib/tests/claude-stub.test.sh`.
- The session banner's ✅ row, `detect_uiux_pro_max` and `/status` `Plugins ON:` follow the effective profile of the project and conversation (`list_on_plugins` in `lib/detect-plugins.sh`). Ids that `lib/profiles` manages come from `profile.sh current --plain`; other ids come from the user-scope `settings.json`. Before, the row read the user-scope `settings.json` and the plugin cache. A `dev` project showed ui-ux-pro-max as on, an `audit` project hid pr-review-toolkit, and model-router (enabled through the profile) did not appear. `/status` no longer treats the plugin cache as active state (the cache means installed). The plugin advisor takes per-project state from PROFILE, not from `claude plugin list`.
- `install-plugins.sh` Step 7 runs `graphify claude install` from the repo in a subshell. Run from another directory, it wrote `CLAUDE.md` and `.claude/settings.json` into the caller's cwd, outside the EXIT trap that restores the repo's guarded files.

## [2.0.0] — 2026-10-06

Upgrading from 1.x: see [MIGRATION.md](./MIGRATION.md#upgrading-an-existing-machine-to-200).

### Added
- **Higgsfield pack, off by default**: `make plugin` installs the `@higgsfield/cli` CLI (Step 8.6) and clones the skills of higgsfield-ai/skills into `skills-external/higgsfield-*` through the new `lib/higgsfield-skills.sh`; `make update` refreshes the skills, and the CLI when npm installed it; `make doctor` reports the CLI and its session without ever warning. The pack belongs to no profile: `lib/toggle-external.sh enable higgsfield` links the seven allowlisted media skills, `enable higgsfield-websites` the landing-page aid, and no `profile set` or `make link` re-enables either. `CLAUDE.global.md` routes explicit media-generation asks to it. Hermetic suite `lib/tests/higgsfield.test.sh`.
- **Effort round (BDR-108)**: every skill carries an entry level next to its model pin. `lib/effort-pins.txt` (map) + `lib/effort-pins.sh` (idempotent re-apply after the last vendoring step of `install-plugins.sh` and `update-all.sh`) replace the hardcoded brainstorming/writing-plans loop and extend the pins to the design stack (high, one level per stack since the last loaded wins), superpowers, agent-skills and the 21st pack; `skills-perso` low, `pdf-translate` medium, `site-motion` high; doctrine: the design stack loads paired with the first Read (a lone Skill call applies nothing). Model pins stay tier aliases: the latest version of a tier is also the cheapest or same-priced, so the quality/price trade-off is tier × effort, never version. `lib/effort-audit.py` prints thinking coverage per scope (sub-agent records carry no thinking count on ~90 % of requests: EVAL-037's "executors stay cheap" was a measurement gap, not a finding).
- **Effort tiering (BDR-107)**: reasoning effort routed per role and per phase. Session default `high`; `effort:` pins on the 20 repo-authored agents; entry level on 28 tracked user-invoked skills plus the two vendored superpowers skills (re-applied by `install-plugins.sh` after resync); five shifter skills `effort-low` … `effort-max` loaded at phase boundaries per `lib/effort-shift.md`, always sent with the step's first tool call (a lone Skill call is a no-op on 2.1.283), with `max` at the verify-secure caps and ship-feature 4b; `/effort-max` as the turn-scoped relaunch lever; statusline shows the live level; session banner warns when `CLAUDE_CODE_EFFORT_LEVEL` silences the pins; census `lib/tests/effort-routing.test.sh`; transcript audit `lib/effort-audit.py`.
- **Design gate asks the user to sign in to 21st instead of skipping it**:
  `lib/design-tool-gate.sh` adds a three-state 21st auth predicate
  (`twentyfirst_auth_state`, honors `TWENTYFIRST_TOKEN`/`API_KEY_21ST` or a
  local `21st whoami` read). Signed out now trips a new `SIGN-IN REQUIRED`
  state (exit 12) instead of silently proceeding or reporting a plain
  INCOMPLETE. The agent asks the user to run `! 21st login` in-session and
  waits, re-running the gate on reply; an explicit "proceed without 21st"
  opt-out is honored and never re-asked. A `whoami` answer that can't be
  classified (unexpected line, nonzero rc, timeout) surfaces as unverified
  with the raw diagnostic (`21st (whoami: rc=… …)`), never guessed as
  signed-in or signed-out. `lib/design-gate.md` and the
  `skills/feat`/`skills/bugfix` STEP 0.5 design-gate bullets document the
  new branch. Hermetic suite `lib/tests/design-tool-gate.test.sh`, 7 named
  cases.
- **`make doctor` checks the vendored externals** — new
  `lib/doctor-vendored.sh` (`check_vendored_skills`), wired into doctor.sh
  after the gstack section: every curl-pinned entry of plugins.lock.json
  has its files under `skills-external/` (list, dict or single-path lock
  shapes), every `EXTERNAL_SKILLS` name of link.sh is symlinked into
  `~/.claude/skills/` when the active profile lists it, parked names are
  reported not failed, hints `make plugin` / `make link`. Lock entries are
  shape-validated (a malformed lock yields one warn, never a traceback) and
  profile, skill and file names pass an allowlist before becoming paths.
  Until now doctor only checked the gstack submodule. Hermetic suite
  `lib/tests/doctor-vendored.test.sh`, 11 cases.
- **`skills/site-motion`** — personal skill for site-level motion
  choreography (scroll engine choice and Lenis/ScrollTrigger sync, Astro
  ClientRouter lifecycle, pin/scrub numbers, sticky stacks, video and image
  scrubbing, WebGL hero lanes and budgets, upstream pitfalls, verification
  checklist), distilled from the MengTo motion pack (invariants only,
  LRN-141). Routed into the Build UI toolchain of CLAUDE.global.md and
  lib/design-gate.md (not on the GATE-BLOCK set). Case 7 of the repo review.
- **Five MengTo scroll skills vendored** (`scroll-world-storytelling`,
  `build-threejs-scroll-worlds` with its five references,
  `scroll-scrubbed-visual-sequence`, `scroll-scrubbed-word-reveal`,
  `scroll-progress-timeline`) at a pinned commit (`mengto-skills` entry in
  plugins.lock.json, text files only, never demos or binaries). The
  agent-skills curl loop became the shared `lib/vendor-skills.sh`
  (`vendor_pinned_skills <lock-key> [refresh]`, list or dict lock shapes,
  `VENDOR_BASE_URL` honoured only as `file://` for the hermetic suite
  `lib/tests/vendor-skills.test.sh`, lock values validated: 40-hex commit,
  github.com source, traversal-free paths, no trailing newline),
  used by install-plugins.sh Step 8e and update-all.sh 7.3; refresh keeps
  the file's convention and skips a skill that was never installed.
  Registered in link.sh, .gitignore,
  toggle-external, profile.sh and the design/web/web-full/full profiles
  (plus `site-motion personal`). Seventeen other MengTo skills were read and
  skipped: covered locally, buggy (reduced-motion `clearProps`, gate before
  `registerPlugin`, no-JS opacity 0) or off-domain.
- **rules/web-building.md § Write-time reflexes** — stack-agnostic
  micro-rules borrowed from ibelick/ui-skills (baseline-ui + playbook): dvh
  and safe-area, paste never blocked, tabular-nums and text-wrap, one
  z-index scale, compositor-only motion with reduced-motion and off-screen
  pause, 44 px targets and focus-visible, status never by color alone,
  errors next to the field, one accent per view. Case 3 of the 6-repo
  review: nothing installed (CLI and MCP are a curl of raw SKILL.md, a
  third router, and baseline-ui's stack mandates contradict Astro-first).
- **Agent Skills trio** (`observability-and-instrumentation`,
  `deprecation-and-migration`, `ci-cd-and-automation`) — vendored from
  addyosmani/agent-skills at a pinned commit (`agent-skills` entry in
  plugins.lock.json), the emil-design-eng way: curl'd into
  `skills-external/<name>/SKILL.md` by install-plugins.sh Step 8e, refreshed
  by update-all.sh at the same commit, symlinked by link.sh, registered in
  `lib/toggle-external.sh`, `lib/profile.sh` and the `full`/`backend`/`dev`
  profiles. Case 2 of the 6-repo review: the plugin itself was rejected
  (1.8k tokens per session for 20 % novelty, `/spec` `/review` `/ship`
  collide with gstack, trunk-based git and the one-version API rule
  contradict the doctrine, a second skill router).
- **`lib/floor-guard.sh`** — diff-scoped deterministic detector of a quietly
  weakened quality bar (new lint/type suppressions, skipped or deleted
  tests, dropped assertions, stubs, lowered coverage thresholds), with a
  `floor-guard: allow <reason>` waiver, rc 0/2/3. Mandatory verifier
  STEP 3 (`agents/verifier.md`), documented under GATE 1 of
  `lib/verify-secure-loop.md`. Suite `lib/tests/floor-guard.test.sh`: 6
  kinds plus a WAIVED and a CLEAN fixture, each flip-tested, and SKIP
  boundary fixtures (bare `xit(`/`fit(`/`xdescribe(`/`fdescribe(` are
  word-bounded, so `exit(`, `model.fit(`, `profit(` stay clean). Waivers
  outside test files count as gaps unless the contract's CLARIFICATIONS
  names them (security-gate MEDIUM, user chose strict). Adapted from
  agent-skills `constraint-driven-development`.
- **`lib/tests/skill-routing-census.test.sh`** (+ `lib/skill-routing-census.py`)
  — TF-IDF cosine census of skill-description collisions across the live
  catalog (routing ambiguity, not naming): top 10 pairs, WARN ≥ 0.50,
  FAIL ≥ 0.75, fixture flip-test. Baseline 2026-09-27: 120 skills, max 0.52
  (`careful` ~ `guard`). Adapted from agent-skills evals Tier 2.
- **`rules/rest-api.md`** — path-scoped REST rule distilled from agent-skills
  `api-and-interface-design`: contract-first order, one error envelope +
  HTTP map, paginated lists, idempotency (key from intent, atomic claim,
  payload guard, duplicate policy, retention), naming, Hyrum's law;
  versioning points to `CLAUDE.md § Web APIs — always versioned` instead of
  the upstream one-version rule.
- **`make test suite=<file>`** runs one suite hermetically; the
  `GIT_CONFIG_GLOBAL=/dev/null` export lives in the Makefile so nobody types
  the denied env-prefix form by hand (the reason an executor wrote a wrapper
  around it on 2026-09-24).
- **`lib/tests/doctrine-citers.test.sh`** — every `CLAUDE.md "Section"` or
  `CLAUDE.md … § Label` citation in skills, agents, lib, rules and hooks must
  resolve to a heading or bold label of CLAUDE.global.md; flip-tested. Would
  have caught the five "§ Language" pointers the density pass left dangling.
  First run fixed one more (`rest-api-node.md` cited the heading without its dash).
- **graphify threshold signal** — `lib/graphify-gate.sh` counts tracked code
  files (vendored trees excluded) and, from 200 with no
  `graphify-out/graph.json`, the session-start banner shows one line
  (`graphify? N code files ≥ 200, no graph`) plus the `/graphify` hint. It
  informs, the user decides: nothing is built or installed. Doctrine and the
  plugin-advisor thresholds follow the same rule; measured on a 295-file PHP
  project: AST build 2.3 s, zero LLM tokens, one query 2 to 3k tokens.
  Test `lib/tests/graphify-gate.test.sh` (11 checks).
- **Branch deletion guard** — `gitflow_delete` (also `gitflow.sh delete
  <branch>`) is the only path that deletes a branch: it refuses `main` and
  `develop` (rc 6) and any branch not merged into develop or main (rc 5),
  with an explicit ancestor check, and keeps the branch; the `origin/` copy
  is removed right after, once its own tip passes the same check (a remote
  tip the bases lack is kept, loudly; no origin, `GITFLOW_NO_PUSH=1` or
  `gitflow.autopush false` skip it). Motivation, proven
  by `gitflow-test.sh` T22a: since `start` sets an auto-pushed upstream,
  `git branch -d` checks "merged into origin/<branch>", which the post-commit
  hook keeps trivially true. A fourth generated hook, `reference-transaction`,
  vetoes any deletion or rename of `main`/`develop` at the ref layer in every
  repo (`git config gitflow.protect false` opts a foreign clone out). Static
  deny on hand deletion (`git branch -d`/`--delete`, renames of the bases),
  a `hard_deny` entry for the nested forms; `gitflow.sh hooks` lists the hook
  set, read by `doctor.sh` and the tests.
- **`make doctor` reports the Playwright browser cache** — a read-only
  `Playwright browsers` section listing cache size, which registered
  Playwright install requires each cached browser revision, and counts of
  unreferenced directories and broken links. Report only: nothing is
  pruned, since Playwright's own `install` already unions the required set
  across every registered install.
- `lib/gstack-playwright.sh` — the gstack Playwright helpers as a shared
  lib (OS-support bump, submodule-update wrapper, cache report), sourced by
  `install-plugins.sh`, `update-all.sh` and `doctor.sh`, covered by
  `lib/tests/gstack-playwright.test.sh`.
- **`doctor.sh` inspects the `autoMode` block**: warns when a classifier
  list drops the built-in entries (no `"$defaults"`) and when the
  user-scope `environment` names a git repo other than the config repo.
  Neither defect is visible from the deny count, until now the only
  permission signal `doctor.sh` had.
- **`templates/settings/SETTINGS.md` documents `autoMode`**: the four
  classifier lists, `$defaults` splice semantics, `classifyAllShell`, the
  user-scope vs project-scope rule, and why `ask` is the wrong tier for a
  destructive command under auto mode.
- **21st.dev moved from an MCP server to a CLI.** `install-plugins.sh` Step 8.7
  installs `@21st-dev/cli` globally (pinned in `plugins.lock.json`), offers
  `21st login` in an interactive terminal only, and stages the 7-skill pack
  into `skills-external/21st-*`. `update-all.sh` refreshes both. The design
  skills follow the profile (on under the default `full`); the two publishing
  skills stay parked.
- `lib/toggle-external.sh` manages `21st` as a skill pack (glob-derived from
  `skills-external/21st-*`, parked under plain names so `profile.sh`'s
  external park/restore stays interoperable). `magic` is gone from the
  managed tools.
- The five design skills (`21st-ui-build`, `-ui-explore`, `-ui-review`,
  `-cli-use`, `-ai`) are in the `design`, `web`, `web-full` and `full`
  profiles and in `profile.sh`'s `MANAGED_EXTERNALS`; `21st-registry` and
  `21st-design-sync` are installed but left parked.
- `autoMode.soft_deny` gains one entry for the outward-facing 21st verbs
  (`publish*`, `submit`, `edit`, `delete`, `remove-from-catalog`,
  `profile set|upload`) — publishing puts a component on a public listing.
  That tier rather than `ask`, per LRN-153.

- `lib/design-gate.md` §5: a suggest-only check, same shape as the §4
  animation-library one. When impeccable is active and the frontend project
  has no `PRODUCT.md` at its root, the gate proposes `/impeccable init` once
  and never runs it itself (it interviews the user). Skipped for single
  component reviews and non-UI work.

- **Every commit is pushed as it lands.** `gitflow start` pushes the new
  branch with its upstream, `gitflow finish` pushes each merge target, and
  `gitflow init` / `install-hook` now write `post-commit` and `post-merge`
  hooks next to `pre-commit` that push the current branch after every
  commit and merge (`--follow-tags`, 30 s timeout, `GITFLOW_NO_PUSH=1` to
  opt out in throwaway repos). A failed push warns loudly and never blocks
  the commit. Nothing to run per project: `make link` generates `githooks/`
  from the lib and sets git's global `core.hooksPath` to
  `~/.claude/githooks`, so every repo on the machine runs the three hooks,
  and `hooks/session-start.sh` refreshes a repo's own `.githooks/` when it
  lags the lib (`gitflow reconcile-hooks`). Per-repo opt-outs for a foreign
  clone: `git config gitflow.protect false`, `git config gitflow.autopush
  false`. `make doctor` checks both. The pre-commit exemption now covers
  `.githooks/**` next to `.claude/**`. `make test` and the suites that
  commit on `main` run with `GIT_CONFIG_GLOBAL=/dev/null`, so the global
  hooks never fire in throwaway repos. Covered by `gitflow-test.sh` T18
  (bare origin: start, commit, opt-outs, unreachable origin, finish), T19
  (installed and generated hooks equal the emitted ones, LRN-114 drift
  gate), T20 (reconcile) and T21 (whitelist and protect opt-out).
- `hooks/unpushed-guard.sh` on `SessionStart` and `Stop`: a warning when the
  branch is ahead of its upstream, has no upstream, or has no `origin`; at
  session start also the count of uncommitted changes. Non-blocking.
- `make doctor` gains two sections: "Git hooks" (global `core.hooksPath`
  set, generated `githooks/` equal to the emitters) and "Scratchpad": a
  warning when `TMPDIR` sits on a tmpfs mounted with `usrquota`. systemd
  mounts `/tmp` that way by default and caps each user at 80 % of its
  size, so Claude's tool outputs share one quota across every session and
  sub-agent, and one fat probe directory kills every shell at once (this
  happened twice on 2026-09-22, BLK-021). Fix: launch claude with
  `TMPDIR=$HOME/.cache/claude-tmp`.
- `lib/tests/guard-bash.test.sh`: the executable spec of a PreToolUse Bash
  guard (transfer tools, sync deletes, recursive `rm` outside the project,
  bulk permissions, privilege escalation, disk tools, docker privileges and
  system mounts, git history destruction, writes into system zones,
  guardrail tampering, pipe-to-shell, nested forms, scripts the command
  runs). The hook itself is not shipped (BLK-022); the spec skips cleanly
  until it lands.
- **`lib/tests/profile-default.test.sh`** covers the default-profile
  resolution (absent / empty / `none` cache), `reset` = `set full`, the
  label-driven `current` lines and the statusline fallback, on a fixture
  seeded like a real tree (gstack off, nothing linked).

### Changed
- Default session model `claude-fable-5-1` (settings.json `model`).
- **`full` = everything the other profiles carry** (user rule: full does
  what every specialized profile does), minus the 9 removed gstack
  skills, the 21st generation/review trio and one named exception
  (`pr-review-toolkit`, deliberately out of full since audit 2026-07-02
  #12). New `max` profile (`# SUPERSET-OF: full` marker) is `full` plus
  the parked tools (`make-pdf`, `diagram`, `21st-ai`, `21st-ui-explore`,
  `21st-ui-review`) plus `pr-review-toolkit` — switch here when one of
  them is needed. The 21st generation/review trio leaves `full`, `web`,
  `web-full` and `design`; `CLAUDE.global.md`'s Design work line drops
  `21st-ui-review` and notes the trio is `max`-profile only.
  `security-guidance`'s Stop-hook LLM review is off
  (`ENABLE_STOP_REVIEW=0` in `settings.json`'s `env`, the plugin's own
  switch); its regex layer and the commit/push agentic review stay on.
  `doctor.sh`'s skill-catalog token constants are recomputed from a real
  count instead of a stale estimate.
- **CLAUDE.global.md § Code style** — the ordered YAGNI decision ladder
  (not needed → reuse → stdlib → platform → installed dependency → one line
  → the minimum that works, after understanding the problem) and a
  `shortcut:` comment convention for assumed shortcuts, harvested into
  TODO.md. Six lines, 287 → 293 of the 320 budget. Case 1 of the 6-repo
  review: ponytail and chisle rejected as plugins (per-turn and
  per-subagent injection, prose rules colliding with writing-style.md,
  the caveman purge precedent, rtk already covering the input axis).
- **Default profile = `full`.** With no selection (`.active-profile`
  absent, empty, or the legacy `none`), `full` is in force: statusline,
  `profile.sh current`, `gstack off` and `reset` all resolve it the same
  way. `profile.sh reset` (and `make profile-reset`) now applies the
  default profile, exclusively (= `set full`: enables full's list, parks
  non-listed gstack and managed externals). It no longer means "re-enable
  all gstack, plugins untouched". `profile.sh current` is label-driven: it
  names the cached profile, or the default with "default, not applied yet"
  until a `set`/`apply`/`reset` writes the cache, and scores that profile
  only. The `none`/`custom` best guess is gone. The statusline shows `full`
  instead of `?` when no profile is selected.
- **`make plugin` Step 11 applies the default profile** when none is
  selected (`profile.sh reset`) and re-applies an existing selection
  (`profile.sh set <sel>`), since Steps 2 and 10 rewrite skill state on
  every run. Step 8.7 no longer parks the 21st pack unconditionally; the
  pack's state follows the profile.
- **`full` profile gains four gstack skills** superpowers does not cover:
  `scrape` and `skillify` (browser + dogfooding), `diagram` and `make-pdf`
  (docs). Nothing removed; iOS skills, the `connect-chrome` duplicate and
  gstack-internal tooling stay out.
- **Routing around a guardrail is the same action** — new `hard_deny` entry: a
  refused command is never rerun through a wrapper script, alias, heredoc,
  Makefile target, env file, other shell or other agent; a refusal ends the
  attempt and is reported with its rule; a brief that orders the refused form is
  wrong. The same clause sits in every executor and reviewer agent, and the
  doctrine's sub-agent rule names it. "After code changes" gains step 4: a
  changed rule, heading, label or threshold → grep every citer, same commit.
- **Doctrine/skill coherence pass (C2)** — 30 rule pairs in tension found by
  three read-only audits and resolved in the doctrine's favour: one ask
  policy (visible / public-name / open-scope choices are asked); mandated
  executors exempt from the "don't delegate the trivial" rule; a
  skill-persisted plan satisfies the planning rule; the journal line is
  exempt from the approval gate; `chore/*` = maintenance without new
  behaviour; a small fix on develop is a `bugfix`, `hotfix/*` is for prod
  incidents; the BDR-068 memory auto-finish is written as the one exception;
  `deploy` routes to `/deploy`. Skills follow: /hotfix types by base and skips
  the design gate on the trivial tier; /capitalize and /close create missing
  registries instead of stopping; /commit-change asks the branch type; /doc,
  /seo, /web-validate and /refactor branch through the aiguillage; /tour
  reports contract-breaking fixes as `needs decision` and runs doc-syncer in
  its two modes; client-handover applies audit bundles from its main loop
  behind one gate; init-project and onboard propose graphify only through
  the 200-file signal and bootstrap the memory registries; release-candidate
  gates the tag push only; push wording aligned with the BDR-095 hooks in
  tour, deploy, capitalize; stale pointers fixed (`§ Language`, `.gsd/
  ROADMAP.md`, handover script path, design-gate extensions and lists).
- **CLAUDE.global.md density pass** 352 → 270 lines (−15% words): prose
  tightened, Security subsections folded into one labelled list, routing
  lines that only repeated a skill description dropped. Every constraint and
  every `##` heading kept; loaded in every session, so ~600 fewer tokens per
  session in every repo (BDR-098).
- **Design gate: `magic` → the `21st` CLI in the required-manual slot.**
  `design.profile`'s `GATE-BLOCK` now lists `21st` (CLI channel) and
  `21st-ui-build` (the pack's canary on the skill channel); a missing CLI
  trips the gate with `npm i -g @21st-dev/cli` + `21st login` instead of the
  old `MAGIC_API_KEY` hint. `design-tool-gate.sh` also repairs `PATH` for the
  npm global bin, whose absence in a hook's sanitized `PATH` would otherwise
  read as "21st missing" (the existing repair only fired when `claude` itself
  was unresolvable).
- `profile.sh`'s `MANAGED_MCPS` is empty: no MCP server is auto-toggled any
  more. The `mcp` type stays supported for an advisory profile entry.
- **`/deploy` hand-back: one physical line per command, then a post-deploy
  tests block.** Every command in the checklist is emitted on exactly one
  line, however long; a legacy `\` continuation in the runbook is joined at
  instantiation, and bootstrap and learn patches write runbook lines the same
  way (`templates/deploy/PROCEDURE.md` header updated). After the checklist
  the hand-back now carries a "Post-deploy tests" block derived from the
  delta diff: by-hand checks (action → observable result, each tied to a
  delta file) plus Suggestions (checks the runbook does not do yet, gaps
  spotted between delta files). Cold-resume re-display and re-hand-back
  regenerate both. RED/GREEN tested on a scratch runbook (4/4 baseline runs
  reproduced the continuation verbatim and printed no tests).
- **Docker and node go through the classifier with a framing, instead of
  an inert `ask` tier.** `Bash(docker run|exec *)`, `Bash(docker[-| ]compose
  up*)` and `Bash(node -e *)` leave `permissions.ask` (no prompt under auto
  mode, re-verified on 2.1.273). A new `autoMode.allow` list, `$defaults`
  first, names the two routine cases the built-in `Remote Shell Writes` /
  `Production Reads` rules were catching: `docker exec`/`run`/`compose`
  against a local dev container whose name does not carry `prod`, running a
  SQL file or script from the repo inside it; and project-local node
  (`node <file>`, `npm run`, `npx`/`pnpm exec` of a lockfile-declared
  package, effects inside the cwd). Two `soft_deny` entries frame what that
  opens: docker data destruction (`rm -f`, `volume rm`/`prune`, `system
  prune`, `compose down -v`, `--privileged`, bind mounts outside the cwd)
  and undeclared node packages (`npx`/`dlx` of a package absent from the
  lockfile, `npm install <name>`). `SETTINGS.md` gains the `autoMode.allow`
  tier and the reason a static `Bash(node *)` rule cannot do this job.
- **Ask, don't guess: the orchestrators ask about open choices instead of
  settling them.** `CLAUDE.global.md` replaces "one question upfront, never
  mid-task" with: a choice visible in the result, a name that becomes
  public, or a scope the request does not settle → ask, even mid-task;
  internal technical choices stay Claude's. `lib/contract-interview.md`
  STEP 2 becomes CLARIFY: pass A (the three gap checks, at contract time)
  and pass B (the open-choice sweep in three classes, run once at each
  flow's PLAN step, no question cap, over-5 guard, "you decide" recorded as
  delegated). New MID-RUN CLARIFICATION section: an executor's
  `NEED-DECISION` carries a `CLASS:` tag; visible / public-name / scope go
  to the user verbatim, internal is decided in the loop; answers land in
  the contract `[gated]`. New HOW TO ASK section (LRN-102). `/feat`,
  `/bugfix`, `/hotfix`, `/ship-feature`, `/init-project` wire pass B at
  their plan step; `/feat` and `/bugfix` stop deciding `NEED-DECISION`
  themselves; `/hotfix` drops "zero questions ever" and allows one
  re-dispatch for a class-tagged BLOCKED; the interviewer never ships a
  visible / public-name / scope item as `(assumed)`; feater, bugfixer and
  hotfixer report the class. Locks updated in the `contract-verifier`,
  `loops-light` and `gates` tests.
- **The classifier, not `permissions.ask`, now guards destructive shell
  work** (BDR-090). Ten rules left the static tiers: `rsync`, `kill -9`,
  `killall`, `pkill` out of `deny`, and `python3 -c`, `python -c`,
  `xargs`, `sed`, `cp`, `mv` out of `ask`. Under `defaultMode: auto` an
  `ask` rule raises no prompt ([[LRN-146]]), so that tier was gating
  nothing anyway. Cover is now `autoMode.soft_deny`, which the classifier
  enforces and an explicit instruction clears: writes outside the working
  directory, `rsync --delete`, SIGKILL and kill-by-name, in-place edits
  spanning more than one file, directory moves, and inline interpreters
  or `xargs` that delete or write outside the cwd. Intent clears a soft
  block for the current turn only.
- **`autoMode.hard_deny` added** for the three classes no command pattern
  can express: secret exfiltration (a read and a send, separate steps,
  possibly turns apart), production deployment (deploy scripts, lftp/FTP
  pushes, any `prod` target), and disarming the guardrails (weakening a
  deny list, `--no-verify`, removing the pre-commit hook,
  `bypassPermissions`). Adding a restriction stays allowed; removing one
  does not. No instruction clears these.

- **impeccable installs at `--scope=global`, subagents included, and the
  pin fails safe.** `install-plugins.sh` Step 8d no longer stages a
  `--scope=project` install in a tmpdir and moves the skill directory alone.
  The installer writes through the `~/.claude/skills` and `~/.claude/agents`
  symlinks straight into the repo: `skills/impeccable` plus the four
  `agents/impeccable-*.md`, both gitignored and machine-owned, which is what
  the manual `--scope=global` command already did. The step refuses to run
  before `make link` has created those symlinks (an install before them
  materializes real directories that `link.sh` then refuses to replace),
  keeps a profile-parked copy parked, reports the skill version and agent
  count, and prints the per-project `/impeccable init` hint. A pinned
  install that fails falls back to `impeccable@latest` with a warning to
  bump `plugins.lock.json`. `update-all.sh` follows the same shape.
  `plugins.lock.json` pin 3.2.0 → 4.1.0 (the CLI only: the skill dist and
  the engine binary have their own release tracks). `link.sh` drops
  impeccable from `EXTERNAL_SKILLS`; `skills-external/impeccable/` is gone.
- **Superpowers plugin replaced by 7 vendored skills** (tier 2 of the
  skill-catalog prune, BDR-105/106). `brainstorming`, `writing-plans`,
  `subagent-driven-development`, `test-driven-development`,
  `requesting-code-review`, `using-git-worktrees` and `writing-skills` are
  curled byte-for-byte from `obra/superpowers` at the v6.4.1 commit
  (`5bf4e78011075bcfc0dc295f0724994cd123ee71`) via `lib/vendor-skills.sh`
  (new `superpowers` entry in `plugins.lock.json`, `always_on: true`),
  linked by `link.sh` like the other externals: always on, no profile lists
  them, same as `darwin-skill`. Every `superpowers:<skill>` citer across
  `skills/`, `agents/` and `lib/` is renamed to the bare skill name.
  `CLAUDE.global.md` Skill routing gains a map for the 4 dropped skills this
  config used to reference: `executing-plans` to
  `subagent-driven-development`, `finishing-a-development-branch` to
  `gitflow finish`, `systematic-debugging` to `/bugfix`,
  `verification-before-completion` to the verifier gates.

### Security
- `settings.json` `autoMode.soft_deny` gains a "Global npm installs" entry: every spelling of a global install is held until the user names the package in the turn, and Claude states the publisher, age, download volume, install scripts and known advisories first. It covers the forms the literal `deny` patterns miss.
- `settings.json` `permissions.deny` now refuses three more spellings of a global npm install (`npm i -g`, `npm install --global`, `npm i --global`): the rule matched `npm install -g` only. Not a complete list: forms with the flag after the package name, such as `npm i <pkg> -g`, still pass.
- **Ten secret-reader deny rules added**: `sed`, `awk`, `cut`, `tr`,
  `sort`, `uniq`, `diff`, `od`, `xxd`, `strings` against `.env*`. Six of
  those tools sat in `permissions.allow`, so reading a `.env` through
  them triggered nothing. Same shape and same known gap as the existing
  `Bash(grep * .env*)` family: a `cat .env | sed` pipe still slips past,
  which is what the `hard_deny` exfiltration rule is there to catch.

- **Data-loss guardrails after the 2026-09-21 wipe** (BDR-095). Static
  `permissions.deny` now refuses transfer and mirror tools (`lftp`, `sftp`,
  `ftp`, `curl -T`), `rsync --delete`, `xargs rm`, pipe-to-shell,
  `chmod`/`chown -R`, `sudo`/`doas`/`pkexec`, disk tools, `chattr`, docker
  volume drops, `system prune`, `compose down -v`, `--privileged`, the
  docker socket and `-v /:`, and git history destruction (`push --delete`,
  `--mirror`, `:ref`, `--force-with-lease`, `branch -D`, `filter-branch`,
  `reflog expire`, `stash clear`/`drop`, `clean -f`, `--no-verify`,
  `core.hooksPath`, the `GIT_CONFIG_GLOBAL=` / `GIT_CONFIG=` env prefixes
  and the per-repo `gitflow.*` opt-outs, which belong to the human). The
  pipe-to-shell and stash entries left `ask`, which is
  unreliable under auto mode. New `autoMode.hard_deny`: a destructive tool
  aimed at a path built from a variable, `~`, `..`, a wildcard, or outside
  the project and the temp dir, including as a trace or a rehearsal that a
  brief allows; a sub-agent brief carries no user authority. `soft_deny`
  reworded for the promoted docker items and gains "discarding uncommitted
  work". `environment` records the incident, the push discipline, and that
  Claude never runs a deploy. `CLAUDE.global.md` gains "Destructive tools &
  data loss"; the four report-only agents state that a destructive tool is
  traced by reading, never by running, whatever the brief says.

### Removed
- **Skill-catalog prune**: `brightdata-plugin@synced` disabled
  (account-synced, keyless-useless, its `bright-data-mcp` skill would
  hijack WebFetch/WebSearch), `frontend-design@claude-plugins-official`
  uninstalled (byte-identical duplicate of the managed `skills-external`
  copy). The 9 broken or doctrine-breaking gstack skills — `ship`,
  `land-and-deploy`, `setup-deploy`, `autoplan`, `context-save`, `learn`,
  `careful`, `guard`, `design-shotgun` — are out of every profile that
  listed them (`dev`, `backend`, `web`, `web-full`, `design`, `full`),
  each with its reason in the new `lib/gstack-removed.sh` (exit-127 hooks,
  an absent `OPENAI_API_KEY`, `ship`/`land-and-deploy` skipping develop,
  `context-save` with no restore). The new `GSTACK_REMOVED` denylist is
  honored by `profile.sh gstack on` and `toggle-external.sh enable
  gstack`: both now skip a removed name instead of silently restoring it.
- `deploy` `push_deploy_tags` knob (the STATE.json commit's hook pushes the tag
  with `--follow-tags`); `/onboard add gsd` and `/onboard continue` mentions
  (never had a handler).
- **`magic` MCP (`@21st-dev/magic`) and `MAGIC_API_KEY`**, with the two risks
  attached to them: the unauthenticated `127.0.0.1` callback server
  `21st_magic_component_builder` opened (LRN-110) and the plaintext key copy
  that `claude mcp add --env` wrote into `~/.claude.json` (BDR-026/057). Gone
  with it: the 4 `mcp__magic__*` `permissions.ask` entries (BDR-059), the
  `MAGIC_API_KEY` block in `.env.example`, `link.sh`'s missing-key warning,
  and the dead `MAGIC_API_KEY=abc123` gitleaks allowlist regex.
- **Superpowers plugin uninstalled**: its 8 other skills
  (`executing-plans`, `finishing-a-development-branch`,
  `systematic-debugging`, `verification-before-completion`,
  `dispatching-parallel-agents`, `receiving-code-review`,
  `using-superpowers`, `diagnosing-superpowers`) and its SessionStart
  injection (`using-superpowers`, ~3.6 KB every session start) are gone
  with it. `lib/profile.sh` no longer protects it; `lib/detect-plugins.sh`
  `detect_superpowers` now checks the linked vendored skill instead of the
  plugin cache or `claude plugin list`.

### Fixed
- **`make test` was red on macOS: the suite and seven scripts assumed a GNU
  userland.** Under `pipefail`, `cmd | grep -q` lets grep exit at the first
  match and the producer dies of SIGPIPE (rc 141): `lib/gitflow-test.sh`
  reported 15 false "merged into" failures and `lib/doc-shape.sh` failed open.
  `update-all.sh` read the marketplace plugin list with `grep -oP`, which BSD
  grep rejects, so `make update` updated no marketplace plugin on macOS. The
  design gate bounded `21st whoami` with `timeout`, absent from the macOS
  system PATH, and reported READY BUT UNVERIFIED. `lib/gstack-links.sh` relied
  on `realpath -m`, so its refusal to write into the gstack submodule never
  fired. Producers are now captured before matching. In-place edits use
  `sed -i.bak` in tests and a temp-sibling copy on the user's shell profile. The
  other idioms have portable forms: `tr -d ' '` after `wc -l`, python3 for
  file modes, `touch -t`, a `realpath -m` emulation that refuses `..`, perl
  `alarm` for the 15 s bound and `sed -n` token extraction.
  `lib/design-tool-gate.sh` also looks for `claude` and `21st` under
  `/opt/homebrew/bin` and no longer trips on an empty array under macOS's bash
  3.2. A failing `claude plugin enable` no longer aborts `profile set`. New
  hermetic suite `lib/tests/portability-census.test.sh` flags GNU-only idioms
  (`sed -i` without suffix, `stat -c`, `realpath -m`, `touch -d`, `grep -P`,
  bare `/bin/grep`) in tracked shell files.
- `install-plugins.sh` never offered the ctx7 and 21st logins: both blocks required stdout to be a terminal, and stdout is the `tee` pipe of the install log. They now test stdin alone, as `update-all.sh` already did.
- `lib/effort-pins.sh` residual LOW (security re-gate of BDR-108): INT/TERM trap removes the mktemp sibling and exits 130 (never an EXIT trap, the installer owns one); the post-write re-read message no longer claims CRLF and is reached by a stubbed unit test; the rejected map line is printed through `printf '%q'` so a caller's `echo -e` cannot interpret map content; the fixture suite guards its `mktemp -d` and skips the read-only case visibly under root.
- `update-all.sh` re-fetched the vendored skills at every run but never re-applied the effort pins: brainstorming/writing-plans lost their xhigh until the next `make plugin` (BDR-107 gap, closed by `lib/effort-pins.sh`).
- **gitflow pre-commit blocked every commit with gitleaks 8.16** (Ubuntu's apt
  package): the hook ran `gitleaks git --staged`, a subcommand that exists from
  8.19 only, so the "unknown command" exit 1 read as a leak. The generator now
  probes `gitleaks git --help` and falls back to `protect --staged`; the
  installed hooks are regenerated. T16c builds a `/usr/bin` symlink farm minus
  gitleaks instead of shortening PATH, which no longer hid a distro-packaged
  binary.
- **gstack's shared helper tree was mostly unreachable.** gstack skills
  hardcode `~/.claude/skills/gstack/<path>` for shared assets, but
  `link.sh` and `install-plugins.sh` only ever linked `bin` and
  `browse/dist`. A shared `lib/gstack-links.sh` (used by `link.sh`,
  `install-plugins.sh` and `update-all.sh`) now links every non-skill
  child of the gstack submodule, so `make-pdf`, `diagram`, the `freeze`
  hook, the `*/sections/*.md` files, `scripts/jargon-list.json` and
  `ETHOS.md` resolve; `/unfreeze` now actually clears
  `~/.gstack/freeze-dir.txt`. `doctor.sh` counted skills with `find
  -maxdepth 2` (no `-L`, missed symlinked skills) and truncated
  block-scalar (`|`/`>`) descriptions to 0 chars; it now reuses
  `lib/skill-routing-census.py`'s description parser through
  `lib/doctor-skills.sh`. Dropped the stale "security-guidance … 0
  tokens" claim from `install-plugins.sh` and `agents/plugin-advisor.md`:
  the Stop review costs out-of-band quota, not context.
  `CLAUDE.global.md`'s Ship/PR routing pointed at gstack's `ship`, which
  bases off `origin/HEAD` (= main) and skips develop; it now routes
  straight to `ship-feature`.
- **`gitflow init` on an existing repo under the machine-wide hooks** — the
  socle commit (`.gitignore` + `.githooks/`) landed directly on `main`
  "while the hook is inactive"; since the global `core.hooksPath` the
  pre-commit refused it and init died. The socle now lands on
  `chore/gitflow-adopt` off main, merged `--no-ff` (merge commits run no
  pre-commit), branch deleted, develop created after. T2c simulates the live
  hook; the hermetic suite could not see the regression.
- **`make update` no longer drops the Playwright OS-support bump** — a
  gstack submodule update used to leave the bump unapplied until the next
  `make plugin`, the open caveat of BDR-029. `update-all.sh` now goes
  through `gstack_submodule_update_with_bump`, which re-applies it after a
  successful update and returns non-zero on failure so the existing warn
  arm still fires. Two latent bugs travelled with the extracted code: the
  ostag capture exited 1 on every non-Ubuntu host and aborted its caller
  under inherited `errexit`, and the `bun` calls had no timeout.
- **`autoMode.environment` no longer describes one project from the
  user-scope file**: the block named a specific repo, its FTP deploy
  target and its customer data, while `link.sh` symlinks this file to
  `~/.claude/settings.json` where it reaches every project. The global
  block now states machine-level facts only (self-hosted Gitea, gitflow
  protection, `~/.claude/.env` as the single secret source, no CI), and
  the project-specific facts moved to that project's gitignored
  `.claude/settings.local.json`. Both lists now open with `"$defaults"`,
  which the original omitted, so the built-in entries are inherited
  rather than replaced.
- `README.md` no longer claims the `ask` tier makes every `mcp__magic__*`
  call "require a live confirmation and can never auto-execute". That
  holds under `defaultMode: default`, not under this config's `auto`. The
  paragraph now separates what is verified from what is not, and names
  `deny` as the only tier the classifier cannot lift.
- **`make plugin` never installed impeccable.** Three defects. The 3.2.0
  pin had rotted upstream: the CLI fetches its skill dist at install time and
  that release's artifact is gone (`Download failed: invalid zip data`),
  which the step reported as "run it yourself" on every run. The
  project-scope staging dropped the four subagents the same install writes.
  And `/impeccable init` was never announced. A fourth, found while probing
  the fix: once a copy is already installed, a rotted pin exits 0
  (`Could not check for skill updates … Existing skills were left
  unchanged`), byte-identical on disk to a genuine "Skills are up to date"
  rerun, so `imp_install` now reads the installer output instead of trusting
  the exit code or a version compare. Verified with the real installer in a
  sandbox HOME: fresh install, rotted pin over a copy (fallback fires), same
  pin rerun (no false warning), parked copy plus rotted pin (fallback, then
  returned to `skills-disabled/`).

### Known residual
- The kept gstack skills still carry upstream prose routing to `/ship`,
  `/land-and-deploy`, `/context-save`, `/autoplan` and `/design-shotgun`
  (their own text, machine-owned submodule files, not ours to patch);
  `21st-ui-build` and `21st-cli-use` still point at the now-`max`-only
  21st trio. A Skill call on a parked name fails, and the doctrine
  routing in `CLAUDE.global.md` applies instead.
- The 7 vendored superpowers skills are byte-for-byte upstream text, never
  edited: their internal `superpowers:<x>` mentions and references to the
  8 non-vendored skills stay in the prose (their own text, not ours to
  patch). `CLAUDE.global.md` Skill routing carries the map for the 4 of
  those this config used to reference. After a rollback that re-installs
  the plugin while the 7 symlinks are still linked, delete the
  `skills/<7>` symlinks or re-run `make plugin` to avoid duplicate skill
  descriptions.
- The macOS portability fix was verified on macOS at release time. A Linux
  `make test` run after 2.0.0 passes, so the replacements hold on GNU/Linux
  too.

## [1.5.0] — 2026-09-13

### Added
- **Attention signals on the terminal (BDR-087)** — new
  `hooks/notify-attention.sh`, wired on `Notification` (input-needed
  matcher) and on `Stop` (no matcher). Returns a double BEL plus an
  OSC 777 toast through the `terminalSequence` JSON field, since hooks
  have no controlling TTY. Signal only: `suppressOutput`, exit 0, zero
  control-flow effect, which is what separates it from the `decision:
  "block"` Stop hook [[BDR-083]] refused. Each event reaches the toast
  as a readable label instead of a snake_case type; events needing no
  attention (`agent_completed`, `auth_success`) exit silently; a turn
  that ends with `background_tasks` still running stays quiet and
  signals at the real end. Client-side prerequisites over Remote-SSH
  are documented in the script header ([[BLK-020]]): VS Code
  `accessibility.signals.terminalBell` for the beep, an OSC notifier
  extension for the Windows toast.
- **User permanent rules (BDR-085)** — three new rules/ files from the
  user's rule text: `writing-style.md` (always-on: em-dash ban, no slop
  vocabulary, no hedging chains, deliverable self-check),
  `web-building.md` (path-scoped: design anti-defaults + public-site done
  checklist), `web-security.md` (path-scoped: RLS, service-key/client
  split, IDOR, cookie flags, rate limiting — extends §Security, no dup).
  Project CLAUDE.md rules/ doctrine gains the 320-budget exception.
- **/tour multi-project parallel fan-out (BDR-084)** — two or more
  project paths now dispatch one runner per repo in a single message
  (independent working trees, nothing collides) instead of processing
  them one by one. The runner inherits the session model (no pin — it
  carries tour's reflection); every agent inside keeps its defined tier.
  A dead runner surfaces as an explicit `RUNNER FAILED` summary row; the
  gated capitalize offer stays in the main loop. Bounded LRN-083
  derogation recorded in BDR-084. Census §12: 6 locks, flip-tested.
  Mechanics proven first: nested probe, 3 overlapping agent windows,
  9.1s vs ~18s sequential.
- **Contract gates — deterministic floor under the fresh verifier (BDR-083)** —
  an acceptance criterion can now carry an oracle (`CHECK:` command +
  `EXPECT:` success-only marker + `EVIDENCE:` slot). `lib/gates.sh run
  <contract>` executes them fail-closed — MET requires exit 0 **and** the
  marker — and writes the outcome back into the contract, so the fresh
  verifier reads evidence as fact instead of trusting the executor's report.
  New `GATE 0` in `lib/verify-secure-loop.md` runs the floor before any
  verifier is dispatched: a red build no longer costs an LLM dispatch to
  discover. `ABANDON: <id> <reason>` makes an impossible criterion a visible
  handoff that blocks `CONFORME` and routes to the human gate (new verifier
  verdict `ABANDONED(n)`). `feater` and `bugfixer` gain a four-pass
  completion discipline, scoped so it can never widen the contract.
  Adapted from the `unlazy` skill (Leonxlnx/unlazy, MIT); its Stop hook,
  approval store, `.unlazy/` tree, depth-tree arithmetic and Node checker
  were deliberately refused — see BDR-083 for each reason.
  The four orchestrator skills (`feat`, `bugfix`, `ship-feature`,
  `init-project`) restate the GATE 0 bullet ahead of GATE 1 (locked);
  hotfix explicitly runs no floor. Behavioral RED: 16/16 fresh unprimed
  runs followed the new doctrine (EVAL-027).
  64 new assertions in `lib/tests/gates.test.sh`.
- **`lib/tests/seo-geo-contract.test.sh`** — census locking the seo/geo
  agent ⇄ dispatcher machine contract: judge verdict grammar, FIX BUNDLE +
  READY-TO-APPLY sentinel, signals handoff, every STEP header (interiors
  included), bundle item fields, score labels, scoring blocks, envelope
  keys (46→71 assertions across the C1 chantier).

### Changed
- **Skill and agent quality campaign, 54 units (BDR-086)** — full darwin
  v2.1 pass over the 31 personal skill-systems and 23 agents, excluding
  the gstack/external symlinks and machine-owned units. Fresh baseline
  mean 83.4; the 13 units under the user-set threshold of 80 were
  optimized to completion, and verified defects in above-threshold units
  were fixed in a grouped pass rather than left to ship because the score
  was good enough. Every round was validated by a paired 3-judge majority
  reading before and after in one call: 36 unit-round verdicts, 24 batch
  verdicts, all better, zero reverts. Full report and residual findings:
  `.claude/audits/DARWIN-2026-08-26.md`.
- **seo-analyzer + geo-analyzer de-prescribed for Opus 5 (BDR-082)** —
  process choreography converted to when-guidance under an
  audience×mode-range invariant; self-output verification demands removed
  (the score-engine "run it twice" became a conditional integrity guard);
  two pre-BDR-061 vestigial rules fixed; P0/MANDATORY/ALWAYS caps softened
  to plain content rules. Machine contract byte-frozen and locked by the
  new `lib/tests/seo-geo-contract.test.sh` census (71 locks, flip-proven);
  proven by a controlled before/after `/seo` dogfood — judge replay on
  frozen signals, 42/42 presence assertions on both runs, blind structural
  reader: interchangeable, recall improved.
- **Global instruction layer recalibrated for the Claude 5 family (BDR-081)** —
  delegation block is now model-neutral when-guidance (the Opus 4.8
  under-delegation counter inverted on Opus 5, which over-delegates and gets
  an injected harness cap); "staff engineer" self-check bar dropped (Opus 5
  over-verification trigger); finish-whole-task clause added to Deviations;
  written-deliverable length rule added. 308/320 lines.
- **Default session model is now `opus[1m]`** (was `claude-fable-5[1m]`).
- **`skills-external/emil-design-eng/` untracked** — the file is curl'd
  from upstream by `install-plugins.sh` when absent and re-fetched by
  every `update-all.sh` run, so tracking it produced a repo diff on each
  upstream edit. Same category as `frontend-design/` and `impeccable/`,
  already ignored on that rationale; a fresh clone re-fetches it.
  `design-motion-principles/` has the same overwrite behaviour but no
  bootstrap clone yet, so it stays tracked until that gap closes.

### Fixed
- **hotfix wiped tolerated in-progress edits on its revert path** — every
  failure branch ran `git restore .`, destroying user edits the run had
  tolerated. Now a `git stash create` pre-flight snapshot plus a
  file-scoped restore, and the security gate is fresh-dispatch only.
- **skills-perso listed 8 of 31 personal skills** — detection rebuilt on
  the `link.sh` symlink convention (symlink = external, real dir =
  personal, gitignored = machine-generated). Live result 31/31, no false
  positives.
- **plan-challenger** — `ERROR` joined the load-bearing verdict grammar
  (STEP 1 emitted it, the parser enum omitted it); grounded-but-uncertain
  findings now file as `[MINOR]` with the uncertainty stated, instead of
  being self-censored (Opus 5 follows conservative-reporting clauses
  literally).
- **design-toolchain hook** — dropped `\bux\b` (2 French-prose false
  positives; 3rd tightening pass, series LRN-1005/1007); `\bui\b` kept and
  locked by a must-fire test row.
- **Agent and skill defects found by the campaign's judges** —
  `init-project` allowed-tools lacked `Agent` and `Skill` while every step
  dispatches; `commit-change` conflict grep now covers all 7 unmerged
  codes; `tour --report-only` no longer commits; `harden` severity defers
  to the calibrated guide and the late SSL Labs grade has an assigned
  actor; handover writers' stale chapter refs corrected and the anchor
  gate ordered; `security-auditor` documents the hotfix no-verifier
  carve-out; `close` enumerates STEP 5C and passes `--no-push` through;
  `prune-memory` drops a false "v1-untested" note; `code-clean` attributes
  its executor correctly; plugin-check and onboard fixtures de-drifted.

## [1.4.0] — 2026-07-22

### Added
- **Transient planning artifacts auto-purged at feature-finish (BDR-065)** —
  `gitflow finish` on a `feature`/`bugfix` branch now removes the run-time
  superpowers artifacts (`docs/superpowers/{specs,plans}`) on the working
  branch just before the directed merge, so `develop`'s tip lands clean while
  the feature commits stay reachable as the archive (`git show <sha>:…`). This
  automates the manual post-merge cleanup that BDR-065 had left as doctrine —
  the step that slipped in 1.3.0 and needed a hand purge. Best-effort by
  contract: a purge that finds nothing, meets uncommitted changes under those
  paths, or fails to commit never aborts the finish (index/tree restored); opt
  out with `GITFLOW_PURGE_TRANSIENT=0`. New `gitflow.sh purge-transient` verb.
  `.claude/tasks/{contracts,plans}` are deliberately out of scope (durable,
  versioned, referenced by the decision registry). Live in every project via
  the `~/.claude/lib` symlink; covered by `lib/gitflow-test.sh` T17 (a–d).

### Changed
- **Bug routing inverted: `/bugfix` primary, `/investigate` explicit-only
  (BDR-080)** — a bug / error / 500 now routes to `/bugfix` by default (the
  full framework: gitflow, contract, fresh verifier + security gates,
  registries). The gstack `/investigate` monolith — its own `~/.gstack`
  memory, no gitflow or gates — is reserved for explicit requests
  (cross-project learnings, `/freeze` scope lock, long investigation with no
  immediate commit intent). Same core debugging doctrine, incompatible
  wrappers; the default now favours the gated, integrated path.

## [1.3.1] — 2026-07-20

### Changed
- **README rebuilt around a short pitch** — new top half: what it is / how
  it works / why it's good in ~60 lines (skills = entry points, agents =
  model-tiered execution units, hooks = deterministic guardrails,
  templates/memory = compounding per-project registries); all previous
  content demoted to an explicit reference-manual half below a separator.
  Deduplicated in the process: old title/tagline, Overview prose and the
  duplicated fresh-install block removed (unique install notes kept under
  a new "Install notes" section); hardcoded version number dropped from
  the footer (staleness risk). Docs-only release — no code change.

## [1.3.0] — 2026-07-20

### Added
- **Profile switches now toggle external packs and MCPs both ways (BDR-079)** — `profile.sh set` was asymmetric: it enabled what a profile listed (including gstack skills on demand when the whole pack is off, and the `magic` MCP) but never disabled the managed leftovers, so `set backend` after design work kept emil-design-eng / frontend-design / design-motion-principles / impeccable active and magic registered. `set` now trims managed externals (`MANAGED_EXTERNALS`) and managed MCPs (`MANAGED_MCPS`, delegated to `toggle-external.sh`) not listed in the profile — same allowlist doctrine as `MANAGED_PLUGINS`, nothing outside the allowlists is ever auto-touched (darwin-skill stays manual). Also: an `external` entry whose symlink never existed is now created from `skills-external/` (mirroring toggle-external's from-source path), and the stale "NOT toggled automatically" note in `profile.sh` usage was corrected. Covered by a hermetic 16-check test (`lib/tests/profile-set-managed.test.sh`) with a fake `claude` shim.

### Changed
- **README restructured for public readers** — the project-layout tree and architecture principles moved verbatim to a new `ARCHITECTURE.md` (README links it); bare decision-registry citations (`BDR-XXX`) stripped from README prose, meaning preserved; `/profile` documentation corrected in three places to the real 10-profile set (web / seo / web-full / full / backend / design / dev / qa / audit / minimal); fresh-install block now uses the real clone URL + `make install` / `make doctor`; new "SEO data layer" subsection documents the `GOOGLE_OAUTH_CLIENT_ID` / `GOOGLE_OAUTH_CLIENT_SECRET` / `CRUX_API_KEY` vars in `~/.claude/.env` (mirrors `.env.example`, `make seo-connect` one-time consent).

### Fixed
- **Transient planning artifacts purged from the repo** — `docs/plans`, `docs/specs`, `docs/superpowers/{plans,specs}` (deploy-skill 2026-06-27, model-routing 2026-07-15) were run-time pipeline artifacts that should have been deleted in their chantiers' post-merge cleanup and slipped through (one pair predates the lifecycle rule, one missed the purge step of a 6-wave chantier). Git history at the feature commits remains their archive; `docs/` no longer exists.

## [1.2.1] — 2026-07-20

### Fixed
- **README caught up with the code it describes** — the "Agent model routing" section still presented the BDR-066 v1 scheme (7 rows factually wrong after model-tiering v2): reframed to the BDR-076/077 4-tier table verified against agent frontmatters (opus-pinned judgment agents, per-mode splits for doc-syncer / handover-doc-writer / seo-geo pipelines, plugin-probe added, unpinned inline agents listed as such). Also: Context7 paragraph rewritten to the two-surface model (find-docs = sole doc-fetch surface, `ctx7-reminder` hook = scoped session nudge, BDR-078), `hooks/` tree line now mentions the ctx7 reminder, and the `/ship-feature` workflow block gained its STEP 2b (adversarial plan-challenge) line. Docs-only release — no code change.

## [1.2.0] — 2026-07-20

### Added
- **ctx7 coverage extension (BDR-078)** — the "consult current docs before coding against a fast-moving lib" doctrine now covers every code path, not just the two big pipelines. (1) `lib/fast-libs.sh`: single source of truth for fast-lib detection (`detect` / `cache-status` verbs; JS package.json anchored keys + Python requirements/pyproject; 7-day `.ctx7-cache/` freshness; locale-independent sort), replacing three hardcoded lists (`/ship-feature` STEP 0c, `/init-project` STEP 5c, `/onboard` STEP 3.5). (2) `hooks/ctx7-reminder.sh`: once-per-session UserPromptSubmit nudge when the project carries fast-libs and the cache is missing/stale — closes the ad-hoc-coding gap. (3) find-docs description extended with a before-writing-code trigger + a cache-first rule (read fresh cache, tee fetched docs back into it). (4) feater/bugfixer executor briefs gain the fast-lib docs rule (read fresh cache, else 2-topic `npx ctx7@latest` fetch, else report `ctx7 cache miss` and proceed). Second deliberate ctx7 surface — a scoped refinement of BDR-053's single-surface rule, not a reversal.
- **Adversarial plan-challenge phase** — reflection orchestrators now run a blind 3-lens challenge (correctness / robustness / simplicity) via a dedicated `plan-challenger` agent before implementation; severity-driven (a single-lens BLOCKER stops the plan), report-only. `/hotfix` joins behind a logic-only guard: cosmetic fixes skip it, logic fixes get challenged, a BLOCKER reroutes to `/bugfix` (BDR-075).
- **seo-data engine: measured coverage + new verbs** — the `/seo` FULL audit measures instead of feeling: `sitemap` verb gives COVERAGE a real denominator (source/live split); internal-link graph computes orphan pages + click depth; cannibalisation detected from GSC's own query data; `rich_results` surfaced from URL Inspection data already fetched; `sameAs` profiles actually resolved; `schema_gen` generates JSON-LD instead of only auditing it; `content_quality` runs a deterministic filler/AI-slop scan; the axis score is computed, not felt; `drift` baseline reports regressions vs changes. SPA pages: the audit refuses to score what JS paints instead of scoring the empty shell (no Playwright dependency). Common Crawl backlinks were measured (17 GB edges file) and killed as a source — the Off-page axis stays scoped to what is actually measured.

### Changed
- **Model-tiering v2: 4-tier explicit routing (BDR-076/077)** — the session model (Fable) does main-loop reflection/orchestration only; every dispatched subagent is explicitly tiered: judgment agents pinned opus (analyzer, plan-challenger, seo/geo audit agents…), mechanical executors sonnet, skill-runner children fable — nothing inherits silently. Mode-based splits so pins take effect: doc-syncer audit(opus)/patch(sonnet), handover-doc-writer synthesize(opus)/render(sonnet), seo/geo collect(sonnet)/judge(opus, fail-closed)/template(sonnet), plugin gate split probe(sonnet)/advisor(opus). Census locks (125) + per-wave planted-input smokes.
- **config-protection edit-block guardrail removed** (BDR-074) — the hook blocked more than it protected; deny-list design pass recorded in BDR-069.
- graphify vendored skill dist synced 0.9.6 → 0.9.15.

### Fixed
- **seo/geo integrity pass (I1–I8)** — Off-page axis scoped to measured data only; VSI (an SEO-blog fiction) removed from CWV thresholds; NAP direction rule ported into geo-analyzer (standalone `/geo` can no longer write unverified NAP); security headers no longer double-counted (`/harden` owns them); sampling coverage disclosed instead of implied; stats reattached to the claims they support; phantom audit precondition dropped. Plus two real bugs caught by a second-site backtest and two process anomalies from live dogfooding.
- `settings.json` Write() deny rules were inert — converted to Edit() rules, closing the write hole they left open.
- Model-routing W6 ronde: 6 findings closed (README bootstrap path, 2 census gaps, 3 stale refs).

### Security
- **`safe_fetch` resolve-then-pin** in `lib/seo-data` — DNS-rebinding closed on audit fetches: the audited host is resolved once, validated, then pinned for the actual fetch.
- **`url-guard`** — shell-injection + local-target refusal before any user-supplied or sitemap-crawled URL reaches curl (SSRF guard on the seo/geo fetch paths).

## [1.1.0] — 2026-07-16

### Added
- `/close` + `/capitalize` now auto-persist the memory they write. When the ritual branches a `chore/*` branch off develop, it finishes that branch into develop and pushes `origin/develop` automatically (new STEP 5C), so capitalized decisions / learnings / evals reach the next session instead of stranding on an unmerged branch. Scoped to memory-only ritual commits: a `--no-push` flag holds the commit on the branch instead; a run on a feature branch (where the memory already rides the work) or an unsafe git state skips the auto-persist; and a failed push leaves the local merge intact with a manual-push note. Recorded as BDR-068, a deliberate scoped exception to the push-needs-an-explicit-go rule (which guards surprise code/release pushes, not an end-of-session memory persist).

## [1.0.0] — 2026-07-16 — Initial public release

First public release of claude-config. The feature set below is the
accumulated work previously staged as internal versions 1.0.0–4.0.0
(see "Pre-release (internal history)" further down for that lineage).

### Changed
- BREAKING(layout): repo-root global memory renamed CLAUDE.md → CLAUDE.global.md; run `bash link.sh` once after pulling (doctor.sh now checks the exact target)
- graphify skill dist refreshed 0.8.45 → 0.9.6 (out-of-band `make plugin`; SKILL.md + query/extraction references updated by the generator).
- `/deploy` checklist reshaped on first-real-run feedback, in two passes: runbook steps are **one command per line, interactive-session style** (an early step opens the ssh session; later lines run on the box; local steps say "from your machine") instead of folded `ssh host "cd … && …"` one-liners — step = comment header + command lines up to the next blank line, a `@delta:` directive governs the whole block; and the checklist is now **display-only** — `NEXT.sh` is no longer written at all (throwaway artifact; `PENDING.json` + the live runbook regenerate it in any session) and every hand-back **ends the turn with the full checklist as the final text, no tool call after it** (a checklist printed above a blocking question tool was observed never reaching the user). Template `templates/deploy/PROCEDURE.md` restyled to match.
- `settings.json`: `inputNeededNotifEnabled: true` adopted (harness notification toggle); committed layout otherwise unchanged.
- gsd-pi upgraded 2.64.0 → 3.0.0 — `status-reporter` output parser adapted to the ADR-013 cutover.
- `hotfixer` pinned `model: sonnet` (seo/geo/web-validate L1 applier); `analyzer` haiku pin removed (inherits the session model).
- ship-feature / init-project: SDD implementation + review subagents dispatched with `model: "sonnet"`.
- web-validate `--fix`: bundle applied via `hotfixer` at L1 instead of inline Edit (BDR-061 alignment).
- Model routing wave 2 — the pure-execution + reflection-split skills stop running execution on the big session model. `/doc` and `/status` now **dispatch** their agent (doc-syncer sonnet, status-reporter haiku) instead of inline-loading it, so the pin takes effect. `/hotfix` split like `/feat`: reflection (LOCATE root cause) inline behind the model gate, the fix applied by a `hotfixer` sonnet executor (rewritten dual-use — it is also the seo/geo/web-validate L1 applier); revert-not-loop preserved; hotfix joins the gated group (13th). `/commit-change` dispatches a sonnet `commit-changer` (propose → dispatcher-owned approval gates → apply; grouping runs on sonnet, `AskUserQuestion` removed from the agent). `/release-candidate` dispatches a new sonnet `release-executor` for the mechanical spans (prep / finish+tag), the two human gates (when-to-release, push) and the version-number decision staying in the dispatcher.
- Model routing wave 3 — the last two inline execution-carrying skills split like `/feat`. `/bugfix`: root-cause investigation, diagnosis and contract run inline behind the model gate; the fix + regression test are applied by a `bugfixer` sonnet executor (was a single inline agent), with the verify+secure loop staying in the main loop and the executor as its re-dispatched dev. `/code-clean`: the dead-code / style / structural audit and the approval gate run inline; a `code-cleaner` sonnet PHASE-2 executor then applies the approved scope — and the style/structural refactor (which inline-loads `refactorer`) now finally runs on sonnet, its pin having been inert under the old inline-load. Both skills stay gated (they keep reflection); their read-only-audit consumers (`onboard`, `tour`) reroute to a big-model agent so an audit never runs on the sonnet executor. Supersedes the BDR-050 "bugfix stays inline" carve-out. The built-in `Explore` search agent is deliberately left inheriting the session (search feeds reflection).
- Model routing wave 4 — client-handover doc-generation moved to sonnet (redaction-only). The ship-and-handover pipeline (baseline audits, fix loops, commit/push, deploy pause, live validate, gate) stays inline on the big session model in `client-handover-writer` — its interactive gates work natively and its nested `/seo`/`/harden`/`/web-validate` audits inherit the big model — and only the deliverable writing is delegated to a new sonnet `handover-doc-writer` (gate-free: reads memory + git, synthesizes the 6-chapter doc from a resolved PACKAGE, runs the word-count / skill-leak / anchor gates, renders branded HTML+PDF). `client-handover` joins the gated group (it orchestrates audits = reflection). Chosen over the whole-writer dispatch: the nested audits must run big either way, so whole-writer would have added ~7 gate-yields + a resumable state machine on a client deliverable for ~zero extra sonnet work.

### Security
- **Magic MCP fully ask-gated** — all four `mcp__magic__*` tools (builder, refiner, inspiration, logo_search) moved to `permissions.ask` in `settings.json`; no magic call can auto-execute. The builder opens an unauthenticated local callback server (`127.0.0.1:9221+`, `Access-Control-Allow-Origin: *`, no token check) whose POST body is injected verbatim into the tool result the model consumes — the ask-gate is the mitigation on our side (BDR-059).
- **`MAGIC_API_KEY` passed by reference, not by value** — the MCP server is registered with `--env 'API_KEY=${MAGIC_API_KEY}'` (Claude Code expands it at launch from its own process env) instead of the literal secret, which `claude mcp add` would otherwise materialize in plaintext in `~/.claude.json`, outside the repo's `.env` allowlist reach (BDR-026).
- **`printenv` / `env` dumps redacted in `rtk-rewrite.sh`** — closes a leak vector where a rewritten environment dump could surface a Gitea token.
- **gitleaks secret-scanning backstop** — `.gitleaks.toml`, a pre-commit hook, and `make scan-secrets` added to catch secrets before they land; pre-existing stale secret-bearing artifacts purged (GO-gated).

### Added
- **GSC + CrUX data layer for `/seo` FULL** — `lib/seo-data/` engine pulls real Google Search Console (Search Analytics + URL Inspection) and Chrome UX Report field data into the `/seo` FULL audit: CrUX p75 field metrics become the primary Core Web Vitals signal (anonymous PageSpeed lab stays the fallback), and a "Performance GSC (90 j)" section flags position 4-10 quick wins. Multi-account via OAuth2 (`make seo-connect`, one-time consent, `webmasters.readonly` scope only) with a per-label token store (0600 file / 0700 dir, atomic write, refresh tokens redacted, gitleaks-allowlisted) so two concurrent site audits never conflict. Absent credentials degrade gracefully to anonymous PageSpeed — the audit never fails. Config: `GOOGLE_OAUTH_CLIENT_ID` / `GOOGLE_OAUTH_CLIENT_SECRET` / `CRUX_API_KEY` in `~/.claude/.env`. Engine contract documented in `lib/seo-data/README.md`.
- **impeccable** (pbakaus, Apache-2.0) wired into the toolchain as the design counterpart of semgrep: the `/impeccable` skill (23 verbs under one command: audit, polish, bolder, quieter…) plus the 45-rule deterministic anti-pattern detector (`npx impeccable detect`, exit 0/2, `--json`). Complementary to `frontend-design` (kept — aesthetic direction at build time); impeccable adds the deterministic audit floor and per-project design context (`/impeccable init`). CLI pinned in `plugins.lock.json` (3.2.0 — a silent rules update would change audit output on unchanged code); dist is machine-owned under `skills-external/impeccable/` (gitignored, ctx7 pattern), staged-installed by `install-plugins.sh` Step 8d, refreshed pin-honored by `update-all.sh`, symlinked by `link.sh`, listed in the design/web/web-full/full profiles and the design-work routing. Requires Node ≥ 24: the install baseline is bumped from 22 to 24 LTS (NodeSource `setup_24.x` / brew `node@24`), so `make plugin` upgrades a too-old host in place; the impeccable steps still skip gracefully if Node stays below 24. Not in the design gate's GATE-BLOCK list yet — promotion deliberate, after first dogfood.
- `/tour` skill — grouped all-axes sweep over one or several projects: security (pinned-semgrep `security-auditor` agent + `/cso` posture when gstack is ON) → cleanup → re-verify → reconcile (report-only, never edits the target TODO/registries) → doc sync, looping until a full pass applies zero fixes (bounded at 3 iterations). Fixes land on a `chore/tour-<date>` branch the skill never merges; each project gets an append-only `.claude/audits/TOUR.md` report with BREAKING tags on contract-changing security fixes. Built TDD (superpowers:writing-skills): baseline run showed silent TODO rewrites, autonomous registry writes, grep-as-security-pass, no persistent report, scope creep and an unbounded loop — each countered and verified on a seeded fixture.
- Model routing (BDR-066): blocking model gate (`lib/model-gate.md` + `lib/model-check.sh`, flip-tested) wired into 12 reflection orchestrators; census guard `lib/tests/model-routing.test.sh`.
- `/feat` re-architected: reflection inline (scope/plan/contract), execution dispatched to the sonnet-pinned `feater` executor; verify+secure loop decided in the main loop with fresh executor re-dispatches.

### Removed
- `lib/detect-plugins.sh`: `detect_security_guidance` — dead since its re-add at `45c3507`; zero callers on any surface, including the dynamic `session-start.sh` detection loop (the banner's row derives from `enabledPlugins` instead). Nothing invokes it — removal, not a breaking change.
- `lib/detect-plugins.sh`: `plugin_enabled` — its last two callers were replaced by the inline `enabledPlugins` grep at `session-start.sh:145-146` (`6d72d0a`); zero callers remained. Nothing invokes it — removal, not a breaking change.
- `templates/settings/settings.local.json` — orphan template, zero automated consumer since creation (`a145e3c`); its README tree-line reference was already dropped at `e48c834`. Content recoverable from git history.
- `lib/memory-commit.sh` / `lib/doc-commit.sh`: the `pending` CLI verb + sourceable `memory_pending()` / `docs_pending()` helpers — earmarked "for the v2 hook", which BDR-037 rejected (no code ever written); zero production or test callers. `commit "<message>" [<file>...]` is now the only verb on both scripts.

### Fixed
- `gitflow_finish` ignored its `<type> <name>` arguments and always merged the checked-out branch — naming a different branch silently merged the wrong one. The arguments are now an optional safety assertion: if given and not equal to the current branch, `finish` refuses with a clear error instead of merging. No-argument calls (the only real caller) are unchanged.
- `doctor.sh` false-warnings removed (a check that cries wolf is one you learn to ignore): `cargo` absence no longer claims "RTK unavailable" (RTK ships as a prebuilt binary); `check_symlink` no longer flags files reached through directory-level symlinks (e.g. `hooks/session-start.sh`); the GStack check counts the per-skill symlinks instead of a `skills/gstack` link that `link.sh` deliberately removes; the token-budget estimate is measured against the ~200k context window instead of a mis-framed "~11k session budget" that produced a false "92% CRITICAL".

### Removed
- **find-skills** (alchaincyf) — skill-discovery helper dropped from the toolchain (install/update/link/toggle/advisor). Never used, and its `make update` refresh step had started failing on clone timeouts. The discovery use case stays reachable manually: `npx -y skills find <query>`.

---

## Pre-release (internal history)

The versions below (4.0.0 down to the original 1.0.0) were internal
development milestones predating the first public release. They are kept
for provenance; the full detail lives in git history. Their numbering does
not continue past the public 1.0.0 above.

## [internal 4.0.0] — 2026-06-30

### Added
- **Gitflow universal model** — `/gitflow` + `lib/gitflow.sh`: branch model (`main` / `develop` / `feature` / `bugfix` / `release` / `hotfix`) with directed `--no-ff` merges + hotfix fan-out (main + develop + open `release/*`); `start` / `finish` / `init` verbs. `lib/gitflow-migrate.sh` onboards an existing repo (`master`→`main`, seed `develop`, install the pre-commit hook, set Gitea Option-1 owner-pushable protection on `main`+`develop`), applied to all 6 repos. Wired into `/init-project` (STEP 5f `gitflow init` owns the scaffold root commit) + `/onboard` (STEP 2.6). See **BREAKING** under Changed
- `/deploy` — per-project deploy runbook in `.claude/deploy/` (`PROCEDURE.md` / `INCIDENTS.md` ledger / `STATE.json` oracle / `PENDING.json` cold-resume bridge / `NEXT.sh`); two-moment spine (instantiate checklist → out-of-band deploy → MARK success or LEARN from failure, patching the runbook in place); surgical `lib/deploy-commit.sh`; plus `/setup-deploy`
- Analyze-before-plan invariant — dev flows (`feat` / `bugfix` / `hotfix`, `ship-feature`) READ related memory before planning (ship-feature also reads related code) and must NAME each surfaced ID in the plan; shared `lib/analyze-before-plan.md` (read-before bookend of coupled-capitalize)
- Animation-library auto-detection/install — `motion` (`motion-v` for Vue 3 / Nuxt) auto-installed in `/init-project` (STEP 5e), opt-in in `/onboard` (STEP 2.5) on eligible stacks; `plugin-advisor` detects + reports only; logic in `lib/animation-lib-check.sh`
- Design-toolchain gate — `lib/design-tool-gate.sh` + `lib/design-gate.md` + a `design-toolchain-reminder` hook enforce the full design toolchain on UI work (profile-based), with a suggest-only non-blocking anim-lib note when a motion signal hits an eligible stack
- `lib/toggle-external.sh` — enable/disable non-marketplace tools; gstack now OFF by default (opt-in, activated on-demand per profile), Magic MCP (21st-dev) installed disabled by default
- Secrets single source-of-truth — real secret in `~/.claude/.env` reached via a repo `.env` symlink + `.env.example` placeholder; `MAGIC_API_KEY` resolved from it
- `/reconcile` — declared-vs-real reconciler: confronts TODO checkboxes + registry statuses (never the `## Index`) against real git/fs and surfaces the gaps in four categories + contradiction candidates, with a gated TODO write-back. Engine `lib/reconcile.sh` (body enumeration, git/fs oracles, last-block-wins status); thin skill
- `/release-candidate` — orchestrator over the gitflow release mechanic that adds the version tag the lib doesn't: finalize `version.txt` + CHANGELOG, fan-out `develop`→`main` + back, tag `vX.Y.Z`, push (gated). Lib stays the generic mechanic; the skill owns the tag
- Coupled-capitalize: dev flows (feat / hotfix / bugfix / commit-change, ship-feature, init-project) auto-commit their memory in the same breath, via shared `lib/capitalize-commit.md` + `lib/memory-commit.sh` (surgical — `.claude/memory` + `.claude/tasks` only, never `git add -A`)
- Coupled doc-sync: dev flows (feat / bugfix / hotfix, ship-feature, init-project) auto-commit the public docs `doc-syncer` patches, via shared `lib/doc-commit.md` + `lib/doc-commit.sh` (surgical — only the patched files, never `git add -A`, never `.claude/` / `CLAUDE.md`; refuses an out-of-scope path loudly with exit 4). `doc-syncer` surfaces `PATCHED_FILES` (one path per line) as the handoff
- `lib/doc-shape.sh` — deterministic MINOR-shape oracle for `doc-syncer` AUTO MODE: re-checks each LLM-classified MINOR patch (added-heading / size / new-file / non-doc envelope, thresholds env-overridable) and escalates a shape-suspect patch to the existing SIGNIFICANT gate instead of silently auto-committing it. A structural floor under the LLM's classification, not a blocking gate (genuine MINOR still auto-commits, zero friction); catches structural/size significance, not semantic
- `/audit-delta` — recurring multi-axis audit (norms / bugs / dead code / security) scoped to changes since last run, with per-axis SHA markers
- `/capitalize` — flush uncapitalized context to the memory registries before `/clear` or `/compact`
- `/prune-memory` — curate and compress the `.claude/memory/` registries
- `/close` — end-of-session memory ritual (decisions / learnings / blockers)
- `/pdf-translate` — translate a PDF to another language, output as HTML (via Vision)
- `/harden` — web hardening audit (SSL/TLS, HSTS, CSP, headers)
- `/web-validate` — W3C HTML/CSS validity + WCAG accessibility audit
- `/client-handover` — final ship + branded client deliverable (Markdown / HTML / PDF)
- `/profile` — partition skills by usage profile (design / dev / qa / audit / minimal / full)
- `frontend-design` and `design-motion-principles` skills (external marketplaces)
- Project archetype library + detection for `/onboard`
- `.claude/{tasks,memory,audits}/` governance layout + 5 memory registries (decisions, learnings, blockers, journal, evals)

### Changed
- **BREAKING (gitflow):** never commit code directly on `main` / `develop` — branch first (`gitflow start <type> <name>`) and integrate via `gitflow finish`. A generated per-repo pre-commit hook BLOCKS direct code commits on `main` / `develop` (exempts `.claude/**`, merges, the root commit). Existing repos must run `lib/gitflow-migrate.sh`. This workflow rupture is what takes the project from 3.x to 4.0.0
- `settings.json`: `git push` / `git tag` moved to the **ask** permission tier — a tool-call backstop for the "finish / release only on an explicit human signal" rule
- `install.sh` / `install-plugins.sh` made self-sufficient — nvm-installs Node/npm when missing, installs the `jq` prerequisite, runs `npx skills add` from `$HOME`; auto-reverts hand-curated config (`CLAUDE.md` + `settings.json` + `.claude/settings.json`) after install via an EXIT trap (install-immutable guard); auto-fixes the gstack browser on an OS newer than the pinned Playwright supports (Ubuntu 26.04)
- graphify upgraded to 0.8.x (skill pinned 0.8.45) — Gemini backend, monorepo support, CLI export, encoding fixes; CLAUDE.md + the pre-tool hook now prefer `graphify query` over `GRAPH_REPORT.md`
- `/seo` + `/geo`: CMS-plugin-first + shared-file edit discipline; Bing / IndexNow submission now mandatory
- `/ship-feature`: capitalize + memory commit moved before FINISH (was after) — fixes memory committed after a push/PR and stranded outside it
- `/init-project`: new STEP 10b captures founding architecture decisions as BDRs before FINISH
- `/ship-feature` + `/init-project`: DOC SYNC moved before FINISH (was after) — fixes public docs patched then left uncommitted and stranded outside the push/PR (ship-feature STEP 9→8, init-project STEP 12→10c; GSD 13→12)
- `/seo` split into parallel `seo` + `geo` agents with shared resources
- `/onboard` rewritten: archetype-aware pipeline (orchestrator + config-only agent), security audit archetype-aware
- `doc-syncer`: stack-aware audit + deploy-doc gating; later scoped to public docs only, `.claude/` read-only; sync-only ROADMAP handling — planned→shipped reconciliation from code/git, never from `.claude/`; numeric incoherence → HUMAN question
- `CLAUDE.md`: major refactor (contradiction purge, restructure), subagent-delegation rule, design-toolchain mandate, memory-registry governance
- Memory registries: enforced English + caveman format
- `settings.json`: `permissions.defaultMode` → `auto` (classifier-gated autonomy; `disableAutoMode` dropped) + `remoteControlAtStartup` + `skipAutoPermissionPrompt` + `effortLevel: xhigh`; model pin removed

### Removed
- `/init-project`: STEP 12 (speculative GSD v2 auto-bootstrap at project creation) removed — it ran `gsd init` AFTER FINISH, creating `ROADMAP.md` + `.gsd/` stranded outside the merge/PR (BLK-011), to bootstrap a multi-session engine that is opt-in and rarely used. Resolved by removal, not by plumbing a commit: GSD stays initializable on-demand (`/onboard add gsd`, or `gsd init` in a terminal), `/status` still reads `.gsd/`, and plugin-advisor still recommends it for multi-session work. init-project is now an 11-step pipeline
- `disable-model-invocation` frontmatter removed repo-wide (aligns skills with CLAUDE.md routing)
- Caveman plugin always-on integration purged — plugin disabled + uninstalled; SessionStart/UserPromptSubmit hooks, standalone hook files, `install-plugins.sh` STEP 5.5, `update-all.sh` refresh step, `plugins.lock.json` entry, `doctor.sh` checks, and docs removed. On a subscription plan its ~75% output-token compression has no cost benefit, and the always-on hooks added friction on validation gates + client deliverables. The unrelated memory-registry terse-format convention is kept.
- Installer-managed skills de-vendored — `frontend-design` un-tracked + npx-skills artifacts gitignored (re-synced from the plugin cache each run); obsolete `claude --effort max` shell alias removed (`settings.json` `effortLevel` is the source of truth)

### Fixed
- `lib/doc-commit.sh` no longer masks a rejected `git commit` as success: a pre-commit hook / protected branch / signing failure now fails loud with exit 5 and empty stdout (was: false "committed" + the previous HEAD's hash + exit 0, leaving docs silently uncommitted on a dirty tree)
- Numerous skill/agent fixes across darwin optimization rounds (geo-analyzer, onboard, init-project, analyzer, plugin-check, prune-memory, …)

## [internal 3.4.0] — 2026-04-15

### Added
- **9 new skills**: `/bugfix`, `/code-clean`, `/commit-change`, `/doc`, `/feat`, `/graphify`, `/hotfix`, `/seo`, `/skills-perso`
- **7 new agents**: `bugfixer.md`, `code-cleaner.md`, `commit-changer.md`, `doc-syncer.md`, `feater.md`, `hotfixer.md`, `seo-analyzer.md`
- `install.sh`: bootstrap script — installs Claude Code CLI, authenticates, sets up shell env vars, then runs link.sh + install-plugins.sh
- `hooks/statusline.sh`: Claude Code status line configuration hook
- `hooks/rtk-rewrite.sh`: RTK hook for code rewrites
- `plugins.lock.json`: ctx7, graphifyy, and emil-design-eng entries added
- `skills-perso`: lists personal (user-created) skills from `~/.claude/skills/`
- `.graphifyignore`: excludes gstack submodule and install logs from graphify indexing

### Changed
- `Makefile`: `install` target now runs `install.sh` (bootstrap); new `plugin` target runs `install-plugins.sh` only
- `update-all.sh`: now also updates Claude CLI, ctx7, graphifyy, and marketplace plugins
- `install-plugins.sh`: added emil-design-eng skill download step; fixed skill-creator install to use `anthropics/skills` marketplace
- `skills/`: logic extracted from inline SKILL.md into standalone agent `.md` files — skills now delegate to agents
- `skills/commit-change/`: renamed from `git-smart-commit`; confirmation step removed
- `settings.json`: keys reordered for readability
- `CLAUDE.md`: added architecture decisions (no SPA for public sites, versioned APIs, security defaults), communication mode (radical honesty), graphify context navigation guidelines
- `README.md`: file tree, skill table, install section, plugins.lock section, Makefile targets, update-all description all updated for new skills/agents
- `USAGE.md`: command table expanded (9 → 18), decision tree restructured with lightweight skill routing
- `version.txt`: 3.3.0 → 3.4.0

### Removed
- `agents/readme-updater.md`: replaced by `agents/doc-syncer.md` (broader scope — all docs, not just README)
- `skills/readme/`: replaced by `skills/doc/`

### Fixed
- `skills-perso`: YAML description parsing handles both inline and block formats; detects personal skills via agent reference; excludes framework/gstack skills from listing
- `install-plugins.sh`: skill-creator install corrected to use `anthropics/skills` marketplace
- GStack skill symlinks untracked from git — auto-created by `install-plugins.sh`

## [internal 3.3.0] — 2026-04-08

### Fixed
- `install-plugins.sh`: marketplace org was `anthropic` (missing 's') — corrected to `anthropics`
- `install-plugins.sh`: plugins `security-guidance`, `frontend-design`, `pr-review-toolkit` were installed from non-existent marketplace `claude-plugins-official` — corrected to `claude-code-plugins` (from `anthropics/claude-code` repo)
- `install-plugins.sh`: `skill-creator` plugin does not exist — replaced with `plugin-dev@claude-code-plugins` (correct plugin name)

### Changed
- `install-plugins.sh`: adds `anthropics/claude-code` marketplace before installing bundled plugins; install summary updated with correct marketplace sources
- `lib/detect-plugins.sh`: added `detect_security_guidance()`, `detect_plugin_dev()` functions; removed reference to non-existent `detect_skill_creator`
- `hooks/session-start.sh`: added `plugin_dev` to toggle loop and token cost estimate
- `agents/plugin-advisor.md`: all references to `skill-creator` → `plugin-dev`; signal `skill-creation` now recommends `plugin-dev ON`
- `README.md`: plugin table updated with correct marketplace sources per plugin; new "Marketplaces" subsection documenting all 4 marketplace sources and manual install commands; `/plugin-dev:create-plugin` replaces `/skill-creator`
- `USAGE.md`: all references to `skill-creator` → `plugin-dev`
- `version.txt`: 3.2.1 → 3.3.0

## [internal 3.2.1] — 2026-04-07

### Fixed
- `agents/plugin-advisor.md`: 4 signals had entries in the signal table but no conditional rule — added rules for `skill-creation`, `browser-qa`, `design-system`, and `complex-arch`

### Changed
- `version.txt`: 3.2.0 → 3.2.1

## [internal 3.2.0] — 2026-04-07

### Fixed
- `doctor.sh`: EXPECTED_SKILLS pass message uses `${#EXPECTED_SKILLS[@]}` (dynamic count) instead of hardcoded 9
- `agents/plugin-advisor.md`: `setup.py` and `pyproject.toml` added as counterindicators for embedded signal — prevents Python C-extensions from false-triggering embedded
- `agents/status-reporter.md`: PHP phpunit added to manifest fallback (`composer.json` → `./vendor/bin/phpunit`)
- `skills/health/SKILL.md`: post-result guidance added — CRITICAL/WARNING/errors/warnings/all-pass handling

### Added
- `USAGE.md`: "Erreurs fréquentes" — embedded signal not detected entry

### Changed
- `version.txt`: 3.1.0 → 3.2.0

## [internal 3.1.0] — 2026-04-07

### Fixed
- `agents/plugin-advisor.md`: `Makefile` restored as embedded indicator — `Makefile` + `src/*.c` + no Node/Rust/Go manifest = embedded; `.c` files alone still not sufficient (Rust FFI counterindicated)
- `agents/onboarder.md`: PHASE 6 — check `command -v gsd` before generating ROADMAP.md; if absent, ROADMAP.md still generated with install instructions; same pattern as init-project STEP 13

### Added
- `doctor.sh`: expected skills check — verifies all 9 skills (analyze, health, init-project, onboard, plugin-check, readme, refactor, ship-feature, status) present in `~/.claude/skills/`
- `skills/analyze/SKILL.md`: description updated to mention DEBUG mode (read-only analysis OR error/stack trace → DEBUG mode)
- `USAGE.md`: token cost estimates on workflow patterns (Pattern A ~3000-5000t, B ~1500-2500t/session, D ~500-800t, E ~600-900t); budget note at top of Patterns section

### Changed
- `version.txt`: 3.0.0 → 3.1.0

## [internal 3.0.0] — 2026-04-07

### Fixed
- `agents/plugin-advisor.md`: embedded false positive removed — `src/*.c` alone no longer triggers embedded signal (Rust FFI projects have .c files); only `platformio.ini` or `*.ld`/`*.lds` linker scripts are reliable triggers
- `agents/status-reporter.md`: flat awk scoped to `## Milestone` headings — no longer matches `## Prerequisites`, `## Notes`, or other non-milestone `##` headings in ROADMAP.md

### Added
- `agents/status-reporter.md`: Go test runner in manifest fallback (`go.mod` → "go test ./...")
- `USAGE.md`: GSD v2 active/interrupted node in decision tree — /gsd auto, /gsd steer, /gsd forensics
- `skills/analyze/SKILL.md`: argument-hint updated to mention DEBUG mode (pass error/stack trace)

### Breaking
- `agents/plugin-advisor.md`: embedded detection no longer triggers on C/C++ files alone — projects relying on .c file detection must add `platformio.ini` or a `*.ld` linker script

### Changed
- `version.txt`: 2.9.0 → 3.0.0

## [internal 2.9.0] — 2026-04-07

### Fixed
- `agents/plugin-advisor.md`: PHASE 1 — filesystem embedded detection added (platformio.ini, *.ld linker scripts, src/*.c without package.json/Dockerfile); signal description updated
- `agents/status-reporter.md`: PHASE 3 — flat ROADMAP fallback awk command for milestones with tasks directly under ## (no ### slices); marked with "(flat)" in output
- `agents/status-reporter.md`: pytest cache parsing — JSON `{}` = "all passing" instead of "0 failing"; uses python3 for proper JSON parse instead of `cat | head`

### Added
- `USAGE.md`: analyze → refactor → analyze cycle documented in decision tree (refactoring profond)
- `README.md`: link to USAGE.md in intro section

### Changed
- `version.txt`: 2.8.0 → 2.9.0

## [internal 2.8.0] — 2026-04-07

### Fixed
- `agents/status-reporter.md`: awk milestone detection uses `index()` instead of regex negation — portable across macOS nawk and GNU awk
- `agents/status-reporter.md`: Tests field fallback improved — shows "run '<cmd>' to check" when no result found but test manifest exists; shows "N/A" only when no test infrastructure at all

### Added
- `agents/plugin-advisor.md`: `embedded` signal added — firmware/bare-metal/microcontroller detection; DECISION TABLE row; conditional rule disabling all toggles, superpowers optional
- `doctor.sh`: agents pass message now lists all 8 agent names inline for quick visual confirmation
- `USAGE.md`: section "Quel skill utiliser ?" — decision tree for all 9 skills with quick-reference table
- `README.md`: `/status` added to Maintenance Diagnostic section alongside `/health`

### Changed
- `version.txt`: 2.7.0 → 2.8.0

## [internal 2.7.0] — 2026-04-07

### Fixed
- `agents/status-reporter.md`: milestone detection algorithm — uses `awk` to find first `##` heading with pending `###` slices (top-to-bottom scan), not `tail -5` of all `##` headings
- `skills/ship-feature/SKILL.md`: `git log` now uses `--format="%h %<(50,trunc)%s"` to truncate long commit messages at 50 chars

### Added
- `agents/status-reporter.md`: PHASE 2 — best-effort build/test status check (pytest cache, Jest coverage, log files); `Tests` field in output
- `doctor.sh`: `check_symlink "lib"` added; `_EXPECTED_LINKS` updated 6 → 7
- `agents/plugin-advisor.md`: `skill-creation` signal added to PHASE 2; WARN rule if skill-creator active without skill-creation signal
- `USAGE.md`: Exemple 9 — firmware C/C++ STM32, workflow minimaliste sans superpowers ni GSD

### Changed
- `version.txt`: 2.6.0 → 2.7.0

## [internal 2.6.0] — 2026-04-07

### Fixed
- `agents/status-reporter.md`: PHASE 3 now counts slices (### headings) not tasks (- [ ]) — correct progress metric matching GSD v2 dashboard
- `hooks/session-start.sh`: continuation line uses 13-space prefix (verified 60 bytes) for consistent box alignment
- `agents/onboarder.md`: PHASE 5b clarifies .gitignore target path per mode (A=workspace root, B=PACKAGE_ROOT, C=per-package)

### Added
- `skills/ship-feature/SKILL.md`: STEP 0b now prints PROJECT CONTEXT header when CLAUDE.md found — project name, stack, current branch, last 3 commits, GSD milestone
- `USAGE.md`: Exemple 8 — full session resume workflow with /status + GSD v2 step mode + /gsd discuss

### Changed
- `version.txt`: 2.5.0 → 2.6.0

## [internal 2.5.0] — 2026-04-07

### Fixed
- `skills/init-project/SKILL.md`: STEP 1 — checks both `CLAUDE.md` and `.claude/CLAUDE.md`; pre-fills interview from either location
- `agents/status-reporter.md`: PHASE 3 GSD — replaced fragile `STATUS.md` read with robust ROADMAP.md checkbox parsing; handles missing ROADMAP.md; never reads binary `state.db`
- `agents/onboarder.md`: PHASE 5b added — .gitignore safety check; appends `.claude/settings.local.json` to existing .gitignore or creates minimal one; applies to all monorepo options

### Added
- `doctor.sh`: expected agents check in Consistency section — warns if any of 8 expected `.md` agent files are missing from `~/.claude/agents/`
- `README.md` + `USAGE.md`: `/status` added to Pattern B (multi-session) and Pattern C (onboarding) workflows
- `hooks/session-start.sh`: 2-line display for >4 active/inactive plugins — all plugin names shown, split at 4 per line

### Changed
- `version.txt`: 2.4.0 → 2.5.0

## [internal 2.4.0] — 2026-04-07

### Fixed
- `skills/init-project/SKILL.md`: STEP 1 — reads existing CLAUDE.md if present; pre-fills interview answers already documented; asks only genuinely missing fields
- `agents/onboarder.md`: Option B fully implemented — explicit PACKAGE_ROOT scoping; all PHASE 3-5 paths relative to selected package; no root CLAUDE.md generated
- `agents/plugin-advisor.md`: upstream monorepo detection in PHASE 1 — checks `../turbo.json`, `../pnpm-workspace.yaml`, `../../turbo.json` for sub-package context; signal table updated to describe upstream detection

### Added
- `agents/status-reporter.md` + `skills/status/SKILL.md`: new `/status` skill — consolidated read-only snapshot (plugins + token cost + git state + recent commits + GSD v2 milestone)
- `USAGE.md`: section "Erreurs fréquentes" — quick-reference table of 14 common errors with causes and solutions
- `doctor.sh`: symlink counter — reports `N/6 OK` after symlink checks
- `hooks/session-start.sh`: `+N more` display — shows first 2 active/inactive plugins + count of remaining instead of truncated string
- `README.md`: /status added to skill table and file tree

### Changed
- `version.txt`: 2.3.0 → 2.4.0

## [internal 2.3.0] — 2026-04-07

### Fixed
- `skills/ship-feature/SKILL.md`: STEP 0b added — checks for CLAUDE.md before starting; blocks with `/onboard` instruction if missing
- `skills/ship-feature/SKILL.md`: STEP 4b option B enhanced — scans remaining tasks for dependents before skipping a failed task; prompts to skip dependent tasks too
- `agents/onboarder.md`: Option C (sequential monorepo onboarding) fully implemented — iterates all packages, generates per-package CLAUDE.md + settings + .claudeignore, summary table, optional root ROADMAP.md
- `agents/plugin-advisor.md`: `monorepo` signal added to PHASE 1 detection (turbo.json, pnpm-workspace, nx.json), PHASE 2 signal table, DECISION TABLE, and conditional rules — recommends plugins per-package, not for the whole repo
- `doctor.sh`: `check_symlink "templates"` added — detects missing templates/ symlink (pre-v2.0.0 installations)
- `hooks/session-start.sh`: ACTIVE_STR and INACTIVE_STR truncated to 37 chars + `…` indicator when overflow detected

### Added
- `USAGE.md`: Exemple 7 — refactoring module Python legacy; full `/analyze` → `/refactor` → `/analyze` cycle; shows report-before-modify behavior and test-first recommendation

### Changed
- `version.txt`: 2.2.0 → 2.3.0

## [internal 2.2.0] — 2026-04-07

### Fixed (bugs identified via case study simulation)
- `skills/init-project/SKILL.md`: STEP 13 — guard `command -v gsd` before running `gsd init`; prints install instructions if GSD v2 not in PATH instead of failing silently
- `skills/ship-feature/SKILL.md`: STEP 4b added — structured error recovery when a subagent fails (build error, failing test, type error); DEBUG mode analysis + user gate before any fix; max 2 retry attempts; never auto-patches
- `agents/onboarder.md`: monorepo detection added (PHASE 1) — detects `apps/`, `packages/`, `pnpm-workspace.yaml`, `turbo.json`, `nx.json`, `lerna.json`; interactive gate (onboard whole workspace / single package / each separately)
- `agents/plugin-advisor.md`: `mobile` signal added to PHASE 2 signal table + DECISION TABLE + conditional rules — React Native / Expo / Flutter explicitly handled; gstack disabled for mobile, Docker N/A
- `doctor.sh`: GStack `skills/` subdirectory check added after symlink verification — warns if GStack is symlinked but has no skills (needs `./setup`)
- `hooks/session-start.sh`: TOKEN_WARN truncated to 44 chars to prevent box overflow with emoji width

### Added
- `USAGE.md`: Exemple 6 — CLI Rust from scratch; illustrates minimal workflow (superpowers only, no frontend plugins, cargo check as verify, no GSD v2)

### Changed
- `version.txt`: 2.1.0 → 2.2.0

## [internal 2.1.0] — 2026-04-07

### Added
- `agents/scaffolder.md`: React Native/Expo + Flutter support — PHASE 0 (Docker exclusion), PHASE 3 (stack templates), PHASE 4 (install commands), PHASE 5 (verify commands per stack)
- `agents/analyzer.md`: DEBUG MODE section — structured error diagnosis with root cause hypotheses, trace, and affected files
- `agents/onboarder.md`: new agent — onboard existing projects (discovery → interview → CLAUDE.md + settings + .claudeignore + optional GSD v2 ROADMAP)
- `skills/onboard/SKILL.md`: new skill `/onboard` invoking the onboarder agent
- `skills/init-project/SKILL.md`: STEP 13 (optional) — propose GSD v2 init at end of init-project when multi-session signal detected
- `Makefile`: `make onboard` target
- `README.md`: Workflow patterns section (5 patterns: new short, new long, onboarding, hotfix, refactor); /onboard in skill table and tree; make onboard in maintenance

### Fixed
- `agents/plugin-advisor.md`: "Next.js + context7 not configured" moved from BLOCK → WARN with force option — Context7 requires manual API key, should not hard-block project start
- `lib/detect-plugins.sh`: `detect_ruflo()` now uses 3-level fallback (npm binary → MCP config grep + ruvnet/claude-flow variants → `claude mcp list`)
- `hooks/session-start.sh`: passive token cost estimate added to session display — warns at >25%, alerts at >50% of Pro session budget

### Changed
- `version.txt`: 2.0.0 → 2.1.0

## [internal 2.0.0] — 2026-04-06

### Breaking
- GSD v1 (`glittercowboy/get-shit-done-cc`) removed entirely
- GSD v1 commands (`/gsd:discuss-phase`, `/gsd:plan-phase`, `/gsd:execute-phase`, `/gsd:ship`, `/gsd:next`) no longer available — these were Claude Code slash commands; they do not exist in v2
- GSD v2 (`gsd-pi`) is a standalone CLI (Pi SDK), not a Claude Code plugin — usage model is entirely different

### Added
- **GSD v2 integration** (`gsd-build/gsd-2`, npm: `gsd-pi` 2.64.0) — standalone CLI with autonomous mode (`/gsd auto`), state machine per-task execution, crash recovery, cost tracking, parallel workers, worktree isolation
- **Ruflo plugin** (`ruvnet/ruflo`, npm: `ruflo` 3.5.58) — enterprise multi-agent MCP server (formerly claude-flow), 310+ tools, 100+ agent types, WASM kernel; 🔄 TOGGLE, ~500-1500t passive
- **Full plugin compatibility matrix** in `agents/plugin-advisor.md` — all 12 plugins analyzed pairwise, conditional rules, recommended sets by project type
- **Ruflo auto-detection** in `lib/detect-plugins.sh`, `doctor.sh`, `hooks/session-start.sh`
- **GSD v2 CLI status** in `session-start.sh` — dedicated `🖥️  CLI` line (separate from CC plugin toggles)
- **8 new deny rules** in `settings.json`: `source /dev/stdin`, `mkfifo *`, `python3 -c *`, `node -e *`, `xargs * .env*`, `tar * .env*`, `zip * .env*`, `base64 .env*` — covers runtime secret access and exfiltration vectors
- **`disableAutoMode: "disable"`** added to global `settings.json` # TODO: VERIFY syntax in CC v2.1.89
- **`templates/` symlink** in `link.sh` — `~/.claude/templates/` now resolves correctly for scaffolder and init-project
- **Token budget breakdown** in `doctor.sh` — CLAUDE.md + skill descriptions + plugin passive cost, thresholds vs Pro session budget (~11k tokens/5h)
- **GStack pinning warning** in `doctor.sh` and `update-all.sh` (confirmation prompt before `--remote` update)
- **GStack false-positive fix** in `doctor.sh` — submodule check now requires `.git` presence, not just directory existence
- Ruflo install instructions in `install-plugins.sh` (Step 5, manual — enterprise tool)
- Ruflo update step in `update-all.sh`
- GSD v2 update step in `update-all.sh`

### Changed
- `plugins.lock.json`: GSD v1 (`npm:get-shit-done-cc`) → GSD v2 (`npm:gsd-pi` 2.64.0); ruflo (`npm:ruflo` 3.5.58) added
- `install-plugins.sh`: STEP 4 GSD v2 (`npm install -g gsd-pi`), STEP 5 ruflo (manual instructions), steps renumbered 6-7
- `lib/detect-plugins.sh`: `detect_gsd()` now checks `command -v gsd` (not `~/.claude/skills/` grep); `detect_ruflo()` added
- `doctor.sh`: GSD v2 check, ruflo check, GStack false-positive fix, GStack pinning warning, EXPECTED_DENY 92→100, token budget Pro-aware with breakdown, `readlink -f` portability fix
- `hooks/session-start.sh`: GSD v2 removed from toggle loop → dedicated `🖥️  CLI` line; ruflo added to toggle loop
- `update-all.sh`: GStack confirmation prompt, GSD v2 update step, ruflo update step, steps renumbered 1-7
- `agents/plugin-advisor.md`: complete rewrite — PHASE 1 detection (GSD v2, ruflo), PHASE 2 signal table, full compatibility matrix, conditional rules, recommended sets by project type, WARN/BLOCK updated
- `link.sh`: `templates/` added to symlink loop
- `settings.json`: 92→100 deny rules, `disableAutoMode` added
- `README.md`: comprehensive update — GSD v2 full usage guide, ruflo install/usage, plugin compatibility matrix section, updated plugin table (GSD v2 as CLI, ruflo as TOGGLE), version pinning examples, troubleshooting entries for GSD v2 and ruflo, Known Limitations updated
- `version.txt`: 1.0.4 → 2.0.0

### Fixed
- `link.sh`: `templates/` not symlinked — scaffolder and init-project now find `~/.claude/templates/project-CLAUDE.md`
- `doctor.sh`: GStack submodule check was a false positive when directory existed but submodule was uninitialised
- `doctor.sh`: `readlink -f` fallback made explicit for BSD macOS compatibility
- `doctor.sh`: token budget used incorrect "~8000 tokens" reference — now uses Pro session budget (~11k)
- `doctor.sh`: EXPECTED_DENY hardcoded at 92 — updated to 100 after new deny rules
- `update-all.sh`: GStack update had no confirmation prompt — added; GStack step structure had mismatched `if/fi`
- `agents/plugin-advisor.md`: GSD detection used `ls ~/.claude/skills/ | grep gsd` — broken for v2 (CLI not a skill)
- `hooks/session-start.sh`: GSD v2 (standalone CLI) was in the CC plugin toggle loop — incorrect, moved to dedicated CLI line

## [internal 1.0.4] — 2026-04-05

### Fixed
- `skills/*/SKILL.md`: agent paths changed from `.claude/agents/` to `$HOME/.claude/agents/` — unambiguous user-scope resolution regardless of working directory
- `hooks/session-start.sh`: `CONFIG_VERSION` now displayed in session-start box (was computed but never shown)
- `settings.json` + templates: removed non-standard `_readme` key (silently ignored by Claude Code but triggers schema warnings)
- `agents/plugin-advisor.md`: RTK detection re-added in PHASE 1 (was removed in v1.0.3 compression)
- `skills/health/SKILL.md`: fallback command simplified — removed 3-level quote nesting
- `install-plugins.sh`: removed duplicate "→ Restart Claude Code" line

### Changed
- README: Superpowers command table now shows actual skill names (`superpowers:brainstorming`, `superpowers:writing-plans`, `superpowers:subagent-driven-development`, etc.)
- README: install step 6 — replaced `/reload-plugins` (nonexistent command) with "Restart Claude Code — plugins load automatically"
- README: Context7 API key URL corrected from `context7.com` to `upstash.com`
- README: Known Limitations — clarified agent frontmatter fields ARE enforced in v2.1.x; added `disableAutoMode` note
- README: Makefile command list in Maintenance section now includes `make new-skill`
- `lib/detect-plugins.sh`: `detect_context7()` no longer spawns `claude` CLI — reads `~/.claude.json` and `~/.mcp.json` directly (no subprocess overhead at session start)

## [internal 1.0.3] — 2026-04-05

### Token savings (~57% reduction across agents/skills)
- `CLAUDE.md`: 1414t → 418t (-70%) — rewritten as dense rule list, no prose padding
- `agents/plugin-advisor.md`: 1251t → 536t (-57%) — DECISION MATRIX removed (duplicated THRESHOLDS), output template compressed
- `agents/interviewer.md`: 1088t → 438t (-60%) — PROJECT BRIEF ASCII art → compact YAML-style, question groups flattened
- `agents/readme-updater.md`: 2224t → 792t (-64%) — Docker detection unified to one block, template skeleton condensed, phases as tight checklists
- `agents/scaffolder.md`: 2402t → 1041t (-57%) — Dockerfile/compose templates replaced by 3-line descriptions, Phase 0 compressed
- `skills/init-project/SKILL.md`: 2452t → 915t (-63%) — AGENTS LOADED section removed, each STEP condensed to 2-4 lines
- `skills/ship-feature/SKILL.md`: 1236t → 537t (-57%) — same treatment as init-project

### Changed behavior
- `agents/interviewer.md`: if prompt already contains name + purpose + stack + features + architecture → generate BRIEF directly, no questions asked
- `agents/readme-updater.md`: Docker detection defined once at top, referenced in all modes (no duplication)
- `hooks/session-start.sh`: always-on plugins (security-guidance, rtk, superpowers) now explicitly shown in session start display
- `skills/health/SKILL.md`: fallback path when `~/.claude/doctor.sh` not found (follows CLAUDE.md symlink to locate repo)
- `skills/plugin-check/SKILL.md`: argument-hint now shows concrete example

### Added
- `Makefile`: `make new-skill name=<n>` — scaffolds agent + skill files from template in one command
- `templates/project-CLAUDE.md`: inline examples per section (FastAPI-based) — usable without /init-project
- README: bundled skills section (`/batch`, `/debug`, `/simplify`)
- README: accurate progressive loading explanation (description only at startup, body on-demand)
- `link.sh`: idempotent — reports "already up to date" or count of updated symlinks

## [internal 1.0.2] — 2026-04-04

### Security
- `Bash(git add .env*)` and `Bash(git add **/.env*)` added to deny — prevents staging secrets
- `Bash(cp **/id_rsa*)`, `Bash(cp **/id_ed25519*)`, `Bash(cp **/.ssh/*)` added to deny — closes SSH key copy bypass
- `deny` total: 87 → 92 rules
- `npx *` moved from allow to ask in project template settings — arbitrary npm package execution now requires confirmation
- `docker stop *` and `docker rm *` moved from allow to ask in project template settings

### Changed
- `skill-creator` and `pr-review-toolkit` reclassified from ALWAYS ON to TOGGLE — saves ~400 tokens/session by default
- `agents/scaffolder.md`: removed Go, PHP/WordPress, Flutter/Dart stack templates (unused)
- `CLAUDE.md`: STRICT MODE section removed — rules inlined into `skills/init-project/SKILL.md` and `skills/ship-feature/SKILL.md` where they apply, reducing global context weight
- `CLAUDE.md`: FAIL FAST MODE cleaned up (removed contradictory "override all" claim)
- `agents/readme-updater.md`: mode detection changed from substring match to exact first-word match — `/readme update X` no longer silently triggers SYNC mode
- `templates/settings/SETTINGS.md`: stripped sections duplicating README (precedence table, what-goes-where) — 132 → 58 lines
- `plugins.lock.json`: removed unused `install_cmd` and `node` fields
- README: GStack 14-command table collapsed to a single reference line
- README: plugin table updated to reflect new toggle status

### Fixed
- `install-plugins.sh`: GStack `./setup` now runs in subshell with existence+executable guard (same fix as update-all.sh)
- `install-plugins.sh`: log setup guarded against read-only filesystem — no longer crashes before output
- `install-plugins.sh`: `rtk init -g` now skipped if RTK hook already present in settings.json
- `doctor.sh`: CRLF detection ported from `grep -qP` (Linux-only) to `grep -c $'\r'` (portable macOS/Linux)
- `doctor.sh`: token budget breakdown now lists top consumers per file when estimate exceeds 2000 tokens
- `lib/detect-plugins.sh`: removed three never-called functions (`detect_security_guidance`, `detect_skill_creator`, `detect_pr_review_toolkit`)
- `hooks/session-start.sh`: removed unreachable inline fallback — replaced with clean exit message

## [internal 1.0.1] — 2026-04-03

### Security
- `env` and `printenv *` moved from allow to deny — blocks secret exposure via process environment
- `export *` added to deny — prevents environment variable injection
- `cp .env*`, `cp **/.env*`, `mv .env*`, `mv **/.env*` added to deny — closes copy-then-read bypass on secret files
- `cp **/secrets/*`, `mv **/secrets/*` added to deny — extends secret move protection to secrets/ directory
- `sed *` moved from allow to ask — all sed (including in-place `-i`) now requires confirmation
- `sed -i *` and `sed -i'' *` removed from ask (consolidated into `sed *`)

### Changed
- `git stash*` (broad allow) split into safe variants in allow (`git stash`, `push*`, `list*`, `show*`) and destructive variants in ask (`pop*`, `drop*`, `clear`)
- `doctor.sh` token budget estimate now uses full skill/agent file sizes instead of description-only char count — produces accurate token estimates (~4 chars/token)
- `doctor.sh` deny rule count now checks against expected value (87) and warns on mismatch
- `doctor.sh` python3 one-liner wrapped in `|| echo "?"` — diagnosis no longer crashes on missing python3

### Fixed
- `update-all.sh` GStack `./setup` now runs in a subshell — upstream setup failure no longer crashes the update script mid-execution under `set -euo pipefail`
- `update-all.sh` guards `./setup` existence and executable bit before invoking it

## [internal 1.0.0] — 2025-04-03

### Added
- 6 custom agents: analyzer, interviewer, plugin-advisor, readme-updater, refactorer, scaffolder
- 6 custom skills: analyze, init-project, plugin-check, readme, refactor, ship-feature
- 2 orchestrators with validation gates: init-project (13 steps), ship-feature (8 steps)
- Multi-OS install script (apt/dnf/pacman/brew)
- GStack as git submodule at skills-external/gstack
- Session start hook with plugin toggle status and health check
- Global settings.json with deny/ask/allow permission tiers
- Per-project templates: settings.json, settings.local.json, .claudeignore, project-CLAUDE.md
- Settings reference (SETTINGS.md)
- doctor.sh — full setup diagnostic
- update-all.sh — one-command update for all components
- plugins.lock.json — version pinning for non-marketplace dependencies
- /health skill — run doctor.sh from within Claude Code
- Makefile — unified entry point for install/link/doctor/update

### Security
- deny rules cover: destructive commands, secrets access, privilege escalation,
  code injection (eval, bash -c, xargs), pipe-to-shell, and secrets via bash (cat .env)
- disableBypassPermissionsMode enforced globally
- .claudeignore template with comprehensive exclusions
