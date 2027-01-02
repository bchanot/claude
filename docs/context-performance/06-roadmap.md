# Roadmap détaillée

Validée le 28 décembre 2026, avec les précisions intégrées ci-dessous.

| Lot | État |
|---|---|
| 1 | terminé le 28 décembre 2026 |
| 2 | plan recalé sur `develop` le 30 décembre 2026, attend ta validation |
| 3 | fusionné dans `develop` le 30 décembre 2026, hook non branché ; activation interdite avant le lot 3B |
| 4 | fusionné le 30 décembre 2026 ; contrôle de commit actif, mesures lancées le même jour |
| 20 | fusionné le 30 décembre 2026, 9 critères sur 10, écart accepté |
| noms neutres | fusionné le 30 décembre 2026 : 72 fichiers avec un nom protégé, 28 après |
| 3B | conception écrite (`20-lot-3b-conception.md`), développement en vague 3 |
| 15A et dépôt privé | conception (`18-depot-prive-et-ecriture.md`) |
| 18 | étude et prototype jetable faits (`17-configuration-par-session.md`), rien d'activé |
| autres | pas commencés |

Ordre, dépendances et parallélisation de la vague 2 : `21-carte-vague-2.md`.

**Mise à jour validée le 31 décembre 2026** : le retour de terrain sur `/orchestrate`
(`29-retour-terrain-orchestrate.md`) découpe et avance une partie des lots 6, 9 et 13, et
complète les lots 4, 8 et 12. Les fiches ci-dessous restent la base ; en cas d'écart, le
document 29 l'emporte.

La validation ne vaut accord ni pour modifier un réglage actif, ni pour fusionner,
ni pour activer un fournisseur.

**Effort** : S, un `/feat` ou `/bugfix` ; M, un `/ship-feature` ou deux à trois
petits chantiers ; L, plusieurs chantiers.
**Preuve** : démontrée (mesurée ici), probable (indices), à prouver (hypothèse).

## Vue d'ensemble

| Lot | Vague | Priorité | Effort | Dépend de | Bénéfice principal | Preuve |
|---|---|---|---|---|---|---|
| 1. Référence avant changement | 0 | haute | S | rien | comparaisons possibles | démontrée |
| 2. Fin d'Advisor, constats rejetés | 1 | haute | M | 1 | jusqu'à 29 % du coût, un trou de contrôle fermé | coût démontré, qualité à prouver |
| 3. Barrière des fournisseurs | 1 | haute | M | rien | aucune fuite vers un tiers | risque démontré |
| 3B. Fournisseurs refusés par défaut | 2 (conception), 3 | haute | M | 2, 3 | une autorisation qui ne dépend plus de l'écriture d'une commande | risque démontré |
| 4. Mesures et conservation | 1 | haute | M | rien | juger chaque lot | démontrée |
| 5. Banc de qualité | 2 | haute | M | 1, 2, 4 | voir une baisse du contrôle | à prouver |
| 6. Attentes et approbations | 3, étude dès la 2 | moyenne | S | 4 | plus d'attente d'une nuit | démontrée |
| 7. Routage exact | 2 | moyenne | S | 2 | annonces vraies | démontrée |
| 8. Règle d'autonomie | 3 | haute | M | 2, 7 | moins de questions | probable |
| 9. Contrats vérifiés avant exécution | 4 | haute | M | 5, 8 | moins de reprises | probable |
| 10. Contexte : départ des agents | 3 | moyenne | M | 4, 5, 7 | 1 à 3 % du coût | probable |
| 11. Contexte : compaction et session | 4 | moyenne | M | 4, 5, 10 | consignes gardées, coût maîtrisé | probable |
| 12. Orchestrate : processus et ressources | 3 | haute | M | 4, essai supervisé | plus de commande bloquée | démontrée |
| 13. Orchestrate : reprise et preuves | 4 | haute | L | 6, 8, 12 | reprise sûre, moins d'attente | probable |
| 14. Mémoire : banc et recherche | 5 | moyenne | M | 4 | meilleur rappel | probable |
| 15A. Confidentialité dès l'écriture, dépôt privé | 2 | haute | M | 4 | rien de privé n'atteint le dépôt public | risque démontré |
| 15. Mémoire : niveaux et hygiène | 6 | moyenne | L | 14, 15A | mémoire entre projets, sans fuite | à prouver |
| 16. Consultation facultative | 5 | moyenne | M | 2, 3, 4, 8 | second regard là où il manque | à prouver |
| 17. Adaptateurs externes, sans activation | 6 | basse | M | 3B, 16 | ouverture à d'autres modèles | à prouver |
| 18. Configuration figée par session | 2 | haute | M | préférences séparées | une fusion ne change plus les sessions ouvertes | démontrée sur un prototype |
| 19. Observation adaptative | 6 | basse | S | 4, 5, 9 | données pour choisir plus tard | à prouver |
| 20. floor-guard : contenu déchiffré, puis vitesse | 1 | haute | M | rien | plus de contenu en clair sur disque | démontrée |
| 21. Composants externes : origines et veille | après les optimisations | basse | à estimer | 2, préférences séparées | moins de retard, de doublons et de dette | à prouver |

```mermaid
flowchart LR
  L1[1 Référence] --> L2[2 Fin d'Advisor]
  L2 --> L5[5 Banc]
  L4[4 Mesures] --> L5
  L4 --> L6[6 Attentes]
  L2 --> L7[7 Routage]
  L7 --> L8[8 Autonomie]
  L5 --> L9[9 Contrats]
  L8 --> L9
  L5 --> L10[10 Départ des agents]
  L7 --> L10
  L10 --> L11[11 Compaction]
  L4 --> L12[12 Processus]
  E[Essai supervisé] --> L12
  L6 --> L13[13 Reprise et preuves]
  L8 --> L13
  L12 --> L13
  L4 --> L14[14 Recherche mémoire]
  L14 --> L15[15 Niveaux mémoire]
  L3[3 Barrière] --> L3B[3B Refus par défaut]
  L2 --> L3B
  L3B --> ACT[Activation du hook, fournisseur réel]
  L3B --> L17
  L3 --> L16[16 Consultation]
  L8 --> L16
  L16 --> L17[17 Adaptateurs]
  L3 --> L18[18 Version figée]
  L4 --> L18
  L9 --> L19[19 Observation]
  L20[20 floor-guard]
```

Le schéma montre les liens principaux ; le tableau fait foi.

