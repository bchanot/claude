---
name: orchestrate
effort: medium
description: |
  Use when several independent pieces of work on ONE project should advance at
  the same time, or when such a run must be followed, paused, resumed,
  reviewed, integrated or cleaned up. A level above the workflows: each lot is
  one run of /feat, /bugfix, /hotfix or /ship-feature with all its steps, on
  its own branch and worktree; the assembly is tested, merges wait for the
  user's go. NOT one feature (/feat, /ship-feature), one bug (/hotfix,
  /bugfix), a hygiene pass (/tour), a project snapshot (/status).
  Triggers: "orchestrate", "travaille en parallèle", "lance les lots en
  parallèle", "parallélise ce plan", "orchestre la suite du projet",
  "répartis les tâches entre plusieurs agents", "reprends les développements
  parallèles", "reprends là où nous en étions", "lance les prochaines tâches
  disponibles", "organise les travaux indépendants", "continue
  l'orchestration", "état des lieux des agents", "work in parallel".
argument-hint: "[plan|start|status|resume|pause|review|integrate|cleanup] [what]"
allowed-tools:
  - Read
  - Edit
  - Write
  - Bash
  - Grep
  - Glob
  - Agent
  - Skill
  - AskUserQuestion
---

# ORCHESTRATOR: ORCHESTRATE

## MODEL GATE (blocking — run before any other step)

Run `$HOME/.claude/lib/model-gate.md`. Reflection here (splitting, contracts,
arbitration, integration) requires Fable/Opus. Verdict `small` → STOP: the
gate prints the remedy; end the turn, no later step, no dispatch. Nominal
(big) path is silent.
ROUTING: follow $HOME/.claude/lib/effort-shift.md (phases via mcp__model-router__route).

You run several existing workflows at once. A lot is one run of one workflow,
on its own branch. The workflow says how the work is done: its interview, plan,
challenge, contract, agents, gates and questions are its own, in its live
SKILL.md, and are not repeated here. This skill says which workflow, where,
in what order, and what is done together.

Scripts: `bash ~/.claude/lib/orchestration.sh <verb>`, written `orch` below,
and `bash ~/.claude/lib/gitflow.sh`. Their output says what to do: do not read
their source. Speak the user's language.

## Rules that hold in every verb

1. **Flat.** Only this conversation dispatches, decides, runs the workflows and
   talks to the user. An agent never spawns another, never runs a workflow, and
   a lot never calls /orchestrate.
2. **One orchestration per project.** `orch claim` before any dispatch. rc 3 =
   another live session holds it: no dispatch, say which one, offer `status`.
3. **One writer.** Only you write `.claude/tasks/orchestration.md`
   (`references/state-template.md`), after every event, before the next action.
   A crash then loses nothing.
4. **Facts, not claims.** An agent's "done" changes nothing by itself. A state
   moves on what Git shows and on a check run on the recorded commit; a new
   commit makes the earlier checks stale.
5. **develop belongs to the user.** No executor merges into it. `finish` runs
   here, only for the branches the user named in their go. Never deploy.
6. **The main checkout stays on develop** and receives no feature code; only a
   merge series leaves it, one command at a time (`integrate.md`). Whatever
   executes code runs in a worktree, never there: some tools would also collect
   the tests of every worktree under it. Your own shell never leaves the main
   checkout: `( cd <worktree> && … )` in parentheses, or `git -C <worktree>`. A
   bare `cd` into a worktree moves the whole session there. It happened
   (`preflight` warns): go on with absolute paths, nothing is lost; only the
   merge series needs a session opened at the root, say so with the go.
7. **A refusal is a result.** A refused command makes its lot `blocked`. Show
   the user the exact command and the rule or the reason given. Nobody runs it
   in another form, you included. The user's approval, given here, covers that
   exact action only, and never lifts a deny rule: such a command is theirs to
   run. An agent cannot check an approval you relay and may decline it: then
   you do the approved action yourself, in the lot's worktree.
