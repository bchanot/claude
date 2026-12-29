# Fournisseurs externes

Un hook lit chaque appel d'outil avant son départ et refuse celui qui enverrait du contenu à un fournisseur que tu
n'as pas accepté pour ce projet. Il lit les commandes sans jamais les exécuter. Ce contrôle baisse le risque d'un
envoi par accident, il ne garantit pas la confidentialité. La page sépare quatre niveaux : ce qui est appliqué et
testé, ce qui repose sur les instructions des agents, les limites connues et ce que personne n'a essayé.

## Premiers pas

1. Crée ta liste privée : `bash ~/.claude/lib/project-policy.sh init`. `~/.claude/project-policy.json` naît vide,
   en droits 600.
2. Déclare tes projets en écrivant toi-même dans ce fichier :

```json
{"version": 1, "projects": [
  {"path": "~/chemin/projet", "class": "personal", "providers": ["codex"], "deny": ["gmail"]},
  {"path": "~/chemin/client", "class": "client", "names": ["Nom du client"],
   "connectors": ["google-drive"], "public_names": true}
]}
```

3. Vérifie-la avec `project-policy.sh check`, puis regarde les droits d'un projet avec
   `bash ~/.claude/lib/provider.sh show [dossier]`.

Tant qu'un projet n'est pas listé, ses connecteurs sont refusés, dans chaque session, celle ouverte dans ton dossier
personnel comprise. Quand un appel est refusé, le message dit pourquoi. Pour l'autoriser, tu ajoutes le nom à
`providers` ou `connectors`. Un nom mis dans `deny` reste refusé.

Un projet est `personal` ou `client`. Une entrée `personal` couvre son dépôt, worktrees compris. Une entrée `client`
couvre aussi tout ce qui est sous son dossier. Un dossier hors dépôt se déclare comme un projet. Liste absente,
illisible, mal formée, lisible par d'autres ou rangée dans un dépôt Git : tous les projets sont inconnus. Un dépôt
peut se restreindre avec `permissions.deny`, jamais s'autoriser.

## Appliqué et testé

Ces règles ont leurs tests. Le dernier paragraphe vient d'un essai en sessions factices.

| Famille | Exemples | Personnel | Client | Inconnu |
|---|---|---|---|---|
| Modèles et génération | Codex, OpenAI, Gemini, DeepSeek, Kimi, Qwen, Mistral, Bedrock, Copilot, Cursor, Higgsfield, génération 21st | `providers` | `providers` | refusé |
| Questions | recherche web, lecture de page, Context7, catalogue 21st | ouvert sauf `deny` | ouvert sauf `deny` | ouvert, contrôlé |
| Connecteurs claude.ai | messagerie, agenda, fichiers, notes | ouvert sauf `deny` | `connectors` | refusé |

Un serveur MCP qui porte le nom d'un fournisseur (`openai`, `openrouter`, `groq`…), seul, préfixé ou venu d'un
plugin, est traité comme un modèle. Les services d'Anthropic restent ouverts.

Ce qui est reconnu dans une commande : les programmes de `lib/provider/catalog.json`, lancés directement ou par un
lanceur de paquets ; leurs adresses, par `curl`, `wget`, du code Python ou Node en ligne, une affectation, `export` ou
`env` ; leurs bibliothèques importées par du code en ligne ; graphify avec un backend externe, une clé visible ou
posée plus tôt, ou un fichier chargé par `source` avant sans `--backend` ; la mémoire et le comparateur de gstack.
`--version` et `which` restent libres, la connexion à un compte aussi quand rien ne lui est envoyé.

Dossiers qui comptent, la règle la plus stricte l'emportant : le projet de la session, le dossier courant, les `cd`,
les options de dossier, les fichiers cités et, dans la consigne d'un modèle, les fichiers et dossiers nommés. Un
fichier hors de tout dépôt et de tout dossier listé est inconnu. Sont libres, car ils ne portent aucun projet : les
dossiers système, `/tmp`, `/var/tmp`, `~/.cache`, `~/.nvm`, `~/.local/bin`, `~/.cargo/bin`, `~/.bun`,
`~/.codex/logs`, et `$TMPDIR` s'il est sous `/var/folders` ou `/run/user/<ton numéro>`. Sous `~/.claude/`, seuls les dossiers d'outils sont libres. Un dossier
donné par une variable fait refuser l'appel à un modèle.

