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
- New helper `_gitflow_base_elsewhere <base>`: true when
  `git worktree list --porcelain` shows `branch refs/heads/<base>` in a
  worktree other than the current one.
- Base elsewhere → no checkout of the base, no pull. Refuse (rc 2, nothing
  created) when `git status --porcelain` is not empty. Else
  `git checkout -q --no-track -b "$br" "refs/heads/$base"`, then push as
  today. When `refs/remotes/origin/<base>` is ahead of the local base, one
  stderr note naming the count (no fetch).
- `--at <commit>`: the branch starts exactly there. The commit must be the
  local base tip or one of its ancestors, else rc 2 `gitflow_start: <commit>
  is not on <base>, nothing created`. Unknown commit → rc 2. So a develop that
  moves between the dispatch and the start (another lot merged, a registry
  commit) changes nothing: no race, no retry, and a branch can never start
  from a wrong branch.
- Any other third argument → rc 2. Without `--at` and with the base free, the
  code path is byte-for-byte today's.

### 1b. `worktree-remove <path>` → `gitflow_worktree_remove`
Frees a linked worktree only when nothing can be lost. It collects EVERY
reason, prints one per line on stderr (`gitflow: KEPT <path>: <reason>`), rc 5.
rc 2 for a bad argument (no path, not a worktree of this repo, the main
worktree, the current directory inside it).
Reasons:
1. locked. Exception: a lock reading `claude agent … (pid N …)` whose pid is
   dead is stale: `git worktree unlock`, note, go on. Any other lock, or a live
   pid, keeps it.
2. merge, rebase, cherry-pick, revert or bisect in progress (`git rev-parse
   --git-path`).
3. modified or untracked files (`git status --porcelain`, count and first 5).
4. ignored entries (`git ls-files --others --ignored --exclude-standard
   --directory`) outside a rebuildable list, named one by one (first 10).
   List, matched on any path component: node_modules target dist build .next
   .nuxt .output .astro .svelte-kit .turbo .cache coverage __pycache__
   .pytest_cache .mypy_cache .ruff_cache .venv venv .gradle, plus
   `*.tsbuildinfo` `*.pyc`.
5. detached HEAD: `git rev-list HEAD --not --branches --remotes --tags` lists a
   commit whose committer is not the assemble identity (1c).
6. on a branch, push mode auto and `origin` present: commits no
   `refs/remotes/origin/*` contains.
Then `git worktree remove <path>`, never `--force`; git's own refusal → rc 1.
Then, when `<basename>` is `agent-*` and the branch `worktree-<basename>`
exists, is merged, and the main worktree already sits on the base that holds
it: `gitflow_delete` from the main worktree. Otherwise one note, branch kept.

### 1c. `assemble <branch>...` → `gitflow_assemble`
Prints ONE commit id on stdout: develop after the ordered `finish` of these
branches. Creates objects only: no ref, no index, no worktree, no network.
- Standard model only (vendor → rc 2). At least one branch; each exists and is
  a feature, bugfix or chore (else rc 2). Git without `merge-tree
  --write-tree` (< 2.38) → rc 1 with the reason.
- `tip` = local develop. For each branch in order: already an ancestor of tip →
  stderr note, skip (what `git merge` does). feature/bugfix: apply the same
  transient purge as finish (`GITFLOW_TRANSIENT_PATHS`,
  `GITFLOW_PURGE_TRANSIENT`), in a temporary index, as a commit on top of the
  branch tip. Then `git merge-tree --write-tree --name-only`, then
  `git commit-tree -p tip -p source -m "Merge <br> into develop"`.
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
worktree-remove: clean and pushed → gone, `worktree-agent-x` branch gone;
one case per reason 1 to 6 → rc 5, worktree and file still there; two reasons →
two lines; stale lock (pid of a finished process) → removed; live lock (`$$`) →
kept; `node_modules` only → removed; ignored `.env` and `data.db` → kept, named;
main worktree → rc 2; assembly commit detached → removed.
assemble: tree equality with the REAL `gitflow_finish` sequence run afterwards
in the same repo, on: two disjoint branches; rename on one side and edit on the
other, both orders; a `merge=union` file; a lot that itself adds the
`.gitattributes` line the next lot depends on; a branch with `docs/superpowers/plans`
tracked; a branch already merged. Conflict → rc 4, file named, stdout empty.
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
lot, state, after, branch, commit, worktree, agent (others ignored). States:
available waiting-lot waiting-user running review fixing ready integrated
blocked dropped. Empty cell = `-`.

- `preflight`: one line per check, `OK|INFO|WARN|STOP <check>: <detail>`; rc 0,
  or 2 when a STOP. STOP: not a git repo; no local develop; called from a
  linked worktree; main checkout not on develop; operation in progress;
  git older than 2.38; claim held by another live session. WARN: uncommitted files
  outside `.claude/tasks/`; Dockerfile without `.claude` in `.dockerignore`;
  compose file with `container_name:`, a top-level `name:` or a literal host
  port; `.worktreeinclude` naming env, key, sqlite or db files; vitest, jest or
  eslint config with no `.claude` exclusion (advice: heavy suites run in a
  worktree); local develop ahead of or behind origin/develop. INFO: push mode;
  cores and available memory; existing worktrees; state file status.