L'**essai supervisé** de `/orchestrate`, déjà prévu, se place en vague 2, après la
fusion du lot 2. Il se fait avec toi, sur deux petits lots réels. Ses constats
fixent le contenu des lots 12 et 13.

## Parallélisation et fichiers partagés

Relevé dans le dépôt : qui cite, déclare ou teste quoi. Chaque lot refait ce relevé
au départ.

| Fichiers | Lots qui les modifient | Règle |
|---|---|---|
| `settings.json` | 2 (hook et modèle d'Advisor), 3B, 4, 6, 18 | un seul à la fois |
| `CLAUDE.global.md` | 2, 7, 8, 10, 16 | un seul à la fois, dans cet ordre |
| `lib/effort-shift.md` | 2, 7 | 7 après 2 |
| `lib/challenge-plan.md`, `lib/verify-secure-loop.md` | 2, 8, 9 | un seul à la fois |
| Skills de workflow (`/feat`, `/bugfix`, `/hotfix`, `/ship-feature`) | 2, 4, 6, 7, 8, 9, 11 | un seul à la fois |
| Autres skills qui lancent des agents | 2, 7, 10 | un seul à la fois |
| `agents/*` | 2, 9, 10, 12, 13 | fichiers répartis avant le départ |
| `hooks/` | 2, 3, 3B, 6, 12 | un fichier par lot, 3B après 3 |
| `mods/model-router` et ses tests | 2, 7 | 7 après 2 |
| `lib/memory-feedback` (lecture d'Advisor) | 2, 4 | 4 après 2 |
| `skills/orchestrate`, `lib/orchestration.sh` et leurs tests | 2, 12, 13 | un seul à la fois |
| `mods/memory`, `lib/memory.sh` | 14, 15 | 15 après 14 |
| `lib/floor-guard.sh` | 13, 20 | 13 après 20 |

**Le travail se fait en parallèle, les fusions se font à la suite.** En vague 1 :

| Lot | Peut avancer tout de suite | Attend |
|---|---|---|
| 2 | tout | rien, il fusionne en premier |
| 3 | inventaire, lanceur, hook, faux fournisseurs | rien : il ne touche plus `settings.json`, le raccordement est passé au lot 3B |
| 4 | extracteur, conservation, tests | la fusion de 2 pour `/bugfix` et `lib/memory-feedback`, puis celle de 3 pour `settings.json` |
| 20 | tout | une place libre |

La même règle prime sur les vagues suivantes : le lot 10 attend 8 pour
`CLAUDE.global.md`, le lot 11 attend 9 pour les skills.

Trois lots actifs au plus, le lot 20 prenant la première place libre. Le facteur
limitant sera ta relecture.

## Préalable : séparer préférences et configuration partagée

Aujourd'hui, `~/.claude/settings.json` est un lien vers le fichier versionné. Tout
réglage fait dans l'interface modifie donc le dépôt public. À étudier avant la fusion
du lot 2, sans rien changer (effort S) :

| Piste | À vérifier |
|---|---|
| fichier généré à partir d'une base partagée et d'un fichier privé | l'interface réécrit le fichier généré : comment récupérer ses changements |
| préférences dans un fichier local lu nativement | lesquels Claude Code lit hors d'un projet, et avec quelle priorité |
| lien actuel gardé, contrôle avant commit qui bloque les clés personnelles | ne supprime pas le conflit de fusion, seulement la fuite |

Le seuil de compaction d'un million reste en place jusqu'au lot 11.

## Conditions d'intégration, communes à tous les lots

1. Une branche et un worktree par lot, à jour avec `develop`.
2. `make test` vert sur le résultat assemblé.
3. Vérificateur et contrôle de sécurité rendus sur le dernier commit de la branche.
4. Comparaison avant et après jointe au bilan.
5. Aucune donnée privée dans le dépôt.
6. Fusion entre deux sessions, sur ton accord explicite.
7. **Tes modifications locales de `settings.json` traitées avant la première fusion
   qui touche ce fichier.** Git refusera cette fusion tant qu'elles ne sont pas
   enregistrées. Elles ne seront ni mises de côté, ni écrasées par un lot. Aucun
   commit de ce fichier sans son diff exact montré avant, réglages personnels et
   changements du chantier séparés.
8. **Aucune orchestration ouverte quand on fusionne un lot qui modifie
   `/orchestrate`, ses scripts ou un workflow qu'elle utilise** (2, 6, 7, 8, 9, 11,
   12, 13). Une fusion change aussitôt les consignes de toutes les sessions.

**Retour arrière commun** : annuler la fusion par un nouveau commit, sans réécrire
l'historique. Les fiches ne citent que ce qui s'y ajoute.

---

## Lot 1. Référence avant changement

| | |
|---|---|
| Objectif | geler l'état actuel avant de toucher à quoi que ce soit |
| Problème résolu | après le retrait d'Advisor, plus aucun « avant » ne pourra être recréé |
| État | **terminé** |
| Contenu | dernier relevé des indicateurs (coût, durée, interruptions, première passe, reprises) ; mise à jour des 116 rapports de contrôle déjà mis de côté, pour ce dépôt seulement |
| Priorité | haute : une session inactive depuis 7 jours peut être purgée |
| Parallèle | non, il est court et ouvre la suite |
| Bénéfices | un « avant » fiable pour tous les lots (démontré : le relevé existe déjà) |
| Risques | données privées : tout reste local, droits réservés à l'utilisateur |
| Compatibilité | aucune modification |
| Acceptation | indicateurs recalculés deux fois à l'identique ; empreinte des fichiers notée |
| Validation | comparaison aux chiffres de `01-mesures.md` |
| Retour arrière | sans objet, rien n'est modifié |
| Ta décision | aucune en plus du départ |

**Bilan.** Deux relevés complets, identiques octet par octet. Aucune donnée perdue
depuis le premier gel. Chiffres de `01-mesures.md` retrouvés sur le premier gel, à une
session et trois agents près, sans effet sur les parts. Le premier essai différait : le filtre horaire n'atteignait pas les processus
parallèles ; corrigé, puis refait deux fois.

- Deux fenêtres sont gardées : la période entière, et la période qui suit la
  correction des règles d'approbation. **La seconde sert de référence aux lots** :
  elle ressemble davantage à la configuration actuelle.
- Les 116 contrôles de ce dépôt sont conservés avec le transcript de l'agent. Sur
  24 vérifications en écart, 18 se reconstruisent depuis un commit, les six autres
  seulement depuis le transcript.
- Le relevé complet prend environ une demi-minute : il peut être refait à chaque lot.
- La purge native semble compter à partir de la **dernière activité de la session**.
  Observé : une session longue garde des rapports bien plus vieux que la durée réglée.

## Lot 2. Fin d'Advisor et contrôle des constats rejetés

| | |
|---|---|
| Objectif | retirer Advisor proprement, fermer le trou de contrôle qu'il masquait |
| Problème résolu | six consignes fausses dès le 5 janvier ; la session principale peut écarter seule un constat majeur |
| Contenu | retrait des consignes, du hook d'information et du réglage de modèle ; adaptation du relevé mémoire et du diagnostic qui le citent ; révision de BDR-150, 155, 158 et 165 ; relecture bornée (`08-orchestrate.md`) ; budget de lecture des contradicteurs revu |
| Priorité | haute. Le 5 janvier ne bloque rien, mais les consignes deviennent fausses |
| Parallèle | avec 3, 4 et 20 |
| Bénéfices | jusqu'à 29 % du coût notionnel (démontré), moins les relectures ajoutées ; deux minutes d'attente en moins par appel de la session principale |
| Risques | défauts manqués : au plus 35 vérifications sur 154 ont pu dépendre d'Advisor ; mention oubliée |
| Compatibilité | Claude Code retire Advisor lui-même ; la configuration doit marcher avant et après cette date |
| Acceptation | aucune mention active hors historique ; chaque suite autre qu'une correction a une trace et un verdict ; les bornes tiennent dans des essais forcés (agent en échec, indécidable, troisième relecture) |
| Validation | coût, durée, interruptions et première passe comparés au lot 1 ; cas historiques rejoués sans Advisor au lot 5 |
| Retour arrière | possible jusqu'au 5 janvier. Ensuite, un défaut de qualité se corrige en renforçant le contrôle, pas en rétablissant Advisor |
| Ta décision | liste nominative des tests retirés ou réécrits, avec leur raison, avant toute modification : le verrou T33, la suite du hook, des cas dans les suites des contradicteurs, des boucles et d'`/orchestrate`, 11 tests du routeur. Puis la fusion |

## Lot 3. Barrière des fournisseurs externes

| | |
|---|---|
| Objectif | aucun envoi à un fournisseur non autorisé pour le projet |
| Problème résolu | installer et connecter Codex suffirait à envoyer du code client (`10-chemins-externes.md`) |
| Contenu | inventaire exhaustif, dont les skills gstack ; liste privée hors des dépôts ; hook qui refuse les appels directs ; lanceur commun, sans fournisseur réel ; étude du filtrage réseau natif |
| Priorité | haute, avant toute installation |
| Parallèle | avec 2, 4 et 20 |
| Bénéfices | confidentialité (risque démontré par lecture du code) |
| Risques | refus d'un usage légitime ; fausse impression de sécurité, car un hook lit le texte des commandes et ne voit pas ce qu'un script appelle |
| Compatibilité | filtrage réseau natif à l'essai ; les skills gstack doivent rester utilisables sans Codex |
| Acceptation | projet inconnu, client ou sans accord : refusé ; un dépôt ne peut pas s'autoriser lui-même ; chaque chemin de l'inventaire a un sort et une preuve ; liste des trous restants publiée |
| Validation | faux programmes et faux serveur locaux : rien reçu en cas de refus, appel reçu quand il est autorisé |
| Retour arrière | commun ; tant que rien n'est installé, l'annuler n'ouvre aucun accès |
| Ta décision | liste des projets clients, dans le fichier privé ; plus tard, filtrage réseau ou non |

Le filtrage réseau natif existe sous Linux et s'applique aussi aux agents. Sa
documentation précise qu'il n'est pas une frontière de sécurité absolue. Il peut
aussi gêner `git push` et les installations : à essayer avant de le proposer.

## Lot 3B. Fournisseurs refusés par défaut

| | |
|---|---|
| Objectif | refuser tout fournisseur supplémentaire, sauf accord explicite par projet, fournisseur et opération |
| Problème résolu | le lot 3 reconnaît des écritures de commandes, et cette liste n'a pas de fin |
| Contenu | étude dans `15-lot-3b-refus-par-defaut.md` : une seule voie, le lanceur ; aucune clé en dehors ; liste admise pour les outils MCP ; fichiers donnés un par un dans un dossier isolé ; règles de lecture des commandes gelées |
| Priorité | haute : bloque toute activation du hook et tout fournisseur réel |
| Parallèle | étude tout de suite ; développement après les fusions de 2 et 3 |
| Bénéfices | une autorisation qui ne dépend plus de la forme d'une commande (à démontrer) |
| Risques | skills gstack qui appellent Codex directement ; clé apportée par un programme, sans filtrage réseau |
| Compatibilité | liste privée du lot 3 gardée ; protections existantes inchangées ; bac à sable natif inutilisable en l'état sur la machine d'essai |
| Acceptation | même réponse depuis le dossier principal, un worktree, un sous-dossier et un agent ; projet inconnu, liste absente, invalide ou ambiguë : refus ; un contenu jugé propre n'ouvre rien ; chaque défaut grave du lot 3 fermé, avec son essai ; propriété, confidentialité et autorisation séparées dans la liste privée, organisation comprise, sans aucun droit hérité |
| Validation | faux fournisseurs et faux serveur ; les corpus du lot 3 rejoués, puis un nouveau, compté par catégorie |
| Retour arrière | lanceur fermé : aucun fournisseur accessible |
| Ta décision | le niveau visé et la seule voie avant le développement ; puis l'activation, à part |

**Ajouté le 2 janvier 2027 :** affiner l'autorisation de lire le site d'un client. Aujourd'hui, l'adresse d'un site ne laisse
passer aucun nom protégé, et `public_names` libère le nom dans toutes les questions du projet : il faut une autorisation limitée au
site. Le hook reste non branché d'ici là.

## Lot 4. Mesures durables et conservation

| | |
|---|---|
| Objectif | des mesures fiables, sans texte, conservées |
| Problème résolu | l'historique des sessions inactives disparaît ; celui des sessions longues dépasse la durée réglée ; deux calculs de coût divergent |
| Contenu | extracteur unique sans texte ; prix à jour ; suivi des défauts après fusion ; contrôle automatique avant commit des informations issues des mesures ; classement des projets (personnel, client, inconnu) ; purge des mesures par âge et par taille ; rapport local à la demande |
| Priorité | haute : tous les autres lots s'y comparent |
| Parallèle | avec 2, 3 et 20 |
| Bénéfices | indirects ; environ 8 Mo pour cinq semaines (démontré) |
| Risques | fuite de texte, de nom de projet ou d'horaire ; purge trop large |
| Compatibilité | format des transcripts non garanti par Claude Code : version relevée, format inconnu signalé |
| Acceptation | chiffres de `01-mesures.md` retrouvés ; phrases témoins absentes de toute sortie ; commit refusé s'il contient un horaire individuel, un chemin, un identifiant, un nom de projet ou un extrait de transcript ; projet inconnu traité comme client ; purge limitée à ses propres fichiers, simulée d'abord ; `/bugfix` note le commit d'origine |
| Validation | double calcul sur les données figées |
| Retour arrière | arrêt de l'extracteur ; les mesures restent lisibles |
| Ta décision | activation des durées, une fois leur comportement réel démontré |

| Donnée | Projets personnels | Projets clients ou inconnus |
|---|---|---|
| Transcripts bruts, locaux | 7 jours (30 abandonnés, voir `13-purge-native.md`) | 7 jours |
| Mesures sans texte, locales | 12 mois | 12 mois, sous un identifiant aléatoire |
| Agrégats anonymisés | durables, sous plafond de taille | jamais versionnés |
| Promotion en mémoire | sur accord, entrée par entrée | jamais |
| Fournisseur en plus de Claude | sur accord, par projet | aucun |

**À démontrer avant toute activation**, sur des sessions factices :

1. la durée d'un projet ne touche pas les transcripts des autres ;
2. ce qui arrive aux rapports d'agents d'une session encore active : la purge native
   ne les retire pas, donc « 7 jours » n'est pas tenu pour une session longue ;
3. pourquoi une session inactive depuis plus de deux mois est toujours présente.

Si la séparation n'est pas fiable, les 7 jours actuels restent pour tous.

Les totaux déjà publiés dans `01-mesures.md` mélangent tous les projets. La règle
« aucun agrégat client versionné » s'applique à partir de maintenant : le bilan du
lot 1 n'ajoute aucun total. Le sort des chiffres existants est à décider avant la
fusion de la branche d'audit. L'historique Git n'est pas réécrit sans accord.

## Lot 5. Banc de qualité

| | |
|---|---|
| Objectif | distinguer une meilleure production d'un contrôle affaibli |
| Problème résolu | compter les défauts trouvés ne prouve rien (`09-qualite.md`) |
| Contenu | 40 cas : 20 réels, 10 défauts injectés, 10 sains ; un tiers caché aux exécutants ; cas historiques d'Advisor ; enrichissement continu par les défauts réels, d'abord ceux découverts après fusion ou passés à travers plusieurs contrôles |
| Priorité | haute : les lots 9, 10 et 11 en dépendent |
| Parallèle | avec 6 et 7 |
| Bénéfices | à prouver ; voit seulement les baisses de 25 à 30 points |
| Risques | consignes réglées pour le banc ; cas trop faciles |
| Compatibilité | indépendant des versions ; un changement de modèle impose un nouveau passage de référence |
| Acceptation | verdict attendu écrit avant chaque passage ; résultat insuffisant présenté comme **non concluant** ; un contrôle volontairement affaibli est détecté ; fausses alertes comptées |
| Validation | premier passage : le contrôle sans Advisor, face aux résultats déjà figés |
| Retour arrière | banc hors des workflows, sans effet sur eux |
| Ta décision | validé : sept passages au plus, chacun annoncé avec sa consommation estimée ; un passage est sauté quand le précédent vaut référence (mêmes cas, modèle, effort et version) |

## Lot 6. Attentes et approbations des agents

| | |
|---|---|
| Objectif | ne plus laisser un agent attendre des heures une réponse évitable |
| Problème résolu | depuis la correction des règles, 20 heures d'horloge perdues en quelques jours, dont 90 % dans six attentes de plus d'une heure |
| Contenu | classement des demandes (évitable, utile, protégée) ; formes de commandes déjà permises dans les briefs ; accords demandés avant ton départ ; alerte ; travail indépendant poursuivi ; refus remonté avec sa règle |
| Priorité | moyenne : le plus gros est corrigé, il reste des cas rares et longs |
| Parallèle | avec 5 et 7 |
| Bénéfices | durée réelle des chantiers lancés avant une absence (attente démontrée, part évitable à établir) |
| Risques | élargir une permission pour gagner du temps |
| Compatibilité | s'appuie sur l'affichage natif des demandes d'agents dans la session principale |
| Acceptation | aucune demande protégée supprimée ; aucune attente de plus d'une heure sans alerte ni sans travail indépendant poursuivi, s'il en existe |
| Validation | référence prise après la correction des règles : 67 demandes, 6 de plus d'une heure |
| Retour arrière | commun, règle par règle |
| Ta décision | chaque règle de permission, présentée en liste avec son risque |

## Lot 7. Routage exact

| | |
|---|---|
| Objectif | dire vrai, et appliquer tout ce qui peut l'être |
| Problème résolu | 19 % des changements d'effort aboutissent dans la session principale, alors que l'outil annonce un effet immédiat |
| Contenu | réponse exacte (appliqué, différé, impossible) ; demande gardée jusqu'au réveil par un agent ; effort fixé au chargement d'une skill ; effort toujours explicite pour les agents génériques ; phase `apply` retirée ; enquête sur les 20 cas inexpliqués |
| Priorité | moyenne : le gain est la fiabilité, moins de 0,3 % du coût |
| Parallèle | avec 5 et 6, après la fusion de 2 |
| Bénéfices | annonces vraies et niveaux mieux respectés (démontré) ; presque aucun gain de coût |
| Risques | un niveau gardé trop longtemps après la phase |
| Compatibilité | la règle vient de l'API ; si elle change, le relevé le montre et le report se retire |
| Acceptation | annonces vraies à 100 % ; 60 % appliqués en étape, 75 à 80 % en cible ; chaque écart classé : limite native, défaut du routeur ou erreur de mesure |
| Validation | demandé et utilisé, relevés à part pour la session principale, les agents, les workflows et `/orchestrate` |
| Retour arrière | commun ; réponse exacte conservée même si le report est annulé |
| Ta décision | aucune |

Un niveau indispensable passe par un agent : c'est fiable à 100 % aujourd'hui.

## Lot 8. Règle d'autonomie

| | |
|---|---|
| Objectif | une seule règle pour savoir quand décider seul |
| Problème résolu | questions sur de simples ajustements, critères différents selon le workflow |
| Contenu | trois catégories (ajustement, décision, confirmation protégée) ; journal des ajustements ; questions groupées ; compteur d'échecs identiques |
| Priorité | haute |
| Parallèle | avec 12 |
| Bénéfices | moins d'interruptions (probable) |
| Risques | décision présentée comme un ajustement |
| Compatibilité | ne remplace aucune règle de permission native |
| Acceptation | sur 30 situations passées et classées par toi, aucune décision classée à tort en ajustement ; le vérificateur relit le journal ; arrêt au deuxième échec identique |
| Validation | questions par chantier et ajustements contestés, avant et après |
| Retour arrière | commun |
| Ta décision | classer les 30 situations, en une fois |

## Lot 9. Contrats vérifiés avant exécution

| | |
|---|---|
| Objectif | des critères vérifiables dès le départ |
| Problème résolu | 52 % des chantiers échouent à la première vérification |
| Contenu | deux chantiers. **Contrat scellé** : version d'origine conservée, modifications détectées et classées. **Contrat vérifiable** : contrôle par script de chaque critère (commande, résultat attendu, lieu d'exécution) ; liste de sortie de l'exécutant ; reprise ciblée, puis passe complète finale |
| Priorité | haute |
| Parallèle | avec 13, si les fichiers sont répartis |
| Bénéfices | première passe de 48 à 65 % (objectif, probable) |
| Risques | critères rendus plus faciles au lieu de plus clairs |
| Compatibilité | anciens contrats toujours lisibles |
| Acceptation | aucune exigence abaissée sans accord ; les six situations ci-dessous détectées et classées, essais de régression à l'appui ; banc stable ; contrats défectueux connus refusés avant l'exécution |
| Validation | tableau de lecture de `09-qualite.md` : le nombre de défauts trouvés ne décide jamais seul |
| Retour arrière | contrôle en simple avertissement d'abord, bloquant ensuite |
| Ta décision | passage de l'avertissement au blocage, pour le contrat vérifiable seulement |

