# Mesures locales, conservation et contrôle avant commit
Il faut Git 2.31 ou plus, Python 3.9 ou plus, et gitleaks pour le contrôle avant commit.

## Premier usage
Le contrôle est actif dès la fusion : lance `project-policy.sh init` tout de suite, sinon chaque commit de ce dépôt est
refusé. Un commit avertit tant que la liste est vide, ou qu'un client n'y a aucun nom protégé.
1. `bash ~/.claude/lib/project-policy.sh init` crée la liste, vide.
2. Remplis `~/.claude/project-policy.json` à la main.
3. `bash ~/.claude/lib/project-policy.sh check` signale une liste inutilisable, un dossier absent, un client sans nom
   protégé et, sous une entrée client, les premiers dossiers dont le nom propre n'est pas protégé (aucun dépôt dedans,
   nom courant ou de technologie comme `clients/angular/`, même si un dossier plus profond porte un nom protégé ; un
   dossier ajouté plus tard n'est signalé que là, pas au commit). Ses notes sur les dossiers ne le font pas échouer.
   `check --names` affiche mots protégés, dossiers et variantes : sortie privée, à ne pas coller.
4. `bash ~/.claude/lib/measures.sh collect` fait la première lecture ; aucune lecture automatique ne démarre avant.

Un clone neuf n'a pas le contrôle : `bash ~/.claude/lib/gitflow.sh install-hook` écrit et active les hooks sans toucher
aux branches. D'ici là, chaque session le dit, sauf avec `gitflow.protect false`.

## La liste privée des projets
Le fichier, `~/.claude/project-policy.json`, est à toi seul (droits 600), hors de tout dépôt Git :
```json
{"version": 1, "projects": [{"path": "~/chemin/du/projet", "class": "personal"},
  {"path": "~/chemin/des/clients", "class": "client", "names": ["Nom du client"]}]}
```
`path` est absolu ou commence par `~/`. `class` vaut `personal` ou `client`. Une entrée `personal` couvre exactement son
dépôt, une entrée `client` aussi ce qui se trouve en dessous. Un projet absent de la liste est traité comme un client ;
une liste absente ou mal formée donne ce traitement à tous. `project-policy.sh class [dossier]` donne la classe.

### Les noms protégés
Déclare dans `names` chaque nom et chaque alias (trois caractères au moins), y compris pour un projet `personal`. Sans
que tu les déclares, sont aussi trouvés : majuscules, accents, signes entre les mots, « et », `and` ou `&`, et le nom
sans sa forme juridique quand il reste deux vrais mots, dont un qui n'est pas de tous les jours. Trois initiales ou plus
déclarées avec leurs points (`A.B.C.`) sont aussi trouvées avec des points, des tirets ou des espaces, et collées en
capitales ; deux initiales, et celles liées par `&`, ne le sont que telles quelles. Un « et » ou un « and » collé est vu
quand chaque partie a deux caractères et l'une trois. Les limites sont dans [PROVIDERS.md](PROVIDERS.md). Rien d'autre
n'est deviné : `check` compte, par entrée client, les variantes que rien ne protège, `check --names` les liste (celles
que le texte de ce dépôt contient déjà sont mises à part), et tu ajoutes à `names` celles que les gens écrivent.
Avec `"names": ["SARL Boulangerie Marchetti", "Marchetti"]`, « Boulangerie Marchetti » est trouvé (forme juridique
retirée) et « Marchetti » parce qu'il est déclaré. Avec `"names": ["Cabinet Verdier & Associés"]`, les variantes
`Verdier Associés`, `Cabinet Verdier` et `Verdier` ne sont pas protégées avant leur ajout. `check --names` ne propose
que les variantes qu'aucune ligne suivie de ce dépôt ne contient : ces trois-là, écrites dans ses tests et ses pages,
sont listées à part avec leur nombre de lignes. Ces noms sont inventés.
Pour un client, chaque dossier depuis celui de l'entrée jusqu'à un dépôt (deux niveaux au plus) protège aussi son nom :
avec `clients/acmecorp/website`, `acmecorp` est protégé. Les noms courants (`web`, `app`, `clients`), de technologie
(`wordpress`, `nextjs`), de moins de trois caractères ou sans lettre sont laissés de côté. `"generic_folder": true`
écarte tous les noms de dossier de l'entrée : ses noms sont alors ceux de `names`. Si un mot ordinaire reste protégé,
donne à chaque dépôt qui le porte, ou rangé sous lui, sa propre entrée `client` ainsi réglée. `public_names` autorise
les noms du client dans ses propres requêtes web filtrées, sans effet sur le contrôle avant commit.
## Les mesures
L'extraction et le calcul se vérifient sans donnée privée : `lib/tests/fixtures/measures-reference/README.md`.

