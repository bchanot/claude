# CONTRACT — memory-engine-switch
- date: 2026-12-09 | flow: ship-feature | branch: develop (feature branch created at STEP 4)
- status: active
- run-base: fe897c2c3c72e2389b0e0ed80872c45ebe5cbd09

## REQUEST (verbatim — IMMUTABLE)
User message (2026-12-09): "passe à la suite, bascule du moteur du mod"

Skill arguments (written by the orchestrator from the TODO line "Memory mod engine switch", passed to /ship-feature):
Bascule du moteur du mod mémoire (ligne TODO « Memory mod engine switch », suite du plan 2 mergé dans develop f9ed8f4, BDR-163). Nouvelle branche feature depuis develop. Périmètre : (1) le mod mémoire (mods/memory/hooks/register.ts) classe ses rappels par `bash lib/memory.sh find` au lieu de son propre parseur TS et de son BM25 : un seul moteur de classement, celui de memory.sh (entrées vivantes, ligne de couverture, statuts effectifs) ; le sort du rerank haiku du top lexical (BDR-125 amendement 2, mesuré meilleur que BM25 seul sur des demandes en français) est à trancher au design, pas à supprimer d'office. (2) Réglage des déclencheurs de rappel, à poser à l'utilisateur au design et jamais décidé seul (BDR-146) : précision des rappels sur prompt 31 % contre un seuil de 64 %, déclencheur mot-clé 18 % (n=17) à resserrer ou retirer, idle 22 % (n=55) à trancher ; mesures EVAL-062. Les seuils restent dans lib/memory-feedback/thresholds.ts et ne sont pas réglés sans décision utilisateur (BDR-100). (3) Question de périmètre à poser au design : inclure ou non les suivis de `show` et `MEM_OUT_MAX` (ligne TODO du 2026-12-08 : réserve pour la ligne de relance, ordre des IDs, 6e variable locale, validation numérique de MEM_OUT_MAX), qui touchent le même lib/memory.sh. Hors périmètre sauf décision contraire : régime des registres (registry diet), Plan 3, run 3 du Plan 1, outil `memory_search` (écarté). Contraintes : bun hors du PATH de make (LRN-271, aucun test de `make test` ne doit en dépendre sans garde) ; le hook du mod tourne dans les sessions de tous les projets (latence et échec de memory.sh à traiter : pas de blocage du prompt) ; portabilité bash 3.2 et awk BWK/mawk/gawk (BDR-110) ; registres écrits seulement par memory.sh ; règle, titre ou seuil changé → patcher tous les citeurs dans le même commit ; tests via `make test [suite=…]` ; pas de merge sans signal utilisateur.

