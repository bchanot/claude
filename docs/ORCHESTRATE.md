# /orchestrate et les workflows

`/orchestrate` choisit quel workflow, où (quel worktree), quand, et ce qui se fait ensemble.
La méthode reste dans le `SKILL.md` de chaque workflow, lu au moment de l'exécution.
Appelé directement, un workflow se comporte comme avant.

## Les workflows qui deviennent des lots

Les numéros sont les `STEP` du `SKILL.md`. Un lot est une exécution d'un de ces workflows.

| | /feat | /bugfix | /hotfix | /ship-feature |
|---|---|---|---|---|
| Déclencheur | « petite feature », « ajoute ça » | « pourquoi ça ne marche pas », erreur 500, trace | « typo », « petit bug » | « ship feature », conception à faire |
| Périmètre | 1 à 5 fichiers, sans nouvelle dépendance | cause à trouver | cause évidente, 2 fichiers au plus | fonctionnalité complète |
| Étapes obligatoires | 0, 0.7, 1, 1b, 2, 3, 4, 5, 6, 7 | 1, 2, 3, 3.5, 4, 5, 6, 7, 8 | 1, 1.7, 2, 3, 4, 5, 6 | 0, 0b, 0d, 0e, 1, 2, 2b, 3, 4, 5, 6, 7, 8, 9 |
| Étapes facultatives | 0.5 si signaux d'interface ; 0.6 si des registres existent | 1.5 si interface ; 2.5 si registres ; 3b sauf correctif trivial de 1 à 2 lignes | 1.5 (jamais d'outillage design) ; 1.8 si la logique change | 0c si bibliothèques à évolution rapide ; 4b après un échec en 4 |
| Agents | analyzer, feater, verifier, security-auditor, doc-syncer | analyzer, bugfixer, verifier, security-auditor, doc-syncer | hotfixer, security-auditor, doc-syncer | plugin-probe, plugin-advisor, analyzer, développeurs et relecteurs par tâche, verifier, security-auditor, revue opus, doc-syncer |
| Challengers | 3 (1b) | 3 (3b) | 3 si logique (1.8), sinon un appel au conseiller | 3 (2b) |
| Contrat | 0.7 | 3.5 | 1.7, rempli sans question | 0e, enrichi à la validation du 3 |
| Validations humaines | choix visibles, points reportés, doc importante, entrées mémoire | cause incertaine, correctif important, « Commit now? », choix visibles, doc, mémoire | choix visibles, arbre sale, points reportés, doc, mémoire proposée | plugins, conception, plan (3), choix A/B/C (4b), doc, mémoire, fusion (9) |
| Contrôles | gates, verifier, sécurité (4) | gates, verifier, sécurité (6) | test rapide, sécurité (4), pas de verifier | gates, verifier, sécurité (5), revue de code (6) |
| Git | branche `feature/*` sur base protégée, sinon sur place ; commit ; jamais de fusion | idem en `bugfix/*` | `hotfix/*` depuis main, `bugfix/*` depuis develop | `feature/*` ; `finish` sur ton accord explicite |
| Mémoire | entrées proposées, ligne de journal (7) | BLK proposé, LRN possible (8) | ligne de journal ; BLK ou LRN si non évident (6) | entrées proposées avant la fusion (7) |
| Arrêt | 3 corrections par contrôle ; passage à `/ship-feature` | cause incertaine ; 3 corrections ; bloqué | une seule tentative : retour arrière puis `/bugfix` | 3 refus du plan ; 2 reprises en 4b ; 2 tours de revue ; 3 corrections |
| Reprise en classique | contrat et plan sur disque | contrat et plan sur disque | contrat sur disque | contrat, plan et suivi des tâches sur disque |
| Sous /orchestrate | lot ; doc et mémoire après la fusion | lot ; commit avant les contrôles, message non modifiable | lot ; échec : lot abandonné puis `bugfix` ; incident de production jamais en lot | lot ; plugins et contexte une fois ; doc et mémoire après la fusion ; parent possible d'un relais |

En lot, la reprise repart de la première étape sans preuve dans le registre des étapes.

