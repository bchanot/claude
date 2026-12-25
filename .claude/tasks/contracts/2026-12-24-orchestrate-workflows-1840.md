# CONTRACT — orchestrate-workflows
- date: 2026-12-24 | flow: ship-feature | branch: feature/orchestrate (worktree .claude/worktrees/orchestrate)
- run-base: 3bfbc08
- supersedes: 2026-12-24-orchestrate-1535.md
- status: active

## REQUEST (verbatim — IMMUTABLE)
Messages 1 and 2 (2026-12-24): in `2026-12-24-orchestrate-1535.md` § REQUEST, still binding.

### Message 5 (2026-12-24, orchestrator above the existing workflows)
Précision importante concernant l'architecture de /orchestrate.

Je souhaite vérifier un point avant la finalisation de cette
nouvelle méthode.

Mon environnement possède déjà plusieurs skills qui sont eux-mêmes
des orchestrateurs complets, notamment :

- /init-project
- /ship-feature
- /feat
- /bugfix
- /hotfix
- Et les autres workflows existants que tu identifieras.

Ces skills réalisent déjà beaucoup de travail :

- Interview utilisateur.
- Analyse du besoin.
- Exploration du projet.
- Proposition et challenge des solutions.
- Spécifications.
- Contrats.
- Planification.
- Développement.
- Tests.
- Vérification de conformité.
- Relecture indépendante.
- Sécurité.
- Challengers.
- Corrections.
- Documentation.
- Mémoire.
- Gitflow.
- Validations humaines.

Je veux absolument conserver toute cette méthodologie.

Le nouveau /orchestrate doit constituer un niveau d'orchestration
supérieur, chargé d'organiser plusieurs workflows existants en
parallèle et de gérer leurs interactions.

Il ne doit pas remplacer, simplifier ou réimplémenter leurs
processus internes.

============================================================
1. AUDIT DES WORKFLOWS EXISTANTS
============================================================

Analyse tous mes skills d'orchestration existants.

Pour chacun, identifie :

- Son déclencheur.
- Son périmètre.
- Ses étapes obligatoires.
- Ses étapes facultatives.
- Les agents qu'il sollicite.
- Ses challengers.
- Ses contrats.
- Ses validations.
- Ses contrôles.
- Ses interactions avec Git.
- Ses écritures dans la mémoire.
- Ses conditions d'arrêt et de reprise.

Présente-moi une matrice de compatibilité entre ces workflows
et /orchestrate.

Je veux savoir précisément quelles étapes sont conservées,
centralisées, adaptées ou éventuellement incompatibles.

============================================================
2. RÉUTILISATION DES WORKFLOWS
============================================================

Lorsqu'une tâche est identifiée, /orchestrate doit sélectionner
le workflow existant qui correspond à sa nature.

Exemples à confirmer selon mes règles actuelles :

- Initialisation d'un projet : /init-project.
- Fonctionnalité complexe : /ship-feature.
- Fonctionnalité classique : /feat.
- Correction : /bugfix.
- Correction urgente : /hotfix.

Une grosse fonctionnalité ne doit pas être réduite à un simple
appel à l'agent feater si /ship-feature impose des étapes
supplémentaires.

De même, appeler directement bugfixer ne suffit pas si /bugfix
possède une méthodologie plus complète.

Je veux conserver la logique et les garanties de chaque workflow.

============================================================
3. RESPONSABILITÉS DE /ORCHESTRATE
============================================================

Le nouveau skill doit principalement apporter :

- La détection des tâches parallélisables.
- La gestion des dépendances.
- La répartition des responsabilités.
- La création et la gestion des worktrees.
- La coordination des différents workflows.
- La gestion des ressources.
- La prévention des conflits.
- La centralisation des questions.
- Le suivi de l'avancement.
- La reprise après interruption.
- L'intégration progressive.
- Les tests entre fonctionnalités.

Il doit déléguer autant que possible la méthodologie de réalisation
aux workflows déjà existants.

Évite d'avoir deux sources de vérité pour une même procédure.

Si je modifie demain /ship-feature ou /bugfix, je souhaite que
/orchestrate bénéficie naturellement de cette évolution sans devoir
maintenir une seconde copie de leur fonctionnement.

