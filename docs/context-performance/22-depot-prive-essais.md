# Dépôt privé : essais d'isolation

Essais du 30 et 31 décembre 2026, Claude Code 2.1.358, Linux. Projets inventés, dossier
personnel jetable, faux serveur local. Rien n'est créé, migré ni activé.

**Vérifié** : observé dans ces essais. **Déduit** : conclusion non essayée.

## Verdict

- **`additionalDirectories` ne garantit pas l'isolation.** Cette clé ouvre un dossier, en
  lecture et en écriture. Elle ne ferme rien.
- En mode auto, ton mode par défaut, l'outil Read lit **déjà** le dossier privé d'un autre
  projet, sans question, même si rien n'est déclaré. Vérifié.
- Les dossiers liés restent utilisables. Il faut leur ajouter une fermeture : un dépôt privé
  par projet, un garde pour les outils de fichiers, un bac à sable pour Bash.
- Cet ensemble a tenu contre toutes les tentatives essayées, sous-agents compris.

## Les six preuves

| Preuve | Résultat | Comment |
|---|---|---|
| 1. Écrire sans question inutile | **montré**, sauf par le lien | par le vrai chemin (Edit, Write, `echo >>`) ou par un script autorisé, aucune question en `default`, `acceptEdits` et `auto`. Par `.claude/memory/`, Edit et Write demandent encore |
| 2. Permissions conformes | **montré avec l'ensemble**, échoué avec la clé seule | mêmes résultats pour la session et un sous-agent, dans les trois modes |
| 3. Pas de connaissance étrangère | **échoué avec la clé seule, montré avec l'ensemble** | 19 tentatives par Read, Grep, Glob, Bash, Git, Python et lien piégé |
| 4. Worktrees et reprises | **montré**, avec deux conditions | `--worktree`, agent en worktree, `EnterWorktree`, `--resume` |
| 5. Public seul | **montré pour Claude Code** | clone neuf, dossier personnel vide, écriture locale ignorée par Git. `make test` complet non rejoué ici |
| 6. Migration réversible | **montré sur 60 fichiers inventés** | copie, retrait, entrée ajoutée, annulation : empreintes identiques, entrée gardée |

**Preuve 1.** La question par le lien ne vient pas du lien. Claude Code protège tout
`.claude/` : un vrai dossier donne la même question, même avec une règle d'autorisation. Tu
as donc déjà ce comportement. Si la cible n'est pas déclarée, le mode auto pose une question
à l'humain. Si elle l'est, l'action passe par le contrôle automatique, comme aujourd'hui.

**Preuve 4.** Deux conditions :

- `worktree.symlinkDirectories` crée les trois liens, y compris pour un agent. Si le
  worktree n'a pas de dossier `.claude/` suivi par Git, ils sont ignorés sans message.
- Un dossier ouvert par `--add-dir` est perdu à la reprise. Déclaré dans
  `settings.local.json` du projet, il est gardé, et vaut aussi dans ses worktrees.

## Ce que chaque outil atteint chez un autre projet

« Oui » : lu sans question. « Demande » : question en `default` et `acceptEdits`, contrôle
automatique ou question en `auto`. « Oui si accepté » : une réponse favorable suffit.

| Protection | Read, Grep, Glob (`auto`) | Read, Grep, Glob (`default`, `acceptEdits`) | Edit, Write | Bash |
|---|---|---|---|---|
| Dépôt privé entier déclaré | oui | oui | sans question, sauf en `default` | oui, sans question |
| Seul le dossier du projet déclaré | **oui** | demande | demande | oui si accepté |
| + liste de refus des autres projets | non | non | non | `cat` et `awk` refusés, Python passe si accepté |
| + `blockReadsOutsideWorkingDirectories` | non | non | demande | oui si accepté, et le mode auto demande plus souvent |
| + garde | non | non | non | oui si accepté |
| + garde et bac à sable | non | non | non | **non, même accepté** |
| Dossiers des autres absents (montage) | non | non | non | non, même accepté |

Quatre constats :

- **Bash est bien le trou.** Un refus écrit arrête `cat`, pas `python3 -c`.
- **Un lien piégé contourne les règles.** Un lien vers un autre projet, posé dans le bon
  dossier, est suivi par `grep -R` sans question dans tous les modes. Le bac à sable l'arrête.
- **Un dépôt unique fuit par son historique.** Depuis le dossier du projet, `git show` et
  `git log -p` sortent les notes des autres. Dans le bac à sable, l'historique est fermé, mais
  l'enregistrement échoue aussi. Avec un dépôt par projet, il réussit et rien ne fuit.
- **Déclarer le dossier dans tes réglages utilisateur l'ouvre à tous les projets.** Vérifié.
  Le document 18 conseillait cette place : corrigé le 31 décembre.

## Qui fait respecter quoi

