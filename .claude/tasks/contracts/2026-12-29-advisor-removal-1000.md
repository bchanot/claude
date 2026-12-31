# CONTRACT — advisor-removal
- date: 2026-12-29 | flow: ship-feature | branch: feature/advisor-removal
- status: active
- run-base: 82112102

## REQUEST (verbatim — IMMUTABLE)
Lot 2 du chantier Context & Performance : fin d'Advisor et relecture indépendante, obligatoire et bornée, des constats majeurs rejetés. Branche : feature/advisor-removal, depuis develop, dans CE worktree (le checkout principal sert toutes les sessions ouvertes : ne jamais y écrire ni y changer de branche ; chemins absolus ou sous-shell, jamais de cd nu).

Lire d'abord, dans cet ordre, ces documents qui ne sont pas sur develop :
git show chore/context-performance-audit:docs/context-performance/11-vague-1.md (règles communes, fichiers réservés, brief du lot 2)
git show chore/context-performance-audit:docs/context-performance/06-roadmap.md (lot 2, conditions d'intégration)
git show chore/context-performance-audit:docs/context-performance/03-advisor.md
git show chore/context-performance-audit:docs/context-performance/08-orchestrate.md

Décisions déjà prises par l'utilisateur, à ne pas redemander : Advisor est retiré, sans remplacement appel pour appel et sans nouvelle dépendance ; la relecture bornée suit 08-orchestrate.md ; développement, tests, relectures et commits sur la branche autorisés.

Exigences de l'utilisateur pour ce lot :
- Avant TOUTE modification d'un test, présenter la liste nominative des tests supprimés, remplacés ou réécrits, avec la raison et la couverture restante, et attendre son accord. Le faire en même temps que la validation du plan.
- Aucune diminution silencieuse des exigences ou des protections.
- Mesurer aussi le coût des nouveaux contrôles, pour l'économie nette. La référence privée, à lire seulement et à ne jamais versionner ni citer dans le dépôt : [path withheld here, by this very sentence] (LISEZMOI.md, indicateurs.json, scripts/).
- settings.json : ne rien modifier avant d'avoir montré le diff exact (hook SubagentStart d'Advisor, ligne advisorModel) et reçu son accord. Les modifications locales non enregistrées du checkout principal sont ses préférences : les laisser intactes, ainsi que ses deux stash.
- Regrouper les questions, seulement celles qui demandent vraiment son avis.
- Aucune fusion, aucune modification de main, aucun déploiement, aucune installation. Le lot s'arrête prêt à fusionner, avec un bilan : avant et après, écarts, critères non satisfaits, risques restants.

## CLARIFICATIONS
[gated 2026-12-30] The user approved the recalibrated plan and its four recommended choices:
- the challengers keep their 20-call reading bound;
- the re-read covers the plan challenge, the code reviews and the subagent-driven-development reviews;
- criterion 2: the five files of lot 4 that read the past cost of the tool (`docs/MEASURES.md`, `lib/measures/{extract,indicators,names}.py`, `lib/tests/measures_test.py`) count as history: the sentence of the criterion means today's use, not the past;
- the user's own uncommitted settings are never committed by this lot: the preferences lot is merged first (plan, Task 5, Step 0).
[gated 2026-12-30] Test changes: the table "Test changes" of the plan is the approved list, as far as it keeps the guarantees that do not depend on Advisor. Any other removed, replaced or rewritten test is a gap.
[gated 2026-12-30] `settings.json`: the 12-line removal of the plan, Task 5, Step 1 (hook SubagentStart of Advisor, `advisorModel`), in this isolated copy only. No other key, no active setting before the merge.
[gated 2026-12-30] floor-guard: DELETED_TEST lib/tests/subagent-advisor.test.sh, DELETED_TEST lib/memory-feedback/advisor.test.ts and ASSERT_DROP mods/model-router/hooks/register.test.ts are authorized (user, 2026-12-30). Nothing else is.
[gated 2026-12-30] Kept whatever happens: independent checks, contracts, security checks, the bounded re-read of rejected major findings. The net saving is measured with the cost of the new checks, reported to the user only.
[gated 2026-12-31] « Je valide provisoirement le regroupement jusqu'à cinq constats par relecture indépendante. Chaque constat doit conserver son propre verdict, ses justifications et son niveau d'incertitude. » « Ne modifie pas davantage le périmètre actuel du lot 2 pour cette optimisation » (context of the agents: lot 10).
[gated 2026-12-31] The user's words of 2026-12-30 on the tests, in full: « J'accepte le retrait des mécanismes spécifiques à Advisor et les adaptations des tests prévues au plan, dans la mesure où elles conservent les garanties indépendantes d'Advisor. »

