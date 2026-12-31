# Vague 2 : dépendances, fichiers partagés, parallélisation

Carte du 30 décembre 2026. Les fichiers viennent des études 15 à 20 et du plan du lot 2.
Chaque lot refait ce relevé à son départ.

## Ce qui dépend de quoi

```mermaid
flowchart LR
  C[C run-reconcile, base verte] --> B5
  A[A hooks Git et clés] 
  FG[B floor-guard] --> B5
  PR[P Préférences : fichier réel] -->|avant la fusion| L2[2 Fin d'Advisor]
  L2 --> C2[Clés personnelles retirées de la base]
  G[G Ressources pro]
  PR --> L18[18 Version par session]
  L2 --> B5[5 Banc de qualité]
  L2 --> L7[7 Routage exact]
  L2 --> S4[Suite du lot 4]
  D[D Noms privés] --> A15[15A Confidentialité à l'écriture]
  A15 --> DP[Dépôt privé, migration]
  C2 --> DP
  A --> DP
  D --> L3B[3B Développement, vague 3]
  L2 --> L3B
  M4[4 Mesures, fait] --> E6[6 Étude des attentes]
  E6 --> L6[6 Développement, vague 3]
```

Une flèche veut dire « fusionné avant ». La conception d'un lot n'attend jamais.

## Fichiers partagés

| Fichier | Lots | Règle |
|---|---|---|
| `settings.json` | 2, P, 3B, 6 | un seul à la fois. P ne le modifie pas ; 2 d'abord, puis le retrait des clés personnelles : faits ensemble, ils donnent un conflit |
| `CLAUDE.global.md`, `lib/effort-shift.md` | 2, 7 | 7 après 2 |
| `mods/model-router` | 2, 7, 18 (un chemin) | 2, puis 7, puis 18 |
| skills de workflow, `lib/challenge-plan.md`, `lib/verify-secure-loop.md` | 2, suite du lot 4 | l'un après l'autre |
| `lib/contract-interview.md`, `lib/capitalize-commit.md` | 15A | aucun conflit prévu avec 2 |
| `lib/project_policy.py` | D, 15A, 3B | D, puis 15A, puis 3B |
| `link.sh`, `doctor.sh`, `lib/profile.sh` | P, 18, dépôt privé | P, puis 18 |
| `lib/gitflow.sh` | A, dépôt privé | A d'abord |
| `lib/floor-guard.sh` | B | seul |
| README, USAGE, ARCHITECTURE, CHANGELOG, TODO, registres | tous | écrits après chaque fusion |

## Ce qui peut avancer en même temps

Trois lots de développement actifs au plus. Un lot qui attend seulement ta réponse rend sa
place. Une seule suite de tests complète à la fois.

| Moment | En parallèle | Fusion |
|---|---|---|
| **1. Dès ton accord** | lot 2 · A, hooks Git · C, puis P ou B | C, A, P et B dès qu'ils sont prêts ; P avant 2 |
| **2. Une place libre** | D, puis 15A · G, ressources pro | à la suite |
| **3. Lot 2 fusionné** | 5 · 7 · 18, si P est fusionné | 7 avant 18 |
| **4. Fin de vague** | dépôt privé, sur une copie d'abord · suite du lot 4 | migration sur ton accord explicite |

Le moment 2 n'attend pas la fin du moment 1 : dès qu'une place se libère, le lot suivant part.

Sans agent de développement, à tout moment : étude des attentes (lot 6) avec les mesures
locales, essais du lot 18 avec ta vraie connexion, que tu lances.

**Proposé le 31 décembre 2026, à valider** (`29-retour-terrain-orchestrate.md`) : après la fusion
du lot 2, le 6a (refus : diagnostic, doctrine, prévention), puis le 9a (contrat enregistré dès sa
validation). Ils touchent les mêmes textes de workflow, donc l'un après l'autre.

## Points de blocage

- **Fusions du lot 2, de 7 et de A** : elles changent des consignes ou des hooks actifs.
  Sessions au repos, et aucune orchestration ouverte pour le lot 2. C, B et D changent
  des scripts : même règle de repos.
- **P et 18** changent l'installation : essai sur une copie, retour arrière essayé avant.
- **3B** : rien de branché avant sa liste de conditions.
- **Ta relecture** reste le facteur limitant : les décisions sont groupées, une fois par moment.
