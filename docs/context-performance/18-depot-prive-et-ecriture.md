# Dépôt privé complémentaire et confidentialité à l'écriture (lot 15A)

Conception à valider, 30 décembre 2026. Remplace `16-separation-public-prive.md`. Rien
n'est créé ni migré. **[V]** : vérifié sur des clones jetables. **[L]** : lu dans le
code. Le reste est proposé, ou à vérifier en fin de page.

## Réponse courte

- Un dépôt privé reçoit les préférences, la mémoire globale et la mémoire de travail de
  ce projet. Les ressources professionnelles vont dans un second dépôt privé.
- Il est relié par trois liens de dossier : `.claude/memory`, `tasks`, `audits`.
- Un nom protégé ne s'écrit que dans le dépôt de son projet.
- Les préférences partent en premier, seules, **sans toucher `settings.json`**.
- L'historique public reste lisible. Le retrait n'agit que sur la version courante.

## Les huit espaces

| Espace | Où | Public | Versionné | Entre machines | Qui écrit, par où | S'il manque |
|---|---|---|---|---|---|---|
| 1. Configuration générique | dépôt public | oui | oui | Git | branche puis fusion | rien ne marche |
| 2. Préférences | `~/.claude/settings.json` réel ; copie dans le dépôt privé | non | copie | Git, repris à la main | toi, l'interface | valeurs de la base |
| 3. Mémoire globale | dépôt privé, `global/` | non | oui | Git | `memory.sh`, après ton accord | aucune, dit une fois |
| 4. Mémoire d'un projet | dépôt de ce projet ; pour celui-ci, le dépôt privé | selon le projet | oui | Git | `memory.sh`, skills | dossiers locaux vides |
| 5. Leçons publiables | dépôt public, `docs/lecons/` | oui | oui | Git | toi, une par une | rien |
| 6. Ressources pro | second dépôt privé, désigné par un réglage | non | oui | Git, machines choisies | toi | le livrable s'arrête et le dit |
| 7. Mesures, caches, index, état d'`/orchestrate` | la machine | non | non | jamais | les outils | recalculés, mesures perdues |
| 8. Secrets, clés, liste privée des projets | la machine, droits 600 | non | non | à la main, gestionnaire de mots de passe | toi | contrôle strict |

Sauvegarde : le serveur Git pour 1 à 6, ton gestionnaire pour 8, aucune pour 7. La liste
privée reste hors du dépôt privé : le code refuse une liste rangée dans un dépôt Git [L,
`lib/project_policy.py`, `check_file`].

```mermaid
flowchart LR
  E[Texte à écrire] --> D{Destination}
  D -->|dépôt public| P[Contrôle strict] --> PUB[(Public : 1, 5)]
  D -->|dépôt du projet| Q[Son nom permis, pas les autres] --> PRJ[(Projet : 4)]
  D -->|dépôt privé| N[Désignations neutres] --> PRIV[(Privé : 2, 3, 4)]
  PRIV -.->|une leçon, ton accord| P
  PRO[(Ressources pro : 6)] --> LIV[Livrable]
  L[Machine : 7, 8] -.->|liste lue, jamais copiée| D
```

## Une installation publique complète sans le privé

- **Valeur neutre** : préférences de la base, charte de démonstration, trois dossiers
  de mémoire créés depuis `templates/`, ignorés par Git.
- **Absence dite** : « mémoire locale, non sauvegardée », « charte privée absente, livrable
  arrêté », « liste absente, noms non contrôlés ».
- **Test** : clone neuf, dossier personnel vide, `make test`, une entrée écrite.
- **Essai** [V] : toutes les suites, avec et sans les trois dossiers. Le retrait n'en casse
  qu'une, `memory.test.sh`, dont deux tests lisent la vraie mémoire. `rtk-rewrite` et
  `run-reconcile` échouent dans les deux cas, dans un dossier personnel de test : à
  corriger aussi. Un test de vitesse de `provider` a échoué une fois, machine chargée.
- 156 fichiers publics citent 166 entrées (BDR, LRN, BLK, EVAL). Un index public de ces
  entrées, numéro et titre relu, évite des renvois morts.

## Rattacher la mémoire privée

