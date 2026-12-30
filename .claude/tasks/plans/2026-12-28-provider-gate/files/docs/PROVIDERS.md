# Fournisseurs externes

Aucun contenu de projet ne part vers un modèle d'un autre fournisseur sans ton accord pour ce projet.
Aucun fournisseur n'est installé ni activé par ces outils.

| Fichier | Rôle |
|---|---|
| `~/.claude/project-policy.json` | ta liste privée des projets, droits 600, hors de tout dépôt ; créée vide par `project-policy.sh init`, remplie à la main |
| `hooks/provider-guard.sh` | contrôle chaque appel d'outil avant son départ |
| `lib/provider.sh` | lanceur commun : `check`, `run`, `list`, `doctor` |
| `lib/provider/catalog.json` | fournisseurs, programmes, adresses et clés connus |

## Règle par famille

| Famille | Exemples | Projet personnel | Projet client | Projet absent de la liste |
|---|---|---|---|---|
| Modèles et génération | Codex, OpenAI, Gemini, DeepSeek, Kimi, Qwen, Mistral, modèles Ollama en ligne, Higgsfield, génération 21st | refusé sans accord (`providers`) | refusé sans accord | refusé |
| Services qui reçoivent une question | recherche web, lecture de page, Context7, catalogue 21st | ouvert | ouvert | ouvert |
| Connecteurs de compte claude.ai | messagerie, agenda, fichiers, notes | ouvert sauf `deny` | nommé dans `connectors` | refusé |

Quand une commande touche deux projets, la règle la plus stricte s'applique : projet de la session,
dossier courant, `cd`, options de dossier du fournisseur (`-C`, `--add-dir`) et fichiers cités qui
appartiennent à un autre dépôt. Un dossier donné par une variable est refusé avec cette raison, sauf la
racine du projet demandée à Git. Liste absente, illisible, mal formée ou lisible par d'autres : tous les
projets sont inconnus.

```json
{"version": 1, "projects": [
  {"path": "~/chemin/projet", "class": "personal", "providers": ["codex"], "deny": ["gmail"]},
  {"path": "~/chemin/client", "class": "client", "names": ["Nom du client"],
   "connectors": ["google-drive"], "public_names": true}
]}
```

`public_names` admet le nom du client dans les questions de ce projet, pour un audit de son site public.
Un dépôt peut restreindre avec les règles `permissions.deny` de ses propres réglages. Il ne peut rien
autoriser : les deux ont été essayés sur des sessions factices. Un dossier hors dépôt peut être déclaré comme un projet.

Noms de clients : ceux de `names` et le nom de dossier de chaque dépôt client, sauf les noms banals
(`web`, `site`, `api`…). Pour un autre nom courant, ajoute `"generic_folder": true`. Un refus donne la
place du mot en cause dans la question.

## Questions : ce qui est contrôlé, ce qui repose sur les instructions

| Contenu exclu d'une question | Contrôlé par le hook | Repose sur les seules instructions |
|---|---|---|
| Secrets | formes connues : clés OpenAI, GitHub, GitLab, AWS, Slack, Google, jetons signés, clés privées | mot de passe ou clé sans forme connue |
| Noms de clients | dossier et noms déclarés dans la liste | client absent de la liste, surnom, faute de frappe |
| Chemins personnels | `/home/…`, `/Users/…`, `C:\Users\…`, hors adresse d'une page publique | chemin relatif qui révèle un projet |
| Adresses internes | adresse privée ou domaine local dans une URL | nom de machine seul |
| Code privé | plus de 1 000 caractères | extrait court, code reformulé |
| Information confidentielle | rien | tout |

Le hook ne contrôle pas la page qu'une question ramène, ni ce que le service garde.

## Inventaire