**Contrat scellé.** La règle actuelle demande déjà de noter tout critère dont le sens
change, avec l'ancien texte. Elle repose sur la bonne foi de celui qui écrit, et rien
ne garde la version validée à part. Le mécanisme à étudier :

1. À la validation, une copie du contrat est commitée avant le premier lancement.
   Cette version fait référence.
2. Un script compare ensuite, critère par critère, le contrat courant à la référence.
   Toute différence non déclarée bloque.
3. Le script détecte, il ne juge pas le sens. Le vérificateur, qui reçoit les deux
   versions, classe chaque différence. Dans le doute, il retient la plus grave.

| Situation | Conduite |
|---|---|
| Précision rédactionnelle | permise, notée au bilan |
| Ajout d'une exigence | permis s'il reste dans le périmètre, noté au bilan |
| Conditions de validation modifiées | permis si la preuve est au moins aussi forte, sinon traité comme une diminution |
| Périmètre modifié | **accord explicite** |
| Exigence diminuée | **accord explicite** |
| Critère supprimé | **accord explicite** |

Un accord porte sur l'ancien et le nouveau texte, montrés côte à côte. Un critère
accepté comme non satisfait garde ce statut jusqu'au bilan : il n'est jamais compté
comme conforme.

Essais de régression : un par situation, plus les cas pièges (critère renuméroté,
diminution présentée comme une précision, commande de contrôle affaiblie sous une
phrase inchangée, référence elle-même modifiée, ancien contrat sans référence).

