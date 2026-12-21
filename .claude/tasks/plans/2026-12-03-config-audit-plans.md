# Plans issus de l'audit du 2026-12-03 (proposés, non approuvés)

Source : `.claude/audits/CONFIG-AUDIT-2026-12-03.md`. Chaque plan passe
ensuite par son skill (contrat, challenge, gates) ; ce fichier fixe le
périmètre et l'ordre, pas le détail d'exécution.

## Faits nouveaux établis pour ces plans
- rtk 0.50 : 36,7 M tokens économisés sur 92 667 commandes ; 87 % de ce gain
  vient de `rtk read` (19,1 M) et `rtk grep` (12,7 M), justement les deux
  formes qui perdent de l'information (grep : 25 résultats par fichier,
  200 au total, réglages par défaut `[limits]`).
- rtk a un réglage `[hooks] exclude_commands` et `[limits]`, dans
  `~/.config/rtk/config.toml` (fichier absent : défauts, non suivi en git).
- Le hook renvoie `updatedInput` sans `permissionDecision`. La doc native :
  dans ce cas le mode auto peut refuser l'appel modifié. Le refus des
  voisins du même lot est observé (199 fois), pas documenté. 255 refus sur
  11 448 réécritures : la plupart des réécritures passent.
- Sorties élaguées par rtk : 718 marqueurs « +N hidden » dans les
  transcripts, 1 seul `rtk recall`. Ce qui est caché n'est jamais relu.
- TROU DE SÉCURITÉ (vérifié) : le settings.local.json de ce dépôt autorise
  `Bash(rtk git *)`. Les règles ask `git push *` et `git merge *` ne
  couvrent pas la forme `rtk git …`, donc un `rtk git push` ou `rtk git
  merge` tapé tel quel passe sans la demande de confirmation du merge.
- Une sortie Bash > ~30 Ko est déposée dans un fichier avec un aperçu de
  2 Ko (vérifié). Le scan PASS 1 (84 Ko) ne pouvait donc pas arriver entier
  dans le contexte, avec ou sans rtk.
- faunosteo : toutes les sessions ont pour cwd le checkout principal
  (branche v1-1 déjà fusionnée, registre au 27-10, BDR-080) ; le travail et
  la capitalisation se font dans le worktree `faunosteo-v1-2` (branche non
  fusionnée, registre au 03-12, BDR-130). Aucun dossier de transcripts pour
  le worktree. Le rappel, le digest et PASS 1 lisent le registre périmé.

## Plan 1 : rtk (skill /feat, 3 à 5 fichiers)
0. Immédiat : retirer `Bash(rtk git *)` du settings.local.json de ce dépôt
   (garder les formes lecture seule `rtk git status|log|diff|show|branch`)
   et vérifier les settings.local des autres projets.
1. Croisement (avant toute sonde) : pour chacun des 56 refus directs, la
   forme réécrite correspondait-elle à une règle allow du projet ?
   Hypothèse : refus = forme réécrite sans allow. Si elle tient, des allows
   lecture seule ciblés suffisent et la piste `permissionDecision` tombe.
2. Fidélité, à trancher avec toi chiffres en main : `rtk read` et
   `rtk grep` font 87 % du gain (31,8 M tokens) et presque toutes les
   pertes (grep coupé à 25 résultats par fichier, 718 sorties élaguées,
   1 relecture). Options : relever `grep_max_per_file` / `grep_max_results`,
   exclure grep et cat du réécrit, ou garder et apprendre au modèle
   `rtk recall`. Exclusions par chemin (`.claude/memory`, settings) dans
   le hook suivi en git, `exclude_commands` vérifié sur une config jetable.
   Toute édition du hook re-pinne `.rtk-hook.sha256` ; sonde sur une copie
   (le hook tourne dans les sessions des autres projets).
3. `permissionDecision: "allow"` seulement si (1) ne suffit pas, et c'est
   ta décision : il saute le classifieur (soft_deny et hard_deny en prose)
   et laisse passer une commande composée dont la tête est en lecture seule.
4. Permissions : promouvoir en global uniquement les formes rtk en lecture
   seule ; retirer les 52 entrées mortes (`rtk cat|head|tail`, `*/rtk`).
5. Doctrine (une ligne) : `[+N hidden: rtk recall H]` dans une sortie qui
   compte → `rtk recall H` avant de conclure.
6. Tests : rtk-rewrite.test.sh, recensement des permissions rtk contre les
   ask de push et merge.
Écartés : retirer rtk (perd ~37 M tokens) ; garder tel quel.

## Plan 2 : lecture de la mémoire, dans et hors skills (skill /ship-feature)
1. faunosteo d'abord (diagnostic, pas de code) : choisir avec toi entre
   ouvrir les sessions dans le worktree, ou un avertissement de bannière
   « le registre du worktree X est plus récent (BDR-130 contre BDR-080) ».
   Option code : session-start compare les registres de `git worktree list`.
