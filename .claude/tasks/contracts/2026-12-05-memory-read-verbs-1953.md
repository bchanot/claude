# CONTRACT — memory-read-verbs
- date: 2026-12-05 | flow: ship-feature | branch: feature/memory-read-verbs
- status: active
- run-base: 440703df822193a4074dc693d461ffca29318c9d

## REQUEST (verbatim — IMMUTABLE)
User message (2026-12-05): « merge lem j'ai fais le link deja, fais le merge et passe a la suite »
(« la suite » = Plan 2, per the order the user approved on 2026-12-04: Plan 1 → Plan 2 → Plan 3.)

Skill arguments (/ship-feature), as passed:
Plan 2 de .claude/tasks/plans/2026-12-03-config-audit-plans.md (lecture de la mémoire, dans et hors skills), décisions utilisateur du 2026-12-04 incluses. Nouvelle branche feature depuis develop. Périmètre : (2) verbes de lecture dans lib/memory.sh, un seul moteur, sans rtk, utilisables par la boucle principale, les sous-agents et les skills : `show <ID…>` (entrée complète), `find <mots…> [--kind k] [--limit n]` (score lexical sur titre, leçon et corps de toutes les entrées vivantes, top n, ligne de couverture `scored N/N`), `since <date> [--until <date>]` (lignes de journal, entrées datées et merges git de la fenêtre) ; sorties plafonnées sous 30 Ko ; un seul moteur de classement, à trancher au plan détaillé entre le mod qui appelle `memory.sh find` et l'inverse ; vérifier que rtk ne réécrit pas `bash …/memory.sh`. (3) Doctrine : CLAUDE.global « Session start » point 2, question sur un travail ou un choix passé → `memory.sh since|find|show` avant de fouiller git. (4) analyze-before-plan PASS 1 : option (a) retenue par l'utilisateur, scan complet gardé mais déplacé hors boucle principale (agent analyzer), via `memory.sh index` lu en entier, sans grep réécrit par rtk. (6) Digest de session : TODO via `## Actionable` tenu, sinon premiers `- [ ]` hors « parked ». Entrées de la mesure EVAL-062 du 2026-12-05 à intégrer à la conception de `find` : oublis sur 2 demandes sur 5 (une `overlap`, une `no-overlap` où des entrées du jour sur le sujet n'avaient aucun mot commun avec la demande) ; précision des rappels 31 %, déclencheur mot-clé 18 %, reprise 22 % : le réglage des déclencheurs du mod (resserrer ou retirer mot-clé, trancher idle) est une décision utilisateur à poser au design, pas à prendre seul (BDR-146, seuils dans lib/memory-feedback/thresholds.ts, BDR-100). Hors périmètre : étape 1 faunosteo (réglée, sans code), outil `memory_search` dans le mod (écarté), Plan 3, run 3 du Plan 1. Contraintes : registres écrits seulement par memory.sh ; rule/heading changé → patcher tous les citeurs dans le même commit ; tests via `make test [suite=…]` ; pas de merge sans signal utilisateur.

## CLARIFICATIONS
Pass A: no gap asked. Outcome, scope and constraints are in the request; the open design choices go to the STEP 1 brainstorm.
Fact from the read-before analysis (2026-12-05): registries hold 603 entries, not 594; `memory.sh index` prints 73 KB (learnings alone 39.7 KB, over the 30 KB Bash spool limit); rtk does not rewrite `bash …/memory.sh <verb>` (rc 1), a pipe into grep gets rc 3 (original kept); rtk rewrites a raw `grep` on the registries (50 per file, 200 total).
Q: ranking engine, mod calls `memory.sh find` or the reverse, and when? / A: the mod switches to `find` in a later run; this run ships `find` with rows the mod can consume, mod untouched. [gated 2026-12-05]
Q: recall triggers (keyword 18 %, idle 22 %)? / A: decided with the engine switch, nothing changes in this run. [gated 2026-12-05]
Q: which TODO items does the digest skip as parked? / A: an unchecked item whose text starts with `parked`, any case; this repo's current open items move under `Actionable`. [gated 2026-12-05]
Q: `/feat` and `/bugfix` dispatch an analyzer for the memory scan at every run (cost stated)? / A: yes, do it, keep it as cheap as possible; regular registry reduction is a separate concern. [gated 2026-12-05]
Q: what does `find` count as live? / A: every entry except `superseded` and `deprecated`; resolved blockers and evals included. [gated 2026-12-05]
Design: `docs/superpowers/specs/2026-12-05-memory-read-verbs-design.md` (approved by the user 2026-12-06, "ok continue"). Plan: `docs/superpowers/plans/2026-12-06-memory-read-verbs.md`.
Pass B (2026-12-06, against the plan): no question. Verbs, flags and the parked rule come from the request and the answers above; `MEM_OUT_MAX` follows the file's `MEM_*` settings; output line wording is read by the model, shown at the validation gate.
Q: `/analyze` outside DEBUG MODE dispatches the MEMORY-ONLY analyzer too (one opus sub-agent per call, `Agent` added to its allowed tools)? / A: yes, "oui pour /analyze aussi". [gated 2026-12-07]
Validation gate (2026-12-07): plan approved ("continue") with the two points shown: README and USAGE citers of the digest rule patched at doc-sync (same branch, later commit, deviation from the spec's "same commit"); spec wording aligned to the plan after its 2026-12-06 approval. [gated 2026-12-07]
Q (GATE 1 ECARTS, 2026-12-07): `skills/prune-memory/SKILL.md` keeps a raw `awk` predicate (rc only, "promoted to" test, lines 174-179) and a `wc -l` count (line 384) on the registries? / A: exempt. Criterion 16's rule covers reads whose entry text reaches the model; a predicate that returns only a status code, or a line count, stays allowed; prune-memory untouched. [gated 2026-12-07]
Q (GATE 1 ECARTS, 2026-12-07): out-of-scope and floor items? / A: (1) `docs/superpowers/specs/2026-12-05-memory-read-verbs-design.md` is in FILE SCOPE as a run artifact (transient, purged at finish); (2) `settings.json` (`"model"` value) and `skills/.trash/` are the user's own working-tree changes outside this run, never committed by it, not a gap; (3) the floor-guard SUPPRESS match on the plan's Global Constraints line ("No new `# shellcheck disable` line anywhere") is a prohibition quoted in prose, not a weakening. [gated 2026-12-07]
Q (GATE 1 ECARTS iteration 2, 2026-12-07): criterion 12, a cut `find` names no rerun command and its `(output cap)` marker can be followed by the `no hit for:` line? / A: exempt `find`: it has no paging, marks its cut on its coverage line ` (output cap)`, names no call, and the `no hit for:` line may follow (T22l locks it). Spec § 1 amended the same day to match the code after 66dc6ae and a70773b: `show` rerun line lists IDs up to 1400 characters then ` (+N more IDs after these)`; `no hit for:` lists terms up to 300 characters then ` (+N more)`; `memory: find: ranking failed` and `memory: since: git log failed on <refs>, merges not listed` on stderr. README, USAGE and CHANGELOG say the same. [gated 2026-12-07]
Q (GATE 1 cap reached, iteration 3, 2026-12-07): the floor-guard SUPPRESS match on this contract's own CLARIFICATIONS line (the 2026-12-07 out-of-scope answer, item (3)), which quotes the plan's prohibition? / A: the same quoted prohibition, not a weakening; authorized like item (3); go to GATE 2. Byte margin of the character cap (`show` of all 603 entries prints 29560 bytes): TODO follow-up, not this run. [gated 2026-12-07]

## ACCEPTANCE CRITERIA
(seed from the request; the design approved at the validation gate appends its criteria and oracles, each `[gated <date>]`)
1. `memory.sh show <ID…>` prints the complete text of each named entry.
2. `memory.sh find <words…> [--kind k] [--limit n]` ranks the live entries by a lexical score over title and body, prints the top n and a coverage line `scored N/N`.
3. `memory.sh since <date> [--until <date>]` prints the journal lines, the dated entries and the git merges of the window.
4. Each of the three verbs keeps its output under 30 KB.
5. The ranking engine question (mod calls `memory.sh find`, or the reverse) is settled with the user at the design gate and the delivered code matches that decision.
6. A test proves the installed rtk leaves `bash …/memory.sh <verb> …` unrewritten.
7. CLAUDE.global.md « Session start » point 2 tells to run `memory.sh since|find|show` before digging in git for a question about past work or a past choice, and the file stays at or under 320 lines.
8. analyze-before-plan PASS 1 keeps the full heading scan (BDR-035), reads it from `memory.sh index` in full, never through a raw grep of the registries, and runs in the analyzer agent for the flows the design names.
9. The session digest takes its TODO lines from `## Actionable` when present, else the first unchecked items that are not parked.
10. The mod's trigger setting (keyword, idle) is put to the user at the design gate; the delivered code matches the answer.
11. The full `make test` has no new red suite (a red `lib/tests/memory-feedback.test.sh`, "bun not on PATH", is accepted).
   CHECK: f=$(mktemp); make test > "$f" 2>&1; r=$(command grep -E 'all suites green|suite\(s\) red:' "$f" | tail -1); rm -f "$f"; case "$r" in "all suites green"|"1 suite(s) red: lib/tests/memory-feedback.test.sh") echo C11-OK;; esac
   EXPECT: C11-OK
   EVIDENCE: MET exit=0 marker-found :: C11-OK
12. `show`, `find` and `since` behave as the design § 1 says (argument order, unknown ID rc 1, live set, BM25 coverage line, `no hit for`, day blocks, merges, bad argument rc 2, cut lines naming the rerun), locked by T21-T24 in `lib/tests/memory.test.sh`, T24 under mawk. [gated 2026-12-07]
   CHECK: f=$(mktemp); make test suite=lib/tests/memory.test.sh > "$f" 2>&1; g=$(command grep -cx 'all suites green' "$f"); rm -f "$f"; n=$(command grep -cE '^ *check T2[1-4]' lib/tests/memory.test.sh); [ "$g" -ge 1 ] && [ "$n" -ge 50 ] && echo C12-OK
   EXPECT: C12-OK
   EVIDENCE: MET exit=0 marker-found :: C12-OK
13. On this repo each verb prints at most 30 000 bytes and a cut names its rerun: `since` over the year, `find` on three words, `show` of 200 learnings. [gated 2026-12-07]
   CHECK: a=$(bash lib/memory.sh since 2026-01-01 | wc -c); b=$(bash lib/memory.sh find memory registry scan | wc -c); c=$(bash lib/memory.sh show $(bash lib/memory.sh index learning | awk -F'|' '/^\| LRN-/ { gsub(/ /, "", $2); print $2 }' | head -200) | wc -c); l=$(bash lib/memory.sh since 2026-01-01 | tail -1); [ "$a" -le 30000 ] && [ "$b" -le 30000 ] && [ "$c" -le 30000 ] && case "$l" in *"rerun: memory.sh since "*) echo C13-OK;; esac
   EXPECT: C13-OK
   EVIDENCE: MET exit=0 marker-found :: C13-OK