============================================================
4. COMPATIBILITÉ AVEC LES LIMITES DE CLAUDE CODE
============================================================

Je comprends que certains workflows nécessitent la conversation
principale pour les questions utilisateur, les contrats,
les décisions et certaines délégations.

Si l'exécution intégrale d'un workflow dans un sous-agent est
techniquement impossible ou peu fiable, adapte son mode d'exécution.

L'orchestrateur principal peut porter les étapes qui nécessitent
ses capacités et déléguer les autres.

Dans ce cas, assure-toi que chaque étape obligatoire du workflow
d'origine est réellement exécutée.

Documente les différences et explique les éventuelles limitations.

Ne considère jamais qu'un workflow est respecté simplement parce
que son agent de développement a été utilisé.

============================================================
5. INTERVIEWS ET VALIDATIONS
============================================================

Si plusieurs fonctionnalités nécessitent une interview,
l'orchestrateur doit pouvoir regrouper les questions pertinentes
sans perdre les exigences propres à chaque workflow.

Les questions communes ne doivent être posées qu'une fois.

La réponse doit être transmise aux tâches concernées.

Si une fonctionnalité attend ma réponse, les autres peuvent
continuer dans leur périmètre autorisé.

Conserve les validations humaines obligatoires de chaque workflow.

============================================================
6. UTILISATION CLASSIQUE ET PARALLÈLE
============================================================

Je souhaite conserver le fonctionnement actuel lorsque j'utilise
directement :

/feat
/ship-feature
/bugfix
/hotfix
/init-project

Ces commandes doivent continuer à fonctionner indépendamment
de /orchestrate.

Je souhaite également pouvoir demander à un workflow existant
de paralléliser ses propres tâches indépendantes lorsque cela
est pertinent.

Évite les appels récursifs entre orchestrateurs et les doubles
exécutions des mêmes étapes.

============================================================
7. TESTS DE NON-RÉGRESSION
============================================================

Ajoute des scénarios représentatifs permettant de vérifier :

- Une fonctionnalité classique avec /feat.
- Une grosse fonctionnalité avec /ship-feature.
- Un correctif avec /bugfix.
- Plusieurs workflows différents exécutés en parallèle.
- Une fonctionnalité nécessitant une interview.
- Une fonctionnalité nécessitant un challenger.
- Un défaut détecté par une relecture.
- Une validation humaine en attente pendant qu'un autre lot avance.
- Une reprise après interruption au milieu d'un workflow.

Compare les garanties obtenues avec celles du fonctionnement
classique de chaque skill.

Je souhaite notamment vérifier qu'aucune étape obligatoire,
aucun challenger, aucun contrôle de sécurité et aucune validation
ne disparaissent à cause du parallélisme.

============================================================
8. SUITE
============================================================

Continue les vérifications déjà en cours.

Intègre cette exigence à ton audit et à ton plan actuel.

Avant la fusion finale, présente-moi la matrice de compatibilité
et les éventuels ajustements nécessaires.

Si ton implémentation actuelle respecte déjà ces principes,
démontre-le simplement.

Si des adaptations sont nécessaires, propose-les sans remettre
en cause les travaux déjà validés.

Mon objectif est de conserver toute la qualité de mon environnement
actuel tout en ajoutant la capacité de faire avancer plusieurs
développements simultanément.

### Message 6 (2026-12-24, go)
Oui, je t'autorise à lancer les adaptations et les quatre corrections dans le worktree isolé, sans aucune fusion.

Je valide notamment :

- La correction du retour sur develop après une fusion refusée.
- La détection des agents disparus après une pause ou une interruption.
- La correction de floor-guard sans affaiblissement de la détection des suppressions de tests.
- La résolution du problème de git stash partagé de bugfixer.
- Le mode « lot » de hotfixer.
- Les adaptations nécessaires de /ship-feature et /init-project.
- Les adaptations ciblées des autres workflows identifiés dans ton audit.

Je maintiens les exigences suivantes.

1. Rétrocompatibilité

