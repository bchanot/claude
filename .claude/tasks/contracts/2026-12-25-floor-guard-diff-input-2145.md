# CONTRACT — floor-guard-diff-input
- date: 2026-12-25 | flow: bugfix | branch: bugfix/floor-guard-diff-input
- run-base: 10d7cf8dd89bb3a71cfc059f89a70c3c3b97c4dd
- plan: .claude/tasks/plans/2026-12-25-floor-guard-diff-input-2145.md
- status: active

## REQUEST (verbatim — IMMUTABLE)
Oui, je valide la correction des deux défauts de floor-guard
dans une branche dédiée, sans fusion pour le moment.

Objectifs :

- Corriger les deux défauts identifiés.
- Préserver toutes les protections existantes.
- Garantir la compatibilité avec les workflows classiques
  et /orchestrate.
- Ajouter des tests de non-régression reproduisant les
  deux défauts avant correction.
- Vérifier les conséquences sur les faux positifs.
- Vérifier que les performances restent raisonnables
  sur les dépôts volumineux et les worktrees multiples.

Je souhaite également que tu vérifies pourquoi bun était
absent du PATH lors des contrôles après fusion, afin de
déterminer si cela peut affecter les futurs agents isolés.
Inscris ce point au backlog si une correction distincte
est nécessaire.

Conserve mes modifications personnelles et les deux
sauvegardes Git stash pour le moment.

Réalise les contrôles habituels et présente-moi le bilan
avant fusion.

Ne commence pas encore le chantier d'optimisation global.
Aucune modification de main ni aucun déploiement.

## CLARIFICATIONS
The two defects are the two MEDIUM lines of TODO.md,
`### Actionable`, security review of 2026-12-25: (1) attributes, configuration,
a NUL byte or colour shape the diff the script reads; (2) a carriage return
inside an added line hides what follows or forges a header.
Known and to be said, not a gap: conversions at storage
(`working-tree-encoding`, `filter`) still hide content, plan § ACCEPTED LIMITS.
Q: the plan also cut lines at U+2028 / U+2029, which would lose findings the
script reports today; remove, rework or keep? / A: remove, only the carriage
return is treated, backlog line. [gated 2026-12-25]

## ACCEPTANCE CRITERIA
1. The new suite, run on the script of the run base, is red on every case the
   plan lists as must flip and on no other case.
   CHECK: bash .claude/tasks/contracts/2026-12-25-floor-guard-red.sh
   EXPECT: RED-FIRST-OK
   EVIDENCE: MET exit=0 marker-found :: red on the run base: 31 cases RED-FIRST-OK
2. The same suite is green on the corrected script.
   CHECK: make test suite=lib/tests/floor-guard.test.sh
   EXPECT: all suites green
   EVIDENCE: MET exit=0 marker-found :: == lib/tests/floor-guard.test.sh PASS SUPPRESS PASS SKIP PASS SKIP_EXIT_CLEAN PASS SKIP_XIT_FLAGS PASS SKIP_FIT_FLAGS PASS SKIP_FDESCRIBE_FL…
3. Every suite of the repository is green, the `/orchestrate` ones included.
   CHECK: bash .claude/tasks/contracts/2026-12-24-orchestrate-suite.sh
   EXPECT: C13-OK
   EVIDENCE: MET exit=0 marker-found :: C13-OK
4. The scripts pass shellcheck.
   CHECK: shellcheck *.sh hooks/*.sh lib/*.sh && echo SHELLCHECK-OK
   EXPECT: SHELLCHECK-OK
   EVIDENCE: MET exit=0 marker-found :: SHELLCHECK-OK
5. Nothing that protects today is removed or weakened: no existing case of
   `lib/tests/floor-guard.test.sh` is deleted or changed in what it asserts;
   pattern tables, file classes, waiver syntax, the six kinds, the command
   line, the output format and the return codes 0, 2, 3 are the same.
6. The callers (`agents/verifier.md` STEP 3, `lib/verify-secure-loop.md`,
   `skills/orchestrate/references/integrate.md`) stay true word for word with
   the corrected script.
7. The script's header and the plan state what the correction does not cover,
   and no text of the branch claims that no attribute can hide a finding.
8. The step that stops skipping lines starting with `++` or `--` is a separate
   commit with its own tests.
9. TODO.md: the two MEDIUM lines are closed, and an open line says why `bun`
   is missing from the PATH, what it affects and a proposed correction.

## FILE SCOPE
lib/floor-guard.sh, lib/tests/floor-guard.test.sh, CHANGELOG.md,
.claude/tasks/TODO.md, .claude/tasks/plans, .claude/tasks/contracts,
.claude/memory (docs/ORCHESTRATE.md only if one of its lines becomes false)
