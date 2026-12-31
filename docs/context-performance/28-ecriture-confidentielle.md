# Noms privés et confidentialité dès l'écriture (lot 15A)

Mise à jour du 31 décembre 2026, après relecture du code. Remplace la partie 15A du document 18.
Rien n'est développé.

## À retenir

- **Aujourd'hui, rien ne regarde un texte avant son écriture.** Le contrôle a lieu au commit, et un
  commit accepté est publié aussitôt.
- Contrôler `memory.sh` seul ne suffit pas : la liste des travaux, les contrats, les plans, les
  audits et la documentation sont écrits par les outils d'édition, sans passage commun.
- **Je propose un seul contrôle, appelé aux deux endroits :** avant une écriture par Edit ou Write
  dans un dépôt public, et dans `memory.sh`. Le contrôle au commit reste le dernier rempart.

## Première partie : les noms (prérequis)

| Nom déclaré | Aujourd'hui | Proposé |
|---|---|---|
| `A.B.C.` | trouvé seulement tel quel | `A.B.C`, `A B C`, `A-B-C` dans toute casse ; `ABC` collé **en capitales seulement** |
| `Jo et Fils` | `joetfils.fr` passe | trouvé collé ; `B & S` reste non cherché dans un mot ordinaire |
| nom en deux mots | le premier mot seul n'est pas proposé | `check --names` le propose, tu décides ; jamais ajouté d'office |

Pourquoi les capitales : sur 17 576 suites de trois lettres possibles, 681 existent déjà comme mots
dans les textes du dépôt, 288 en capitales. Sans cette limite, les fausses alertes seraient
nombreuses.

Fichiers : `lib/project_policy.py`, son test, la table de cas partagée, deux pages. Le contrôle au
commit et la barrière des fournisseurs lisent la même règle : leurs suites sont rejouées.

## Seconde partie : avant l'écriture

| Chemin d'écriture | Contrôle proposé |
|---|---|
| Edit, Write, NotebookEdit | hook `PreToolUse` : lit le texte ajouté, refuse avec la règle et la ligne, jamais la valeur |
| `memory.sh` (mémoire, statut, journal) | même contrôle avant l'écriture |
| Preuves écrites par `gates.sh` dans un contrat | même contrôle, le texte est masqué |
| Commande Bash, script | non couvert : le contrôle au commit s'en charge |
| Message de commit, nom de branche | nouveau contrôle au commit : ils ne sont lus nulle part aujourd'hui |

| Règle | À l'écriture |
|---|---|
| Nom protégé, courriel, téléphone, clé | refus |
| Chemin personnel, heure précise | avertissement sous `.claude/`, refus ailleurs, comme au commit |
| Liste privée absente | formes seulement, avec un avertissement ; l'écriture n'est pas bloquée |
| Liste présente mais illisible | refus |
| Information de client sans forme reconnaissable | aucun programme ne la voit : une consigne, et ta relecture |

- **Où :** dans les dépôts qui demandent ce contrôle (`.commit-check.json`), donc celui-ci
  aujourd'hui. Aucun autre signe ne dit qu'un dépôt est public.
- **Tes mots dans un contrat** sont recopiés tels quels. S'ils contiennent un nom protégé, le
  contrat reçoit la désignation neutre, avec la mention que le texte a été modifié.
- **Leçon venue d'un projet privé :** refusée par défaut dans la mémoire publique. Une entrée à la
  fois, avec ton accord écrit dans l'entrée. Jamais pour un projet de client.
- **Risque :** un agent refusé peut essayer une autre voie. Le message dit de demander, et le commit
  refuse de toute façon.

## Coût à mesurer avant de décider

Le démarrage du contrôle prend 40 à 50 ms. Il s'ajouterait à chaque écriture dans ce dépôt. S'il
gêne, un filtre plus simple passera d'abord. Les fausses alertes seront comptées sur l'historique
des textes, puis sur tes vrais noms, en local et sans rien publier.

## Ordre

1. Noms, dès qu'une place se libère.
2. Contrôle avant l'écriture, après la correction des hooks Git : les mêmes tests changent.
3. Classement des leçons publiables, avec l'isolement entre projets (document 26).

## Décisions du 31 décembre 2026

| Question | Réponse |
|---|---|
| 1. `ABC` collé pour `A.B.C.` | en capitales seulement |
| 2. Premier mot d'un nom composé | proposé, jamais ajouté d'office |
| 3. Sans liste privée | avertissement à l'écriture, contrôles génériques maintenus |
| 4. Messages de commit et noms de branche | contrôlés aussi |
| 5. Leçon d'un projet personnel | avec un accord explicite, entrée par entrée ; jamais depuis un projet client |

**Deux protections distinctes.** La tolérance du point 3 ne vaut qu'à l'écriture. Avant
publication dans un dépôt protégé, les exigences actuelles restent entières.

**Texte neutralisé dans un contrat.** L'intention et les exigences doivent rester les mêmes.
Essai : pour chaque cas, chaque exigence du texte d'origine se retrouve dans le contrat, et le
vérificateur, qui ne lit que le contrat, rend le même verdict. Sinon, l'utilisateur est consulté.

## Scénario prioritaire : des statistiques de projets clients publiées

C'est arrivé deux fois : dans `01-mesures.md`, avant la règle, puis dans un document de l'audit,
malgré elle. Aucun nom n'y figurait. **Une statistique ne devient pas publiable parce qu'elle n'a
plus de nom.**

- **La provenance est filtrée avant le calcul**, pas après : seules les sessions qui n'ont touché
  que des projets personnels entrent dans un chiffre destiné à un dépôt. Un projet inconnu compte
  comme client.
- `measures.sh report --share` le fait déjà. L'erreur est venue d'une lecture directe de la base,
  qui le contourne.
- À étudier : la voie partagée devient celle par défaut, la voie complète demande une option et
  marque sa sortie « local seulement » ; le contrôle au commit refuse un texte qui porte cette marque.
- Limite : un chiffre recopié à la main, sans la marque, ne peut pas être reconnu. Le document doit
  dire de quels projets viennent ses chiffres, et un relecteur le vérifie.

Essai : trois projets factices, un personnel, un client, un inconnu. Le total publié est celui du
premier, et toute autre voie est refusée ou marquée.
