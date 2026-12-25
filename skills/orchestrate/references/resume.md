# Resume

Git is the truth, the state file is a memory, an agent's last words are a
claim. A lot that was `running` is never assumed finished. Look into a worktree
with `git -C <worktree> …` and the Read tool, never with a `cd`: the session
would stay there.

1. `orchestration.sh preflight`, then `claim`. Held by another live session →
   stop: say which one, offer `status` only. Never start a second one.
2. `orchestration.sh check`. The main checkout first:
   - `IN_OPERATION MAIN`: a merge is open → show it, abort nothing.
   - `next: merge series …` in the state file: a session died in the middle of
     one. On a branch of that series with no changed file → `git checkout
     develop`. Compare develop with the recorded commit, mark what is merged
     `integrated`, then `integrate.md` from step 6 for those; the others need a
     new go.
   - `MAIN … on <branch>` in any other case: the user works there → show it, move
     nothing, ask.
   - `MAIN … changed file(s)`: the user's own work → show the files, touch
     nothing, ask before a merge series.
3. `git fetch -q origin` when there is a remote, `check` again, `worktrees`.
4. For each lot not integrated, settle: branch, tip here and on origin,
   unsaved files, checks that name the current tip, ledger, decisions already
   given, what changed on develop in its files.
5. Is the old agent still working? A `live` lock or a row in ListAgents → leave
   the lot alone. NO_LOCK, or HELD (your own lock proves nothing), and nothing
   listed → it has stopped.
6. Take the work back:

| What Git shows | Do |
|---|---|
| unsaved files | `orchestration.sh snapshot <worktree> <lot>` first, look at what it holds (a secret, real data → tell the user), then `orchestration.sh hold <worktree> <lot>` and an agent by path (`lot-brief.md`). Never an automatic commit. `incomplete` → the files it names exist only there |
| clean and pushed | the worktree freed, then a fresh isolated agent on the branch |
| merge or rebase in progress | show it to the user, abort nothing |
| OFF_BRANCH, commits the branch does not contain | only that HEAD holds them: write its full commit id in the state file first, then `git -C <worktree> switch <branch>` and `( cd <worktree> && git merge --ff-only <id> )`, which prompts the user. Not a fast-forward → show them and ask. The lot's checks run again |
| branch, no worktree | a fresh isolated agent on the branch |
| STARTED: the state file is behind | record the branch and its tip, then as above |
| no branch, commit in develop | `integrated` |
| no branch, commit in another one (`git branch --contains <commit>`) | it was renamed: ask, then record the new name |
| no branch, commit nowhere | origin, then `git reflog`; tell the user, recreate nothing silently |
| committed work not pushed | say why the push failed before going on |

7. Each lot restarts in its workflow at the first step whose ledger line is
   missing or `open`. Read `~/.claude/skills/<workflow>/SKILL.md` for that step;
   `open` tells what was in flight and which round. A verdict that did not come
   back is dispatched again, on the current tip; a round already used still
   counts.
8. Update the state file (`status: active` again), show the status table and what is taken up again.
   "Reprends" is the go for that. Questions already answered are not asked
   again; open ones are asked together.