## Lot 10. Contexte : départ des agents

| | |
|---|---|
| Objectif | un agent reçoit ce qui lui sert, et ses règles obligatoires |
| Problème résolu | un agent générique démarre avec 28 000 tokens de plus qu'un agent typé |
| Contenu | agents typés pour les tâches fréquentes ; briefs sans doublon ; taille visée des rapports ; essai d'agents en lecture seule sans instructions globales, avec un socle obligatoire |
| Priorité | moyenne |
| Parallèle | avec 12, fichiers d'agents répartis |
| Bénéfices | 1 à 3 % du coût (probable) |
| Risques | règle de sécurité absente du contexte ; agent trop spécialisé |
| Compatibilité | option native `omitClaudeMd` ; un champ inconnu est ignoré sans erreur, donc un test vérifie son effet |
| Acceptation | départ typé proche de 30 000 tokens ; socle de sécurité contrôlé par un test ; banc et première passe stables |
| Validation | un type d'agent à la fois, à tâche comparable |
| Retour arrière | par type : retour à l'agent générique |
| Ta décision | l'essai sans instructions globales |

## Lot 11. Contexte : compaction et session principale

| | |
|---|---|
| Objectif | garder les décisions et les consignes, au meilleur seuil |
| Problème résolu | la fin des skills longues peut disparaître après une compaction ; un seuil d'un million rend la session principale environ 30 % plus chère |
| Contenu | skills de workflow sous 5 000 tokens ; point de reprise à chaque phase ; sorties de commandes bornées ; comparaison de seuils |
| Priorité | moyenne ; le test de seuil peut partir dès la fin des lots 4 et 5 |
| Parallèle | avec 13 pour le test de seuil ; les skills après la fusion de 9 |
| Bénéfices | fiabilité après compaction (risque documenté), 1 à 2 % du coût hors seuil (estimation) |
| Risques | détail perdu en compactant plus tôt ; consigne oubliée en découpant une skill |
| Compatibilité | limites natives de réinjection et seuil par modèle, relus à chaque version |
| Acceptation | dix décisions sur dix retrouvées après compaction ; étapes et règles d'échec toujours présentes ; toute coupure annoncée |
| Validation | 200 000, 400 000 et 1 000 000 comparés sur les mêmes tâches |
| Retour arrière | réglage remis à sa valeur, skill par skill |
| Ta décision | le seuil, qui est un réglage personnel ; la consommation des essais |

