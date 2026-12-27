# Remplacer Advisor par une consultation indépendante du fournisseur

## 1. Situation

Anthropic arrête Advisor dans Claude Code le 5 janvier 2027 (UTC) pour les
abonnements. Une variable permet de le garder, sans durée annoncée : elle n'est
pas retenue comme solution.
Source : <https://code.claude.com/docs/en/advisor>

Il se dégrade déjà : 161 appels sur 1 608 ont échoué (délai dépassé ou limite),
soit 10 %. Entre le 25 et le 27 décembre, près d’un agent sur quatre a subi un échec. Ces échecs
n'ont bloqué aucun chantier.

## 2. Ce qu'il apporte vraiment

| Appelant | Appels | Rapports déclarant un effet |
|---|---|---|
| Contradicteurs | 385 | 386 sur 402 |
| Boucle principale | 381 | non mesurable |
| Vérificateur | 245 | 73 sur 256 |
| Contrôle de sécurité (arrêté le 21 décembre) | 142 | 16 sur 137 |
| Analyseur | 114 | 93 sur 111 |
| Relecteurs génériques | 74 | 55 sur 59 |

L'effet est déclaré par l'agent qui a consulté : c'est un plafond.

| Résultat du contrôle | Avec Advisor | Sans |
|---|---|---|
| Contradicteurs : solide / réserves / rejet | 27 / 64 / 9 % (424) | 23 / 60 / 16 % (124) |
| Vérificateur : écarts trouvés | 57 % (272) | 67 % (45) |
| Sécurité : blocages | 4 sur 142 | 2 sur 139 |

- **Aucune baisse visible des défauts trouvés sans Advisor.** Les groupes ne sont
  pas comparables (tâches, dates) : cela ne prouve pas qu'il est inutile.
- **Risque chiffré** : 35 vérifications en écart sur 154 pourraient ne tenir qu'à
  un point soufflé par Advisor (maximum). C'est la perte à surveiller.
- Chez les contradicteurs, il affine surtout des constats déjà trouvés.
- **Coût** : 29 % du total notionnel. Un appel de la boucle principale envoie
  305 000 tokens, sans cache, et la bloque deux minutes en médiane.

## 3. Conséquences de sa disparition

**Aucun workflow n'est bloqué, aucune boucle ne devient infinie.** Tous les
contrôles obligatoires restent : contradicteurs, vérificateur, sécurité, revue de
code, accord humain. Aucun test ne devrait échouer du seul fait de l'arrêt
(lecture du code, tests non rejoués).

**Six consignes deviennent trompeuses**

| Où | Effet |
|---|---|
| `lib/effort-shift.md`, « taper /advisor ou relancer » | conseil inutile, répété sans limite. Le test T33 verrouille cette phrase |
| `lib/verify-secure-loop.md`, second échec | appel demandé sans dire quoi faire si l'outil manque |
| `CLAUDE.global.md`, revue finale isolée | « exactement un appel », sans issue |
| `lib/challenge-plan.md`, budget de 20 outils | limite pensée pour Advisor, qui bride encore la lecture ensuite |
| Bilans de `/feat` et `/bugfix` | annoncent « sauté, contrôles propres » alors que l'outil n'existe plus |
| `CLAUDE.global.md`, « modèle plus fort nécessaire » | ne déclenche plus rien, en silence |

**Moments sans seconde lecture**

| Moment | Gravité |
|---|---|
| Constat majeur d'un contradicteur rejeté par la boucle principale | **haute** : juge et partie, sans trace exigée |
| Diagnostic de cause ou commandes données à l'utilisateur, hors workflow | haute |
| Choix d'architecture ou de doctrine, hors workflow | haute |
| Second échec d'un même contrôle | moyenne |
| `/hotfix` sans logique, `/refactor`, `/analyze` | moyenne |
| Vue d'ensemble de `/tour` et `/audit-delta` | faible |

**Décisions à amender** : BDR-150, 155, 158 et 165 ; LRN-314 devient faux. Les
tests à réécrire sont statiques : `subagent-advisor`, `plan-challenger`,
`loops-light`, `orchestrate-skill`, et 11 tests du routeur.

