# Lot 3 : barrière des fournisseurs externes (conception)

**But** : aucun contenu de projet n'atteint un modèle externe sans ton accord pour ce projet.

## Ce que l'inventaire change

- gstack a une seconde route vers OpenAI, sans Codex : son programme de maquettes. Il est installé, seule l'absence de clé l'arrête.
- Higgsfield et 21st ont des identifiants sur cette machine : ils peuvent servir dès maintenant.
- graphify utilise Gemini sans demander dès qu'une clé Google est présente.

## Conception

1. **Liste privée** `~/.claude/project-policy.json` (droits 600), partagée avec le lot 4 : par dossier de projet, une classe (`personal`, `client`) et les fournisseurs admis. Absente, illisible ou projet non listé : tout est refusé.
2. **Projet** = racine du dépôt principal, worktrees compris. Si la session et la commande visent deux projets, la règle la plus stricte s'applique. Hors dépôt : inconnu.
3. **Hook** sur les commandes et sur les outils des connecteurs de fournisseurs. Il refuse un appel (`codex exec`, programme ou adresse d'un fournisseur), pas un simple test de présence. Au-delà d'une taille ou en cas de doute après détection : refus.
4. **Lanceur commun** `lib/provider.sh` : `check`, `run`, `list`. Il lit la liste, retire les clés qui ne concernent pas l'appel, borne le temps. `deepseek-delegate` y passe pour le contrôle du projet ; l'adaptateur complet reste au lot 17.
5. **gstack** : le refus dit de continuer comme si Codex était absent. Le dossier de gstack n'est pas modifié.
6. **Clés** : au démarrage du lanceur et dans le diagnostic, une clé de fournisseur présente dans l'environnement est signalée par son nom, jamais par sa valeur.
7. **Filtrage réseau natif** : essai jetable, résultat documenté, aucune activation.

## Trois familles

| Famille | Exemples | Règle |
|---|---|---|
| Modèles et génération | Codex, OpenAI, Gemini, DeepSeek, Kimi, Qwen, Mistral, Higgsfield, génération 21st | refusé sans accord par projet |
| Services qui reçoivent une question | documentation (ctx7), recherche web, catalogue 21st, données SEO, contrôleurs de sites | **ouverts** (validé le 28 décembre), interdiction possible par projet ; la requête doit rester générique |
| Connecteurs de compte | messagerie, fichiers, notes | hors du hook ; réglage natif par projet, documenté |

## Précisions validées le 28 décembre

- L'autonomie de recherche des agents et des workflows est conservée.
- Une requête exclut noms de clients, extraits de code privé, secrets, chemins personnels, adresses internes, informations confidentielles. La documentation sépare deux colonnes : ce que le hook contrôle (noms de la liste privée, secrets reconnaissables, chemins personnels, adresses internes) et ce qui repose sur les seules instructions (code privé reformulé, nom absent de la liste, information confidentielle en langage courant).
- Connecteurs externes : politique selon le projet et les données concernées.
- Télémétrie facultative et synchronisation externe de mémoire : désactivées par défaut ; leur état est vérifié et signalé, aucun réglage actif n'est changé.
- Fournisseurs de modèles : interdits par défaut, accord explicite par projet. Aucun fournisseur réel installé ou activé.

## Trous qui resteront

Un script, un alias ou une variable qui appelle un fournisseur ; une clé donnée au programme de maquettes ; un dépôt qui désactiverait les hooks (à vérifier). Ils seront publiés. Seul un filtrage réseau du système les fermerait.

## Preuves

Faux programmes et faux serveur local, témoin positif à chaque refus, essais de contournement par le dépôt, liste cassée, texte qui parle de Codex sans l'appeler. Temps ajouté par commande mesuré.

**Raccordement** à `settings.json` : après la fusion du lot 2 et ton accord sur le diff. D'ici là le hook existe sans effet.
