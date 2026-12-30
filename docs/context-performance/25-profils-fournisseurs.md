# Lot 3B : profils de protection des fournisseurs
Complète `20-lot-3b-conception.md`. Étude du 30 décembre 2026, rien n'est développé ni activé. Aucun fournisseur
contacté, aucune clé lue. **[V]** : vérifié avec de faux programmes. **[L]** : lu dans le code ou le document cité.
**[?]** : à vérifier.

## Recommandation
**Trois niveaux de protection, plus l'état « inconnu ».** Tes six situations s'y rangent :

| Situation | Niveau conseillé | En une phrase |
|---|---|---|
| personnel, open source | `light` | lanceur et cloison, tes clés restent où elles sont |
| professionnel, client ordinaire | `guarded` | comme `light`, avec une confirmation à chaque envoi |
| client confidentiel | `isolated` | aucun fournisseur supplémentaire sous ton compte habituel |
| inconnu, ou niveau absent | comme `isolated` | aucun fournisseur ; pour le web, voir tes décisions |

1. **Le niveau n'ouvre rien.** Il dit quelles barrières sont exigées. Seule une ligne `grants` ouvre, pour un projet,
   un fournisseur et une opération.
2. **Un client confidentiel n'oblige pas à créer un second compte.** Sans fournisseur supplémentaire, il reste sous
   ton compte. Le second compte sert si tu veux un fournisseur sur ce projet, ou si le risque ci-dessous est trop
   grand pour lui.
3. **Le point faible à connaître : une clé appartient à ta machine, pas à un projet.** Laissée en place pour un projet
   personnel, elle est aussi lisible par un agent qui travaille sur un projet client. Le lanceur empêche l'erreur. Il
   n'arrête pas un script qui appelle le fournisseur seul.
4. S'il faut un second compte, **déplace le projet confidentiel, pas tes clés**. Le document 20 proposait l'inverse.
   Tes projets personnels ne changent alors pas du tout.

Claude lui-même reçoit déjà ce que tes sessions lisent, à tous les niveaux. Ces profils ne règlent que les
fournisseurs **en plus**. Le contrat d'un client peut aussi viser Anthropic.

## Les niveaux en détail
| | `light` | `guarded` | `isolated` |
|---|---|---|---|
| Ce qui peut partir | fichiers nommés un par un et consigne, sans secret ni nom protégé reconnus | pareil, taille réduite | rien sous ton compte, sauf vers un modèle de la même machine. Sous le second : comme `guarded` |
| Vers qui | les fournisseurs de `grants` | pareil, adresse exacte fixée par l'adaptateur | pareil, plus l'accord écrit du client |
| Opérations | celles de `grants` | celles de `grants` ; `account-write` déconseillé | `review` et `search` conseillées, pas de connecteur |
| Lanceur et accord exact | oui | oui | oui |
| Cloison autour du programme | **obligatoire**, sinon il lirait aussi tes projets clients | obligatoire | obligatoire |
| Outils MCP | liste admise, connecteur par `grants` | pareil | serveurs locaux seulement |
| Clé | reste en place | reste en place, donnée au seul lanceur, risque accepté par écrit | aucune clé du compte habituel |
| Confirmation | dépense et `account-write` | chaque envoi | chaque envoi |
| Recherche et lecture web | ouvertes, contrôlées | ouvertes, contrôlées | fermées par `deny`, à rouvrir par toi |
| Repose sur les consignes | ne pas reformuler un contenu privé | pareil, et ne pas contourner le lanceur | pareil, sous ton compte ; sous le second, seulement ce qui y est présent |
| Coût quotidien | une ligne par fournisseur, une fois | une confirmation par envoi | sans second compte : pas de second avis. Avec : autre session, outils installés deux fois |

La cloison enferme le **programme du fournisseur**, pas l'agent. Son démarrage est vérifié [L, document 20]. Qu'elle
cache ton dossier personnel reste [?] : l'essai avait été refusé par le contrôle automatique et je ne l'ai pas
retenté. Aucun programme qui lit les fichiers lui-même, Codex compris, ne doit être activé avant, même en `light`.