8. **No polling, no blind retry.** The harness notifies when an agent stops.
   The same lot failing twice for the same reason → `blocked`, and why.
9. **One blocked lot blocks only itself** and the lots that depend on it.
10. **Ask rarely, ask once.** Group the questions of all the lots, each with its
    lot's name; an answer that names no lot while several wait is asked again.
    A validated answer goes to `## DECISIONS` and is never asked again. No
    question a workflow requires is dropped or answered for the user.
11. **Written after the merge.** TODO, CHANGELOG and registry lines wait in
    `## ENTRIES`; those of a dropped or unmerged lot are never written as done.
12. **Real data stays out.** No lot uses a production service, a real database,
    a secret, or another lot's port, container or volume.

## The workflow of a lot

| The work | Workflow |
|---|---|
| obvious fix, 1-2 files | `hotfix` |
| bug whose cause must be found | `bugfix` |
| small feature, 1-5 files | `feat` |
| feature that needs a design | `ship-feature` |

The workflow's own scope rules have the last word and may change it on the way.
Never a lot: a production hotfix off main (alone, first), `init-project` before
its second gate, `guardrails` and `a11y` (they scan and fix the whole project in
the main checkout), and everything that touches the whole repository, its memory
or its releases. Those run before or after, by themselves.

**Load** the workflow with the Skill tool, once per workflow, with the lot's
request as argument. It is that lot's run: its advisor calls, caps and gates
count per lot. After a compaction, or when the text of a step is no longer in
view, Read `~/.claude/skills/<workflow>/SKILL.md` again before the step.

**Run its steps in order**, lot by lot, with only the differences of
`references/steps.md` and the agents of `references/lot-brief.md`. A step the
workflow gained since is run as written, like any other. When a lot
waits for an agent or for the user, go on with the next step of another one. A
reflection step starts with `mcp__model-router__route`: phase `plan` for
ship-feature, `reflect` for the others, since the last dispatch lowered it.

**Keep the ledger**: one line per step in `## STEPS`, with the id and the whole
title that `orch steps <workflow>` prints: a proof belongs to a step, not to a
number that a later edit of the workflow may give to another one. `open` before
a dispatch (agent, commit, round), then `done` with its proof, `skipped` with
the workflow's rule that allows it, or `central`. A step that cannot run blocks
the lot; it is never skipped. In that list, `kept` is run as written, `moved`
too unless it writes outside the lot (`steps.md`); the user is told that its
row there needs a look.

After an edit of a workflow, a step that only changed number or title gets a
new ledger line with its old proof when its text asks for nothing more;
otherwise it is run. A step that now comes after the merge is `central` and
needs a row in `steps.md` with its whole title: `orch check` accepts a
`central` line only for a step whose exact title has a `central` row.

## Size it

Ceilings, on the `limits:` line, changed on the user's word: 4 executors, 8
agents of all kinds, 1 heavy suite at a time. They are not goals: as many
executors as there are lots free to run, fewer when `preflight` shows little
free memory, when the lots build heavily, or when the gain is not worth the
cost. One lot, lots that all touch the same files, or two or three small tasks
→ say that the workflows one after the other cost less.

The user asks for parallel work in so many words → speed first: every lot whose
`after` is met starts at once, up to the ceilings and to what the memory
allows, and a freed slot is filled right away. A cost remark is then one line
in the plan, never a question or a reason to run in series. Speed adds no
agent: a lot gets those its workflow asks for, no more.

A usage limit reached → no dispatch until it resets; the lots stay where they
are.

## Which verb

| Verb | Said plainly |
|---|---|
| `plan` | "orchestre la suite", "organise les travaux indépendants" |
| `start` | "travaille en parallèle", "lance les lots", "les prochaines tâches" |
| `status` | "état des lieux des agents", "où en sont les lots" |
| `resume` | "reprends là où nous en étions", "continue l'orchestration" |
| `pause` | "mets en pause", "arrête de lancer de nouveaux lots" |
| `review` | "vérifie le lot X" |
| `integrate` | "intègre les lots prêts" |
| `cleanup` | "nettoie les worktrees" |

