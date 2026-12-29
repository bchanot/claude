# Mesures locales, conservation et contrôle avant commit
Il faut Git 2.31 ou plus, Python 3.9 ou plus, et gitleaks pour le contrôle avant commit.

## Premier usage
Le contrôle est actif dès la fusion : lance `project-policy.sh init` tout de suite, sinon chaque commit de ce dépôt est refusé. Tant que la liste n'a aucune entrée,
chaque commit rappelle qu'elle est vide ; dès la première entrée, ce rappel s'arrête.
1. `bash ~/.claude/lib/project-policy.sh init` crée la liste, vide.
2. Remplis `~/.claude/project-policy.json` à la main.
3. `bash ~/.claude/lib/project-policy.sh check` signale une liste inutilisable, un dossier absent, un client sans nom protégé et, sous une entrée client, les premiers
   dossiers dont le nom propre n'est pas protégé : aucun dépôt dedans, ou un nom courant ou de technologie (`clients/angular/`, `clients/2026/`), même si un dossier plus
   profond porte un nom protégé (un dossier ajouté plus tard n'est signalé que là, pas au commit). Sous une entrée dont le dossier porte un nom protégé, il note ceux
   que seul ce nom couvre ; sinon les dossiers à nom courant sont notés à part. Ces deux notes ne font pas échouer la commande. `check --names` affiche mots protégés et
   dossiers : sortie privée, comme `overdue --paths`, à ne pas coller.
4. `bash ~/.claude/lib/measures.sh collect` fait la première lecture ; aucune lecture automatique ne démarre avant.

Un clone neuf n'a pas le contrôle : lance `bash ~/.claude/lib/gitflow.sh install-hook`, qui écrit et active les hooks sans toucher aux branches. D'ici là, chaque
session le dit, sauf avec `gitflow.protect false`.

## La liste privée des projets
Le fichier est à toi seul (droits 600), hors de tout dépôt Git.

```json
{"version": 1, "projects": [
  {"path": "~/chemin/du/projet", "class": "personal"},
  {"path": "~/chemin/des/clients", "class": "client", "names": ["Nom du client"]}
]}
```

- `path` est absolu ou commence par `~/`. `class` vaut `personal` ou `client`. Une entrée `personal` couvre exactement son dépôt, une entrée `client` aussi ce qui se
  trouve en dessous.
- Un projet absent de la liste est traité comme un client ; une liste absente ou mal formée donne ce traitement à tous. Les noms de `names` (trois caractères au
  moins) sont protégés, ceux d'un projet `personal` compris.
- Un nom de `names` l'est aussi en forme courte : forme juridique retirée en tête et en fin, métier et article retirés en tête (« SCI Les Trois Chênes » protège
  « Trois Chênes »), s'il reste deux mots au moins qui ne sont pas tous courants. S'il n'en reste qu'un, `check` compte les noms trouvés en entier seulement : ajoute la
  forme que tu emploies. Une forme courte qui est aussi une expression ordinaire s'excuse ligne par ligne.
- Pour un client, chaque dossier depuis celui de l'entrée jusqu'à un dépôt (deux niveaux au plus) protège aussi son nom : avec `clients/acmecorp/website`, `acmecorp`
  est protégé. Les noms courants (`web`, `app`, `clients`), de technologie (`wordpress`, `nextjs`), de moins de trois caractères ou sans lettre sont laissés de côté.
- `"generic_folder": true` écarte tous les noms de dossier de l'entrée : ses noms sont alors ceux de `names`. Si un mot ordinaire reste protégé, donne à chaque dépôt
  qui le porte, ou rangé sous lui, sa propre entrée `client` ainsi réglée.
- `public_names` autorise les noms du client dans ses propres requêtes web filtrées, sans effet sur le contrôle avant commit. `project-policy.sh class [dossier]`
  donne la classe d'un projet.

## Les mesures
L'extraction et le calcul se vérifient sans donnée privée : `lib/tests/fixtures/measures-reference/README.md`.

