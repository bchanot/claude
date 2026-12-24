# Plan: /orchestrate above the existing workflows

Contract: `.claude/tasks/contracts/2026-12-24-orchestrate-workflows-1840.md`.
Decided by the user, not to reopen: main loop runs the workflows (a sub-agent
has no AskUserQuestion and may not call the advisor); native `isolation:
"worktree"` for the agents of a lot; the executor commits on the lot's branch
before the gates; flat dispatch; caps 4 executors, 8 agents, 1 heavy suite;
registry writes, TODO, CHANGELOG and public docs after the merge; one local
state file written by the orchestrator only.

## P1. Workflow per lot

LOTS gains a `workflow` column: `feat`, `ship-feature`, `bugfix`, `hotfix`
(develop based), or `<lot>/<step>` for a part (P4). The workflow's own scope
rules choose it and may change it mid-run (feat STEP 0, hotfix STEP 1). A
production hotfix off main is never a lot. guardrails and a11y: on the user's
word, one at a time. Nothing else is a lot.

The live skill is loaded with the Skill tool once per workflow and per
conversation; each lot then follows its steps in order with its own request.
A lot is one skill run: advisor calls, caps and gates count per lot. When a lot
waits for an agent or the user, the main loop goes on with another lot:
- a reflection step starts with the route phase of its workflow (`plan` for
  ship-feature, `reflect` for the others), because the last dispatch lowered it;
- after a compaction, or when the text of the step is no longer in view, the
  live SKILL.md is read again before the step;
- every question names its lot; with several pending, an answer that names
  none is asked again.

## P2. What differs in a lot (the whole list)

One file, `skills/orchestrate/references/steps.md`, one row per workflow step
that differs, keyed `<workflow>/<id>`: `once`, `central` or `adapted`, and what
changes. Every other step runs as written. A step that cannot run makes the lot
`blocked`, never skipped. The common rules behind the rows:

1. Read-only reflection happens in the main checkout, on develop. Anything that
   executes code before the dispatch (reproduction, related tests, contract dry
   run) runs in a detached worktree at START, shared by the lots of that START,
   and counts as the heavy suite. `run-base` = START.
2. Contract, spec and plan files live in the main checkout under
   `.claude/tasks/{contracts,plans}/`, uncommitted until the merge, given by
   absolute path.
3. The branch step is run by the first executor in its own worktree.
4. Brief = the workflow's own, whose `BRANCH:` line and commit and branch
   sentence are replaced by the lot block (`references/lot-brief.md`): LOT,
   ROOT, START, BRANCH, commit rule with the final message, RUNTIME, SUITES,
   READ (`.ctx7-cache` included). The workflow's report grammar stays (SMOKE
   and TEST lines included), plus `COMMIT:` and `ENTRIES:` lines. LOT MODE in
   the three agents is reduced to that.
5. Before NEED-DECISION or BLOCKED the executor commits its partial work
   (`wip:`) on the lot's branch. Fresh agent on a branch: free it first with
   `worktree-remove`; kept for ignored files → `git -C <wt> switch --detach`;
   modified files → snapshot, hold, then an agent by path (the one exception to
   native isolation).