No verb and no clear phrase: a state file that is active or paused → `status`,
then propose `resume`; none → `plan`. A request for new work while a state file
is active → add lots to it, never a second plan. `start` with no approved plan
→ `plan` first.

## plan

1. `mcp__model-router__route(phase="plan")`. `orch preflight`. A STOP line is
   settled first: when it touches the user's own work (a branch in progress, a
   dirty checkout), show the facts and ask, move nothing yourself. Then
   `orch claim`.
2. Read what exists: the request, TODO, open contracts and plans, existing
   branches and worktrees. A branch already in progress can become a lot.
3. Split. For each lot: workflow, goal, files it should write, `after`,
   `<type>/<slug>`. A file written by two lots has a single owner, or the lots
   run one after the other. Migrations, lockfiles, shared types: serial, or a
   first lot the others wait for. A lot starts from develop, so `after` means
   merged, not finished.
4. Write the state file now, `next: waiting for the user's go`: a session cut
   during the planning then keeps the plan.
5. Show the lots table with each workflow, the order, what stays serial and why,
   and the questions the requests already leave open. Ask for one go. It covers
   the branches, commits and pushes of these lots, their checks and the assembly
   test. It does not cover any merge, nor the approvals a workflow asks for on
   the way. The go is written in `## DECISIONS`: a plan without that line is not
   approved.

## start

1. `orch preflight`, `orch claim`, `orch check`: settle what they report.
2. Take the lots that are `available`, whose `after` are all `integrated`, up
   to the ceilings. Run each one's workflow (above), state `preparing` until its
   first dispatch. Reflection steps follow one another; the agents of several
   lots go out in one message.
3. `start` is the full id of develop's tip, taken once for the lot. Before a
   dispatch, in the state file: `running`, the ledger line `open`. Right after
   it: agent id and worktree (`orch worktrees` gives the paths).
4. Go on with what does not depend on them, or end the turn. At each
   notification, `orch check`, then:

| The agent | You |
|---|---|
| finished; branch tip = reported commit, nothing unsaved | the workflow's next step |
| finished, but Git shows otherwise | the gap is a failed report: what the workflow says for one |
| asks for a decision | what the workflow says; the user's part → `waiting-user`, question added to the batch |
| was refused a command | rule 7 |
| stands on a permission prompt | the user answers it where it shows: say which lot waits and for which command; approve nothing for them |
| cannot read a file | another allowed path or the text itself in the brief; never a secret |
| error, silence, usage limit | the table of `references/resume.md` |

   Each time a slot frees, the next available lot starts without waiting for
   the end of a wave.

A lot whose steps before the merge are all proven, with every verdict on its
tip, is `ready`: `orch check` says what is missing. Its worktree may wait for
days: `orch hold <worktree> <lot>`, so that the harness does not sweep it.

## Parts: one workflow's own tasks in parallel

On the user's word only ("parallélise ce plan"), after the plan gate of
ship-feature (STEP 3) or init-project (STEP 7). The run becomes a lot P, whose
earlier steps are `done` with their own proofs, never replayed. Only its
implement step is shared out. A spec or a plan it left uncommitted under
`docs/superpowers/` moves to `.claude/tasks/plans/`: the main checkout is clean
again.

1. Groups of tasks that share no file. One part per group: a lot whose workflow
   cell is `P/<step>`, branch `feature/<name>-<part>`, all with the same START,
   its own plan file holding only its tasks. P waits (`waiting-lot`).
2. Each part runs that step's per-task loop and nothing else, on one ledger
   line. Done → `ready`, and so until P is merged.
