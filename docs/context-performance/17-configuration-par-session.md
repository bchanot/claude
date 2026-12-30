# Une version de configuration par session (lot 18)

Étude du 30 décembre 2026. Rien n'est développé ni activé. Essais avec Claude Code
2.1.358 sous Linux, faux serveur local, dossier personnel factice, sans réseau.

**Vérifié** : observé dans ces essais. **Lu** : vu dans le code. **À vérifier** : ni l'un
ni l'autre.

## Réponse courte

- Oui, une session peut garder sa version, reprise et compaction comprises. Vérifié avec
  deux sessions ouvertes en même temps sur deux versions.
- Un dossier de configuration séparé ne suffit pas. Nos textes nomment `~/.claude/` en dur
  785 fois : scripts et hooks continuent de suivre la version commune.
- Il faut **exporter la version et réécrire ces chemins**, puis lancer Claude Code avec
  `CLAUDE_CONFIG_DIR` sur cette version.
- La vraie connexion, les plugins installés et macOS restent à essayer.

## Ce qu'une session lit une fois, ou relit

Chaque ligne a été changée seule sous une session ouverte, puis tout ensemble. Résultat
identique avec les versions 2.1.355 à 2.1.357 pour le changement d'ensemble.

| Élément | Session ouverte | Preuve |
|---|---|---|
| `settings.json` : refus, liste des hooks, `env` | **relu aussitôt** | commande refusée au tour suivant |
| `settings.json` : `model` | gardé, même après une reprise | modèle demandé au serveur |
| Contenu d'un script de hook, `lib/` | relu à chaque appel | marqueur de version |
| Texte et description d'un skill, nouveau skill | relus au tour suivant | requête envoyée |
| Agent : définition | relue au prochain lancement ; un agent déjà parti garde son texte | requête de l'agent |
| Agent déjà parti : scripts, refus | nouveaux dès sa commande suivante | changement en plein travail |
| Code d'un mod | **relu aussitôt, sans `/reload-plugins`** | marqueur, journal de débogage |
| `CLAUDE.md` global | après `/compact`, `/clear` ou reprise ; les sous-agents reçoivent l'ancien | requête envoyée |
| Règle sans `paths:` | même chose ; en mode interactif, une règle modifiée a aussi été annoncée en cours de route | requête, transcription factice |
| Règle avec `paths:` | à la prochaine lecture d'un fichier visé | requête envoyée |
| Fichier passé par `--settings` | jamais relu | nouveau refus ignoré |
| Réglages gérés, `/etc/claude-code` | **relus aussitôt** | refus et hook ajoutés, actifs |

`docs/CONFIG-MERGE.md` est donc à corriger : mods, `env`, règles.

Changer les liens de `~/.claude` d'un coup ne fige rien. Vérifié : réglages et mods
restent anciens, skills, agents et scripts deviennent nouveaux. C'est le pire mélange.

## Voies comparées

| Voie | Isolation observée | Limite |
|---|---|---|
| 1. `CLAUDE_CONFIG_DIR` seul | réglages, textes, agents, mods | `lib/`, scripts de hooks et hooks Git suivent la version commune |
| **2. Version exportée, chemins réécrits, `CLAUDE_CONFIG_DIR`** | **tout le tableau**, hooks Git compris, agent en worktree compris | tout ce que l'on partage doit être relié |
| 3. Version montée sur un chemin fixe (`bwrap`) | tout, sans réécriture, en lecture seule | Linux seulement ; `bwrap` dans `bwrap` est refusé sur cette machine, donc le bac à sable de Claude Code serait perdu (déduit) |
| 4. `--settings` et `--plugin-dir` | réglages, hooks, mods | `CLAUDE.md` commun revenu après compaction ; skills et agents non fournis dans l'essai ; aucune correction urgente |

## Recommandation : voie 2

Un dossier par commit, partagé par les sessions qui l'utilisent. `~/.claude` reste comme
aujourd'hui pour toute session lancée sans le lanceur.

```mermaid
flowchart LR
  D[develop] -->|export, réécriture, contrôle| V1[version A]
  D -->|plus tard| V2[version B]
  L[lanceur cc] -->|note session et version| R[registre local]
  L -->|CLAUDE_CONFIG_DIR| S1[session 1]
  V1 --> S1
  V2 --> S2[session 2]
  C[~/.claude commun : connexion, historique, mémoire, état des mods] <-->|liens| S1
  C <-->|liens| S2
  P[préférences privées] -->|ajoutées au départ| S1
  U[correction urgente] -->|ajout seul| V1
  U -->|ajout seul| V2
```

