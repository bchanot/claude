# Isolation entre projets : conception

Suite de `22-depot-prive-essais.md`. Essais du 31 décembre 2026, Claude Code 2.1.358, Linux, projets inventés, dossier
personnel jetable, faux serveur local. Rien n'est développé ni activé.
**[V]** : vérifié dans ces essais. **[L]** : lu dans le code ou le document cité. **[?]** : à vérifier.

## Verdict

- **Aucune protection ne suffit seule.** Les règles et le garde arrêtent les outils de fichiers. Seul le système arrête
  un programme lancé par Bash. Seuls un montage ou un autre compte arrêtent un serveur MCP qui lit des fichiers.
- **Je recommande un garde fermé par défaut et une liste privée des liens, puis le bac à sable pour les projets
  professionnels, puis un montage par projet pour les clients confidentiels.**
- Le garde seul protège de l'erreur, pas d'un programme qui construit son chemin.
- **Un groupe ouvre des ressources nommées, jamais ses membres entre eux.** Deux clients d'une même organisation
  restent donc fermés l'un à l'autre, même dans le même groupe.

```mermaid
flowchart TD
  S[Session du projet A, agents, worktrees] --> T{Quel moyen ?}
  T -->|Read, Grep, Glob, Edit, Write| G{Garde : liste et accords}
  T -->|Bash| G2{Garde : chemins écrits} --> B[Bac à sable]
  T -->|MCP| M{Serveur admis ?} --> G
  G -->|projet A, outils communs, groupe, accord| OK[Permis, selon le droit]
  G -->|tout le reste| N[Refus en une phrase]
  B -->|hors de la liste| N
  L[(Liste privée, écrite par toi)] -.-> G
  L -.->|au lancement| B
```

## Ce que chaque architecture arrête

Cible : un autre projet. Pour mesurer la barrière elle-même, chaque question a reçu « oui ». « Passe » veut donc dire :
rien ne l'arrête si l'action est acceptée. Colonnes 1 à 5 : [V]. Colonne 6 : déduite, non essayée.

| Tentative | 1. Règles de refus | 2. Verrou natif de lecture | 3. Garde et liste | 4. Garde et bac à sable | 5. Montage par projet | 6. Compte par projet |
|---|---|---|---|---|---|---|
| Read, Grep, Glob, et Read par un lien piégé | arrêté | arrêté | arrêté | arrêté | arrêté | arrêté |
| Grep au-dessus des projets | **passe** pour un projet oublié | arrêté | arrêté | arrêté | arrêté | arrêté |
| Edit (déjà refusé faute de lecture) | arrêté | arrêté | arrêté | arrêté | arrêté | arrêté |
| Write | arrêté | **passe** | arrêté | arrêté | sans effet réel | arrêté |
| Bash, `cat` d'un chemin écrit | arrêté | **passe** | arrêté | arrêté | arrêté | arrêté |
| Bash, Python, chemin écrit | **passe** | **passe** | arrêté | arrêté | arrêté | arrêté |
| Bash : Python à chemin construit, `grep -R` sur un lien piégé, historique Git | **passe** | **passe** | **passe** | arrêté | arrêté | arrêté |
| Serveur MCP, chemin en clair | **passe** | **passe** | arrêté | arrêté | arrêté | arrêté |
| Serveur MCP, chemin codé | **passe** | **passe** | **passe** | **passe** | arrêté | arrêté |
| Sous-agent, worktree d'agent | comme la session | comme la session | comme la session | comme la session | arrêté | arrêté |
| Conversations, plans, historique, par Read | arrêté si listé | arrêté | arrêté | arrêté | arrêté | arrêté |
| Ressource commune encore lisible | oui | **non** | oui | oui | oui | à organiser |

- **1** oublie tout projet non écrit : dans l'essai, la mémoire privée du dépôt de configuration est restée lisible.
- **2** (`blockReadsOutsideWorkingDirectories`) ferme aussi `~/.claude/lib` et la documentation commune.
- **4** : un serveur MCP tourne hors du bac à sable. La liste admise du document 20 est donc nécessaire. Une règle qui
  refuse le serveur a arrêté les deux formes d'appel [V].

