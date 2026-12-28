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
| Constat majeur rejeté | **contrôle obligatoire** : rejet motivé, relu par un agent Claude neuf, une seule fois (`08-orchestrate.md`) |
| Second échec d'un contrôle | consultation |
| Fin de chantier, contrôles non propres | relecture du diff, sans l'historique |
| Diagnostic ou architecture hors workflow | consultation si le risque est moyen ou haut |
| Chantier à risque haut | relecture par un autre fournisseur, en plus du vérificateur, si le projet l'autorise (§ 8, étude Song) |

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
| Haut | conseiller suivant de la même liste autorisée, sinon question à l'utilisateur, posée avec les autres pendant que le travail indépendant continue |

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

## 8. Fournisseurs possibles

Pages officielles lues les 27 et 28 décembre. Aucun fournisseur n'a été appelé et
aucune commande n'a été essayée.

| Conseiller | Accès et coût | Ce qui sort de la machine | Limites | Avis |
|---|---|---|---|---|
| Agent Claude neuf | inclus dans l'abonnement | rien de plus qu'aujourd'hui | même famille de modèles ; ni délai ni plafond propre trouvés dans la documentation | **par défaut** |
| `claude -p` | décompté de l'abonnement ; un changement annoncé est suspendu | idem | session séparée ; plafond de dépense approximatif ; Fable peut être facturé sans question | seulement si un délai strict ou un isolement est nécessaire |
| Codex avec ChatGPT Plus | inclus, limité par tranche de 5 heures, limite hebdomadaire possible | le dossier envoyé, plus ce que l'outil lit | aucun plafond de tokens trouvé ; le contenu peut servir à l'entraînement si l'option du compte est active | **second conseiller**, projets personnels autorisés |
| Codex avec clé d'API | facturé à l'usage | idem, sans entraînement par défaut | coût en plus | si l'usage automatique devient régulier |
| Modèle local (Ollama, vLLM) | gratuit, matériel à fournir | rien, si le mode nuage d'Ollama est coupé | il faut au moins 16 Go de mémoire graphique pour le plus petit modèle étudié, 24 à 32 pour un modèle de 27 milliards de paramètres ; la machine actuelle ne les a pas | reporté |
| API DeepSeek, Kimi, Qwen, Mistral, Gemini | facturé à l'usage | tout le dossier | règles d'entraînement et de conservation variables ; DeepSeek traite en Chine et s'entraîne sauf refus | plus tard, un par un |

Sources : [Agent SDK et abonnement](https://support.claude.com/en/articles/15036540-use-the-claude-agent-sdk-with-your-claude-plan),
[authentification Codex](https://learn.chatgpt.com/docs/auth.md),
[limites Codex](https://learn.chatgpt.com/docs/pricing.md),
[Ollama](https://docs.ollama.com/faq.md),
[DeepSeek](https://cdn.deepseek.com/policies/en-US/deepseek-privacy-policy.html).

**Codex avec l'abonnement : un point reste ouvert.** OpenAI liste `codex exec`
parmi les usages de Plus, mais recommande une clé d'API pour l'automatisation. Ses
[conditions européennes](https://openai.com/policies/eu-terms-of-use/) interdisent
aussi d'extraire des réponses « automatiquement ou par programme ». La portée de
cette phrase sur Codex n'est pas précisée. Un avis demandé à la main paraît sans
difficulté ; un appel automatique à chaque chantier est à trancher avant de le
construire.

**Plugin officiel pour Claude Code.** Ses deux commandes de relecture sont en
lecture seule, mais `/codex:rescue` peut modifier du code. Son contrôle de fin de
tour peut, selon son propre avertissement, créer une longue boucle et épuiser les
limites. À étudier comme moyen de transport, sans ce contrôle.

### Ce que disent les études

- [Song, octobre 2026](https://arxiv.org/abs/2610.01471) : sur 150 erreurs placées
  exprès, une relecture neuve par le même modèle ne diffère pas significativement
  d'un bon modèle concurrent. Une de chaque trouve 56,7 % des erreurs, contre
  42,7 % pour deux relectures du même modèle. Un petit modèle concurrent
  n'apporte rien de plus. Un seul auteur, non relu par des pairs.
- Aucune étude trouvée ne mesure la relecture de **plans**, notre cas principal.

Conséquences :

- Là où **personne ne relit** aujourd'hui, un agent Claude neuf est un bon début :
  l'étude ne le montre pas moins bon, sans prouver qu'il est équivalent.
- Là où **un contrôle Claude neuf existe déjà** (vérificateur, contradicteurs), le
  seul écart significatif va dans l'autre sens : un second regard utile viendrait
  d'un autre modèle, fort.

Codex vient tard pour deux autres raisons : la règle par projet n'existe pas
encore, et ses conditions d'usage restent à trancher.

## 9. Deux accès externes échappent déjà à la règle

| Accès | Constat dans le code | Conséquence |
|---|---|---|
| Codex dans gstack | `/review` lance Codex sur chaque diff dès qu'il est installé et connecté. Le réglage `codex_reviews` est actif. Dix autres skills gstack sont concernées, classées dans `10-chemins-externes.md` | **se connecter à Codex suffirait à envoyer le code d'un projet client** |
| `deepseek-delegate` | seulement sur demande nommée, mais aucun contrôle du projet. Le dossier de départ est vide, sans empêcher de lire un chemin absolu, et le réseau est ouvert | l'interdiction par projet n'existe pas |

Aucun des deux n'est actif aujourd'hui : ni Codex ni le programme DeepSeek ne sont
installés. **La règle par projet doit donc exister avant toute installation.**
Elle se place dans un hook qui refuse tout appel direct à un fournisseur, et dans
un lanceur unique qui lit la liste privée.

Un dossier vide n'est pas une frontière de confidentialité. Pour l'avis sur
dossier, le conseiller n'a aucun outil : il ne reçoit que le texte envoyé. Pour
l'avis avec enquête, un fournisseur externe n'est admis qu'avec un isolement du
système vérifié par un essai de lecture interdite.