| À garder hors d'une question | Ce que le hook reconnaît |
|---|---|
| Secrets | formes connues (OpenAI, Anthropic, Stripe, GitHub, AWS, Google, jetons signés, clés privées…), mot de passe d'une URL, jeton `Bearer`, valeur donnée à `password`, `secret` ou `api_key` |
| Noms protégés | `names` et leur forme courte (« SCI Les Trois Chênes » protège aussi « Trois Chênes »), dossiers des dépôts clients |
| Chemins personnels | `/home/…`, `/Users/…`, `C:\Users\…`, hors adresse d'une page publique |
| Adresses internes | IP privée, noms en `.internal`, `.corp`, `.lan` ; dans une URL, aussi `.local` et `.intranet` |
| Code et fichiers | plus de 1 000 caractères, la consigne d'une lecture de page exceptée |

Un dossier au nom banal ou de technologie (`web`, `wordpress`) n'est pas un nom protégé. `public_names` libère les
noms d'un projet dans ses propres questions, jamais ceux d'un autre, ni un secret ni un modèle. Si un nom bloque une
recherche, `project-policy.sh check --names` montre les mots protégés ; `"generic_folder": true` retire les noms de
dossiers et tu gardes ceux que tu écris dans `names`.

La liste privée se modifie à la main. Les agents la lisent ; une autre commande qui la nomme est refusée, et la ligne
`permissions.deny` du raccordement ferme Edit et Write.

Le lanceur `bash ~/.claude/lib/provider.sh` propose `check <fournisseur> [--dir] [--file]`, `run <fournisseur> [--dir]
[--timeout] -- <commande>` (sans les clés des autres fournisseurs), `show`, `list` et `doctor`. `doctor` donne les noms
des clés visibles, jamais leurs valeurs, et signale un nom de la liste que le catalogue ne connaît pas.

Essai du 28 décembre 2026 en sessions factices : un sous-agent garde le projet de sa session parente. Refusé chez le
parent, il l'est aussi chez lui, même dans un worktree ou en `bypassPermissions`.

## Repose sur les instructions des agents

Rien ne l'impose : une question posée en termes généraux ; un nom que personne n'a déclaré, un surnom, une faute de
frappe ; un fait confidentiel écrit en clair ; du code reformulé ou un court extrait ; un chemin relatif qui révèle un
projet.

## Limites techniques connues

Ce qui passe sans être vu, par famille :

- Un fournisseur appelé par un script, un Makefile, un alias, une fonction du shell ou le code du projet : `make ask`,
  `bash run.sh`.
- Du code en ligne qui lance un programme : `system()` en awk ou perl, `subprocess` en Python.
- Une valeur calculée, lue, rangée ou définie ailleurs : `$TOOL exec`, `$(echo codex) exec`.
- Une commande lancée par un autre programme : `ssh`, un conteneur, `su -c`, `fish -c`, `busybox sh`, `at`, `trap`,
  `screen -X`, un pager donné par une variable, un alias git, une fonction qui reçoit `aider` et un fichier seul.
- Un mot encodé ou coupé : `base64 -d | sh`, `{codex,exec}`, un joker à la place d'un nom, le dossier de la liste
  privée déplacé entier.
- Un programme, une adresse, un outil ou un serveur MCP absent du catalogue : `gh copilot`, `ollama.com` sans chemin
  d'API, `openssl s_client`, l'outil Write sur la liste (que la ligne `permissions.deny` ferme).
- Un fichier copié vers un dossier temporaire par une commande, puis envoyé par la suivante.
- Dans une question, un nom épelé ou encodé, un mot de passe court, un nom de machine, une règle de gestion en mots
  courants.

Une forme qui n'entre dans aucune de ces familles peut passer elle aussi.

Réglages d'un dépôt :