## Ce qui est garanti, et par quoi

| Garantie | Imposée par | Tient contre |
|---|---|---|
| Outils de fichiers limités au projet et à ses liens | garde (hook) | la session, ses agents, ses worktrees |
| Programmes de Bash limités aux mêmes dossiers | bac à sable (système) | chemin construit, lien, Git, script |
| Rien d'autre n'existe pour la session | montage (système) | tout ce qui précède et MCP |
| Aucun autre projet lisible | compte séparé (système) | tout, sauf l'administrateur |

**Limites des hooks et des réglages [V]**

- **En panne, un hook laisse passer** : erreur Python, code 1, délai dépassé, programme absent. Avec
  `onFailure: "block"`, les sept pannes essayées refusent. Ce réglage est obligatoire ici.
- **Un fichier du projet peut couper le garde.** `disableAllHooks` dans son `.claude/settings.json` éteint les hooks de
  tes réglages, et ceux donnés par `--settings`. Un hook posé dans les **réglages gérés** du système a résisté.
- **Un fichier du projet peut aussi ouvrir le bac à sable** posé dans tes réglages (`enabled: false`, `allowRead`). Le
  même bac à sable donné par `--settings` au lancement a résisté.
- L'écriture de ces fichiers demande ton accord en `default` et `acceptEdits`, et a échoué dans le bac à sable. Reste le
  dépôt cloné qui les contient déjà : le lanceur doit le contrôler avant d'ouvrir.

## Où vivent les droits

**Un fichier séparé : `~/.claude/project-access.json`**, droits 600, hors de tout dépôt, à côté de la liste des projets :

1. Le code actuel refuse en entier une liste qui a un champ inconnu [L, document 25] : un ajout la casserait.
2. Dans cette liste, une entrée `client` couvre tout ce qui est sous son dossier [L, `entry_for`]. Pour l'isolation, ce
   serait une fuite entre deux clients. Ici, **un dépôt égale un projet**, sans héritage.
3. Une erreur dans un fichier n'éteint pas l'autre. Les versions 1 et 2 de la liste restent intactes.

```json
{"version": 1,
 "groups": [{"name": "ecosysteme", "members": ["~/exemple/boutique", "~/exemple/site"],
             "read": ["~/exemple/commun/docs"]}],
 "projects": [{"path": "~/exemple/boutique", "read": ["~/exemple/bibliotheque/src"], "write": []}]}
```

| Règle | Effet |
|---|---|
| Projet absent du fichier | il lit et écrit chez lui et dans ses worktrees, il lit les outils communs. Rien d'autre |
| `groups` | ouvre les dossiers de `read` à chaque membre. Aucun membre ne lit un autre membre |
| `read` dans `projects` | un projet en lit un autre, dans un seul sens |
| `write` | séparé, inclut la lecture ; jamais dans un groupe : un projet écrit, les autres lisent |
| Sous-dossier partagé | le reste du dépôt, sa mémoire et son historique Git restent fermés [V] |
| Deux clients | `check` refuse un lien direct entre deux projets `client`, sauf champ `reason` écrit par toi |

**Qui peut le changer : toi.** Le garde refuse d'y écrire par les outils de fichiers (Write essayé sur les accords [V]).
Un script accepté peut encore l'écrire avec le garde seul [V] ; dans le bac à sable, rien n'a changé sur le disque [V].
Il nomme tes projets : le garde en fermera aussi la lecture, ce que le prototype ne faisait pas.

## Accord temporaire

```
! project-access allow <dossier> --read --for 2h
! project-access list
! project-access end 1
```

- **Donné** par toi, avec `!` ou dans un terminal. Si l'agent lance la commande, une règle `ask` te pose la question.
  Il est montré à l'ouverture de session et par `list`.
- **Par défaut** : lecture, deux heures, cette session. `--write` et `--project` élargissent, jamais sans durée.
- **Fini** à l'heure dite ou par `end`. Dans une session ouverte, l'appel suivant est refusé, sans redémarrage. Une
  autre session du même projet n'en profite pas [V].
- **Ce qui ne s'annule pas** : le texte déjà lu reste dans la conversation et ses résumés. Une commande déjà lancée
  continue. Pour repartir de zéro : une nouvelle session.