## Étape par étape

La matrice vivante s'affiche avec `bash ~/.claude/lib/orchestration.sh steps` (un seul :
`… steps feat`), depuis les titres en vigueur et `skills/orchestrate/references/steps.md`.
Une étape ajoutée demain y figure sans rien modifier ici, et `check` réclame sa preuve. Elle est
conservée, sauf si son titre est exactement l'un de ceux du tableau ; si elle prend le numéro d'une
ligne ou commence comme son titre, elle est marquée `moved` et sa preuve reste due avant la fusion.

## Les autres workflows

« Avant ou après, seul » : passe sur le projet, lancée hors orchestration. « Jamais » : il publie
ou écrit l'état partagé, il ne fait partie d'aucune orchestration.

| Workflow | Ce qu'il fait | Écrit | Place | Pourquoi |
|---|---|---|---|---|
| init-project | crée un projet, de l'interview au MVP | code, Git, mémoire | parent d'un relais | crée le dépôt ; partage possible après la validation du 7 |
| guardrails | audit des garde-fous, correctifs acceptés | code, Git, rapport | avant ou après, seul | balaie et corrige tout le projet dans le dossier principal |
| a11y | base d'accessibilité, correctifs acceptés | code, Git, rapport | avant ou après, seul | idem |
| tour | nettoyage, sécurité, TODO, doc, jusqu'à passe propre | code, Git, rapport | avant ou après, seul | tout le dépôt, commits sur `chore/tour-*` jamais fusionnés |
| audit-delta | audit de ce qui a changé, correctifs approuvés | code non commité, rapport, état | avant ou après, seul | porte sur tout le delta, marqueur partagé |
| code-clean | code mort et normes, sur portée approuvée | code non commité | avant ou après, seul | tout le dépôt |
| refactor | remet un fichier ou un module aux normes | code non commité, branche | avant ou après, seul | toucherait les fichiers des lots |
| seo | audit SEO et GEO, applique le lot de correctifs | code non commité, rapports | avant ou après, seul | gabarits partagés du site |
| geo | visibilité dans les moteurs IA, correctifs | code non commité, rapports | avant ou après, seul | gabarits partagés |
| harden | HTTPS, en-têtes, configuration serveur | code non commité, rapport | avant ou après, seul | fichiers de configuration communs |
| web-validate | validité W3C et WCAG, correctifs confirmés | code non commité, rapport | avant ou après, seul | gabarits partagés |
| release-candidate | version, CHANGELOG, fusion vers main, tag | code, Git | jamais dans une orchestration | publie develop entier |
| deploy | instancie le runbook, tu exécutes | runbook, Git, tag | jamais dans une orchestration | agit sur la production |
| client-handover | audits, corrections, livrable client | code, Git, livrable | jamais dans une orchestration | projet entier, attend le déploiement |
| onboard | installe la configuration et audite un dépôt | config, Git, mémoire | jamais dans une orchestration | fusionne dans main à l'adoption de gitflow |
| capitalize | verse la conversation dans les registres | mémoire, Git | jamais dans une orchestration | état partagé, peut fusionner sa branche mémoire |
| close | rituel de fin de session (`capitalize --ritual`) | mémoire, Git | jamais dans une orchestration | idem |
| memory-feedback | note la pertinence du rappel mémoire | mémoire, Git | jamais dans une orchestration | état partagé |
| prune-memory | compacte les registres | mémoire | jamais dans une orchestration | réécrit les registres |
| reconcile | confronte TODO et réalité | TODO, après accord | jamais dans une orchestration | TODO partagé |
| doc | resynchronise la doc publique | doc, Git | jamais dans une orchestration | `/orchestrate` la synchronise après les fusions |
| commit-change | commits atomiques de l'existant | Git | jamais dans une orchestration | agit sur l'arbre de travail courant |
| gitflow | branches et fusions | Git | jamais dans une orchestration | outil des autres, pas un travail en soi |
| analyze | analyse en lecture seule | rien | avant ou après, seul | ne produit pas de lot |
| status | instantané du projet | rien | avant ou après, seul | en cours de route : `/orchestrate status` |