**Essai sur le vrai dépôt**, commit exporté : 614 chemins réécrits, 140 scripts sans erreur
de syntaxe, les hooks de départ et les deux mods démarrent, `git push --force` est refusé.
Une première réécriture avait cassé un script à cause d'un guillemet : ce contrôle est
indispensable. Trois appels dans les mods construisent le chemin autrement et restent à
traiter à la main.

### Ce qu'un dossier séparé coupe

| Élément | Constat |
|---|---|
| Connexion | coupée ; un lien vers le fichier d'identité la rétablit (vérifié avec une identité factice). Renouvellement réel : à vérifier |
| Historique, reprise | coupés : « No conversation found ». Un lien sur `projects` les rétablit |
| `.claude.json` | séparé ; relié, il est écrit et reste un lien (un seul essai) |
| Plugins installés, état des mods | séparés ; partage par lien à vérifier |
| `memory.json`, `model-router.json`, `project-policy.json` | restent dans `~/.claude`, lus par chemin fixe (lu) |
| Sessions de fond | un service par dossier : elles gardent leur version, mais chacun coûte de la mémoire |

### Reprise

Reprendre avec l'ancienne version la rend entière. Reprendre avec une autre donne la
nouvelle partout, mêlée aux anciens textes de la conversation. `--continue` prend la
dernière conversation du dossier de travail, quelle que soit sa version. Le lanceur doit
donc noter la version de chaque session et la proposer à la reprise. Claude Code ne note
pas le dossier de configuration dans sa fiche de session (vérifié).

### Préférences

Au départ : base de la version, plus préférences privées (`12-reglages.md`), dans un vrai
fichier. Reporter vers les préférences un réglage fait dans l'interface reste à concevoir.

## Ce qui reste impossible à isoler

- **Hooks Git.** `core.hooksPath` vaut pour la machine. `GIT_CONFIG_GLOBAL` permet une
  version par session, et un dépôt garde son propre chemin (vérifié). Je conseille de ne pas
  s'en servir : ces hooks protègent aussi le terminal, une seule version doit faire foi. Ils
  ne nomment pas `~/.claude/` (lu), donc pas de mélange avec `lib/`.
- **Outils externes.** `skills-external` pèse 1,5 Go : il reste commun. Dans l'export, 52
  liens étaient cassés faute de ce dossier.
- **Fichiers du projet** : son `CLAUDE.md` et son `.claude/` viennent du dossier de travail.
- **Le programme Claude Code**, `rtk`, `bun`, et l'état commun.
- **Une session lancée autrement** (bureau, éditeur) : version commune.

Une session peut aussi modifier sa propre version : protection en écriture à prévoir.

## Corrections de sécurité et permissions

Figer ne doit jamais retarder un refus. Deux chemins fonctionnent sous une session
ouverte, sans la relancer (vérifié) :

1. **Ajouter le refus ou corriger le script dans chaque version utilisée.** Sans droit
   d'administrateur. La commande n'accepte que des ajouts et liste les versions touchées.
2. **Réglages gérés** : un seul fichier pour toutes les sessions, au rang le plus haut. Il
   faut un droit d'administrateur.

Retard inévitable : commande déjà lancée, texte déjà lu, consigne de `CLAUDE.md` avant
compaction, autre machine.

## Nettoyage des versions

| Signal | Constat |
|---|---|
| Verrou pris par le lanceur, hérité par la session | tenu pendant la session, libéré après un arrêt brutal, même si un enfant tourne encore |
| Le même verrou, session de fond | **libre alors que la session travaille** |
| Fiche native `sessions/<pid>.json` | présente aussi en fond ; reste après un arrêt brutal ; numéro de processus et heure de départ permettent de la contrôler |

Il faut donc les deux. Une version se retire si le verrou est libre, qu'aucune fiche
vivante n'existe, qu'aucun service de fond ne tourne, et qu'aucune session reprenable ne la
cite. Au moindre doute, on garde. Un commit se réexporte de toute façon. L'outil natif
nettoie les conversations, il ne connaît pas nos versions.

## Coûts mesurés