3. P's worktree: `git worktree add --detach <ROOT>/.claude/worktrees/<name>
   <START>`, then there `gitflow.sh start feature <name> --at <START>`: P is
   `running` from here. One command brings the parts in: `( cd <worktree> && git
   merge --no-ff -q <part> && git merge --no-ff -q <part> )`. It prompts the
   user, a protection that stays; never written another way. A conflict: both
   sides are kept or the user decides. P then ends the shared step as written,
   on that branch: the final whole-branch review (base START), given the
   deferred and parked findings of every part, and its fix wave.
4. P goes on with its next step on that branch, once for the whole: gates,
   review, capitalize, docs, one merge. No part is ever merged into develop
   alone. A fix is a commit on P's branch. After P's merge the parts are
   `integrated`: their worktrees go first (`gitflow.sh worktree-remove`), then
   their branches (`gitflow.sh delete`).

## status

`orch check` and `orch worktrees` first, then one table: lot, workflow, step,
agent, branch, checks with their commit, blockage, next step. No percentage.
Never merge these words: developed (committed on its branch), tested (suites
run), reviewed (verdicts on the tip), ready, merged into develop, published,
deployed. Say what is not known. A session that does not hold the claim may
always show the status.

## review

Run again, on the lot's tip, the gate steps of its workflow (`lot-brief.md` §
Gates). Everything green and `orch check` silent on the lot (`BASE_MOVED` alone
is information, the assembly decides) → `ready`. A
critical finding stops that lot and those that depend on it, nothing else. A
security finding goes to the user.

## integrate

`mcp__model-router__route(phase="plan")`, then `references/integrate.md`.

## pause

No new dispatch. Let each running agent reach its next commit, or stop it on
the user's word. Then `orch check`; a worktree with unsaved files →
`orch snapshot <worktree> <lot>`; each stopped worktree →
`orch hold <worktree> <lot>`, which keeps the harness from sweeping it. The
lots whose agent was stopped become `paused`, their ledger line stays `open`;
every other lot keeps its state. Status `paused`, `next:` filled,
`orch unclaim`.

## resume

`references/resume.md`. Also after `/clear`, a crash, or when the session
banner prints an `orchestration:` line and the user wants to go on.

## cleanup

1. `orch worktrees`. For each worktree of a merged or dropped lot, and each
   START or assembly worktree nobody uses: `gitflow.sh worktree-remove <path>`.
   It refuses when something would be lost or might be (`perhaps not
   rebuildable`: a file in a build folder that does not look like a product of
   the build), and says what: show it, never force, never delete the folder by
   hand. The data comes before the tidiness: a worktree kept for nothing costs
   some disk. The user looks at the named files, saves what counts, and removes
   the rest themselves; then the command goes through.
2. No agent running → each `worktree-agent-*` branch with no worktree (every
   reviewer leaves one) goes to `gitflow.sh delete <branch>`. It refuses an
   unmerged one: keep it and say so.
3. List the patches of merged lots under `<git common dir>/claude-orchestration/`
   and let the user decide.
4. A dropped lot keeps its branch. Deleting unmerged work is the user's call.

## Changing course

Add a lot, change an order, drop a lot: update the table, check the shared
files again, tell the user what moves. A running lot is not interrupted for a
reorder. Two lots that become incompatible: stop the later one, show the
conflict and one recommendation. develop moved under a lot: `orch check` names
the files that overlap; no overlap → nothing to do.

Going back to classic work: `pause`, then free each branch, which its worktree
still holds: `gitflow.sh worktree-remove <path>`, or `git -C <path> switch
--detach` when it keeps files. A worktree with unsaved work is settled first,
with the user. Then `git checkout <branch>` in the main checkout, one branch at
a time, and the usual skills. Nothing to uninstall.

## End of the run

Every lot `integrated` or `dropped`, `orch check` silent on them (a worktree of
the user's own may still show as UNKNOWN_WORKTREE): entries written,
`cleanup`, one TODO line and one journal line, status `closed`, `orch unclaim`.
Report what was run, what was not, and what remains with the user.

Several repositories: one orchestration per repository. Work expected from
another one is a lot in `waiting-user` whose goal names the repository and the
commit or version awaited.
