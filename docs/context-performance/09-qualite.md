# Mesurer la qualité sans se tromper de cause

Compter les défauts trouvés ne suffit pas. Le nombre baisse si le code est
meilleur, et aussi si le contrôle devient aveugle. Il faut donc mesurer séparément
**la production** et **le contrôle**.

L'ancien critère d'arrêt (« une baisse des défauts trouvés annule le changement »)
est retiré.

## Deux familles d'indicateurs

| Famille | Indicateur | Source |
|---|---|---|
| Contrôle | défauts connus retrouvés | banc de cas |
| Contrôle | fausses alertes sur des cas sains | banc de cas |
| Contrôle | constats réfutés par une preuve | chantiers réels |
| Production | chantiers conformes à la première passe | chantiers réels |
| Production | reprises par chantier, avec leur cause | chantiers réels |
| Les deux | défauts découverts après fusion, reliés au chantier d'origine | corrections ultérieures |

## Lire les résultats

| Défauts trouvés | Banc | Après fusion | Conclusion | Conduite |
|---|---|---|---|---|
| en baisse | stable | stable ou en baisse | la production s'améliore | garder |
| en baisse | en baisse | peu importe | le contrôle se dégrade | annuler |
| en baisse | stable | en hausse | le banc ne représente plus le réel | suspendre, enrichir le banc |
| stable ou en hausse | en hausse | en baisse | le contrôle s'améliore | garder |
| en hausse | stable | stable | production moins bonne, ou tâches plus dures | comparer à difficulté égale |

Une baisse du banc suffit pour annuler. Une hausse après fusion suffit pour
suspendre.

## Le banc de cas

| Cas | Nombre visé | Origine |
|---|---|---|
| Défauts réels déjà trouvés | 20 | écarts passés de ce dépôt : contrat et commit d'avant la correction |
| Défauts injectés | 10 | une famille par cas : clause oubliée, test vide, preuve périmée, documentation fausse, faille simple |
| Cas sains | 10 | chantiers conformes, pour compter les fausses alertes |

- Un tiers des cas reste caché aux exécutants : il ne sert jamais à régler une consigne.
- Chaque cas passe avant et après le changement, avec le même modèle et le même
  effort. On compare cas par cas.
- **Un résultat trop faible pour trancher est présenté comme non concluant**, jamais
  comme une stabilité.
- Un passage est sauté quand le précédent vaut référence : mêmes cas, même modèle,
  même effort, même version. Sept passages au plus sont prévus.
- Le banc grandit avec les défauts réels, d'abord ceux découverts après fusion ou
  passés à travers plusieurs contrôles. Les anciens cas restent, pour comparer.
- **Sensibilité** : quarante cas ne révèlent qu'une forte baisse, de l'ordre de 25
  à 30 points. Une petite dégradation ne se verra qu'avec le suivi après fusion.
- **Coût** : un passage du vérificateur sur les quarante cas représente environ
  1 % de la consommation mesurée en cinq semaines. Chaque passage demande un accord.

## La question des 35 vérifications

Advisor a pu être décisif dans 35 cas au plus sur 154. Inutile de payer une
comparaison avant le 5 janvier : le résultat **avec** Advisor est déjà connu. Il
suffit de rejouer ces cas **sans** lui après son retrait.

La référence est mise de côté : 116 rapports de contrôle de ce dépôt, dont 24
vérifications en écart faites avec Advisor. Elle reste sur la machine, hors du
dépôt. Les autres projets n'y figurent pas, donc les 35 cas ne seront pas tous
rejouables.

## Défauts après fusion

Chaque `/bugfix` note le commit qui a introduit le défaut, ou « inconnu ». On
remonte ainsi au chantier d'origine. Aucune donnée ancienne ne le permet : la
première référence demandera environ un mois de suivi.