- `claim` / `unclaim`: `<git common dir>/claude-orchestration.lock` (pid,
  process start from `ps -o lstart=`, session id, date). Created with
  `set -C`. It also adds `.claude/worktrees/` and
  `.claude/tasks/orchestration.md` to `<git common dir>/info/exclude` when
  `git check-ignore` does not already cover them: local, no project file
  changes. Same process → renewed, rc 0. Dead process or same pid with another
  start → replaced, note, rc 0. Another live process → rc 3 naming pid and
  date. pid = `$CLAUDE_PID`, else the nearest ancestor whose command is
  `claude`, else rc 2 (no claim without an owner). unclaim: own or dead only,
  else rc 3.
- `worktrees`: one TSV row per linked worktree: path, branch or `detached`,
  short head, lock (`live`, `stale`, `none`), changed files, lot (from the
  state file, by branch).
- `check`: one line per gap between the state file and Git, `<CODE> <lot>
  <detail>`; rc 0 none, 2 gaps, 3 no state file, 4 unreadable table.
  BAD_STATE, NO_BRANCH (an active lot has no local branch), MOVED (recorded
  commit is not the branch tip: its checks are stale), NO_WORKTREE, UNSAVED
  (n modified, m untracked), IN_OPERATION, UNPUSHED (auto mode), NO_LOCK
  (running, review or fixing with no live native lock: ask the harness before
  reassigning), UNKNOWN_WORKTREE, MERGED (in develop, state says otherwise),
  NOT_MERGED (state integrated, commit absent from develop), BASE_MOVED
  (commits on develop since the lot forked, only when a file overlaps),
  CONFLICT (`git merge-tree` against develop), MAIN (main checkout not on
  develop, or code changes in it).
- `snapshot <worktree> <lot>`: writes modified and untracked files (not the
  ignored ones) as a binary patch in `<git common dir>/claude-orchestration/
  <lot>-<date>.patch`, umask 077, through a temporary index. Worktree, index
  and refs untouched, no commit, nothing a hook can push. Prints the path, or
  `clean`. Restore with `git apply`.
- `banner <root>`: nothing without a state file or when closed. Else one line,
  160 characters at most: `orchestration: <active|paused>, <n> lots (<counts
  per state>), updated <date> → /orchestrate resume`.
- Tests: every verb, every STOP and WARN, every check code, claim by a live
  `sleep` process, a dead one, a recycled pid; snapshot applied on a fresh
  worktree gives identical files, `git status` identical before and after; a
  path with a space; a repo without state file.

## T4: `skills/orchestrate/` (main loop writes it: doctrine, not code)
`SKILL.md` (router, invariants, one section per verb) and
`references/{state-template,brief-executor,brief-review,resume,integrate}.md`,
read only by the verb that needs them. Lock suite
`lib/tests/orchestrate-skill.test.sh`: frontmatter, the eight verbs, every
`~/.claude/lib/*` path and agent name cited exists, each invariant of contract
criterion 6 has a lock, the template parses with `orchestration.sh check`.

## T5: agents
`feater`, `bugfixer`: a `## LOT MODE` section, keys `LOT`, `START`, `ROOT`,
`READ`; branch through `gitflow.sh start … --at <START>`; commits allowed on
that branch only; entries returned, never written. `verifier`,
`security-auditor`: key `AT: <commit>` → `git switch --detach <commit>` first,
in an isolated worktree only, report names the commit. No key → no change.

## T6: session banner
`hooks/session-start.sh`: when `<root>/.claude/tasks/orchestration.md` exists,
print `orchestration.sh banner`. Every source, resume included. Tests: no file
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
  dependency, a shared file, an interruption (session killed), resume in a new
  process, uncommitted work, hook refusal, permission refusal (F8), a security
  finding, two sessions claiming, eight natural phrases that must load the
  skill and three that must not, a small fix that stays classic.
- **Script, inside `make test`**: whatever needs a real `finish` or `git
  merge`: progressive integration, a Git conflict, a suite red after assembly,
  cleanup of a worktree holding unsaved work, a classic project unchanged.
  `ask` rules refuse these headless, and nothing tries to lift them: the
  headless run must stop at "ready, waiting for your go".
- **Needs the user**: an interactive `finish` prompt, a permission prompt from
  a background agent. Labelled "not run" unless they run it.
Each result in the report carries its label.

## Order
T4 state template first. T1, T2, T3 in parallel: three executors, disjoint
files, same worktree, no commit by them (the main loop commits each). Deviation
from subagent-driven-development ("never parallel implementers"): its reason is
file conflicts, and the file sets are disjoint. Each brief gives absolute paths
under this worktree; its first command asserts `git rev-parse --show-toplevel`
and the branch, else BLOCKED: one edit in the main checkout would reach every
open session. Then T5 to T7, then T8, gates.

## Activation (user, after the go)
Other sessions idle; the main checkout's `routing.json` equals the committed
version (3bfbc08) and is restored; `finish`; new sessions only pick it up.

## Known limits, stated to the user
Ignored files of an isolated worktree without commit are lost at agent end
(F2): the brief puts data in the lot's temp directory. Every `finish` and
`git merge` still prompts. One orchestration per repo; several repos = an
external dependency lot, no code for it now.