90 fichiers citent ces dossiers, hors documentation : 25 de skills, 11 d'agents, 10 de
`lib`, un hook, un mod, 36 de tests, 6 autres. Mieux vaut garder les mêmes chemins.

| Voie | Constaté, sauf mention [L] | Verdict |
|---|---|---|
| **Dossiers liés** | `git status` propre, `git add` refusé, `memory.sh` écrit à travers, Edit fonctionne. Passer sur une ancienne branche remplace les liens, puis le retour les enlève : le privé est intact | **retenu** |
| Fichiers réels ignorés, suivis par un dépôt à part | `git switch` vers une ancienne branche écrase sans prévenir une ligne non enregistrée ; au retour, les fichiers disparaissent | écarté |
| Dépôt imbriqué | sur une ancienne branche, les anciens fichiers arrivent dans le dépôt imbriqué ; `/orchestrate` le refuse [L] | écarté |
| Chemins par un réglage | `memory.sh -C` le permet déjà [L] ; les autres fichiers seraient à reprendre | plus tard, si besoin |

Ce que les liens demandent :

- **Commit.** `memory-commit.sh` lancé côté public répond « nothing pending », code 0 :
  la mémoire ne serait ni enregistrée ni envoyée, sans erreur. Lancé dans l'autre clone,
  il enregistre et envoie sans modification. Il doit donc suivre le lien.
- **`/orchestrate`** refuse un état atteint par un lien. Cet état devient
  `.claude/orchestration.md`, local. Douze fichiers le citent.
- **`TODO.md`.** L'outil Edit refuse un lien vers un seul fichier : lier le dossier.
- **Recherche.** `rg` et `grep -r` ne suivent pas les liens sans option (0 fichier
  trouvé au lieu de 13).
- **Verrou de `memory.sh`.** Il dépend du dépôt courant [L] et doit suivre le registre,
  sinon deux clones liés écrivent en même temps.
- **Worktrees.** Un clone de la branche allégée n'a aucun des trois dossiers. Les liens
  se posent au départ de branche et à l'ouverture de session. La mémoire devient commune
  à tous les worktrees, au lieu d'une copie par branche.

**Non essayé** : un vrai worktree et un dépôt privé séparé, leur création ayant été
refusée à l'agent d'étude. Un second clone public a joué le dépôt privé.

## Plusieurs machines

- **Même numéro.** Deux clones ont créé la même BDR-173. Le second envoi est refusé avec
  un avertissement, puis la fusion est en conflit. Une fusion automatique « union » garde
  deux BDR-173, que `memory.sh check` refuse.
  Règle : récupérer avant la première écriture. Si l'envoi est refusé, la machine en
  retard renumérote **ses seules entrées non envoyées** (commande à créer).
- **Journal** : union, à essayer. **TODO** : conflit ordinaire, réglé à la main.
- **Machine de travail** : elle reçoit le public et les ressources pro, jamais le dépôt
  privé ni un projet exclu. Git ne sait pas cacher un seul dossier d'un dépôt.
- **Jamais synchronisés** : espaces 7 et 8, `settings.local.json`, état d'`/orchestrate`,
  worktrees, verrous, transcripts.
- **macOS**, rien d'essayé : `memory-commit.sh` utilise `mapfile`, absent de bash 3.2
  [L] ; `sha256sum` y demande un repli sur `shasum -a 256` ; les chemins s'écrivent avec
  `~/`. Aucun fichier suivi ne diffère d'un autre par la seule casse [V].

## Migration

Départ : 423 fichiers (5, 409 et 9), lot 2 fusionné, aucune orchestration ouverte.

| Étape | Preuve | Retour arrière |
|---|---|---|
| 1. Copier dans le dépôt privé, à un commit noté | 423 empreintes identiques, relues depuis un second clone | rien n'a changé en public |
| 2. Fusionner le code qui accepte les deux situations, sans lier | `make test` vert avec et sans les dossiers | annuler la fusion |
| 3. Figer les écritures, recopier l'écart | mêmes empreintes, écart nul | reprendre comme avant |
| 4. Retirer du public **et** inverser `.gitignore`, même commit ; poser les liens | zéro fichier suivi, `git status` propre | annuler ce commit, puis recopier les entrées écrites depuis |
| 5. Traiter chaque branche et worktree ouvert | liste vide | la branche garde ses fichiers |
| 6. Seconde machine | écriture, envoi, relecture | enlever les liens |

