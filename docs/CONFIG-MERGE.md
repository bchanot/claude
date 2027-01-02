# Fusionner la configuration globale quand des sessions sont ouvertes

`~/.claude` pointe vers le dépôt principal. Changer de branche ou fusionner dans ce dépôt change donc
la configuration de toutes les sessions ouvertes, à l'instant même. Rien n'isole une session.

Une exception : `~/.claude/settings.json` est un fichier à part, que `make link` construit depuis le
dernier commit du `settings.json` du dépôt et depuis `~/.claude/settings.personal.json`. Une fusion qui
touche `settings.json` n'agit donc qu'après `make link` : d'ici là, un hook retiré est encore appelé et
un nouveau refus manque. Sur une machine pas encore migrée, `make link` ne construit rien : il attend
`preview` puis `build --first` (`MIGRATION.md`, « Personal preferences »).

## Ce qu'une session ouverte reçoit, et quand

| Fichiers | Pris en compte |
|---|---|
| `lib/`, scripts de `hooks/`, `githooks/`, `statusline.sh` | au prochain appel. Un script déjà lancé garde l'ancien texte : Git écrit un nouveau fichier |
| `settings.json` : hooks, permissions | après `make link`, puis tout de suite |
| `settings.json` : `model`, `effortLevel`, `modelSettings` | après `make link`, à la prochaine session ; le fichier privé passe devant |
| `settings.json` : `autoCompactWindow`, `env` | après `make link` ; non documenté : à traiter comme immédiat |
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
| `settings.json` | toutes au repos, puis `make link` aussitôt après la fusion |

**Au repos** veut dire : `"status":"idle"` dans `~/.claude/sessions/<pid>.json`, pendant 20 secondes, pour
chaque session. Un message « idle » ne suffit pas : `shell` signale des commandes encore actives en
arrière-plan, et leurs hooks et scripts sont ceux du dépôt principal.

## Comment

1. Vérifier que `develop` n'a pas bougé et que la fusion passe à blanc (`git merge-tree`).
2. Sur une machine migrée, le `settings.json` du dépôt n'a pas de modification locale : les réglages
   personnels sont ailleurs. Tant que `~/.claude/settings.json` est encore un lien vers lui, une branche
   qui ne le touche pas le laisse en place, modifié (`gitflow.sh finish` n'y touche pas), et une branche
   qui le touche demande de mettre la modification de côté puis de la remettre (BDR-131).
3. Libérer la branche de son worktree, la prendre dans le dépôt principal, lancer `finish` aussitôt :
   entre les deux, la branche est déjà en service.
4. Refusé ou en échec : `git checkout develop` tout de suite.
5. Si la branche touche `settings.json` : `make link`, puis
   `bash ~/.claude/lib/settings-build.sh status`. Si la modification locale avait été mise de côté, la
   comparer à sa copie, octet par octet, et vérifier les stash.
6. Dire aux sessions ouvertes ce qu'elles doivent faire : rien, `/compact`, `/reload-plugins` ou repartir
   d'une nouvelle session, selon le premier tableau.

## Limites

- Rien n'empêche une session de reprendre pendant la fusion : la vérification vaut pour l'instant où elle
  est faite.
- Les sessions d'une autre machine ne sont pas concernées : elles ont leur propre dépôt.
- Isoler une version de la configuration par session est à l'étude dans le backlog.