| Commande | Ce qu'elle fait |
|---|---|
| `collect` | lit les transcripts nouveaux ou modifiés |
| `status` | état de la dernière lecture et de la suivante |
| `report` | les indicateurs. `--since AAAA-MM-JJ`, `--json` |
| `report --by model\|agent\|skill\|effort` | requêtes, coût, part, tokens de sortie et de réflexion |
| `report --share` | seulement les sessions passées entièrement dans des projets personnels |
| `overdue` | les transcripts plus vieux que la durée voulue. `--days N`, `--paths` |
| `purge` | les mesures de plus de 12 mois ou au-delà de 800 Mo. Seul `--apply` les enlève |

`status` montre la dernière lecture (date, résultat, durée, temps CPU, mémoire du plus gros processus, fichiers lus, taille), la prochaine lecture automatique, la
dernière erreur et le nombre de transcripts en retard. Aucun chemin ni nom de projet. `unfinished` signifie : lecture en cours ou arrêtée brutalement. `report --share`
suit la liste du jour ; avec `--json`, pendant une lecture, il échoue sur la sortie d'erreur. `overdue --paths` affiche des chemins, donc des noms de projets : ne le
colle pas dans un texte partagé. Rien n'est purgé tout seul ; `purge` compte les lignes de plus de 12 mois, nomme les mois retirés pour la taille et cède la place à une
lecture en cours.

### Lecture automatique et bannière
Après une première `collect` lancée à la main, l'ouverture d'une session relance la lecture en arrière-plan, au plus une fois par 12 heures, même si la lecture échoue,
meurt au départ ou ne trouve rien ; si rien ne peut être écrit dans le dossier, rien n'est lancé. La bannière signale un transcript en retard une seule fois, dès 8
jours pleins (un jour de marge pour la purge native), quand `overdue` et `status` disent tout dès 7. Des lectures sans succès depuis 2 jours sont signalées une fois par
jour au plus ; une machine au repos ne signale rien. Si le dossier privé ne peut pas être écrit, ces lignes reviennent à chaque ouverture. Une session SDK n'affiche et
ne marque rien. Coût à l'ouverture, avec 2 000 transcripts factices, le 28 décembre 2026 : +14 à +29 ms sur la médiane, deux lignes au plus. `TERM`, la fermeture du
terminal (hors lecture automatique) et la limite de 30 minutes arrêtent la lecture sans fichier à moitié enregistré ; la suivante reprend le reste. Après un `KILL`,
ses processus s'arrêtent en quelques secondes et `status` affiche `unfinished`. Une lecture qui échoue n'écrit que le type de l'erreur.

### Ce qui est gardé
Des compteurs, des durées, des dates, des modèles, et les noms d'agents, de skills et d'outils intégrés ou publiés par cette configuration (fichiers suivis ou
vendorisés). Tout autre nom devient `autre`. Un projet client ou non déclaré reçoit un identifiant tiré au hasard, dont le lien avec le dossier reste dans
`projects.json`. Un projet reclassé change d'identifiant à la lecture suivante. La base garde aussi des empreintes salées des identifiants, des chemins lus et des
résultats d'outils : sans le sel, rangé à côté, elles ne se relisent pas. Les requêtes d'un dossier dont le chemin contient `/tmp` ou `/.cache/` ne comptent pas dans
les indicateurs.
Le dossier `~/.local/share/claude-measures` contient `measures.sqlite`, `salt`, `projects.json`, `lock`, `last-auto`, `auto-launched`, `last-read.json`, `last-error`,
`late-known`, `stale-said` et `unread-since`. Il est à toi seul (droits 700) et refusé à l'intérieur d'un dépôt Git. La lecture automatique ne démarre qu'à ces deux
conditions. La base porte un numéro de version : une autre version n'est ni lue ni modifiée, et le message dit quoi faire. Les prix viennent de
`lib/measures/prices.json`, daté. Un modèle absent de la table est signalé et laissé hors des coûts ; un appel d'Advisor a le prix du modèle qui a servi.

## Le contrôle avant commit
Il n'agit que dans un dépôt qui suit `.commit-check.json`. Le hook des autres dépôts et celui de la machine ne changent pas, par choix. Un fichier renommé est jugé
comme un nouveau, nom et contenu.