Tous les workflows existants doivent continuer à fonctionner normalement lorsqu'ils sont appelés individuellement, en dehors de /orchestrate.

2. Conservation des méthodologies

Le mode parallèle doit conserver les interviews, challenges, contrats, plans, contrôles, agents spécialisés, tests, relectures, validations et règles de sécurité applicables à chaque workflow.

Évite toute duplication de leur logique métier ou de leurs procédures.

3. Isolation Git

Aucun agent ne doit pouvoir récupérer, restaurer, modifier ou supprimer accidentellement le travail d'un autre agent.

Vérifie particulièrement les états Git partagés entre worktrees, les stash, les références, les branches et les opérations interrompues.

4. Reprise

Teste également les reprises après pause volontaire, interruption brutale, disparition d'un agent, refus d'une permission et nouvelle session.

5. Tests et autonomie

Tu peux réaliser les corrections nécessaires dans le périmètre validé et relancer les contrôles sans me redemander mon accord pour chaque défaut découvert.

Si une modification nécessite un changement important de comportement d'un workflow classique ou une réduction des protections existantes, demande-moi avant.

6. Bilan final

Avant la fusion, présente-moi :

- La matrice de compatibilité des workflows existants.
- Les modifications réellement apportées à chacun.
- Les résultats des tests classiques et parallèles.
- Les limites restantes.
- Les commandes et formulations naturelles disponibles.
- Un exemple concret d'orchestration sur Routine.
- La procédure de reprise après interruption.

Continue jusqu'au bilan final, sans fusionner, publier ni déployer.

### Message 7 (2026-12-25, guard and rest of the checks)

Oui, je t'autorise à créer lib/tests/worktree-guard.test.sh et à lancer make test.

Je valide les corrections du garde Git et la documentation de ses limites.

Le choix de /hotfix pour les deux bugs me paraît cohérent avec mes conventions existantes. Conserve les règles de routage actuelles et leurs seuils.

Continue les vérifications, notamment la conservation intégrale des workflows existants et la parallélisation de plusieurs fonctionnalités complexes.

Tu peux créer les fichiers de tests nécessaires et corriger les défauts relevant du périmètre validé sans me redemander mon autorisation à chaque fois.

Continue jusqu'au bilan final, sans fusionner, publier ni déployer.

### Message 8 (2026-12-25, decisions and conditional go for the merge)

Je valide l'architecture générale de /orchestrate et les résultats des essais présentés.

J'ai également pris connaissance de ORCHESTRATE.md et du rapport détaillé des scénarios.

La conservation des workflows existants, des interviews, des challengers, des contrats, des contrôles et des relectures correspond à mes attentes.

Je valide les décisions suivantes.

1. Critères

Je valide les reformulations des critères 5 et 8.

Je valide également le principe du critère 11 avec la lecture dynamique des workflows.

Vérifie toutefois qu'une nouvelle étape obligatoire ajoutée ultérieurement à un workflow est effectivement détectée et que son absence de preuve empêche de considérer le lot comme terminé.

Je souhaite que les évolutions futures de mes workflows soient naturellement prises en compte par l'orchestrateur.

Pour les prochaines évolutions, conserve une trace explicite des modifications significatives des critères d'acceptation et signale-les avant de considérer le contrat comme conforme.

2. Shellcheck

Je valide les directives shellcheck disable ajoutées aux tests, sous réserve qu'elles soient ciblées, justifiées et limitées aux cas nécessaires.

3. Mémoire

Je valide l'ensemble des décisions et apprentissages proposés.

Tu peux les inscrire dans la mémoire du projet.

4. Nettoyage des worktrees

Je souhaite une dernière précaution concernant le nettoyage.

Un dossier ignoré nommé build/ ou dist/ peut potentiellement contenir autre chose que des fichiers reconstruisibles.

Vérifie que la procédure de nettoyage limite raisonnablement ce risque.

En cas de doute sur la présence de fichiers personnels, de configurations, de bases de données, de secrets ou de travail non récupérable, conserve le worktree et signale-le.

Le nettoyage ne doit jamais être prioritaire sur la préservation des données.

5. Niveau de parallélisme

