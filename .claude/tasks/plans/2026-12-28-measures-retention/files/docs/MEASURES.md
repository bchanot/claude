# Mesures locales, conservation et contrôle avant commit

Trois outils, sans dépendance hors Python 3 et Git.

| Commande | Rôle |
|---|---|
| `bash ~/.claude/lib/measures.sh` | lit les transcripts et n'en garde que des nombres, sur cette machine |
| `bash ~/.claude/lib/project-policy.sh` | crée et lit la liste privée des projets |
| `bash ~/.claude/lib/commit-check.sh` | refuse de publier une donnée privée dans ce dépôt |

## Mesures

- `collect` lit les transcripts nouveaux ou modifiés. Une relecture ne change rien.
- `report [--since AAAA-MM-JJ] [--json]` calcule les indicateurs ; `--by model|agent|skill|effort`
  répartit le coût et les tokens de réflexion.
- `report --share` ne garde que les sessions passées entièrement dans des projets personnels, selon la
  liste du jour.
- `overdue [--days N] [--paths]` compte les transcripts plus vieux que la durée voulue, et à part les
  fichiers d'agents d'une session encore utilisée.
- `purge` montre ce qui dépasse 12 mois ou 800 Mo de mesures, `purge --apply` l'enlève.

Après une première `collect` lancée à la main, l'ouverture d'une session relance la lecture en arrière-plan,
deux fois par jour au plus. La bannière ne parle que si des transcripts dépassent 7 jours ou si aucune
lecture n'a abouti depuis 2 jours. Avant cette première `collect`, rien ne tourne. Déclare tes projets
avant de la lancer ; un projet reclassé plus tard change d'identifiant à la lecture suivante.

Le dossier `~/.local/share/claude-measures` est réservé à l'utilisateur (droits 700) et refusé à
l'intérieur d'un dépôt Git. Aucune commande ne supprime un transcript.

**Ce qui est gardé :** compteurs, durées, dates, modèles, et les noms d'agents, de skills et d'outils que
ce dépôt publie déjà. Tout autre nom devient `autre`. Un projet client ou non déclaré reçoit un
identifiant tiré au hasard ; le lien avec son dossier reste dans `projects.json`, à côté. Toutes les
colonnes de l'ancien relevé sont gardées, même celles qu'aucun indicateur ne lit encore : une ligne non
relevée est perdue quand le transcript disparaît.

**Coûts :** `lib/measures/prices.json` porte la date de lecture des prix. Un modèle absent de la table
n'a pas de prix : il est signalé et compté à part, jamais estimé. Un appel d'Advisor a le prix du modèle
qui a servi.

## Conservation des transcripts

Le réglage est de 7 jours pour tous les projets. **Ce n'est pas une garantie de suppression.** Observé le
28 décembre 2026 sur des sessions factices, version 2.1.358, un essai par cas :

- la purge part environ 10 minutes après l'ouverture d'une session interactive, jamais sans elle ;
- la session qui purge applique sa durée à tous les projets de la machine : une exception locale à
  30 jours garderait aussi 30 jours les transcripts des clients ;
- une session longue encore active garde les rapports d'agents plus anciens que la durée ;
- une session réelle a dépassé la durée sans explication trouvée.

`overdue` montre les dépassements, d'après la date de modification des fichiers : une session active peut
contenir des échanges plus anciens sans apparaître. La décision de supprimer reste à l'utilisateur.

## Liste privée des projets

`~/.claude/project-policy.json`, droits 600, hors de tout dépôt, écrite à la main par l'utilisateur :

```json
{"version": 1, "projects": [
  {"path": "~/chemin/du/projet", "class": "personal"},
  {"path": "~/chemin/des/clients", "class": "client", "names": ["Nom du client"]}
]}
```

Une entrée `personal` couvre exactement son dépôt. Une entrée `client` couvre aussi tout ce qui se trouve
en dessous. Projet absent de la liste, liste absente ou mal formée : règles d'un projet client.

Noms protégés d'un client : ceux de `names`, plus le nom de dossier de chaque dépôt couvert. Pour un
dossier au nom banal (`web`, `app`), ajoute `"generic_folder": true` et donne le vrai nom dans `names`.

## Contrôle avant commit

Actif seulement dans un dépôt qui suit `.commit-check.json`. Le hook des autres dépôts ne change pas.

| Règle | Ce qui est reconnu | Effet |
|---|---|---|
| secrets | gitleaks, requis dans ce dépôt | refus |
| `transcript-record`, `transcript-path`, `pasted-conversation` | enregistrement brut, dossier réel de transcripts, balise de conversation avec identifiant | refus |
| `session-id`, `agent-id` | identifiant de session ou d'agent | refus |
| `private-name` | nom de dossier et noms déclarés des projets clients | refus |
| `email`, `phone`, `iban`, `url-credentials` | adresse réelle, téléphone français, IBAN, mot de passe dans une adresse | refus |
| `data-file` | base SQLite, `.jsonl`, `.csv.gz`, d'après le nom du fichier | refus |
| `home-path`, `clock-time` | dossier personnel complet, date suivie d'une heure | avertissement dans `.claude/` et les tests, refus ailleurs |
| `binary-not-read` | autre fichier binaire, dont le contenu n'est pas lu | avertissement |

Un avertissement n'arrête jamais un commit. Un refus donne le fichier, la ligne et la règle, jamais la
valeur. Une ligne légitime demande l'accord de l'utilisateur, puis une entrée dans
`.commit-check.json` : `rule`, `path`, `key` (donnée par `commit-check.sh key <fichier>:<ligne>`, ou
`file` pour un fichier entier) et `why`. **L'entrée est enregistrée seule, dans son propre commit, avant
la ligne qu'elle autorise.** Elle vaut pour cette ligne exacte dans ce fichier. L'accord de l'utilisateur
n'est pas vérifié par l'outil : il rend l'exception visible, il ne l'empêche pas.

Arrêter le contrôle : un commit qui ne fait que supprimer `.commit-check.json`. Il s'annonce à l'écran et
passe encore par le contrôle.

**Ce qu'aucune forme ne détecte :** une conversation recopiée sans ses balises, un client ou un projet
absent de la liste, une information confidentielle en langage courant, un nom de personne, une adresse
postale, un téléphone écrit sans séparateur. Ces cas reposent sur la relecture.

**Ce que ce hook ne voit pas :** messages de commit, commits de fusion, `cherry-pick` et `rebase`, premier
commit, nom de branche, contenu déjà publié, et toute branche partie avant l'arrivée du contrôle. Avant de
fusionner une telle branche : `commit-check.sh range develop..<branche>`.

Mesuré sur les commits écrits depuis le 20 novembre 2026, environ 340 : 3 auraient été arrêtés, 17
avertis. Les noms de clients ne sont pas dans ce compte : la liste privée n'existait pas encore. Coût :
environ 50 ms par commit.
