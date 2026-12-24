# PLAN: orchestrate, parallel multi-agent development method

Contract: `.claude/tasks/contracts/2026-12-24-orchestrate-1535.md` (binding).
Worktree: `.claude/worktrees/orchestrate`, branch `feature/orchestrate`. The
main checkout is live (`~/.claude/*` links to it) and is never edited.

## Facts this plan rests on (ran on throwaway repos, 2.1.357, git 2.53)

- F1 `isolation: worktree` gives a sub-agent its own stable cwd in
  `.claude/worktrees/agent-<id>`, branch `worktree-agent-<id>`; it can create
  its branch, commit, and the hooks push. SendMessage resumes it there, same
  session only. While it runs, Git shows `locked claude agent agent-<id>
  (pid N start S)`, N being the session's pid; the lock goes when it ends.
- F2 When it ends with no commit and no untracked file, the harness removes the
  worktree, IGNORED FILES INCLUDED (an ignored `data.db` was lost). A detached
  end leaves the `worktree-agent-<id>` branch behind.
- F3 An isolated agent cannot enter another agent's worktree. A NON isolated
  one can work there by path (`cd <path> &&` on every call, absolute paths for
  Edit): it edited, committed, the hook pushed.
- F4 A non isolated agent's `cd` does not persist between calls.
- F5 With `origin`, the worktree starts from origin's default branch (main)
  unless `worktree.baseRef: head`.
- F6 `gitflow.sh start` in a linked worktree fails: develop is checked out
  elsewhere. `git worktree remove` deletes ignored files silently.
- F7 The isolated agent gets the project CLAUDE.md and path rules natively,
  read from the MAIN checkout, and can read files there.
- F8 A sub-agent's `ask` command, headless: refused, "requires interactive
  approval". Interactive: 82 s between call and result, then it ran; that a
  prompt was shown to the user is NOT established. Consequence: executor
  briefs avoid commands an `ask` rule covers, and nothing states F8 as fact.
- F9 floor-guard reports false DELETED_TEST once develop moved.
- F10 A nested worktree has no `node_modules`: Node resolves the main
  checkout's copy by walking up.
- F11 `node --test`, pytest and ripgrep skip `.claude/worktrees`; our
  `lib/source-scope.sh` find list does not. vitest and jest: not measured.
- F12 A worktree whose only work is an uncommitted edit of a tracked file is
  kept, with its edit, when the agent ends.
- F13 In a headless session on a throwaway repo, project skills, project
  agents and a `--plugin-dir` skill load; the project CLAUDE.md and rules do
  not (cause not established). Loading is therefore never assumed: every brief
  carries a READ list and the agent reads what is missing from its context.
- F14 A fresh worktree lacks every ignored file, links included: a suite can be
  red there for that reason alone (run-reconcile T6c needed
  `skills/darwin-skill`).
- F15 An ad hoc shell comparison of `git merge-tree` and `git merge` was
  refused by the permission rules (the command held a `git merge` and a
  `core.hooksPath` setting). Not retried. The equivalence is UNPROVEN until
  T1's tree-equality tests pass in the gitflow suite.
- F16 One isolated dispatch copied no ignored file (`.claude/settings.local.json`
  included) and changed neither `git config --local` nor `info/exclude`. The
  runtime's own `**/.claude/worktrees/` exclude line exists in this repo, not
  in the lab repos.
- F17 The harness sweeps old agent worktrees (`cleanupPeriodDays`, 7 here). Its
  exact conditions are not established; its text says it keeps locks whose
  reason it did not write.

## Global constraints (every task)

- Bash 3.2 compatible (`portability-census.test.sh`), `shellcheck` clean, 25
  logic lines per function, 80 columns, 5 params, 5 locals, no global state.
- Tests build throwaway repos under `mktemp -d` and run only through
  `make test suite=<file>`. Never touch another repo, never push elsewhere
  than a bare repo of the fixture.
