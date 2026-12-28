# Ce que l'historique public révèle

Bilan du 28 décembre 2026, demandé avec la validation du lot 1. Lecture seule : rien n'a
été réécrit ni retiré.

## Statistiques du chantier (`01-mesures.md`)

| Publié | Ce qu'on peut en déduire | Gravité |
|---|---|---|
| Totaux sur cinq semaines : sessions, agents, requêtes, outils | volume d'usage de l'outil | faible |
| Parts de coût par type d'agent, sans montant | organisation du travail | faible |
| Approbations et questions par jour, sur trois périodes datées | rythme d'activité à la semaine | moyenne |
| Heures d'attente cumulées, mention de nuits et d'absences | présence approximative, sans date précise | moyenne |
| Résultats des contrôles | qualité du premier jet | faible |

Absents : texte de conversation, nom de projet ou de client, chemin, identifiant, heure
individuelle, montant en argent.

## Le reste du dépôt, plus parlant que ces statistiques

| Publié | Portée |
|---|---|
| Date, heure et auteur de chaque commit | l'activité réelle à la minute, depuis le début |
| Adresses e-mail d'auteur | plusieurs adresses personnelles, sur presque tous les commits |
| Nom du dossier personnel | une centaine de commits, surtout dans `.claude/` |
| Identifiants de session ou chemin des transcripts de ce dépôt | une vingtaine de commits ; inutilisables sans la machine |

Vérifié : aucun dossier de transcripts d'un autre projet, et une ancienne archive de
l'historique ne contient que d'anciens prompts. Les secrets sont cherchés à chaque commit par
gitleaks ; l'historique complet n'a pas été repassé pour ce bilan.

**Non vérifié** : les noms de clients. Il faut la liste privée des projets, qui n'existe pas
encore. À refaire dès qu'elle sera remplie, avec `commit-check.sh range develop`.

## Solutions possibles

| Solution | Effet | Coût |
|---|---|---|
| 1. Ne rien réécrire, contrôler ce qui entre (lot 4) | arrête les ajouts, garde l'existant | nul |
| 2. En plus, retirer les lignes par période et les attentes de la version courante | la page ne les montre plus, l'historique oui | faible |
| 3. En plus, adresse d'auteur neutre pour les prochains commits | les anciennes restent | un réglage Git, par l'utilisateur |
| 4. Rendre le dépôt privé | tout l'historique sort du public, sauf copies déjà faites | un réglage du serveur ; perte de la diffusion |
| 5. Réécrire l'historique | retire vraiment les anciennes versions | élevé : toutes les branches et copies à refaire, références de commits des registres cassées |

**Recommandation : 1 et 2, puis 3 au choix.** Les statistiques du chantier ajoutent peu à ce
que les dates de commits disent déjà. La solution 5 ne se justifierait que si un nom de client
était trouvé, et seulement avec un accord explicite.
