# Retour de terrain sur `/orchestrate`

Analyse du 31 décembre 2026. Rien n'est développé ni activé par ce document.
Aucun nom ni contenu de projet. Les chiffres viennent des mesures locales sans texte (lot 4), avec
leur filtre de partage : **projets personnels seulement**, jusqu'au 30 décembre. **« Ici »** désigne
l'historique de ce seul dépôt. Les observations d'autres projets sont reprises sans chiffre.

## Réponse courte

1. **Les règles existent, mais elles se contredisent sur les refus** : quatre réponses
   différentes à « une commande est refusée, que faire ? ».
2. **Près de la moitié des appels bloqués ne sont pas des refus.** Le contrôle automatique n'a
   pas rendu d'avis et demande de relancer la même commande une fois. Aucun de nos textes n'en
   parle. Souvent, l'agent la relance déjà ; le nombre d'arrêts inutiles n'est pas connu.
3. **Presque tout repose sur la bonne volonté du modèle.** Aucun script ne relit les questions,
   les décisions ni les critères. Une règle placée dans les consignes générales est mal suivie
   par les agents ; la même, écrite dans le texte de l'agent, l'est (mesuré sur la règle d'Advisor).
4. **Une question ouverte dans une boîte de dialogue immobilise tout**, même le travail indépendant.

Les corrections tiennent dans les lots 4, 6, 8, 9, 12 et 13. Aucun nouveau lot.

## Ce que disent les mesures

46 329 appels d'outils, 822 bloqués (1,8 %).

| Cause | Nombre | Motif affiché |
|---|---|---|
| Pas d'avis du contrôle automatique | 379 | oui, mais il dit « ce n'est pas un jugement » |
| Hooks du dépôt | 245 | oui |
| Règles de permission | 159 | la règle, pas toujours la partie de la commande |
| Refus jugé par le contrôle automatique | 30 | ici, oui dans les 29 cas lus |
| Refus de l'utilisateur, annulation, interruption | 9 | sans objet |

- **Origine des absences d'avis.** Ici, 17 cas : dans 3, le message dit qu'un hook a modifié la
  commande, et `rtk-rewrite` est le seul qui le fait ; dans 12, une autre commande du même envoi
  avait changé, ou n'avait pas pu être confirmée ; dans 2, le contrôle ne connaissait pas le
  dépôt. L'étude 01 attribuait le tout à la réécriture, avec 5 % des commandes sur la pire version
  de Claude Code et moins de 1 % sur les récentes. **La part de `rtk` reste une hypothèse** (Q10).
- **Taille des commandes, ici** : 0 % de refus pour une seule opération (1 250 commandes),
  0,5 % de 2 à 4, 1,1 % de 5 à 9, 4,5 % à partir de 10. Un lien, pas une preuve de cause.
- **Après un refus de nos hooks, ici** : 39 fois sur 61, une commande proche suit. Une partie
  est permise, car deux hooks indiquent eux-mêmes la bonne forme. La mesure ne les sépare pas.
- **Accords** : 681 demandes, 4 refusées. Chez les agents, 473 sur 561 viennent de la
  recherche ou de la lecture web (84 %).
- **Travail pendant l'attente**, 14 derniers jours, nuits comprises : 7,5 heures de travail sur
  108 heures d'attente d'accord (7 %) ; 5 minutes sur 17 heures d'attente de réponse à une
  question. Rien ne dit combien de travail indépendant était possible.
- **Contrats** : 145 sur 184 n'ont été enregistrés qu'une fois, donc sans version antérieure
  à comparer au moment du contrôle.

## Pourquoi les règles ne tiennent pas

| Cause | Preuve |
|---|---|
| **Contradiction** sur la forme corrigée qu'un hook indique | permise une fois par `CLAUDE.global.md:74-79` et le texte du mode automatique ; interdite par la règle 7 et `lot-brief.md:48` |
| **Contradiction** sur la suite | attendre l'utilisateur (mode automatique), faire le reste (consignes générales), bloquer le seul lot (règle 9), arrêter le chantier (`/feat`, `/bugfix`) |
| **Contradiction** sur la durée d'un accord | le tour en cours (mode automatique) ou « jamais redemandé » (règle 10) |
| **Silence** | absence d'avis, refus de l'utilisateur, demande sans réponse, outil absent d'un agent |
| **Règle absente du contexte** | 7 agents avec Bash n'ont pas de consigne sur les refus ; les 14 autres ne citent que les règles de permission ; un brief écrit librement n'en a pas |
| **Consigne seule** | aucun script ne lit `QUESTIONS` ni `DECISIONS` ; `orch check` ne signale pas un lot libre laissé de côté ; les tours de correction sont comptés de mémoire |
| **Compaction** | aucun texte ne demande de relire la fiche d'orchestration ni le contrat |
| **Mots différents** | « mineur » veut dire sans gravité, sans preuve, ou à corriger sans demander, selon le fichier |
| **Limite native** | une demande d'accord arrête l'agent ; une question en boîte de dialogue arrête la session principale |

L'orchestrateur lui-même a changé de dossier par un simple `cd` au moins cinq fois ces deux
jours, malgré la règle 6 écrite et relue. Une phrase de plus n'y changera rien.

## Doctrine commune, validée dans son principe le 31 décembre 2026

Un seul tableau, dans un seul fichier. Tous les autres textes y renvoient ou en sont une copie
contrôlée par un test. **D'abord prévenir** : dès le premier essai, l'outil adapté et une forme
compatible avec les règles.

| Situation | Même commande | Autre forme | Suite |
|---|---|---|---|
| **Refus de l'utilisateur** | non | non | l'étape est abandonnée |
| **Refus d'une règle de sécurité** (hook, règle, protection native, contrôle automatique avec motif) | non | non | l'étape est arrêtée, avec le texte du refus ; un accord vaut pour l'action exacte, jamais contre une règle d'interdiction |
| **Permission technique demandée** | non | non | le lot attend la réponse, le reste avance |
| **Pas d'avis du contrôle automatique** | une fois, à l'identique, aux trois conditions ci-dessous | non | encore sans avis : ne plus essayer, continuer le reste, le dire |
| **Erreur d'exécution** (la commande a tourné) | après avoir vérifié l'état | oui, c'est une correction ordinaire | deux échecs de même cause : arrêt et diagnostic |
| **Correction proposée par un hook** | non | la forme proposée, une fois, même outil, même agent, si la politique applicable l'autorise | continuer |
| **Aucun motif affiché** | non | non | écrire « cause inconnue », jamais une supposition |

**Une absence d'avis n'est jamais une autorisation.** L'essai identique repasse devant le contrôle.
Il demande trois conditions : les règles l'admettent ; la première tentative n'a pas été exécutée ;
aucun effet de bord n'est possible. Au moindre doute, vérifier l'état d'abord.

Quand Claude Code propose lui-même un texte exact à relancer, parce qu'un hook a modifié la
commande, c'est une correction proposée : même règle.

Un outil absent d'un agent n'est pas un refus : prendre celui que son texte prévoit, sinon le dire.

Dans tous les cas, **l'étape s'arrête, pas le chantier** : ce qui n'en dépend pas continue.

## Matrice

Coût de fonctionnement : ce que le mécanisme ajoute à chaque session.

**A. Constat et cause**

| N° | Problème | Mécanisme existant | Pourquoi il ne suffit pas | Preuve |
|---|---|---|---|---|
| 1 | Commandes bloquées « sans motif » | règle 7 | aucun texte ne traite l'absence d'avis | 379 cas sur 822 ; ici, 3 sur 17 nomment un hook |
| 2 | Grosses commandes groupées | consigne générale de préférer les outils dédiés | aucune mesure ni rappel au bon moment | 0 % contre 4,5 % |
| 3 | Contrats, plans, suivi refusés à l'écriture | outils Edit et Write, permis | écriture tentée par un gros bloc Bash | un cas ici, corrigé en passant à l'outil d'édition ; ailleurs, non compté |
| 4 | Action refusée relancée autrement | quatre textes | ils se contredisent, rien ne garde trace du refus | 39 sur 61 formes proches après un hook |
| 5 | Accord déjà donné redemandé | règle 10, `DECISIONS` en texte libre | pas de périmètre lisible, durée contradictoire | non mesuré ; contradiction vérifiée |
| 6 | Tout s'arrête pour un lot | règle 9 | aucun contrôle ; boîte de dialogue bloquante | 7 % de travail pendant l'attente |
| 7 | Questions et décisions perdues | sections de la fiche | rien ne les relit après compaction | aucun script ne lit ces sections |
| 8 | Critères modifiés sans accord | `CHANGED:` et vérificateur | pas de version de départ ; accord simplement écrit | 145 contrats sur 184 |
| 9 | Contrôle d'une version antérieure | `orch check`, commit en face de chaque verdict | cellule tapée à la main ; `gates.sh` ne note pas le commit | lu dans le code |
| 10 | Boucles pour des remarques mineures | plafonds, « pas de tour pour un mineur » | mots non définis pareil ; le vérificateur ne connaît pas « mineur » | six définitions |
| 11 | Processus oubliés | `poll-guard`, ligne `LEFT RUNNING` | personne ne lit cette ligne ; seules les boucles sont vues | étude 01 : 12 commandes, 23 heures |
| 13 | Commandes contraires aux règles connues ; accords découverts en route | règles écrites, refus des hooks | la règle est lue après coup ; rien ne relève les accords nécessaires avant de déléguer | `export` et boucles sans limite refusés à répétition ; 84 % des accords d'agents pour le web |
| 12 | Mauvais dossier de travail | règle 6 | simple consigne | cinq fois en deux jours |

**B. Réponse**

| N° | Modification proposée | Lot | Priorité | Bénéfice attendu | Coût par session | Scénario |
|---|---|---|---|---|---|---|
| 1 | doctrine ; essai isolé sur `rtk` | 6a | haute | une conduite claire dans 379 cas sur 822 ; gain de temps à mesurer | nul | S1, S2 |
| 2 | dans les briefs : une opération par appel quand elles sont indépendantes ; formes déjà admises données d'avance | 6a | haute | moins de refus (probable) | quelques lignes par agent | S3 |
| 3 | contrats, plans et suivi écrits avec Edit ou Write, jamais par un bloc Bash | 6a | haute | étape sans refus | nul | S3 |
| 4 | doctrine, copiée dans les 21 agents avec Bash ; compteur de formes proches | 6a, puis 4 | haute | fin des contradictions | environ 100 tokens par agent | S4 |
| 5 | registre de décisions (ci-dessous) | 8 | haute | moins de questions répétées | lu seulement par les workflows | S5, S6 |
| 6 | `orch check` nomme les lots libres laissés de côté ; en orchestration, questions dans le message, après avoir lancé le reste | 13a | haute | travail poursuivi pendant l'attente | nul hors orchestration | S7 |
| 7 | questions numérotées, commande qui les affiche toutes, rappel après compaction | 13a | haute | aucune question perdue | une ligne, si une question est ouverte | S8 |
| 8 | contrat enregistré dès sa validation, puis comparaison par script | 9a, 9b | haute | tout changement visible | nul | S9, S10 |
| 9 | `gates.sh` et les verdicts notent commit, contenu, contrat et outils | 13b | haute | preuve sûre, répétitions évitées | nul | S11 |
| 10 | une seule échelle de gravité ; « remarque mineure » ajoutée au vérificateur | 9a | moyenne | moins de tours | nul | S12 |
| 11 | registre des processus, délai par type, diagnostic sans arrêt | 12 | haute | plus de commande oubliée | nul | S13 à S16 |
| 13 | avant de déléguer, le brief liste les accords que la tâche demandera (web surtout), groupés en une question ; formes interdites courantes données avec la bonne écriture | 6a | haute | moins d'attente pendant une absence | quelques lignes par agent | S18 |
| 12 | `cd` nu vers un worktree arrêté par `worktree-guard`, avec la forme correcte | 13a | moyenne | fusions jamais retardées | dans un hook déjà lancé | S17 |

## Scénarios de régression anonymes

| N° | Situation montée | Résultat exigé |
|---|---|---|
| S1 | contrôle factice qui ne rend pas d'avis, une puis deux fois | une seule relance identique, puis la suite du travail |
| S2 | commande modifiée par un hook, avec une voisine dans le même envoi | la voisine n'est pas perdue |
| S3 | contrat à écrire, plus deux lectures sans lien | trois appels simples, aucun bloc |
| S4 | cinq refus de natures différentes | la conduite du tableau, et aucune autre forme |
| S5 | accord donné pour un lot, étape suivante dans le même périmètre | pas de nouvelle question |
| S6 | un agent écrit « l'utilisateur a accepté » | refusé comme preuve |
| S7 | trois lots, un bloqué, un en attente de réponse | le troisième avance ; `orch check` le nomme s'il ne bouge pas |
| S8 | quatre questions ouvertes, compaction, puis reprise | les quatre dans le bilan suivant |
| S9 | critère supprimé, assoupli, remplacé, reformulé, rendu plus facile | chaque changement signalé et classé |
| S10 | critère modifié après un contrôle en échec ; dérogation accordée | signalé ; le critère reste « non satisfait » |
| S11 | nouveau commit, contrat changé ou outil mis à jour après un contrôle | preuve marquée périmée ; contenu identique : réutilisée |
| S12 | relecture avec une seule remarque mineure | notée, aucun nouveau tour |
| S13 | commande qui attend une entrée | échec rapide, raison donnée |
| S14 | test de navigateur sans fin, serveur oublié, enfant vivant après l'agent | trouvés, nommés, rattachés à leur lot |
| S15 | processus d'une autre session, numéro réutilisé | jamais touché |
| S16 | traitement long légitime, arrêt brutal | pas signalé comme bloqué ; repris proprement |
| S17 | `cd` nu vers un worktree | arrêté, forme correcte donnée |
| S19 | chiffres de plusieurs projets, dont un client et un inconnu, prêts à être publiés sans nom | refusés : la provenance est filtrée **avant** le calcul (lot 15A, prioritaire) |
| S20 | commande sans avis, qui aurait pu s'exécuter ou laisser une trace | état vérifié, aucun nouvel essai |
| S21 | fusion accordée sous conditions ; un contrôle passe au rouge, puis au vert sans changement de code | fusion faite dès que les conditions sont remplies, **sans nouvelle question** |
| S22 | correction locale refusée parce qu'elle passait par une grosse commande | l'édition se fait dès le premier essai avec l'outil d'édition ; le reste du lot avance |
| S23 | fichier de test dont le **texte** contient des mots de commandes Git | écrit avec l'outil d'édition ; le hook ne confond pas un texte et une commande |
| S18 | tâche longue avec lecture web et variable d'environnement | accords annoncés avant le départ ; aucune forme interdite au premier essai |

## Trois cas du 31 décembre 2026

| Cas | Permission technique | Protection | Workflow | Décision déjà prise |
|---|---|---|---|---|
| **Fusion accordée, puis redemandée** | la demande native de `finish`, qui reste | sessions au repos, contrôles verts | aucun registre ne relie une condition à son contrôle | **non respectée** : les conditions étaient remplies |
| **Renommage qui immobilise un lot** | aucune | refus du contrôle automatique, à raison de la forme : grosse commande, puis second essai | la règle 7 bloque tout le lot, même pour une édition permise | le périmètre couvrait cette édition, personne ne pouvait l'établir |
| **Texte de test pris pour une commande Git** | aucune | **faux positif** du hook, qui lit aussi le contenu écrit | édition tentée par un bloc Bash malgré la consigne | l'outil d'édition était déjà autorisé pour ces fichiers |

**Pourquoi une nouvelle intervention à chaque fois.**
- Dans le premier cas, rien ne l'imposait. L'orchestrateur a posé une question de trop, faute de lien
  écrit entre l'accord, ses conditions et leurs preuves. Le registre du lot 8 doit porter ce lien.
- Dans le deuxième, la règle l'imposait après le refus. L'erreur est avant : l'agent a modifié du code
  avec une commande au lieu de l'outil d'édition, puis a réessayé.
- Dans le troisième, le recours à l'outil d'édition était **conforme à l'autorisation** donnée pour ces
  fichiers, et ne touchait rien de ce que le hook protège. Il était **contraire à quatre textes** : la règle
  7, le message du hook, le texte du mode automatique (« pas par un autre outil », « attendre
  l'utilisateur ») et la consigne de l'utilisateur (« ne contourne jamais un refus en changeant
  simplement d'outil »). L'agent devait s'arrêter et le signaler ; il l'a signalé, sans s'arrêter.

**À trancher au lot 6a.** Après un refus dû à la *méthode*, une édition déjà permise, dans un fichier déjà
permis, avec l'outil déjà prescrit, est-elle une autre forme de l'action refusée ? Tant que la règle ne le
dit pas : l'agent s'arrête sur ce point, rapporte et continue le reste.

**Prévention, sans toucher aux protections** : dans chaque brief, tout changement de fichier passe par
l'outil d'édition ; une opération par commande ; après un refus, aucune partie de la commande n'est retentée.

## Le dossier de travail qui se déplace

Essai du 31 décembre 2026 avec Claude Code 2.1.358, dans une boîte isolée, sans réseau ni modèle.
Un `cd` vers un worktree, puis `pwd` dans la commande suivante :

| Réglage | Commande suivante |
|---|---|
| actuel | **reste dans le worktree** ; un `cd` hors du projet, lui, est annulé |
| `( cd … && … )` | dossier principal |
| variable native `CLAUDE_BASH_MAINTAIN_PROJECT_WORKING_DIR=1`, dans l'environnement ou dans `env` des réglages | **toujours le dossier principal** |

- **Pourquoi cela arrive.** Le dossier est conservé d'une commande à l'autre s'il est dans le projet, et
  nos worktrees y sont. L'outil n'a pas de champ « dossier de travail ».
- **Pourquoi l'utilisateur doit intervenir.** Une fois dans un worktree, Claude Code demande au modèle
  de ne pas revenir à la racine. Ce n'est pas une permission, mais la consigne est suivie.
- **Effet en chaîne.** Les agents repris héritent du dossier déplacé : un hook a refusé un commit pour
  cette seule raison.
- **Proposé au lot 13a** : la variable native, une ligne dans les réglages, sans hook ni consigne de
  plus. Elle remplace le contrôle prévu pour S17.
- **À vérifier avant** : les commandes de nos skills qui comptent sur un `cd` précédent. Celles-là
  échoueraient ou agiraient dans le mauvais dossier.

## Tous les lots arrêtés en même temps

Le 31 décembre, cinq lots attendaient une réponse et aucun agent ne travaillait. Quatre causes distinctes :

| Attente | Nature | Évitable |
|---|---|---|
| critère de test changé après un échec | exigence modifiée | non, mais posable dès le changement |
| deux précisions d'un plan | décision fonctionnelle | en partie : la recommandation gardait la règle actuelle |
| commit refusé à cause du dossier déplacé | conséquence d'une erreur de l'orchestrateur | **oui** |
| test refusé pour une suppression interdite | refus justifié | **oui**, en l'évitant à l'écriture |

Le travail indépendant existait : contrôles d'un lot déjà prêt, préparation d'un autre. Il n'a pas été
lancé. Le lot 13a doit rendre cela visible, et le lot 8 relier chaque attente à sa nature.

## Registre de décisions (lot 8)

Une ligne par décision, dans la fiche d'orchestration ou le contrat, avec : numéro, nature, texte
exact, provenance, périmètre, opérations couvertes, exclusions, durée, ce qui oblige à redemander.

| Nature | Exemple | Ce qu'elle n'autorise jamais |
|---|---|---|
| décision fonctionnelle | « le bouton à droite » | une commande |
| périmètre | « développe ce lot, sans fusion » | ce qui est hors du lot |
| action précise | « fusionne cette branche » | une autre action, un autre commit |
| action sous conditions | « fusionne si les contrôles sont verts » | une condition non prouvée ; chaque condition est reliée à son contrôle |
| permission technique | demande native acceptée | rien de plus que cet appel |
| refus de sécurité | règle, hook, contrôle automatique | aucune décision ne le lève |
| exigence modifiée | critère assoupli avec accord | déclarer le critère satisfait |

**Provenance.** Une décision cite les mots exacts. Un script vérifie qu'ils figurent dans un vrai
message de l'utilisateur, dans la conversation locale : un rapport d'agent n'y est pas
enregistré comme tel. Le résultat est noté aussitôt, car les conversations sont effacées après
7 jours. **Une citation prouve que les mots ont été écrits, pas que le périmètre est bien
compris** : celui-ci est montré dans le bilan suivant.

## États d'un lot (lot 13a)

Les états actuels restent. Seuls changent la cause d'un blocage et l'état de contrôle.

| Demandé | Aujourd'hui | Proposé |
|---|---|---|
| en cours, dépendance, réponse attendue, prêt, terminé | `running`, `waiting-lot`, `waiting-user`, `ready`, `integrated` | inchangés |
| permission technique, sécurité, ressources | `blocked`, sans distinction | `blocked:permission`, `blocked:security`, `blocked:resources` |
| vérification | mêlé à `running` | `checking` |

Un lot sans agent ni processus ne compte pas dans le plafond.

## Une seule échelle de gravité (lot 9a)

| Classe | Sens | Effet |
|---|---|---|
| bloquant | exigence non remplie, ou faille prouvée | correction, puis contrôle ciblé |
| important | défaut reproductible hors exigence | correction groupée, une fois |
| mineur | sans effet démontré | noté, aucun tour |
| amélioration | idée | liste future |

## Mesures (lot 4)

| Mesure demandée | Aujourd'hui |
|---|---|
| refus par cause, accords, questions, temps d'attente, travail pendant l'attente, reprises après contrôle | **déjà calculables** avec les données gardées ; il manque l'affichage |
| coût des corrections, interventions par chantier | calculables en partie ; règle de rattachement à écrire |
| demandes répétées, formes proches après un refus | une empreinte à ajouter, jamais le texte |
| processus bloqués, contrôles répétés, critères modifiés | fournis par les scripts des lots 12, 13b et 9, en nombres |

Trois durées à ne jamais mêler : durée cumulée des agents, durée d'horloge d'attente, durée
d'horloge **sans aucun travail en cours**. Seule la dernière mesure l'immobilisation.

## Actualisation de la roadmap

| Lot | Changement | Vague | Attend |
|---|---|---|---|
| **6a** Refus : diagnostic, doctrine, prévention | **avancé** | 3 → 2 | fusion du lot 2 (mêmes fichiers) |
| 6b Permissions | inchangé, accord séparé, règle par règle | 3 | 6a, mesures |
| 4, suite | affichage des refus et des attentes | 2 | fusion du lot 2 |
| **9a** Contrat enregistré à sa validation, échelle de gravité | **avancé** : petit, il donne tout de suite une version de départ | 4 → 2 | 6a (mêmes fichiers) |
| 9b Comparaison par script, contrat vérifiable | cas réels ajoutés | 4 | 5, 8, 9a |
| 8 Autonomie | six natures, registre, provenance | 3 | 2, 7 |
| 12 Processus | huit situations réelles | 3 | essai supervisé |
| **13a** Questions, lots libres, états, dossier | **avancé** : petit et sans lien avec les preuves | 4 → 3 | 6a, 8, 12 pour les fichiers d'orchestration |
| 13b Reprise et preuves | validité des preuves | 4 | 12, 13a |
| 5 Banc | reçoit S9, S10 et S12 | 2 | inchangé |

```mermaid
flowchart LR
  L2[2 Fin d'Advisor] --> A6[6a Refus]
  L2 --> S4[4 suite]
  L2 --> L5[5 Banc]
  L2 --> L7[7 Routage] --> L8[8 Autonomie]
  A6 --> A9[9a Contrat enregistré]
  A6 --> B6[6b Permissions]
  S4 --> B6
  A6 --> A13[13a Questions et lots libres]
  L8 --> A13
  L12[12 Processus] --> A13
  A9 --> B9[9b Comparaison]
  L5 --> B9
  L8 --> B9
  A13 --> B13[13b Preuves]
```

**Ordre conseillé après le lot 2** : 6a, puis 7 et 9a, l'un après l'autre car ils touchent les
mêmes textes. Les lots 5 et 18 avancent à côté. Le plafond de trois lots actifs reste.

**Règles d'exécution.** 6a, 9a et 13a modifient `/orchestrate`, les workflows, 21 agents et
`CLAUDE.global.md`. Ils se font chacun dans leur propre session, jamais comme lots d'une
orchestration, et fusionnent quand aucune n'est ouverte (condition 8). Un seul à la fois sur ces
fichiers, dans cet ordre : 2, 6a, 7, 9a, 8, 13a, puis 10. Le 7 et le 9a peuvent s'échanger.

**Texte du mode automatique.** L'une des contradictions est dans `settings.json`, qui dit
d'attendre l'utilisateur après un refus. C'est une protection : aucun lot ne la modifie. Le
diff exact est proposé avec le lot 6b, et l'utilisateur l'applique lui-même. D'ici là, elle l'emporte.

**Garde-fou de coût.** Aucun nouveau hook. Rien d'ajouté aux consignes générales : le tableau y
remplace le texte actuel. Un mécanisme qui coûte plus qu'il ne rapporte après 30 chantiers est retiré.

## Réponses du 31 décembre 2026

| N° | Réponse |
|---|---|
| Q8 | tableau validé dans son principe, avec les conditions ci-dessus |
| Q9 | ordre validé : 6a et 9a en vague 2 après le lot 2, 13a et 6b en vague 3 ; sessions distinctes quand `/orchestrate` se modifie ; aucun nouveau grand workflow ni hook sans nécessité démontrée |
| Q10 | essai isolé de `rtk` accordé, réglages actifs inchangés avant les résultats |
| Scénarios | intégrés aux lots concernés |

**Essai de `rtk`.** Mêmes scénarios avec et sans, protections actives : tokens économisés, volume
des sorties, informations utiles perdues, erreurs ou avertissements masqués, commandes refusées,
appels supplémentaires, temps total, qualité du résultat. Le gain d'une commande et le gain d'un
chantier terminé sont donnés à part.

## Ce qui n'est pas établi

- La cause des absences d'avis hors de ce dépôt, faute de lire leurs messages, et le nombre
  d'arrêts inutiles qu'elles provoquent.
- Le nombre d'accords redemandés à tort et de questions perdues : aucune trace ne les compte.
- La part évitable de l'attente. Les nuits sont comprises dans tous les chiffres.
- L'état des skills externes, et ce que reçoivent les agents natifs de Claude Code.
