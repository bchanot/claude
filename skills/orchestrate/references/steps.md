# Steps that differ in a lot

Read by you and by `orchestration.sh steps`. A step that is not here runs as
its workflow writes it. Nothing here restates a step: only what changes.

- `once`: done once for all the lots of the batch, the proof is shared.
- `central`: what it prepares stays in the lot, what it writes waits for the
  merge. Its ledger line is `central` until then, `done` after.
- `adapted`: runs in the lot, with the change named here.

| Step | In a lot | What changes |
|---|---|---|
| feat/2 | adapted | the executor starts the branch in its worktree (`lot-brief.md`) |
| feat/3 | adapted | contract dry run first, in the START worktree; prompt of the step plus the lot block |
| feat/4 | adapted | the commit exists already: gates on that commit (`lot-brief.md` § Gates) |
| feat/5 | adapted | committed by the executor with your message; diff stat, advisor call and summary as written |
| feat/6 | central | one doc sync for the merged series |
| feat/7 | central | scan, proposal and approval in the lot; written after the merge |
| bugfix/2 | adapted | tests and reproductions run in the START worktree |
| bugfix/3 | adapted | write the commit message here and show it with the diagnosis: it cannot be edited once pushed |
| bugfix/4 | adapted | as feat/2 |
| bugfix/5 | adapted | as feat/3 |
| bugfix/6 | adapted | as feat/4 and feat/5; "Commit now?" becomes "keep this fix?" after the gates: yes, or drop (lot `dropped`, branch kept) |
| bugfix/7 | central | as feat/6 |
| bugfix/8 | central | as feat/7 |
| hotfix/2 | adapted | as feat/2; START is the snapshot, a dirty main checkout does not matter |
| hotfix/3 | adapted | as feat/3; no edit is reverted, see hotfix/4 |
| hotfix/4 | adapted | the smoke line and the security gate judge the commit; a red one drops the lot instead of reverting, then a new `bugfix` lot |
| hotfix/5 | central | as feat/6 |
| hotfix/6 | central | as feat/7 |
| ship-feature/0 | once | one plugin check for the batch |
| ship-feature/0b | once | one context check for the batch |
| ship-feature/0c | once | one cache; its absolute path goes in every READ |
| ship-feature/1 | adapted | one question per lot and per message; the spec goes under `.claude/tasks/plans/`, uncommitted |
| ship-feature/2 | adapted | the plan goes under `.claude/tasks/plans/`, uncommitted |
| ship-feature/4 | adapted | as feat/2 and feat/3; per-task loop: `lot-brief.md` § Several agents in turn |
| ship-feature/5 | adapted | as feat/4 |
| ship-feature/6 | adapted | the reviewer gets `AT:` and its own worktree |
| ship-feature/7 | central | as feat/7 |
| ship-feature/8 | central | as feat/6 |
| ship-feature/9 | central | diff stat and advisor call as written; the merge follows `integrate.md` |
| init-project/8 | adapted | only shared out (SKILL.md § Parts), after its own gate #2 |
| init-project/9 | adapted | as feat/4 |
| init-project/10 | adapted | as ship-feature/6 |
| init-project/10b | central | as feat/7 |
| init-project/10c | central | as feat/6 |
| init-project/11 | central | as ship-feature/9 |
