# Une version de configuration par session : essais complémentaires

Suite de `17-configuration-par-session.md` (lot 18), essais des 30 et 31 décembre 2026.
Rien n'est développé ni activé.

Conditions : Claude Code 2.1.358, Linux, faux serveur local, sans réseau, dossiers et
données inventés. Aucune vraie connexion n'a été lue, copiée ni cherchée. Sauf mention
contraire, chaque résultat est vérifié : observé ici, en un passage, sur des sessions
pilotées par programme (`claude -p`). « À vérifier » : pas encore montré.

## Verdict

La méthode tient sa promesse principale : une session garde sa version pendant que la
configuration commune change, agents, hooks, worktrees, compaction et reprise compris.

Elle n'est pas prête à être activée. Trois défauts sont à traiter avant :

1. **Une version qui disparaît enlève les protections, sans blocage.** Les refus et les
   hooks cessent, et remettre le dossier ne les rétablit pas dans la session ouverte.
2. **Un `settings.json` mal formé enlève aussi toutes les protections.** Cela vaut déjà pour
   ta configuration actuelle.
3. **Partager la connexion par un lien sépare les verrous de renouvellement.** Deux versions
   pourraient renouveler la même connexion en même temps. L'effet réel est à vérifier.

## Les douze points

| Point | Résultat | Ce qui a été observé |
|---|---|---|
| 1. Stabilité pendant la session | **montré** | 8 tours, base commune changée entre chaque tour, une compaction : 20 éléments suivis, une seule version vue |
| 2. Agents et sous-agents | **montré** | agent au travail, agent de fond, agent lancé par un agent : textes, scripts et refus de leur version |
| 3. Hooks et scripts | **montré** | 9 événements, tous sur la bonne version ; un `claude -p` lancé par la session hérite du dossier |
| 4. Worktrees | **montré** | `--worktree`, agent isolé, reprise depuis le worktree ; la configuration du projet vient du worktree |
| 5. Plugins et skills | **en partie** | skills et mods figés ; plugin installé figé jusqu'à la reprise seulement |
| 6. Interruption et compaction | **montré** | arrêt brutal pendant une commande, puis pendant un résumé ; reprise, fork, version réexportée |
| 7. Sessions à distance | **non testable ici** | il faut ta connexion et une autre machine, voir `24-procedure-connexion.md` |
| 8. Partage de la connexion | **en partie** | avec une identité inventée : le lien est lu, mais les verrous sont séparés |
| 9. Renouvellement | **non testable ici** | il faut le vrai serveur de connexion ; seule la place du verrou est connue |
| 10. Préférences personnelles | **montré, avec un choix à faire** | un lien vers la version échoue, un vrai fichier convient |
| 11. Corrections de sécurité | **montré, avec une condition** | refus actif dès la commande suivante, dans deux versions ouvertes |
| 12. Nettoyage | **montré** | la règle ci-dessous garde chaque version utile dans les états essayés |

Témoin rejoué : deux sessions, deux versions, même résultat que le document 17.

## Ce qui échoue ou surprend

### Version retirée sous une session ouverte

| Moment | Refus | Script de garde |
|---|---|---|
| avant | bloque | bloque |
| dossier retiré | **laisse passer** | **laisse passer** |
| dossier remis, puis `settings.json` réécrit | **laisse passer** | laisse passer (essayé juste après la remise) |
| session reprise | bloque | non essayé |

Reprendre une session dont la version manque démarre aussi, sans aucun hook. Le lanceur doit
donc réexporter la version, ou refuser de partir.

### `settings.json` mal formé

Le programme ignore tout le fichier : refus et hooks disparaissent, dans la session ouverte
comme dans une nouvelle. Une session neuve l'annonce au départ. Réparer le fichier rétablit
les refus. L'outil d'ajout urgent doit donc écrire à côté, contrôler, puis remplacer d'un coup.

### Plugins

- Un plugin copié dans le cache garde son ancienne version dans la session ouverte, même
  après compaction. **Une reprise prend la nouvelle**, quelle que soit la version de
  configuration.
- Un plugin d'une place de marché locale est lu sur place : son script de hook change
  aussitôt sous une session ouverte.
- `plugin install` écrit dans `settings.json`. Si ce fichier est un lien, **la version
  elle-même est modifiée** pour toutes ses sessions.
- Un dossier `plugins` commun par lien fonctionne, même après le retrait du dossier de la
  version qui avait fait la mise à jour.

