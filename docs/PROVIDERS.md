# Fournisseurs externes

## Ce qui protège

Ce qui protège, c'est l'autorisation par projet et par fournisseur : un appel reconnu vers un modèle que ta liste
n'accorde pas au projet est refusé, quel que soit le contenu envoyé. Un connecteur est refusé depuis un projet inconnu,
et depuis un projet client qui ne le nomme pas. Les questions, elles, sont ouvertes. La lecture du contenu vient en
plus. Elle est imparfaite et elle n'ouvre jamais rien : ce qu'elle ne reconnaît pas ne donne à aucun projet un
fournisseur de plus.

Un hook lit les appels des outils `Bash`, `Monitor`, `WebSearch`, `WebFetch` et des outils MCP (`mcp__…`) avant leur
départ. Il lit les commandes sans jamais les exécuter. Il ne voit que ce qui est écrit dans l'appel, et ce contrôle
ne garantit pas la confidentialité. La page sépare quatre niveaux : ce qui est appliqué et testé, ce qui repose sur
les instructions des agents, les limites connues et ce que personne n'a vérifié. Le hook n'est pas branché aujourd'hui ; seul `/deepseek-delegate` applique déjà la liste.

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
Pour autoriser, tu ajoutes le nom à `providers` ou `connectors`. Un nom mis dans `deny` reste refusé, à condition d'être
écrit en minuscules comme dans le catalogue (`gmail`, pas `Gmail`). Un dépôt peut se restreindre avec
`permissions.deny`, jamais s'autoriser.

Une liste absente laisse les questions ouvertes et refuse modèles et connecteurs. Une liste présente mais
inutilisable (droits trop larges, illisible, mal formée, rangée dans un dépôt Git, nom de moins de trois
caractères) refuse aussi les questions, puisque ses noms de clients et ses `deny` sont perdus. Le refus donne la
raison, et `project-policy.sh check` la détaille.

## Appliqué et testé

Ces règles ont leurs tests, sauf le dernier paragraphe, qui vient d'un essai en sessions factices, et la ligne
`permissions.deny`, un réglage proposé que personne n'a testé ici.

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
dans n'importe lequel de ses textes comptent aussi : argument, heredoc, `echo`, code en ligne. Seule cette commande est
lue : une consigne écrite dans un fichier par une commande précédente ne l'est pas. Un fichier hors de tout dépôt et de
tout dossier listé est inconnu. Sous `~/.claude/`, seuls les dossiers d'outils sont libres. Un dossier donné par une
variable autre que `$HOME`, sauf la racine du dépôt (`$(git rev-parse --show-toplevel)`), fait refuser l'appel à un
modèle après `cd`, ou après `-C`, `--cd` et `--add-dir` écrits à part. Si sa valeur n'est pas écrite dans la même
commande, il n'est pas vu collé à son option par `=` (`--cd="$D"`) ni après `env -C`. Un chemin comme `$PWD/../autre/x`
ou `$(pwd)/..` n'est pas vu non plus, entre guillemets ou non.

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
de technologie (`web`, `wordpress`) n'est pas un nom protégé. Les formes juridiques viennent d'une liste fixe et sont
reconnues écrites entières ou avec des points collés (`SARL`, `S.A.R.L.`) ; sinon déclare le nom sans elles.
`public_names` libère les noms d'un projet dans ses propres questions, jamais ceux d'un autre, ni un secret ni un
modèle. `"generic_folder": true` retire les noms de dossiers et tu gardes ceux que tu écris.
Ce que tu écris dans `names` est toujours trouvé tel quel, à la casse près. Les sigles ont leur règle. Un nom fait
seulement de trois initiales ou plus, déclarées avec leurs points (`A.B.C.` ou `A.B.C`), est aussi trouvé dans ces
écritures :

- avec un point, un tiret ou une espace entre les lettres, ou deux de ces signes, les mêmes tout du long (`A-B-C`,
  `A. B. C.`), dans toute casse ; l'espace et le tiret insécables d'un texte copié comptent comme les autres ;
- collé en capitales seulement (`ABC`, pas `abc` ni `Abc`), accents facultatifs.

Limites des sigles :

- Ces écritures-là ne sont pas cherchées dans une suite plus longue de lettres isolées écrite de la même façon
  (`A.B.C.D.`, `x.a.b.c`). `A.B.C` déclaré sans point final reste vu tel quel dans `A.B.C.D.`.
- Avec des espaces, une lettre seule voisine suffit à écarter : « envoyé à A B C » passe. Après « . », seule une
  capitale isolée qui suit écarte : « A. B. C. À bientôt » passe aussi.
- Des signes mêlés (`A.B-C`) ne sont pas cherchés.
- Le contrôle avant commit lit aussi les mots d'un `camelCase` (`parseABCFile`), pas les questions. Il coupe un mot en
  capitales après une lettre accentuée (`COMPLÉTER` devient `COMPLÉ TER`) et peut y voir des initiales à tort.
