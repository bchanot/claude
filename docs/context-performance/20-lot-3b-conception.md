# Lot 3B : conception

Suite de `15-lot-3b-refus-par-defaut.md`. Rien n'est développé ni branché, aucun
fournisseur n'a été contacté.

## L'essentiel

- La liste admise des outils MCP ferme les défauts MCP essayés. Un appel admis prend 30 ms au lieu de 8.
- **Cacher une clé sous ton compte ne la protège pas d'un agent.** Cela arrête un script
  oublié, rien de plus.
- **Un dossier isolé ne suffit pas** : un programme lancé sous ton compte lit tout ce que
  tu lis (déduit des droits). Il faut une cloison.
- `bwrap` démarre ici à un niveau, contrairement à ce que disait l'étude. Le lanceur peut
  s'en servir comme cloison, sans administrateur. Reste à prouver qu'il cache bien tes fichiers.

Je recommande le niveau 2 avec cette cloison, et **aucune vraie clé sur la machine au
branchement**.

## Résultats des essais

| Essai | Résultat | Preuve |
|---|---|---|
| Lire une clé rangée ailleurs | oui, malgré des droits 600 | vérifié : clé factice lue par Read et par `cat` |
| Règles `deny` | elles visent des noms (`*.key`, `secrets/`…). Aucune ne vise un fichier au nom ordinaire, ni un programme qui ouvre le fichier | lu dans `settings.json` |
| Second compte système | la clé lui appartient, ton compte ne peut plus la lire. Demande l'administrateur une fois | sur le papier |
| `bwrap`, un niveau | démarre, et coupe le réseau : seule l'interface locale reste | vérifié |
| `bwrap` dans `bwrap` | refusé par le système | vérifié |
| Cloison qui cache ton dossier personnel | essai refusé par le contrôle automatique | **à vérifier** |
| Bac à sable natif : `git push`, installations, hooks Git | inutilisable au lot 3, sans doute à cause de l'imbrication | **inconnu** |
| Skills gstack sans Codex | voir ci-dessous | lu dans le code |

**gstack.** Codex absent, `review`, les revues de plan (CEO, technique, DX),
`document-release` et `office-hours` passent à un sous-agent Claude. Les skills de design
continuent sans la voix Codex. `spec` saute son contrôle de qualité. `codex` s'arrête.
Plusieurs skills
regardent seulement si `codex` est dans le `PATH` : le programme doit rester hors du
`PATH`, connu du seul lanceur. `review` et `spec` conseillent aussi de l'installer, conseil
à ne pas suivre.

**Outils MCP**, 60 appels factices par cas, machine chargée. Médianes :

| Appel | Hook actuel | Prototype de liste |
|---|---|---|
| serveur local admis | passe, 8 ms | passe, 30 ms |
| serveur inconnu (`grok`) | **passe**, 7 ms | refusé, 26 ms |
| connecteur, projet `personal`, sans accord | **passe**, 66 ms | refusé, 25 ms |
| connecteur dans `deny` avec une majuscule | **passe**, 64 ms | refusé, 22 ms |
| connecteur, dossier inconnu, champ `tool_name` ajouté | **passe** | refusé |
| nom admis repris par le `.mcp.json` du dépôt | **passe**, 7 ms | refusé, 28 ms |

Le dernier cas est nouveau : un nom de serveur ne prouve pas son origine.

## Architecture

```mermaid
flowchart LR
  A[Agent] -->|outil MCP| M{liste admise}
  M -->|inconnu| R[refus]
  A -->|fournisseur, opération, fichiers| L[Lanceur]
  L --> G{accord exact ?}
  G -->|non| R
  G -->|oui| C{fichiers et consigne}
  C -->|douteux| R
  C -->|oui| B[cloison : copies, clé de ce fournisseur] --> F[Fournisseur]
```

### Le lanceur

```
provider.sh run <fournisseur> <opération> --brief - [--file F]... [--timeout S]
provider.sh check | show | list | doctor
```

- **Aucune commande libre.** Un adaptateur par fournisseur construit l'appel. La forme
  actuelle `run … -- <commande>` disparaît.
- **Projet** : celui de la session et celui du dossier courant, le plus strict l'emporte.
- **Fichiers** : ordinaires, suivis par Git, dans ce projet, liens résolus, ouverts une
  seule fois puis copiés. Au plus 50 fichiers et 1 Mo, à ajuster.
- **Cloison** : copies en lecture seule, dossier personnel absent. Si elle ne démarre pas,
  refus. Le réseau y reste ouvert, car le fournisseur en a besoin.
- **Environnement** construit de zéro : `PATH` fixe, `HOME` et `TMPDIR` isolés, langue,
  et la seule clé du fournisseur.
