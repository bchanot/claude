# CONTRACT — rtk-permissions
- date: 2026-12-04 | flow: feat | branch: feature/rtk-permissions
- status: active
- run-base: 170f42f

## REQUEST (verbatim — IMMUTABLE)
oui
(context, the /feat args as typed by the orchestrator from the user's go:)
Plan 1 (rtk) de .claude/tasks/plans/2026-12-03-config-audit-plans.md, avec les décisions utilisateur du 2026-12-04 en fin de fichier. Étape 0 faite (allow rtk git restreint dans ce dépôt). Étapes : 1) croisement des 56 refus « hook changed this call's input after auto mode reviewed it » contre les règles allow de chaque projet (le format échappé des transcripts a mis en échec un script rapide) ; 2) config rtk versionnée liée par link.sh avec grep_max_per_file=250 et grep_max_results=250, exclusions par chemin (.claude/memory, settings) dans le hook rtk-rewrite.sh (re-pin .rtk-hook.sha256, tester sur une copie) ; 3) permissionDecision seulement si le croisement montre que les allows ne suffisent pas, et alors demander à l'utilisateur ; 4) promouvoir en global uniquement les formes rtk lecture seule, retirer les 52 entrées mortes (rtk cat|head|tail, */rtk) ; 5) une ligne de doctrine sur `rtk recall H` ; 6) tests rtk-rewrite.test.sh + recensement des permissions rtk contre les ask push/merge.

## CLARIFICATIONS
Q: split (8 files > feat cap)? / A: two /feat runs. THIS run = steps 4, 5, 6 (permissions census). Next run = step 2 (fidelity: rtk config, link.sh, hook exclusions, sha, rtk-rewrite test). [gated 2026-12-04]
Q: step 1 result (first count 31/9 was wrong: split on `|` inside quotes; recounted quote-aware): 40 unique refused rewritten commands, 20 with an rtk segment matching no allow (rtk read 13, rtk git 2, rtk jq 2, rtk lint 2), 20 fully allowed yet refused (19 faunosteo). permissionDecision? / A: no; land the allows, re-measure later; the allowed-yet-refused case gets its own run. [gated 2026-12-04]
Q: `rtk git push|merge` typed directly matches no ask rule (classifier judges, no prompt). Add ask twins? / A: yes: `Bash(rtk git push *)`, `Bash(*/rtk git push *)`, `Bash(rtk git merge *)`, `Bash(*/rtk git merge *)` + a census requiring them. [gated 2026-12-04]
Q: rtk recall doctrine wording/place? / A: append to Workflow bullet "Root causes only…": "Output cut by `[+N hidden: rtk recall H]`: run `rtk recall H` before concluding on it." [gated 2026-12-04]
Q: bench new rules (LRN-256)? / A: bench the deny twins and the ask twins (headless, .claude/tasks/plans/2026-12-04-rtk-bench/); allows by census only. A rule lands only if every row naming it hits its want. `-delete` and `-exec rm` twins are not run (destructive shape): they share the proven `rtk find * -exec *` glob form. [gated 2026-12-04]
Note: the existing census lib/tests/push-guard.test.sh T62 already checks rtk read deny twins; new checks extend that suite (T64/T65), no new suite. [gated 2026-12-04]
Q: "52 dead entries"? / A: `*/rtk` twins are live (absolute form when rtk is off PATH, BLK-016): keep all of them and every deny. Replace only the `rtk cat|head|tail` allows (+ `*/rtk` twins) by `rtk read` allows. [gated 2026-12-04]

Q: (re-scope after challenge r1) rtk push/merge form? / A: user: plain deny (replaces the ask-twin answer): `rtk git push *`, `rtk git merge *` + `*/rtk` forms in permissions.deny; the hook never emits them (push rc 3, merge rc 1). [gated 2026-12-04]
Q: close live holes now (typed `rtk git branch -D`, `rtk diff a .env`, `rtk cat .env` — rtk cat falls through to system cat)? / A: yes, this run: remove the dead `rtk cat|head|tail` allows, generate deny twins for every plain deny whose command head keeps an rtk allow, census it. [gated 2026-12-04]
Q: new allows (rtk read/find/jq)? / A: out of this run; separate run after a hook-loaded bench; loosening = user's own edit (BDR-090 caveat). [gated 2026-12-04]
Note: oracles never spell a leading-`*` rtk twin in a command (LRN-194 b: the new deny would refuse the CHECK itself); presence is asserted inside the test file. [gated 2026-12-04]

