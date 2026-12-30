# Audit de nos ajouts (mods, hooks, skills, agents, mémoire) — 2026-12-03

## Verdicts courts
- Optimal ? Non, mais rien n'est à jeter. Les briques sont solides et
  testées. Le gaspillage est ailleurs : la réécriture rtk crée 255 refus du
  mode auto en trois semaines, environ 190 lignes du model-router sont
  inertes, et chaque /feat ou /bugfix lit 84 Ko de titres mémoire.
- Déprécié avec 5.5 ? Presque rien. Les ids de modèles sont à jour. Il
  reste une branche morte `claude-haiku-4` et du code « ask-tier » rendu
  inerte par BDR-150. Le texte des prompts a été audité le 12-01.
  L'API des mods est « EARLY ACCESS » et ses types ne sont pas posés sur
  disque.
- MCP : nous n'avons pas de serveur MCP à nous. Les deux mods exposent
  chacun un outil (`memory_pending`, `route`), servis comme outils MCP.
  Rien n'est déprécié.
- Ça se mange ? Oui, à quatre endroits :
  - rtk contre le mode auto ;
  - bugfix contre investigate (gstack), mêmes déclencheurs ;
  - /harden contre /seo, qui partagent seo-analyzer et les en-têtes ;
  - la règle advisor, écrite cinq fois avec des écarts.
  Le routage par phase et le rappel mémoire n'ont pas d'équivalent natif.
- Mémoire : l'écriture est saine mais grossit sans curation. La lecture a
  deux défauts mesurés :
  - rtk tronque le scan PASS 1 que les flows croient complet ;
  - les registres divergent entre worktrees (project-a).
  Hors project-a, le rappel est à 59 %, comme avant le correctif.

État : complet (2026-12-03). Constats A-E, synthèse en F.
Périmètre : ce que nous avons écrit (2 mods, 12 hooks shell, 5 git hooks,
55 libs, 38 skills, 27 agents, 9 règles, registres mémoire). Hors périmètre :
gstack, superpowers, packs design, plugins de marketplace, sauf pour les
recouvrements avec les nôtres. Rien n'est modifié par cet audit.
CLI 2.1.334, modèles 5.5 (opus, sonnet, haiku) et Fable 5.2.

## A. Mémoire : constats mesurés (lecture directe)

### A1. Chemin d'écriture (capitalisation)
- Écrivain unique `lib/memory.sh` (verrou, validation, `check --staged`,
  commit chirurgical via `lib/memory-commit.sh`) : solide, rien à redire.
- Volume au 2026-12-03 : decisions 160 entrées / 381 Ko, learnings 320 / 398 Ko,
  blockers 53 / 85 Ko, evals 61 / 93 Ko, journal 836 lignes / 209 Ko.
  Total 1,17 Mo. TODO.md : 416 lignes / 115 Ko, 35 ouverts, 192 faits.
- Taille par entrée (octets) : decisions moyenne 2358, p50 2057, p90 3537,
  max 13333 (BDR-125) ; learnings moyenne 1231 (1527 pour LRN-001..080,
  925 pour LRN-241..320 : la tendance est bonne) ; blockers 1580 ; evals 1496.
- Titres : le schéma en tête de registre dit <= 80 caractères, `memory.sh add`
  accepte jusqu'à 160 (lib/memory.sh:393), le rappel coupe à 100
  (mods/memory/hooks/register.ts:456). Titres > 80 : decisions 44 %,
  learnings 61 %, blockers 57 %. Titres > 100 (coupés en plein mot au rappel) :
  18 %, 27 %, 28 %.
- Champ « leçon » lu par le rappel (première phrase de Decision / Apply /
  Solution, coupée à 280) : présent dans 89 % des decisions, 97 % des learnings,
  94 % des blockers. Première phrase > 280 (donc tronquée) : 47 decisions sur
  142, 48 learnings sur 309, 9 blockers sur 50. Rien ne valide ce champ à
  l'écriture.
- Cadence novembre : 651 commits, 92 merges, 61 lignes de journal,
  30 decisions, 75 learnings. Environ une entrée par merge.
- Curation : dernier passage /prune-memory le 2026-10-06 (37 entrées). Depuis :
  +53 decisions, +128 learnings. Statuts : LRN 304 vivants / 16 superseded,
  BDR 154 vivants / 6 superseded, BLK 2 open + 3 upstream / 45 resolved.