| Commande | Ce qu'elle fait |
|---|---|
| `collect` | lit les transcripts nouveaux ou modifiés |
| `status` | état de la dernière lecture et de la suivante |
| `report` | les indicateurs : `--since AAAA-MM-JJ`, `--json`, `--share`, `--by model\|agent\|skill\|effort` |
| `overdue` | les transcripts plus vieux que la durée voulue. `--days N`, `--paths` |
| `purge` | les mesures de plus de 12 mois ou au-delà de 800 Mo. Seul `--apply` les enlève |

`status` montre la dernière lecture (date, résultat, durée, temps CPU, mémoire du plus gros processus, fichiers lus,
taille), la prochaine lecture automatique, la dernière erreur et le nombre de transcripts en retard. Aucun chemin ni nom
de projet. `unfinished` : lecture en cours ou arrêtée. `--share` ne garde que les sessions passées entièrement dans des
projets personnels (avec `--json`, il échoue pendant une lecture) ; `overdue --paths` montre des noms de projets.
`purge` compte les lignes de plus de 12 mois, nomme les mois retirés pour la taille et cède la place à une lecture.

### Lecture automatique et bannière
Après une première `collect` à la main, l'ouverture d'une session relance la lecture en arrière-plan, au plus une fois
par 12 heures, même après un échec ; dossier non inscriptible : rien n'est lancé, les rappels reviennent. La bannière
signale une fois un transcript en retard, dès 8 jours pleins (`overdue` et `status` le disent dès 7), et des lectures
sans succès depuis 2 jours, une fois par jour au plus ; une session SDK n'affiche rien. Coût à l'ouverture (2 000
transcripts factices, 28 décembre 2026) : +14 à +29 ms sur la médiane, deux lignes au plus. `TERM`, la fermeture du
terminal (hors lecture automatique) et la limite de 30 minutes arrêtent la lecture sans fichier à moitié enregistré.
Après un `KILL`, ses processus s'arrêtent vite et `status` dit `unfinished`. Un échec n'écrit que son type.

### Ce qui est gardé
Des compteurs, des durées, des dates, des modèles, la version du programme, les phases du routeur, le premier mot d'une
commande quand il est dans une liste publique fixe, et les noms d'agents, de skills et d'outils intégrés ou publiés par
cette configuration ; tout autre nom devient `autre`. Un projet client ou non déclaré reçoit un identifiant tiré au
hasard, lié au dossier dans `projects.json` seulement ; reclassé, il en change à la lecture suivante. La base garde des
empreintes salées des identifiants, des chemins lus et des résultats d'outils. Les requêtes d'un dossier dont le chemin
contient `/tmp` ou `/.cache/` ne comptent pas dans les indicateurs.
Le dossier `~/.local/share/claude-measures` contient `measures.sqlite`, `salt`, `projects.json`, `lock`, `last-auto`,
`auto-launched`, `last-read.json`, `last-error`, `late-known`, `stale-said` et `unread-since`. Il est à toi seul (droits
700) et hors de tout dépôt Git, sans quoi aucune lecture automatique. Une base d'une autre version n'est ni lue ni
modifiée. Les prix viennent de `lib/measures/prices.json`, daté ; un modèle absent est signalé et laissé hors des coûts,
un appel d'Advisor a le prix du modèle qui a servi.

