# Steps that differ in a lot

Read by you and by `orchestration.sh steps`. A step that is not here runs as
its workflow writes it. Nothing here restates a step: only what changes.

- `once`: done once for all the lots of the batch, the proof is shared.
- `central`: what it prepares stays in the lot, what it writes waits for the
  merge. Its ledger line is `central` until then, `done` after.
- `adapted`: runs in the lot, with the change named here.

The first cell is the step id, then its whole live title. A row applies only to
a step with exactly that title, whatever its number: a step that only changed
number keeps it. When two steps of a workflow carry the same title, the row
applies to none. A title may hold any character but a vertical bar.

A step printed `moved` takes no row, yet its id is in one or its title starts
like one: the workflow changed here. Read the step in the live SKILL.md. It
runs as written unless it writes to develop, the main checkout or the
registries: then the rules of SKILL.md come first. Tell the user that its row
needs a look. Its ledger line is `done` or `skipped`.

| Step | In a lot | What changes |
|---|---|---|
| feat/2 BRANCH | adapted | the executor starts the branch in its worktree (`lot-brief.md`) |
| feat/3 DISPATCH EXECUTOR | adapted | contract dry run first, in the START worktree; prompt of the step plus the lot block |
| feat/4 VERIFY + SECURE (fresh gates, bounded loops) | adapted | the commit exists already: gates on that commit (`lot-brief.md` § Gates) |
| feat/5 COMMIT | adapted | committed by the executor with your message; diff stat, advisor call and summary as written |
| feat/6 DOC SYNC (automatic) | central | one doc sync for the merged series |
| feat/7 CAPITALIZE (memory registries) | central | scan, proposal and approval in the lot; written after the merge |
| bugfix/2 INVESTIGATE | adapted | tests and reproductions run in the START worktree |
| bugfix/3 DIAGNOSE + PLAN | adapted | write the commit message here and show it with the diagnosis: it cannot be edited once pushed |
| bugfix/4 BRANCH | adapted | as feat BRANCH |
| bugfix/5 DISPATCH EXECUTOR | adapted | as feat DISPATCH |
| bugfix/6 VERIFY + SECURE + PRE-COMMIT GATE + COMMIT (main loop, LRN-083) | adapted | as feat VERIFY and feat COMMIT; "Commit now?" becomes "keep this fix?" after the gates: yes, or drop (lot `dropped`, branch kept) |
| bugfix/7 DOC SYNC (automatic) | central | as feat DOC SYNC |
| bugfix/8 CAPITALIZE (memory registries) | central | as feat CAPITALIZE |
| hotfix/2 PRE-FLIGHT | adapted | as feat BRANCH; START is the snapshot, a dirty main checkout does not matter |
| hotfix/3 DISPATCH EXECUTOR | adapted | as feat DISPATCH; no edit is reverted, see hotfix VERIFY |
| hotfix/4 VERIFY + SECURE + COMMIT (main loop, LRN-083) | adapted | the smoke line and the security gate judge the commit; a red one drops the lot instead of reverting, then a new `bugfix` lot |
| hotfix/5 DOC SYNC (automatic) | central | as feat DOC SYNC |
| hotfix/6 CAPITALIZE (memory registries, lightweight) | central | as feat CAPITALIZE |
| ship-feature/0 PLUGIN CHECK + AUTO-ACTIVATE | once | one plugin check for the batch |
| ship-feature/0b PROJECT CONTEXT CHECK | once | one context check for the batch |
| ship-feature/0c CTX7 CACHE CHECK (if fast-libs in project) | once | one cache; its absolute path goes in every READ |
| ship-feature/1 BRAINSTORM | adapted | one question per lot and per message; the spec goes under `.claude/tasks/plans/`, uncommitted |
| ship-feature/2 PLAN | adapted | the plan goes under `.claude/tasks/plans/`, uncommitted |
| ship-feature/4 IMPLEMENT | adapted | as feat BRANCH and feat DISPATCH; per-task loop: `lot-brief.md` § Several agents in turn |
| ship-feature/5 VERIFY + SECURE (fresh gates, bounded loops) | adapted | as feat VERIFY |
| ship-feature/6 CODE REVIEW | adapted | the reviewer gets `AT:` and its own worktree |
| ship-feature/7 CAPITALIZE (memory registries) | central | as feat CAPITALIZE |
| ship-feature/8 DOC SYNC | central | as feat DOC SYNC |
| ship-feature/9 FINISH | central | diff stat and advisor call as written; the merge follows `integrate.md` |
| init-project/8 IMPLEMENT | adapted | only shared out (SKILL.md § Parts), after its own gate #2 |
| init-project/9 VERIFY + SECURE (fresh gates, bounded loops) | adapted | as feat VERIFY |
| init-project/10 CODE REVIEW | adapted | as ship-feature CODE REVIEW |
| init-project/10b CAPITALIZE FOUNDING DECISIONS (memory registries) | central | as feat CAPITALIZE |
| init-project/10c DOC SYNC | central | as feat DOC SYNC |
| init-project/11 FINISH | central | as ship-feature FINISH |
