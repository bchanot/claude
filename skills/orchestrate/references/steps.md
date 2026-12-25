# Steps that differ in a lot

Read by you and by `orchestration.sh steps`. A step that is not here runs as
its workflow writes it. Nothing here restates a step: only what changes.

- `once`: done once for all the lots of the batch, the proof is shared.
- `central`: what it prepares stays in the lot, what it writes waits for the
  merge. Its ledger line is `central` until then, `done` after.
- `adapted`: runs in the lot, with the change named here.

The first cell is the step id, then the first words of its live title: a number
alone would pass to whatever step is renumbered onto it. When the title no
longer starts with them, the step is printed `moved`: the workflow changed
here, so read the step in the live SKILL.md, run it as written, and tell the
user that its row needs a look. Its ledger line is `done` or `skipped`.

| Step | In a lot | What changes |
|---|---|---|
| feat/2 BRANCH | adapted | the executor starts the branch in its worktree (`lot-brief.md`) |
| feat/3 DISPATCH | adapted | contract dry run first, in the START worktree; prompt of the step plus the lot block |
| feat/4 VERIFY | adapted | the commit exists already: gates on that commit (`lot-brief.md` § Gates) |
| feat/5 COMMIT | adapted | committed by the executor with your message; diff stat, advisor call and summary as written |
| feat/6 DOC SYNC | central | one doc sync for the merged series |
| feat/7 CAPITALIZE | central | scan, proposal and approval in the lot; written after the merge |
| bugfix/2 INVESTIGATE | adapted | tests and reproductions run in the START worktree |
| bugfix/3 DIAGNOSE | adapted | write the commit message here and show it with the diagnosis: it cannot be edited once pushed |
| bugfix/4 BRANCH | adapted | as feat/2 |
| bugfix/5 DISPATCH | adapted | as feat/3 |
| bugfix/6 VERIFY | adapted | as feat/4 and feat/5; "Commit now?" becomes "keep this fix?" after the gates: yes, or drop (lot `dropped`, branch kept) |
| bugfix/7 DOC SYNC | central | as feat/6 |
| bugfix/8 CAPITALIZE | central | as feat/7 |
| hotfix/2 PRE-FLIGHT | adapted | as feat/2; START is the snapshot, a dirty main checkout does not matter |
| hotfix/3 DISPATCH | adapted | as feat/3; no edit is reverted, see hotfix/4 |
| hotfix/4 VERIFY | adapted | the smoke line and the security gate judge the commit; a red one drops the lot instead of reverting, then a new `bugfix` lot |
| hotfix/5 DOC SYNC | central | as feat/6 |
| hotfix/6 CAPITALIZE | central | as feat/7 |
| ship-feature/0 PLUGIN CHECK | once | one plugin check for the batch |
| ship-feature/0b PROJECT CONTEXT | once | one context check for the batch |
| ship-feature/0c CTX7 | once | one cache; its absolute path goes in every READ |
| ship-feature/1 BRAINSTORM | adapted | one question per lot and per message; the spec goes under `.claude/tasks/plans/`, uncommitted |
| ship-feature/2 PLAN | adapted | the plan goes under `.claude/tasks/plans/`, uncommitted |
| ship-feature/4 IMPLEMENT | adapted | as feat/2 and feat/3; per-task loop: `lot-brief.md` § Several agents in turn |
| ship-feature/5 VERIFY | adapted | as feat/4 |
| ship-feature/6 CODE REVIEW | adapted | the reviewer gets `AT:` and its own worktree |
| ship-feature/7 CAPITALIZE | central | as feat/7 |
| ship-feature/8 DOC SYNC | central | as feat/6 |
| ship-feature/9 FINISH | central | diff stat and advisor call as written; the merge follows `integrate.md` |
| init-project/8 IMPLEMENT | adapted | only shared out (SKILL.md § Parts), after its own gate #2 |
| init-project/9 VERIFY | adapted | as feat/4 |
| init-project/10 CODE REVIEW | adapted | as ship-feature/6 |
| init-project/10b CAPITALIZE | central | as feat/7 |
| init-project/10c DOC SYNC | central | as feat/6 |
| init-project/11 FINISH | central | as ship-feature/9 |