## Le contrôle avant commit
Il n'agit que dans un dépôt qui suit `.commit-check.json`. Le hook des autres dépôts et celui de la machine ne changent
pas, par choix. La règle des clés Anthropic n'agit donc qu'ici : ailleurs c'est gitleaks qui protège, et la version
installée sur la machine au 29 décembre 2026 ne connaît pas ces clés. Un fichier renommé est jugé nom et contenu.

| Règle | Effet |
|---|---|
| secrets, par gitleaks, obligatoire ici | refus |
| `transcript-record`, `transcript-path`, `pasted-conversation`, `session-id`, `agent-id`, `known-session` | refus |
| `private-name`, `email`, `phone`, `iban`, `url-credentials`, `anthropic-key`, `data-file` | refus |
| `home-path`, `clock-time` | refus ; simple avertissement sous `.claude/` et dans les tests |
| `binary-text-lines-only` : fichier binaire pour git avec des octets NUL | avertissement |

Sous `.claude/` veut dire le dossier à la racine du dépôt. Un fichier est un test quand il est dans un dossier `test` ou
`tests`, ou que son nom finit par `.test.<ext>`, `_test.<ext>` ou `-test.<ext>`.

### Formes reconnues
Ce sont les formes refusées, et les seules que cette page promet. Les marques : `N` un chiffre (après un `0`, un `33` ou
un `+`, le premier vaut 1 à 9), `X` une majuscule, `x` une minuscule, `KK` la clé d'un IBAN (mod 97) ; `AAAA` l'année
(de 2000 à 2099), `MM`, `JJ`, `hh`, `mm`, `ss` le mois, le jour, l'heure, les minutes, les secondes sur deux chiffres,
`J`, `M`, `H` le jour, le mois, l'heure sur un chiffre (`hhhmm` se lit `hh`, la lettre h, `mm` ; dans `MM/JJ/AAAA` le
jour vaut 13 à 31) ; `<16h>` seize chiffres hexadécimaux, `<uuid>` un UUID, `<secondes>` des secondes depuis 1970
(1500000000 à 2100000000), `<clé>` 20 caractères de clé au moins ; `<=>` le signe égal et `<:>` le deux-points, écrits
ainsi pour que cette page passe. Les autres `<...>` sont des mots de ton choix ; `<client>` et `<mot>` (ou `<Client>` et
`<Mot>`) sont les deux mots d'un même nom déclaré. Les mois reconnus, à la place des deux marques :
- `<mois>` : `janvier`, `février`, `fevrier`, `mars`, `avril`, `mai`, `juin`, `juillet`, `août`, `aout`, `septembre`,
  `octobre`, `novembre`, `décembre`, `decembre`, `january`, `february`, `march`, `april`, `may`, `june`, `july`,
  `august`, `september`, `october`, `november`, `december`
- `<abr>` : `jan`, `feb`, `mar`, `apr`, `may`, `jun`, `jul`, `aug`, `sep`, `sept`, `oct`, `nov`, `dec`, `janv`, `févr`,
  `fevr`, `avr`, `juil`, `juill`, `déc`