## Lot 12. Orchestrate : processus, délais et ressources

| | |
|---|---|
| Objectif | aucune commande sans délai, aucun processus sans propriétaire |
| Problème résolu | 12 commandes bloquées, 23 heures ; au délai natif, une commande peut continuer en arrière-plan |
| Contenu | registre des processus par lot et session ; délai par type de tâche ; entrée fermée par défaut ; plafonds selon mémoire et charge ; état des lieux des worktrees et branches |
| Priorité | haute |
| Parallèle | avec 8 et 10 |
| Bénéfices | moins de blocages (démontré), machine plus stable |
| Risques | arrêter un processus légitime ou celui d'une autre session |
| Compatibilité | option native `maxTurns` ; délais natifs de 2 et 10 minutes ; Linux et macOS, où la lecture des processus diffère |
| Acceptation | un processus étranger n'est jamais arrêté, même si son identifiant a été réutilisé ; une commande interactive échoue vite avec sa raison ; aucune suppression sans preuve de contenu intégré |
| Validation | pannes simulées : boucle, invite, arrêt brutal, mémoire basse |
| Retour arrière | observation seule d'abord, arrêt automatique ensuite |
| Ta décision | passage de l'observation à l'arrêt automatique |

## Lot 13. Orchestrate : reprise, preuves et communication