## CLARIFICATIONS
Pass A: none asked. The request leaves three choices open on purpose (rerank, triggers, `show` / `MEM_OUT_MAX` scope); they are put to the user at the design gate (STEP 1) and land here `[gated]`.
Q (design gate, with the measured facts: `find` probed on 10 projects, every live entry scored, 0.29 s worst; rerank measured only on the old ranking, its 22-prompt set no longer exists): what happens to the haiku rerank? / A: kept as is ("Garder tel quel"). [gated 2026-12-09]
Q (design gate, counts from labels.tsv post-fix: 95 of 137 labelled entries in one session of another repo; without it fresh 81 % n=26, idle 44 % n=9, keyword 43 % n=7; 42 of 94 irrelevant labels repeat an ID already injected earlier in the same session, after a compaction): what changes in the triggers? / A: "Stopper les répétitions": the three triggers stay; after a compaction an ID already injected in the session is not injected again (a /clear or a new session starts from zero); re-measure on the new engine. [gated 2026-12-09]
Q (design gate): restart the measurement sample for the new engine? / A: yes ("Oui, échantillon neuf"): each log record carries the engine that produced it; /memory-feedback counts only new-engine recalls in the precision and announces the 20-ask floor; no value of `thresholds.ts` changes. [gated 2026-12-09]
Q (design gate): the four `show` / `MEM_OUT_MAX` follow-ups in this run? / A: yes, as a task of its own ("Oui, une tâche à part"): `MEM_OUT_MAX` validation, reserve for the `show` rerun line, ID order, 5 locals. [gated 2026-12-09]
Q (design approval, 2026-12-09: the skill arguments say "au lieu de son propre parseur TS"): what moves to `find`? / A: design approved ("il me convient"): only the ranking moves; the mod's TS parser stays (it gives the injected lesson, the tool channel's known-error line and `memory_pending`); `find`'s coverage line is ignored by the mod; one `memory.sh` spawn per recall-only prompt, `index` and `find` run concurrently when a milestone note is due too; a failed or late `find` injects nothing (outcome `none`, `cands` 0) and warns once per session. Spec: `docs/superpowers/specs/2026-12-09-memory-engine-switch-design.md`. [gated 2026-12-09]
Q (written spec review, 2026-12-19): is the written spec approved? / A: yes ("ok la spec me convient, écris le plan"), with the four details it carries: `GATE1_FIX_AT` is removed from `lib/memory-feedback/thresholds.ts` (read by nothing once the predicate is the `engine` field; no value changes); `MEM_OUT_MAX` is validated on its form only (whole number, 1 to 7 digits, no leading zero; small values stay valid, an empty value means 28000); `show` reserves 1600 characters for its cut and rerun lines; a `labels.tsv` row or log record without `engine` counts as the earlier engine. [gated 2026-12-19]
Q (pass B, plan): text of the `MEM_OUT_MAX` refusal on stderr? / A: `memory: MEM_OUT_MAX must be a whole number of 1 to 7 digits, no leading zero`, without the received value. [gated 2026-12-19]
Q (pass B, plan): engine-log line when `memory.sh find` fails or runs past 2.5 s? / A: `memory: memory.sh find failed or timed out; recall skipped`, once per session. [gated 2026-12-19]

Q (plan gate, 2026-12-19, plan `docs/superpowers/plans/2026-12-09-memory-engine-switch.md` after challenge): approve the plan with its deviations (engine only on asks `find` ranked; `lib/memory-feedback-remind.sh` and its test in scope; rollback note; `/memory-feedback` embargo until Task 5)? / A: yes ("ok vas y"). [gated 2026-12-19]
Q (plan gate, security finding: redacted prompt words reach `find`'s argv, readable in /proc by local users): keep and document, or also drop words with a digit or over 20 characters? / A: delegated — default taken: keep as designed, documented in README and USAGE residuals. [gated 2026-12-19]

## ACCEPTANCE CRITERIA
1. Prompt recall candidates of the memory mod are ranked by `lib/memory.sh find`; the mod's own BM25 no longer ranks recall.
2. The fate of the haiku rerank is settled by the user at the design gate, and the code matches that answer.
3. The recall trigger setting (keyword, idle, fresh) is put to the user at the design gate; the code matches the answer; no value of `lib/memory-feedback/thresholds.ts` changes without a recorded user decision.
4. The `show` / `MEM_OUT_MAX` follow-ups are in or out of this run by the user's answer at the design gate, and the diff matches it.
5. A failing, slow or absent `memory.sh` never blocks or alters the user's prompt: the prompt passes unchanged and no recall is injected.
6. The feedback chain (`lib/memory-feedback`) still reads every log record the mod writes, old and new; its suite is green when bun is on PATH.
   CHECK: f=$(mktemp); PATH="$HOME/.bun/bin:$PATH" make test suite=lib/tests/memory-feedback.test.sh > "$f" 2>&1; r=$(tail -1 "$f"); n=$(command grep -c '^ 0 fail' "$f"); rm -f "$f"; [ "$r" = "all suites green" ] && [ "$n" = 1 ] && echo C6-OK
   EXPECT: C6-OK
   EVIDENCE: MET exit=0 marker-found :: C6-OK
7. The full `make test` has no new red suite (a red `lib/tests/memory-feedback.test.sh`, "bun not on PATH", is accepted).
   CHECK: f=$(mktemp); make test > "$f" 2>&1; r=$(command grep -E 'all suites green|suite\(s\) red:' "$f" | tail -1); rm -f "$f"; case "$r" in "all suites green"|"1 suite(s) red: lib/tests/memory-feedback.test.sh") echo C7-OK;; esac
   EXPECT: C7-OK
   EVIDENCE: MET exit=0 marker-found :: C7-OK
