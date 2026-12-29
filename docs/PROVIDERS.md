# Fournisseurs externes

## Ce qui protège

Ce qui protège, c'est l'autorisation par projet et par fournisseur : un appel reconnu vers un fournisseur que ta liste
n'accorde pas au projet est refusé, quel que soit le contenu envoyé. La lecture du contenu vient en plus. Elle est
imparfaite et elle n'ouvre jamais rien : ce qu'elle ne reconnaît pas ne donne à aucun projet un fournisseur de plus.

Un hook lit les appels des outils `Bash`, `Monitor`, `WebSearch`, `WebFetch` et des outils MCP (`mcp__…`) avant leur
départ. Il lit les commandes sans jamais les exécuter. Il ne voit que ce qui est écrit dans l'appel, et ce contrôle
ne garantit pas la confidentialité. La page sépare quatre niveaux : ce qui est appliqué et testé, ce qui repose sur
les instructions des agents, les limites connues et ce que personne n'a vérifié. Rien n'est branché aujourd'hui.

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

3. Vérifie-la : `project-policy.sh check`, puis `bash ~/.claude/lib/provider.sh show [dossier]` pour un projet.

Un projet est `personal` ou `client`. Une entrée `personal` couvre son dépôt, worktrees compris. Une entrée `client`
couvre aussi tout ce qui est sous son dossier. Un dossier hors dépôt se déclare comme un projet. Un projet non listé
est inconnu : ses modèles et ses connecteurs sont refusés, dans ton dossier personnel aussi. Un refus dit pourquoi.
Pour autoriser, tu ajoutes le nom à `providers` ou `connectors`. Un nom mis dans `deny` reste refusé. Un dépôt peut
se restreindre avec `permissions.deny`, jamais s'autoriser.

Une liste absente laisse les questions ouvertes et refuse modèles et connecteurs. Une liste présente mais
inutilisable (droits trop larges, illisible, mal formée, rangée dans un dépôt Git, nom de moins de trois
caractères) refuse aussi les questions, puisque ses noms de clients et ses `deny` sont perdus. Le refus donne la
raison, et `project-policy.sh check` la détaille.

## Appliqué et testé

Ces règles ont leurs tests, sauf le dernier paragraphe, qui vient d'un essai en sessions factices.

| Famille | Exemples | Personnel | Client | Inconnu |
|---|---|---|---|---|
| Modèles et génération | Codex, OpenAI, Gemini, DeepSeek, Kimi, Qwen, Mistral, Bedrock, Higgsfield, 21st | `providers` | `providers` | refusé |
| Questions | recherche web, lecture de page, Context7, catalogue 21st | ouvert sauf `deny` | ouvert sauf `deny` | ouvert, contrôlé |
| Connecteurs claude.ai | messagerie, agenda, fichiers, notes | ouvert sauf `deny` | `connectors` | refusé |

Serveurs MCP reconnus, ceux du catalogue et aucun autre :

- Modèles et génération : `higgsfield`, `21st`, `magic`, `magic-mcp`, `huggingface`, `hugging-face`, `openai`,
  `codex`, `gemini`, `deepseek`, `mistral`, `qwen`, `kimi`, `openrouter`, `groq`, `perplexity`, `replicate`.
- Questions : `context7`, `plugin_context7`, `plugin_context7_context7`.
- Services d’Anthropic, ouverts : `claude_docs`, `claude-artifacts`, `claude-code-remote`, `claude-in-chrome`,
  `plugin_claude-platform_docs`.

`magic` et Context7 n'ont que ces formes. Les autres modèles sont aussi reconnus avec un préfixe ou un suffixe séparé
par `_` ou `-` (pour Hugging Face, le suffixe `inference` seulement).

Ce qui est reconnu dans une commande : les programmes de `lib/provider/catalog.json`, lancés directement ou par un
lanceur de paquets ; leurs adresses, par `curl`, `wget`, du code Python ou Node en ligne, une affectation, `export` ou
`env` ; leurs bibliothèques importées par du code en ligne ; la mémoire et le comparateur de gstack ; graphify avec un
backend externe, une clé visible ou posée plus tôt, ou, sans `--backend`, des clés chargées d'un fichier (`source`,
`export $(cat .env)`, `env $(cat .env)`, `--env-file` de `uv` ou `node`, `dotenv`). `--version` et `which` restent
libres, la connexion à un compte aussi quand rien ne lui est envoyé.

