# Lot 3B : fournisseurs refusés par défaut (étude)

Étude demandée le 29 décembre 2026. Rien n'est développé. Ce lot se termine avant
toute activation du hook du lot 3 et avant l'arrivée réelle d'un fournisseur.

## Ce que le lot 3 a montré

Le hook lit le texte d'une commande et cherche à y reconnaître un fournisseur. Trois
corpus à l'aveugle, trois vérifications et trois audits ont chacun trouvé de nouvelles
écritures qui passent. Ce n'est pas un manque de soin : le nombre de façons d'écrire
une commande n'a pas de fin, et un script cache ce qu'il appelle.

| Reconnu par le lot 3 | Fini ? |
|---|---|
| nom d'un outil MCP ou d'un outil de Claude | oui |
| clés et comptes connectés sur la machine | oui |
| domaines joints par le réseau | oui, si une liste les admet un par un |
| fichiers remis à un fournisseur, s'ils sont donnés un par un | oui |
| écritures possibles d'une commande | **non** |

**Principe proposé : refuser par défaut là où la liste est finie, et ne plus rien
faire reposer sur la lecture des commandes.**

## Limites d'une protection par hook seul

| Limite | Source |
|---|---|
| ne voit pas ce qu'un script, un Makefile ou un programme appelle | essais du lot 3 |
| un dépôt peut le couper par `disableAllHooks`, sauf s'il vient des réglages gérés par l'administrateur | essai du 28 décembre, documentation |
| en échec ou trop lent, il laisse passer, sauf `"onFailure": "block"` | essai, documentation |
| tourne sous ton compte : l'agent peut lire ce qu'il lit | lecture |
| une règle native `deny` sur les outils MCP n'admet aucune exception ; la liste native de serveurs peut être élargie par n'importe quel fichier de réglages, et ne filtre pas toujours les connecteurs de claude.ai | documentation |

Le bac à sable natif filtre les domaines et s'applique aux sous-agents. Sa
documentation précise qu'il n'est pas une frontière de sécurité absolue, et que les
hooks et les serveurs MCP locaux tournent en dehors. Il ne démarre pas sur cette
machine : il faut un profil AppArmor pour `bwrap`, posé par l'administrateur.

## Trois décisions séparées

| Décision | Question | Par défaut |
|---|---|---|
| Fournisseur | ce projet peut-il utiliser ce fournisseur ? | non |
| Opération | pour quoi faire : relire, générer, chercher ? | aucune |
| Contenu | ce qui part contient-il un nom, un secret, un autre projet ? | contrôlé en plus |

Chacune peut refuser. **Aucune ne peut ouvrir ce qu'une autre ferme** : un contenu
jugé propre ne donne jamais accès à un fournisseur.

## Architecture proposée

```mermaid
flowchart LR
  A[Agent] -->|commande directe| X[aucune clé, aucun compte : échec]
  A -->|outil MCP| M{serveur dans la liste admise ?}
  M -->|non| R[refus]
  A -->|seule voie| L[Lanceur]
  L --> P{projet et fournisseur}
  P -->|non| R
  P -->|oui| O{opération}
  O -->|non| R
  O -->|oui| C{contenu}
  C -->|refus| R
  C -->|oui| I[dossier isolé : seulement les fichiers donnés] --> F[Fournisseur]
```

1. **Une seule voie.** Un fournisseur ne s'utilise que par le lanceur, même dans un
   projet autorisé. L'appel direct est toujours refusé : le hook n'a plus à distinguer
   un bon appel direct d'un mauvais.
2. **Pas de clé en dehors du lanceur.** Clés et comptes connectés ne sont ni dans
   l'environnement des sessions, ni à leur place habituelle. Un script oublié échoue,
   même s'il n'est pas reconnu.
3. **Outils MCP : liste admise.** Tout serveur inconnu est refusé, quel que soit son
   nom. Les serveurs locaux et ceux d'Anthropic sont nommés un par un.
4. **Le fournisseur ne voit que ce qu'on lui donne.** Le lanceur copie les fichiers
   nommés dans un dossier isolé. Chaque fichier est rattaché à son projet, et un seul
   fichier d'un autre projet fait tout refuser.
5. **Réseau, si tu l'acceptes.** Domaines admis un par un. C'est la seule réponse aux
   scripts qui auraient leur propre clé.
6. **Le hook actuel reste**, comme garde-fou contre les erreurs, avec un message
   clair. Ses règles sont gelées : plus d'ajout pour une nouvelle écriture.

## Projets et configuration

| Situation | Fournisseurs supplémentaires |
|---|---|
| projet déclaré, fournisseur et opération nommés | autorisés, par le lanceur |
| projet déclaré, l'un des deux absent | refusés |
| projet inconnu, dossier hors dépôt | refusés |
| liste absente, illisible, mal formée ou dans un dépôt | refusés, raison donnée |
| deux entrées possibles, deux projets dans l'appel, nom inconnu dans la liste | le plus strict, ambiguïté signalée |
| worktree, sous-dossier, sous-agent | même réponse que le projet principal |
| réglage du dépôt | peut restreindre, jamais ouvrir |

La liste privée du lot 3 est gardée. Elle reçoit les opérations par fournisseur, et
ses noms sont comparés sans tenir compte de la casse ni des signes.