6. Reviewers get `AT: <commit>`, their own worktree, `develop...<commit>`, and no
   `TEST:` (GATE 0 ran the suites in the executor's worktree).
7. ship-feature's per-task loop: its scripts run from the main checkout with
   explicit commits (BASE = tip of the lot's branch); the implementer returns
   its report as its message and the main loop saves it in the workspace;
   rounds 1 to 3 go to the same agent, whose worktree is kept until the task is
   closed; the branch is freed between tasks.
8. bugfix: the message is written before the dispatch and shown with the
   diagnosis; the question after the gates is "keep this fix?" (yes, or drop:
   lot `dropped`, branch kept). A pushed message cannot be edited.
9. hotfix: START replaces the snapshot; a red smoke or a security block drops the
   lot, then a `bugfix` lot.

## P3. The ledger and `check`

`## STEPS`, one line per lot and step, workflow in the key:
`- <lot> <workflow>/<id>: open|done|skipped|central <text>`.
`open` is written before each dispatch (agent id, commit, round n/max): after a
crash or a compaction it says what was in flight. `done` needs a proof,
`skipped` the workflow's rule, `central` what is due after the merge.
Verdicts stay in the `checks` column, `<name>:ok@<commit>`, the only place.

`orchestration.sh steps [<workflow>]`: `<id> TAB <title> TAB <kept|once|central|
adapted>` from the live headings and `steps.md`. This output is the matrix; no
second copy. rc 3 unknown workflow, rc 4 no STEP heading.

`check` adds:
- `NO_WORKFLOW <lot>`: column absent or unknown;
- `MISSING_STEP <lot> <workflow>/<id> <title>` for a `ready` lot: no line, `open`,
  or no text; lines of another workflow do not count;
- `MISSING_CHECK <lot> <name>` for a `ready` lot: a verdict the live SKILL.md
  names (GATE 0, GATE 1, security-auditor, requesting-code-review, SMOKE →
  gate0, verifier, security, review, smoke) is absent, not ok, or not on the
  tip;
- `PENDING <lot> <workflow>/<id> <title>` for an `integrated` lot: a `central`
  step not turned into `done`;
- `STALE_PART <parent> <lot>`: P4;
- `IN_OPERATION MAIN`: a merge left open in the main checkout;
- `OFF_BRANCH <lot>`: a running, fixing or paused lot whose worktree is not on
  its branch.

## P4. Relay: a workflow's own independent tasks in parallel

Only when the user asks. ship-feature STEP 4 and init-project STEP 8 gain one
paragraph: the run becomes a lot P of /orchestrate and only that step is
shared out. Each independent task group is a part, a lot whose workflow is
`P/<step>`: branch `feature/<name>-<part>` from the same START, its own plan file
(only its tasks) and the per-task loop as the step says. A part has no
ledger and no gate of its own. When all parts are done, P's branch is created
from START in its own worktree and receives the parts by one command of ordinary
`git merge --no-ff` (it prompts: the protection stays). P then goes on with its
own next step, as written, on that branch, once: gates, review, capitalize,
docs, one finish. Nothing partial can reach develop, a fix lands on P's branch.
P's ledger carries its own workflow's steps (init-project included).
`check`: a part whose tip is not in P's branch once P is past that step →
`STALE_PART`. A run that is itself a part never relays.

## P5. Integration and resume fixes

- One command: `git checkout -q <branch> && bash ~/.claude/lib/gitflow.sh
  finish`. Declined: the checkout never left develop; the lot's worktree is put
  back on its branch. Failed: no merge open → `git checkout develop`; a merge
  open → the series stops, the user decides, nothing is aborted. During a
  series no agent is dispatched and no gate runs. Entries are written only
  with the main checkout on develop.
- Docs and CHANGELOG: after the series, doc sync over its files on
  `chore/<batch>-docs` in its own worktree, with its own go. Registries and TODO
  are committed on develop (hook-exempt paths).
- `HELD <lot>`: the orchestrator's own lock proves no agent. Lot state `paused`;
  the ledger's `open` line says at what step.
- The state file is written (`running`, START, `open`) before the dispatch.
- Rows for: an agent waiting on a permission, a file an agent cannot read, a
  renamed branch, a declined permission.
- A state file reached through a symbolic link, or whose tracking cannot be
  read, is refused like a tracked one.

## P6. Shared Git state

`hooks/worktree-guard.sh`, PreToolUse Bash|Monitor, only for a sub-agent
(`agent_id` in the payload, checked on 2026-12-24) working in or towards a
`.claude/worktrees/` folder (payload cwd, literal `cd`, `git -C`). The user's own
sessions never meet it, in a worktree or not. Refused:
- `git stash` (list, show, create stay), `worktree` (list stays), `branch` with a
  delete, force, move or copy option, `update-ref`, `symbolic-ref` writes,
  `checkout -B`, `switch -C`, `--ignore-other-worktrees`, `tag -d|-f`,
  `rebase --update-refs`, `fetch` or `push` with `<src>:<dst>`, `config` writes
  without `--worktree`, `remote` writes, `gc`, `prune`, `reflog expire|delete`;
- a git write whose folder is outside the agent's own worktree.
Text matching at the level of `poll-guard.sh`: quoted strings are blanked, the
text is cut at `; & |` and newlines. MISSES listed in the header (script file,
variable, `bash -c`, a by-path agent that forgets its `cd`).
bugfixer's negative control uses copies, never the stash (done).

## P7. Documents

`docs/ORCHESTRATE.md`: the workflows that are never lots and why, the kinds of
use, the limits. The step matrix is `orchestration.sh steps`. A suite checks
that every row of `steps.md` names a live step.

## P8. Removed

`references/brief-executor.md` and `references/brief-review.md` whole (what is
specific to a lot goes to `lot-brief.md`); in SKILL.md the challenge rule, the
contract step and the per-lot checks of `plan`, the return-to-same-agent rows of
`start`; the SendMessage rows of `resume.md`.

## Tests

Script suites per item; then real sessions on throwaway repos: classic and lot
runs of the same request for feat, bugfix, ship-feature; mixed lots; interview;
review defect; pending validation; kill mid-workflow; pause and resume; two
bugfix lots at once; declined finish; refused permission; the guard with a real
sub-agent.

MINOR dropped: net recording the stash list and shared config at claim (the
user's own activity would raise it all day).
MINOR dropped: removing the `paused` lot state (the user reads the table; the
ledger keeps the step).
