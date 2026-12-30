# Lot 4 : mesures et conservation (conception)

**But** : des mesures fiables, sans texte, gardées localement, dont rien ne passe dans le dépôt public.

## Conception

1. **Un outil** `lib/measures/` : `collect`, `report`, `purge`, `check`. Dossier de sortie hors dépôt, droits réservés. Refus d'écrire dans un dépôt Git.
2. **Sans texte et sans nom** : seuls passent les noms d'agents, de skills et d'outils connus de ce dépôt. Tout autre nom devient `autre`. L'ancien relevé laissait passer ces noms.
3. **Projets** : classe lue dans `~/.claude/project-policy.json` (format du lot 3). Non listé : client. Un client reçoit un identifiant tiré au hasard, gardé à part.
4. **Prix** : table datée. Un modèle inconnu est signalé et compté à part ; aujourd'hui il est compté au prix d'Opus.
5. **Référence** : le calcul doit redonner les indicateurs du lot 1 à l'identique. L'extraction est comparée tout de suite, tant que les transcripts existent.
6. **Conservation des mesures** : 12 mois et 200 Mo au plus. La purge ne connaît que les fichiers de l'outil, montre sa liste, puis attend un ordre.
7. **Transcripts** : l'outil n'en supprime aucun. Il signale les données client plus vieilles que 7 jours que la purge native laisse, tu décides. Une suppression automatique dans une session active serait trop risquée.
8. **Contrôle avant commit**, actif dans ce dépôt seulement, par un réglage local de Git. Il s'ajoute à la détection de secrets et ne remplace rien.
9. **Suivi des défauts** : `/bugfix` note le commit d'origine, après la fusion du lot 2. `lib/effort-audit.py`, dont le calcul est faux entre modèles, est alors retiré.

## Contrôle avant commit

| Information ajoutée | Partout | Dans `.claude/` |
|---|---|---|
| Identifiant de session ou d'agent, extrait de transcript, chemin des transcripts ou de la référence | refus | refus |
| Nom d'un projet client ou non listé | refus | refus |
| Dossier personnel complet (`/home/<nom>`) | refus, écrire `~` | avertissement |
| Heure individuelle | refus | avertissement |
| Secret, transcript brut, conversation privée, donnée client, information personnelle sensible | refus | refus |

Sur 342 commits récents, 30 ajoutent une de ces formes, surtout dans `.claude/`. Validé le 28 décembre : avertissement dans `.claude/` pour ces deux lignes, refus ailleurs. Deux niveaux seulement, bloquant et informatif ; un avertissement n'interrompt jamais. Les fausses alertes sont comptées sur l'historique réel avant activation. Liste privée absente : refus, avec la commande pour la créer. Une ligne légitime s'autorise au cas par cas dans un fichier relu.

Limites publiées : messages de commit, commits de fusion et contenu déjà public ne sont pas contrôlés par ce hook.

## Conservation, validé le 28 décembre

7 jours pour tous les projets, aucune exception locale à 30 jours. Cette durée n'est pas une garantie de suppression : la documentation le dit. L'outil détecte et signale les dépassements. Il ne supprime aucun transcript natif. But à terme : garder durablement les mesures anonymisées et les connaissances utiles dans la mémoire, et peu de conversations brutes.

## Preuves

Phrases témoins, vieux et nouveaux formats, modèle inventé, double calcul, essais de purge en dossier jetable, rejeu de l'historique réel pour compter les fausses alertes, essais de la purge native en bac à sable.