| Règle | Ce qui est reconnu | Effet |
|---|---|---|
| secrets | gitleaks, obligatoire ici | refus |
| `transcript-record` | deux clés d'enregistrement différentes (dont `requestRef` et `requestId`), `leafUuid` ou `toolUseResult` seule, ou sur une ligne, même coupée, `type` valant `user` ou `assistant`, un objet `message` et son `role` | refus |
| `transcript-path`, `pasted-conversation` | chemin réel des transcripts, balise de conversation avec `id` ou `from` | refus |
| `session-id`, `agent-id` | identifiant de session (mot avant ou après lui) ou d'agent | refus |
| `private-name` | noms protégés et formes courtes, avec ou sans accents, aussi dans un mot en camelCase | refus |
| `email`, `phone` | adresse réelle (`%40` et `\u0040` lus comme `@`, accents avant et après), numéro | refus |
| `known-session` | un UUID seul qui est une session de cette machine | refus |
| `iban` | compact, espacé ou à tirets, majuscules ou non, avec sa clé (mod 97) ; un MD5 n'en est pas un | refus |
| `url-credentials` | mot de passe dans une adresse, même sans nom d'utilisateur, hors masque ou substitut | refus |
| `data-file` | `.sqlite`, `.db`, `.sqlite3`, `.jsonl`, `.csv.gz`, `.jsonl.gz` par le nom, SQLite aussi par l'en-tête | refus |
| `home-path`, `clock-time` | dossier personnel de quiconque ; date et heure dans les formes listées ci-dessous ; secondes depuis 1970 sous une clé qui dit un moment (`ts`, `end`, `since`, `started_at`) | avertissement dans `.claude/` et les tests, refus ailleurs |
| `binary-text-lines-only` | fichier binaire pour git qui contient des octets NUL | avertissement |

Les dates avec heure reconnues (`hh`, `mm`, `ss` tiennent la place des chiffres, sinon le contrôle refuserait cette page) :

| Forme | Exemple |
|---|---|
| ISO | `2026-12-28Thh:mm`, avec `T`, `_`, une espace ou une virgule |
| jour d'abord | `28/12/2026 hh:mm`, `28.12.2026 hh:mm` |
| mois en lettres ou abrégé, français ou anglais | `1er janvier 2027 à hh:mm`, `28 December 2026 hh:mm`, `3 juill. 2026 hh:mm` |
| mois d'abord | `December 28, 2026 at hh:mm`, `Dec 28th 2026 hh:mm` |
| barres, année d'abord (journal d'erreurs de nginx) | `2026/12/28 hh:mm:ss` |
| barres, mois d'abord, jour au-delà de 12 | `12/28/2026, h:mm:ss PM` (`AM`/`PM` non exigé) |
| journal d'accès d'Apache et nginx | `28/Dec/2026:hh:mm:ss` |
| syslog, `ls -l`, Git, `ctime` | `Dec 28 hh:mm`, `Dec 28 hh:mm:ss`, `Mon Dec 28 hh:mm:ss 2026` |

Dans les six premières formes, date et heure sont séparées par une espace, une virgule, `à` ou `at` ; l'heure s'écrit `hh:mm` ou avec `h` et des minutes (après `T` et
`_` : `hh:mm` seul). Une heure sans minutes (`3h`) ne compte qu'après `à` ou `at`.

- Un avertissement n'arrête pas un commit. Un refus donne fichier, ligne et règle, jamais la valeur, même en chemin.
- Un hôte réservé entier (`localhost`, `localhost.localdomain`, `.test`, `example.com` et ses sous-domaines) excuse une adresse ou un mot de passe. Un autre nom qui le
  contient ne compte pas. Sont aussi excusés comme adresses : `git@`, `noreply@`, `…@users.noreply.github.com`, `.local`, `.tld`, les unités systemd et les images à
  l'échelle (`bg@2x.png`).
- Seul passe un mot de passe qui est en entier un masque (`*`, `x`, `•`, `…`), une variable (`$VAR`, `${…}`), `<…>`, `USER`, `PASSWORD`, `PASS` ou `HOST`. Une adresse
  mail donnée comme nom d'utilisateur reste refusée. Une variable comme nom d'utilisateur n'excuse rien. Un guillemet suivi d'une virgule ou de deux-points termine
  l'adresse.
