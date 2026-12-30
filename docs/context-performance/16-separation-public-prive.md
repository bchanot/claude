# Séparer le public du privé (étude)

**Remplacée par `18-depot-prive-et-ecriture.md`.** Étude demandée le 30 décembre 2026. Rien n'est développé : la conception attend une
validation.

**But** : pouvoir publier l'environnement global sans montrer un projet, un client,
une activité professionnelle ou une information personnelle.

## Constat

- Le dépôt public mélange tout : code générique, réglages personnels, mémoire de
  travail, ressources professionnelles.
- `.claude/` compte 382 fichiers suivis sur environ 900 : journaux, décisions, plans,
  contrats. C'est de loin la première source d'exposition.
- Remplacer des noms après coup marche mal : le commit qui remplace montre l'ancien
  texte à côté du nouveau. **Il faut écrire au bon endroit dès le départ.**

## Sept espaces

| Espace | Contenu | Aujourd'hui | Proposé | Publié |
|---|---|---|---|---|
| Configuration générique | `lib`, `skills`, `agents`, `hooks`, `rules`, `templates`, docs | dépôt public | inchangé | oui |
| Préférences personnelles | modèle, thème, effort, notifications | `settings.json` versionné | fichier réel, base et préférences fusionnées (piste A de `12-reglages.md`) | non |
| Mémoire technique anonymisée | leçons utiles à tous, sans projet | mêlée aux registres | registres publics, une entrée à la fois, après accord | oui |
| Mémoire globale privée | journal, décisions, blocages, tâches, plans, contrats de ce chantier | dépôt public | dépôt privé séparé | non |
| Mémoire d'un projet | registres de ce projet | dépôt du projet | inchangé | selon le projet |
| Ressources professionnelles | charte, logo, adresse, modèles de livrables | dépôt public | dossier privé, désigné par un réglage | non |
| Mesures locales | compteurs, durées, liste privée | hors dépôt (lot 4) | inchangé | non |

## Où ranger la mémoire de travail

| Piste | Pour | Contre |
|---|---|---|
| **A. Dépôt privé séparé, relié à `.claude/`** | sauvegardé, historique complet, plus rien à filtrer ; les skills gardent leurs chemins | un second dépôt à envoyer ; hooks et worktrees à vérifier |
| B. Dossier local, ignoré par Git | très simple | pas de sauvegarde, invisible depuis un worktree |
| C. Tout garder public, filtré à l'écriture | rien à déplacer | un oubli est publié aussitôt ; le contexte technique reste visible |

**Recommandation : A pour la mémoire de travail, C pour les seules leçons
publiables.** À essayer d'abord sur une copie : worktrees, envoi automatique, hook de
commit, `/orchestrate`, `/reconcile`, installation sur une seconde machine.

## La confidentialité dès l'écriture

La destination décide de la règle, avant que le texte existe :

| Destination | Règle |
|---|---|
| dépôt public | aucun nom protégé, chemin personnel ni détail qui désigne ; refus à l'écriture |
| dépôt privé du projet dont on parle | son nom est permis, pas celui des autres |
| mémoire globale privée | désignation durable, jamais un secret |
| destination inconnue | la règle la plus stricte |

- **Journal, décisions, apprentissages, blocages** : `lib/memory.sh` est le seul à les
  écrire. Il lit la liste privée et refuse avant d'écrire, avec les règles du lot 4.
- **TODO, plans, contrats** : aucun rédacteur unique. Les skills passent par
  `lib/contract-interview.md` et `lib/capitalize-commit.md` : la consigne va là, une
  seule fois, et le contrôle avant commit reste la seconde barrière.
- **Désignations** : une par projet, tirée au hasard, tenue dans la liste privée.
  Celles qui figurent déjà dans l'historique public ne servent plus : leur
  correspondance y est lisible.

## Ressources professionnelles

Le script des livrables accepte déjà un dossier de charte (`BRANDING_DIR`), mais y
cherche deux noms de fichiers fixes, et l'adresse du logo est écrite dans le code.
1. Des noms neutres (`brand.css`, `template.html`) et une charte de démonstration dans
   le dépôt.
2. La vraie charte dans un dossier privé, désigné par un réglage privé.
3. Charte privée absente : le script le dit et s'arrête. Il ne livre jamais un document
   à un client avec la charte de démonstration.

**Preuve exigée** : le même livrable, avant et après, donne un HTML identique octet
pour octet et un PDF identique à l'œil.

## Nom de branche propre à une entreprise

Le mode « fork d'éditeur » reconnaît un nom de branche fixe, présent dans les hooks de
tous les dépôts. Le rendre réglable demande de garder l'ancien nom reconnu, sinon les
dépôts existants perdent leur protection. À traiter à part.

## Acceptation

- Un clone neuf, dans un dossier personnel vide, s'installe et passe ses tests sans
  aucun fichier privé.
- La recherche des noms de la liste privée dans la version publiée donne zéro.
- Une entrée fictive avec un nom protégé est refusée au moment de l'écriture.
- Les livrables clients sont inchangés.
- Aucun historique réécrit, aucun fichier privé perdu.

## Découpage proposé

| Étape | Effort | Dépend de |
|---|---|---|
| a. Refus à l'écriture dans `lib/memory.sh`, consigne pour les autres textes | S | 4 |
| b. Préférences hors du dépôt | S | rien |
| c. Charte dans un dossier privé | S | rien |
| d. Mémoire de travail dans un dépôt privé | M | a, essai sur copie |
| e. Nom de branche réglable | S | rien |

## Décisions attendues

1. La mémoire de travail : dépôt privé séparé (A), ou autre piste.
2. Le `.claude/` déjà public : le laisser tel quel, ou le retirer de la version
   courante une fois copié en privé. L'historique, lui, resterait.
3. L'ordre des étapes.