14. The rtk case T14 runs the installed hook: `bash …/memory.sh <verb>` is not rewritten, with a raw registry `grep` as positive control. [gated 2026-12-07]
   CHECK: f=$(mktemp); make test suite=lib/tests/rtk-rewrite.test.sh > "$f" 2>&1; g=$(command grep -cx 'all suites green' "$f"); rm -f "$f"; n=$(command grep -c 'T14-' lib/tests/rtk-rewrite.test.sh); [ "$g" -ge 1 ] && [ "$n" -ge 7 ] && echo C14-OK
   EXPECT: C14-OK
   EVIDENCE: MET exit=0 marker-found :: C14-OK
15. The session digest skips an unchecked item starting with `parked` (any case, then a non-letter) under `Actionable` and in the fallback; `parking` and an indented item are not affected (SD5g, SD5h). [gated 2026-12-07]
   CHECK: f=$(mktemp); make test suite=lib/tests/session-digest.test.sh > "$f" 2>&1; g=$(command grep -cx 'all suites green' "$f"); rm -f "$f"; n=$(command grep -cE 'check SD5[gh]-' lib/tests/session-digest.test.sh); [ "$g" -ge 1 ] && [ "$n" -ge 3 ] && echo C15-OK
   EXPECT: C15-OK
   EVIDENCE: MET exit=0 marker-found :: C15-OK