Deux pièges observés :

- **Oublier `.gitignore`.** `memory-commit.sh` a aussitôt republié 415 fichiers, dans un
  clone neuf où le contrôle n'était pas actif.
- **Une ancienne branche.** Fusionner celle du lot 2 après le retrait ramène un contrat
  dans l'arbre public, sans conflit. Le contrôle ignore les fusions [L]. Il faut un test
  permanent : aucun fichier suivi dans ces trois dossiers.

Deux worktrees détachés ont aujourd'hui des changements dans ces dossiers : à examiner
avant tout retrait.

Le public garde `.claude/rules`, `.claude/settings.json`, les modèles, la documentation
et l'index. **Tout ce qui a été publié reste lisible dans l'historique et les copies.**

## Publier une leçon née en privé

Refus par défaut.

1. **Qui décide** : toi, entrée par entrée. Un accord ne vaut que pour un texte précis.
2. **Source** : un projet de client ou non déclaré n'est jamais proposé.
3. **Forme** : texte réécrit, général, sans projet, date précise ni numéro privé.
4. **Contrôle** : noms, formes connues, puis relecture des détails qui désignent.
5. **Trace** : dépôt privé, `publications.md`, avec date, entrée, décision et raison,
   refus compris. Le public ne cite pas l'entrée privée. Un agent travaille sous ton
   compte : la trace ne prouve pas ton accord.

## Lot 15A : contrôle à l'écriture

**Branchement.** Une commande `commit-check.sh text`, qui réutilise les noms et les
formes du lot 4. `memory.sh` l'appelle avant `add`, `status` et `journal`.
`memory-commit.sh` l'appelle pour les plans, contrats et TODO, qui n'ont pas de rédacteur
unique ; une consigne va dans `contract-interview.md` et `capitalize-commit.md`.

| Destination | Noms | Autres formes |
|---|---|---|
| public (suit `.commit-check.json`) | tous refusés | refusées, dossier personnel et heure compris |
| dépôt d'un projet déclaré | le sien permis, les autres refusés | accès refusés, le reste averti |
| dépôt privé | tous refusés, désignation neutre | accès refusés, le reste averti |
| dossier local ignoré par Git | comme le dépôt privé | comme le dépôt privé |
| inconnue | comme public | comme public |

La classe d'un projet, ou ta parole sur elle, n'accorde rien. **Deux projets d'une même organisation** : avec une
entrée chacun, le nom du second est refusé dans le premier [V]. Avec une seule entrée
pour le dossier commun, il passe [V]. Les noms déclarés ne seront donc libérés que si
l'entrée désigne exactement le projet.

**Désignations.** `projet-` et cinq caractères tirés au hasard, dans un champ `alias` de
la liste privée, après recherche dans l'historique public (0,5 s sur `.claude/`). Les
anciennes ne resservent pas. Le code actuel rejette tout champ inconnu, donc la liste
entière [V] : le code se met à jour sur chaque machine **avant** la liste.

**Message** :

```
memory: REFUSED, nothing written: private-name (body, line 3)
  write "projet-k7m2q" instead
```

**Liste jamais créée** : vers un dépôt public, refus avec la commande à lancer ; ailleurs,
formes seules et un avertissement. **Liste illisible ou mal formée** : refus partout.

**Fausses alertes** : 0 sur 6 027 lignes, avec trois projets inventés ; à refaire avec tes
vrais noms. Dix lignes actuelles portent un dossier personnel, neuf une heure :
la règle ne vaut que pour les nouvelles. **Coût** : environ 30 ms de démarrage, plus la
recherche ; total à mesurer.

**Ne verra pas** : faute de frappe ou périphrase [V, les deux passent], alias non
déclaré, projet personnel sans nom déclaré, messages de commit, noms de branche, fusions.

## Préférences : le plus petit pas sûr

`link.sh` accepte un fichier réel, y met la base et garde tes neuf clés personnelles. Le
premier passage remplace le lien par une copie identique.

- **Fichiers** : `link.sh`, `doctor.sh`, `hooks/statusline.sh`, un script et son test.
  `settings.json` ne change pas. Aucune dépendance avec les autres décisions.
