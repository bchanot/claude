# Mesures de référence

Relevé du 2026-12-27, sur les transcripts encore présents (20 novembre au
27 décembre 2026). Agrégats seulement : aucun texte, nom de projet, chemin ni
horodatage. Le détail reste sur la machine, dans un dossier privé hors du dépôt.

Statuts : **mesuré**, **estimé** (calcul sur prix publics), **indicatif**
(petit échantillon ou étiquetage à la main).

## Périmètre

| Mesure | Valeur |
|---|---|
| Sessions de travail | 20 |
| Agents lancés | 2 794 |
| Requêtes au modèle, après dédoublonnage | 80 101 |
| Appels d'outils | 103 542 |
| Taille des mesures conservées | 8 Mo |

Les mesures sans texte tiennent donc dans très peu de place : les garder
plusieurs mois ne pose pas de problème de disque.

## Biais de comptage traités

| Biais | Effet constaté | Traitement |
|---|---|---|
| Une ligne par bloc de réponse, pas par requête | nombre de requêtes multiplié par 2,1 | une seule ligne par identifiant de message |
| Sessions reprises qui recopient l'historique | 0,1 % de doublons | dédoublonnage entre fichiers |
| Sessions d'essai lancées par les tests | 71 sessions sur 91, 2 % des requêtes | exclues |
| Rapports d'agents remis par un outil, pas en texte | verdicts invisibles pour un script naïf | lecture de l'outil de remise |
| Transcripts effacés | novembre incomplet | aucune tendance tirée de novembre |
| Prix du cache | relire le cache coûte 0,05 fois l'entrée sur Opus, 0,025 sur Fable, et non 0,1 | prix publics du 27 décembre |
| Effort enregistré contre effort envoyé | identiques sur toutes les requêtes où les deux existent | aucun : le champ est fiable |

`lib/effort-audit.py` utilise encore le coefficient 0,1 : il surestime le poids
des relectures de cache.

## Coût notionnel (estimé)

Part de chaque poste, au prix public de l'API. Ce n'est pas une facture :
l'abonnement compte autrement.

| Poste | Modèle | Advisor appelé par lui |
|---|---|---|
| Boucle principale | 27,6 % | 11,7 % |
| Agents génériques | 15,4 % | 1,9 % |
| Contradicteurs de plan | 11,4 % | 6,7 % |
| Vérificateur | 7,1 % | 5,1 % |
| Analyseur | 4,0 % | 2,3 % |
| Contrôle de sécurité | 2,4 % | 1,5 % |
| Autres agents | 2,6 % | 0 % |

- **Advisor : 29,3 % du total**, 32,6 % sur les deux dernières semaines. Les
  31 % du rapport précédent sont confirmés malgré la correction des prix.
- Les trois contrôles indépendants (contradicteurs, vérificateur, sécurité)
  pèsent 34 % du total, Advisor compris, et 21 % sans lui.
- Dans la boucle principale, écrire et relire le contexte coûte 22,8 % du
  total, répondre 4,8 %, dont 1,6 % de réflexion.

## Contexte (mesuré)

| Mesure | Valeur |
|---|---|
| Contexte au démarrage d'une session | 72 000 tokens en moyenne (54 000 à 104 000) |
| Contexte moyen d'une requête principale | 324 000 tokens |
| Requêtes principales au-delà de 200 000 | 75 % |
| Compactages | 217, tous automatiques, de 383 000 à 58 000 tokens en moyenne |
| Départ d'un agent générique | 58 600 tokens |
| Départ d'un agent typé | 28 000 à 41 000 tokens |
| Réécriture complète du cache principal | 365 fois, 6,1 % du coût total |

Réponses d'outils, en caractères :

| Origine | Part |
|---|---|
| Commandes Bash des agents | 63,8 % |
| Lectures de fichiers des agents | 25,1 % |
| Commandes Bash de la boucle principale | 8,1 % |
| Lectures de la boucle principale | 1,0 % |

