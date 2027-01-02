# CONTRACT: provider-long-command
- date: 2026-12-31 | flow: bugfix | branch: bugfix/provider-long-command
- status: active
- run-base: 5e8bc489

## REQUEST (verbatim, IMMUTABLE)
J'autorise la correction de lib/provider/shell.py sur bugfix/provider-long-command. Conserve un test de régression reproduisant le problème et présente les mesures avant et après. La correction des performances doit conserver les règles de détection et de refus existantes. Vérifie également la consommation mémoire et le comportement sur les commandes ordinaires.

## CLARIFICATIONS
none: cause located, `bare` removes leading words one by one from the head of a list (`words.pop(0)` in a loop), and copies the list again for each wrapper; plan and measures in the local notes of the run

## ACCEPTANCE CRITERIA
1. The provider suite is green, new case included.
   CHECK: make test suite=lib/tests/provider.test.sh
   EXPECT: all suites green
   EVIDENCE: MET exit=0 marker-found :: == lib/tests/provider.test.sh ............. expected refusals: 809, refused: 809 (direct 320/320, hidden 56/56, hosts 134/134, questions 66/…
2. A regression case on `bare` itself (processor time, best of several runs, 6,000 then 48,000 words, ratio under 20) reproduces the problem without resting on the load of the machine: red on the starting code, green after. The existing case and its 3 second limit are unchanged.
3. Same answers: `bare` before and after gives the same list on every shape of the suite and on a generated set (keywords, assignments, wrappers, runners, paths, mixes, empty), and the whole check, and `provider.sh run` with a wrapped command and a fake program, give the same decision on the commands of the suite.
4. Time and memory measured before and after at 95,000 and 190,000 characters for every shape of the existing case, for repeated wrappers, and on ordinary commands; no ordinary command slower beyond noise.
5. The view that replaces the copies raises on a negative index, a negative bound, a step or a comparison. No rule of detection or refusal changes: `lib/provider/catalog.json`, the word lists and the other functions are untouched.

Data for criteria 3 and 4, to be judged and not believed: the executor's figures at 190,000 characters, before then after: `{ ` 3.61, 1.24 s; `env`, `nice`, `uvx`, `npm exec`, `flock f`, `sudo`, `timeout 5`: refused at the check's own 6 s, then 0.86 to 1.55 s; the ten first shapes otherwise unchanged; ordinary commands 0.09 to 0.11 s both sides; peak memory 16 to 23 MB, 0.9 MB more at most. 594,661 lists, same answer. The old module is `git show 5e8bc489:lib/provider/shell.py`. A command line that holds a package manager or runner is never run without a fake of it first on PATH.

## FILE SCOPE
lib/provider/shell.py, lib/tests/provider_test.py