2. Verbes de lecture dans `lib/memory.sh` (un seul moteur, sans rtk, utilisable
   par la boucle principale, les sous-agents et les skills) :
   - `show <ID…>` : entrée complète ;
   - `find <mots…> [--kind k] [--limit n]` : score lexical sur titre, leçon
     et corps de TOUTES les entrées vivantes, top n, plus une ligne de
     couverture `scored 594/594` ;
   - `since <date> [--until <date>]` : lignes de journal et entrées datées
     dans la fenêtre, plus les merges git de la période.
   Réponse à « on a fait quoi il y a une semaine ? » = `memory.sh since`.
   Sorties plafonnées sous 30 Ko. Moteur de classement : un seul ; le mod
   appelle `memory.sh find` au lieu de garder son BM25 TypeScript, ou
   l'inverse (à trancher au plan détaillé). Vérifier que rtk ne touche pas
   `bash …/memory.sh`.
3. Doctrine : CLAUDE.global « Session start » 2 → « question sur un travail
   ou un choix passé : `memory.sh since|find|show` avant de fouiller git ».
4. analyze-before-plan PASS 1, à choisir :
   a. garder le scan complet mais hors boucle principale (dans l'agent
      analyzer, comme ship-feature le fait déjà), via `memory.sh index`
      lu en entier depuis le fichier déposé : coûteux, fidèle à BDR-035 ;
   b. `memory.sh find` classé (plusieurs formulations FR/EN, union top 25) :
      léger, mais inverse BDR-035 et rate les entrées sans mot commun
      (2 cas sur 7 dans l'échantillon, souvent prompt FR contre entrée EN).
   Dans les deux cas PASS 1 ne passe plus par un grep réécrit par rtk.
5. Rappel automatique : relancer /memory-feedback avec la grille du skill ;
   les réglages (idle, seuil) seulement après cette mesure (BDR-146).
6. Digest : TODO via `## Actionable` tenu, ou premiers `- [ ]` hors
   « parked ».
Option écartée : un outil `memory_search` dans le mod (outil différé,
inaccessible aux sous-agents à outils restreints, doublon de memory.sh).

## Plan 3 : le reste (lots indépendants)
- A. Écriture mémoire (/feat) : titre <= 80 imposé par `memory.sh add`,
  champ leçon vérifié ; ligne de journal proposée sur `finish` hors skill ;
  filtre ENOENT des échecs capturés chez les sous-agents ; puis
  /prune-memory (passe de compression des decisions > 3 Ko).
- B. Hooks (/hotfix ou /feat) : `timeout` sur `git fetch` de session-start,
  `fork` dans le case du digest, libellé unpushed-guard pour les fichiers
  non commités, retrait du hook python graphify du settings projet,
  `**/*.ts` de web-security.md.
- C. model-router (/feat) : branche `claude-haiku-4`, `signal` sur probe et
  classifieur, latence du classifieur journalisée, re-test du probe
  `isAnswered` sur 2.1.335, choix manuel perdu au redémarrage (peut-être voulu, BDR-127 : question) ; les 80
  décisions de première utilisation (y répondre ou `/route ask off`).
- D. Skills et agents (/feat puis /code-clean) : recensement des
  `triggers:`, bugfix contre investigate, mode nommé de seo-analyzer pour
  /harden, descriptions guardrails et a11y, include MODEL GATE,
  skills-perso, recensement de cohérence de la règle advisor.
- E. Machine (à la main) : `bun` dans le PATH, `git config claude.origin
  ours` dans ce dépôt, re-test des règles `paths:` sur Write.

Ordre proposé : Plan 2 étape 1 (faunosteo, sans code) et Plan 1 étape 1
(sonde) en parallèle, puis Plan 1, puis Plan 2, puis A > B > C > D.

## Décisions utilisateur (2026-12-04)
1. Trou `Bash(rtk git *)` : fermé dans ce dépôt (remplacé par
   status|log|diff|show|branch). Même règle présente dans
   faunosteo/.claude/settings.local.json : modification refusée par le
   classifieur (hors du périmètre approuvé), à faire par l'utilisateur.
2. Fidélité rtk : option (a), relever les limites de grep.
   Livré 2026-12-04 (run 2, e2e4cc4, BDR-162) : `lib/rtk-config.toml` lié
   par link.sh, 50 résultats par fichier (pas 250 : le total reste 200,
   clé de config ignorée par rtk 0.50). Exclusion de chemins dans le hook
   abandonnée (elle contournait les deny `rtk read`) : la lecture fidèle
   des registres passe au Plan 2.
3. faunosteo : l'utilisateur ouvre ses sessions dans le worktree. Pas de code.
4. PASS 1 : option (a), scan complet gardé, déplacé hors boucle principale
   (agent analyzer), sans grep réécrit par rtk.
Ordre approuvé : trou de sécurité → croisement des refus → Plan 1 → Plan 2
→ Plan 3 (A > B > C > D).