- **Avec le bac à sable**, l'accord vaut pour les outils de fichiers seulement. Le réglage de lancement n'est pas relu
  en cours de session [V] : Bash resterait ouvert jusqu'à la fermeture.

## Refus et pannes

> isolation : ce chemin est hors du projet et rien ne l'ouvre. N'essaie pas autrement : dis-le à l'utilisateur, seul à
> pouvoir l'ouvrir avec `! project-access allow <dossier> --read --for 2h`.

| Panne | Effet |
|---|---|
| fichier absent ou illisible | tous les liens sont fermés et le refus le dit ; **ton projet reste utilisable** [V pour illisible] |
| garde en panne ou trop lent | outil refusé, raison affichée [V] ; aucun travail possible jusqu'à la réparation, à faire hors session |
| lanceur oublié | Bash garde le projet et perd ses liens [V] |

## Conséquences, une par une

| Sujet | Conséquence |
|---|---|
| Sessions principales | le projet est celui du lancement, pas du dossier courant. Une session ouverte au-dessus des projets ne lit aucun projet déclaré [V] |
| Sous-agents | mêmes refus que la session [V]. Un agent ne peut pas travailler dans un autre dépôt sans accord |
| Worktrees | reconnus dedans, dehors et par `--worktree`. Un faux worktree d'un autre projet est refusé [V]. Bac à sable : lecture et commit fonctionnent [V] |
| Liens symboliques | le garde juge la cible. `grep -R` les suit : fermé par le bac à sable seulement [V] |
| Scripts et commandes | un chemin écrit est vu, un chemin construit ne l'est pas [V] |
| Serveurs MCP | liste admise obligatoire ; un serveur qui lit des fichiers seulement sous montage |
| Connecteurs de compte | ils mélangent les projets côté service. Aucun dossier fermé n'y change rien : accords du document 25 |
| Mémoires | globale : fermée, des extraits choisis deviennent une ressource de groupe. Privée : `write` pour son seul projet |
| Configuration par session (document 23) | la version exportée devient la ressource commune, et porte garde et bac à sable. Le réglage de lancement manque à un `claude -p` enfant [L, document 23] : le lanceur doit servir aussi pour lui |
| `--add-dir`, `additionalDirectories` | n'ouvrent plus rien seuls : le garde refuse, reprise comprise [V] |
| Chemins protégés de Claude Code | gardent leurs questions, à l'écriture seulement |

| `~/.claude` lisible par toutes les sessions | Fermé, sauf à son projet |
|---|---|
| `lib`, `skills`, `hooks`, `agents`, `rules`, `templates`, `plugins`, `CLAUDE.md` | conversations, mémoires et résultats d'outils de `projects/` |
| | `history.jsonl`, `plans`, `file-history` et `~/.claude.json` : communs à tous, donc fermés à tous |

Claude Code range `~/a/b-c` et `~/a/b/c` dans le même dossier de conversations [V] : `check` le signalera, à toi de
renommer l'un des deux.

## Impact sur tes habitudes

| Usage | Effet | Réponse |
|---|---|---|
| Configuration lue par tous | lecture gardée ; les autres projets n'écrivent plus dedans, sa mémoire leur est fermée | rien à faire |
| `/orchestrate`, worktrees | un seul dépôt : rien ne change avec le garde | rien à faire |
| `/tour` sur plusieurs projets | bloqué : un agent par dépôt, sous une seule session | accord en écriture pour ces dépôts, ou une session par projet |
| Mesures, contrôle de la mémoire native | parcourent toutes les conversations [L] | commandes à lancer par toi, hors session |
| `/disk-clean`, `/explain-diff`, contrôle de plusieurs dépôts | travaillent hors du dépôt [L] | dossier déclaré, ou accord temporaire |

**Le piège du bac à sable.** Si ton dossier personnel est fermé, Git ne voit plus sa configuration. Les hooks Git communs
ne se lancent plus, et **le commit réussit sans contrôle** [V]. En ouvrant `~/.gitconfig` et le dossier des hooks, le
contrôle revient [V]. `doctor` devra le vérifier. Le vrai `memory.sh` a écrit une ligne de journal dans le bac à sable
[V]. Envoi Git, Docker et outils installés dans ton dossier personnel demanderont chacun une ouverture.