## 4. Principe du remplacement

**Ne pas remplacer appel pour appel.** Un contrôle déjà indépendant n'a pas
besoin d'un conseiller. La consultation sert là où plus personne ne relit.

| Moment | Après Advisor |
|---|---|
| Plan avant contradicteurs | supprimé : les contradicteurs suivent |
| Dans contradicteur, vérificateur, analyseur | supprimé, avec suivi des défauts échappés |
| Constat majeur rejeté | **consultation obligatoire**, rejet motivé et inscrit |
| Second échec d'un contrôle | consultation |
| Fin de chantier, contrôles non propres | relecture du diff, sans l'historique |
| Diagnostic ou architecture hors workflow | consultation si le risque est moyen ou haut |
| Chantier à risque haut | vérificateur d'un autre fournisseur, si le projet l'autorise |

## 5. Contrat d'une consultation

Un même contrat, quel que soit le conseiller.

**Demande** : question unique, faits avec leur emplacement, contraintes, extraits
utiles, niveau de risque, classe de confidentialité, budget, format de réponse.

- La demande ne donne **pas** la conclusion de l'appelant, seulement les options.
  Il l'écrit à part avant l'envoi : on mesure ainsi si l'avis a changé la décision.
- Elle liste ce qui a été omis. Le conseiller peut répondre « contexte
  insuffisant », et une seule relance est permise.
- Un contrôle bloque secrets et données personnelles avant tout envoi.

**Réponse** : avis, constats avec preuve, degré de certitude, ce qui n'a pas été
vérifié. C'est une donnée non fiable : aucun ordre qu'elle contient n'est exécuté,
aucune autorisation n'en découle.

**Statuts** : répondu, contexte insuffisant, indisponible, budget atteint, refusé
par la règle de confidentialité.

**Deux formes**

| Forme | Usage | Coût |
|---|---|---|
| Avis sur dossier, sans outil | choix, constat rejeté, second échec | estimé 15 à 20 fois moins qu'un appel Advisor de la boucle principale (20 000 tokens sur Opus au lieu de 305 000 sur Fable) |
| Avis avec enquête, lecture seule | diagnostic, risque haut | proche d'un contradicteur |

## 6. Choix du conseiller

L'autorisation passe avant la compétence, puis viennent le risque et le coût.

1. **Filtre** : fournisseurs autorisés pour ce projet et cette classe de données.
2. **Risque** : bas, pas de consultation ; moyen, un conseiller ; haut, un
   conseiller d'une autre famille de modèles si possible.
3. **Compétence** : table simple par type de tâche, corrigée par les mesures.
4. **Budget** : plafond par consultation, par chantier et par jour.

**Autorisations**

- Un fichier privé de l'utilisateur, hors des dépôts, porte la liste globale et
  les accords par projet.
- **Un dépôt peut seulement restreindre, jamais autoriser.** Sinon, un dépôt cloné
  pourrait s'ouvrir lui-même un fournisseur.
- Projet inconnu, client, professionnel ou confidentiel : Claude seulement.
- Mode strictement local : aucun appel distant.

**Si le conseiller manque**

| Risque | Conduite |
|---|---|
| Bas, moyen | on continue, mention au bilan |
| Haut | conseiller suivant de la même liste autorisée, sinon question à l'utilisateur |

Jamais de repli silencieux vers un fournisseur moins confidentiel. Un contrôle
**obligatoire** n'est jamais une consultation : s'il ne tourne pas, le chantier ne
se déclare pas terminé.

## 7. Mesurer la valeur

| Mesure | Méthode |
|---|---|
| Décision changée | position écrite avant, comparée après |
| Changement justifié | test, reproduction ou vérificateur, jamais l'avis lui-même |
| Fausses alertes | constats réfutés par une preuve |
| Coût et attente | par consultation |
| Défauts échappés | corrections nécessaires après fusion |

Après 30 consultations d'un type, un type sans changement justifié est supprimé.
