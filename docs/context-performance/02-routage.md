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
nécessaire.** Un lot court suffit : le gain est la véracité, pas le coût.

Vérification : rejouer ce relevé après le lot. Cible : au moins 60 % des demandes
appliquées, et aucune réponse annonçant un effet qui n'a pas lieu.
