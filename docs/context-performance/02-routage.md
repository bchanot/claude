# Routage de l'effort : cause démontrée

## Réponse courte

Le routeur demande bien le changement, mais l'API ne l'accepte qu'à un tour qui
contient une entrée nouvelle. Une phase enchaîne surtout des résultats d'outils,
qui ne comptent pas. À la fin du tour, notre code efface la demande, au moment
précis où elle pourrait enfin s'appliquer.

## Preuves

**1. La règle est documentée.** La page « Per-message effort » de l'API dit que
le niveau commence à un tour utilisateur avec une entrée nouvelle, et qu'un tour
composé seulement de blocs `tool_result` n'en est pas une.
Source : <https://platform.claude.com/docs/en/build-with-claude/effort-per-message>

**2. Les données la suivent.** Quand une route en vigueur demande un autre
niveau, voici ce que fait la requête suivante :

| Ce qui précède la requête | Niveau changé |
|---|---|
| résultats d'outils seulement | 19 sur 916 (2 %) |
| du texte nouveau (message, notification, corps de skill) | 47 sur 74 (64 %) |

**3. La mesure est fiable.** L'effort noté dans le transcript est celui envoyé à
l'API, sans aucune exception relevée.

## Sort des 529 routes

| Sort | Nombre |
|---|---|
| Niveau déjà bon, rien à changer | 251 |
| Changement appliqué dans le tour | 54 |
| Changement jamais appliqué | 224 |

Le comptage précédent, 6 sur 174, ne regardait que la requête suivante. En
suivant la route jusqu'à la fin du tour, 54 demandes sur 278 aboutissent (19 %).

## Répartition des 224 échecs

| Cause | Nombre | Nature |
|---|---|---|
| Aucune entrée nouvelle avant la fin du tour ou la route suivante | 201 | **limite native** |
| Du texte était arrivé, niveau inchangé | 22 | **non expliqué** : route concurrente, plancher ou défaut chez nous |
| Fin de session | 1 | sans objet |

Dans 186 de ces 224 cas, le tour se termine et le routeur efface la route
(`endMainTurn`, `turnMain = null`). C'est un choix de conception écrit, mais il
aggrave la limite native : c'est **notre défaut** pour les phases qui lancent des
agents puis attendent, car le réveil par un rapport d'agent est une entrée
nouvelle.

- **Erreur de mesure : aucune** dans l'effort relevé.
- **Décision volontaire** : l'effacement en fin de tour.
- **Second défaut chez nous** : l'outil `route` et `lib/effort-shift.md` annoncent
  un effet « dès la requête suivante ». C'est faux dans la plupart des cas.

| Phase | Routes | Déjà bon | Appliqué | Échec |
|---|---|---|---|---|
| orchestrate | 179 | 15 | 21 | 143 |
| plan | 201 | 147 | 23 | 31 |
| apply | 34 | 0 | 4 | 30 |
| reflect | 107 | 89 | 6 | 12 |
| verify, escalate, write | 8 | 0 | 0 | 8 |

LRN-179 avait vu un changement immédiat sur la version 2.1.283. Les notes de
version signalent depuis une correction : le transcript affichait le niveau
choisi avant que le modèle ne l'applique. L'ancienne observation peut donc venir
de ce défaut d'affichage. C'est une hypothèse, invérifiable sur cette version.

## Portée réelle

840 requêtes ont tourné au mauvais niveau, soit 5,6 % des tokens produits par la
boucle principale, et **moins de 0,3 % du coût total**. Presque toujours,
l'effort était trop haut : la qualité n'en a pas souffert.

Le vrai risque est ailleurs : 31 phases de réflexion n'ont pas reçu le niveau
demandé, et le système affirmait le contraire.

## Options

| Option | Effet attendu | Complexité |
|---|---|---|
| A. Dire vrai : l'outil répond « prendra effet à la prochaine entrée » | supprime la fausse assurance | faible |
| B. Garder la route après la fin du tour, jusqu'au réveil par un rapport d'agent | rend applicables une bonne part des 143 échecs d'`orchestrate` | faible |
| C. Confier une phase qui exige un niveau précis à un agent, dont l'effort est fixé au lancement | fiable par construction | moyenne |
| D. Retirer les phases sans enjeu mesurable de la boucle principale (`apply`) | moins de code et de requêtes | faible |

**Recommandation : A, B et D ensemble, C seulement là où un niveau haut est
nécessaire.** Un lot court suffit : le gain est la véracité. L'effet sur le coût est négligeable.

## Demandé et réellement utilisé, par contexte

**Modèle.** Aucun écart : 2 809 agents sur 2 809 ont tourné sur le modèle demandé,
et la session principale aussi. Aucun agent n'a changé de modèle en route.

**Effort.**

| Contexte | Demandes | Résultat | Nature |
|---|---|---|---|
| Agents typés | effort fixé dans leur définition | respecté | immédiat, fiable |
| Agents génériques, effort indiqué au lancement | 991 | 991 respectées | immédiat, fiable |
| Agents génériques, effort non indiqué | 166 | `medium` pour 150, un autre niveau pour 16 | **non maîtrisé** : consigne de lancement incomplète |
| Session principale, `/ship-feature` | 116 changements | 25 appliqués (22 %) | surtout impossible ou effacé |
| Session principale, `/feat` | 80 | 10 (13 %) | idem |
| Session principale, `/bugfix` | 39 | 6 (15 %) | idem |
| Session principale, `/orchestrate` | 20 | 7 (35 %) | petit nombre, deux sessions |

Les agents d'un chantier `/orchestrate` suivent la règle des agents. Seul le chef
de chantier a le problème de la session principale.

## Immédiat, différé, impossible

Même relevé, en regardant ce qui suit chaque demande jusqu'à la suivante (277
demandes ; l'écart d'une unité avec le tableau précédent vient de la méthode).

| Classe | Nombre | Part |
|---|---|---|
| Appliqué dans le tour | 54 | 19 % |
| **Différé possible** : un rapport d'agent est arrivé ensuite, mais notre routeur avait effacé la demande | 150 | 54 % |
| Du texte est arrivé dans le tour, sans effet | 20 | 7 %, **inexpliqué** |
| Le texte suivant est un nouveau message de l'utilisateur | 22 | 8 %, la demande n'a plus d'objet |
| Aucun texte nouveau avant la demande suivante | 31 | 11 %, **impossible nativement** |

**Plafond réaliste : 74 %** si l'on garde la demande jusqu'au réveil par un agent,
**81 %** si les 20 cas inexpliqués sont corrigés. Le reste ne s'obtient pas dans la
session principale.

Deux pistes ont été vérifiées dans les données :

- un texte ajouté par un hook **ne suffit pas** : 1 changement sur 57 ;
- le chargement d'une skill est une vraie entrée nouvelle : l'effort a changé 55
  fois sur 110. C'est le meilleur moment pour fixer un niveau dans la session.

Conséquence : un niveau **indispensable** se confie à un agent, fiable à 100 %. Un
niveau seulement souhaité passe par le chargement d'une skill ou par le réveil.

## Cibles

| Indicateur | Aujourd'hui | Étape | Cible |
|---|---|---|---|
| Annonces conformes à la réalité | fausses dans la plupart des cas | 100 % | 100 % |
| Demandes appliquées, session principale | 19 % | 60 % | 75 à 80 % |
| Agents lancés avec un effort explicite | 86 % des génériques | 100 % | 100 % |
| Cas inexpliqués | 20 à 22 | cause trouvée ou limite documentée | 0 sans explication |