## ACCEPTANCE CRITERIA
1. The full suite is green, one named exception apart: `T6c` of `run-reconcile.sh`, red on the untouched tree in any worktree because it looks for a vendored skill Git ignores.
   CHECK: D=$(mktemp -d); L=$(bash -c "ls $(make -pn test 2>/dev/null | sed -n 's/^SUITES = //p')"); H='gitflow-test|/mods\.|floor-guard|/memory\.|session-digest|guardrails-scan'; { echo "$L" | grep -E "$H"; echo "$L" | grep -vE "$H"; } | D="$D" xargs -P 6 -I{} sh -c 'make test suite="$1" >"$D/$(echo "$1" | tr / _).log" 2>&1 || echo "$1" >>"$D/red"' _ {}; touch "$D/red"; if [ ! -s "$D/red" ]; then echo SUITE-OK; elif [ "$(cat "$D/red")" = lib/tests/run-reconcile.sh ] && [ "$(grep -h 'RED   ✗' "$D"/*reconcile*.log)" = 'RED   ✗ T6c path absent' ]; then echo SUITE-OK; else cat "$D/red"; exit 1; fi
   EXPECT: SUITE-OK
   EVIDENCE: pending
2. No file of the repository still tells anyone to call, allow, forbid, trace or measure the Advisor tool, history apart (CHANGELOG, `.claude/memory`, `.claude/tasks`, `.claude/audits`, frozen fixtures).
   CHECK: make test suite=lib/tests/advisor-removed.test.sh
   EXPECT: all suites green
   EVIDENCE: pending
3. The bounds of the re-read hold in forced trials: agent failing once then twice, undecidable, third re-read, second re-read of one finding, six rows, security finding batched.
   CHECK: make test suite=lib/tests/rejections.test.sh
   EXPECT: all suites green
   EVIDENCE: pending
4. The model-router no longer prepends the Advisor note, and its whole suite passes.
   CHECK: ! grep -qi advisor mods/model-router/hooks/register.ts && make test suite=lib/tests/mods.test.sh
   EXPECT: all suites green
   EVIDENCE: pending
5. `settings.json` differs from develop by the two approved removals and nothing else.
   CHECK: B=$(git merge-base develop HEAD); diff <(git show "$B":settings.json | jq -S 'del(.advisorModel) | del(.hooks.SubagentStart)') <(jq -S . settings.json) && git diff --numstat "$B" -- settings.json | awk '$1 == 0 && $2 == 12 { print "SETTINGS-EXACT" }'
   EXPECT: SETTINGS-EXACT
   EVIDENCE: pending
6. Wherever a checking agent returns a graded finding on the run's own work (challenge phase, code review, subagent-driven-development reviews; the exact reach is settled at the STEP 3 gate), each major finding answered otherwise than by a fix goes through `lib/rejected-findings.md`, and the summary the user reads shows it.
7. No protection is lost silently: each rule that lived inside an Advisor paragraph and is not about Advisor still stands somewhere, with a lock; each moment where Advisor was called has one line naming what still checks it, or saying that nothing does.
8. Only the tests of the list the user approved are removed, replaced or rewritten.
9. Nothing private enters the repository: no transcript, private project name, personal path, individual time, identifier, nor any figure taken from the private reference.
10. No file reserved to another lot is touched (`lib/floor-guard.sh`, provider gate, measures and retention).
   CHECK: git diff --name-only develop...HEAD | grep -E '^lib/(floor-guard|provider|measures|project)|deepseek-delegate|^lib/gitflow' && exit 1; echo NOT-TOUCHED
   EXPECT: NOT-TOUCHED
   EVIDENCE: pending
11. The re-read agent, tried for real on a wrong rejection, a right one and one that nothing in the code can settle, answers upheld, confirmed and undecidable; the cost of each try is measured.

## FILE SCOPE
New: lib/rejections.sh, lib/rejected-findings.md, agents/rejection-reviewer.md, lib/tests/rejections.test.sh, lib/tests/advisor-removed.test.sh.
Removed: hooks/subagent-advisor.sh, lib/tests/subagent-advisor.test.sh, lib/memory-feedback/advisor.ts, lib/memory-feedback/advisor.test.ts.
Changed: CLAUDE.global.md, README.md, USAGE.md, ARCHITECTURE.md, CHANGELOG.md, settings.json, lib/{effort-shift,challenge-plan,verify-secure-loop,model-gate}.md, lib/memory-feedback/{reader.ts,reader.test.ts}, mods/model-router/{routing.json,hooks/register.ts,hooks/register.test.ts}, agents/*.md, skills/{feat,bugfix,hotfix,ship-feature,init-project,a11y,guardrails,audit-delta,tour,release-candidate,onboard,code-clean,harden,memory-feedback,orchestrate}/, skills/pack-seo/skills/{seo,geo}/SKILL.md, skills/pack-web-validate/skills/web-validate/SKILL.md, lib/tests/{plan-challenger,loops-light,orchestrate-skill,model-routing,security-auditor}.test.sh.
Artifacts: docs/superpowers/plans/, .claude/tasks/.