| Règle | Notations |
|---|---|
| `transcript-record` | `{"parentUuid"<:> 1, "isSidechain"<:> 1}` `{"requestRef"<:> 1, "requestId"<:> 1}` |
| `transcript-record` | `{"promptId"<:> 1, "gitBranch"<:> 1}` `{"attributionSkill"<:> 1, "sessionId"<:> 1}` |
| `transcript-record` | `{"logicalParentUuid"<:> 1, "parentUuid"<:> 1}` `{"leafUuid"<:> 1}` `{"toolUseResult"<:> 1}` |
| `transcript-record` | `{"type"<:> "user", "message"<:> {"role"<:> "user"}}` `{\"leafUuid\"<:> 1}` |
| `transcript-record` | `{"type"<:> "assistant", "message"<:> {"role"<:> "assistant"}}` |
| `transcript-path` | `.claude/projects/-<nom>` `~/.claude/projects/-<nom>` |
| `pasted-conversation` | `<system-reminder id<=>…>` `<pasted_content id<=>…>` `<task-notification from<=>…>` |
| `pasted-conversation` | `<cross-session-message from<=>…>` `<agent-message from<=>…>` `<teammate-message id<=>…>` |
| `pasted-conversation` | `<channel id<=>…>` `&lt;system-reminder id<=>…>` |
| `session-id` | `session <uuid>` `session_id: <uuid>` `transcript <uuid>` `--resume <uuid>` `<uuid>.jsonl` |
| `session-id` | `<uuid> session` `<uuid> transcript` `<uuid> resume` |
| `known-session` | `<uuid>` |
| `agent-id` | `agent-a<16h>` `a<16h>` |
| `private-name` | `<client> <mot>` `<client>-<mot>` `<client>_<mot>` `<client>.<mot>` `<client><mot>` |
| `private-name` | `<Client> <Mot>` `<Client><Mot>Suite` `<client> & <mot>` `<client> et <mot>` `<client> and <mot>` |
| `email` | `<nom>@<domaine>.<ext>` `<nom>.<nom>@<domaine>.<ext>` `é<nom>@<domaine>.<ext>` `<nom>%40<domaine>.<ext>` |
| `email` | `<nom>\u0040<domaine>.<ext>` |
| `url-credentials` | `https://<nom>:<secret>@<hôte>` `postgres://<nom>:<secret>@<hôte>` `redis://:<secret>@<hôte>` |
| `anthropic-key` | `sk-ant-<clé>` `sk-ant-api03-<clé>` `\nsk-ant-<clé>` `%3Dsk-ant-<clé>` |
| `phone` | `0N NN NN NN NN` `0N.NN.NN.NN.NN` `0N-NN-NN-NN-NN` `0N/NN/NN/NN/NN` `0N–NN–NN–NN–NN` `06NNNNNNNN` |
| `phone` | `07NNNNNNNN` `06NN NNN NNN` `07NN-NNN-NNN` `Tél.0N NN NN NN NN` `sms-06NNNNNNNN` `+33 N NN NN NN NN` |
| `phone` | `+33-N-NN-NN-NN-NN` `+33.N.NN.NN.NN.NN` `+33NNNNNNNNN` `0033 N NN NN NN NN` `0033NNNNNNNNN` |
| `phone` | `(+33) N NN NN NN NN` `(0033) N NN NN NN NN` `+33 (0)N NN NN NN NN` `336NNNNNNNN` `;336NNNNNNNN;` |
| `phone` | `"336NNNNNNNN"` `+44 NN NNNN NNNN` `+44-NN-NNNN-NNNN` `(+44) NN NNNN NNNN` `+44 (0)NN NNNN NNNN` |
| `iban` | `XXKKNNNNNNNNNNNNNNNNNNNNNNN` `XXKK NNNN NNNN NNNN NNNN NNNN NNN` `ibanXXKKNNNNNNNNNNNNNNNNN` |
| `iban` | `XXKK-NNNN-NNNN-NNNN-NNNN-NNNN-NNN` `xxKKNNNNNNNNNNNNNNNNNNNN` |
| `data-file` | `<nom>.sqlite` `<nom>.sqlite3` `<nom>.db` `<nom>.jsonl` `<nom>.jsonl.gz` `<nom>.csv.gz` |
| `home-path` | `/home/<nom>` `/Users/<nom>` `file:///home/<nom>` `HOME=/home/<nom>` `"/Users/<nom>/x"` |
| `clock-time` | `AAAA-MM-JJThh:mm` `AAAA-MM-JJ_hh:mm` `AAAA-MM-JJ hh:mm` `AAAA-MM-JJ,hh:mm` `AAAA-MM-JJ, hh:mm` |
| `clock-time` | `AAAA-MM-JJ à hh:mm` `AAAA-MM-JJ at hh:mm` `AAAA-MM-JJ, à hh:mm` `AAAA-MM-JJ à hhhmm` |
| `clock-time` | `AAAA-MM-JJ hh h mm` `AAAA-MM-JJ à hhh` `AAAA-MM-JJ, à hh h` `JJ/MM/AAAA at Hh` `JJ/MM/AAAA hh:mm` |
| `clock-time` | `J/M/AAAA hh:mm` `JJ/MM/AAAA, hh:mm` `JJ.MM.AAAA hh:mm` `JJ/MM/AAAA à hhhmm` `JJ <mois> AAAA hh:mm` |
| `clock-time` | `1er <mois> AAAA à hh:mm` `JJ <mois> AAAA at hh:mm` `JJ <abr> AAAA hh:mm` `JJ <abr>. AAAA hh:mm` |
| `clock-time` | `<abr> JJ, AAAA hh:mm` `<abr>. JJ, AAAA hh:mm` `<mois> JJ, AAAA hh:mm` `<mois> JJ AAAA at hh:mm` |
| `clock-time` | `<mois> JJst, AAAA hh:mm` `<mois> JJnd AAAA hh:mm` `<mois> JJrd AAAA hh:mm` `<mois> JJth AAAA hh:mm` |
| `clock-time` | `AAAA/MM/JJ hh:mm:ss` `MM/JJ/AAAA, H:mm:ss PM` `MM/JJ/AAAA hh:mm` `JJ/<abr>/AAAA:hh:mm:ss` |
| `clock-time` | `<mois> JJ hh:mm` `<abr> JJ hh:mm` `<abr> JJ hh:mm:ss` `<abr>  J hh:mm` `Mon <abr> JJ hh:mm:ss AAAA` |
| `clock-time` | `ts=<secondes>` `time=<secondes>` `timestamp=<secondes>` `since=<secondes>` `until=<secondes>` |
| `clock-time` | `end=<secondes>` `start=<secondes>` `started=<secondes>` `ended=<secondes>` `at=<secondes>` |
| `clock-time` | `atime=<secondes>` `ctime=<secondes>` `mtime=<secondes>` `seen=<secondes>` `date=<secondes>` |
| `clock-time` | `created=<secondes>` `updated=<secondes>` `modified=<secondes>` `expires=<secondes>` `exp=<secondes>` |
| `clock-time` | `iat=<secondes>` `"startedAt": <secondes>` `last_seen: <secondes>` `ts=<secondes>.5` |