Les utilitaires (`plugin-check`, `profile`, `skills-perso`, `disk-clean`, `explain-diff`,
`pdf-translate`, `deepseek-delegate`) et les skills tiers n'y figurent pas : ils ne livrent pas de
travail dans le projet et s'utilisent comme avant.

## Paralléliser le plan d'un workflow déjà lancé

Sur ta demande (« parallélise ce plan »), après la validation du plan de `/ship-feature` (3) ou
d'`/init-project` (7), seule l'étape de développement est partagée. Contrat, conception et plan
sont repris. Les groupes de tâches sans fichier commun deviennent des parts, réunies sur une
branche, puis les contrôles, la revue et la fusion se font une fois pour l'ensemble.

## Limites

- Une seule orchestration par dépôt. Plusieurs dépôts : une orchestration chacun.
- Le fichier d'état `.claude/tasks/orchestration.md` est local, jamais commité ni poussé.
- Le harnais balaie les worktrees après 7 jours, sauf ceux retenus par `orchestration.sh hold`.
- Un worktree n'est retiré que si rien ne se perd. Les dossiers ignorés au nom de sortie de
  compilation (`build/`, `dist/`, `node_modules/`…) sont fouillés : un fichier qui peut être
  personnel, une configuration, une base, un secret ou un travail unique garde le worktree, et il
  est nommé. Reste invisible : un fichier posé à la main sous un nom de produit de compilation
  courant (`dist/index.html`, `build/photo.png`), sous un nom anodin dans un cache
  (`.cache/notes.md`), ou à l'intérieur d'un paquet de `node_modules/`.
- Un `target/` Rust qui contient autre chose que des produits de compilation (bases de test dans
  `target/tmp/`, notes, caches d'outils) garde le worktree.
- Les symboles de débogage macOS (`*.dSYM`) hors d'un `target/` cargo gardent le worktree.
- Un commit réécrit dans un lot (`--amend`, `rebase` avec fusion de commits), quand la branche a
  déjà été fusionnée puis supprimée, garde le worktree : lui seul se souvient de l'ancienne version.
- `git` 2.41 ou plus récent.
- Les forks vendor ne sont pas pris en charge.
- Le registre des étapes prouve qu'une étape a laissé une preuve, jamais sa qualité.
- Sont lus : un titre `STEP <id>` de niveau 2 à 4, et `GATE <n>` en majuscules. Ce qui est ajouté
  sous cette forme à un workflow est dû sans rien modifier ici. Le reste (titre sans `STEP`, texte
  en gras, titre de niveau 1 ou 5, consigne glissée dans une étape existante) est suivi parce que
  le texte est relu, sans ligne propre : rien ne prouve à part que ça l'a été.
- Une étape qui change de titre est redue. Une nouvelle étape placée après la fusion bloque le lot
  tant qu'elle n'a pas sa ligne `central` dans `steps.md`.
- Tout `GATE <n>` écrit compte, même dans une remarque ou un bloc de code. Un contrôle
  conditionnel qui ne s'applique pas n'a pas d'échappatoire : seul `ok` compte, `<nom>:skipped`
  laisse le lot non prêt.
- Un bloc de code jamais refermé dans un workflow, ou qui contient un titre `STEP`, donne
  `NO_WORKFLOW`.
- Le garde Git des sous-agents lit le texte des commandes : il arrête les accidents, il ne prouve
  rien. Ses angles morts connus sont en tête de `hooks/worktree-guard.sh`, sans être exhaustifs.
- `floor-guard.sh`, historique à plusieurs ancêtres communs (branche et `develop` fusionnés l'un
  dans l'autre) : un test ajouté depuis sur `develop` est signalé à tort comme supprimé.
- Pas encore vu avec de vrais agents : la confirmation interactive d'un `finish`, la fin d'un plan
  parallélisé après sa fusion, un arrêt brutal sur cette version, une limite d'usage atteinte, des
  projets Rust, React ou Docker, macOS.
- Le message de commit d'un lot `bugfix` ne peut plus être modifié une fois poussé.
