# Synthèse de l'audit

Phase 1 : audit et conception. Rien n'a été développé, installé ni réglé.
Détail : mesures (01), routage (02), Advisor (03), audit (04), architecture (05),
roadmap (06), contexte (07), `/orchestrate` (08), qualité (09), chemins externes (10).

## En bref

Le noyau est bon : contrats, contrôles indépendants, gitflow, hooks, registres.
Trois choses coûtent sans rapporter assez : Advisor, les reprises dues à des
contrats imprécis, et le contexte transporté. L'attente des approbations a été la
plus grosse perte de temps (312 heures d'horloge) ; l'essentiel est déjà corrigé, il
reste de rares attentes très longues. Une deviendra dangereuse le jour où
Codex sera installé : aucune règle par projet ne protège l'accès aux fournisseurs
externes.

## Causes

| Constat | Cause | Statut |
|---|---|---|
| L'effort demandé ne s'applique pas | l'API attend une entrée nouvelle, et notre routeur efface la demande en fin de tour | démontré, 22 cas sur 224 inexpliqués |
| Advisor pèse 29 % du coût estimé | il relit tout l'historique, sans cache | démontré |
| Advisor améliore les résultats | aucune baisse visible sans lui, groupes non comparables | **non établi** |
| 52 % des premières vérifications échouent | surtout de vrais défauts, parfois un critère invérifiable | probable, une cinquantaine lus |
| Les agents génériques partent avec 28 000 tokens de trop | liste des skills et des agents | démontré pour l'essentiel |
| Des agents attendent des heures | une approbation demandée, personne devant l'écran | attente démontrée, absence probable |
| Le rappel mémoire manque sa cible | demandes en français, registres en anglais | probable, 36 cas |
| Un seuil de compaction d'un million coûte plus cher | rejeu : environ 30 % de plus pour la session principale qu'au seuil natif | estimé ; effet sur la qualité inconnu |

## Redondances et incompatibilités

| Sujet | Problème | Sort proposé |
|---|---|---|
| Codex dans gstack, `deepseek-delegate`, plugin officiel | trois chemins vers l'extérieur, aucun ne vérifie le projet | un seul lanceur, refus des appels directs |
| Contrôle de fin de tour du plugin Codex | boucle possible, contraire à nos boucles bornées | ne pas l'activer |
| Advisor dans des contrôles déjà indépendants | double avis | retirer |
| `lib/effort-audit.py` et le nouvel extracteur | deux calculs de coût, dont un avec un prix de cache périmé | une seule source |
| Agents génériques et agents typés | même travail, départ deux fois plus lourd | typés pour les tâches fréquentes |
| Route `apply` de la boucle principale | elle n'écrit pas le code | retirer |

## Propositions classées

Classement de l'audit. L'ordre d'exécution et les numéros de lots sont dans
`06-roadmap.md`.

| Rang | Proposition | Preuve | Bénéfice | Contrainte | Complexité | Vérification |
|---|---|---|---|---|---|---|
| 1 | Retirer Advisor proprement, relire les constats majeurs rejetés | 03, § 3 | plus de consigne fausse, un trou de contrôle fermé | avant le 5 janvier | moyenne | plus aucune mention active, essai d'un rejet |
| 2 | Règle des fournisseurs par projet | 03, § 9 | confidentialité | avant toute installation | faible à moyenne | appel direct refusé, projet inconnu refusé |
| 3 | Mesures sans texte, conservées | 01 | juger chaque lot | aucun texte conservé | faible | recalcul identique aux chiffres de 01 |
| 4 | Routeur exact | 02 | fin des fausses annonces | gain de coût minime | faible | 60 % des demandes appliquées |
| 5 | Contrat vérifié avant exécution | 04, § 3 | moins de reprises | exigence inchangée | moyenne | première passe de 48 à 65 %, défauts après fusion stables |
| 6 | Règle unique d'autonomie | 04, § 4 | moins de questions | jamais sur une exigence ou une protection | moyenne | questions par chantier, ajustements contestés |
| 7 | Consultation avec un agent Claude neuf | 03, § 4 à 8 | second regard là où il manque | budget | moyenne | décisions changées à raison |
| 8 | Exécutants typés | 04, § 2 | jusqu'à 28 000 tokens par lancement | qualité égale | moyenne | contexte de départ, première passe |
| 9 | Mémoire bilingue, puis magasin privé | 04, § 5 | meilleur rappel | accord entrée par entrée | moyenne à élevée | banc de 100 demandes |
| 10 | Codex comme second conseiller | 03, § 8 | couverture | projets autorisés, conditions à trancher | moyenne | apport face à l'agent Claude |
| 11 | Version figée par session, vitesse de floor-guard | 04, § 7 | stabilité, durée | touche la configuration active | moyenne | essai hors configuration active |

## Écarté

Installer ruflo, détecter les relectures (0,1 %), créer un second orchestrateur,
affaiblir un contrôle pour aller plus vite, héberger un modèle local sur la
machine actuelle, apprendre automatiquement au-delà de l'observation.

## Limites de l'audit

- Vingt sessions, une seule personne, cinq semaines : les moyennes sont fragiles.
- **Les défauts découverts après fusion ne sont pas mesurés** : les données ne
  relient pas une correction au chantier qui l'a causée. Ce suivi commence avec le
  lot 4. D'ici là, on juge avec le banc de `09-qualite.md`, jamais sur le seul
  nombre de défauts trouvés.
- Aucun essai payant, aucune commande de fournisseur essayée.
- Deux commandes de lecture ont été refusées par le contrôle automatique et n'ont
  pas été relancées. Il manque la version exacte d'une correction d'affichage de
  l'effort, sans effet sur les conclusions.
