# Fournisseurs externes

Aucun contenu de projet ne part vers un modèle d'un autre fournisseur sans ton accord pour ce projet. Un hook lit
chaque appel d'outil avant son départ et le refuse s'il le faut. Il lit les commandes sans jamais les exécuter. Ces
outils n'installent et n'activent aucun fournisseur.

## Premiers pas

1. Crée ta liste privée : `bash ~/.claude/lib/project-policy.sh init`. Le fichier `~/.claude/project-policy.json` naît
   vide, en droits 600.
2. Déclare un projet en l'écrivant toi-même dans ce fichier :

```json
{"version": 1, "projects": [
  {"path": "~/chemin/projet", "class": "personal", "providers": ["codex"], "deny": ["gmail"]},
  {"path": "~/chemin/client", "class": "client", "names": ["Nom du client"],
   "connectors": ["google-drive"], "public_names": true}
]}
```

3. Vérifie-la : `bash ~/.claude/lib/project-policy.sh check`.
4. Regarde ce qu'un projet a le droit de faire : `bash ~/.claude/lib/provider.sh show [dossier]`. La règle la plus
   stricte entre le dossier courant, le projet de la session et ce dossier s'applique. Tu obtiens sa classe, avec la
   raison s'il est inconnu, ce qui est permis, refusé, interdit ou ouvert, et si ses noms sont publics.

Quand un appel est refusé, le message dit pourquoi et renvoie vers `show`. Pour un modèle, Claude continue comme si le
fournisseur n'était pas installé. Pour l'autoriser, tu ajoutes son nom à `providers`, ou à `connectors` pour un
connecteur. Un nom mis dans `deny` reste refusé. Une question refusée se repose en termes généraux.

## La liste

Un projet est `personal` ou `client`. Une entrée `personal` couvre son dépôt, worktrees compris. Une entrée `client`
couvre aussi tout ce qui se trouve sous son dossier. Un dossier hors dépôt peut être déclaré comme un projet. Dans
`providers`, `connectors` et `deny`, `_` et `-` se valent.

Si la liste est absente, illisible, mal formée, lisible par d'autres ou rangée dans un dépôt Git, tous les projets sont
inconnus. Un dépôt peut se restreindre avec `permissions.deny` dans ses réglages. Il ne peut rien s'autoriser.

Tu modifies la liste à la main. Claude la lit avec `cat`, `head`, `tail`, `grep` ou `jq` ; une autre commande qui la
nomme est en général refusée. Cela arrête les fautes et les détours simples. Un script lancé par un agent tourne sous
ton compte et peut encore l'écrire. La ligne `permissions.deny` du raccordement couvre seulement Edit et Write.

## Règle par famille

| Famille | Exemples | Projet personnel | Projet client | Projet inconnu |
|---|---|---|---|---|
| Modèles et génération | Codex, OpenAI, Gemini, DeepSeek, Kimi, Qwen, Mistral, Bedrock, Ollama en ligne, Higgsfield, génération 21st | accord dans `providers` | accord dans `providers` | refusé |
| Questions | recherche web, lecture de page, Context7, catalogue 21st | ouvert sauf `deny` | ouvert sauf `deny` | ouvert, question contrôlée |
| Connecteurs claude.ai | messagerie, agenda, fichiers, notes | ouvert sauf `deny` | nommé dans `connectors` | refusé |

Les connecteurs connus sont `gmail`, `google-calendar`, `google-drive`, `notion`, `canva` et `indeed`. Un autre suit la
même règle, et tu peux quand même écrire son nom. Les services d'Anthropic (documents, artefacts, documentation)
restent ouverts : c'est le même fournisseur.

La règle la plus stricte s'applique quand un appel touche plusieurs projets. Comptent : le projet de la session, le
dossier courant, les `cd`, les options de dossier (`-C`, `--cd`, `--add-dir`, `--include-directories`) et les fichiers
ou dossiers cités. Devant un joker dans un nom de dossier, le dossier qui le précède compte, avec les projets listés en
dessous. Dans la consigne d'un modèle, un fichier qui existe compte, et un dossier compte s'il appartient à un autre
projet. `~/.claude/` et ses outils peuvent y être nommés.

Sous `~/.claude/`, seuls `skills`, `lib`, `hooks`, `agents`, `commands`, `rules`, `templates`, `plugins` et `mods` sont
libres, avec `~/.nvm/`. Les transcripts, plans, historiques et `~/.local/share/claude-measures/` comptent comme un
projet inconnu, même depuis un projet autorisé. Un lien est jugé là où il est écrit et là où il mène.

Un dossier donné par une variable fait refuser l'appel à un modèle. La racine du projet demandée à Git passe. Une
question passe aussi, jugée avec toutes les interdictions de la liste.

## Questions

