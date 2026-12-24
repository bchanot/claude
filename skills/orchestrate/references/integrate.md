# Integrate

Only lots in state `ready`, whose checks name the current tip.

1. **Order**: a lot after the lots it depends on; then the smallest overlap
   first.
2. **Assemble**: `sha=$(bash ~/.claude/lib/gitflow.sh assemble <branch>...)`
   gives the commit `finish` would produce, without touching a branch, a
   worktree or the remote. rc 4 names the lot and the files in conflict:
   integrate the lots before it, then send that lot's executor back with
   develop to bring into its branch (that `git merge develop` prompts the
   user: a protection that stays). Both sides of a conflict are kept or the
   user decides; a lot never wins by erasing the other.
3. **Test the assembly** in its own worktree, one heavy suite at a time:
   `git worktree add --detach <ROOT>/.claude/worktrees/assembly <sha>`, install
   the dependencies, full suite, then
   `bash ~/.claude/lib/floor-guard.sh develop`. Own ports and temp data. Two
   lots that pass alone and fail together: name the pair, state `fixing` for
   the one whose contract is broken, reassemble without it.
4. **Ask once**: the table, what the assembly ran and its result, the exact
   list of branches to merge, and what `develop` is now (rollback point). The go covers this list only. Each `finish` still
   prompts.
5. **Merge**, by the orchestrator, one lot at a time, in the main checkout:
   commit `.claude/tasks` if it changed (`~/.claude/lib/memory-commit.sh`), free
   the branch with `git -C <worktree> switch --detach`, `git checkout <branch>`,
   `bash ~/.claude/lib/gitflow.sh finish`. A refusal at any step stops the
   series; the lots already merged stay merged and are recorded so. The worktree
   is removed after the merge, never before: a file it still holds then blocks
   its cleanup only.
6. **Prove it**: `git diff --quiet <sha> develop -- . ':(exclude).claude'`. Same
   content → the assembly's result holds. Any difference → rerun the full suite
   on develop in a fresh detached worktree. Then
   `bash ~/.claude/lib/floor-guard.sh <develop before the series>` there.
   Red after the merge → a `bugfix` lot first, no new lot integrated until it is
   green; no revert without the user.
7. **Write the entries** of the merged lots only: TODO and registries
   (`~/.claude/lib/capitalize-commit.md`), CHANGELOG and docs on one
   `chore/<batch>-docs` branch included in step 4's list.
8. `gitflow.sh worktree-remove` on the assembly worktree and on those of the
   merged lots; what it keeps is shown to the user. Then start the lots that
   were waiting.

Say merged, published and deployed apart: `finish` merges into develop and
pushes it, nothing more.