- Fuite constatée dans cette session : merge du prompt-audit (0b292f7,
  2026-12-03) sans ligne de journal. Dernière ligne : 2026-11-30. La doctrine
  dispense la ligne de journal d'approbation, aucun mécanisme ne la garantit
  hors d'un skill à étape CAPITALIZE.
- Capture automatique (mod memory, `memory_pending`) pour ce projet :
  3 échecs « NEW » (2 de sous-agents, 1 boucle principale), sans valeur.
  Tous projets : 61 captures de sous-agents sur 76 ; l'échantillon de
  project-a et game est surtout du ENOENT (`wc`, `sed`, `ugrep` sur un
  fichier absent). 12 jalons dont 5
  libellés « finish finish » (le libellé ne nomme pas la branche).
- Store du mod : 153 Ko sur 4 Mio. 4 clés orphelines de dépôts de test
  (`~/.claude/jobs/<id>/tmp/proof9|10`, `/tmp/tmp.*`) datées du 5 novembre,
  jamais purgées (le balayage ne part qu'à 1 Mio).

### A2. Chemin de lecture
- Digest de démarrage (hooks/session-start.sh, <= 800 caractères) : blockers
  ouverts, 3 premiers TODO non cochés de `Actionable`, dernière ligne du
  journal. Dans ce dépôt les 3 lignes TODO affichées sont des items
  « parked (GATE 2 LOW…) » : la section Actionable contient surtout des items
  faits ou parqués, pas le travail suivant.
- Rappel par prompt (mod memory) : BM25 sur decisions + learnings + blockers
  vivants, 30 candidats, rerank haiku 5.5, 2 entrées au plus, bloc <= 1500
  caractères. Déclencheurs : premier prompt d'un contexte, inactivité de 30 min
  avec >= 8 mots, mots-clés (plan, design, architecture, pourquoi, audit…).
- Activité du 12-11 au 03-12 (journal du mod) : 164 demandes de rappel dans
  7 dépôts, dont 157 après le correctif du 12-11. Sur ces 157 : 128 avec
  injection (115 à 2 entrées, 13 à 1), 28 sans, 1 timeout. Latence ajoutée au
  prompt : p50 2356 ms, p90 3382 ms, max 5004 ms.
- Canal « erreur connue » (index 4-grammes sur les sorties Bash en échec) :
  1 injection en 4 semaines, et c'était une commande de test
  (`PATH=/nonexistent npm install`). Zéro déclenchement organique.
- Boucle de mesure (/memory-feedback) : dernier passage le 2026-11-12, donc
  avant le correctif. 164 enregistrements non étiquetés, dont 45 déjà perdus
  (transcripts expirés). La précision après correctif n'a jamais été mesurée.
  Dernier chiffre connu : 57 % (n=75, EVAL-058).
- PASS 1 TRONQUÉ PAR RTK (vérifié) : le grep exact de l'include, lancé
  comme un skill le lance, rend 2 lignes par fichier, titres coupés à
  ~80 car. et « +295 hidden: rtk recall ». La garantie « 100 % des
  titres » (BDR-035, LRN-048) n'est pas tenue en boucle principale.
- Lecture par les flows (lib/analyze-before-plan.md, PASS 1) : grep de tous
  les titres = 594 lignes, 84 Ko, soit environ 21 000 tokens par /feat ou
  /bugfix dans la boucle principale, avant de lire un seul corps d'entrée.
  `memory.sh index` : 72 Ko, 190 ms.
- Lecture à la demande d'une entrée : 2 appels (grep du titre, lecture jusqu'au
  titre suivant). Fonctionne, mais une décision pèse 2 à 13 Ko.

### A3. Hors mémoire, vu en passant
- `bash lib/code-origin.sh .` répond `foreign root git 2026` dans ce dépôt :
  le commit racine a pour auteur « git », aucune entrée `claude.identity`,
  pas de `claude.origin`. Conséquence : hooks/code-limits.sh:97 ne signale
  jamais les 80 colonnes ici, /refactor et /audit-delta traitent notre propre
  config comme du code étranger.