16. The doctrine locks hold: Session start point 2 names the verbs, CLAUDE.global.md stays at 320 lines or fewer, no prose of `lib/`, `agents/` or `skills/` reads a registry with a raw shell tool, the pre-plan scan runs through `memory.sh` in an analyzer with its RETURN CHECK. [gated 2026-12-07]
   CHECK: [ -f lib/tests/memory-read-doctrine.test.sh ] && f=$(mktemp) && { make test suite=lib/tests/memory-read-doctrine.test.sh > "$f" 2>&1; g=$(command grep -cx 'all suites green' "$f"); rm -f "$f"; [ "$g" -ge 1 ] && [ "$(wc -l < CLAUDE.global.md)" -le 320 ] && echo C16-OK; }
   EXPECT: C16-OK
   EVIDENCE: MET exit=0 marker-found :: C16-OK
17. The mod, its feedback lib and the rtk hook and config are untouched (engine switch and triggers decided for a later run; BDR-146, BDR-100, BDR-162). [gated 2026-12-07]
   CHECK: git diff --quiet 440703d -- mods/memory lib/memory-feedback hooks/rtk-rewrite.sh lib/rtk-config.toml && echo C17-OK
   EXPECT: C17-OK
   EVIDENCE: MET exit=0 marker-found :: C17-OK
