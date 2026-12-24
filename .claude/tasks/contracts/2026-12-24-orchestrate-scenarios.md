# Scenarios run for /orchestrate (criterion 11)

Fresh headless sessions (`claude -p`, 2.1.357, Opus main loop, real sub-agents)
on throwaway Node repos with a local bare origin, 2026-12-24. The skill and the
four agents were copied into each repo, their lib paths pointed at this branch.
Git state was read after each run. No session ran a `finish`; develop moved in
none of them. Transcripts: session scratchpad `scen/<lab>/*.jsonl` (temporary).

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