### État commun relié

Avec 16 écritures lancées ensemble dans `.claude.json`, six fois de suite, un seul dossier en
garde toujours 16. Deux dossiers reliés au même fichier en gardent de 11 à 16.
Le verrou est posé dans le dossier de chaque version. Le fichier est resté lisible. Cet essai
est volontairement brutal, mais la perte existe.

### Connexion

- Avec un lien, le verrou de renouvellement se pose dans le dossier de la version.
- Avec la variable `CLAUDE_SECURESTORAGE_CONFIG_DIR`, il se pose dans le dossier commun,
  comme aujourd'hui. Cette variable n'a pas été trouvée dans la documentation : ne pas
  s'appuyer dessus sans réponse officielle.
- Une déconnexion faite dans une version retire son lien et laisse le fichier commun. Elle
  essaie aussi d'annuler la connexion auprès du serveur. Avec la vraie, **elle pourrait donc
  déconnecter toutes les sessions** (à vérifier, et surtout à ne pas essayer).

## Préférences : trois montages

| Montage | Choix `/model` | Refus urgent | Limite |
|---|---|---|---|
| lien vers la version | **modifie la version** | reçu | à écarter |
| **vrai fichier : base et préférences** | écrit dans ce fichier, version intacte, refus urgent gardé | reçu | choix à reporter vers les autres versions |
| préférences par `--settings` | non essayé | reçu | un `claude -p` enfant ne les reçoit pas ; une reprise sans l'option perd les variables, dont le seuil de compaction |

Je conseille le vrai fichier, un par version. Les sessions déjà ouvertes gardent leur modèle
quand une voisine en change. Le report d'un choix vers tes préférences reste à concevoir :
montrer l'écart au lancement suivant, puis te demander.

## Correction de sécurité : active quand ?

| Correction | Active |
|---|---|
| refus ajouté | commande suivante, même au milieu d'un tour et dans un agent déjà parti |
| script de hook corrigé | appel suivant (document 17) |
| consigne de `CLAUDE.md` | après compaction ou reprise |
| commande déjà lancée | jamais : il faut l'arrêter |
| plugin | reprise ou redémarrage |

Elle doit viser le `settings.json` réellement lu par chaque version, pas seulement l'export.

## Règle de nettoyage

Une version part seulement si **toutes** ces conditions sont vraies :

1. Elle n'est pas la version courante, et son dernier lancement date de plus de 24 heures.
2. Le verrou pris par le lanceur est libre.
3. Aucune fiche `sessions/<pid>.json` ne désigne un processus vivant (numéro et heure de
   départ). Une session de fond au repos compte comme vivante.
4. Aucune conversation encore reprenable ne l'a utilisée, **même une seule fois**. Après une
   reprise sur une version B, l'ancien texte nomme encore les scripts de la version A.
5. Tout s'est lu sans erreur. Au moindre doute, on garde.

Le registre est tenu par un hook `SessionStart` : il a vu départ, reprise, `/clear` (qui
change l'identifiant) et session de fond. La durée de reprise suit le réglage natif de
conservation, 30 jours dans l'essai.

Le nettoyage prend le verrou exclusif, déplace la version dans une corbeille, et ne supprime
qu'ensuite. Le lanceur prend le verrou partagé **avant** de regarder si la version existe.
Simulation de 300 départs contre 300 nettoyages : aucune session sans version. États essayés :
ouverte, suspendue, tuée, reprise ailleurs, ancienne, de fond. Le délai de 24 heures est un
conseil, non essayé.

## Ce qui reste

| Classe | Élément |
|---|---|
| Bloquant avant fusion | écriture contrôlée de `settings.json` ; refus de partir si la version manque ; vrai fichier de réglages ; règle de nettoyage testée |
| Bloquant avant activation | connexion et renouvellement réels (`24-procedure-connexion.md`) ; essai interactif d'une journée |
| Limites à accepter | plugin mis à jour à la reprise ; écritures simultanées dans `.claude.json` ; textes de projet qui nomment `~/.claude/lib` et suivent la version commune |
| Plus tard | macOS, autre machine, report des choix de l'interface |

L'export du `develop` actuel passe encore : 614 chemins réécrits, 140 scripts sans erreur de
syntaxe. Une règle de permission qui nommerait un chemin réécrit ne bloquerait plus l'ancienne
forme (vérifié). Aucune de nos règles n'est dans ce cas aujourd'hui ; un test doit le garantir.
