# Séparer préférences et configuration partagée

Étude seule : rien n'est changé. Essais faits sur des copies.

## Situation

`~/.claude/settings.json` est un lien vers le fichier versionné. Un réglage fait dans
l'interface modifie donc le dépôt public, et bloque ensuite toute fusion qui touche ce
fichier. Le programme écrit ses choix dans le fichier utilisateur, sans autre
destination possible. Il n'existe pas de fichier local au niveau utilisateur : le
fichier `settings.local.json` ne vaut que dans un projet
([documentation](https://code.claude.com/docs/en/settings)).

## Pistes

| Piste | Pour | Contre |
|---|---|---|
| **A. Fichier réel fait de la base partagée et des préférences** | l'interface écrit sans toucher au dépôt ; plus de conflit ni de fuite | la base n'arrive plus par la fusion seule : il faut l'appliquer, et signaler un retard |
| B. Partie partagée en réglages gérés par le système (`/etc/claude-code`) | rang le plus haut, protections impossibles à affaiblir par erreur | droits d'administrateur à chaque changement ; difficile sur une machine de travail |
| C. Partie partagée passée par `--settings` | natif, au-dessus du fichier utilisateur | une session lancée sans l'option perdrait hooks et refus : protection silencieusement absente |
| D. Lien gardé, contrôle avant commit | très simple | évite la fuite, pas le conflit de fusion |

## Recommandation : A

1. Le dépôt garde la base : permissions, refus, hooks, règles automatiques, plugins.
2. `~/.claude/settings.json` devient un fichier réel. `make link` y remet la base et
   garde les clés personnelles déjà présentes. Il montre le diff avant d'écrire et
   garde l'ancien fichier.
3. Clés personnelles, en liste fermée : `model`, `effortLevel`, `modelSettings`,
   `theme`, `remoteControlAtStartup`, `inputNeededNotifEnabled`, `feedbackDrafts`,
   `switchModelsOnFlag`, `skipAutoPermissionPrompt`. Toute autre clé vient de la base.
4. Au démarrage d'une session, un écart avec la base est signalé. **Un refus ou un
   hook absent est une erreur**, pas une remarque : c'est le risque principal.
5. Une clé inconnue écrite par l'interface est signalée, jamais effacée en silence.

Effet utile pour le lot 18 : une fusion ne changerait plus aussitôt les permissions et
les hooks des sessions ouvertes.

**Essai sur copie** : base plus préférences redonne exactement la configuration active,
clé pour clé, seuil d'un million compris.

## Diff exact du fichier partagé

```diff
--- a/settings.json
+++ b/settings.json
@@ -477,3 +477,2 @@
   },
-  "model": "opus[1m]",
   "skillOverrides": {
@@ -676,11 +675,4 @@
   },
-  "feedbackDrafts": "off",
-  "effortLevel": "high",
   "advisorModel": "fable",
   "autoMemoryEnabled": false,
-  "theme": "dark",
-  "switchModelsOnFlag": true,
-  "remoteControlAtStartup": true,
-  "inputNeededNotifEnabled": true,
-  "skipAutoPermissionPrompt": true,
   "autoMode": {
```

Le retrait d'`advisorModel` et du hook appartient au lot 2. Dans la configuration
active, aucune valeur ne change : seul le lien devient un fichier.

## À adapter

`link.sh`, `doctor.sh` (lien attendu, modèle attendu, comptage des refus), la ligne
d'état (lit l'effort dans le dépôt), `lib/profile.sh` et `lib/detect-plugins.sh`
(lisent déjà le fichier utilisateur), BDR-131. Effort : un `/feat`, avant la fusion du
lot 2.

## Sans attendre

Si la piste A n'est pas prête, la fusion du lot 2 demandera d'enregistrer d'abord les
préférences locales, ou de les reporter à la main dans le fichier fusionné.