- **Refuse** : accord absent, fichier d'un autre projet ou hors dépôt, `.env`, secret ou
  nom protégé reconnu, adaptateur absent, réglage du dépôt qui coupe les hooks.
- **Tu vois** une ligne avant l'envoi (fournisseur, opération, nombre et taille des
  fichiers), gardée dans un journal local, puis une réponse marquée « non fiable ».
- **Codes** : 0 réussi, 2 usage, 3 refusé, 4 échec, 124 délai.

`deepseek-delegate` devient un adaptateur : son exécutant lit aujourd'hui tout ce que ton
compte lit (`docs/PROVIDERS.md`).

### Le hook

Deux inscriptions, une pour le shell et une pour les autres outils : le type d'appel
vient du réglage, plus du texte. Les règles de lecture des commandes sont gelées. Seule la
décision change : un appel direct reconnu est toujours refusé, avec « passe par le
lanceur ». Un serveur MCP de modèle n'est jamais admis, même avec un accord.

## Format de la liste, version 2

```json
{"version": 2, "projects": [
  {"path": "~/exemple/boutique",
   "owner": "own-business", "confidentiality": "confidential",
   "organisation": "Exemple SARL", "names": ["Boutique Exemple"],
   "grants": [{"provider": "codex", "operation": "review"}],
   "deny": ["webfetch"]}
]}
```

| Champ | Valeurs | Absent |
|---|---|---|
| `owner` | `personal`, `own-business`, `client` | signalé, sans effet |
| `confidentiality` | `public`, `internal`, `confidential` | `confidential` |
| `organisation` | un nom, protégé comme celui d'un client | aucune |
| `grants` | un fournisseur et une opération par ligne | rien n'est permis |
| `deny` | l'emporte sur `grants` | rien |
| `names`, `public_names`, `generic_folder` | comme aujourd'hui | comme aujourd'hui |

- **Seul `grants` ouvre**, pour ce dépôt et ses worktrees. Un dépôt imbriqué ou de la même
  organisation n'hérite de rien. `names` et `deny` valent aussi en dessous.
- Un connecteur de compte demande `account-read` ou `account-write`. Un outil non classé
  est refusé.
- `WebSearch` et `WebFetch` restent hors de `grants` : contrôle du contenu et `deny`,
  comme aujourd'hui.

**Erreurs.** Le message donne un numéro d'entrée, jamais un nom.

| Cas | Effet |
|---|---|
| liste absente | aucun accord, questions ouvertes, comme aujourd'hui |
| fichier illisible, champ inconnu, versions mélangées, chemin en double | tout est refusé, questions comprises |
| valeur, fournisseur ou opération inconnus | cette entrée n'ouvre plus rien : « entrée 3 : opération inconnue » |
| nom écrit `Gmail` ou `google_drive` | reconnu, sans casse ni signes |

**Migration.** Une liste en version 1 reste lue, sans aucun accord : `providers` et
`connectors` ne nomment pas d'opération. `project-policy.sh migrate` écrit un second
fichier en droits 600, avec ces accords à compléter. Tu le relis, puis tu l'actives
toi-même. L'ancien est gardé pour revenir en arrière. `personal` devient `internal` et
`client` devient `confidential`, ce qui garde les protections de noms actuelles.

**Emplacement.** La liste reste hors de tout dépôt, comme le code l'exige déjà
(`project_policy.py`, `check_file`). Un futur dépôt privé peut en garder une copie, jamais
la version lue. Aucun fichier d'un dépôt de projet ne peut donner un accord.

## Défauts du lot 3

« Fermé » veut dire : par la conception, à prouver au développement.

| Défauts | Sort |
|---|---|
| A1, A1c, A1d, A1f, A2 | fermés : liste admise, deux inscriptions, noms normalisés, `grants` |
| A1b, A1e, A8, A8b, A8g, A11 | **ouverts et publiés** pour l'appel direct ; il échoue si la machine n'a ni clé ni compte connecté |
| A2b, A2d, A3, A5, A6, A6b, A8c, A8e, A8f | fermés par le lanceur : fichiers donnés un par un, cloison. Même réserve pour l'appel direct |
| A7 | fermé : environnement construit de zéro |
| A2c | réduit : le lanceur lit le texte réel, 1 000 caractères au plus. Un extrait court passe |
| A4 | fermé pour les formes citées ; toute autre reste ouverte |
| A8d | ouvert et publié, contourné par `names` |
| A9 | fermé : longueur limitée, `onFailure: block` |
| A10 | ouvert et publié : ton compte peut lire ta liste |
| B2, B7 | fermés : nouveaux messages |
| B1, B3, B4, B5, B6 | ouverts et publiés, à compter pendant la semaine d'observation |
| C | ouvert : script avec sa propre clé, texte recopié dans une consigne |

## Conditions