- No deny, ask, hook or autoMode line changes anywhere.
- Classic flows keep their exact behaviour: no existing test is edited, except
  a census that counts skills or lists files.

## T1: `lib/gitflow.sh` (suite: `lib/gitflow-test.sh`)

### 1a. `start <type> <name> [--at <commit>]`
- In a linked worktree (`--git-dir` differs from `--git-common-dir`), wherever
  the base is checked out: no checkout of the base, no pull, so an executor can
  never move develop. Refuse (rc 2, nothing created) when `git status
  --porcelain` is not empty. Else `git checkout -q --no-track -b "$br"
  "refs/heads/$base"`, then push as today. When `refs/remotes/origin/<base>` is
  ahead of the local base, one stderr note naming the count (no fetch).
- `--at <commit>`: the branch starts exactly there. The commit must be the
  local base tip or one of its ancestors, else rc 2 `gitflow_start: <commit>
  is not on <base>, nothing created`. Unknown commit → rc 2. So a develop that
  moves between the dispatch and the start (another lot merged, a registry
  commit) changes nothing: no race, no retry. Kept against the "drop it"
  finding: the user asks that the start commit be checked against the expected
  reference each time, and `check` needs the exact start to tell an empty lot
  from a merged one.
- Any other third argument → rc 2. In the main checkout without `--at`, the
  code path is today's.

### 1b. `worktree-remove <path>` → `gitflow_worktree_remove`
Frees a linked worktree only when nothing can be lost. It collects EVERY
reason, prints one per line on stderr (`gitflow: KEPT <path>: <reason>`), rc 5.
rc 2 for a bad argument (no path, not a worktree of this repo, the main
worktree, the current directory inside it). The tests of a reason live in
small predicates that T3 sources: `_gitflow_wt_lock <path>` (prints `none`,
`live`, `stale`, `ours`, `other`), `_gitflow_wt_operation`,
`_gitflow_wt_unsaved`, `_gitflow_wt_unpushed`.
Reasons:
1. lock. `live`: `claude agent … (pid N start S)` with pid N running and, where
   `/proc/N/stat` exists, its start ticks equal to S. `stale`: same form, that
   process gone. `ours`: reason starting with `orchestrate `. `other`: anything
   else. `live` and `other` keep it. `stale` and `ours` are unlocked ONLY when
   no other reason stands: a kept worktree keeps its lock.
2. merge, rebase, cherry-pick, revert or bisect in progress (`git rev-parse
   --git-path`).
3. modified or untracked files: `git status --porcelain --untracked-files=all
   --ignore-submodules=none` (count, first 5), and entries hidden by
   `assume-unchanged` or `skip-worktree` (`git ls-files -v`).
4. ignored entries (`git ls-files --others --ignored --exclude-standard
   --directory`) that are not rebuildable, named one by one (first 10).
   Rebuildable: a collapsed DIRECTORY entry whose LAST component is
   node_modules target dist build .next .nuxt .output .astro .svelte-kit .turbo
   .cache coverage __pycache__ .pytest_cache .mypy_cache .ruff_cache .venv venv
   .gradle; a file named `*.tsbuildinfo` or `*.pyc`. A file listed by itself
   under such a directory (`build/.env`, the directory holds tracked files) is
   NOT rebuildable.
5. detached HEAD: `git rev-list HEAD --not --branches --remotes --tags` lists a
   commit whose committer is not the assemble identity (1c).
6. on a branch, push mode auto and `origin` present: commits no
   `refs/remotes/origin/*` contains.
Then `git worktree remove <path>`, never `--force`; git's own refusal → rc 1.
It deletes no branch.

### 1c. `assemble <branch>...` → `gitflow_assemble`
Prints ONE commit id on stdout: develop after the ordered `finish` of these
branches. Creates objects only: no ref, no index, no worktree, no network.
- Standard model only (vendor → rc 2). At least one branch; each exists and is
  a feature, bugfix or chore (else rc 2). Git without `merge-tree
  --write-tree` or without `--attr-source` → rc 1 with the reason, detected by
  trying `git --attr-source=HEAD merge-tree --write-tree HEAD HEAD`.
