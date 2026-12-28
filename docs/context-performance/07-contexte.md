# Contexte et consommation

Les parts sont des parts du coût notionnel total des cinq semaines mesurées.
Les limites natives viennent de la documentation de Claude Code, lue le 28
décembre ; elles n'ont pas été essayées.

## Réponse courte

Le cache fonctionne déjà bien : 98,0 % de lectures dans la session principale,
95,2 % chez les agents. Il reste trois vraies marges : le départ des agents, le
seuil de compaction et les sorties d'outils. Le gain réaliste est de 3 à 5 % du
total (estimation). C'est loin des 29 % d'Advisor : ce chantier sert surtout la
fiabilité après compaction.

## Où part le contexte

| Poste | Mesure | Part du total |
|---|---|---|
| Croissance normale de la session principale | écritures de cache | 4,6 % |
| Croissance normale des agents | écritures de cache | 10,5 % |
| Départ des agents | écritures de cache | 4,0 % |
| Instructions globales reçues par chaque agent | environ 12 000 tokens | 3 % |
| Pauses de plus d'une heure, session principale | 113 fois, cache perdu | 2,9 % |
| Reprise après compaction | 58 000 tokens en moyenne | 2,3 % |
| Pauses de 5 à 60 minutes, agents | 311 fois | 1,7 % |
| Changement de modèle ou d'effort | 45 fois | 0,8 % |
| Relectures par un même agent | 0,1 % des sorties d'outils | négligeable |

Ces lignes se recoupent en partie : elles ne s'additionnent pas.

## Point par point

| Sujet | Constat | Conduite proposée |
|---|---|---|
| Chargement progressif | les règles par chemin fonctionnent déjà ; les skills longues chargent tout leur corps | sortir les parties rares des skills longues dans des fichiers lus au besoin |
| `CLAUDE.global.md` | 19 Ko, reçus par la session et par chaque agent | garder les règles de sécurité, déplacer ce qui ne concerne que la session principale |
| Agents génériques et typés | un générique reçoit en plus la liste des skills (environ 12 000 tokens, 1 177 fois) et celle des agents (environ 3 000) : c'est l'essentiel des 28 000 tokens d'écart | agents typés pour les tâches fréquentes |
| Doublons parent et agent | les instructions arrivent à l'agent même quand son brief les répète | un brief ne recopie plus une règle déjà chargée |
| Rapports d'agents | 6 000 caractères en moyenne, 16,6 millions au total | taille visée par type d'agent ; le détail va dans un fichier, la preuve reste citée |
| Sorties de commandes | 33,7 millions de caractères dans la session principale, deux fois les rapports | premier poste à réduire : sortie bornée, coupure annoncée, commande pour lire la suite |
| Relectures entre agents | 5,8 % des sorties d'outils | extraits partagés seulement s'ils portent leur emplacement et leur commit |
| Cache | déjà efficace | ne rien construire ; éviter les changements de modèle en cours de route |

Dix mille tokens de moins au départ des agents génériques valent 0,64 % du total.

## Compaction

Rejeu sur les sessions réelles. Le modèle surestime le coût absolu (27,6 % observés),
mais le classement tient.

| Seuil | Part de la session principale |
|---|---|
| 150 000 | 30,1 % |
| 200 000 à 300 000 | 29,4 à 29,6 % |
| 383 000 | 30,3 % |
| 500 000 | 31,7 % |
| 700 000 | 34,3 % |
| 967 000 | 39,5 % |

- **Entre 200 000 et 400 000, le coût est plat.** Rien ne justifie de descendre
  plus bas pour économiser.
- Claude Code règle de lui-même ce seuil vers 400 000 sur un modèle à un million
  de tokens. Un réglage local à 1 000 000 rend la session principale environ 30 %
  plus chère que ce défaut, selon le rejeu.
- La fenêtre d'un million garde un intérêt : une lecture ponctuelle très large, ou
  un moment où compacter serait mauvais. Elle sert de réserve.
- **L'effet sur la qualité n'est pas mesuré.** Compacter moins souvent perd moins
  de détails. C'est le seul argument contre, et il doit être testé.

## Après une compaction

| Élément | Ce que dit la documentation | Conséquence ici |
|---|---|---|
| `CLAUDE.md` racine et règles générales | relus depuis le disque | rien à faire |
| Règles par chemin | rechargées au besoin, peuvent disparaître du résumé | à relire avant de reprendre un fichier concerné |
| Skills déjà appelées | 5 000 premiers tokens de chacune, 25 000 en tout | **la fin d'une skill longue disparaît** |
| Décisions du chantier | seulement dans le résumé | à écrire dans un point de reprise |

Sept skills dépassent 20 000 caractères, soit à peu près cette limite : `onboard`,
`capitalize`, `deploy`, `harden`, `ship-feature`, `init-project`, `prune-memory`.
Pour `/ship-feature`, la partie au-delà contient la synchronisation des documents,
la fin du chantier, les règles et la conduite en cas d'échec. Après une compaction,
ces consignes peuvent donc manquer sans prévenir. Le risque vient de la
documentation et de la taille des fichiers ; aucun incident n'a été relié à cette
cause.

Trois réponses, à combiner :

1. Une skill de workflow tient sous la limite, règles et échecs placés au début.
2. Un point de reprise écrit à chaque fin de phase : décisions, contrat, étape,
   commit, preuves encore valables, questions ouvertes.
3. Après une compaction, le chef de chantier relit la skill et le point de reprise
   avant d'agir.

## Agents sans instructions globales

Un agent peut démarrer sans les fichiers `CLAUDE.md` (`omitClaudeMd`). Le gain
ne dépasse pas 3 % du total. Il est plus faible si les règles générales restent
chargées, ce que la documentation ne précise pas. Le danger est réel : ces fichiers portent les
règles de sécurité et de suppression. Les hooks et permissions continuent de
s'appliquer, mais pas les consignes.

Règle proposée : seulement pour des agents en lecture seule, avec un socle court de
règles obligatoires écrit dans leur définition, et un test qui échoue si le socle
s'écarte de la source.

## Comment juger une optimisation

Aucune n'est gardée sur son seul coût. Chacune passe le banc de `09-qualite.md`
avant et après, sur les mêmes cas. Pour la compaction, on ajoute un test de
mémoire : dix décisions prises avant, à retrouver après.