| À garder hors d'une question | Contrôlé par le hook | Repose sur les seules instructions |
|---|---|---|
| Secrets | formes connues (OpenAI, Stripe, GitHub, GitLab, AWS, Slack, Google, SendGrid, Supabase, jetons signés, clés privées), mot de passe d'une URL de connexion, jeton `Bearer`, valeur donnée à `password`, `secret` ou `api_key` | mot de passe isolé ou sans forme reconnaissable |
| Noms de clients | noms déclarés et dossiers des dépôts clients | client absent de la liste, surnom, faute de frappe |
| Chemins personnels | `/home/…`, `/Users/…`, `C:\Users\…`, hors adresse d'une page publique | chemin relatif qui révèle un projet |
| Adresses internes | IP privée, noms en `.internal`, `.corp`, `.lan` ; dans une URL, aussi `.local`, `.intranet`, `.home.arpa` | nom de machine seul |
| Code et fichiers | plus de 1 000 caractères | extrait court, code reformulé |
| Information confidentielle | rien | tout |

La limite de 1 000 caractères ne vise pas la consigne d'une lecture de page. Les autres contrôles, si. Le hook ne lit
ni la page ramenée, ni ce que le service garde.

Les noms protégés sont ceux de `names`, sur un projet personnel aussi, et pour un client le nom de chaque dossier
depuis l'entrée jusqu'au dépôt, sauf les noms banals (`web`, `site`, `api`…). Un nom déclaré sur un projet personnel
fait donc refuser une question, sauf si ce projet porte `public_names`. Si le dossier de l'entrée porte un autre mot
courant, ajoute `"generic_folder": true`. Accents et séparateurs peuvent varier en alphabet latin ; hors de lui, liste
les autres graphies dans `names`. Un refus donne le rang du mot en cause.

`public_names` libère les noms de ce projet dans ses propres questions, pour auditer son site public. Il ne libère
jamais un autre client, un secret, un chemin, une adresse interne ni un modèle. Une page à lire libère aussi les noms
que son adresse porte en mots entiers. Un client sans nom protégé est signalé en une ligne par `project-policy.sh
check`, `provider.sh show` et `doctor`. `check` dit aussi qu'un dossier n'existe pas.

## Ce qui est reconnu

| Chemin | Sort |
|---|---|
| Codex, appelé par gstack ou à la main ; autres programmes de modèles (`gemini`, `aider`, `llm`, `sgpt`, `aws bedrock-runtime` et `bedrock-agent-runtime` hors `list-*`, `get-*`, `help`…) | refusé sans accord ; `which`, `command -v`, `--version` restent libres |
| Programme de maquettes de gstack vers OpenAI | ses commandes qui appellent OpenAI sont refusées sans accord |
| graphify avec `--backend` externe ou clé visible | refusé sans accord ; `--code-only`, mise à jour et requêtes locales libres |
| Comparateur de modèles et mémoire `gbrain` de gstack | refusés sans accord |
| Adresse d'un fournisseur par `curl`, `wget`, Python ou Node en ligne | refusé sans accord ; `docs.ollama.com` et la documentation d'OpenRouter restent lisibles |
| Bibliothèque d'un fournisseur importée par du code en ligne | refusé sans accord, `python3 -c "import openai"` seul compris ; libres : `__version__`, `__file__`, `find_spec` |
| DeepSeek (`/deepseek-delegate`) | contrôlé dans le lanceur et dans le hook |
| Higgsfield, génération 21st | refusé sans accord ; coût, liste et connexion libres |

Les programmes, adresses, bibliothèques et clés connus sont dans `lib/provider/catalog.json`. Le hook ne contrôle pas
les données SEO, les contrôleurs de sites, les règles semgrep ni les mises à jour : domaine public ou téléchargement,
sans contenu de projet.

Pour graphify sans `--backend`, la présence de `AWS_PROFILE`, `AWS_REGION` ou `AWS_DEFAULT_REGION` compte comme un
appel à Bedrock. `--backend claude` reste libre. Pour DeepSeek, le projet du fichier de consigne compte. Les chemins
écrits dans la consigne ne sont pas lus, et l'exécutant peut ouvrir tout fichier que ton compte peut lire. Seul un bac
à sable du système fermerait cela.

## Le lanceur

`bash ~/.claude/lib/provider.sh` propose :

- `check <fournisseur> [--dir <dossier>] [--file <chemin>]` : répond `allowed` (code 0) ou `refused` (code 3). Le
  projet de chaque fichier compte.
- `run <fournisseur> [--dir <dossier>] [--timeout <s>] -- <commande>` : même contrôle, puis la commande sans les clés
  des autres fournisseurs, arrêtée après 600 s par défaut.
- `show [dossier]`, `list` (fournisseurs connus) et `doctor`.

`doctor` donne les noms des clés visibles, jamais leurs valeurs. Il signale aussi `gbrain` s'il est installé, ainsi que
la télémétrie et la mémoire externe de gstack si elles ne sont pas éteintes.

## Agents et sessions