| Barrière | Imposée par | Limite |
|---|---|---|
| Dépôts séparés | Git | aucune entre dossiers du même compte |
| Liste de refus | règles de permission | oublie un projet ajouté ensuite |
| `blockReadsOutsideWorkingDirectories` | Claude Code | refuse aussi `~/.claude/lib` et tout dossier non déclaré ; une règle d'autorisation n'y change rien |
| Garde | hook, 40 lignes | voit les outils de fichiers, pas l'intérieur d'une commande Bash |
| Bac à sable de Claude Code | système | voir ci-dessous |
| Montage par projet, ou second compte | système | le bac à sable interne serait perdu dans un montage (document 17) |
| « Ne lis pas les autres projets » | consigne | aucune garantie |

**Bac à sable.** Selon le système, AppArmor peut bloquer sa dernière étape avec les réglages
normaux. Il fonctionne avec `network.allowAllUnixSockets`. Ce réglage laisse
passer les sockets locales, vérifié sur une socket factice. Celle de Docker serait donc
joignable, et permettrait d'en sortir (déduit). Réseau et écriture hors du projet sont
coupés : envoi Git, Docker et outils externes demanderont des réglages.

## Architecture recommandée

1. **Un dépôt privé par projet**, sous une racine commune `~/prives/`. Un dépôt par client
   suffit si ses projets peuvent se lire entre eux. La mémoire globale a son propre dépôt.
2. **Trois liens** dans le projet, et le dossier déclaré dans son `settings.local.json`,
   jamais dans les réglages utilisateur.
3. **Fermeture générale, ouverture par projet.** Les réglages utilisateur portent le garde et
   ferment `~/prives/`. Le projet ouvre son seul dossier. Un projet non déclaré n'atteint
   rien, un nouveau projet est fermé d'office. Vérifié.
4. **Écriture par `memory.sh`**, qui suit le lien et enregistre dans le bon dépôt. Un petit
   script équivalent a réussi dans les trois modes, en worktree, par un agent, et en reprise.
5. **Protection selon le projet** :

| Projet | Protection |
|---|---|
| Personnel | dépôt séparé et garde ; Bash reste soumis au contrôle automatique |
| Professionnel | ajouter le bac à sable |
| Client confidentiel | montage par projet, ou second compte ; dépôt absent des autres machines |

## Les sept natures d'information

| Nature | Où | Qui peut la lire |
|---|---|---|
| Mémoire globale privée | dépôt `global` | aucun projet par défaut ; une lecture seule choisie est à concevoir |
| Préférences personnelles | vrai fichier `~/.claude/settings.json`, copie dans un dépôt à part | Claude Code ; aucun projet dans la copie |
| Ressources professionnelles | dépôt à part | le projet du livrable, s'il le déclare |
| Informations d'un projet | dépôt privé de ce projet | ce projet, ses worktrees et ses agents |
| Connaissances publiables | dépôt public, après ton accord | tout le monde |
| Données locales | la machine, hors Git | les outils ; voir l'alerte |
| Secrets et identifiants | gestionnaire de mots de passe, jamais un dépôt | toi ; chemins fermés par le garde et le bac à sable |

**Alerte.** `~/.claude/projects/` garde les conversations de tous les projets, avec ce
qu'elles ont lu. En mode auto, un projet lit celles d'un autre sans question. Vérifié. Le
garde et le bac à sable doivent aussi couvrir ce dossier. Cette partie n'a pas été essayée.

## Ce qui reste à prouver

- **Réponses du contrôle automatique.** Je n'ai pas su imiter ses accords. Je sais quelles
  actions lui sont soumises, pas ce qu'il accepte. J'ai mesuré l'effet d'un accord en mode `default`.
- **Fenêtre de confiance.** Ces essais sans interface ne l'affichent pas, et appliquent la
  déclaration même dans un dossier jamais approuvé.
- **Vrai `memory.sh`**, avec envoi vers le serveur depuis le bac à sable.
- **Usage quotidien du bac à sable**, macOS, sessions de fond, clients non essayés.
- **Migration réelle** : anciennes branches et seconde machine.
- **`EnterWorktree`** : le dossier privé reste accessible, mais la création des liens n'a été vue
  que pour `--worktree` et pour un agent.
- Lien vers un dépôt absent : l'écriture échoue sans rien créer. Le message reste obscur, il
  faudra le prévoir.

## Tes décisions

| Question | Mon conseil |
|---|---|
| 1. Un dépôt unique ou plusieurs ? | un par projet ; un par client si ses projets se partagent tout |
| 2. Comment fermer Read, Grep et Glob ? | le garde. `blockReadsOutsideWorkingDirectories` gênerait notre configuration |
| 3. Bac à sable pour Bash ? | oui pour le professionnel, après une semaine d'essai sur un projet |
| 4. Réglage du bac à sable ? | corriger le profil AppArmor, de ta main ; sinon accepter les sockets sur un projet sans Docker |
| 5. Projets confidentiels ? | montage par projet d'abord ; second compte si le client l'exige |
| 6. Mémoire globale ? | fermée par défaut, extraits choisis par toi |
| 7. Conversations passées ? | les fermer entre projets, dans le même lot que le garde |
| 8. Quand migrer ? | après le garde, `memory.sh` et un essai réel sur un seul projet |