- `disableAllHooks` ferme le hook (vérifié le 28 décembre 2026, version 2.1.358).
- Avec le raccordement proposé, `env` ne le détourne plus par `PATH` ni par `BASH_ENV`.
- Un dépôt dont tu as accepté les réglages peut charger une bibliothèque dans chaque programme (`LD_PRELOAD`) ou
  lancer ses propres hooks avant le nôtre : le hook ne peut pas s'en défendre, et le lanceur non plus devant un
  `BASH_ENV`. `check`, `run`, `show` et `doctor` le disent. Ouvre un dépôt inconnu sans accepter ses réglages.

Autres limites :

- Les hooks Git de cette configuration poussent chaque commit vers le serveur de ton dépôt. Sort : ouvert, c'est ton
  serveur et non un modèle. Ce contrôle ne regarde pas si le dépôt y est public. `git config gitflow.autopush false`
  arrête l'envoi.
- Une commande que tu tapes avec `!` échappe au contrôle, c'est voulu.
- Une clé présente dans l'environnement reste utilisable par tout programme lancé sans le lanceur.
- Pour DeepSeek, le projet du fichier de consigne compte, pas les chemins écrits dedans, et l'exécutant lit tout ce
  que ton compte peut lire.
- Si `python3` n'est pas dans `/usr/bin`, `/bin`, `/usr/local/bin` ou `/opt/homebrew/bin`, le hook refuse tout appel
  qui nomme un fournisseur.
- Refus à tort gardés : l'adresse d'un fournisseur dans le corps d'un `curl` vers un autre hôte ; du code en ligne qui
  ne fait que manier cette adresse ; un dossier parent de tes projets à côté d'un appel à un modèle ; `/etc` ; un
  `source` avant graphify sans `--backend` ; un nom de fournisseur suivi d'une phrase, passé à un programme inconnu ;
  un test `[[ … ]]` qui liste des fournisseurs entre `|`, comme `[[ "$x" =~ ^(codex|gemini)$ ]]` ;
  plus de 60 dossiers, de 6 s de contrôle ou de dix valeurs par variable.

## Non vérifié

- L'effet du filtre réseau natif sur un `git push` et sur les installations.
- Les agents cloud, une nouvelle session `claude` lancée ailleurs et les agents externes : non essayés.
- macOS.
- Les autres versions de Claude Code que celle essayée.

Le filtre réseau natif a été essayé le 28 décembre 2026 : sur cette machine Ubuntu, le système interdit l'imbrication
d'espaces dont il a besoin et toutes les commandes échouent. Il n'est pas activé.

## Raccordement et dépannage

Rien de ceci n'est en place tant que tu ne l'as pas accepté. Voici ce qui sera proposé pour `settings.json`, où
`/chemin/vers/ton/dossier` se remplace par le chemin absolu de ton dossier personnel :

```json
{"hooks": {"PreToolUse": [{"matcher": "Bash|Monitor|WebSearch|WebFetch|mcp__.*", "hooks": [
   {"type": "command", "command": "/bin/bash -p /chemin/vers/ton/dossier/.claude/hooks/provider-guard.sh",
    "timeout": 10, "onFailure": "block"}]}]},
 "permissions": {"deny": ["Edit(~/.claude/project-policy.json)"]}}
```

Une fois accepté, ce réglage se commite sur `develop` avec le hook, avant tout changement de branche. Sans
`"onFailure": "block"`, un hook en échec ou trop lent laisse passer l'appel. Avec, un hook cassé fait refuser les
appels qu'il surveille, dont toutes les commandes : remets le fichier en état ou retire l'inscription, avec `!` ou un
éditeur.

## Mesures

Chiffres du 28 décembre 2026, pris avant la dernière correction :

- Second corpus aveugle : 243 appels refusés sur 250 à refuser, 250 commandes ordinaires passées sur 255.
- Temps ajouté : 4 à 5 ms pour une commande ordinaire, environ 41 ms quand un fournisseur est nommé (95e centile vers
  50 ms), environ 41 ms pour une question. Mémoire : 24 Mo.
- Rejeu local de 78 543 commandes et 294 questions de sessions passées : aucune question refusée. Ce rejeu utilise le
  même détecteur, il mesure les refus à tort et pas les oublis.