## Propriété, confidentialité, autorisation : trois choses séparées

Demande du 30 décembre 2026. La liste actuelle n'a qu'un champ, `class`, qui vaut
`personal` ou `client`. Il mélange trois questions, et une réponse à l'une ne doit
jamais en donner une autre : un produit commercial dont on est propriétaire peut
contenir des données de clients, des finances ou des données d'utilisateurs.

| Question | Champ proposé | Valeurs | Ce qu'il change |
|---|---|---|---|
| À qui est le projet ? | `owner` | `personal`, `own-business`, `client` | rien de permis : information et rapports seulement |
| Que contient-il ? | `confidentiality` | `public`, `internal`, `confidential` | conservation, mesures partagées, noms protégés |
| Qui peut recevoir quoi ? | `grants` | fournisseur et opération, un par un | seul champ qui ouvre quelque chose |
| À quelle activité est-il rattaché ? | `organisation` | un nom | regroupement seulement |

Règles :
- un champ absent ou inconnu vaut le plus strict : `confidential`, aucune autorisation ;
- `owner` et `confidentiality` n'ouvrent jamais rien, quelle que soit leur valeur ;
- un projet jamais déclaré reste refusé partout.

### Organisation
Une activité professionnelle peut regrouper plusieurs projets de clients différents.
Chaque projet garde ses règles, ses autorisations et ses noms protégés.
- Rien ne descend de l'organisation : ni autorisation, ni nom rendu public.
- Rien ne passe d'un projet à l'autre : ni donnée, ni mémoire, ni autorisation.
- Deux projets de la même organisation dans un appel restent deux projets : le plus
  strict l'emporte, et un fichier de l'un ne part pas avec l'autre.
- Le nom de l'organisation est protégé comme un nom de client.
- Le lot 15 (niveaux de mémoire) suit la même règle.

### En attendant, avec le format actuel
| Cas | Entrée |
|---|---|
| projet personnel | `personal`, aucun `providers`, connecteurs connus mis dans `deny` |
| projet commercial, activité professionnelle, client | `client` : le mot veut dire « le plus strict », pas « appartient à un client » |
| projet en attente | absent de la liste, ou `client` pour protéger aussi son nom |

**Écart trouvé dans le lot 3 :** `personal` laisse passer les connecteurs de compte
sans accord nommé. La classe y vaut donc autorisation, ce que la règle ci-dessus
interdit. `deny` ferme ceux qui ont un nom dans le catalogue, pas les autres. À
corriger dans ce lot, et bloquant avant l'activation du hook.

Acceptation : une ancienne liste reste lue, sans rien ouvrir de plus ; chaque valeur de
`owner`, de `confidentiality` et d'`organisation` essayée sans autorisation donne un
refus ; deux projets d'une même organisation ne se voient pas.

## Ce que chaque défaut connu devient

| Défaut du lot 3 | Fermé par |
|---|---|
| serveur MCP inconnu, champ `tool_name` ajouté | liste admise, lecture du nom à sa vraie place |
| lanceurs (`dotenv run`, `mise exec`, `npx -c`), scripts, alias | absence de clé hors du lanceur ; réseau |
| fichier d'un autre projet (`$PWD/..`, variable, lien, `cd`) | fichiers donnés un par un, dossier isolé |
| `"deny": ["Gmail"]` sans effet | comparaison sans casse, nom inconnu signalé |
| clés laissées par `run` | environnement construit depuis une liste admise |
| secret ou fichier dans une question | reste un contrôle de contenu, imparfait et publié |

**Ce qui restera ouvert sans filtrage réseau** : un programme qui apporte sa propre
clé. **Et dans tous les cas** : tes propres commandes tapées avec `!`, et ce qu'un
agent reformule dans une question.

## Trois niveaux possibles

| Niveau | Contenu | Demande ton intervention | Ferme les scripts |
|---|---|---|---|
| 1 | hook et lanceur du lot 3, corrigés | non | non |
| 2 | points 1 à 4 et 6 | déplacer les clés existantes (Higgsfield, 21st, Google pour graphify) | oui, sauf clé apportée par le programme |
| 3 | niveau 2, réseau filtré, hook dans les réglages gérés | profil AppArmor et fichier dans `/etc/claude-code`, en administrateur | oui, hors limites publiées du bac à sable |

**Recommandation : développer le niveau 2, et n'essayer le niveau 3 que si tu veux
utiliser un fournisseur sur un projet client.** Le niveau 1 seul reproduirait la
boucle du lot 3.

## À essayer avant de développer

1. Un agent peut-il encore lire une clé rangée ailleurs sous ton compte ? Si oui,
   comparer un second compte système.
2. Effet du bac à sable sur `git push`, les installations et les hooks Git, sur une
   machine où il démarre.
3. gstack appelle Codex directement : avec une seule voie, ses blocs Codex se
   comportent comme si Codex était absent. À confirmer sur ses skills.
4. Temps ajouté par la liste admise des outils MCP.

Chaque essai utilise de faux fournisseurs. Aucun fournisseur installé ni appelé.

## Tes décisions, avant le développement

1. Le niveau visé : 2, ou 3.
2. La seule voie, y compris dans un projet autorisé.
3. Les opérations à distinguer au départ. Proposition : relire, générer, chercher.
4. Le déplacement des clés déjà présentes, que tu feras toi-même.