- `sed`, `cat`, `git` et `grep` font à eux seuls 53 % du volume : ce sont des
  lectures de fichiers faites en Bash.
- 78 % du volume vient de réponses de 4 000 à 40 000 caractères. Les très
  grosses sorties sont rares (6 %).
- **Les relectures identiques par un même agent sont négligeables (0,1 %).** La
  même lecture faite par plusieurs agents d'une session pèse 5,8 %.

## Contrôles (mesuré)

| Contrôle | Résultat |
|---|---|
| Vérificateur, première passe | 67 chantiers conformes sur 141 (48 %) |
| Vérificateur, nombre de passes | 1 passe : 69 ; 2 : 33 ; 3 : 15 ; 4 ou plus : 24 |
| Contradicteurs, décembre | solide 28 %, réserves 63 %, rejet 9 % |
| Contrôle de sécurité | 6 blocages sur 281 passages |

Sur une cinquantaine d'écarts lus (indicatif), la plupart sont de vrais défauts :
comportement non tenu, test manquant, documentation fausse, preuve absente. Une
minorité vient du contrat lui-même : critère non vérifiable sans navigateur,
critère modifié sans accord noté.

## Interruptions et refus (mesuré)

| Cause | Nombre | État |
|---|---|---|
| Approbations manuelles de commandes | 1 099 | 113 par jour du 15 au 21 décembre, 24 par jour depuis : règles de projet corrigées le 21 |
| Questions posées | 381 | 7 par jour avant le 15, 25 du 15 au 21, 4 depuis |
| Refus « le contrôle automatique n’a pas de verdict » | 615 | commande réécrite par un hook ; 5 % des commandes sur la pire version, 0,4 à 0,9 % sur les récentes |
| Refus par nos hooks | 436 | surtout attente sans limite et copie vers un chemin en variable |
| Refus motivés du contrôle automatique | 51 | normal |

## Durées (mesuré)

| Poste | Appels | Temps cumulé |
|---|---|---|
| **Attente d'une approbation de commande, agents** | 747 | **436 h**, dont 370 h pour 61 attentes de plus d'une heure |
| Attente d'une réponse à une question | 380 | 287 h |
| Attente d'une approbation, boucle principale | 427 | 110 h |
| Attente d'Advisor dans les agents | 1 191 | 66,7 h |
| Attentes et `sleep` | 1 872 | 48,3 h |
| Tests des projets | 3 579 | 17,5 h |
| Attente d'Advisor dans la boucle principale | 426 | 15,7 h |
| `make test` de ce dépôt | 591 | 4,5 h |
| floor-guard | 1 189 | 2,6 h |
| Tous les hooks réunis | plus de 28 000 | moins de 0,5 h |

Les temps des agents se recouvrent : ils ne s'additionnent pas en durée réelle.
Les attentes d'approbation des agents couvrent 312 h réelles, dont 292 avant la
correction des règles et 20 dans les jours suivants. Une partie tombe la
nuit ou pendant une absence : c'est du temps où le travail aurait pu avancer, pas
toujours du temps perdu pour l'utilisateur.

## Ce que ces données permettent d'apprendre

| Unité | Nombre | Usage possible |
|---|---|---|
| Session | 20 | description seulement |
| Chantier vérifié | 141 | comparaisons grossières |
| Agent | 2 794 | comparer des réglages, à tâche comparable |
| Décision de routage | 529 | suffisant pour établir une cause |
| Appel d'Advisor facturé (1 617 lancés, 161 en échec) | 1 342 | suffisant pour coût, durée et pannes |

Les agents d'un même chantier se ressemblent : ils partagent projet, plan et
difficulté. Le nombre d'observations indépendantes est plus proche de 141 que de
2 794. Toute comparaison devra se faire à l'intérieur d'un chantier, ou par
tirage au sort, sinon elle mesurera la difficulté des tâches.