- **Avant le lot 2** : tes changements locaux (`model`, `modelSettings`) sortent du
  fichier suivi, et ne bloquent plus la fusion. Tu restaures toi-même ce fichier après
  comparaison.
- **Après le lot 2** : retirer les huit clés personnelles de la base. Faits en
  parallèle, ces deux retraits donnent un conflit [V].
- **À la fusion du lot 2** : lancer `make link` aussitôt. Sinon le fichier réel appelle
  encore un hook supprimé.
- **Preuve** : base plus préférences redonne la configuration active, clé pour clé [V] ;
  avec le lot 2, seules ses douze lignes manquent [V].
- **Retour arrière** : reposer le lien.

## Étapes

| Étape | Effort | Attend | Fichiers | Acceptation |
|---|---|---|---|---|
| A. Préférences | S | rien | ci-dessus | valeurs actives inchangées ; refus ou hook absent signalé en erreur |
| B. 15A | M | rien ; `memory-commit.sh` avant D | `commit_check.py`, `project_policy.py`, `memory.sh`, `memory-commit.sh`, deux consignes | un nom inventé refusé, fichier intact, par chaque voie |
| C. Clés hors de la base | S | A, lot 2 | `settings.json`, `doctor.sh` | même configuration active |
| D. Code des liens | M | A, B | `link.sh`, `memory.sh`, `memory-commit.sh`, `gitflow.sh`, `session-start.sh` | tests verts avec et sans privé |
| E. État d'`/orchestrate` | S | lot 2 | `orchestration.sh`, skill, tests | une reprise réelle réussit |
| F. Migration | M | C, D, E, dépôt créé par toi | `.claude/`, `.gitignore`, index | tableau de migration |
| G. Ressources pro | S | rien | skill des livrables | HTML identique octet pour octet |

A, B et G peuvent avancer ensemble. D suit A et B : mêmes fichiers. E ne se fait pas en
même temps que les lots 12 et 13.

## Risques

- Mémoire jamais envoyée : `memory-commit.sh` échoue bruyamment, retard affiché à
  l'ouverture.
- Protection de la base absente du fichier réel : écart signalé en erreur.
- Branche ou clone qui republie : test permanent, contrôle actif dans chaque clone.

## Tes décisions

| Question | Recommandation |
|---|---|
| 1. Rattachement | dossiers liés |
| 2. Nombre de dépôts privés | **remplacé** (document 22) : un par projet ou par client, un pour la mémoire globale, un pour les ressources pro |
| 3. `.claude/` public actuel | retiré de la version courante, avec un index |
| 4. Vrais noms dans le dépôt privé | non, désignations neutres |
| 5. Projets de clients comme source publique | jamais |
| 6. Ordre | A, lot 2, C ; B et G à côté ; puis D, E, F |

## Réponses de la documentation officielle

Pages lues le 30 décembre 2026. « Non dit » signifie que les pages lues n'en parlent pas.

1. `~/.claude/settings.json` réel ou lié, gardé par l'interface : non dit, à essayer.
2. **Oui, un dossier lié change les permissions**
   ([permissions](https://code.claude.com/docs/en/permissions)). Si la cible est hors des
   dossiers de travail, l'écriture n'est pas approuvée d'office en `acceptEdits`. En mode auto,
   elle demande l'accord de l'utilisateur, sauf règle qui l'autorise.
   - La cible doit donc être déclarée dans `additionalDirectories`, dans le
     `settings.local.json` **du projet**. Dans les réglages de l'utilisateur, elle ouvrirait le
     dossier à tous les projets (vérifié, document 22).
   - Cette clé ouvre, elle n'isole rien : il faut un garde et un bac à sable en plus.
   - Une règle d'autorisation doit couvrir le chemin demandé et la cible. Une interdiction
     s'applique si l'un des deux correspond : les protections actuelles tiennent.
   - Un fichier lié lui-même est refusé par Edit et Write. Lier des dossiers, jamais des
     fichiers.
3. Grep et Glob dans un dossier lié : non dit, à essayer.
4. `worktree.symlinkDirectories` existe. Worktrees d'agents : non dit, à essayer.
5. Lecture par un mod d'un fichier lié : non dit, à essayer.

**Essais faits :** `22-depot-prive-essais.md` donne les six preuves et l'architecture retenue.
