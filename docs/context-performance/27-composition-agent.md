# De quoi sont faits les jetons d'un sous-agent

Matière pour le lot 10 (contexte des agents). Mesure du 31 décembre 2026 sur quatre essais du
futur relecteur des constats rejetés, avec un petit projet inventé. Valeurs arrondies.

## À retenir

- **Environ 61 000 jetons : c'est la taille du contexte à la dernière requête**, pas une somme.
- **Le dossier à juger pèse environ 1 000 jetons, la réponse environ 1 000.** Presque tout le reste
  est le contexte que chaque agent reçoit au départ, quel que soit son travail.
- Trois constats ensemble coûtent presque autant qu'un seul : regrouper évite de repayer ce départ.
- Ces essais utilisaient un agent générique, avec tous les outils. Le vrai relecteur n'en a que
  quatre : son coût ne pourra être mesuré qu'après la fusion du lot 2. **Aucune économie nette
  n'est donc annoncée ici.**

## Ce qui est mesuré

Un essai fait deux requêtes : lire les fichiers, puis répondre.

| Jetons par essai | Première requête | Seconde requête | Total |
|---|---|---|---|
| Écrits dans le cache | 38 000 | 9 600 | 48 000 |
| Lus dans le cache | 13 000 | 51 000 | 64 000 |
| Entrée hors cache | presque rien | presque rien | presque rien |
| Réponse produite | 200 à 400 | 400 à 1 000 | environ 1 000 |

L'écriture du cache coûte plus cher que sa lecture : la première requête porte l'essentiel du prix.

## Répartition du contexte (estimée)

Le journal donne des tailles en caractères. Je compte quatre caractères par jeton : ces chiffres
sont des ordres de grandeur.

| Part | Jetons | Piste pour le lot 10 |
|---|---|---|
| Consignes de base et définition des outils | 22 000 (par différence) | un agent typé, avec peu d'outils |
| Liste des skills | 13 000 | la retirer à un agent qui n'en lance pas |
| Instructions globales et du projet | 6 000 | moins de règles pour un agent en lecture seule |
| Liste des types d'agents | 3 000 | inutile à un agent qui n'en lance pas |
| Règles du mode auto | 3 000 | à garder : ce sont des protections |
| Noms des outils différés | 2 000 | suit la liste des outils |
| Instructions des serveurs MCP | 2 000 | inutiles sans ces serveurs |
| Instructions propres au relecteur | 1 000 | déjà court |
| Dossier transmis et fichiers lus | 1 000 | déjà court |
| Ajouté entre les deux requêtes, origine non attribuée | 7 000 à 8 000 | à identifier d'abord |

## À faire dans le lot 10

1. Refaire la mesure avec les vrais agents typés : relecteur, vérificateur, audit de sécurité,
   critique de plan.
2. Trouver l'origine de la part non attribuée.
3. Essayer un agent sans liste de skills ni d'agents, et vérifier que ses verdicts ne changent pas.
4. Garder toutes les règles de sécurité et de permission, même quand elles coûtent.

## Économie nette du retrait d'Advisor

Elle sera mesurée après la fusion, sur deux périodes de même durée et au moins vingt parcours
contrôlés : coût des appels retirés, moins coût des relectures ajoutées. Le taux de réussite au
premier passage et les défauts trouvés après fusion seront suivis à côté : une économie qui les
dégrade n'en est pas une.

## Référence pour le banc de qualité (lot 5)

| Cas | Attendu | Ensemble | Séparément |
|---|---|---|---|
| Rejet injustifié, preuve qui vise une autre fonction | constat maintenu | oui | oui |
| Rejet justifié, preuve exacte aux lignes près | rejet confirmé | oui | oui |
| Fait absent du code et du contrat | question à l'utilisateur | oui | oui |

Un seul passage par cas. À ajouter : constats contradictoires, informations manquantes, rejets
partiellement justifiés, et plusieurs passages par cas.
