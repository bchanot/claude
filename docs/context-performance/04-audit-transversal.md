# Audit transversal

Les chiffres viennent de `01-mesures.md`. Chaque constat est marqué **démontré**,
**probable** ou **hypothèse**.

## 1. Carte des composants

```mermaid
flowchart TD
  U[Utilisateur] --> M[Boucle principale]
  M -->|charge| S[Skills et règles]
  M -->|lance| X[Exécutants]
  M -->|lance| G[Contrôles indépendants]
  G --> G1[Contradicteurs]
  G --> G2[Vérificateur]
  G --> G3[Sécurité]
  C[Contrat] --> X
  C --> G2
  O[Orchestrate] -->|un lot = un workflow| M
  R[Routeur] -.modèle et effort.-> M
  R -.fixe au lancement.-> X
  R -.fixe au lancement.-> G
  H[Hooks et permissions] -.filtrent chaque outil.-> M
  H -.filtrent chaque outil.-> X
  H -.filtrent chaque outil.-> G
  K[Registres Markdown] -->|rappel| M
  A[Advisor, fin le 5 janvier] -.-> M
  A -.-> G
```

Ce qui tient bien et reste en place : contrats, contrôles indépendants, gitflow,
hooks (moins de 0,5 h cumulée pour plus de 28 000 passages), registres,
`/orchestrate`.

## 2. Contexte

**Problème.** 75 % des requêtes principales dépassent 200 000 tokens. Écrire et
relire ce contexte coûte 23 % du total, contre 5 % pour les réponses.

| Constat | Statut |
|---|---|
| Un agent générique démarre à 58 600 tokens, un agent typé vers 30 000. L'écart, 28 000 tokens, se répète sur 1 150 lancements | démontré |
| Cause de l'écart : liste des skills et des agents. Les instructions globales, elles, vont à tous les agents | démontré pour l'essentiel |
| 53 % des sorties d'outils sont des lectures de fichiers faites par `sed`, `cat`, `git`, `grep` | démontré |
| Les relectures identiques par un même agent sont un faux problème (0,1 %) | démontré |
| Une requête au-delà de 600 000 tokens coûte 1,6 à 2 fois plus qu'une requête entre 200 000 et 300 000 | estimé |
| Entre 200 000 et 400 000 tokens, le seuil de compaction change peu le coût ; à un million, il l'augmente | estimé par rejeu (`07-contexte.md`), effet sur la qualité inconnu |

**Propositions**

1. **Exécutants typés à la place des agents génériques** pour les tâches qui
   reviennent (exécution de lot, relecture de tâche, rédaction). Ils ne reçoivent
   que ce qui leur sert. Vérification : contexte de départ, et taux de première
   passe inchangé.
2. **Extraits de dossier partagés** : le chef d'un chantier fournit aux contrôles
   les passages déjà lus, avec leur emplacement, et le droit d'aller vérifier.
   Gain borné à 5,8 % des sorties d'outils.
3. **Compactage aux frontières de phase**, à partir d'un point de reprise écrit.
   À mesurer avant tout changement du seuil.
4. **Écarté** : un détecteur de relectures. Il n'y a rien à gagner.

Toute sortie coupée dit qu'elle l'est et donne la commande pour lire la suite.
C'est déjà la règle, elle reste obligatoire.

## 3. Contrôles et boucles de correction

**Problème.** 52 % des chantiers échouent à la première vérification.

- Les écarts sont surtout de vrais défauts (indicatif, une cinquantaine lus). Le
  contrôle fait donc son travail : l'affaiblir serait une erreur.
- Des familles reviennent : preuve absente ou périmée, documentation fausse, test
  qui ne couvre pas une clause, critère impossible à vérifier sur place.
- Le contrôle de sécurité bloque 2 % des passages. C'est normal : son rôle est de
  rattraper des cas rares et graves.

**Propositions**

1. **Contrôle du contrat avant l'exécution**, par script : chaque critère a une
   commande, un résultat attendu et un lieu d'exécution possible. Un critère qui
   demande un navigateur ou une CI est marqué dès le départ.