### Quatre questions séparées
| Question | Champ | Effet |
|---|---|---|
| Quelles barrières ? | `protection` (nouveau) | exige, n'ouvre jamais |
| Que contient-il ? | `confidentiality` | noms, conservation ; `confidential` interdit `light` |
| À qui est-il ? À quelle activité ? | `owner`, `organisation` | rapports, noms protégés, aucun droit |
| Qui reçoit quoi ? | `grants`, `deny` | seul `grants` ouvre, `deny` l'emporte |

`owner: client` avec `confidential` en `guarded` reste possible : `check` avertit, tu décides. C'est ce qui évite
d'imposer le second compte.

**Deux clients d'une même organisation** : une entrée par projet, jamais une pour le dossier commun. Avec le second
compte, un compte **par client confidentiel**, sinon l'un lit l'autre.

## Essais [V]
| Essai | Résultat |
|---|---|
| toutes les combinaisons de niveau, propriété, contenu, organisation et opération, sans accord | 270 refus sur 270 |
| un accord pour une opération | n'ouvre qu'elle : `account-read` n'ouvre pas `account-write` |
| même organisation : accord de A demandé par B, fichier de B donné depuis A, lien compris | refusés |
| `protection` absente, `light` avec `confidential`, mauvais compte | refusé |
| appel direct, clés en place | le programme voit **toutes** les clés |
| même programme par le lanceur | il voit seulement la sienne |
| faux modèle local, réseau coupé par `bwrap` | joint par une socket Unix, injoignable par un port local |

Ces essais prouvent la logique de décision. L'appel direct montre ce qui reste ouvert si un agent évite le lanceur.

## Clés laissées en place
Rien à supprimer ni à déconnecter. Ce que cela laisse ouvert, à accepter par écrit :
- un script, un Makefile ou un programme lancé sans le lanceur se sert de la clé, depuis n'importe quel projet du
  compte ;
- un agent peut lire un fichier de clé ou un compte connecté. Une règle `deny` sur ce fichier arrête l'outil Read, pas
  un programme ;
- la liste et le lanceur sont modifiables sous ton compte.

Réductions sans rien retirer, de ton côté : un plafond de dépense chez le fournisseur, une clé limitée si elle existe,
et des sessions client lancées sans les variables de clé.

**Limite du second compte** : il ne protège rien si ton compte habituel peut devenir administrateur sans mot de passe,
ou appartient à un groupe équivalent (`docker`, `lxd`). À contrôler avant de le créer. Les dossiers du second compte
doivent être fermés aux autres.

## Modèles auto-hébergés
Ce qui compte est **qui reçoit** : le même Qwen peut tourner chez son éditeur, un revendeur ou toi.

| Où | Externe ? | Pourquoi | Barrière | Niveaux |
|---|---|---|---|---|
| même machine | non | rien ne sort, si le serveur n'écoute que localement, sans modèle « cloud » ni journal envoyé | socket Unix et réseau coupé [V] | tous, avec accord ; l'exception pour `isolated` n'a pas été essayée |
| ton serveur, réseau local | non pour l'organisation, oui pour la machine | le contenu circule et reste dans ses journaux ; d'autres peuvent l'administrer | adresse fixe, chiffrement, authentification | `light`, `guarded` ; `isolated` avec l'accord du client |
| serveur loué | **oui** | l'hébergeur tient le disque et la mémoire, dans un pays et sous un contrat donnés | traité comme un fournisseur | comme un fournisseur |

L'accord reste nécessaire partout. Une adresse ne prouve pas l'endroit : un port local peut être un tunnel, une
adresse privée peut mener par VPN à un serveur loué. Le champ `place` est donc **ta déclaration**. Le lanceur peut
seulement refuser une contradiction visible. Ollama propose aussi des modèles « cloud » : le catalogue les compte
comme externes [L, `catalog.json`], l'adaptateur local doit les refuser.

## Fournisseurs nommés
Conservation, entraînement, sous-traitants et pays : **inconnus ici pour tous**, donc [?]. Tant qu'une ligne n'est pas
vérifiée, je conseille de la limiter à `light`.