- `bun` est dans `~/.bun/bin` mais hors PATH : `lib/tests/memory-feedback.test.sh`
  est rouge dans `make test` pour cette seule raison.
- `.claude/agent-memory/analyzer/` : dossier vide, gitignoré, aucun agent ne
  déclare `memory:`.
- mods/model-router/hooks/register.ts:258 `NO_EFFORT = 'claude-haiku-4'` :
  branche morte avec les tiers 5.5.


### A4. Précision du rappel après correctif (étiquetage du 2026-12-03, non officiel)
Méthode : feuille de `reader.ts worksheet`, 176 entrées étiquetées par un
sous-agent opus contre le prompt, sans contrôle utilisateur ni `apply`.
Brouillon prêt dans `/home/bchanot/.cache/claude-tmp/tmp.c2W7xtzH1Q`.
- Précision globale : 32,4 % (56 pertinentes / 173). Sans project-a :
  59 % (47/80), comme les 57 % d'avant correctif : pas de régression
  hors project-a. Sans project-a par déclencheur : fresh 64 % (25/39),
  idle 50 % (16/32), keyword 67 % (6/9).
- Grille plus stricte que celle du skill (« bon sous-système mais rien à
  appliquer » = non pertinent, 40 cas) ; 57 prompts sur 92 tronqués.
  NE PAS faire `apply` de ce brouillon : il mélangerait deux grilles dans
  un fichier d'étiquettes en ajout seul. Refaire via /memory-feedback.
- Par déclencheur : fresh 39,5 %, idle 25,6 %, keyword 31,6 %.
- Par dépôt : game 83 % (n=12), claude 57 % (n=44), project-d 50 % (n=24),
  project-a 9,7 % (n=93).
- Sur 92 prompts avec injection : 52 sans aucune entrée utile, 24 avec une,
  16 avec deux.
- Usage visible dans la réponse : 24 entrées sur 173 (21 indécidables).
- Causes des 117 non pertinentes : bon sous-système mais rien à appliquer 40,
  mot pris dans un autre sens 38, entrée périmée 15, prompt = long texte de
  passation collé 13, prompt trop générique 10.