| Mesure | Valeur |
|---|---|
| Une version | 535 fichiers, 6,3 Mo sur disque, export en 0,3 s |
| Rythme | 40 intégrations sur `develop` en 30 jours, soit 250 Mo sans aucun nettoyage |
| Départ et une réponse, configuration factice, 15 passages | 0,18 s commun, 0,19 s figé |
| Mémoire | pas de coût propre attendu par session ; avec sessions de fond, environ 0,5 Go par version, pages partagées comptées plusieurs fois |

## Nouvelle version de Claude Code

La relecture à chaud et la forme des fiches sont des observations, sans garantie. Le banc
d'essai se rejoue en quelques minutes à chaque mise à jour. S'il échoue, le lanceur revient à
la configuration commune et le dit.

## Autres machines (non testé)

- **macOS** : la voie 2 n'exige aucun montage. À vérifier : trousseau, relecture à chaud,
  verrou.
- **À distance** : une autre machine a son propre dépôt. Session cloud : à vérifier.

## Retour arrière

Lancer sans la variable suffit : `~/.claude` n'a pas bougé et garde les conversations.

## Fichiers touchés par le développement

| Fichier | Changement | Partagé avec |
|---|---|---|
| nouveau `lib/config-version.sh` et ses tests | export, réécriture, contrôle, registre, nettoyage, ajout urgent | aucun |
| `lib/cc.sh` | choix de la version, reprise | aucun lot connu |
| `mods/*/hooks/register.ts` | trois chemins | lots 2 et 7, pour le routeur |
| `lib/profile.sh`, `lib/detect-plugins.sh`, `doctor.sh`, `link.sh` | bon `settings.json`, contrôle | préférences |
| `docs/CONFIG-MERGE.md` | tableau corrigé, nouvelle règle | aucun |

`settings.json`, skills et agents ne changent pas : tout se réécrit à l'export.

## Critères d'acceptation

1. Deux sessions, deux versions : aucun marqueur croisé, avant et après une fusion.
2. Même résultat après compaction, arrêt brutal, reprise, agent en worktree, session de fond.
3. Aucun chemin commun restant hors liste fermée ; tous les scripts passent `bash -n`.
4. Mêmes refus et mêmes hooks que la base, comptés au départ ; sinon la session ne part pas.
5. Un refus ajouté en urgence bloque dans chaque session ouverte au tour suivant.
6. Une version utilisée n'est jamais retirée, session de fond comprise.
7. Lancement sans la variable : comportement actuel, inchangé.

## Tes décisions

| Question | Mon conseil |
|---|---|
| Quelle voie ? | voie 2 |
| Un dossier par session ou par version ? | par version : moins de copies, une correction par version |
| Qui en profite ? | d'abord `cc` seul, sur choix explicite ; par défaut plus tard |
| Correction urgente ? | ajout dans chaque version ; réglages gérés en option |
| Hooks Git ? | communs |
| Reprise d'une session dont la version a changé ? | proposer l'ancienne, ne rien choisir en silence |
| Quand ? | après la séparation des préférences, puis un essai avec ta vraie connexion, que tu lances |

Les fusions n'attendraient plus les sessions figées, sauf pour un hook Git, un outil externe
ou l'état commun.

## Réponses de la documentation officielle

Pages lues le 30 décembre 2026. « Non dit » signifie que les pages lues n'en parlent pas.

1. `CLAUDE_CONFIG_DIR` déplace les réglages, l'historique des sessions et les plugins
   ([variables](https://code.claude.com/docs/en/env-vars)). La variable est ignorée dans les
   réglages d'un projet : un dépôt ne peut donc pas choisir la version. Les identifiants sont
   renvoyés à une autre page, non lue. Trousseau de macOS : non dit.
2. `CLAUDE_SECURESTORAGE_CONFIG_DIR` : non trouvé (fin de la page non lue). Ne pas bâtir dessus.
3. Lien gardé au renouvellement de l'identité : non dit.
4. `settings.json` est relu pendant la session
   ([réglages](https://code.claude.com/docs/en/settings)). Les réglages gérés arrivent à
   intervalles, pas à l'enregistrement. Relecture des mods : non dit.
5. `plugins/` partagé par un lien : non dit.
6. Application de bureau : la variable se pose dans le profil du shell ou le système, puis on
   relance l'application ([bureau](https://code.claude.com/docs/en/desktop)). Elle vaudrait alors
   pour toutes ses sessions, pas pour une seule. Éditeurs : non dit.
7. Une session cloud ne lit ni `~/.claude/settings.json` ni les réglages gérés de la machine.

Les points 1, 2, 3 et 5 restent à montrer pendant l'essai avec la vraie connexion.