- Dossier personnel : `/home/<nom>`, `/Users/<nom>` en tête d'un chemin, le tien partout. Passent `user`, `username`, `you`, `me`, `runner`, `node`, `ubuntu`,
  `vscode`, `app`, `circleci`, `Shared`, `settings`, `linuxbrew`, `<…>`, `$USER`, `…`, `*`.
- `_` sépare les identifiants et les adresses, et dans un nom de fichier les groupes d'un numéro ou d'un IBAN. Le nom d'un fichier ajouté est jugé aussi. Les
  sous-modules ne sont jamais ignorés.
- Numéros : français en `0`, `+33`, `0033` ou `(0)`, préfixe entre parenthèses compris. Entre les groupes : espace, point, tiret, barre oblique ou tiret demi-cadratin.
  Mobile `06`/`07` collé ou écrit 4-3-3, mot suivi d'un point ou d'un tiret devant (`Tél.`, `sms-`) compris. `336` ou `337` suivi de huit chiffres, sans `+`, quand
  c'est un champ entier : de chaque côté un bord de ligne, une tabulation, `,`, `;`, `|` ou un guillemet. Autres pays : `+`, indicatif et groupes dès 9 à 15 chiffres,
  longue suite comprise ; une date ISO n'est pas un groupe. Les numéros réservés à la fiction passent : `01 99 00`, `02 61 91`, `03 53 01`, `04 65 71`, `05 36 49`,
  `06 39 98` suivis de quatre chiffres, et `+1` suivi de `555-01XX`. Les espaces insécables et fines sont lues comme des espaces. Un identifiant fait d'un seul chiffre
  répété n'est pas une session.
- Un IBAN compact pris dans du base64 n'en est pas un : `=` après, ou une minuscule du côté d'un `+`, d'un `/` ou d'une suite de plus de 40 caractères. Un `=` devant
  est celui d'une clé. Dans un nom de fichier, il reste refusé.
- `known-session` : `<uuid>.jsonl` existe sous `~/.claude/projects/*/`, ou la base des mesures connaît son empreinte. Aucun transcript n'est ouvert. Une source
  illisible ne fait rien refuser ; l'autre reste consultée.
- Les fichiers que git tient pour binaires sont lus, sauf les images, PDF et polices, reconnus à leur extension, même s'ils ne contiennent que du texte avec un octet
  NUL. Ailleurs, dans un fichier à octets NUL, une ligne qui n'est pas du texte simple est lue par suites imprimables de 16 caractères au moins. Une suite plus courte
  n'est pas vue.
- Un client sans aucun nom protégé, ou une liste vide, donne un avertissement. Une liste inutilisable refuse le commit : le message renvoie à `init` si elle est
  absente, à `check` sinon.
- Coût par commit : +52 ms en médiane (154 ms contre 102 avec le hook simple), 95e centile 186 ms contre 122. Mesuré le 28 décembre 2026, 40 commits de chaque.
  Mémoire : 20 Mo, ou 110 à 320 Mo pour un fichier de 20 Mo.

### Autoriser une ligne légitime
L'accord vient de toi. Puis une entrée s'ajoute à la liste `allow` de `.commit-check.json` : `rule`, `path`, `key` et `why` (obligatoire).
`bash ~/.claude/lib/commit-check.sh key <fichier>:<ligne>` donne la clé. Pour un fichier de données, `key` vaut `file`. Un refus qui vient du nom lui-même (nom protégé,
adresse, identifiant, numéro, IBAN, session) ne se déroge jamais : renomme le fichier. L'entrée se commite seule, avant la ligne qu'elle autorise, et le hook l'annonce
(`NEW EXEMPTION`). Elle vaut pour cette règle et ce texte de ligne dans ce fichier, aux espaces de début et de fin près. `git log -p -- .commit-check.json` en donne la
trace. Un fichier mal formé se répare en commitant seul un fichier valide. Ses dérogations valent à partir du commit suivant.

### Arrêter le contrôle
Sur une branche de travail, commite la seule suppression de `.commit-check.json`. Ce commit ne demande ni liste, ni fichier lisible, ni outil, et il s'annonce à
l'écran. Ensuite, un second commit : `bash lib/gitflow.sh emit-hook pre-commit . > .githooks/pre-commit`.
Tant que `core.hooksPath` est un chemin absolu, les hooks actifs suivent la branche du dossier principal. Avant de fusionner une branche qui change `.githooks/`,
n'ouvre pas de session dans son worktree et relis `git diff .githooks`.

