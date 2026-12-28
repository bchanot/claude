# Chemins vers l'extérieur : premier inventaire

Lecture du code, sans rien lancer. L'inventaire exhaustif fait partie du lot 3.

## Codex dans gstack

Aucun de ces appels ne part tant que Codex n'est pas installé.

| Skill | Déclenchement une fois Codex installé et connecté |
|---|---|
| `review` | **automatique**, sur chaque diff |
| `design-review` | **automatique** (« aucun accord nécessaire »), lit le code du dépôt |
| `plan-ceo-review`, `plan-eng-review`, `plan-devex-review` | **automatique**, envoie le plan |
| `document-release` | **automatique** |
| `spec` | **automatique** une fois le brouillon confirmé, après un filtre de secrets |
| `office-hours`, `design-consultation`, `plan-design-review` | demande avant |
| `codex` | à la demande |

Le réglage `codex_reviews` de gstack ne suffit pas à tout couper : les skills de
design et `office-hours` regardent seulement si Codex est présent.

## Autres chemins

| Chemin | Ce qui peut sortir | État | À décider au lot 3 |
|---|---|---|---|
| `deepseek-delegate` | le dossier envoyé, et tout fichier lisible | inactif | passer par le lanceur |
| Recherche web, lecture de pages, documentation de bibliothèques | le texte des requêtes | actif | règle : aucun nom de client ni extrait privé |
| Connecteurs de compte (messagerie, fichiers, notes, design) | selon le connecteur | proposés, non authentifiés pour la plupart | liste par projet |
| Packs Higgsfield, 21st et données SEO | demandes et médias, ou données de site | à la demande | liste par projet |
| gstack : mesure d'usage, synchronisation de mémoire | usage, notes | mesure coupée ; synchronisation à vérifier | garder coupé |
| gstack : recherche de mise à jour | numéro de version | active | sans enjeu |
| `git push` automatique | tout le contenu commité | actif | déjà encadré ; vérifier dépôt public ou privé |
| Pages publiées et contrôle à distance de Claude | contenu publié ou session | actif, chez Anthropic | fournisseur déjà admis |
| `curl`, gestionnaires de paquets, scripts des projets | n'importe quoi | actif | voir ci-dessous |

## Limite à connaître

Un hook lit le texte des commandes. Il arrête les appels directs et les accidents,
pas un script qui appelle un fournisseur en interne. Une vraie frontière demande un
filtrage du réseau par le système. Le lot 3 compare les deux, et annonce ce qui
reste ouvert.

## Démontrer les refus sans rien envoyer

De faux programmes `codex`, `dsh-deepseek` et `ollama`, placés dans un dossier de
test, notent seulement qu'ils ont été appelés. Un faux serveur local fait de même
pour les API. Un refus est prouvé quand le faux programme n'a rien reçu, et le test
est valable seulement si le même appel, autorisé, l'atteint.