- `tip` = local develop. For each branch in order: feature/bugfix first get the
  same transient purge as finish (`GITFLOW_TRANSIENT_PATHS`,
  `GITFLOW_PURGE_TRANSIENT`), in a temporary index, as a commit on top of the
  branch tip. Then, when that source is already an ancestor of tip, skip it with
  the note `<br> brings no commit` (what `git merge` does). Else `git
  --attr-source=<tip> merge-tree --write-tree --name-only`, because the real
  merge reads the attributes of the develop it merges into, then `git
  commit-tree -p tip -p source -m "Merge <br> into develop"`.
- Conflict → rc 4, stderr `gitflow: conflict merging <br> → develop: <files>`,
  nothing on stdout.
- Identity `gitflow assemble <gitflow-assemble@localhost>`, dates = committer
  date of the source tip: same inputs → same id.
- origin/develop known to be ahead → stderr note (finish will pull first).

### Tests (append after T36, new T-numbers)
FIRST subtask, red before any code: the tree-equality tests of `assemble`
below (F15). If a case cannot be made equal, stop and report it: the assembly
method changes, the test does not.
start: linked worktree on an unrelated commit → branch at local develop tip;
dirty → rc 2, no branch; develop not moved, still checked out in main; `--at`
tip / older ancestor / commit of another branch / unknown; classic path with `--at`; push reached the bare origin.
linked worktree while develop is free (main checkout on a lot branch) → develop
neither checked out there nor moved.
worktree-remove: clean and pushed → gone; one case per reason 1 to 6 → rc 5,
worktree and file still there; two reasons → two lines; stale or `orchestrate `
lock → removed when clear, STILL LOCKED when another reason keeps it; live lock
(`$$` with its start) → kept; `node_modules` only → removed; ignored `.env` and
`data.db` → kept, named; `build/.env` and `dist/data.db` beside a tracked file →
kept; `status.showUntrackedFiles=no` with an untracked file → kept; an
`assume-unchanged` edit → kept; main worktree → rc 2; detached assembly commit →
removed; a lot whose branch was freed by `git switch --detach` and merged by
`finish` with an ignored `.env` left → merge done, worktree kept and named.
assemble: tree equality with the REAL `gitflow_finish` sequence run afterwards
in the same repo, on: two disjoint branches; rename on one side and edit on the
other, both orders; a `merge=union` file; a lot that itself adds the
`.gitattributes` line the next lot depends on; a branch with `docs/superpowers/plans`
tracked; a branch already merged; a merged branch that still tracks plans; a
branch with no commit. Conflict → rc 4, file named, stdout empty.
Refs (`git for-each-ref`), `git status`, index file checksum and `git worktree
list` identical before and after; two runs → same id; release branch → rc 2.
CLI usage line lists the three forms.

## T2: `lib/floor-guard.sh` (suite: `lib/tests/floor-guard.test.sh`)
- After the ref check: `EFFECTIVE=$(git merge-base "$BASE_REF" HEAD)`; empty
  (unrelated histories) → keep BASE_REF. Both git diff calls use it. When it
  differs from BASE_REF's commit: stderr `floor-guard: <base> moved ahead,
  comparing from <short sha>`. Header comment updated.
- Tests: base moved with a NEW test file → clean; branch deletes a test while
  the base moved → DELETED_TEST; base merged into the branch and the base's new
  test dropped in that merge → DELETED_TEST; uncommitted deletion → still
  reported; base is an ancestor → stdout identical to before and stderr empty;
  unrelated histories → no crash.

## T3: `lib/orchestration.sh` (suite: `lib/tests/orchestration.test.sh`)
State file: `<main worktree>/.claude/tasks/orchestration.md`, format in
`skills/orchestrate/references/state-template.md` (T4, written first). It is
LOCAL: listed in `<git common dir>/info/exclude`, never committed, never
pushed. Reasons: committing it would move and push develop at each step, and a
tracked file edited between two merges blocks `git checkout <lot branch>`. It
outlives a crash, `/clear` and a new session; it does not follow to another
machine, where the pushed branches and contracts remain. Durable traces go
where they already go: TODO.md, contracts, journal. The lib READS it, never
writes it. Table `## LOTS`, columns found by header name:
lot, state, after, branch, start, commit, worktree, agent (others ignored).
Lot ids match `[A-Za-z0-9._-]+`. It sources `lib/gitflow.sh` for the worktree
predicates, the push mode and `assemble`: one definition of each. States:
available waiting-lot waiting-user running review fixing ready integrated
blocked dropped. Empty cell = `-`.