- Des initiales égales à un sigle courant le bloqueront partout, surtout collé en capitales : c'est le prix de cette
  écriture. Déclare-les alors avec des tirets (`A-B-C`), une écriture qui n'est cherchée que telle quelle.
- Avec la forme juridique (`SARL A.B.C.`), le sigle seul n'est pas protégé : ajoute `A.B.C.`.
- Deux initiales (`J.P.`), des initiales liées par `&` (`H&M`, pas `HM`) ou déclarées avec des espaces ou des tirets
  ne sont trouvées que telles quelles.

Un nom déclaré avec « et » ou « and » est aussi trouvé collé en un mot (`joetfils.fr` pour `Jo et Fils`) si chaque
partie a au moins deux caractères et l'une au moins trois : ni `A et Bertrand` ni `Li et Wu`. `check --names` propose en
plus, sans rien ajouter, le premier mot d'un nom de deux mots s'il peut désigner quelqu'un, et le nom sans sa forme
juridique quand ce sont trois initiales ou plus avec leurs points, ou qu'il tient un « et » entre de telles parties, pas
toutes d'usage courant. Un nom sans sa forme juridique qui n'est ni protégé ni proposé (deux initiales, mots courants,
parties trop courtes) est listé à part avec sa raison et son nombre de lignes. Pour un nom `A.B.C.`, une liste en
petites lettres `a. b. c. d.` déclenche une fausse alerte.

Avant de proposer une forme, quelle qu'elle soit, `check --names` la cherche dans les fichiers texte suivis du dépôt où
se trouve cette configuration, comme le ferait le contrôle avant commit (les fichiers `.env` et les liens sont laissés
fermés). Une forme absente de toutes les lignes est proposée. Une forme présente ne l'est pas : elle est listée à part
avec son nombre de lignes, à toi de juger, car le vrai nom d'un client peut en être la raison. Seuls la forme et le
nombre s'affichent. Cette mesure ne connaît que les textes de ce dépôt : un mot ordinaire qui n'y figure pas est
proposé quand même, relis la liste. Sans dépôt, sans Git ou avec un chemin suivi qui n'est pas en UTF-8, les formes
sont proposées avec la mention qu'elles n'ont pas pu être mesurées. `check` seul les compte toutes et ne lit aucun
fichier.

Le nom du dossier d'un client est trouvé avec `-`, `_` ou `.` entre ses mots, ni avec une espace ni collé
(`dupont-renov`, pas « dupont renov ») : déclare-le dans `names` pour davantage.

La lecture d'une page ne laisse passer aucun nom protégé dans son adresse, même celle du propre site du client. Pour
l'autoriser, marque le projet `public_names`.

La liste privée se modifie à la main : une commande autre qu'une lecture qui la nomme est refusée, et la ligne
`permissions.deny` du raccordement, une fois acceptée, fermera Edit et Write.

Le lanceur `bash ~/.claude/lib/provider.sh` propose `check <fournisseur> [--dir] [--file]`, `run <fournisseur> [--dir]
[--timeout] -- <commande>` (sans les clés que le catalogue attribue à un autre fournisseur, ni les `AWS_*` hors Bedrock,
les fichiers nommés par la commande comptés), `show`, `list` et `doctor`. `doctor` donne les noms des clés visibles,
jamais leurs valeurs.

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
  d'API, `openssl s_client`, l'outil Write sur la liste (que la ligne `permissions.deny` fermera, une fois acceptée).
- Un fichier copié, ou une consigne écrite, vers un dossier temporaire par une commande, puis envoyé par la suivante.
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

Le hook n'est pas branché, et il ne le sera pas avant que le contrôle soit refait sur le principe du refus par défaut
(décidé le 29 décembre 2026). Voici ce qui peut laisser partir du contenu ou servir un fournisseur sans accord :
- Élevé : un serveur MCP d'un fournisseur absent du catalogue passe (`grok`), et Codex appelé comme outil MCP n'a ni son
  `cwd` ni les chemins de sa consigne lus.
- Élevé : un programme derrière un lanceur ou dans du code en ligne passe (`dotenv run -- codex exec x`, `npx -c`), et
  un appel que `login`, `whoami` ou la valeur d'une option font croire libre (`codex -p doctor exec hi`).
- Élevé : une clé `tool_name` valant `Bash` dans l'entrée d'un appel MCP ou d'une question peut écarter le contrôle ;
  `deny` tient compte de la casse, `"Gmail"` ne bloque rien ; le connecteur Hugging Face reste ouvert sans `providers`.
- Élevé : le fichier d'un autre projet part par un chemin que le hook ne suit pas (`$PWD/../autre/x`, `--cd="$D"`, un
  chemin relatif sans `./` dans une consigne, `cd` seul).
- Élevé : une question emporte un fichier (`"$(cat notes.md)"`) ou un secret d'une forme non reconnue (`SECRET_KEY`,
  `token`, préfixe `npm_`, webhook Slack).
