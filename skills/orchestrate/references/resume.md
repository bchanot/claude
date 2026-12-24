# Resume

Git is the truth, the state file is a memory, an agent's last words are a
claim. A lot that was `running` is never assumed finished.

1. `orchestration.sh preflight`, then `claim`. Held by another live session →
   stop: say which one, offer `status` only. Never start a second one.
2. `git fetch -q origin` when there is a remote, then `orchestration.sh check`
   and `orchestration.sh worktrees`.
3. For each lot not integrated, settle: branch, tip here and on origin,
   unsaved files, checks that name the current tip, decisions already given,
   what changed on develop in its files.
4. Is the old agent still working? A `live` lock or a row in ListAgents → leave
   the lot alone. NO_LOCK and nothing listed → it has stopped.
5. Take the work back:

| What Git shows | Do |
|---|---|
| same session, agent stopped | SendMessage to its id: it keeps its worktree |
| unsaved files | `orchestration.sh snapshot <worktree> <lot>` first, look at what it holds (a secret, real data → tell the user), then `orchestration.sh hold <worktree> <lot>` and a new agent on that worktree (`brief-executor.md`, last variant). Never an automatic commit |
| clean and pushed | `gitflow.sh worktree-remove`, then a new isolated agent on the branch |
| merge or rebase in progress | show it to the user, abort nothing |
| branch, no worktree | a new isolated agent on the branch |
| no branch, commit in develop | `integrated` |
| no branch, commit nowhere in develop | origin, then `git reflog`; tell the user, recreate nothing silently |
| committed work not pushed | say why the push failed before going on |

6. Update the state file, show the status table and what is taken up again.
   "Reprends" is the go for that. Questions already answered are not asked
   again; open ones are asked together.