- `preflight`: one line per check, `OK|INFO|WARN|STOP <check>: <detail>`; rc 0,
  or 2 when a STOP. STOP: not a git repo; no local develop; called from a
  linked worktree; main checkout not on develop; operation in progress;
  git without the merge-tree options of 1c; claim held by another live session. WARN: uncommitted files
  outside `.claude/tasks/`; Dockerfile without `.claude` in `.dockerignore`;
  compose file with `container_name:`, a top-level `name:` or a literal host
  port; `.worktreeinclude` naming env, key, sqlite or db files; local develop ahead of or behind origin/develop. INFO: push mode;
  cores and available memory; existing worktrees; state file status.
- `claim` / `unclaim`: `<git common dir>/claude-orchestration.lock` (pid,
  process identity, session id, date). Identity: start ticks from
  `/proc/<pid>/stat`, else `TZ=UTC LC_ALL=C ps -o lstart=`; never a local-time
  text, which differs between two time zones for one live process. Created with
  `set -C`. Same process → renewed, rc 0. Dead owner → takeover by renaming the
  old file to a unique name (one winner), create with `set -C`, read back; the
  loser gets rc 3. Another live process → rc 3 naming pid and date. pid =
  `$CLAUDE_PID`, else the nearest ancestor whose command is `claude`, else rc 2
  (no claim without an owner). unclaim: own or dead only, else rc 3. claim also
  adds `.claude/worktrees/` and `.claude/tasks/orchestration.md` to `<git common
  dir>/info/exclude` when `git check-ignore` does not already cover them (F16):
  local, no project file changes.
- `worktrees`: one TSV row per linked worktree: path, branch or `detached`,
  short head, lock (`_gitflow_wt_lock`), changed files, lot (from the
  state file, by branch).
- `check`: one line per gap between the state file and Git, `<CODE> <lot>
  <detail>`; rc 0 none, 2 gaps, 3 no state file, 4 unreadable table.
  BAD_STATE, NO_BRANCH (an active lot has no local branch), MOVED (recorded
  commit is not the branch tip: its checks are stale), NO_WORKTREE, UNSAVED
  (n modified, m untracked), IN_OPERATION, UNPUSHED (auto mode), NO_LOCK
  (running, review or fixing with no live native lock: ask the harness before
  reassigning), UNKNOWN_WORKTREE, MERGED (the tip is not `start`, is in develop, and the state
  says otherwise; an empty lot is never MERGED),
  NOT_MERGED (state integrated, commit absent from develop), BASE_MOVED
  (commits on develop since the lot forked, only when a file overlaps),
  CONFLICT (`gitflow_assemble <branch>` rc 4), MAIN (main checkout not on
  develop, or code changes in it).
- `snapshot <worktree> <lot>`: run before another agent takes over a worktree
  with unsaved files, and at a pause. Writes modified and untracked files (not
  the ignored ones, which it names on stderr) as a binary patch in `<git common
  dir>/claude-orchestration/<lot>-<date>-<n>.patch`, umask 077, `set -C`, through
  a temporary index. The head of the file names branch, base commit and date.
  Worktree, index and refs untouched, no commit, nothing a hook can push. Prints
  the path, or `clean`. Restore with `git apply` on that base. The skill's
  cleanup lists the patches of merged lots for removal.