### Ce qui passe, et comment les fichiers sont lus
Un avertissement n'arrête pas un commit. Un refus donne fichier, ligne et règle, jamais la valeur, même en chemin.
- Un hôte réservé entier excuse une adresse ou un mot de passe : `localhost`, `localhost.localdomain`, `127.x.x.x`,
  `example.com`, `example.org`, `example.net` et leurs sous-domaines, un nom en `.test`, `.example`, `.invalid` ou
  `.localhost`. Sont aussi excusés comme adresses : `git@`, `noreply@`, `no-reply@`, `…@users.noreply.…`, `.local`,
  `.tld`, les unités systemd (`.service`, `.timer`, `.socket`, `.mount`, `.target`, `.path`, `.slice`, `.scope`) et les
  images à l'échelle (`bg@2x.png`).
- Seul passe un mot de passe qui est en entier un masque (`*`, `x`, `•`, `…`), une variable (`$VAR`, `${…}`), `<…>`,
  `USER`, `PASSWORD`, `PASS` ou `HOST`. Une adresse mail comme nom d'utilisateur reste refusée, et une variable comme
  nom d'utilisateur n'excuse rien. Un guillemet suivi d'une virgule ou de deux-points termine l'adresse.
- Dossier personnel : le tien est reconnu n'importe où dans un chemin (sous `.claude/` et dans les tests, il avertit
  seulement) ; passent `user`, `username`, `you`, `me`, `runner`, `node`, `ubuntu`, `vscode`, `app`, `circleci`,
  `Shared`, `settings`, `linuxbrew`, `<…>`, `$USER`, `…`, `*`.
