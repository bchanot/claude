# Vague 1 : suivi et briefs

Point de reprise de la vague. Accord de départ donné le 28 décembre 2026 : développer,
tester, faire relire. Il ne couvre ni fusion, ni changement d'un réglage actif, ni
installation ou activation d'un fournisseur, ni modification de `main`.

## Suivi

| Lot | Workflow | Branche | État |
|---|---|---|---|
| 2 | `/ship-feature`, session indépendante | `feature/advisor-removal` | session lancée, attend un accord de lecture de l'utilisateur |
| 3 | `/ship-feature`, par `/orchestrate` | `feature/provider-gate` | conception écrite, attend l'accord |
| 4 | `/ship-feature`, par `/orchestrate` | `feature/measures-retention` | conception écrite, attend l'accord ; purge native essayée (`13-purge-native.md`) |
| 20 | `/bugfix`, par `/orchestrate` | `bugfix/floor-guard-clear-text` | attend une place |

Trois lots actifs au plus, la session du lot 2 comprise. Pour reprendre : lire ce
fichier, puis `/orchestrate status` (lots 3, 4, 20) et la session du lot 2.

## Référence du lot 1

Recalcul fait depuis la seule copie sauvegardée, accès aux transcripts bloqué et
compté : 15 résultats sur 15 identiques, aucun accès tenté. **Limite** : le relevé
lui-même et quatre sorties annexes (attentes d'Advisor, hooks, infrastructure, liste
des cas) demandent les transcripts d'origine. Ils sont conservés tels quels.

## Règles communes

- Documents du chantier : ils ne sont que sur `chore/context-performance-audit`. Les
  lire par `git show chore/context-performance-audit:docs/context-performance/<fichier>`.
- Fiche du lot dans `06-roadmap.md` : contenu, acceptation, risques.
- Dépôt public : aucun transcript, nom de projet privé, chemin personnel, horaire
  individuel, identifiant ou secret. Les mesures détaillées restent locales.
- `settings.json` : aucun lot ne le modifie avant que son diff exact soit montré et
  accepté. Il porte des réglages personnels non enregistrés, à préserver.
- Un refus est rapporté avec sa commande, jamais rejoué autrement.
- Questions groupées, et seulement celles que l'utilisateur doit trancher.
- Bilan de chaque lot : ce qui change, mesures avant et après, écarts, critères non
  satisfaits gardés comme tels, risques restants.

## Fichiers réservés

| Lot | Écrit | Ne touche pas |
|---|---|---|
| 2 | consignes, skills, agents, hook et tests d'Advisor, `lib/memory-feedback/`, `mods/model-router`, `CLAUDE.global.md`, `settings.json` (après accord) | fichiers nouveaux de 3 et 4, `lib/floor-guard.sh` |
| 3 | hook et lanceur nouveaux, leurs tests, `skills/deepseek-delegate` | tout ce que cite la ligne du lot 2 |
| 4 | extracteur, conservation, contrôle avant commit, leurs tests | idem ; `/bugfix` et `lib/memory-feedback` après la fusion de 2 |
| 20 | `lib/floor-guard.sh` et sa suite | tout le reste |

`README.md`, `CHANGELOG.md`, `ARCHITECTURE.md`, `USAGE.md`, `doctor.sh`, `link.sh`, `Makefile` :
le lot 2 y change seulement ce qui parle d'Advisor ; les autres rendent leurs lignes,
écrites après la fusion.

## Lot 2 : fin d'Advisor et relecture des constats rejetés

Lire aussi `03-advisor.md` et `08-orchestrate.md` (relecture bornée).

1. **Avant toute modification d'un test**, présenter la liste nominative : test,
   retiré, remplacé ou réécrit, raison, ce qui couvre encore la garantie. Suites
   concernées au premier relevé : `subagent-advisor`, `plan-challenger`,
   `loops-light`, `orchestrate-skill`, `session-banner`, onze tests
   du routeur, `lib/memory-feedback/{advisor,reader}.test.ts`. Ne pas confondre l'outil
   Advisor, l'agent `plugin-advisor` (qui reste) et le mot `advisory`.
2. Aucune baisse silencieuse : chaque endroit où Advisor était appelé a une ligne
   disant ce qui contrôle encore ce moment, ou que plus rien ne le contrôle.
3. Relecture obligatoire et bornée d'un constat majeur rejeté, avec trace.
4. Aucune nouvelle dépendance à Advisor. La configuration marche avant et après le
   5 janvier. Tant que le lot n'est pas fusionné, les consignes en place s'appliquent.
5. BDR-150, 155, 158, 165 : révision proposée, écrite après accord.
6. **Économie nette** : coût des appels supprimés, moins celui des relectures
   ajoutées. Estimation avant, protocole de mesure après, mêmes définitions que la
   référence.

## Lot 3 : barrière des fournisseurs externes

Lire aussi `10-chemins-externes.md`. Aucun fournisseur installé, activé ou appelé :
faux programmes et faux serveur local seulement. Projet inconnu traité comme client.
Un dépôt peut restreindre, jamais autoriser. Le raccordement à `settings.json` attend
la fusion du lot 2 et un accord sur le diff. Les trous restants sont publiés.

## Lot 4 : mesures et conservation

Extracteur sans texte, retrouvant la référence du lot 1 ; classement personnel,
client, inconnu ; purge limitée à ses propres fichiers, simulée d'abord ; contrôle
avant commit des informations issues des mesures. Aucune durée n'est présentée comme
garantie tant que les essais sur sessions factices ne la démontrent pas : session
longue, session inactive, sous-agents, projet client. L'extracteur reprend l'idée du
recalcul isolé fait pour la référence.

## Lot 20 : contenu déchiffré de floor-guard

Première entrée prioritaire du TODO, puis vitesse et mémoire. Chaque détection
existante gardée ; comparaison avant et après sur l'historique réel.

## Étude : préférences et configuration partagée

Menée hors des lots, sans rien changer. Résultat attendu avant la fusion du lot 2.
