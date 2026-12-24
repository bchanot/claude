# Plan: /orchestrate above the existing workflows

Contract: `.claude/tasks/contracts/2026-12-24-orchestrate-workflows-1840.md`.
Decided by the user, not to reopen: main loop runs the workflows (a sub-agent
has no AskUserQuestion and may not call the advisor); native `isolation:
"worktree"` for every agent of a lot; the executor commits on the lot's branch
before the gates; flat dispatch; caps 4 executors, 8 agents, 1 heavy suite;
registry writes, TODO, CHANGELOG and public docs after the merge; one local
state file written by the orchestrator only.

## P1. Workflow per lot

LOTS gains a `workflow` column: `feat`, `ship-feature`, `bugfix`, `hotfix`
(develop based). The workflow's own scope rules choose it and may change it
mid-run (feat STEP 0, hotfix STEP 1). A production hotfix off main is never a
lot. guardrails and a11y: on the user's word, one at a time. Nothing else is a
lot.

The main loop loads the live skill with the Skill tool, the lot's request as
argument, and runs its steps in order for that lot. A lot is one skill run:
its advisor calls, caps and gates count per lot. When a lot waits for an agent
or the user, the main loop goes on with the next step of another lot.

## P2. What differs in a lot (the whole list, in SKILL.md, nothing else)

1. Place. Steps before the branch step only read, in the main checkout on
   develop. Contract, spec and plan files are written in the main checkout
   under `.claude/tasks/{contracts,plans}/` (never `docs/superpowers`), given
   to agents by absolute path. The branch step is run by the first executor in
   its own isolated worktree (`gitflow.sh start <type> <slug> --at <START>`),
   never in the main checkout. Every later command of the workflow that touches
   files or the branch runs in the lot's worktree.
2. Dispatch. The workflow's own brief, unchanged, plus the lot block
   (`references/lot-brief.md`): LOT, ROOT, START, BRANCH, isolation, commit
   rule, runtime (ports, temp data), READ list. Reviewers: plus `AT: <commit>`,
   `isolation: "worktree"`, diff `develop...<commit>`.
   A fix round is a fresh executor, as the workflows say: free the previous
   worktree with `gitflow.sh worktree-remove`, then the new isolated agent
   switches to the branch.
3. Commit before the gates. The workflow's commit step then becomes a check of
   the message; bugfix's "Commit now?" is asked at its place, as "keep this
   fix?"; hotfix's revert is the lot `dropped`, its branch kept, then /bugfix.
4. Once for all lots: ship-feature STEP 0, 0b, 0c.
5. After the merge: CAPITALIZE writes (scan, proposal and approval stay in the
   lot), DOC SYNC (one run per merged series), TODO, CHANGELOG.
6. FINISH: assembly test, one go on the exact list, `finish` one by one.
Any other step runs as written. A step that cannot run makes the lot
`blocked`, never skipped.

## P3. The ledger

State file section `## STEPS`, one line per lot and step:
`- <lot> <step id>: done|skipped|central <proof>`. Proof: a path, a commit, a
verdict line, the user's answer; for skipped, the workflow's own rule that
allows it.
`orchestration.sh steps <workflow>` prints `<id><TAB><title>` for each
`## STEP <id>` heading of `<config>/skills/<workflow>/SKILL.md` (fenced code
ignored); rc 3 unknown workflow, rc 4 no STEP heading. With `<lot>`: adds the
mark and the proof found in the state file, `-` when missing; rc 2 when one is
missing.
`check`: lot `ready` with a missing step → `MISSING_STEP <lot> <id> <title>`;
a step line with no proof counts as missing; no `workflow` column or an
unknown one → `NO_WORKFLOW <lot>`.

## P4. Relay from a running workflow

ship-feature STEP 4 and init-project STEP 8 gain one paragraph: only when the
user asks to parallelise, after the plan is approved, independent task groups
go to /orchestrate with the contract and the plan. Steps already done are
marked `done <contract>` in each lot's ledger, never replayed. Each group is a
`ship-feature` lot starting at STEP 4 with its own contract (a subset of the
criteria). The whole contract is checked again on the assembly (GATE 0 and a
verifier) before the merge question; the lots are proposed together. A run that
is itself a lot never relays.

## P5. Integration and resume fixes

- One command: `git checkout -q <branch> && bash ~/.claude/lib/gitflow.sh
  finish`. The prompt covers both: declined, the checkout never left develop.
  After any failure: no merge in progress → `git checkout develop`. Entries
  are written only with the main checkout on develop. resume.md says the same
  for a crash in the middle of a series (`check` prints MAIN).
- New lot state `paused`; `pause` sets it on each stopped lot. `check` prints
  `HELD <lot>` for a lot running or fixing whose worktree carries the
  orchestrator's own lock: nothing proves an agent works there.
- The state file is written (`running`, START) before the dispatch.
- Rows for: an agent waiting on a permission, a file an agent cannot read, a
  renamed branch, a declined permission.

## P6. Shared Git state

`hooks/worktree-guard.sh`, PreToolUse Bash|Monitor: when the command's folder
is inside `.claude/worktrees/`, refuse `git stash` (list, show, create stay),
`git worktree remove|move|prune|lock|unlock|repair`, `git branch` with a
force, delete, move or copy option, `git update-ref`, `git checkout -B`,
`git switch -C`, `git config` writes to the shared file, `git gc|prune`.
Elsewhere silent. bugfixer's negative control uses copies, never the stash.

## P7. Matrix

`docs/ORCHESTRATE-MATRIX.md`: one table per lot workflow, one row per STEP of
the live SKILL.md (kept, once, central, adapted), one table for the others.
A suite compares the rows with `orchestration.sh steps`.

## P8. Removed

`references/brief-executor.md` method parts, `references/brief-review.md`
table, the challenge rule of `plan`, the per-lot contract step of `plan`.

## Tests

Script suites per item; then real sessions on throwaway repos: classic and lot
runs of the same request for feat, bugfix, ship-feature; mixed lots; interview;
review defect; pending validation; kill mid-workflow; pause and resume; two
bugfix lots at once; declined finish; refused permission.