- Une clé Anthropic qui n'est, après son type (`api03-`), qu'un seul caractère répété est un exemple et passe.
- Les numéros réservés à la fiction passent : `01 99 00`, `02 61 91`, `03 53 01`, `04 65 71`, `05 36 49`, `06 39 98`
  suivis de quatre chiffres, et `+1` suivi de `555-01XX`. Un MD5 n'est pas un IBAN, ni un IBAN compact pris dans du
  base64 (`=` après, ou une minuscule du côté d'un `+`, d'un `/` ou d'une suite de plus de 40 caractères). Un
  identifiant fait d'un seul chiffre répété n'est pas une session.
- `_` sépare les identifiants et les adresses, et dans un nom de fichier les groupes d'un numéro ou d'un IBAN. Le nom
  d'un fichier ajouté est jugé aussi ; les sous-modules et les espaces insécables (lus comme des espaces) aussi.
- `known-session` : le transcript existe sous `~/.claude/projects/*/`, ou la base des mesures connaît son empreinte.
  Aucun transcript n'est ouvert ; une source illisible ne refuse rien. Une liste inutilisable, elle, refuse le commit.
- Les fichiers binaires pour git sont lus, sauf images, PDF et polices ; avec des octets NUL, les lignes non textuelles
  le sont par suites imprimables de 16 caractères au moins. SQLite est aussi reconnu à son en-tête.
- Coût par commit : +58 ms en médiane (157 ms contre 99 avec le hook simple), 95e centile 188 ms contre 113. Mesuré le
  29 décembre 2026, 40 commits de chaque, machine chargée. Mémoire : 20 Mo, ou 110 à 320 Mo pour un fichier de 20 Mo.

### Autoriser une ligne légitime
L'accord vient de toi. Puis une entrée s'ajoute à la liste `allow` de `.commit-check.json` : `rule`, `path`, `key` et
`why` (obligatoire). `bash ~/.claude/lib/commit-check.sh key <fichier>:<ligne>` donne la clé ; pour un fichier de
données, `key` vaut `file`. Un refus qui vient du nom (nom protégé, adresse, identifiant, numéro, IBAN, session, clé) ne
se déroge jamais : renomme le fichier. L'entrée se commite seule, sur une branche de travail (`develop` refuse les
commits directs), avant la ligne qu'elle autorise ; le hook l'annonce (`NEW EXEMPTION`). Elle vaut pour cette règle et
ce texte de ligne dans ce fichier. Pour `transcript-record`, passent aussi, dans le même bloc de lignes ajoutées, les
lignes qui n'apportent aucune clé d'enregistrement nouvelle, sauf une ligne de conversation entière (`type` et `role`).
`git log -p -- .commit-check.json` en donne la trace. Un fichier mal formé se répare en commitant seul un fichier
valide.

