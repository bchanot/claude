# CONTRACT: memory-mod-timing
- date: 2026-12-31 | flow: hotfix (two test files, no product code) | branch: bugfix/memory-mod-timing
- status: active
- run-base: 5e8bc489e239fa6cc7b49764fc73e004bf95c669

## REQUEST (verbatim, IMMUTABLE)
J'autorise le petit lot de correction sur une branche séparée, sans fusion.
Identifie la cause réelle de l'instabilité.
Préserve la capacité du test à détecter une véritable régression de consommation mémoire.
Évite une simple augmentation arbitraire des seuils.

## CLARIFICATIONS
- The unstable tests measure the DURATION of the memory module (the one that recalls past decisions), not the use of RAM; told to the user on 2026-12-31. "Régression" is read as a slowdown of the module.
- Cause (48 runs under load, 2026-12-31): each timing test takes one single measure of elapsed time with a limit of 30 to 100 ms; the code itself takes 1 to 7 ms and grows in line with the text. When the system gives the processor to another program during the measure, the wait is counted. 16 red runs of 48 on "TIME1: curl prefix shapes", 2 of 48 on two others. The suite's summary hides the name of the test that failed.

- CHANGED 2026-12-31, criterion 1 (accepted by: user, 2026-12-31, Q17): old text "judges the best of several tries of the same work, through one helper; every limit keeps its value". Measured: 30 runs under load 43 to 65 stay red 26 times, a sustained load slows every try. New text below: the limits keep their value on a machine at rest; when the machine is slow, a reference work timed in the same try says by how much.
- Precision of the same change, after the verifier and the security gate: least work against least reference over all the tries, factor capped at 8, limits of 500 ms never scaled. Accepted by the user 2026-12-31: "Je valide l'adaptation de la limite de durée selon le ralentissement mesuré, plafonnée à huit fois la limite initiale, avec maintien des exceptions prévues à 500 ms. Vérifie que la mesure de ralentissement est indépendante du comportement testé et qu'une véritable régression reste détectable. Conserve les durées réellement observées dans les résultats."
- The test IR11 (own time-out of 5 s) replayed 204 whole sessions: same proof with less work, time-out unchanged (2026-12-31).

## ACCEPTANCE CRITERIA
1. Every timing test of mods/memory/hooks/register.test.ts with a limit in milliseconds judges the best of several tries of the same work, through one helper; a limit keeps its value on a machine at rest, and grows only by the slowdown of a fixed reference work, least work against least reference over the tries, at most eight times, never for the limits of 500 ms; a failure prints the durations really observed; the reference uses none of the product code; inputs and the other assertions are unchanged.
2. A real slowdown still turns the tests red: product code made quadratic, and product code made ten times slower at a constant factor, in a throwaway copy, are both seen, by the same tests as before the change.
3. Under a load of at least twice the number of cores, 30 runs of the memory module's tests give no red on a timing test; the same 30 runs on the starting code give at least one, or the number seen is told.
4. When a mod's tests fail, lib/tests/mods.test.sh prints the name of each failing test, checked with a fixture mod that fails.
5. The mods suite is green.
   CHECK: make test suite=lib/tests/mods.test.sh
   EXPECT: all suites green
   EVIDENCE: MET exit=0 marker-found :: == lib/tests/mods.test.sh PASS strict control: clean fixture passes --strict PASS strict control: per-file warnings fail --strict PASS faili…
6. No product file changes.
   CHECK: git diff --name-only develop...HEAD | grep -v -x -e mods/memory/hooks/register.test.ts -e lib/tests/mods.test.sh && exit 1; echo TESTS-ONLY
   EXPECT: TESTS-ONLY
   EVIDENCE: MET exit=0 marker-found :: TESTS-ONLY

## FILE SCOPE
mods/memory/hooks/register.test.ts, lib/tests/mods.test.sh