Dossiers qui comptent, la règle la plus stricte l'emportant : le projet de la session, le dossier courant, les `cd`,
les options de dossier et les fichiers cités. Quand la commande appelle un modèle, les fichiers et dossiers nommés
dans n'importe lequel de ses textes comptent aussi : argument, heredoc, `echo`, code en ligne, où que la consigne
soit écrite. Un fichier hors de tout dépôt et de tout dossier listé est inconnu. Sous `~/.claude/`, seuls les
dossiers d'outils sont libres. Un dossier donné par une variable fait refuser l'appel à un modèle.

Comme fichiers nommés dans une commande, ceux de ces dossiers sont libres, car ils ne portent aucun projet. Le
dossier d'où part l'appel, lui, doit être un projet autorisé, même sous `/tmp` ou `/usr`. `$TMPDIR` est libre comme
eux s'il est sous `/var/folders` ou `/run/user/<ton numéro>`.

- Dossiers libres : `/dev`, `/proc`, `/sys`, `/usr`, `/bin`, `/sbin`, `/lib`, `/lib32`, `/lib64`, `/libx32`, `/opt`,
  `/tmp`, `/var/tmp`, `~/.cache`, `~/.nvm`, `~/.local/bin`, `~/.cargo/bin`, `~/.bun`, `~/.codex/logs`.

| À garder hors d'une question | Ce que le hook reconnaît |
|---|---|
| Secrets | formes connues (OpenAI, Anthropic, Stripe, GitHub, AWS, Google, jetons signés, clés privées…), mot de passe d'une URL, jeton `Bearer`, valeur donnée à `password`, `secret` ou `api_key` |
| Noms protégés | `names`, noms de dossier des dépôts clients |
| Chemins personnels | `/home/…`, `/Users/…`, `C:\Users\…`, hors adresse d'une page publique |
| Adresses internes | IP privée, noms en `.internal`, `.corp`, `.lan` ; dans une URL, aussi `.local` et `.intranet` |
| Code et fichiers | plus de 1 000 caractères, la consigne d'une lecture de page exceptée |

Le nom d'un client est cherché dans les questions, pas dans la consigne envoyée à un modèle que le projet autorise.

Les noms et leurs alias se déclarent dans `names`. Sans autre déclaration, un nom est trouvé quelle que soit la
casse, avec ou sans accents, avec d'autres signes ou collé, avec `&`, `et` ou `and`, et sans sa forme juridique quand
il reste deux vrais mots dont un n'est pas d'usage courant. Rien d'autre n'est deviné : `project-policy.sh check
--names` liste les variantes possibles, tu ajoutes à `names` celles que les gens écrivent. Un dossier au nom banal ou
de technologie (`web`, `wordpress`) n'est pas un nom protégé. `public_names` libère les noms d'un projet dans ses
propres questions, jamais ceux d'un autre, ni un secret ni un modèle. `"generic_folder": true` retire les noms de
dossiers et tu gardes ceux que tu écris.

La liste privée se modifie à la main : une commande autre qu'une lecture qui la nomme est refusée, et la ligne
`permissions.deny` du raccordement ferme Edit et Write.

Le lanceur `bash ~/.claude/lib/provider.sh` propose `check <fournisseur> [--dir] [--file]`, `run <fournisseur> [--dir]
[--timeout] -- <commande>` (sans les clés des autres fournisseurs, les fichiers nommés par la commande comptés),
`show`, `list` et `doctor`. `doctor` donne les noms des clés visibles, jamais leurs valeurs.

Réglages d'un dépôt : `check` et `run` refusent, `show` et `doctor` le signalent, quand un `.claude/settings.json` ou
`settings.local.json` est illisible, met `disableAllHooks`, ou pose dans `env` une de ces variables. Ils ne regardent
pas les hooks propres au dépôt.

- Variables de `env` signalées : `PATH`, `HOME`, `TMPDIR`, `BASH_ENV`, `ENV`, `SHELLOPTS`, `BASHOPTS`, `GCONV_PATH`,
  `BASH_FUNC_*`, `LD_*`, `DYLD_*`, `PYTHON*`.