## Limites
### Conservation des transcripts
Le réglage natif est de 7 jours partout : une cible, **pas une garantie de suppression**. Aucun de ces outils ne supprime un transcript. Observé le 28 décembre 2026 sur
des sessions factices, version 2.1.358, un essai par cas :

- la purge part environ 10 minutes après l'ouverture d'une session interactive, jamais sans elle ;
- la session qui purge applique sa durée à toute la machine : une exception locale à 30 jours vaudrait pour les clients ;
- une session longue encore active garde les rapports d'agents plus anciens que la durée ;
- une session réelle a dépassé la durée sans explication trouvée ;
- `overdue` juge à la date de modification : une session active peut cacher des échanges plus anciens.

### Ce que le contrôle ne voit pas
Le contrôle connaît les formes listées plus haut et aucune autre : une date, un numéro ou un nom écrit autrement passe. Il aide la relecture avant un commit, il ne la remplace pas.

- Une conversation recopiée sans ses balises, un client ou un projet absent de la liste, une information confidentielle en langage courant, un nom de personne, une
  adresse postale. Ces cas reposent sur la relecture.
- Un nom écrit en partie, ou abrégé autrement que la forme courte : liste chaque forme dans `names`.
- Un numéro collé qui n'est pas un mobile `06`/`07`, précédé d'un chiffre puis d'un point ou d'un tiret, étranger sans `+` ou écrit collé, en `0` après une année. Un
  `336…` entouré d'espaces, comme dans un tableau Markdown aéré.
- Une heure sans minutes après une date sans `à` ni `at`, une heure écrite `10-30`, une date à tirets hors ISO (`14-01-2027`). Un moment en secondes sans clé qui le
  dise, ou en millisecondes.
- Un IBAN compact collé à `/` ou `+` d'un côté qui porte une minuscule (chemin, adresse web). Un mot de passe où un guillemet précède une virgule ou deux-points. Un
  dossier personnel encodé dans un nom de dossier (`-home-<nom>-…`).
- Un mot de session et son identifiant sur deux lignes (tableau CSV compris). Le chemin d'une image en cache, qui porte un identifiant de session sans le mot, si cette
  machine ne connaît pas la session. Le texte d'un PDF.
- Un UUID seul d'une session que cette machine ne connaît pas (autre machine, transcript purgé et jamais mesuré). Un enregistrement coupé avant son `role`, ou réparti
  sur plusieurs lignes avec une seule clé d'enregistrement autre que `leafUuid` ou `toolUseResult`.
- Le texte en UTF-16, les accents d'un fichier en Latin-1, les messages de commit, le nom de branche, le contenu déjà publié, `cherry-pick`, `rebase` et un commit fait
  avec `--no-verify`.
- Les commits de fusion : leur apport est contrôlé commit par commit, pas le texte écrit en résolvant un conflit.
- Les branches parties avant l'arrivée du contrôle. Le premier commit d'une branche orpheline est contrôlé si `.commit-check.json` s'y trouve, mais sans gitleaks.

- À l'inverse, une ligne d'entrée écrite à la main pour `claude -p --input-format stream-json` est refusée comme un enregistrement.

Avant de fusionner une telle branche, `bash ~/.claude/lib/commit-check.sh range develop..<branche>` compte les commits qui seraient arrêtés ou avertis, par règle et par
dossier. Il ignore les dérogations et ne lance pas gitleaks. Sur les 340 derniers commits de `develop` (hors fusions), sans liste de clients : 7 arrêtés, 26 avertis.

### Les dérogations ne prouvent pas ton accord
Un agent travaille sous ton compte : il peut écrire une entrée et la commiter. L'outil la rend visible mais ne prouve pas qui a donné l'accord. Évolution possible,
**pas construite** : n'accepter qu'une dérogation signée par une clé dont toi seul détiens le secret, ou validée sur le serveur Git par une relecture que l'agent ne
peut pas faire.