| | |
|---|---|
| Objectif | reprendre sans refaire ni perdre, prouver le commit réellement intégré |
| Problème résolu | reprise après arrêt brutal jamais vue ; alerte autorisée lue comme un échec |
| Contenu | trois chantiers : reprise et dossier de travail ; preuves et assemblage ; rapports communs, refus et travail préparatoire |
| Priorité | haute |
| Parallèle | avec 9, si les fichiers sont répartis |
| Bénéfices | reprise sûre (probable) ; travail préparatoire à prouver : un seul agent tourne 46 % du temps hors attente, en partie par nature |
| Risques | travail préparé puis périmé ; autorisation trop large à l'assemblage |
| Compatibilité | fichier d'état actuel lu tel quel |
| Acceptation | arrêt forcé à chaque étape, puis reprise correcte ; preuve refusée si le commit diffère ; autorisation limitée au lot, au fichier et au texte ; un refus n'arrête que son lot |
| Validation | essai réel à deux lots, puis comparaison du temps actif |
| Retour arrière | par chantier ; ancien format d'état toujours lisible |
| Ta décision | suites données aux constats de l'essai supervisé |

## Lot 14. Mémoire : banc et recherche

| | |
|---|---|
| Objectif | retrouver la bonne entrée, avec la solution la plus simple |
| Problème résolu | la bonne entrée est dans les dix premières 42 % du temps ; demandes en français, registres en anglais |
| Contenu | banc d'au moins 100 demandes ; comparaison de cinq voies : actuelle, lexicale bilingue, BM25, vecteurs locaux, hybride |
| Priorité | moyenne |
| Parallèle | avec 16 et 18 |
| Bénéfices | meilleur rappel (probable) |
| Risques | modèle local lourd ; banc trop petit |
| Compatibilité | registres Markdown inchangés ; fonctionne sans modèle local |
| Acceptation | pertinence, rappel, latence, mémoire et contexte ajouté mesurés pour chaque voie ; à moins de 10 points d'écart, la plus simple gagne ; index effacé puis reconstruit à l'identique |
| Validation | un tiers des demandes caché |
| Retour arrière | recherche actuelle gardée en secours |
| Ta décision | étiqueter les demandes ; toute installation d'un modèle local |

## Lot 15. Mémoire : niveaux et hygiène

| | |
|---|---|
| Objectif | séparer global, personnel, projet et client ; garder une mémoire juste |
| Problème résolu | aucune mémoire entre projets ; entrées périmées, contraires ou en double |
| Contenu | d'abord la confidentialité dès l'écriture (ci-dessous), puis trois chantiers : magasin privé et promotion ; provenance, date de fin, contradictions, doublons ; budget de contexte |
| Priorité | moyenne |
| Parallèle | avec 17 et 19 |
| Bénéfices | à prouver |
| Risques | fuite entre projets |
| Compatibilité | registres actuels inchangés, un projet sans niveaux marche comme avant |
| Acceptation | un nom protégé est refusé au moment où l'entrée s'écrit, avec une désignation neutre proposée ; aucune promotion sans accord individuel ; un projet client n'est jamais lu comme source ; contradiction signalée, jamais tranchée en silence ; budget de contexte jamais dépassé |
| Validation | projets fictifs avec phrases témoins, puis banc du lot 14 |
| Retour arrière | magasin privé coupé, registres des projets intacts |
| Ta décision | politique de promotion, puis chaque entrée |

**Confidentialité dès l'écriture** (demande du 30 décembre 2026). Journal, décisions,
apprentissages, blocages et mémoire doivent naître sans nom protégé, sans chemin
personnel ni donnée confidentielle. Le contrôle avant commit reste une seconde barrière.
- `lib/memory.sh` est le seul à écrire les registres : il peut lire la liste privée et
  refuser l'entrée avant de l'écrire, avec les mêmes règles que le contrôle du lot 4.
- Plans, contrats, tâches et documents n'ont pas de rédacteur unique : la consigne va
  dans les skills qui les écrivent, une seule fois, et le contrôle reste celui du commit.
- Un projet a une désignation neutre stable, tenue dans la liste privée. La
  correspondance n'est jamais versionnée.
- Dans le dépôt privé d'un projet, son propre nom reste permis : la règle vise ce qui
  parle d'un autre projet, ou un dépôt public.

Souhait du 30 décembre 2026 : avancer cette partie, idéalement en vague 2. Elle devient
le lot 15a, avec la séparation du public et du privé (`16-separation-public-prive.md`).
Aucun développement avant validation de la conception.

## Lot 16. Consultation facultative

| | |
|---|---|
| Objectif | un second avis là où personne ne relit |
| Problème résolu | diagnostics et choix d'architecture hors workflow |
| Contenu | contrat demande et réponse, budget, agent Claude neuf seul ; distinct du contrôle du lot 2 |
| Priorité | moyenne |
| Parallèle | avec 14 et 18 |
| Bénéfices | à prouver ; un dossier est estimé 15 à 20 fois moins cher qu'un appel d'Advisor par la session principale |
| Risques | recréer Advisor sous un autre nom |
| Compatibilité | agents natifs seulement |
| Acceptation | position écrite avant l'avis ; plafonds tenus : 2 par chantier, 10 par jour, 20 000 tokens par dossier ; l'absence d'avis ne bloque pas |
| Validation | après 30 consultations d'un type, suppression si aucun changement justifié |
| Retour arrière | interrupteur ; aucun contrôle n'en dépend |
| Ta décision | plafonds, après les premières mesures |

## Lot 17. Adaptateurs externes, sans activation

