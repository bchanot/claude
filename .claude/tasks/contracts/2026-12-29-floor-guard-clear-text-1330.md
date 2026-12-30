# CONTRACT — floor-guard-clear-text
- date: 2026-12-29 | flow: bugfix | branch: bugfix/floor-guard-clear-text
- run-base: e26a2d757975272969179d40c8c4741a1566b3df
- suites: whole `make test` at 83b39e3398ed580447d2ecb091ac37490e573d97 (and before it at 008aad87 and e8171716), 2026-12-29, in the lot's worktree: every suite green except run-reconcile T6c, red the same way on START and green in the main checkout (it looks for a skill installed by hand and ignored by Git)
- status: active

## REQUEST (verbatim — IMMUTABLE)
Je valide le lancement du développement dans sa propre branche et son propre worktree.

J'autorise la modification de TMP_CUT et TMP_CUT_UNTRACKED si leur mécanisme actuel devient obsolète avec la suppression des écritures temporaires.

Les garanties fonctionnelles suivantes doivent cependant être conservées :
- une lecture interrompue ne peut pas produire un faux résultat propre ;
- un contenu partiellement analysé ne peut pas être annoncé comme intégralement contrôlé ;
- les fichiers suivis et non suivis restent couverts ;
- une erreur de traitement est explicitement signalée ;
- les mécanismes de remplacement disposent de tests de régression adaptés.

Je valide les corrections complémentaires dans la mesure où elles restent dans le périmètre du lot 20 et ne diminuent aucune protection existante.

Conserve les deux objectifs dans cet ordre :
1. Confidentialité des contenus déchiffrés.
2. Performances, consommation mémoire et concurrence entre worktrees.

Mesure avant et après sur les mêmes scénarios.

Earlier, TODO (user 2026-12-27): PRIORITY floor-guard, decrypted content on disk: an unsaved file behind an encrypting filter (git-crypt type) goes in clear into the temporary diff file, so a sudden stop (SIGKILL, power cut) leaves it there.

## CLARIFICATIONS
Q: the plan, its two commit messages, the two changed tests, the corrections added after the challenge? / A: approved, with the guarantees above [gated 2026-12-29]
Plan: .claude/tasks/plans/2026-12-29-floor-guard-clear-text-1330.md, patch and comparison script next to it.
Changed assertions, named: TMP_CUT and TMP_CUT_UNTRACKED (from a refusal to the finding that lies past the limit). rc 1 of the parser becomes 3. Nothing else.
This suite and this script hold trigger words on purpose: a finding of floor-guard on lib/tests/floor-guard.test.sh is a fixture when its line carries `floor-guard: allow flip-test fixture`.
Q: criterion 7, memory? / A: reworded, the first text stays below with its reason [gated 2026-12-29]
Q: criterion 4, a git that says success with a partial result? / A: accepted as a trust assumption, it must be documented [gated 2026-12-29]
Q: slowdown on files full of watched words (1,000,000 assertions: 3.61 -> 5.19 s; 31 MB of catch lines: 2.05 -> 3.31 s)? / A: accepted, goes to the backlog of later optimisations [gated 2026-12-29]
Q: run-reconcile T6c red in a clean worktree? / A: older defect, provided the comparison with the start version can be reproduced; a separate fix goes to the backlog; the test is neither hidden nor disabled [gated 2026-12-29]

## ACCEPTANCE CRITERIA
1. The new suite, run on the script of the run base, is red on every case the plan lists as red today, on the two changed ones, and on no other.
   CHECK: bash $HOME/Documents/claude/.claude/tasks/contracts/2026-12-29-floor-guard-clear-text-red.sh
   EXPECT: RED-FIRST-OK
   EVIDENCE: MET exit=0 marker-found :: red on the run base: 20 cases RED-FIRST-OK
2. The same suite is green on the corrected script.
   CHECK: make test suite=lib/tests/floor-guard.test.sh
   EXPECT: all suites green
   EVIDENCE: MET exit=0 marker-found :: == lib/tests/floor-guard.test.sh PASS SUPPRESS PASS SKIP PASS SKIP_EXIT_CLEAN PASS SKIP_XIT_FLAGS PASS SKIP_FIT_FLAGS PASS SKIP_FDESCRIBE_FL…