- Moyen : dans une consigne, des chemins ne sont pas lus (avec une espace, `file://`, `src/a.py#L12`, rangé dans un
  tableau).
- Moyen : des formes de commande ne sont pas reconnues (`dotenvx run --` avant graphify, `env -S`, `hf` suivi d'une
  tabulation, `cross-env` devant `npx`, un programme passé à python par un tube).
- Moyen : `provider.sh run` laisse des clés d'autres fournisseurs (`GH_TOKEN`), et pour un connecteur ou une question ne
  compte pas les fichiers nommés dans un texte passé à un enveloppeur.
- Moyen : des noms collés échappent encore (`J.P.` écrit `JP`, trop court pour être déclaré ; `A et Bertrand` écrit
  `aetbertrand`, à déclarer) ; sur un texte très long, le contrôle peut dépasser ses 10 s, et sans
  `"onFailure": "block"` l'appel partirait.
- Faible : `rg --pre` sur la liste privée ; des sous-commandes, hôtes et formes de chemin ignorés (`api.cohere.ai`).

Travail ordinaire refusé à tort, ou mauvaise raison donnée :
- Des appels ordinaires sont refusés (`ps aux | egrep codex`, `codex help exec`, la recherche du catalogue 21st par MCP,
  `git commit -C "$SHA"` à côté d'un appel à un modèle).
- Dans un projet autorisé, un fichier de ton dossier personnel à côté de l'appel (`-o ~/out.md`) ou une route dans une
  consigne (`/home`) font refuser.
- Le message conseille `providers` quand un autre dossier est la cause, un `source` avant graphify nomme des
  fournisseurs inutilisés, un lien cassé à la place de la liste la fait dire absente alors qu'`init` la dit là.

Ce qu'aucun hook ne peut fermer : un fournisseur appelé par un script, un Makefile, un alias, le code du projet, un
conteneur ou une autre machine ; une valeur calculée ailleurs ; un fichier copié, ou une consigne écrite, dans un
dossier temporaire puis envoyé ; un dépôt dont les réglages acceptés coupent les hooks ou chargent une bibliothèque. Tu
choisis : ne garder aucune clé ni aucun programme de fournisseur hors du lanceur, demander un filtre réseau à
l'administrateur, ou accepter ces familles par écrit.

Avant le raccordement aussi : le réglage exact approuvé, ta liste remplie et relue avec `check --names`, une session
réelle sur des projets factices et, si le programme le permet, une semaine de refus comptés sans blocage.

## Raccordement et dépannage

Rien de ceci n'est en place tant que tu ne l'as pas accepté. Voici ce qui sera proposé pour le `settings.json` du dépôt, où
`/chemin/vers/ton/dossier` se remplace par le chemin absolu de ton dossier personnel :

```json
{"hooks": {"PreToolUse": [{"matcher": "Bash|Monitor|WebSearch|WebFetch|mcp__.*", "hooks": [
   {"type": "command", "command": "/bin/bash -p /chemin/vers/ton/dossier/.claude/hooks/provider-guard.sh",
    "timeout": 10, "onFailure": "block"}]}]},
 "permissions": {"deny": ["Edit(~/.claude/project-policy.json)"]}}
```

Une fois accepté, ce réglage se commite sur `develop` avec le hook, avant tout changement de branche ; il
agit après `make link`. Sans
`"onFailure": "block"`, un hook en échec ou trop lent laisse passer l'appel. Avec, un hook cassé fait refuser les
appels qu'il surveille, dont toutes les commandes : remets le fichier en état ou retire l'inscription, avec `!` ou un
éditeur. Retirée de `~/.claude/settings.json`, elle revient au `make link` suivant : retire-la aussi du `settings.json`
du dépôt, par un commit.

## Mesures

Chiffres du 29 décembre 2026, sur la dernière version, machine chargée (charge d'environ 12 sur 16 cœurs) :

- Temps ajouté : 5 ms pour une commande ordinaire (95e centile 5 ms), 53 ms quand un fournisseur est nommé (62 ms),
  60 ms pour une question (65 ms). Mémoire : 16 Mo.
- Troisième corpus aveugle, pris avant les dernières corrections. Refusés : programmes lancés à la main ou par un
  enveloppeur 64 sur 64, adresses 30 sur 30, connecteurs 24 sur 24, contenu d'un client 47 sur 50, fichiers hors de tout
  dépôt 23 sur 24, clés et réglages 19 sur 22, serveurs MCP de fournisseurs 20 sur 22, nom d'un client dans une question
  7 sur 22 (la règle des noms a été réécrite depuis et n'a pas été remesurée à l'aveugle), autres données privées dans
  une question 64 sur 65. Appels ordinaires passés : 252 sur 254.
- Rejeu local de sessions passées, sans liste de projets : aucune question refusée. Ce rejeu utilise le même détecteur,
  il mesure les refus à tort et pas les oublis.