### Arrêter le contrôle
Sur une branche de travail, commite la seule suppression de `.commit-check.json` : ce commit ne demande ni liste, ni
fichier lisible, ni outil, et il s'annonce. Puis, second commit : `bash lib/gitflow.sh emit-hook pre-commit . >
.githooks/pre-commit`. Avec un `core.hooksPath` absolu, les hooks suivent la branche du dossier principal : avant de
fusionner une branche qui change `.githooks/`, n'ouvre pas de session dans son worktree et relis `git diff .githooks`.

## Limites
### Conservation des transcripts
Le réglage natif est de 7 jours partout : une cible, **pas une garantie de suppression**. Aucun de ces outils ne
supprime un transcript. Observé le 28 décembre 2026 sur des sessions factices (2.1.358, un essai par cas) : la purge
part 10 minutes environ après l'ouverture d'une session interactive, jamais sans elle, avec sa durée pour toute la
machine ; une session longue active garde les rapports d'agents plus anciens ; une session réelle a dépassé la durée
sans explication.
`overdue` juge à la date de modification, qui peut cacher des échanges plus anciens.

### Ce que le contrôle ne voit pas
Une forme hors du tableau des formes reconnues n'est pas vue : le contrôle aide la relecture, il ne la remplace pas.

| Forme | Ce qu'elle montrerait | Gravité |
|---|---|---|
| conversation recopiée en Python, JavaScript ou YAML, ou sans ses balises | une conversation privée | haute |
| secret que gitleaks ne voit pas : mot de passe dans du code, `Bearer`, `curl -u` | un accès | haute |
| clé OpenAI de projet longue (164 vus), même après `OPENAI_API_KEY=` (gitleaks, comme avant) | un accès | haute |
| clé OpenAI de projet courte sans nom de clé ou jeton devant ; clé Anthropic d'ailleurs ou coupée | un accès | haute |
| mot de passe en paramètre d'adresse, ou contenant `/` devant un hôte sans point | un accès | haute |
| client ou projet absent de la liste, information confidentielle en langage courant | un client | haute |
| alias que personne n'a déclaré, nom écrit en partie ou abrégé autrement | un client | haute |
| nom déclaré collé à un mot ou un nombre sans majuscule entre (`acmecorpsite`, `acmecorp2026`) | un client | haute |
| branche partie avant le contrôle | tout ce qui précède | haute |
| mot de passe coupé par `",` ; premier commit d'une branche orpheline, sans gitleaks | un accès | moyenne |
| nom avec des accents encodés (`\u00e9`, `%C3%A9`) ou coupé sur deux lignes | un client | moyenne |
| nom de personne, adresse postale | une personne | moyenne |
| collé à un `\n` écrit : numéro, IBAN, certaines dates, dossier d'autrui, client en minuscules | un tiers | moyenne |
| IBAN groupé autrement que ci-dessus, ou compact collé à `/` ou `+` avec une minuscule | un compte | moyenne |
| `(0)6 12 34 …` sans indicatif, `+33 6NN NNN NNN`, fixe collé, étranger sans `+` | un numéro | moyenne |
| `336…` entouré d'espaces (tableau Markdown) | un numéro | moyenne |
| dossier d'autrui après `>` ; tout dossier personnel encodé en nom de dossier (`-home-<nom>-…`) | un compte | moyenne |
| enregistrement coupé avant son `role`, ou avec une seule autre clé d'enregistrement | une conversation | moyenne |
| ligne voisine d'un enregistrement dérogé, sans clé nouvelle | une conversation | moyenne |
| UTF-16, Latin-1, texte d'un PDF, messages de commit, nom de branche, contenu publié | tout ce qui précède | moyenne |
| `cherry-pick`, `rebase`, `--no-verify`, texte écrit en résolvant un conflit | tout ce qui précède | moyenne |
| numéro collé précédé d'un chiffre puis d'un point ou d'un tiret, en `0` après une année | un numéro | faible |
| identifiant d'agent court, UUID inconnu de cette machine, chemin d'une image en cache | une session | faible |
| mot de session loin de son identifiant ou sur une autre ligne | une session | faible |
| `fév.`, date après `_`, date à tirets hors ISO, autre ordre des mots | un moment | faible |
| heure sans minutes sans `à` ni `at`, heure écrite `10-30`, secondes sans clé, millisecondes | un moment | faible |
| suite de moins de 16 caractères dans un fichier à octets NUL | tout ce qui précède | faible |

À l'inverse, une ligne d'entrée écrite à la main pour `claude -p --input-format stream-json` est refusée comme un
enregistrement, et un mot qui contient `sk-ant-` suivi de 20 caractères de clé est refusé comme une clé.
Avant de fusionner une branche partie avant le contrôle, `bash ~/.claude/lib/commit-check.sh range develop..<branche>`
compte, par règle et dossier, les commits arrêtés ou avertis, sans dérogations ni gitleaks. Sur les 340 derniers commits
de `develop` (hors fusions), sans liste de clients : 7 arrêtés, 26 avertis.

Les dérogations ne prouvent pas ton accord : un agent travaille sous ton compte et peut en commiter une ; l'outil la
rend visible sans prouver qui l'a donnée. Évolution possible, **pas construite** : n'accepter qu'une dérogation signée
par une clé dont toi seul détiens le secret, ou validée sur le serveur Git par une relecture que l'agent ne peut faire.