- Écart project-a vérifié, cause NON tranchée : le rappel lit le registre du checkout
  `~/Documents/project-a` (branche v1-1, s'arrête à BDR-080 / LRN-094) alors
  que le travail se fait dans le worktree `project-a-v1-2` (BDR-130 / LRN-167).
  50 décisions et 73 learnings récents sont invisibles pour le rappel.
  La seule session project-a encore lisible a pour cwd le checkout
  principal : le mod lit bien sa racine. Hypothèse : les registres suivent
  la branche et divergent entre worktrees, ce qui touche aussi le digest,
  PASS 1 et la capitalisation. Ouvert.
- Manques sur 5 prompts tirés sans regarder : 2 sans manque, 3 avec
  (4 entrées à recouvrement lexical sur un prompt, 2 sans recouvrement).
- Limites : 45 enregistrements perdus, 57 prompts sur 92 tronqués dans la
  feuille (briefs collés coupés avant la demande).

## B. Natif Claude Code 2.1.334 (docs code.claude.com, rapport claude-code-guide, à recouper)
- Hooks : les hooks d'un même événement tournent EN PARALLÈLE, sans ordre
  garanti. Un `updatedInput` sans `permissionDecision` peut être refusé par
  le mode auto (« a hook changed this call's input after auto mode
  reviewed it »). Concerne rtk-rewrite.sh, et le fait que push-guard /
  extract-guard / poll-guard voient l'entrée d'origine, pas la réécrite.
- 33 événements de hook ; non utilisés ici et pertinents : PostToolUseFailure
  (capture d'échecs, aujourd'hui faite par le mod memory), PreCompact /
  PostCompact, SessionEnd, PermissionDenied, CwdChanged.
- Mods : pas d'étiquette de stabilité ; changement cassant v2.1.333 sur la
  sortie de `/compact`. `prompt.context`, `prompt.compose`, `turn.complete`
  absents des pages lues (vérifier dans les types).
- Mémoire native : auto memory (MEMORY.md 200 lignes / 25 Ko au démarrage,
  fichiers de sujet lus à la demande), `memory:` des sous-agents (sans effet
  si auto memory est off, ce qui est notre cas). Aucun rappel par pertinence
  natif : nos registres + rappel n'ont pas d'équivalent.
- Effort : 5.5 et Fable 5.2 acceptent low..max, défaut medium. Aucun routage
  natif par type de tâche (seul `opusplan`) : le model-router n'a pas
  d'équivalent natif. `switchModelsOnFlag` = repli sur classifieur de
  sécurité, rien à voir avec le routage.
- Advisor : expérimental ; les sous-agents héritent de l'advisor configuré.
- Listing des skills : budget par défaut = 1 % de la fenêtre de contexte ;
  description tronquée à 1536 caractères ; `skillOverrides` accepte
  on | name-only | user-invocable-only | off.
- Règles `paths:` : chargées aussi sur Write et Edit (doc actuelle). Nos
  textes disent « Read seulement, un Write de nouveau fichier ne charge
  rien » (rules/secure-by-default.md, BDR-125) : à re-tester.
- Recouvrements natifs : /code-review (alias /review), /security-review,
  /simplify, /ship, /steward, /verify, /run, /loop, /batch, /skill-doctor,
  /doctor prompt-audit, /deep-research.

## C. Skills et agents : recouvrements (rapport analyzer, 3 points re-vérifiés)
- Collisions exactes de déclencheurs : capitalize/close (« close »,
  « checkpoint memory », « fin de journée », décidé par BDR-023),
  bugfix/investigate gstack (« debug this », « fix this bug », vérifié dans
  `triggers:` de investigate), seo/geo (« llms.txt »). Le recensement
  `skill-routing-census.py` ne lit que `description:` : il ne voit pas les
  `triggers:` de gstack, donc il est vert à tort.
- Passations non dites dans aucune description, des deux côtés :
  requesting-code-review / review (gstack) / /code-review natif ;
  doc / document-release / client-handover ; ship-feature ne nomme pas
  feat ; Explore et Plan natifs ne sont nommés nulle part face à analyzer.
- /harden n'a pas d'auditeur propre : il envoie seo-analyzer en mode
  « narrow-scope » (vérifié, skills/harden/SKILL.md:266). seo-analyzer
  (1473 lignes) sert donc deux skills, et son tier de correctifs /seo pose
  encore les en-têtes de sécurité que /harden possède.
- onboard refait ses propres audits a11y et design hors /a11y, /web-validate
  et design-review.
- Listing : nos 38 descriptions = 53 % des caractères pour 39 % des skills
  (moyenne 422 car., gstack 66). Total 27,7 à 30,4 k sur un budget de 50 k.
  guardrails (vérifié 1018 car. de description) et a11y dépassent la limite
  BDR-014 de 1024 car. de frontmatter ; 17 descriptions sur 38 ne suivent
  pas « Use when ».
- Agents jamais dispatchés : client-handover-writer et interviewer
  (chargés en ligne, sans model ni effort, leur frontmatter ne sert à rien).
  Les 4 agents impeccable-* sont des fichiers tiers gitignorés dans agents/.
- 27 skills gstack sur 29 citent encore /ship (10 fois dans review,
  vérifié), qui pointe désormais vers le /ship natif depuis BDR-105.
- Duplication : 25 passages identiques, 598 lignes, dans 21 fichiers. Le plus
  gros : le préambule MODEL GATE + route, copié dans 13 skills.
- skills-perso oublie seo, geo, web-validate, site-motion et liste graphify.
- Taille : skills 9593 lignes, agents 9012. Les plus gros : seo-analyzer
  1473, client-handover-writer 1225, onboard 1214, geo-analyzer 1100.

## D. Hooks (rapport analyzer, re-vérifié en partie)
- rtk-rewrite.sh est le seul hook qui réécrit une commande Bash, sans
  `permissionDecision`. Depuis le 12-11 : 56 refus directs et 199 refus
  « voisins » du mode auto, sur 11 448 réécritures (claude 13, project-a 21,
  project-d 11, game 11). Formes réécrites sans règle allow : `rtk jq`,
  `rtk make test …` (le chemin documenté `make test suite=` perd son allow).
  `rtk read|find|git *` ne sont autorisés que par le settings.local.json
  non suivi de CE dépôt : les autres projets n'ont pas ces allows.
- rtk masque des sorties (« [+N hidden: rtk recall …] ») : 4 de mes propres
  listings et la lecture de settings.json par l'agent ont été tronqués.
- 52 entrées de permission ne correspondent à rien de ce que rtk 0.50 émet :
  12 `rtk cat|head|tail` (rtk produit `rtk read`) et 40 `*/rtk …`
  (forme absolue jamais vue sur 11 448 réécritures).
- Chaque prompt peut attendre deux appels de modèle avant d'atteindre le
  modèle : classifieur du model-router (plafond 3 s) et rerank mémoire
  (5 s, p50 mesuré 2,4 s).
- session-start.sh : `git fetch origin` réseau sans timeout et réécriture
  possible de `.githooks/` à chaque démarrage ; médiane 0,5 s, max 1,7 s.
  Une session « fork » n'a pas de digest mémoire (source absente du case).
- unpushed-guard : « ⚠ unpushed work » affiché pour de simples fichiers non
  commités (60 fois en démarrage) ; le mode push est lu deux fois.
- rules/web-security.md chargé 469 fois par `paths: **/*.ts`, y compris sur
  le TypeScript des mods de ce dépôt.
- Le .claude/settings.json du projet lance python3 à chaque appel Bash pour
  un pointeur graphify qui ne peut pas se déclencher ici (pas de graphe).
- Log InstructionsLoaded : 1,3 Mo, 3542 lignes, lu seulement par onboard et
  un test.
- Tests des 12 hooks : tous verts ; notify-attention.sh n'en a pas.
- security-guidance (plugin tiers actif) ajoute une revue LLM asynchrone à
  chaque Stop et à chaque commit/push, en plus de nos gardes.

## E. model-router (rapport analyzer)
- 5038 lignes, 622 tests, 3 suites vertes (mods 10/0, model-routing 153/0,
  effort-routing 252/0). Agents : frontmatter et lignes routing.json
  concordent (0 écart sur 21 agents, 37 efforts de skills).
- Utile et sans équivalent natif : routage par phase des agents et des
  skills, garde d'écriture hors skill, choix du modèle par projet.
- Code inerte sous la config livrée (BDR-150) : « ask-tier » ~190 lignes +
  au moins 55 tests (askTier "best" est inerte car best = opus) ; fenêtres
  (`windows {}`) ; branches `claude-haiku-4` ; tiers best et big identiques.
- Sondage de disponibilité (probe) : toute réponse résolue compte comme
  « modèle disponible », alors que les types disent qu'une erreur d'API
  résout avec `isAnswered:false`. Ni le probe ni le classifieur ne sont
  annulés au délai (pas de `signal`, pas de `timeoutMs`).
- Classifieur par prompt : jusqu'à 3 s bloquantes, latence et coût jamais
  journalisés ; il ne peut que descendre le modèle de la boucle principale.
- 80 décisions de première utilisation encore en attente (71 skills,
  8 agents, 1 phase) : la boîte de dialogue reviendra.
- Règle advisor écrite 4 fois (CLAUDE.global, effort-shift, hook
  SubagentStart, note préfixée aux skills) avec 6 écarts de détail ; une
  5e voix, la description native de l'outil advisor, dit autre chose.
  CLAUDE.global dit « Fable never routed », le mod route Fable sur un choix
  manuel. Vérifié : 119 requêtes servies par claude-fable-5-2 après le
  /model, puis 11 par opus après le redémarrage du processus. L'état du
  mod est en mémoire seulement et settings.local.json épingle opus : un
  choix « cette conversation » est perdu au redémarrage (probable).
- Les types du moteur ne sont pas posés sur disque (`.claude-plugin/types/`
  absent) ; l'API des mods est « EARLY ACCESS ».

## F. Recommandations (par priorité ; « inverse X » = revient sur une décision)

### P1. Mémoire, lecture
1. PASS 1 tronqué par rtk : faire passer le scan des titres par
   `memory.sh index` ou par une commande que rtk ne réécrit pas, et vérifier
   le nombre de lignes rendues. Correctif direct, n'inverse rien.
2. Registres et worktrees (project-a) : confirmer la cause, puis choisir
   entre un registre partagé entre worktrees et une lecture du worktree
   actif. Ouvert.
3. Rappel : refaire /memory-feedback avec la grille du skill et ton
   contrôle, avant de toucher aux seuils. Le déclencheur idle reste le plus
   faible (50 % hors project-a) ; le retirer inverserait BDR-146 (« resserrer,
   pas supprimer »). À ne décider que sur la mesure officielle.
4. Digest : la section Actionable du TODO n'est plus tenue, il affiche deux
   items « parked LOW ». La tenir, ou exclure « parked ».
5. Option à débattre, inverse BDR-035 / LRN-048 : remplacer PASS 1 par un
   classement BM25. Contre : le BM25 a raté des entrées sur 3 asks sur 5.
   Pas recommandé tant que (1) n'est pas fait.

### P2. Mémoire, écriture
6. Une seule limite de titre (le schéma dit 80, `memory.sh add` en accepte
   160, le rappel coupe à 100) et une leçon d'une phrase validée à
   l'écriture. Aujourd'hui 18 à 28 % des titres sont tronqués au rappel.
7. /prune-memory : dernier passage le 06-10, +181 entrées depuis, des
   decisions jusqu'à 13 Ko.
8. Ligne de journal manquante pour les merges hors skill (celui du 12-03) :
   le mod voit déjà les `finish`, il peut proposer la ligne.
9. Capture des échecs : 80 % de sous-agents, surtout du ENOENT. Filtrer
   « No such file or directory » des sous-agents plutôt que couper leur
   capture (couper inverserait BDR-137, option B rejetée).

### P3. Hooks et rtk
10. 255 refus du mode auto venant de rtk : la cause précise reste à
    croiser (21 des 56 entrées refusées commencent par `cd`, pas par rtk).
    Première étape sans risque : mettre les allows `rtk read|find|git|jq|make`
    au niveau global (vérifier les autres projets) et retirer les 52 entrées
    mortes. `permissionDecision: "allow"` dans rtk-rewrite contournerait les
    règles deny (BDR-125 amendement 6) : à éviter.
11. rtk masque aussi des sorties utiles (PASS 1, lectures de settings) :
    lister les commandes que rtk doit laisser intactes.
12. Prompt : classifieur (<= 3 s) et rerank (<= 5 s), conditionnels, ordre
    non vérifié. Journaliser leur latence avant toute décision.
13. session-start : `timeout` sur `git fetch` ; `fork` dans le case du
    digest. unpushed-guard : ne pas dire « unpushed » pour des fichiers non
    commités.

### P4. Ménage
14. model-router : branche `claude-haiku-4` morte. Le code ask-tier
    (BDR-135) et best = big (BDR-150) ont été gardés exprès : les retirer
    les inverse. Le probe qui ignore `isAnswered:false` suit LRN-218 ; à
    re-tester sur 2.1.335 avant de changer.
15. Advisor : un recensement de cohérence des 4 textes (modèle BDR-100)
    plutôt qu'une source unique, la règle devant voyager avec chaque agent.
16. code-origin : `git config claude.origin ours` dans ce dépôt, sinon le
    hook 80 colonnes ne tourne jamais sur notre config.
17. Recensement des skills : lire aussi `triggers:`. bugfix contre
    investigate : la doctrine tranche déjà (investigate sur demande
    explicite), mais seule la doctrine le dit.
18. /harden : un mode nommé de seo-analyzer, et retirer les en-têtes de
    sécurité du tier de correctifs /seo.
19. guardrails et a11y sous 1024 car. ; préambule MODEL GATE copié dans
    13 skills → include.
20. `bun` dans le PATH (memory-feedback.test.sh rouge pour ça seul).
21. Re-tester le chargement des règles `paths:` sur Write (doc : oui, nos
    textes : non) ; `**/*.ts` de web-security.md charge la règle sur le
    TypeScript des mods.

### Ce qui va bien
- Écrivain unique memory.sh, verrou, `check --staged`, commit chirurgical.
- Garde-fous destructifs testés, cohérents, fermés là où il faut.
- Pas d'équivalent natif au routage par phase ni au rappel : resserrer,
  pas remplacer.

### Données temporaires
Brouillon d'étiquettes : /home/bchanot/.cache/claude-tmp/tmp.c2W7xtzH1Q
(les transcripts sources expirent sous 7 jours).
