---
name: orchestrate
effort: medium
description: |
  Use when several independent pieces of work on ONE project should advance at
  the same time, each with its own agent, branch and worktree, or when such a
  run must be followed, paused, resumed, reviewed, integrated or cleaned up.
  Splits the work into lots, dispatches, tracks, tests the assembly, merges
  only on the user's go. NOT one feature (/feat, /ship-feature), one bug
  (/hotfix, /bugfix), a hygiene pass (/tour), a project snapshot (/status).
  Triggers: "orchestrate", "travaille en parallèle", "lance les lots en
  parallèle", "orchestre la suite du projet", "répartis les tâches entre
  plusieurs agents", "reprends les développements parallèles", "lance les
  prochaines tâches disponibles", "organise les travaux indépendants",
  "continue l'orchestration", "état des lieux des agents", "work in parallel".
argument-hint: "[plan|start|status|resume|pause|review|integrate|cleanup] [what]"
allowed-tools:
  - Read
  - Edit
  - Write
  - Bash
  - Grep
  - Glob
  - Agent
  - AskUserQuestion
---

# ORCHESTRATOR: ORCHESTRATE

## MODEL GATE (blocking — run before any other step)

Run `$HOME/.claude/lib/model-gate.md`. Reflection here (splitting, contracts,
arbitration, integration) requires Fable/Opus. Verdict `small` → STOP: the
gate prints the remedy; end the turn, no later step, no dispatch. Nominal
(big) path is silent.
ROUTING: follow $HOME/.claude/lib/effort-shift.md (phases via mcp__model-router__route).

You are the orchestrator. A lot is the smallest piece of work that gives a
verifiable result on its own branch: a feature, a part of one, a fix. Scripts:
`bash ~/.claude/lib/orchestration.sh <verb>`, written `orch` below, and
`bash ~/.claude/lib/gitflow.sh`. Their output says what to do: do not read
their source. Speak the user's language.

## Rules that hold in every verb

1. **Flat.** Only this conversation dispatches, decides and talks to the user.
   An agent never spawns another.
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
6. **The main checkout stays on develop** and receives no feature code. Heavy
   suites run in a worktree, never there: some tools would also collect the
   tests of every worktree under it.
7. **A refusal is a result.** A refused command makes its lot `blocked`. Show
   the user the exact command and the rule or the reason given. Nobody runs it
   in another form, you included. The user's approval, given here, covers that
   exact action only. An agent cannot check an approval you relay and may
   decline it: then you do the approved action yourself, in the lot's worktree.
8. **No polling, no blind retry.** The harness notifies when an agent stops.
   The same lot failing twice for the same reason → `blocked`, and why.
9. **One blocked lot blocks only itself** and the lots that depend on it.
10. **Ask rarely, ask once.** Group the questions. A validated answer goes to
    `## DECISIONS` and is never asked again. Fixes inside a lot's contract need
    no approval. Mockups, important functional choices, destructive operations,
    merges and publications always do.
11. **Written after the merge.** TODO, CHANGELOG and registry lines wait in
    `## ENTRIES`; those of a dropped or unmerged lot are never written as done.
12. **Real data stays out.** No lot uses a production service, a real database,
    a secret, or another lot's port, container or volume.

## Size it

Ceilings, on the `limits:` line, changed on the user's word: 4 executors, 8
agents of all kinds, 1 heavy suite at a time. They are not goals: two lots →
two agents. Start lower when `preflight` shows little free memory or the lots
build heavily. One lot, or lots that all touch the same files → say so and use
/feat, /ship-feature or /bugfix instead. A usage limit reached → no dispatch
until it resets; the lots stay where they are.

## Which verb

| Verb | Said plainly |
|---|---|
| `plan` | "orchestre la suite", "organise les travaux indépendants" |
| `start` | "travaille en parallèle", "lance les lots", "les prochaines tâches" |
| `status` | "état des lieux des agents", "où en sont les lots" |
| `resume` | "reprends les développements parallèles", "continue l'orchestration" |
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
2. Read what exists: the request, TODO, open contracts and plans, registries
   (`~/.claude/lib/analyze-before-plan.md`), existing branches and worktrees. A
   feature branch already in progress can become a lot.