3. No text of a file behind a filter is written to the temporary folder nor to `.git`, during the run, after it, and after a sudden stop (KILL); the search used by the tests finds a phrase put there on purpose.
4. A reading interrupted at any point (git refuses, dies, is killed or gives half a line; a new file or the list of new files cannot be read; the parser fails) ends with another code than 0, never prints `clean`, prints no finding as if the reading were whole, and tells the error. Tracked and new files alike.
   Trust assumption [gated 2026-12-29]: git's exit code is believed. A faulty git that ends with success after leaving out whole lines or whole names is not detected; one that stops inside a line or a name is. The header of the script says it.
   Correction of that note, by the orchestrator, after the last verdict: its second sentence was mine and too wide. Seen: a stop inside a line of the diff, or inside a name of the two lists of files (changed, new). NOT seen: a stop inside a name of the two inner lists for files behind a filter (`diff-files` in `_moved_driven`, `diff-index` in `index_names`); there a git that says success can still lead to `clean` or to a line read as waived. The header says exactly that, the code did not change. The user's words cover it: "un Git défectueux qui annoncerait un succès malgré un résultat incomplet".
   Third and last verdict, 83b39e33: ECARTS(1), on that sentence; 9 of 10 met. It stays as given, no fourth pass.
5. No detection is lost: both parsers give the same findings on every commit of the repository and on random texts and diffs, and the script the same output byte for byte from three bases of the history.
   CHECK: git show e26a2d757975272969179d40c8c4741a1566b3df:lib/floor-guard.sh > "$(git rev-parse --git-dir)/fg-base.sh" && python3 -B $HOME/Documents/claude/.claude/tasks/plans/2026-12-29-floor-guard-clear-text-compare.py "$(git rev-parse --git-dir)/fg-base.sh" lib/floor-guard.sh | grep -c 'different 0' | grep -qx 2 && echo SAME-FINDINGS
   EXPECT: SAME-FINDINGS
   EVIDENCE: MET exit=0 marker-found :: SAME-FINDINGS
6. Beside the two cases named above, no case of lib/tests/floor-guard.test.sh is deleted or changed in what it asserts; pattern tables, file classes, waiver syntax, the six kinds, the command line, the output format and the codes 0, 2, 3 are the same. No filter of the project is started, the user's index is not written, git's words are not printed.
7. A long line is read once: LONG_KEY, LONG_CATCH and LONG_EXCEPT under their bound; memory does not follow the size of the diff for a file that is no settings file, except for the lines that hold a watched word, where it stays what it was before the lot. [gated 2026-12-29]
   First text, kept: "A long line is read once: LONG_KEY, LONG_CATCH and LONG_EXCEPT under their bound; memory does not follow the size of the diff for a file that is no settings file."
   Reason: measured, 1,000,000 assertion lines (29 MB) take 331 MB before the lot and 330 MB after; 31 MB of catch lines take 285 MB both. Those lines are kept to pair a removed one with an added one. Memory is therefore NOT wholly independent of file size, and no text may say it is.
8. The six scenarios of the plan are measured before and after on the same machine, eight worktrees at once included.
9. The header of the script says what goes through the pipe and the limits left; no text claims more. The callers (agents/verifier.md STEP 3, lib/verify-secure-loop.md, skills/orchestrate/references/integrate.md) stay true word for word.
10. The scripts pass shellcheck.
   CHECK: shellcheck lib/floor-guard.sh lib/tests/floor-guard.test.sh; [ $? -le 1 ] && shellcheck lib/floor-guard.sh && echo SHELLCHECK-OK
   EXPECT: SHELLCHECK-OK
   EVIDENCE: MET exit=0 marker-found :: In lib/tests/floor-guard.test.sh line 1415: 'read -r line; echo "error: $line" >&2; exit 1' ^-- SC2016 (info): Expressions don't expand in s…

NOT VERIFIED, said in the report: a real bash 3.2, macOS.

## FILE SCOPE
lib/floor-guard.sh, lib/tests/floor-guard.test.sh