| Chemin | Sort | Preuve |
|---|---|---|
| Codex appelé par gstack ou à la main | refusé sans accord ; le refus dit de continuer comme si Codex était absent | tous les blocs d'appel lus dans les skills installés ; faux programme jamais atteint, atteint après accord |
| Tests de présence de Codex dans gstack | laissés libres | `which`, `command -v`, `--version`, lecture de `~/.codex` |
| Programme de maquettes de gstack vers OpenAI | refusé sans accord pour les commandes qui appellent OpenAI | faux programme |
| graphify avec une clé ou un `--backend` externe, en commande ou en Python | refusé sans accord, fournisseur inconnu compris ; code seul, mise à jour du graphe et requêtes locales libres | clé dans l'environnement, `--backend`, `graphify.llm` |
| Comparateur de modèles et mémoire `gbrain` de gstack | refusés sans accord ; `gbrain` est absent aujourd'hui, `doctor` signale son arrivée | noms de programmes |
| Adresses des fournisseurs par `curl`, `wget`, Python ou Node en ligne | refusé sans accord | faux serveur local |
| DeepSeek (`/deepseek-delegate`) | contrôle du projet dans le lanceur et dans le hook | faux programme |
| Higgsfield, génération 21st | refusé sans accord ; coût, liste et connexion libres | faux programmes |
| Context7, catalogue 21st, recherche web, lecture de page | ouvert, question contrôlée | questions génériques et questions piégées |
| Connecteurs claude.ai | selon la classe du projet | noms d'outils factices |
| Services d'Anthropic (documents, artefacts, documentation) | ouvert : même fournisseur | noms d'outils factices |
| Données SEO, contrôleurs de sites, règles semgrep, mises à jour | ouvert : domaine public ou téléchargement, sans contenu de projet | non contrôlé par le hook |
| Télémétrie et mémoire externe de gstack | éteintes ; `provider.sh doctor` signale tout autre état | fichier de réglage factice |

## Trous connus

- Fournisseur appelé depuis un script, un Makefile, un alias, une variable posée ailleurs ou le code du
  projet. Un hook lit la commande, pas ce qu'elle lance.
- **Un dépôt peut couper tous les hooks** avec `disableAllHooks` dans son `.claude/settings.json`.
  Vérifié le 28 décembre 2026, version 2.1.358. Le lanceur commun continue alors de refuser, le hook non.
  Seul un réglage géré par l'administrateur de la machine ferme ce trou.
- Commande tapée par l'utilisateur avec `!` : hors du contrôle, c'est voulu.
- Serveur MCP hors claude.ai dont le nom n'est pas au catalogue.
- Plusieurs lectures d'une même commande : deux gardes plus anciens gardent leur propre découpage.
- Une clé de fournisseur présente dans l'environnement reste utilisable par tout programme lancé
  autrement que par le lanceur. `provider.sh doctor` donne son nom, jamais sa valeur.

Un hook en échec ou trop lent laisse passer l'appel par défaut. Son inscription porte donc
`"onFailure": "block"`, vérifié sur la même version. Si le hook lui-même est cassé, toutes les commandes
de Claude sont alors refusées. Remise en route, par l'utilisateur, avec `!` ou un éditeur : rétablir
`hooks/provider-guard.sh`, ou retirer son inscription de `settings.json`.

## Filtrage réseau natif : essayé, non activé

Le bac à sable de Claude Code sait limiter les domaines joints par les commandes. Essai du 28 décembre
2026, dans un dossier personnel factice et avec un faux serveur local : sur cette machine Ubuntu, le
système interdit l'imbrication d'espaces dont il a besoin. **Toutes** les commandes échouent, y compris
vers un hôte admis : ni envoi Git, ni installation ne passeraient. L'utiliser demanderait une
modification du système par l'administrateur. L'effet sur un envoi Git par SSH reste donc non mesuré.

## Coût mesuré

5 ms pour une commande qui ne nomme aucun fournisseur, environ 35 ms sinon, 3 ms pour un outil MCP local.
Rejoué en local le 28 décembre 2026 sur environ 77 000 commandes et 294 questions des sessions encore
présentes : aucune question refusée, et 7 appels de modèle externe reconnus, tous datés du jour où ce
contrôle a été éprouvé. Ce décompte utilise le même détecteur : il mesure les refus à tort, pas
les oublis. Les oublis sont cherchés dans le texte des skills de gstack.