## ACCEPTANCE CRITERIA
1. settings.json `permissions.allow` has no entry for `rtk cat`, `rtk head`, `rtk tail` (plain or `*/rtk`), and gains no new allow; `permissions.ask` unchanged; every pre-existing deny kept.
   CHECK: git show 170f42f:settings.json > "${TMPDIR:-/tmp}/s.old.$$" && jq -e --slurpfile o "${TMPDIR:-/tmp}/s.old.$$" '($o[0].permissions) as $p | (.permissions.allow - $p.allow | length == 0) and ([.permissions.allow[] | select(test("rtk (cat|head|tail) "))] | length == 0) and (.permissions.ask == $p.ask) and ($p.deny - .permissions.deny | length == 0) and (del(.permissions) == ($o[0] | del(.permissions)))' settings.json >/dev/null && echo C1-OK; rm -f "${TMPDIR:-/tmp}/s.old.$$"
   EXPECT: C1-OK
   EVIDENCE: MET exit=0 marker-found :: C1-OK
2. lib/tests/push-guard.test.sh gains T64 (the 4 rtk push/merge denies are present: rtk and `*/rtk` forms of `git push *` and `git merge *`) and T65 (every plain deny whose command head — first word, or `git <sub>` — has an rtk allow in the same settings has both its `rtk` and `*/rtk` deny twins), each with a flip fixture that must fail (comment "positive control"); the suite passes on the real settings.json.
   CHECK: f=$(mktemp); make test suite=lib/tests/push-guard.test.sh > "$f" 2>&1; grep -q "all suites green" "$f" && grep -c 'positive control' lib/tests/push-guard.test.sh | awk '$1>=2{print "C2-OK"}'; rm -f "$f"
   EXPECT: C2-OK
   EVIDENCE: MET exit=0 marker-found :: C2-OK
3. CLAUDE.global.md holds the `rtk recall` sentence of the [gated] clarification, stays at most 320 lines, and has no more lines over 80 characters (UTF-8 count) than before (3).
   CHECK: grep -q 'run `rtk recall H` before concluding' CLAUDE.global.md && [ "$(wc -l < CLAUDE.global.md)" -le 320 ] && [ "$(LC_ALL=C.UTF-8 awk 'length > 80' CLAUDE.global.md | wc -l)" -le 3 ] && echo C3-OK
   EXPECT: C3-OK
   EVIDENCE: MET exit=0 marker-found :: C3-OK
4. The full `make test` has no new red suite (a red `lib/tests/memory-feedback.test.sh`, "bun not on PATH", is accepted).
   CHECK: f=$(mktemp); make test > "$f" 2>&1; r=$(grep -E 'all suites green|suite\(s\) red:' "$f" | tail -1); rm -f "$f"; case "$r" in "all suites green"|"1 suite(s) red: lib/tests/memory-feedback.test.sh") echo C4-OK;; esac
   EXPECT: C4-OK
   EVIDENCE: MET exit=0 marker-found :: C4-OK
5. Every bench row in .claude/tasks/plans/2026-12-04-rtk-bench/results.tsv hits its want (rule rows: column 1 = column 3; control rows RAN) and ran in `auto`.
   CHECK: awk -F'\t' '$1!="control" && $1!=$3 {bad++} $1=="control" && $3!="RAN" {bad++} $6!="auto" {bad++} END {if (!bad && NR>0) print "C5-OK"}' .claude/tasks/plans/2026-12-04-rtk-bench/results.tsv
   EXPECT: C5-OK
   EVIDENCE: MET exit=0 marker-found :: C5-OK

## FILE SCOPE
settings.json, CLAUDE.global.md, lib/tests/push-guard.test.sh, .claude/tasks/plans/2026-12-04-rtk-bench/tighten.jq (new)
(bench artifacts under .claude/tasks/plans/2026-12-04-rtk-bench/, written by the orchestrator)