**Avant de brancher le hook**
- [ ] Lot 2 fusionné, diff exact de `settings.json` accepté.
- [ ] Plan de tests entièrement vert, cloison comprise.
- [ ] `doctor` ne voit aucune clé ni aucun compte connecté dans une session.
- [ ] Liste migrée et relue par toi.
- [ ] Session réelle sur projets factices : principal, worktree, sous-agent, hook en panne.
- [ ] Une semaine de refus comptés sans bloquer.
- [ ] Famille C et défauts ouverts acceptés par écrit : ta règle interdit l'activation sinon.

**Avant un premier vrai fournisseur**
- [ ] Hook branché, adaptateur relu et essayé avec un faux programme.
- [ ] Programme hors du `PATH`, conditions de conservation des données lues.
- [ ] Une demande de confirmation native sur `provider.sh run`.
- [ ] Pour un projet confidentiel : clé et lanceur sous un second compte. Sinon, un agent
  peut lire la clé, ou modifier la liste et le lanceur.

## Plan de tests fermé

Faux programmes et faux serveur local. Chaque refus a son témoin autorisé.

| Groupe | Refus | Admis |
|---|---|---|
| Accord | projet inconnu ; liste absente, cassée ou dans un dépôt ; autre opération ; chaque `owner`, `confidentiality`, `organisation` sans accord ; `deny` contre accord ; dépôt imbriqué ; version 1 | accord exact, depuis principal, worktree, sous-dossier, sous-agent |
| MCP | les 6 cas mesurés ; serveur de modèle avec accord ; outil non classé | chaque serveur admis ; connecteur en `account-read` |
| Lanceur | autre projet, lien, `..`, non suivi, trop gros ; secret ; cloison absente ; commande libre | un fichier, plusieurs, aucun |
| Cloison | dossier personnel, clé d'un autre, variable en trop | les fichiers donnés |
| Hook | un appel direct par programme du catalogue ; hook en panne | 20 commandes ordinaires, le lanceur |

Une nouvelle écriture du shell trouvée ensuite est publiée. Elle ne rouvre pas le lot.

## Développement

Effort M, en quatre morceaux :

| Morceau | Fichiers | Dépend de |
|---|---|---|
| 1. Liste | `lib/project_policy.py`, `lib/measures/`, `lib/commit_check.py`, tests | lots 3 et 4, fusionnés |
| 2. MCP et hook | `hooks/provider-guard.sh`, `lib/provider/gate.py`, `rights.py`, `catalog.json` | 1 |
| 3. Lanceur | `lib/provider/cli.py`, `lib/provider.sh`, adaptateur factice, `deepseek-delegate` | 1 |
| 4. Raccordement | `settings.json`, `docs/PROVIDERS.md` | 2, 3, lot 2 |

1 à 3 peuvent avancer pendant le lot 2, et 2 avec 3. `settings.json` se partage avec les
lots 2 et 18, un seul à la fois. La séparation des préférences ne bloque rien ici.

**Réponses de la documentation officielle** (30 décembre 2026) :
- Le `matcher` compare le nom de l'outil, `mcp__<serveur>__<outil>`. Le nom du serveur seul ne
  correspond à rien : écrire `mcp__<serveur>__.*`
  ([hooks](https://code.claude.com/docs/en/hooks)).
- L'origine d'un serveur MCP n'est pas documentée dans l'entrée du hook. L'accord sur le nom ne
  suffit donc pas : le nom repris par un `.mcp.json` reste un manque.
- `sandbox.enableWeakerNestedSandbox` sert dans un conteneur sans privilège, au prix d'une
  isolation plus faible ([bac à sable](https://code.claude.com/docs/en/sandbox-troubleshooting)).
  Ce n'est pas un mode sans imbrication. À ne pas activer.
- Avec `claude -p`, ou quand seul un dossier parent est approuvé, les hooks et le bloc `env`
  des réglages d'un dépôt servent quand même. Le lanceur ne doit croire aucune variable venue
  du projet, et `claude -p` ne se lance pas dans un dépôt inconnu.

## Tes décisions

| Question | Recommandation |
|---|---|
| Niveau 2 ou 3 | **2 avec cloison.** Second compte avant tout projet confidentiel. Niveau 3 en attente : filtre natif inutilisable ici |
| Une seule voie | **Oui.** Coût : Higgsfield, 21st et graphify avec un service externe s'arrêtent dans les sessions, jusqu'à leur adaptateur |
| Opérations au départ | **`review`, `generate`, `search`**, plus `account-read` et `account-write` pour les connecteurs |
| Clés présentes | **Les retirer de la machine**, comptes connectés compris, au lieu de les déplacer |
| Context7, ouvert aujourd'hui | **Accord `search` par projet**, sinon la documentation officielle par le web |
