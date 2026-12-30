# CONTRACT — reconcile-clean-worktree
- date: 2026-12-30 | flow: hotfix | branch: bugfix/reconcile-clean-worktree
- status: done, merged d728867d
- run-base: 82112102

## REQUEST (verbatim — IMMUTABLE)
Pour run-reconcile, je souhaite une suite de tests reproductible dans un worktree propre, indépendamment des installations manuelles de la machine. Ne supprime pas de couverture pour rendre la suite verte.

## CLARIFICATIONS
none: cause known, T6c looks for `skills/darwin-skill`, a link installed by hand and ignored by Git

## ACCEPTANCE CRITERIA
1. The suite is green in a clean worktree, with nothing installed by hand.
   CHECK: make test suite=lib/tests/run-reconcile.sh
   EXPECT: all suites green
   EVIDENCE: 32 green, 0 red at b21566bb; always yes turns T6d and T6e red, always no T6c and T6f
2. Coverage kept and wider: a path of the repository is seen, an absent path is not, a link to nothing is not, the same path is seen once written, through a link too. 28 other cases untouched.
3. The new cases bite: an oracle that always says yes, or always no, turns the suite red.

## FILE SCOPE
lib/tests/run-reconcile.sh