18. `/feat`, `/bugfix` and `/analyze` outside DEBUG MODE dispatch one MEMORY-ONLY analyzer, re-dispatch once when the SELECTION line is missing, then stop on `memory scan failed`; ship-feature keeps its single dispatch; DEBUG MODE runs no scan; no registry file → no dispatch. [gated 2026-12-07]
19. README, USAGE and ARCHITECTURE document the three verbs and the parked rule, CHANGELOG has one entry (doc-sync step). [gated 2026-12-07]

## FILE SCOPE
lib/memory.sh, lib/tests/memory.test.sh, lib/analyze-before-plan.md, agents/analyzer.md, skills/feat/SKILL.md, skills/bugfix/SKILL.md, skills/hotfix/SKILL.md, skills/ship-feature/SKILL.md, skills/onboard/SKILL.md, skills/analyze/SKILL.md, skills/init-project/SKILL.md, skills/capitalize/SKILL.md, hooks/session-start.sh, lib/tests/session-digest.test.sh, lib/tests/rtk-rewrite.test.sh, CLAUDE.global.md, lib/capitalize-commit.md, README.md, USAGE.md, CHANGELOG.md, .claude/tasks/TODO.md; mods/memory/hooks/register.ts, its test and lib/memory-feedback/ only if the design gate puts the engine or the triggers in this run.
Design gate 2026-12-07: + lib/tests/memory-read-doctrine.test.sh, ARCHITECTURE.md; mods/memory and lib/memory-feedback/ out of this run (engine and triggers later). [gated 2026-12-07]