- `banner <root>`: nothing without a state file or when closed. Else one line,
  160 characters at most: `orchestration: <active|paused>, <n> lots (<counts
  per state>), updated <date> → /orchestrate resume`. Only counted states and a
  date matching `YYYY-MM-DD( HH:MM)?` are printed: no free text of the file
  reaches a session's context.
- Tests: every verb, every STOP and WARN, every check code, claim by a live
  `sleep` process, a dead one, a recycled pid, one live process seen under two
  TZ values, two concurrent takeovers (one winner); running lot with no commit
  and a dirty tree → UNSAVED, no MERGED; snapshot applied on a fresh
  worktree gives identical files, `git status` identical before and after; a
  path with a space; a repo without state file.

## T4: `skills/orchestrate/` (main loop writes it: doctrine, not code)
`SKILL.md` (router, invariants, one section per verb) and
`references/{state-template,brief-executor,brief-review,resume,integrate}.md`,
read only by the verb that needs them. Lock suite
`lib/tests/orchestrate-skill.test.sh`: frontmatter, the eight verbs, every
`~/.claude/lib/*` path and agent name cited exists, each invariant of contract
criterion 6 has a lock, so have the 4/8/1 ceilings, the single owner of a shared
file and the per-lot runtime isolation; the template parses with `orchestration.sh check`.

## T5: agents
`feater`, `bugfixer`: a short `## LOT MODE` section saying only what the brief
overrides (branch check, commit ban, suites, report). The brief is complete by
itself, since `general-purpose` has no such section. `verifier`,
`security-auditor`: key `AT: <commit>` → `git switch --detach <commit>` first,
only when the toplevel is `.claude/worktrees/agent-*`, report names the commit. No key → no change.

## T6: session banner
`hooks/session-start.sh`: when `<root>/.claude/tasks/orchestration.md` exists,
print `orchestration.sh banner`, its own line beside the digest. Every source,
`--resume` included: a crashed session reopened that way is the main case and
gets no digest. Same skip for a foreign repo (`gitflow.protect false`), same
timeout wrapper as the other external calls, never fatal. Tests: no file
→ output byte-identical; active, paused → one line; closed → none.

## T7: settings and registration
`settings.json` `"worktree": {"baseRef": "head"}`; routing row `orchestrate:
orchestrate`; `lib/source-scope.sh` ALWAYS gains `.claude` with its test;
README table, USAGE page (French), CHANGELOG, ARCHITECTURE, `skills/gitflow`
verbs; the censuses a new skill moves.

## T8: scenarios on throwaway repos (main loop, after T1 to T7)
The live `~/.claude` still points at the main checkout. Loading (F13): each lab
repo carries `.claude/skills/orchestrate/` and `.claude/agents/*.md`, copies of
this branch's files with `~/.claude/lib/` rewritten to this worktree's `lib/`;
project agents win over user agents of the same name. The banner is tested by
running this branch's hook on the lab repo.
- **Real agents, headless `claude -p`**: independent lots in parallel, a
  dependency (the headless part shows the second lot waiting; its release is
  covered by script), a shared file, a Git conflict, a suite red after
  assembly, a worktree holding unsaved work at cleanup, an interruption
  (session killed), resume in a new process, hook refusal, permission refusal
  for lack of a user, a security finding, two sessions claiming, eight natural
  phrases that must load the skill and three that must not, a small fix that
  stays classic. None of these needs a `finish`.
- **Script, inside `make test`**: whatever needs a real `finish`: progressive
  integration, release of a dependent lot, merge then cleanup with an ignored
  file left, a classic project unchanged. `ask` rules refuse `finish` headless
  and nothing tries to lift them: the headless run must stop at "ready,
  waiting for your go".