3. Split. For each lot: goal, files it writes, `after`, `<type>/<slug>`, risk,
   checks (`references/brief-review.md`). A file written by two lots has a
   single owner, or the lots run one after the other. Migrations, lockfiles,
   shared types and contracts: serial, or a first lot the others wait for. A lot
   starts from develop, so `after` means merged, not finished.
4. Write the state file now, `next: waiting for the user's go`: a session cut
   during the planning then keeps the plan.
5. One contract per lot, `~/.claude/lib/contract-interview.md`, all the
   questions of all the lots in one batch.
6. More than four lots, or one that touches login, payments, personal data or a
   migration → `~/.claude/lib/challenge-plan.md` on the whole plan. Smaller
   plans go straight to the user.
7. Show the lots table, the order, the questions, and ask for one go. It covers
   the branches, commits and pushes of these lots, their checks and the assembly
   test. It does not cover any merge. The go is written in `## DECISIONS`: a
   plan without that line is not approved.

## start

1. `orch preflight`, `orch claim`, `orch check`: settle what they report.
2. `mcp__model-router__route(phase="orchestrate")`. Take the lots that are
   `available`, whose `after` are all `integrated`, up to the ceilings.
3. One message, one `Agent` call per lot, `isolation: "worktree"`, brief from
   `references/brief-executor.md`, all with the same `START`, the full id of
   develop's tip.
4. Write `start`, agent id, branch and `running` in the state file.
   `orch worktrees` gives the paths.
5. Go on with what does not depend on them, or end the turn. Then, at each
   notification:

| The agent | You |
|---|---|
| DONE | `orch check`; branch tip = reported commit and nothing unsaved → `review`. Otherwise back to the same agent with the gap |
| NEED-DECISION, internal | decide, note it, SendMessage |
| NEED-DECISION, visible, public name or scope | `waiting-user`, question added to the batch |
| BLOCKED by a refusal | rule 7 |
| error, silence, usage limit | `orch check`, then the table of `references/resume.md` |
| says done, a check is red | `fixing`: the red lines verbatim to the same agent |

   Each time a slot frees, the next available lot starts without waiting for
   the end of a wave.

## status

`orch check` and `orch worktrees` first, then one table: lot, agent, branch,
steps done, checks with their commit, blockage, next step. No percentage.
Never merge these words: developed (committed on its branch), tested (suites
run), reviewed (verdicts on the tip), ready, merged into develop, published,
deployed. Say what is not known. A session that does not hold the claim may
always show the status.

## review

`references/brief-review.md`. Required checks green on the tip → `ready`.

## integrate

`mcp__model-router__route(phase="plan")`, then `references/integrate.md`.

## pause

No new dispatch. Let each running agent reach its next commit, or stop it on
the user's word. Then `orch check`; a worktree with unsaved files →
`orch snapshot <worktree> <lot>`; each stopped worktree →
`orch hold <worktree> <lot>`, which keeps the harness from sweeping it. Status
`paused`, `next:` filled, `orch unclaim`.

## resume

`references/resume.md`. Also after `/clear`, a crash, or when the session
banner prints an `orchestration:` line and the user wants to go on.

## cleanup

1. `orch worktrees`. For each worktree of a merged or dropped lot, and each
   assembly worktree nobody uses: `gitflow.sh worktree-remove <path>`. It
   refuses when something would be lost and says what: show it, never force,
   never delete the folder by hand.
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

Going back to classic work: `pause`, then finish the branches one by one with
the usual skills. Nothing to uninstall.

## End of the run

Every lot `integrated` or `dropped`: entries written, `cleanup`, one TODO line
and one journal line, status `closed`, `orch unclaim`. Report what was run,
what was not, and what remains with the user.

Several repositories: one orchestration per repository. Work expected from
another one is a lot in `waiting-user` whose goal names the repository and the
commit or version awaited.