2. **Liste de sortie de l'exécutant** : chaque clause reliée à un test ou à une
   preuve datée du commit livré.
3. **Reprise ciblée** : après correction, le vérificateur relit les critères
   touchés et tout ce que la correction peut atteindre, puis fait une passe
   complète finale. La profondeur suit le risque, jamais en dessous du minimum.

Cible : première passe de 48 % à 65 %, sans baisse sur le banc de cas
(`09-qualite.md`) ni hausse des défauts découverts après la fusion.

## 4. Autonomie

**Problème.** 1 480 interruptions en cinq semaines. La plus grosse cause, des
règles de projet trop larges, est déjà corrigée.

**Décision ou ajustement.** Trois catégories, à écrire dans une règle unique que
tous les workflows citent :

| Catégorie | Exemples | Conduite |
|---|---|---|
| Ajustement | corriger un test faux, préciser un critère sans l'abaisser, amélioration réversible, correction exigée par le contrat | fait seul, inscrit au journal des ajustements, montré au bilan |
| Décision | critère abaissé ou abandonné, périmètre, comportement visible non prévu, protection | question |
| Confirmation protégée | fusion, perte possible, action irréversible | question, toujours |

Dans le doute, c'est une décision. Le vérificateur relit le journal : un
ajustement qui abaisse un critère devient un écart. L'autonomie est ainsi
contrôlée par un tiers, pas par celui qui en profite.

**Autres points**

- **Autorisations** : un registre par chantier (action, cible, durée) évite de
  redemander. Il ne remplace jamais une règle de permission.
- **Attentes** : les questions partent groupées, le travail indépendant continue.
- **Arrêt** : fin de chantier, décision nécessaire, ou même échec répété. Un
  compteur d'échecs identiques remplace les relances à l'aveugle.
- **Refus sans verdict** : reste de 0,4 à 0,9 % des commandes. Une commande que le
  hook va réécrire doit partir seule. À surveiller, pas prioritaire.

## 5. Mémoire

**Problème.** Le rappel propose souvent la mauvaise entrée, et parfois aucune.

Banc d'essai local : 36 demandes réelles, et les entrées réellement consultées
ensuite dans le même tour (indicatif, petit échantillon).

| Classement | Bonne entrée dans les 10 premières | Rappel à 30 |
|---|---|---|
| BM25, proche de l'actuel | 42 % | 40 % |
| BM25, titre renforcé | 42 % | 39 % |
| BM25, mots réduits à la racine | 39 % | 38 % |
| Suites de 4 lettres | 42 % | 43 % |
| Hasard | 31 % | 34 % |

- **36 % des entrées utiles n'ont aucun mot en commun avec la demande.** 34
  demandes sur 36 sont en français, et les registres sont en anglais.
- Aucun réglage lexical ne corrige cela. **Je retire donc ma première réserve sur
  la recherche sémantique** : elle, ou une traduction de la demande, est justifiée
  à l'essai.
- Limite : une entrée consultée peut répondre au travail en cours plus qu'à la
  demande. La vraie marge est sans doute plus faible.

| Solution | Corrige l'écart de langue | Latence | Complexité |
|---|---|---|---|
| BM25 actuel | non | quelques ms | nulle |
| Demande traduite et enrichie par Haiku, puis BM25 | oui, probable | comprise dans l'appel Haiku actuel, ou un appel de plus | faible |
| Vecteurs multilingues locaux | oui, probable | dizaines de ms, modèle à charger | moyenne : modèle, index, mises à jour |
| Hybride et reclassement | oui, probable | somme des deux | élevée |

**Recommandation** : comparer d'abord la traduction de la demande à un modèle
local multilingue, sur au moins 100 demandes. Garder la plus simple si l'écart est
inférieur à 10 points.

**Niveaux** (un seul format Markdown, un index reconstructible par niveau) :

| Niveau | Contenu | Durée |
|---|---|---|
| Global | préférences, règles générales | longue, magasin privé |
| Technologique | leçon liée à un outil et à sa version | jusqu'à péremption de la version |
| Projet | registres actuels | longue, dans le projet |
| Fonctionnalité | contrat, plan, journal des ajustements | jusqu'à la fusion, puis résumé |
| Orchestration | état des lots, points de reprise | durée du chantier |
| Session, agent | contexte de travail | effacé, sauf leçon promue |