Je conserve les limites initiales de quatre exécutants simultanés et huit agents au total.

Ces limites restent des maximums.

Adapte naturellement le parallélisme aux ressources, aux dépendances et au coût du travail.

Je souhaite pouvoir privilégier la rapidité lorsque je demande explicitement une orchestration parallèle, tout en évitant les agents inutiles.

6. Dernière vérification ciblée

Les dernières corrections issues de la revue de code n'ayant pas été relues, effectue une relecture indépendante ciblée de ces corrections et des éventuels ajustements supplémentaires.

Il n'est pas nécessaire de recommencer l'intégralité des campagnes de scénarios déjà validées si les modifications ne les concernent pas.

Vérifie également que la configuration classique reste pleinement fonctionnelle lorsque l'orchestration est inactive.

7. Autorisation de fusion

Je t'autorise à finaliser les ajustements précédents, à enregistrer les entrées mémoire puis à fusionner feature/orchestrate dans develop avec la procédure Gitflow habituelle et à pousser develop sur origin, sous les conditions suivantes :

- Les autres sessions Claude Code concernées sont réellement inactives.
- Aucun défaut important non résolu ne subsiste.
- Les contrôles concernés sont satisfaisants.
- Mes modifications personnelles de settings.json et routing.json sont préservées conformément à BDR-131.
- Aucun autre projet applicatif n'est modifié.

Si une autre session est encore active, attends sa mise au repos avant l'activation.

Après la fusion :

- Restaure et vérifie mes réglages personnels.
- Vérifie l'état de develop et sa synchronisation avec origin.
- Relance les contrôles globaux pertinents.
- Vérifie que le skill /orchestrate est effectivement accessible depuis une nouvelle session.
- Vérifie que les workflows classiques restent accessibles.
- Confirme-moi la procédure exacte pour commencer à utiliser cette nouvelle configuration dans Routine.

Conserve les limites connues dans la documentation et le backlog.

La première intégration interactive réelle sera réalisée sous ma supervision.

Aucune modification de main et aucun déploiement.

### Message 10 (2026-12-25, criteria 4 and 9 accepted, go for the end of the procedure)

Oui, je valide les deux reformulations des critères 4 et 9.

Pour le critère 4, conserve les règles de détection existantes
et inscris au backlog les fausses alertes restantes dans
les situations avec plusieurs ancêtres communs.

Pour le critère 9, je valide également l'application du
contrôle des critères modifiés aux workflows classiques.

Tu peux maintenant terminer la procédure annoncée :

- Vérification finale de conformité.
- Vérification que les autres sessions sont au repos.
- Préservation de mes modifications personnelles.
- Fusion dans develop selon la procédure Gitflow.
- Restauration et vérification de mes réglages personnels.
- Contrôles après fusion.

Vérifie également après activation :

- Que /orchestrate est effectivement accessible.
- Que le routage naturel reconnaît les demandes de travail
  parallèle.
- Que les workflows classiques restent utilisables
  indépendamment.
- Que les hooks et protections sont correctement chargés.
- Que le routage de modèles et d'efforts existant est
  toujours actif.
- Que mes réglages d'autocompaction sont conservés.

Je confirmerai le finish à l'écran.

Aucune modification de main, aucun déploiement.

(message 9, 2026-12-25: go for lib/floor-guard.sh and its suite, see CLARIFICATIONS)

