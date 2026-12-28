# Architecture cible

Validée le 28 décembre 2026. Rien n'est commencé.

## Principe

Garder le noyau, clarifier quatre frontières, ajouter le minimum. Le chef de
chantier reste une session Claude Code. Il n'y a pas de second orchestrateur.

```mermaid
flowchart TB
  subgraph Local[Noyau local, déterministe]
    P[Politique: permissions, hooks, fournisseurs autorisés]
    C[Contrats, preuves, journal des ajustements]
    J[Mesures sans texte]
    I[Index mémoire reconstructible]
  end
  M[Chef de chantier Claude] --> W[Workflows et lots]
  W --> E[Exécutants typés]
  W --> V[Contrôles obligatoires]
  M --> Q[Consultation]
  Q --> A1[Agent Claude neuf]
  Q --> A2[Codex, si autorisé]
  Q -.plus tard.-> A3[Modèle local]
  P -.filtre.-> M
  P -.filtre.-> E
  P -.filtre.-> Q
  C --> V
  V --> J
  Q --> J
  J -->|observation| T[Rapport local]
  I --> M
  R[Registres Markdown] --> I
```

## Les quatre frontières

| Frontière | Règle |
|---|---|
| Autorisation et avis | une permission vient de l'utilisateur ou d'une règle ; jamais d'un agent, d'un conseiller ou d'une mémoire |
| Contrôle et consultation | un contrôle est obligatoire et peut bloquer ; il ne dépend d'aucun fournisseur en plus de Claude. Une consultation donne un avis : son absence ne bloque pas, sauf à poser une question quand le risque est haut |
| Source et index | les registres Markdown font foi ; tout index s'efface et se reconstruit |
| Détail et agrégat | le détail reste local ; seuls des agrégats relus peuvent être versionnés |

Tout rejet d'un constat majeur par la session principale est un contrôle
obligatoire, borné : une relecture par constat (`08-orchestrate.md`).

## Composants

| Composant | Sort | Changement |
|---|---|---|
| Hooks, permissions, gitflow | gardés | aucun affaiblissement |
| Contrats, vérificateur, sécurité, contradicteurs | gardés | contrat vérifié avant exécution, sans Advisor |
| `/orchestrate` | gardé | parallélisme selon la charge, budgets |
| Routeur | simplifié | route conservée jusqu'au réveil, réponse exacte, moins de phases |
| Advisor | retiré | consultation indépendante du fournisseur |
| `deepseek-delegate` | généralisé | devient un adaptateur parmi d'autres, avec ses protections actuelles et l'accord par projet qui lui manque |
| Codex dans gstack | fermé | tout appel direct est refusé ; un seul chemin, le lanceur |
| Mémoire | étendue | niveaux, magasin privé, recherche améliorée si le banc d'essai le justifie |
| Mesures | nouveau, petit | extracteur sans texte, conservé 12 mois |
| Règle d'autonomie | nouvelle | une seule règle citée partout |

## Adaptateur de fournisseur

Un adaptateur déclare ce qu'il garantit. Le lanceur refuse ce qui manque.

| Garantie exigée | Pourquoi |
|---|---|
| aucun outil, ou isolement du système vérifié | un agent externe n'hérite d'aucune protection de Claude Code, et un dossier vide n'empêche pas de lire ailleurs |
| projet autorisé, vérifié par le lanceur | interdit par défaut, quelle que soit la skill qui appelle |
| environnement construit depuis une liste d'autorisés | aucun secret transmis par oubli |
| délai et arrêt de tout le groupe de processus | aucune attente infinie |
| résultat structuré et code de sortie vérifié | une réponse vide n'est pas un succès |
| consommation relevée, ou « inconnue » | budget et comparaison |

**Développer avec l'un, vérifier avec l'autre** : le vérificateur reçoit le
contrat et le diff, jamais l'historique. Au début, un fournisseur externe ne fait
que relire. Lui laisser écrire du code demandera un worktree isolé et tous les
contrôles habituels : c'est une étape distincte.

## Mode strictement local

Claude Code dépend d'un modèle distant : **un chantier piloté par Claude n'est
jamais strictement local.** Deux niveaux honnêtes :

| Niveau | Fonctionne | Ne fonctionne pas |
|---|---|---|
| Aucun fournisseur en plus de Claude | tout, sauf conseillers externes | rien d'autre |
| Strictement local | hooks, tests, gitflow, contrats par script, recherche dans la mémoire, conseiller local lancé à la main, sur une machine assez grande | chef de chantier, skills, agents, contrôle automatique des permissions, tri du rappel par Haiku |

Brancher Claude Code sur un modèle local par une passerelle n'est pas pris en
charge par Anthropic (BDR-156). Un vrai mode local suppose un autre outil : à
étudier à part, hors de cette première version.

## Migration et retour arrière

- Chaque lot a sa branche, ses tests et un interrupteur. Couper l'interrupteur
  rend le comportement précédent, sans migration de données.
- Une nouvelle voie tourne d'abord en observation, à côté de l'ancienne.
- L'intégration se fait entre deux sessions tant que la configuration est
  partagée par toutes les sessions ouvertes.
- Advisor fait exception : il n'y a pas de retour arrière durable.

## Stratégie de mesure

1. **Rejeu gratuit** : toute règle est d'abord testée sur les mesures figées.
2. **Avant et après, par chantier** : première passe, durée réelle, interruptions,
   coût d'une fonctionnalité terminée, défauts après fusion (sans référence
   aujourd'hui : relevé à partir du lot 4).
3. **Essais payants** : seulement sur accord, avec un plafond annoncé.
4. **Critère d'arrêt** : une baisse des défauts connus retrouvés sur le banc annule
   le changement, une hausse des défauts après fusion le suspend, même si le coût
   baisse (`09-qualite.md`).
