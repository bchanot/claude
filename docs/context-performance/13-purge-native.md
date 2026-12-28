# Purge native des transcripts : essais

Claude Code 2.1.358, Linux, 28 décembre 2026. Sessions factices de deux projets, dans
un bac à sable sans réseau, avec un faux serveur local. Un essai par réglage, une
seule machine : à refaire à chaque version importante.

## Quand

Un seul nettoyage par essai, dix minutes environ après l'ouverture d'une session
interactive. Une session courte sans interface n'a rien nettoyé. Un témoin daté laisse
penser à un passage par jour au plus (non essayé). **Sans session ouverte assez
longtemps, rien n'est purgé.**

## Ce qui part, avec 7 jours

| Cas | Résultat |
|---|---|
| Session récente | gardée |
| Session inactive depuis 10 ou 40 jours, agents compris | purgée |
| Session inactive depuis 10 jours, agent modifié hier | purgée en entier |
| Session active, rapports d'agents de 20 jours | **gardés** |
| Session active, sorties d'outils de 20 jours | purgées |
| Session au contenu vieux de 40 jours, fichier modifié aujourd'hui | gardée |
| Mémoire native du projet | gardée |

L'âge est celui du fichier principal de la session, pas celui de son contenu.

## Durée par projet : ne sépare rien

| Réglage utilisateur | Réglage local du projet ouvert | Durée appliquée à **tous** les projets |
|---|---|---|
| 7 | aucun | 7 |
| 7 | 30 | 30 |
| 30 | 7 | 7 |

Le nettoyage suit le réglage de la session qui le lance et l'applique partout. Donner
30 jours à un projet personnel garderait donc aussi les transcripts clients 30 jours,
selon la première session ouverte dans la journée.

## Conséquences

1. **7 jours pour tous**, comme prévu quand la séparation n'est pas fiable. Aucun
   projet ne doit porter de durée plus longue dans ses réglages locaux.
2. « 7 jours » n'est pas garanti : session active, ou aucune session ouverte assez
   longtemps. Le lot 4 signale ce qui dépasse.
3. Garder 30 jours un projet personnel demanderait une copie privée à part, faite par
   l'outil : à décider plus tard, si le besoin est réel.

**Non expliqué** : une session réelle inactive depuis plus de deux mois est toujours là.