| Fournisseur | Opérations | Ce qui part | Niveaux visés | Particularité |
|---|---|---|---|---|
| Context7 | `search` | une question, un nom de bibliothèque | `light`, `guarded` | question sans nom de projet ; ouvert aujourd'hui [L] |
| Codex | `review`, `generate` | fichiers et consigne | `light`, puis `guarded` | lit les fichiers lui-même : cloison indispensable |
| DeepSeek | `review` | consigne et fichiers | `light` | l'exécutant actuel lit tout ton compte [L] : adaptateur d'abord |
| Qwen, Kimi | `review`, `generate` | fichiers et consigne | `light` | deux adresses chacun au catalogue [L] : l'adaptateur en fixe une |
| Higgsfield | `generate`, `account-read`, `account-write` | consigne, images envoyées | `light` ; `guarded` si le client accepte l'usage de ses images | coût ; créer une identité ou un site est `account-write` |
| 21st | `search`, `generate` | question, ou description d'écran | `light`, `guarded` pour `search` | deux opérations, deux accords |
| Gemini, OpenAI, Mistral et autres | `review`, `generate` | fichiers et consigne | aucun avant son adaptateur | un revendeur ajoute un destinataire |
| Messagerie, agenda, fichiers, notes | `account-read`, `account-write` | l'agent reçoit le contenu du compte | `light`, `guarded` par `grants` | jamais `isolated` : un compte mélange les projets |

**Lire n'est pas écrire.** Chaque outil d'un connecteur est classé, un outil non classé est refusé. La barrière est la
liste admise : le jeton, lui, peut avoir le droit d'écrire chez le service [?].

## Format de la liste
Trois ajouts à la version 2 du document 20 : `protection`, `account` et `servers`.

```json
{"version": 2,
 "servers": [{"name": "atelier", "place": "machine", "socket": "~/exemple/modele.sock"}],
 "projects": [
  {"path": "~/exemple/boutique", "owner": "client", "confidentiality": "internal",
   "organisation": "Exemple SARL", "protection": "guarded",
   "grants": [{"provider": "codex", "operation": "review"},
              {"provider": "self:atelier", "operation": "review"}]}]}
```

- `account` : pour `isolated`, le nom du compte où les accords valent. C'est un garde-fou contre l'erreur. La vraie
  barrière est l'absence du projet et de la clé dans l'autre compte.
- **Compatibilité** : le nouveau code lit la version 1, sans aucun accord. L'inverse est faux : le code actuel refuse
  **en entier** une version 2, et une version 1 avec un champ en plus [V]. Il refuse alors aussi les questions [L].
  Donc le code d'abord sur chaque machine, la liste ensuite.
- **Migration** proposée : `personal` devient `light`, `client` devient `isolated`, sans accord. Tu relis.

## À vérifier avant le développement
1. La cloison cache-t-elle le dossier personnel ? Essai à autoriser par toi, sur un faux dossier.
2. Un hook `PreToolUse` peut-il demander une confirmation, même en mode automatique, selon le projet ? Sinon, la
   confirmation vaut pour tous les niveaux, `light` compris.
3. `claude` peut-il ignorer les serveurs MCP d'un dépôt et les connecteurs du compte au lancement ?
4. Par fournisseur : conservation, entraînement, pays, sous-traitants, différence entre compte et clé d'API, clé
   limitée ou plafonnée, droits de lecture seule d'un jeton.

## Tes décisions
| Question | Recommandation | Conséquence |
|---|---|---|
| Trois niveaux, ou six profils ? | **Trois** : les six ne donnent que trois jeux de barrières | un champ à remplir |
| Clés en place en `light` et `guarded` ? | **Oui**, risque accepté par écrit | un script peut les utiliser depuis tout projet du compte |
| Client confidentiel ? | **Aucun fournisseur supplémentaire** par défaut | pas de second compte à créer aujourd'hui |
| Second compte, si besoin ? | **Un par client confidentiel**, le projet y déménage | tes projets personnels ne changent pas |
| Context7 ? | **Accord `search` par projet** en `light` et `guarded` | une ligne par projet |
| Web dans un projet inconnu ? | **Confirmation** si une liste existe, comme aujourd'hui sans liste | une nouvelle machine reste utilisable |
| Premier fournisseur à adapter ? | **Codex, `review`, en `light`** | après l'essai de la cloison ; il sert de modèle aux autres |