- **Needs the user**: an interactive `finish` prompt, a permission prompt from
  a background agent. Labelled "not run" unless they run it.
Each result in the report carries its label.

## Order
T4 state template first. T1 and T2 in parallel: two executors, disjoint files,
same worktree, each limited to its own suite, no commit by them (the main loop
commits each). T3 after T1 is committed, since it sources it. Deviation from
subagent-driven-development ("never parallel implementers"): its reason is file
conflicts, and the file sets are disjoint. Each brief gives absolute paths under
this worktree; its first command asserts `git rev-parse --show-toplevel` and the
branch, else BLOCKED: one edit in the main checkout would reach every open
session. Then T5 to T7, T8, gates.

## Activation (user, after the go)
1. Other sessions idle. Note `git rev-parse develop` (rollback point).
2. The main checkout's `routing.json` equals the committed version (3bfbc08), or
   the difference is shown to the user; then it is put back to develop's.
3. This worktree frees the branch (`git switch --detach`), `finish` runs from the
   main checkout, on the user's prompt; the worktree is removed after the merge.
4. New sessions pick it up. Rollback: `git revert -m 1 <merge commit>` on a
   `bugfix` branch, given with its real ids before the go.

## Known limits, stated to the user
Ignored files of an isolated worktree without commit are lost at agent end
(F2): the brief puts data in the lot's temp directory. The harness may sweep an
agent worktree after 7 days (F17): at a pause and for a by-path agent the
orchestrator sets `git worktree lock --reason "orchestrate <lot>"`. Every `finish` and
`git merge` still prompts. One orchestration per repo; several repos = an
external dependency lot, no code for it now.

## Findings dropped
MINOR dropped: `start --at` has no failure it prevents (reason in 1a).
MINOR dropped: the runtime already excludes `.claude/worktrees/` (not in the lab
repos, F16).

## Confirmation pass (2026-12-24): points settled at coding time
The plan text above is not rewritten a second time. Each point below wins over
it and goes into the executor's brief.

[deferred 2026-12-24] MAJOR 1: `--git-dir` differs from `--git-common-dir` in any
subdirectory of the main checkout (measured), so a classic `start` run from
`lib/` would take the new path. → One shared predicate,
`_gitflow_in_linked_worktree`, on `git rev-parse --path-format=absolute`; test:
classic start from a subdirectory, base pulled, dirty tree accepted.

[deferred 2026-12-24] MAJOR 2: the `orchestrate <lot>` lock cannot be set on a
worktree that still carries a dead session's lock. → `orchestration.sh hold
<worktree> <lot>`: unlocks `stale` or `ours`, stops on `live` or `other`, then
locks. Used at a pause and before a by-path agent. Tested.

[deferred 2026-12-24] MAJOR 3: rename then create gives two winners when the
second renames the first one's live lock. → The full record is written to a
temporary file and published with `ln` (fails when the lock exists). After the
takeover rename, the moved file must be the record judged dead; otherwise it is
put back with `ln` and rc 3. An empty or unreadable lock counts as held.

MINOR folded in:
- NO_LOCK covers `running` and `fixing` only, and accepts `ours`.
  UNKNOWN_WORKTREE: a linked worktree on a gitflow-typed branch that no lot
  names; detached ones and `worktree-agent-*` are not reported.
- `worktrees` finds the lot by the `worktree` column first, then by branch.
- Cleanup of `worktree-agent-*` branches belongs to the skill's `cleanup` verb.
- Activation step 3: `git checkout feature/orchestrate` in the main checkout
  before `finish`; the rollback point is given before the go, the merge id after.
- Order: SKILL.md and its lock suite come after T3, before T7.
- S in the harness lock is the start in clock ticks: the lock seen at 15:31 read
  `start 420336255`, that is 4 203 362 s, and `uptime` at 15:33:09 gave 48 days
  15:37 (4 203 420 s). When pid N runs but S does not compare, keep the worktree.
- The banner finds the main worktree from the absolute git common dir.