| | |
|---|---|
| Objectif | pouvoir accueillir Codex, DeepSeek, Qwen, Kimi ou un modèle hébergé chez toi |
| Problème résolu | chaque fournisseur aurait sinon son propre chemin |
| Contenu | contrat d'adaptateur ; adaptateurs essayés avec de faux fournisseurs ; `deepseek-delegate` replacé derrière le lanceur ; fiche par fournisseur : données, conditions, coût |
| Priorité | basse |
| Parallèle | avec 15 et 19 |
| Bénéfices | à prouver |
| Risques | croire qu'un agent externe hérite des protections de Claude Code |
| Compatibilité | aucune dépendance installée ; un adaptateur absent ne gêne rien |
| Acceptation | une garantie manquante entraîne un refus ; délai, réponse vide et panne traités ; aucun appel réel |
| Validation | mêmes essais pour tous les adaptateurs |
| Retour arrière | adaptateur retiré, lanceur toujours fermé par défaut |
| Ta décision | l'activation, une par une, dans une demande séparée |

## Lot 18. Configuration figée par session

| | |
|---|---|
| Objectif | une session ouverte garde sa version |
| Problème résolu | une fusion change aussitôt toutes les sessions ouvertes |
| Cas réel, 29 et 30 décembre 2026 | trois lots développés, testés ensemble et autorisés n'ont pas pu être fusionnés : cinq autres sessions ouvertes, trois au travail, dont une qui enchaîne pauses et agents. La règle de `docs/CONFIG-MERGE.md` demande le repos de toutes. Plus il y a de sessions, plus ce repos commun est rare |
| Contenu | étude de deux voies : lien vers une version figée, ou dossier de configuration par session ; essai hors configuration active |
| Priorité | moyenne ; **à réexaminer à la prochaine revue de la roadmap** (demande du 30 décembre 2026), le nombre de sessions simultanées ayant augmenté. Ses dépendances, 3 et 4, tombent avec leur fusion. Aucun développement d'ici là |
| Parallèle | avec 14 et 16 |
| Bénéfices | stabilité (probable), fusions possibles pendant le travail |
| Risques | touche tout Claude Code : connexion, mémoire, plugins, hooks |
| Compatibilité | dépend de `CLAUDE_CONFIG_DIR`, dont la portée est à vérifier ; Linux et macOS |
| Acceptation | deux sessions sur deux versions sans interférence ; protections identiques ; ancienne version gardée tant qu'une session l'utilise |
| Validation | essai complet dans un environnement jetable |
| Retour arrière | lien actuel remis en place, testé avant la bascule |
| Ta décision | la voie retenue, puis la bascule |

## Lot 19. Observation adaptative

| | |
|---|---|
| Objectif | savoir quel réglage réussit pour quelle tâche, sans rien changer seul |
| Problème résolu | les réglages actuels reposent sur des impressions |
| Contenu | journal local : réglage, type de tâche, résultat, durée, coût |
| Priorité | basse |
| Parallèle | avec 15 et 17 |
| Bénéfices | à prouver ; conclusions possibles après 30 chantiers par réglage |
| Risques | conclusion trop rapide |
| Compatibilité | lit les mesures du lot 4, sans autre dépendance |
| Acceptation | aucune écriture dans un réglage ; réussite prouvée par un contrôle indépendant ; sécurité, permissions et contrôles exclus |
| Validation | recalcul depuis les mesures du lot 4 |
| Retour arrière | arrêt du journal |
| Ta décision | tout passage à la recommandation |

## Lot 20. floor-guard : contenu déchiffré, puis vitesse

| | |
|---|---|
| Objectif | ne plus écrire de contenu déchiffré sur le disque, puis accélérer le garde |
| Problème résolu | un arrêt brutal peut laisser en clair un fichier que git chiffre ; une ligne très longue bloque ; 2,2 Go pour 8 worktrees |
| Contenu | deux chantiers dans cet ordre : lecture par flux ou en mémoire ; expression lente et mémoire bornée |
| Priorité | haute pour le premier, déjà prioritaire dans le TODO ; moyenne pour le second |
| Parallèle | avec 2, 3 et 4 |
| Bénéfices | confidentialité locale, durée et mémoire (démontré) |
| Risques | détection perdue |
| Compatibilité | git 2.41 ou plus récent, comme aujourd'hui |
| Acceptation | aucun contenu déchiffré sur disque après un arrêt brutal ; mêmes résultats sur les commits réels déjà rejoués ; mémoire bornée |
| Validation | arrêts forcés avec une phrase témoin ; rejeu de l'historique, avant et après |
| Retour arrière | commun |
| Ta décision | aucune |

## Lot 21. Composants externes : origines et veille

Ajouté au backlog le 2 janvier 2027. **Ni étude approfondie, ni développement, ni audit pour l'instant** : la
priorité reste aux optimisations de performance, de contexte et d'autonomie.

| | |
|---|---|
| Objectif | suivre ce que nous utilisons, adaptons ou remplaçons, sans accumuler de retard ni de dette |
| Problème résolu | les projets d'origine évoluent sans nous ; adaptations obsolètes, doublons, mécanismes devenus natifs dans Claude Code |
| Priorité | basse, après les optimisations en cours |
| Dépend de | lot 2 et préférences séparées, qui changent les mêmes fichiers |
| Risques | bruit, contexte en plus, code externe lancé sans contrôle |
| Ta décision | le lancement de l'étude, puis chaque mise à jour |

**1. Inventaire des origines.** Pour chaque composant externe ou dérivé : dépôt d'origine, version ou commit de référence,
mode d'intégration, adaptations locales, fonctions remplacées ou réimplémentées, raisons historiques, dépendances et
protections associées. Point de départ : `plugins.lock.json`, `.gitmodules`, les registres de `.claude/memory/`.

**2. Veille.** Étudier une vérification quotidienne légère, locale et déterministe, sans aucun token quand rien de pertinent
n'a changé : nouvelles versions, changements importants, dépréciations, correctifs de sécurité, modification des fichiers
dont nous dépendons. Deux catégories, listées plus bas : dépendances utilisées, projets à surveiller.

**3. Analyse comparative**, seulement quand une évolution pertinente existe. Cinq éléments comparés : ancienne version externe,
nouvelle version, notre configuration, nos adaptations, fonctions natives de Claude Code. Les fonctions externes remplacées par nos
workflows sont comprises. Issues possibles : mettre à jour, reprendre une seule amélioration, simplifier notre version,
revenir à l'original, supprimer une adaptation, conserver, reporter ou ignorer.

**4. Dette technique.** À chaque évolution de Claude Code ou d'une dépendance : mécanismes maison redondants, protections devenues
natives, doublons, scripts obsolètes. Une suppression ou un remplacement garde les garanties de fonction et de
sécurité, avec des preuves de non-régression.