8. Every citer of the recall engine, triggers or thresholds (README, USAGE, CHANGELOG, mod manifest, skills, lib comments) says what the code does after the change.
9. The mod's own tests (`register.test.ts`, run by `claude plugin test` inside `lib/tests/mods.test.sh`) ran and passed, not skipped.
   CHECK: f=$(mktemp); make test suite=lib/tests/mods.test.sh > "$f" 2>&1; r=$(tail -1 "$f"); n=$(command grep -c '^PASS memory: plugin test passed$' "$f"); rm -f "$f"; [ "$r" = "all suites green" ] && [ "$n" = 1 ] && echo C9-OK
   EXPECT: C9-OK
   EVIDENCE: MET exit=0 marker-found :: C9-OK

10. [gated 2026-12-19] The mod spawns `memory.sh -C <root> find --limit 100 <redacted content words>`: no `--kind`, no spawn when no word is left; candidates keep find's order, EVAL / closed / unread / seen / recalled IDs dropped, 30 at most.
11. [gated 2026-12-19] A `find` that exits non-zero, runs late, has HOME unset or prints no `scored ` coverage line injects nothing and logs `memory: memory.sh find failed or timed out; recall skipped` once per session.
12. [gated 2026-12-19] After a `compact` start, no ID the prompt recall injected earlier in the session is injected again; `startup`, `clear` and session end forget them; the known-error line is unchanged.
13. [gated 2026-12-19] A prompt record carries `engine: 'find'` exactly when `find` ranked the ask; tool records carry none; `isLogRecord` accepts absent or `find` only.
14. [gated 2026-12-19] `labels.tsv` gains a 13th `engine` column; 12-column lines and both headers still read; prompt precision, triggers, miss share and the 20-ask floor read only `engine === 'find'` rows; `findAt` and `NEW: post-fix prompt sample reached (find engine, k/20 asks)` fire once; `closed` needs promptAt, toolAt and findAt; the reminder stays silent only with `"closed":true` and a `"findAt"` mark.
15. [gated 2026-12-19] `show` keeps 1600 characters for its cut and rerun lines, lists the rerun IDs in argument order stopping at the first that overflows 1400 characters, and has 5 locals; `show`, `find` and `since` refuse a `MEM_OUT_MAX` that is not 1 to 7 digits with no leading zero with `memory: MEM_OUT_MAX must be a whole number of 1 to 7 digits, no leading zero` on stderr, rc 2, empty stdout.
    CHECK: f=$(mktemp); make test suite=lib/tests/memory.test.sh > "$f" 2>&1; r=$(tail -1 "$f"); rm -f "$f"; [ "$r" = "all suites green" ] && echo C15-OK
    EXPECT: C15-OK
    EVIDENCE: MET exit=0 marker-found :: C15-OK
16. [gated 2026-12-19] No value of `lib/memory-feedback/thresholds.ts` changes; `GATE1_FIX_AT` is removed and nothing cites it.

## FILE SCOPE
- mods/memory/hooks/register.ts, mods/memory/hooks/register.test.ts, mods/memory/.claude-plugin/plugin.json
- lib/memory.sh, lib/tests/memory.test.sh (only if the design needs a `find` change or the `show` follow-ups are in)
- lib/memory-feedback/ (reader, metrics, labels, their tests; thresholds.ts only on a user decision)
- lib/tests/mods.test.sh
- lib/memory-feedback-remind.sh, lib/tests/memory-feedback-remind.test.sh ([gated 2026-12-19], plan gate)
- README.md, USAGE.md, CHANGELOG.md, ARCHITECTURE.md, skills/prune-memory/SKILL.md, skills/memory-feedback/SKILL.md (citers)
- docs/superpowers/specs/, docs/superpowers/plans/ (run artifacts), .claude/tasks/, .claude/memory/ (through memory.sh)