Ce qui n'est pas contrôlé, et pourquoi :

- Données SEO et contrôleurs de sites : ouverts, ils reçoivent un site public, pas le contenu d'un projet. Les règles
  semgrep se téléchargent.
- Recherche de mise à jour de gstack : ouverte, elle lit un numéro de version sur GitHub. Elle n'envoie un événement
  que si la télémétrie n'est pas sur `off`.
- Télémétrie et mémoire externe de gstack : éteintes, rien ici ne les allume ; `doctor` les vérifie, `gbrain` aussi.
- Envois `git push` : les hooks Git de cette configuration poussent chaque commit vers le serveur de ton dépôt, ouvert
  parce que le serveur est le tien. Ce contrôle ne regarde pas si le dépôt y est public.
  `git config gitflow.autopush false` arrête l'envoi.

Essai du 28 décembre 2026 en sessions factices : un sous-agent garde le projet de sa session parente. Refusé chez le
parent, il l'est aussi chez lui, même dans un worktree ou en `bypassPermissions`.

## Repose sur les instructions des agents

Rien n'impose une question en termes généraux, ni ne retient un nom non déclaré, un surnom, une faute de frappe, un
fait confidentiel écrit en clair, du code reformulé ou court, un chemin relatif qui révèle un projet.

## Limites techniques connues

Ce qui passe sans être vu, par famille :

- Un fournisseur appelé par un script, un Makefile, un alias, une fonction du shell ou le code du projet : `make ask`,
  `bash run.sh`.
- Du code en ligne qui lance un programme : `system()` en awk ou perl, `subprocess` en Python.
- Une valeur calculée, lue, rangée (dans un tableau aussi) ou définie ailleurs : `$TOOL exec`, `$(echo codex) exec`.
- Une commande lancée par un autre programme : `ssh`, un conteneur, `su -c`, `fish -c`, `busybox sh`, `at`, `trap`,
  `screen -X`, un pager donné par une variable, un alias git, une fonction qui reçoit `aider` et un fichier seul.
- Un mot encodé ou coupé : `base64 -d | sh`, `{codex,exec}`, un joker à la place d'un nom, le dossier de la liste
  privée déplacé entier.
- Un programme, une adresse, un outil ou un serveur MCP absent du catalogue : `gh copilot`, `ollama.com` sans chemin
  d'API, `openssl s_client`, l'outil Write sur la liste (que la ligne `permissions.deny` ferme).
- Un fichier copié vers un dossier temporaire par une commande, puis envoyé par la suivante.
- Dans une question, un nom épelé ou encodé, un mot de passe court, un nom de machine, une règle de gestion en mots
  courants.

Une forme qui n'entre dans aucune de ces familles peut passer elle aussi. Autres limites :

- `disableAllHooks` dans un dépôt ferme le hook (vérifié le 28 décembre 2026, version 2.1.358).
- Un dépôt dont tu as accepté les réglages peut charger une bibliothèque dans chaque programme (`LD_PRELOAD`) ou
  lancer ses propres hooks avant le nôtre : le hook ne peut pas s'en défendre, et le lanceur non plus devant un
  `BASH_ENV`. Ouvre un dépôt inconnu sans accepter ses réglages.
- Une commande tapée avec `!` échappe au contrôle, voulu. Une clé visible sert à tout programme lancé sans le lanceur.
- Pour DeepSeek, le projet du fichier de consigne compte, pas les chemins écrits dedans, et l'exécutant lit tout ce
  que ton compte peut lire.
- Si `python3` n'est pas dans `/usr/bin`, `/bin`, `/usr/local/bin` ou `/opt/homebrew/bin`, le hook refuse tout appel
  qui nomme un fournisseur.
- Refus à tort gardés : l'adresse d'un fournisseur dans le corps d'un `curl` vers un autre hôte ; du code en ligne qui
  ne fait que manier cette adresse ; un dossier parent de tes projets à côté d'un appel à un modèle ; `/etc` ; un
  fichier privé nommé ailleurs dans la même commande qu'un appel à un modèle (message de commit, `echo`, document
  écrit par heredoc) ; un `source` avant graphify sans `--backend` ; un nom de fournisseur suivi d'une phrase, passé à
  un programme inconnu ; un test `[[ … ]]` qui liste des fournisseurs entre `|`, comme
  `[[ "$x" =~ ^(codex|gemini)$ ]]` ; plus de 60 dossiers, de 6 s de contrôle ou de dix valeurs par variable.