**5. Rapports.** Alerte immédiate si c'est important et urgent, synthèse hebdomadaire sinon, rien quand il n'y a rien d'utile. Les
décisions prises sont mémorisées : une version déjà étudiée n'est pas reproposée, sauf changement significatif.

**6. Contraintes.**
- Aucun code externe récupéré n'est lancé automatiquement.
- Aucune donnée privée envoyée.
- Aucune mise à jour automatique d'un composant actif, aucune version épinglée changée en silence.
- Aucune protection diminuée.
- Aucun contexte permanent ajouté aux sessions ordinaires quand la veille n'a rien à signaler.

**À étudier plus tard :** place dans `make doctor`, `make update` ou une commande dédiée ; planification indépendante des sessions
Claude Code.

**Dépendances utilisées**, d'après `plugins.lock.json` : [superpowers](https://github.com/obra/superpowers),
[gstack](https://github.com/garrytan/gstack), [rtk](https://github.com/rtk-ai/rtk),
[agent-skills](https://github.com/addyosmani/agent-skills), [emil-design-eng](https://github.com/emilkowalski/skill),
[mengto-skills](https://github.com/MengTo/Skills),
[modern-web-guidance](https://github.com/GoogleChrome/modern-web-guidance),
[impeccable](https://www.npmjs.com/package/impeccable), [21st](https://www.npmjs.com/package/@21st-dev/cli),
[ctx7](https://www.npmjs.com/package/ctx7), [gsd](https://www.npmjs.com/package/gsd-pi),
[higgsfield](https://www.npmjs.com/package/@higgsfield/cli), [graphify](https://pypi.org/project/graphifyy/),
[semgrep](https://pypi.org/project/semgrep/). Les plugins venus d'une place de marché restent à inventorier.

**Projets à surveiller**, non installés : [Headroom](https://github.com/headroomlabs-ai/headroom),
[TokenEconomizer](https://github.com/microsoft/TokenEconomizer), [Ruflo](https://github.com/ruvnet/ruflo), déjà lu au commit
`497369ce` (document 04, partie 9). Headroom et TokenEconomizer ont de nombreuses copies : suivre ces adresses seulement.

---

## Proposition pour la vague 2, à valider

Revue du 30 décembre 2026. Rien ne démarre avant un accord. Trois lots actifs au plus.

| Ordre | Lot | Changement | Pourquoi |
|---|---|---|---|
| 1 | 2. Fin d'Advisor | reste de la vague 1 | les lots 5, 7 et 8 l'attendent ; plan à valider |
| 2 | Préférences hors du dépôt | préalable, étape b de l'étude 16 | sert aux lots 2, 15a et 18 à la fois |
| 3 | **15a. Confidentialité à l'écriture** | **moyenne → haute**, vague 6 → 2 | chaque session écrit dans un dépôt public ; petit, risque démontré |
| 4 | **18. Configuration figée par session** | **moyenne → haute**, vague 5 → 2, étude et essai d'abord | trois fusions prêtes bloquées par les sessions ouvertes |
| 5 | 5. Banc de qualité | inchangé | juger la fin d'Advisor |
| 6 | 7. Routage exact | inchangé, après 2 | |
| 7 | 3B. Refus par défaut | décisions en vague 2, développement en vague 3 | il ne bloque que l'activation, et aucun fournisseur n'est prévu maintenant |
| 8 | 6. Attentes et approbations | vague 2 → 3 | le plus gros est déjà corrigé |
| - | Petites suites | entre deux lots | `run-reconcile` en worktree propre, suite du lot 4, charte dans un dossier privé |

- **Départ possible :** 2, préférences et 15a. Le 2 et les préférences modifient tous
  deux `settings.json` : les préférences fusionnent d'abord. Le 18 prend la première
  place libre, à partir des préférences séparées.
- **Le lot 15 garde le reste en vague 6** : niveaux de mémoire, promotion,
  contradictions. Leur utilité n'est pas prouvée.
- **Conditions de départ :** vague 1 fusionnée et vérifiée, lot 2 décidé, conception de
  15a validée, essai du 18 hors de la configuration active.
- **À mesurer dès le départ :** critères ajoutés après validation, corrections, cycles
  en plus, durée et coût, défauts importants trouvés.

## Quand s'arrêter

La roadmap n'est pas un engagement à tout faire. Un point est prévu après chaque
vague. Les lots 1 à 5, 3B, 8, 9, 12 et 20 portent l'essentiel de la valeur démontrée ou
probable. Les lots 15, 16, 17 et 19 doivent encore prouver leur utilité : ils
s'annulent si les mesures ne les justifient pas.

## Décisions

**Réponses du 28 décembre 2026**

| Sujet | Décision |
|---|---|
| Ordre | validé ; trois lots actifs au plus ; fusions une par une |
| `settings.json` | seuil d'un million gardé jusqu'au lot 11 ; diff exact montré avant toute modification ; séparation des préférences à étudier |
| Projets clients | validé, tableau du lot 4 ; projet inconnu traité comme client |
| Banc de qualité | validé, sept passages au plus, chacun annoncé |
| Contrats | lot 9 renforcé par le contrat scellé |
| Historique Git | pas de réécriture sans accord |
| `/orchestrate` | utilisé quand les lots sont vraiment indépendants, jamais pour se modifier lui-même |

**Réponses du 29 décembre 2026**

| Sujet | Décision |
|---|---|
| Lot 3 | principe d'une fusion du code désactivé accepté ; aucune activation ; défauts graves bloquants avant activation |
| Lot 3B | créé ; terminé avant toute activation et tout fournisseur réel ; architecture proposée avant le développement ; pas de liste sans fin d'écritures |
| Lot 4 | règle commune des noms, page limitée à ce qui est testé |
| Lot 20 | développement lancé |
| Fins de lot | une liste fermée de corrections, une campagne, puis des constats classés : avant fusion, avant activation, à planifier, limite acceptée |

**Vague 1, mode d'exécution proposé.** Le lot 2 modifie `/orchestrate` et les
workflows. Il se fait donc par `/ship-feature`, dans sa propre session, et fusionne
quand aucune orchestration n'est ouverte. Les lots 3 et 4 avancent à côté, dans leurs
propres branches, jusqu'au point où ils attendent cette fusion.

**Plus tard, au moment du lot** : règles de permission (6), seuil de compaction (11),
arrêt automatique des processus (12), modèle local de recherche (14), politique de
promotion (15), activation d'un fournisseur (17), bascule de version (18).
