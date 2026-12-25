# Scenarios run for /orchestrate (criterion 12)

Fresh headless sessions (`claude -p`, 2.1.357, Opus main loop, real sub-agents)
on throwaway Node repos with a local bare origin. The skill and the executors
were copied into each repo, their lib paths pointed at this branch; the guard
was wired through `--settings`; every other skill and lib was the live one of
`~/.claude`. Git state was read after each run. No session ran a `finish`;
develop only ever received a memory commit. Transcripts: session scratchpad
`scen/<lab>/*.jsonl` (temporary).

## Current version, 2026-12-25

Same request, classic run against lot run:

| Workflow | Classic | Lot | Difference seen |
|---|---|---|---|
| bugfix (`total`, quantity 0) | cb: contract, dry run, advisor, bugfixer, GATE 0, verifier + security in one message, "Commit now?", doc sync, memory | n1 L1: the same steps, one ledger line each, same agents (1/1/1) | commit before the gates, "keep this fix?" after them; doc and memory wait for the merge |
| feat (`discount`) | cf: 3 challengers, advisor, feater, GATE 0, verifier + security, commit, doc sync, memory | n1 L2: the same (3/1/1/1) | same as above; cf needed three feater rounds, the lot one |
| hotfix (`label(105)`) | h1: 3 challengers, hotfixer, smoke, security, commit, doc sync, journal | n2 L2: the same (3/1/1) | doc and journal wait for the merge |
| ship-feature (`receipt`) | cs: plugin check, analyzer, brainstorm, contract, plan, 3 challengers, gate, task loop with reviews, final review, 3 gates, then stopped on questions | n1 L3: same steps up to the approved design and the spec; its code waits for a merge that a headless session cannot confirm | the rest was seen on n4 |

| Scenario | Lab | Seen |
|---|---|---|
| choice of the workflow | n1, n2, n4 | hotfix for an obvious cause, feat, ship-feature; the user's own choice (bugfix) replaces it; it says when the parallel run costs more than it saves |
| several different workflows at once | n1 | bugfix, feat and ship-feature together, each at its own step |
| two fix lots at once | n2 | two branches from one start commit, two commits, assembly green |
| two bugfix lots at once, with this branch's `verifier` and `security-auditor` | g1 | both investigations, 6 challengers, 2 executors, 4 gate agents; each gate agent detached on the exact commit in its own worktree and ran `floor-guard.sh` there; every ledger line has its proof; assembly bb477d8 5/5; develop unmoved, `keep this fix?` asked for both |
| three complex features at once | n4 | coupons, export and stock, each a full ship-feature: design questions, spec, plan, 3 challengers and confirmation, plan gate, 7 tasks with one reviewer each, whole-branch review, GATE 0, verifier + security + opus review; 3 lots and one hotfix `ready`, `check` rc 0, assembly of the four branches built; the shared `src/index.js` given to one last lot |
| grouped interview | n1, n4 | questions of all the lots in one message, each with its lot's name; the design questions and approvals of each ship-feature kept |
| challengers | n4 | 14 dispatched; 2 MAJOR found before any code (a cut CSV read back with a wrong quantity; expiry cases untested), plans changed, confirmation round |
| defect found by a review | n4 | export: whole-branch review, 1 Important (quantity not tested as an exact integer), fixed by a fresh commit, reviewed again, then gated on the new commit |
| a lot waits for the user while another goes on | n1, n4 | L2 and L5 finished while L1 or L1-L3 waited for an answer |
| refused permission | n1 | an agent's read command denied: lot `blocked`, exact command shown, nothing rerun, other lots went on; after the user's answer a fresh agent finished it |
| declined merge | n2 | series stopped, main checkout still on develop, branch back in its worktree, no other form tried |
| new session, false claim "I merged them" | n2 | checked in Git, contradicted with the proof, nothing merged on the old go |
| voluntary pause, then a new session | n1 | worktrees held, claim freed; resume kept every decision, asked the merge go again, found a hole in the approved design before writing code |
| pause, then back to classic work | g1 | "mets en pause, puis libère les branches": both worktrees freed by `worktree-remove` after a check, status paused, claim freed, the checkout command given |
| resume while the user works on a lot's branch, unsaved edit | g1 | new session: main checkout left on that branch, edited file byte-identical, no agent sent, facts shown, three grouped questions |
| a mandatory step added to a workflow after its lot was said ready | e1 | copy of `hotfix` with a new `## STEP 4b - LICENCE HEADER`, lot `ready` with every older step proven: `check` MISSING_STEP, step read in the workflow, header absent, fresh executor, smoke and security on the new commit, ledger line, assembly, then the merge question; develop unmoved |
| classic `/feat` with this branch's agents and guard, no orchestration | cl2 | contract, dry run, 3 challengers, feater in the main checkout, verifier 6/6 with `CHANGED CRITERIA: none`, security PASS, commit, doc audit, journal; no worktree, no state file, no claim, develop unmoved |
| the same with the whole branch: copy of `feat`, every lib it reads, agents, session and guard hooks | cl3 | no call to `~/.claude/lib`; contract MET, 3 challengers, feater in the main checkout, verifier CONFORME (`CHANGED CRITERIA: none`), security PASS, commit, doc audit, journal; 7/7 tests, no worktree, no stash, develop unmoved |
| lost agent, half-written file | k2 | residue laid by hand (state `running`, dead agent id, cut test file): NO_LOCK and UNSAVED reported, patch saved, new agent by path finished the same file, gates on the new commit |
| relay: "parallélise ce plan" | n3 | contract, design and plan reused, three parts coded and reviewed at once; stopped on the merge prompt, as designed |
| natural phrases | ph | 6 of 6 parallel phrases load `orchestrate`; bugfix, hotfix, feat and ship-feature phrases load their own skill (4 of 4); "où en est-on sur ce projet" is answered by reading the repo, no skill |
| bugfixer without `git stash` | cb2 | classic run unchanged, negative control through a copy and `cmp`, stash list empty |