## Non vérifié

- Le filtre réseau natif. Toutes les commandes échouent sur cette machine lorsque le filtrage réseau est actif. Son
  efficacité réelle n'a donc pas pu être mesurée. Il n'est pas activé. Pour le valider il faut une machine où le bac à
  sable démarre (l'administrateur y autorise les espaces de noms utilisateur pour bubblewrap), puis un envoi Git, une
  installation, un hôte refusé et un hôte admis, chacun avec son témoin.
- Les agents cloud, une session lancée ailleurs, les agents externes, macOS, d'autres versions de Claude Code.

## Avant de brancher le hook

Le hook n'est pas branché. Voici ce qui reste, et c'est toi qui décides.

Ce qui peut laisser partir du contenu ou servir un fournisseur sans accord :

- Élevé : un serveur MCP d'un fournisseur absent du catalogue (`grok`, `cohere`, `copilot`, `chatgpt`…) passe.
- Élevé : Codex appelé comme outil MCP, son `cwd` et les chemins de sa consigne ne sont pas lus.
- Élevé : dans une consigne, un chemin relatif sans `./` qui mène à un autre projet (lien, dossier parent).
- Élevé : certaines formes de secrets passent dans une question (`SECRET_KEY`, `apiKey`, `token`, préfixes `npm_`,
  `hf_`, `gsk_`, `xai-`, `whsec_`, jetons Slack par webhook…).
- Élevé : `cd` seul, `cd ~-`, et un nom présent à la fois dans le projet et au-dessus après `cd ..`.
- Moyen : dans une consigne, un chemin avec une espace, `read:../x`, `file://`, `**/x**`.
- Moyen : `provider.sh run` laisse passer des clés d'autres fournisseurs (`ANTHROPIC_*`, `HUGGING*`, `GH_TOKEN`…).
- Moyen : `cross-env`, une tabulation après le nom du programme, `env -S`, un programme passé à python par un tube.
- Moyen : sur un texte très long le contrôle peut dépasser ses 10 s ; sans `onFailure: block` l'appel partirait.
- Faible : `rg --pre` sur la liste privée.

Travail ordinaire refusé à tort, ou mauvaise raison donnée :

- `ps aux | egrep codex` et d'autres lecteurs nourris par un tube.
- Un autre dossier est la cause, et le message conseille pourtant `providers`.
- `source .venv/bin/activate && graphify …` nomme des fournisseurs que personne n'utilise.
- `codex login status < /dev/null`, `codex help exec`, le `-C` de `hexdump`, `jq` ou `git commit`, la recherche du
  catalogue 21st.
- Dans un projet autorisé, un fichier de ton dossier personnel à côté de l'appel (`source ~/.bashrc`, `-o ~/out.md`).

Ce qu'aucun hook ne peut fermer : un fournisseur appelé par un script, un Makefile, un alias, le code du projet, un
conteneur ou une autre machine ; une valeur calculée ailleurs ; un fichier copié vers un dossier temporaire puis
envoyé ; un dépôt dont les réglages acceptés coupent les hooks ou chargent une bibliothèque. Tu choisis : ne garder
aucune clé ni aucun programme de fournisseur hors du lanceur, demander un filtre réseau à l'administrateur, ou
accepter ces familles par écrit.

Avant le raccordement aussi : le réglage exact approuvé, ta liste remplie et relue avec `check --names`, une session
réelle sur des projets factices et, si le programme le permet, une semaine de refus comptés sans blocage.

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

Chiffres du 28 décembre 2026, pris avant les dernières corrections :

- Second corpus aveugle : 243 appels refusés sur 250 à refuser, 250 commandes ordinaires passées sur 255.
- Temps ajouté : 4 à 5 ms pour une commande ordinaire, environ 41 ms quand un fournisseur est nommé (95e centile vers
  50 ms), environ 41 ms pour une question. Mémoire : 24 Mo.
- Rejeu local de 78 543 commandes et 294 questions de sessions passées : aucune question refusée. Ce rejeu utilise le
  même détecteur, il mesure les refus à tort et pas les oublis.
