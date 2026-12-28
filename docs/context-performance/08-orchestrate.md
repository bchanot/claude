# Fiabilité de `/orchestrate` et des agents

`/orchestrate` n'a servi que dans deux sessions. Les chiffres ci-dessous viennent
donc surtout des agents lancés par les autres workflows, qui ont les mêmes
problèmes. Le premier essai supervisé sur un autre projet reste à faire.

## Réponse courte

Le retour des agents est rapide : 3 secondes en médiane entre un rapport et
l'action suivante. La plus grosse perte passée venait des demandes d'approbation, et
l'essentiel est corrigé. Il reste trois faiblesses : quelques attentes très longues,
des commandes sans arrêt réel, et une reprise jamais éprouvée après un arrêt brutal.

## Attentes d'approbation des agents

| Mesure | Avant la correction des règles | Après |
|---|---|---|
| Demandes | 680 | 67, en quelques jours |
| Heures cumulées | 396 | 40 |
| Heures d'horloge | 292 | 20 |
| Attentes de plus d'une heure | 55, soit 334 h | 6, soit 36 h |

Après la correction, **six attentes font 90 % du temps perdu**. Le plus souvent,
personne n'était devant l'écran (interprétation). Le remède n'est donc plus
d'autoriser davantage : c'est de prévoir les demandes avant une absence, d'alerter,
et de continuer le reste.

| Autre mesure | Valeur |
|---|---|
| Commandes en cause sur toute la période | `python3` 110 h, `timeout` 77 h, `git` 44 h, `node` 37 h, scripts temporaires 37 h |
| Un seul agent actif, hors attente d'approbation | 121 h sur 265 h, 46 % |
| Commandes réellement bloquées, sans attente humaine | 12, 23 h |

Le chiffre de 46 % couvre aussi les tâches qui se suivent par nature. La part qu'un
travail préparatoire récupérerait n'est pas connue.

Selon la documentation, la demande d'un agent d'arrière-plan s'affiche dans la
session principale. Elle n'est jamais refusée d'office et aucun délai n'est prévu.
Un agent peut donc attendre une nuit entière.

## Les points à traiter

| Sujet | Ce que l'on sait | Proposition | Lot |
|---|---|---|---|
| Attente d'une approbation | rare depuis la correction, mais très longue | commandes prévues avant le lancement, formes déjà permises, alerte immédiate, travail indépendant pendant ce temps | 6 |
| Refus et propagation | 573 refus par règle, 551 sans verdict, 42 par le contrôle automatique | refus remonté avec commande et règle, jamais contourné ; le lot passe en attente, les autres continuent | 6, 13 |
| Commande interactive | une commande sous `timeout` a attendu le terminal pendant 4 h 30 | entrée fermée par défaut (`</dev/null`), détection des invites | 12 |
| Commande trop longue | délai natif de 2 minutes, 10 au plus ; **au délai, la commande peut continuer en arrière-plan** | un délai par type de tâche, puis arrêt réel du groupe de processus | 12 |
| Agent trop long | aucun délai natif, seulement un nombre de tours (`maxTurns`), avec résultat partiel et reprise possible | nombre de tours par type d'agent, contrôle de progression par le chef de chantier | 12 |
| Processus orphelins | l'arrêt par nom peut se viser lui-même ou toucher une autre session | registre des processus lancés : identifiant, heure de démarrage, lot, session ; n'arrêter que les siens | 12 |
| Concurrence | plafonds fixes : 4 exécutants, 8 agents, 1 suite lourde ; floor-guard a atteint 2,2 Go pour 8 worktrees | plafonds gardés comme maximum, réduits selon mémoire et charge | 12 |
| Worktrees et branches | retrait déjà très prudent | état des lieux par lot, proposition de retrait, jamais sur l'ancienneté seule | 12 |
| Dossier de travail | un simple `cd` déplace toute la session, vécu deux fois pendant cet audit | chemins absolus ou sous-shell ; contrôle du dossier et de la branche avant chaque écriture | 13 |
| Reprise | état local lisible à froid, arrêt brutal jamais vu sur cette version | essais d'arrêt à chaque étape, reprise sans refaire ni perdre | 13 |
| Boucles entre contrôle et correction | deux échecs identiques bloquent le lot | même compteur partout, durable après une compaction | 8, 13 |
| Validité des preuves | une preuve tombe si le commit change | preuve reliée au commit réellement intégré, contrôle rejoué sur l'assemblage | 13 |
| Assemblage | une alerte de floor-guard déjà autorisée par le contrat est lue comme un échec | autorisation limitée au lot, au fichier et au texte, sans cacher une régression née de l'assemblage | 13 |
| Travail préparatoire | un seul agent tourne 46 % du temps hors attente | préparer plan, contrat et cas de test du lot suivant, en lecture seule, marqués périmés si la base bouge | 13 |
| Communication | rapports au chef de chantier | format commun court : état, commit, preuves, refus, questions, suite possible | 13 |

## Relecture bornée d'un constat rejeté

Contrôle obligatoire du lot 2. Il s'applique quand la session principale veut
écarter un constat majeur, dans tous les workflows. `03-advisor.md` y renvoie.

**Ce qui compte comme un rejet** : toute suite autre qu'une correction. Reporter,
déclarer hors périmètre ou baisser la gravité, c'est rejeter. La gravité retenue est
celle donnée par l'agent de contrôle, jamais celle de la session principale.

1. Elle écrit le rejet, son motif et sa preuve.
2. Un agent Claude neuf relit. Il reçoit le constat, le rejet, le contrat et le
   code, sans l'historique.
3. Il rend un verdict par constat :

| Verdict | Suite |
|---|---|
| Rejet confirmé | constat clos, trace gardée |
| Constat maintenu | correction, puis vérification ordinaire ; la session ne peut plus le rejeter |
| Indécidable | question groupée à l'utilisateur |

**Regroupement** : jusqu'à cinq constats indépendants d'un même contrôle, jugés
séparément. Un constat de sécurité, ou des constats liés entre eux, se relisent à
part. Le regroupement est gardé seulement si le banc donne les mêmes verdicts.

**Bornes** : une relecture par constat, jamais deux. Au plus deux relectures par
chantier, puis l'utilisateur décide. Un constat nouveau trouvé en route rejoint le
contrôle ordinaire. Si l'agent échoue, une seule relance, puis le constat est
maintenu.

Une consultation facultative (lot 16) ne remplace jamais ce contrôle, et ce contrôle
ne consomme pas son budget.

## Ce qui ne change pas

Un seul rédacteur du fichier d'état, aucun agent qui parle à un autre à la place du
chef de chantier, aucune approbation transmise par un agent, fusion sur accord
explicite. La communication s'améliore par le format des rapports, sans messagerie
concurrente.