## CLARIFICATIONS
Q: Which design? / A: the plan shown before message 6 (plan-for-review.md): the main loop runs each workflow from its live SKILL.md, native isolation kept, the executor commits on its lot's branch before the gates, "Commit now?" asked after the gates as "keep this fix?", a failed hotfix is a dropped lot, registry writes and doc sync centralised after the merge, finish through the tested assembly. [gated 2026-12-24]
Q: Autonomy? / A: defects inside the scope are fixed without asking; a large behaviour change of a classic workflow or a weaker protection is asked first. No merge, no publication, no deployment. [gated 2026-12-24]
Q: Which worktrees does worktree-remove free although locked or detached? / A: a lock whose agent is dead or that the orchestrator itself set ("orchestrate <lot>"), and a detached HEAD holding only commits written by `assemble`. Everything else locked or unheld is kept. [gated 2026-12-24, part of the plan approved by message 6]
Q: shellcheck directives in test files? / A: the usual `disable` lines of the suites (SC1091, SC2013, SC2016, SC2034, SC2086: deferred evals, literal single quotes) are accepted in lib/gitflow-test.sh and lib/tests/*.test.sh. They silence no security rule. [orchestrator, internal; accepted by the user 2026-12-25 as long as each is targeted, justified and needed: message 8 § 2]

Q: The confirmation challenge left four serious findings (lost final review in a relay, `review` verdict required on the tip, no suite run for a contract without a suite criterion, guard silent towards the main checkout)? / A: all four fixed in the plan, each one strengthens a guarantee; message 6 § 5 allows fixes inside the validated scope without asking. [gated 2026-12-24, message 6]

CHANGED: criterion 5, commit ad54280, 2026-12-24 / was: "... `steps <workflow> [<lot>]` reads the step headings of the live SKILL.md, and `check` refuses a `ready` lot whose ledger misses one." / why: said in full what `check` names, nothing dropped / accepted by the user 2026-12-25, message 8 § 1 [gated]
CHANGED: criterion 8, commit ad54280, 2026-12-24 / was: "No agent can take, restore, change or delete the work of another one through shared Git state: ... inside a `.claude/worktrees/` worktree a guard refuses the commands that write what all worktrees share ...; outside such a worktree the guard says nothing." / why: a guard that reads the text of a command stops accidents, it proves nothing against every form / accepted by the user 2026-12-25, message 8 § 1 [gated]
CHANGED: criterion 11, commit ad54280, 2026-12-24 / was: "... the matrix is in the repo and a test fails when a workflow gains a step the matrix does not list." / why: the step table is read live instead, a new step is listed and due with no edit / accepted by the user 2026-12-25, message 8 § 1, with criterion 15 as condition [gated]
Q: What does message 8 add? / A: criteria 15 to 19 below, FILE SCOPE extended to lib/contract-interview.md and its suite. [gated 2026-12-25]
Q: floor-guard fix after two automatic refusals to the executor? / A: the user allows lib/floor-guard.sh and its suite to be changed in the isolated worktree, with the test that creates and drops 1000 empty files in a throwaway repository; detection rules unchanged; no temporary file left, errors included. [gated 2026-12-25]
Q: floor-guard reports a SUPPRESS on this very contract? / A: it is the sentence of message 8 § 2 copied word for word, prose that names the directive and silences nothing; REQUEST is immutable. [orchestrator, internal]
CHANGED: criterion 4, 2026-12-25 / was: "`lib/floor-guard.sh`: no false DELETED_TEST when the base moved ahead; a test really deleted on the branch, or lost while merging the base into it, is reported in every history, two merge bases included." / why: three reviews in a row found the special treatment of several merge bases hiding real findings; that rare history now behaves exactly as on develop, a false alarm instead of a silence / accepted by the user 2026-12-25, message 10, detection rules kept, remaining false alarms in TODO.md [gated]
CHANGED: criterion 9, 2026-12-25 / was: "Classic use: skills feat, bugfix and hotfix are byte-identical to develop; ship-feature and init-project only gain the relay paragraph; the agents only gain text inactive without `LOT:` or `AT:`, plus the stash-free negative control of bugfixer." / why: message 8 § 1 asks for changed criteria to be traced and shown before a contract is called met; that text of the verifier is active in classic runs too / accepted by the user 2026-12-25, message 10, in classic workflows too [gated]

## ACCEPTANCE CRITERIA
1. `gitflow.sh start <type> <name> [--at <commit>]` works inside a linked worktree, never moves the base, refuses a dirty tree; in the main checkout it behaves as before; no pre-existing gitflow test is edited.
   CHECK: make test suite=lib/gitflow-test.sh 2>&1 | tail -1
   EXPECT: all suites green
   EVIDENCE: MET exit=0 marker-found :: all suites green
2. `gitflow.sh worktree-remove <path>` loses nothing: it refuses the main worktree, a live or foreign lock, an operation in progress, modified or untracked files, ignored files outside the rebuildable list (first ten named, the others counted), unheld or unpushed commits; the exceptions are those of the CLARIFICATIONS. Never --force, never a branch deletion; the rebuildable folders it drops are named.
3. `gitflow.sh assemble <branch>...` prints the commit the ordered real `finish` runs would produce on develop, same tree and same conflicts, and changes no ref, worktree, index or remote.
4. `lib/floor-guard.sh`: no false DELETED_TEST when the base moved ahead of a branch with one merge base; with several, the findings are those of develop's version, false alarms included; a test really deleted on the branch, or lost while merging the base into it, is reported in every history. A failed or cut read is never `clean`, no temporary file is left.
   CHECK: make test suite=lib/tests/floor-guard.test.sh 2>&1 | tail -1
   EXPECT: all suites green
   EVIDENCE: MET exit=0 marker-found :: all suites green
5. `lib/orchestration.sh`: a second live session cannot claim; `check` reports every drift, a stopped agent behind a lot said running included, whatever the lock; snapshot misses nothing silently; a state file tracked by Git is refused; `steps [<workflow>]` prints the steps of the live SKILL.md with their treatment in a lot; `check` names, for a `ready` lot, each step without proof and each verdict of that workflow missing or not on the tip, and for an `integrated` lot each postponed step still due.
   CHECK: grep -q missing-check lib/tests/orchestration.test.sh && make test suite=lib/tests/orchestration.test.sh 2>&1 | tail -1
   EXPECT: all suites green
   EVIDENCE: MET exit=0 marker-found :: all suites green
6. skills/orchestrate holds no copy of a workflow method: no table of gates, no challenge rule, no executor method. It picks an existing workflow per lot, runs its live steps, and states only the place, the state, the order, the shared steps and the integration. The eight verbs and the rules of messages 1 and 2 still hold.
   CHECK: [ ! -e skills/orchestrate/references/brief-review.md ] && [ ! -e skills/orchestrate/references/brief-executor.md ] && make test suite=lib/tests/orchestrate-skill.test.sh 2>&1 | tail -1
   EXPECT: all suites green
   EVIDENCE: MET exit=0 marker-found :: all suites green
7. A new session in a project whose state file is active or paused sees one `orchestration:` line, `--resume` included; without the file the banner is the same as before.
   CHECK: make test suite=lib/tests/session-digest.test.sh 2>&1 | tail -1
   EXPECT: all suites green
   EVIDENCE: MET exit=0 marker-found :: all suites green
8. An agent does not take, restore, change or delete the work of another one by accident through shared Git state: bugfixer never uses `git stash`; while an orchestration is claimed, a guard refuses to a sub-agent working under `.claude/worktrees/` the listed commands that write what all worktrees share (stash stack, other branches, other worktrees, shared config) or another folder; it says nothing to the main conversation, without a claim, or elsewhere. Its misses are listed in its header.
   CHECK: make test suite=lib/tests/worktree-guard.test.sh 2>&1 | tail -1
   EXPECT: all suites green
   EVIDENCE: MET exit=0 marker-found :: all suites green
9. Classic use: skills feat, bugfix and hotfix are byte-identical to develop; ship-feature and init-project only gain the relay paragraph; the agents only gain text inactive without `LOT:` or `AT:`, plus the stash-free negative control of bugfixer, and the changed-criteria check of the verifier (criterion 17).
   CHECK: for s in feat bugfix hotfix; do git diff --quiet 3bfbc08 -- skills/$s || exit 1; done; for s in ship-feature init-project; do git diff --numstat 3bfbc08 -- skills/$s/SKILL.md | awk '{ if ($2 > 0 || $1 > 12) exit 1 }' && grep -q '/orchestrate' skills/$s/SKILL.md || exit 1; done; echo C9-OK
   EXPECT: C9-OK
   EVIDENCE: MET exit=0 marker-found :: C9-OK
10. settings.json only gains `worktree.baseRef: "head"` and the wiring of the new guard; no deny, ask, allow, autoMode or existing hook line changes. CLAUDE.global.md is unchanged.
   CHECK: bash .claude/tasks/contracts/2026-12-24-orchestrate-settings.sh
   EXPECT: C10-OK
   EVIDENCE: MET exit=0 marker-found :: C10-OK
11. Every workflow of the user is in a compatibility matrix (docs/ORCHESTRATE.md); for those that can be a lot, `orchestration.sh steps` prints it step by step from the live SKILL.md (kept, once, central, adapted), so a step added tomorrow is listed with no edit; a test fails when `references/steps.md` names a step that no longer exists.
   CHECK: make test suite=lib/tests/orchestrate-steps.test.sh 2>&1 | tail -1
   EXPECT: all suites green
   EVIDENCE: MET exit=0 marker-found :: all suites green
12. Observed in fresh sessions on throwaway repos: the nine scenarios of message 5 § 7, with a classic run and a lot run of the same request compared step by step for feat, bugfix and ship-feature; two bugfix lots at once; the resumes of message 6 § 4 (voluntary pause, sudden kill, lost agent, refused permission, new session); a declined merge leaves the main checkout on develop. What could not be run is named.
13. README.md, USAGE.md and CHANGELOG.md describe the method as it now works.
14. The full suite is green.
   CHECK: bash .claude/tasks/contracts/2026-12-24-orchestrate-suite.sh
   EXPECT: C13-OK
   EVIDENCE: MET exit=0 marker-found :: C13-OK
15. A step added later to a lot workflow is due with no edit, whatever the usual form of its heading (dash, dot, other level, id used twice, inserted with a renumbering), and so is a gate added to the workflow or to `lib/verify-secure-loop.md`: `check` refuses the `ready` lot and names what lacks its proof, on copies of the real workflows. [gated 2026-12-25]
   CHECK: make test suite=lib/tests/orchestrate-steps.test.sh && echo C15-OK
   EXPECT: C15-OK
   EVIDENCE: MET exit=0 marker-found :: == lib/tests/orchestrate-steps.test.sh PASS rc feat PASS rc bugfix PASS rc hotfix PASS rc ship-feature PASS rc init-project PASS every row e…
16. `worktree-remove` looks into the folders named like a build output: a file that may be personal, a configuration, a database, a secret or unique work, and that is not a copy of a committed file, keeps the worktree and is named; an ordinary build output, dependency folder or cache still goes. [gated 2026-12-25]
   CHECK: make test suite=lib/gitflow-test.sh && echo C16-OK
   EXPECT: C16-OK
   EVIDENCE: MET exit=0 marker-found :: == lib/gitflow-test.sh T1 — pure predicates ok type feature ok type hotfix ok type main ok type other ok protected main ok protected develop…
17. A criterion whose meaning changes after it was written leaves a `CHANGED` entry (old text, why, who accepted it) in the contract; the verifier does not return CONFORME while such a change is not accepted by the user. [gated 2026-12-25]
   CHECK: make test suite=lib/tests/contract-verifier.test.sh && echo C17-OK
   EXPECT: C17-OK
   EVIDENCE: MET exit=0 marker-found :: == lib/tests/contract-verifier.test.sh ── contract-interview.md locks ── PASS lib exists PASS verbatim request immutable PASS contracts dir …
18. The ceilings stay 4 executors, 8 agents, 1 heavy suite; the skill sizes the run on resources, dependencies and cost, and favours speed on an explicit parallel request without adding an agent no workflow asks for. [gated 2026-12-25]
19. With no orchestration, a classic workflow runs from end to end with this branch's agents, hooks and libraries, seen in a fresh session on a throwaway repository. [gated 2026-12-25]

## FILE SCOPE
Everything listed in `2026-12-24-orchestrate-1535.md` § FILE SCOPE, plus: agents/hotfixer.md, skills/ship-feature/SKILL.md and skills/init-project/SKILL.md (relay paragraph), hooks/worktree-guard.sh (new), templates/settings/SETTINGS.md (its line), settings.json (worktree key and guard wiring), lib/tests/{worktree-guard,orchestrate-steps,orchestrate-flow}.test.sh (new), docs/ORCHESTRATE.md (new); lib/contract-interview.md and lib/tests/contract-verifier.test.sh [gated 2026-12-25]