**Promotion** : proposition généralisée et anonymisée, contrôle automatique des
noms, chemins et identifiants, puis accord individuel. Un projet client est exclu
à la source. L'entrée promue garde sa date et son motif, et une référence locale
hors du dépôt.

## 6. Communication entre agents

| Mécanisme | Avis |
|---|---|
| Rapports au chef de chantier (actuel) | garder : autorité claire |
| Agent Teams | expérimental, sessions complètes, interactif seulement : à observer |
| Messagerie par fichiers | utile seulement entre fournisseurs différents, avec expéditeur fixé par le lanceur |

Règle : un agent externe ou délégué propose, le chef décide, un contrôle tiers
vérifie. Aucun message d'agent ne vaut autorisation.

## 7. Infrastructure

Processus, délais et reprise : `08-orchestrate.md`.

| Sujet | Constat | Proposition |
|---|---|---|
| Version par session | un changement sur la branche d'intégration touche toutes les sessions ouvertes | copie figée par version, lien changé entre deux sessions ; essai de `CLAUDE_CONFIG_DIR` à faire hors configuration active |
| floor-guard | 2,6 h cumulées, médiane 0,9 s ; blocage possible sur une ligne très longue | corriger les expressions lentes, puis la mémoire sur gros fichiers |
| Parallélisme | 4 agents ou plus pendant 17 % des périodes actives | limite selon mémoire et charge réelles, pas un nombre fixe |
| Fichiers temporaires | plusieurs dizaines de Go constatés le 26 décembre | nettoyage par les suites elles-mêmes, puis `/maintenance` |
| Conservation | mesures sans texte : 8 Mo pour cinq semaines | transcripts 30 jours, mesures 12 mois, agrégats sans limite, purge sur seuil de taille |
| Tableau de bord | données prêtes | page locale produite à la demande, sans serveur permanent |

## 8. Apprentissage adaptatif

Première étape : **observation seule**. Un journal local note réglage, type de
tâche, résultat des tests et du vérificateur, durée et coût.

- Seule preuve de réussite : un test, une compilation ou un contrôle indépendant,
  joué après la dernière modification.
- Un agent qui a modifié son propre contrôle ne compte pas.
- Comparaisons à l'intérieur d'un chantier, avec tirage au sort quand les deux
  réglages sont admis.
- Passage à la recommandation : au moins 30 chantiers indépendants par réglage.
- Jamais modifiables par apprentissage : sécurité, permissions, contrôles
  obligatoires.

## 9. Ruflo, lu dans son code

Commit `497369ce`, licence MIT, rien n'a été exécuté.

| Annoncé | Réalité dans le code |
|---|---|
| Routage qui apprend | apprend pour ses propres appels seulement ; une réponse sans erreur compte comme une réussite |
| Essaim et consensus | compteur de votes fournis par l'appelant, aucun modèle consulté |
| Mémoire vectorielle et BM25 | présente ; repli sur des vecteurs sans signification si le modèle manque |
| Recherche « 150 à 12 500 fois plus rapide » | démenti par son propre dépôt, qui mesure 1,9 à 4,7 |
| File de fusion | absente : fusions à la suite, sans gestion de conflit |

L'installation ajoute des autorisations larges, télécharge des messages
promotionnels et écrit dans les réglages globaux. Cela confirme le choix de ne pas
l'installer.

**À réécrire en petit**

| Idée | Où elle servirait | Faiblesse à corriger |
|---|---|---|
| Une réussite est un code de sortie, après la dernière modification | apprentissage, preuves | contournable par un script qui écrit les fichiers |
| Trois leçons rappelées au plus, avec source | mémoire | pas de date de fin |
| Arrêt sur échec identique répété | autonomie | en mémoire seulement, jamais branché chez eux |
| Budget de lancements partagé entre projets | conseillers externes | compte les lancements, pas le coût |
| Lancement d'un second modèle en lecture seule | consultation | liste d'interdits au lieu d'une liste d'autorisés |