Essai du 28 décembre 2026, sessions factices et faux serveur local : le hook se déclenche pour un sous-agent et garde
le projet de la session parente, même dans un worktree à lui. Parent refusé, le sous-agent l'est aussi, y compris après
un `cd` vers un projet autorisé et avec une définition d'agent en `bypassPermissions`. Parent autorisé, il passe. Les
agents cloud, une nouvelle session `claude` et les agents externes n'ont pas été essayés.

## Limites

- Un dépôt peut couper tous les hooks avec `disableAllHooks` dans son `.claude/settings.json` (vérifié le 28 décembre
  2026, version 2.1.358). `check` et `run` refusent alors, mais le hook ne tourne plus. Seul un réglage géré par
  l'administrateur de la machine ferme ce trou.
- Une commande que tu tapes avec `!` échappe au contrôle, c'est voulu.
- Au-delà de 60 dossiers distincts, un appel à un modèle ou à un connecteur est refusé. Au-delà de 6 s de contrôle,
  tout appel en cours de contrôle l'est. Une commande de plus de 200 000 caractères ou trop imbriquée l'est aussi.
- Une variable qui reçoit plus de dix valeurs littérales, puis sert, fait refuser la commande.
- Une clé présente dans l'environnement reste utilisable par tout programme lancé sans le lanceur.

Ce qui passe sans être vu, du plus ordinaire au plus rare :

- Un fournisseur appelé par un script, un Makefile, un alias ou le code du projet, y compris une bibliothèque ajoutée
  par `uv run --with`, puis utilisée dans un script.
- Une valeur calculée, lue, rangée dans un tableau ou définie ailleurs ; un `case` à l'intérieur de `$( )` ; une autre
  variable que `~` ou `$HOME` dans un chemin cité ; un joker dans un chemin écrit dans une consigne ; graphify derrière
  une fonction du shell.
- Une commande passée par `ssh`, un conteneur, un tube vers un shell, une socket, un encodage ou un mot découpé ;
  `ollama.com` sans chemin d'API, ou `openrouter.ai` sans `/api` dans du code.
- `gh copilot`, un autre programme absent du catalogue, ou un serveur MCP hors claude.ai dont le nom n'y est pas.
- Dans une question, un nom épelé ou encodé, un mot de passe court ou banal, un nom de machine, une règle de gestion
  écrite en clair, un chemin personnel encodé dans celui d'une URL publique.

Refus à tort connus et gardés :

- l'adresse d'un fournisseur dans le corps d'un `curl` vers un autre hôte, ou envoyée à `curl` par un tube ;
- un programme donné en texte à Python ou Node qui contient l'adresse d'un fournisseur ou un import de sa bibliothèque,
  même s'il ne fait que manier du texte ;
- un dossier parent de projets listés à côté d'un appel à un modèle ;
- un mot en `-cloud` sans guillemets après `ollama run`, une copie de la liste privée, une variable à plus de dix
  valeurs dans une commande sans appel.

## Raccordement et dépannage

Rien de ceci n'est en place tant que tu ne l'as pas accepté. Voici ce qui sera proposé pour `settings.json` :

```json
{"hooks": {"PreToolUse": [{"matcher": "Bash|Monitor|WebSearch|WebFetch|mcp__.*", "hooks": [
   {"type": "command", "command": "bash ~/.claude/hooks/provider-guard.sh",
    "timeout": 10, "onFailure": "block"}]}]},
 "permissions": {"deny": ["Edit(~/.claude/project-policy.json)"]}}
```

Une fois acceptée, l'inscription se commite sur `develop` en même temps que le hook, avant tout changement de branche.
Sans `"onFailure": "block"`, un hook en échec ou trop lent laisse passer l'appel. Avec, un hook cassé fait refuser les
appels qu'il surveille, dont toutes les commandes. Remets alors `hooks/provider-guard.sh` en état, ou retire son
inscription, avec `!` ou un éditeur.

## Filtrage réseau natif : essayé, non activé

Le bac à sable de Claude Code sait limiter les domaines joints par les commandes. Essai du 28 décembre 2026, dossier
personnel factice et faux serveur local : sur cette machine Ubuntu, le système interdit l'imbrication d'espaces dont il
a besoin. Toutes les commandes échouent, y compris vers un hôte admis. L'utiliser demanderait une modification du
système par l'administrateur. L'effet sur un envoi Git par SSH reste non mesuré.

## Mesures

Chiffres du 28 décembre 2026, pris avant la dernière correction :

- Second corpus aveugle : 243 appels refusés sur 250 à refuser, 250 commandes ordinaires passées sur 255.
- Temps ajouté : 4 à 5 ms pour une commande ordinaire, environ 41 ms quand un fournisseur est nommé (95e centile vers
  50 ms), environ 41 ms pour une question. Mémoire : 24 Mo.
- Rejeu local de 78 543 commandes et 294 questions de sessions passées : aucune question refusée. Ce rejeu utilise le
  même détecteur, il mesure les refus à tort et pas les oublis.
