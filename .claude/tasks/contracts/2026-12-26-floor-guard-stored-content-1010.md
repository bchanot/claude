# CONTRACT — floor-guard-stored-content
- date: 2026-12-26 | flow: bugfix (lot L2 of /orchestrate) | branch: bugfix/floor-guard-stored-content
- run-base: 649301aff1582c480aaa1f2a1a1aecc7dade6729
- plan: /home/bchanot/Documents/claude/.claude/tasks/plans/2026-12-26-floor-guard-stored-content-0150.md
- status: active

## REQUEST (verbatim — IMMUTABLE)
2. Encodage Git — option B

Je valide la solution proposée, avec working-tree-encoding,
filter et ident, sous réserve de sa validation expérimentale.

Conserve toutes les détections existantes.

Vérifie notamment :

- Les différences entre contenu commité, indexé et présent
  sur disque.
- Les modifications locales indépendantes du lot.
- Les fichiers supprimés, renommés et binaires.
- Les worktrees et les assemblages de /orchestrate.
- Les usages légitimes de ces attributs.
- Les performances sur les gros fichiers.
- La consommation mémoire et les fichiers temporaires.
- Le comportement en cas d'impossibilité de lecture.

Ne déclenche aucun filtre externe arbitraire pour réaliser
ce contrôle.

Je souhaite éviter les faux positifs et les régressions
de performance disproportionnées. Présente les compromis
avant toute fusion.

## CLARIFICATIONS
Q: real UTF-16 files, the deferred finding? / A: "Je valide la réouverture du
point 4 avec la règle simplifiée, sous réserve de tests de non-régression."
[gated 2026-12-26]
Q: compiled files behind a filter; a branch that only adds the attribute? / A:
"Pour les points 2 et 5, je souhaite conserver au maximum la couverture actuelle.
Je suis favorable aux simplifications proposées si elles ne permettent pas de
masquer silencieusement la suppression ou la désactivation d'un véritable test."
Then, final: "Je préfère signaler les programmes compilés derrière un filtre pour
le moment. [...] Ne considère pas la simple présence d'un octet nul comme une
preuve suffisante qu'un fichier peut être ignoré." and "Je valide le retrait de la
règle concernant l'ajout du seul attribut sur un fichier déjà présent. Documente
précisément cette limite dans le backlog [...]. Ne lance pas d'analyse
systématique de tout le dépôt." [gated 2026-12-26]
CHANGED: criterion 9, 2026-12-26 / was: "Nothing hides silently a disabled test:
SKIP on a line with a NUL behind a filter is reported, and what is set aside is
said on stderr. This rule is a commit of its own, with its two cases." / why: the
user wants no exemption at all / accepted by: user 2026-12-26 [gated 2026-12-26]
Q: commit message? / A: "Je valide le point 3 sous réserve du respect de nos
conventions habituelles." [gated 2026-12-26]
Precision, 2026-12-26, no criterion changed: criterion 8 also covers a file in a
folder that cannot be entered, criterion 7 also covers the words of a filter that
git relays. Four cases join the list of criterion 1 (plan § ROUND 3).
Two existing cases change: KNOWN_GAP_ENCODING, the labelled hole this run closes,
becomes DISK_ENCODING_NEW; the stub of TMP_LIST_FAILS follows the git option it
imitates, same result asserted.

Q: a fourth fix? / A: "Je valide la quatrième correction de floor-guard. Aucun
filtre externe du projet ne doit être exécuté par le contrôle, y compris dans les
chemins d'erreur. Ajoute le test de non-régression correspondant."
[gated 2026-12-26]
CHANGED: criterion 6, 2026-12-26 / was: "[...] a test counts the runs of a driver
and finds the same number as with the script of the run base." / why: the user's
sentence above, which allows none / accepted by: user 2026-12-26 [gated 2026-12-26]
Consequences of that sentence, decided by the orchestrator, shown to the user in
the final report, no merge before (plan § ROUND 4). Cases that change because they
asserted what a started driver answers: KEEP_FILTER_RUNS becomes
DRIVER_NEVER_STARTED (0 start), KEEP_DRIVER_WORDS becomes DRIVER_NOT_ASKED (the
failing driver is not asked, rc 0, still not a word of it), the two
*_THRESHOLD_WAIVED cases and KEEP_FILTER_INDENT `git add` their file first,
KEEP_FILTER_MODE and KEEP_FILTER_RENAMED `git add` the mode. All of them were born
on this branch.

Q: the three gaps the verifier left on 4b8f99e (criteria 6, 7, 8)? / A: "Pour le lot
2, je souhaite une dernière correction strictement limitée au premier écart
concernant GIT_CONFIG. L'objectif reste qu'aucun filtre externe du projet ne soit
exécuté par floor-guard, y compris dans ce cas. Si une neutralisation fiable est
impossible, préfère un refus explicite du contrôle [...]. Ajoute un test de
non-régression et réalise les contrôles habituels sur le commit final. Je valide
explicitement le report au backlog des deux autres écarts, avec leur justification.
Documente cette acceptation dans le contrat sans faire passer ces deux critères pour
techniquement satisfaits. Je valide également le report des défauts préexistants
dans develop et des optimisations de performances. [...] Ne lance pas de nouvelle
campagne exploratoire sur des cas périphériques." [gated 2026-12-26]
So criteria 7 and 8 stay as written and are NOT satisfied: see the two ABANDON lines.
They are not proven impossible, the user accepts the gap and its deferral. What the
rest of them promises is still judged, by criteria 12 and 13, added for that.