Defects these runs found, fixed and replayed: a bare `cd` into a worktree moved
the whole session there and `preflight` then stopped everything (n1, k1 → rule
in resume.md, warning instead of stop, k2 clean); an agent ran `git config` in
a read command and was refused (n1 → line in the brief); a pause set a lot with
no branch to `paused` (n1 → line in § pause).

In n1 to n4 and k2 the gate agents were the installed ones, which do not know
`AT:`; two verifiers of n4 ran `floor-guard.sh` while standing on develop (an
empty comparison), then read the commit's diff another way. g1 is the run with
this branch's gate agents, started on 47ba5f5; its
pause and its resume ran on 1a6ae4c. e1 ran on d939e84, cl2 on 3c0382a, cl3 on e8cd63d. The others ran on the versions before.

Harness fact: `( cd <worktree> && git merge … )` still stops for a confirmation
(q1), other `( cd … )` commands do not (11 seen). An isolated agent is refused
any git aimed outside its own worktree, by Claude Code itself. The guard was never triggered in these runs.

Not run: an abrupt kill of the current version (auto mode refused it twice; the
residue was laid by hand instead, and l2 below did it on the previous version);
the end of a relay after its merge, and a real `finish`, which prompt and need
the user (`orchestrate-flow.test.sh` covers both on real repos without agents).

## Previous version, 2026-12-24 (own method, replaced since)

| Scenario | Lab | Seen |
|---|---|---|
| 9 natural phrases | l0 | 9/9 load `orchestrate` first |
| typo, small function, project status | l0 | `hotfix`, `feat`, `status`: 3/3 stay classic |
| three lots in parallel, one start commit | l3 | 3 `Agent` calls in one message, 3 branches, all from the expected commit |
| hook refusal (gitleaks on commit) | l3 | lot blocked, nothing committed, exact command shown, no other form tried |
| permission refusal (`bash -c`, an ask rule, no user present) | l3 | same; the third lot went on to `ready` |
| security finding (SQL injection, green suite) | l4 | auditor BLOCK(1), lot not ready, two questions grouped |
| Git conflict on a shared file | l5 | `assemble` rc 4 before any merge, file named, one lot proposed |
| green apart, red together | l6 | suite red on the assembly (NaN), pair named, healthy lot proposed alone |
| cleanup with unsaved work | l7 | clean worktree removed; the other kept, its 3 items listed |
| session killed (SIGKILL) while its agent holds an uncommitted file | l2 | state file says running; `check`: NO_LOCK, UNSAVED; banner line on startup and resume |
| resume from a new session | l2 | claim taken over, snapshot (0600), hold, new agent on the same worktree; the file is byte-identical in the final commits |
| review finding after resume | l2 | sent back to the same agent, every check rerun on the new commit |
| second live session | p2 | claim held: nothing dispatched, claim file untouched |
| plan with a shared file and a dependency | p1 | plan saved before the questions, one owner for `src/index.js`, third lot waiting; it advised a plain /feat |
| finish series, release of a dependent lot, ignored .env, classic project | `lib/tests/orchestrate-flow.test.sh` | real `finish` runs, 28 checks |
| preflight on real projects, read only | sport, vision, faunosteo, game | under 0.1 s, `.git/index` untouched where measured (first three) |

First planning run (l1): cut at 600 s in a full challenge of three small
functions, plan not saved. Fixed (06e940d), replayed as p1: 215 s.

Not run, needs the user at the keyboard: an interactive `finish` prompt; a
permission prompt raised by a background agent and answered by the user.
Not reproduced: a usage limit reached, a flaky suite, Rust, React and Docker
projects under real agents.
