# Integrate

Only lots in state `ready` on which `orchestration.sh check` is silent, or says
`BASE_MOVED` alone: step 2 tells whether that overlap conflicts. With `CONFLICT`
the lot first gets the fresh executor of step 2. A part is never integrated
alone: its parent is. During a series no agent is dispatched and no gate runs:
the main checkout changes branch.

1. **Order**: a lot after the lots it depends on; then the smallest overlap
   first.
2. **Assemble**: `sha=$(bash ~/.claude/lib/gitflow.sh assemble <branch>...)`
   gives the commit `finish` would produce, without touching a branch, a
   worktree or the remote. rc 4 names the lot and the files in conflict:
   integrate the lots before it, then a fresh executor of that lot brings
   develop into its branch (the one merge an executor may run; that `git
   merge develop` prompts the user: a protection that stays). Both sides of a
   conflict are kept or the user decides; a lot never wins by erasing the
   other.
3. **Test the assembly** in its own worktree, one heavy suite at a time:
   `git worktree add --detach <ROOT>/.claude/worktrees/assembly <sha>` (already
   there → `git -C <it> switch --detach <sha>`), install the dependencies, full
   suite, then `bash ~/.claude/lib/floor-guard.sh develop`. Own ports and temp
   data. Two lots that pass alone and fail together: name the pair, state
   `fixing` for the one whose contract is broken, reassemble without it.
4. **Ask once**: the table, what the assembly ran and its result, the exact
   list of branches to merge, each commit message, the `Advisor:` line of each
   lot whose workflow gives one, and what `develop` is now (rollback point). The
   go covers this list only. Each `finish` still prompts.
5. **Merge**, by you, one lot at a time, in the main checkout. First, in the
   state file, `next: merge series <branches>, develop was <sha>, assembled
   <sha>`: a session that dies on the way is then understood; the line goes when
   step 6 is proven, or at once when the series stops before any merge. Then
   commit `.claude/tasks` if it changed (`~/.claude/lib/memory-commit.sh`), free
   the branch with `git -C <worktree> switch --detach`, then one command, so
   that a refusal leaves the checkout on develop:
   `git checkout -q <branch> && bash ~/.claude/lib/gitflow.sh finish`.
   | It ends with | Do |
   |---|---|
   | merged | state `integrated`, next lot |
   | refused by the user | the series stops; `git -C <worktree> switch <branch>`; the lot stays `ready` |
   | failed, no merge open | `git checkout develop`, `git -C <worktree> switch <branch>`, show the message, the series stops |
   | conflict, merge open | the series stops, show the files, abort nothing: the user decides |

   The lots already merged stay merged and are recorded so. A worktree is
   removed after the merge, never before.
6. **Prove it**, main checkout on develop: `git diff --quiet <sha> develop -- .
   ':(exclude).claude'`. Same content → the assembly's result holds. Any
   difference → full suite on develop in a fresh detached worktree. Then
   `bash ~/.claude/lib/floor-guard.sh <develop before the series>` there. Red
   after the merge → a `bugfix` lot first, no new lot integrated until it is
   green; no revert without the user.
7. **Write the entries** of the merged lots only, never on another branch than
   develop: registries and TODO (`~/.claude/lib/capitalize-commit.md`, one
   commit for the series). The `central` steps become `done` with that commit.
8. **Docs and CHANGELOG**, once for the series: the doc sync step of the
   workflows over all the files of the merged lots. Nothing to change → `done
   none`. Otherwise its patch runs on `chore/<batch>-docs`, by an isolated
   agent with the lot block; that branch gets its own go, alone or with the next
   series.
9. `gitflow.sh worktree-remove` on the worktrees of the merged lots and on the
   assembly; what it keeps is shown to the user. Then start the lots that were
   waiting.

Say merged, published and deployed apart: `finish` merges into develop and
pushes it, nothing more.