## ACCEPTANCE CRITERIA
1. The new suite, run on the script of the run base, is red on every case the
   plan lists as must flip (and on the renamed stub) and on no other case.
   CHECK: bash /home/bchanot/Documents/claude/.claude/tasks/contracts/2026-12-26-floor-guard-stored-red.sh
   EXPECT: RED-FIRST-OK
   EVIDENCE: MET exit=0 marker-found :: red on the run base: 55 cases RED-FIRST-OK
2. The same suite is green on the corrected script.
   CHECK: make test suite=lib/tests/floor-guard.test.sh
   EXPECT: all suites green
   EVIDENCE: MET exit=0 marker-found :: == lib/tests/floor-guard.test.sh PASS SUPPRESS PASS SKIP PASS SKIP_EXIT_CLEAN PASS SKIP_XIT_FLAGS PASS SKIP_FIT_FLAGS PASS SKIP_FDESCRIBE_FL…
3. Every suite of the repository is green, the /orchestrate ones included.
   CHECK: bash .claude/tasks/contracts/2026-12-24-orchestrate-suite.sh
   EXPECT: C13-OK
   EVIDENCE: MET exit=0 marker-found :: C13-OK
4. The scripts pass shellcheck.
   CHECK: shellcheck *.sh hooks/*.sh lib/*.sh && echo SHELLCHECK-OK
   EXPECT: SHELLCHECK-OK
   EVIDENCE: MET exit=0 marker-found :: SHELLCHECK-OK
5. Every existing detection is kept: beside the cases named above, no case of
   lib/tests/floor-guard.test.sh is deleted or changed in what it asserts; the
   reading of today, pattern tables, file classes, waiver syntax, the six kinds,
   the command line, the output format and the return codes 0, 2, 3 are the
   same; the reading of the disk can add a finding, never remove one.
6. The script starts no filter of the project, whatever the state of the file
   (committed, just checked out, changed, new, announced, added) and on the way to
   an error: no call to hash-object, to cat-file with --filters or --textconv, or
   to checkout, and every git command that compares the disk runs with the drivers
   emptied; a test counts the starts of a driver, `clean` and `process`, and finds
   0. The user's own index is neither written nor marked.
7. No text of a file on disk is printed by a disk finding or a message.
8. A file git holds and that cannot be read ends in rc 3 with its name; a text
   that cannot be converted ends in a verdict, never in rc 1.
9. No line is left out because it holds a NUL: a trigger there is reported, in a
   test file or not, behind a filter or not. A real UTF-16 file gives no finding
   twice.
10. The script's header states what is still not seen, plan § TRADE-OFFS AND
   LIMITS, and no text claims that no attribute can hide a finding.
11. The callers (agents/verifier.md STEP 3, lib/verify-secure-loop.md,
   skills/orchestrate/references/integrate.md) stay true word for word.
12. Criterion 7 holds everywhere but in its accepted gap (ABANDON 7).
13. Criterion 8 holds everywhere but in its accepted gap (ABANDON 8).
14. A GIT_CONFIG set in the environment, whatever file it names, starts no filter and
   changes no finding: DRIVER_GIT_CONFIG, red on 4b8f99e.

ABANDON: 7 NOT satisfied, accepted by the user 2026-12-26, backlog. Gap: a word of a malformed .gitattributes line reaches the rc 3 message when a folder is named exactly "could not open directory" and the pathspec asks for an attribute. Why deferred: three rare conditions together, git's own words on an attribute file, the run already ends in rc 3.
ABANDON: 8 NOT satisfied, accepted by the user 2026-12-26, backlog. Gap: run from a subfolder with a pathspec made of exclusions only, the rc 3 message does not name the file that cannot be read. Why deferred: the run still fails closed (rc 3), only the name is missing.
ABANDON: 5 NOT satisfied, accepted TEMPORARILY by the user 2026-12-27, backlog. Gap, a LOST detection: with diff.submodule=diff set, develop judged the lines changed inside a submodule; this branch passes --submodule=short, does not see them and can answer `clean` (rc 0). Why: that setting starts the submodule's own programs, criterion 6 forbids it. Due: at least an explicit refusal (rc 3) whenever the coverage of the check cannot be guaranteed. Written in the header of the script.
ABANDON: 13 NOT satisfied, accepted by the user 2026-12-27. Gap: a tracked file in a folder of mode 000, rc 3 names the folder and not the file. Why accepted: the check refuses as it must, only the diagnosis is short; develop prints the same.

## FILE SCOPE
[gated 2026-12-27] CHANGELOG.md joins the branch: the user asked for the documents before the merge.
lib/floor-guard.sh, lib/tests/floor-guard.test.sh. TODO, CHANGELOG, registries
and docs/ORCHESTRATE.md are written by the orchestrator after the merge.

## VERDICT OF RECORD
Verifier on ade2749d4e0196a2cf1148a8654e4df1ea5e976e: ECARTS(2), criteria 5 and 13, both by reading, plus ABANDONED 7 and 8. It is NOT a CONFORME and no later run replaced it. Merge authorized by the user 2026-12-27 with these four criteria not satisfied. The commit after it changes comments of the script and CHANGELOG.md only.