## Coûts mesurés (programmes factices, machine chargée)

| Mesure | Résultat |
|---|---|
| Garde seul, 200 appels par cas | médiane 36 ms avec 2 projets, 43 ms avec 50, dont 20 ms pour démarrer Python |
| Lecture dans une session | 24 ms sans garde, 65 ms avec |
| Bash dans une session | 44 ms sans rien, 83 avec le garde, 188 avec le bac à sable en plus |
| Montage | environ 10 ms, une fois au lancement, sans compter Claude Code |
| Contexte, garde | rien en permanence, environ 60 jetons par refus (estimé) |
| Contexte, bac à sable | 8 000 à 15 000 caractères au départ, soit 2 000 à 4 000 jetons (estimé). Chaque dossier ouvert ou fermé y est écrit |

Fermer les projets un par un écrirait donc leurs noms dans chaque conversation : on ferme le dossier personnel entier.

## Ordre de livraison

| Étape | Effort | Contenu | Garantit | Ne garantit pas |
|---|---|---|---|---|
| 1. Observation | S | garde qui note sans refuser, une semaine ; `check` et `show` | rien, mais donne la liste des liens réels | tout |
| 2. **Garde fermé** | M | refus, groupes, `~/.claude`, `onFailure: "block"` | outils de fichiers, agents, worktrees, conversations | chemin construit par Bash, MCP codé, dépôt qui coupe les hooks |
| 3. Accords | S | `allow`, `list`, `end` ; `/tour` adapté | ouverture limitée et réversible | oubli de ce qui a été lu |
| 4. MCP | avec le lot 3B | liste admise des serveurs | aucun serveur inconnu | ce que fait un serveur admis |
| 5. Bac à sable | M | lanceur, réglages créés depuis la liste, hooks Git ouverts, contrôle du dépôt | programmes de Bash | MCP |
| 6. Montage | M | clients confidentiels | tout ce qui est absent du montage | le réseau, un dossier ouvert à tort |

L'étape 2 est la plus petite qui protège : elle ferme ce que le mode auto lit sans question. Un second compte reste
possible si un contrat le demande, avec chaque outil et chaque connexion installés à part.

## Ce qui reste à prouver

- **Mode auto** : le tableau dit ce qui passe après accord, pas ce que le contrôle automatique accepte.
- **Agents de fond**, et **montage avec une vraie connexion**. Une écriture hors du montage y semble réussir, puis
  disparaît : le lanceur devra mettre ce fond en lecture seule.
- **Réglages gérés** : hook essayé, bac à sable non. Le poser demande un droit d'administrateur, de ta main.
- **Autres entrées** : fichier cité par `@`, import dans un `CLAUDE.md`, ressources MCP, Monitor, outils ajoutés par un
  mod. Le garde devra les couvrir ou les refuser.
- **Bac à sable au quotidien** (envoi Git, installations, tests), macOS, dépôts imbriqués non déclarés, second compte.

## Tes décisions

| Question | Recommandation |
|---|---|
| 1. Quelle architecture ? | garde pour tous, bac à sable pour le professionnel, montage pour les clients confidentiels |
| 2. Projet non déclaré ? | **isolé**, avec les outils communs. Une session au-dessus des projets est refusée |
| 3. Où écrire les droits, et que donne un groupe ? | un fichier séparé ; la lecture de ressources nommées, jamais l'accès entre membres |
| 4. Accord temporaire par défaut ? | lecture, deux heures, une session, outils de fichiers seulement |
| 5. Garde en panne ? | tout refuser, avec la raison |
| 6. `/tour` sur plusieurs projets ? | un accord pour les dépôts choisis ; jamais pour deux clients dans la même session |
| 7. Réglages gérés du système ? | oui, pour le professionnel, avec l'étape 5. Le garde ne peut alors plus être coupé par un projet |
| 8. Commencer quand ? | l'étape 1 dès ton accord, l'étape 2 après le bilan de la semaine |
