# Fusionner la configuration globale quand des sessions sont ouvertes

`~/.claude` pointe vers le dépôt principal. Changer de branche ou fusionner dans ce dépôt change donc
la configuration de toutes les sessions ouvertes, à l'instant même. Rien n'isole une session.

## Ce qu'une session ouverte reçoit, et quand

| Fichiers | Pris en compte |
|---|---|
| `lib/`, scripts de `hooks/`, `githooks/`, `statusline.sh` | au prochain appel. Un script déjà lancé garde l'ancien texte : Git écrit un nouveau fichier |
| `settings.json` : hooks, permissions | tout de suite |
| `settings.json` : `model`, `effortLevel`, `modelSettings` | à la prochaine session |
| `settings.json` : `autoCompactWindow`, `env` | non documenté : à traiter comme immédiat |
| `skills/*/SKILL.md` | au prochain appel du skill. Un workflow en cours garde le texte déjà lu |
| `agents/` | au prochain agent lancé. Un agent déjà lancé : non documenté |
| `CLAUDE.global.md`, `rules/` sans `paths:` | après `/clear`, `/compact` ou une nouvelle session |
| code de `mods/` | après `/reload-plugins` ou une nouvelle session |
| `mods/model-router/routing.json` | après `/clear`, `/route reload`, `/reload-plugins` ou une nouvelle session |

Source : documentation de Claude Code lue le 2026-12-26 (`settings`, `skills`, `sub-agents`,
`prompt-caching`, `context-window`, `plugins`). La première ligne vient de l'usage, celle de
`routing.json` du code du mod.

Le risque principal n'est pas la panne, c'est le mélange : un workflow commencé avec l'ancien texte qui
appelle une bibliothèque nouvelle.

## Quand fusionner

| La branche touche | Sessions ouvertes |
|---|---|
| seulement docs, tests, `CHANGELOG.md`, `.claude/` | sans importance |
| un script appelé seul, mêmes arguments et mêmes sorties | peuvent travailler, sauf si l'une est en train de s'en servir |
| `hooks/`, `githooks/`, `lib/gitflow.sh`, `lib/orchestration.sh`, un skill, un agent, `mods/`, ou un script dont l'usage change | toutes au repos |
| `settings.json` | toutes au repos, et la modification locale est mise de côté puis remise (BDR-131) |

**Au repos** veut dire : `"status":"idle"` dans `~/.claude/sessions/<pid>.json`, pendant 20 secondes, pour
chaque session. Un message « idle » ne suffit pas : `shell` signale des commandes encore actives en
arrière-plan, et leurs hooks et scripts sont ceux du dépôt principal.

## Comment

1. Vérifier que `develop` n'a pas bougé et que la fusion passe à blanc (`git merge-tree`).
2. Si la branche ne touche pas `settings.json`, le laisser en place, modifié : `gitflow.sh finish` n'y
   touche pas. Le mettre de côté retirerait les réglages personnels aux sessions ouvertes.
3. Libérer la branche de son worktree, la prendre dans le dépôt principal, lancer `finish` aussitôt :
   entre les deux, la branche est déjà en service.
4. Refusé ou en échec : `git checkout develop` tout de suite.
5. Comparer `settings.json` à sa copie, octet par octet, et vérifier les stash.
6. Dire aux sessions ouvertes ce qu'elles doivent faire : rien, `/compact`, `/reload-plugins` ou repartir
   d'une nouvelle session, selon le premier tableau.

## Limites

- Rien n'empêche une session de reprendre pendant la fusion : la vérification vaut pour l'instant où elle
  est faite.
- Les sessions d'une autre machine ne sont pas concernées : elles ont leur propre dépôt.
- Isoler une version de la configuration par session est à l'étude dans le backlog.
