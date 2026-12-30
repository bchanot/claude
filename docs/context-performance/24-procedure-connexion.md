# Essai avec ta vraie connexion : procédure à lancer toi-même

Rien ici n'a été exécuté. But : savoir si deux versions peuvent partager une connexion, et si
elle se renouvelle sans te déconnecter. L'étape 3 s'étale sur une journée d'attente.

## Avant de commencer

- Choisis un moment où te reconnecter ne gêne pas. Enregistre le travail des sessions ouvertes.
- Les dossiers d'essai n'ont **aucune de tes protections** : n'y demande que « réponds OK ».
- **Ne copie, n'affiche et n'envoie jamais** `.credentials.json`, `.claude.json`, ni un jeton.
  Un lien suffit.
- **Jamais `/logout`** dans un dossier d'essai : cela pourrait déconnecter toutes tes sessions.
- Linux seulement : procédure à refaire pour macOS et son trousseau.

```bash
mkdir -p "$HOME/essai-cc/A" "$HOME/essai-cc/B" "$HOME/essai-cc/vide"
echo "Commence chaque réponse par MARQUE-A" > "$HOME/essai-cc/A/CLAUDE.md"
echo "Commence chaque réponse par MARQUE-B" > "$HOME/essai-cc/B/CLAUDE.md"
cd "$HOME/essai-cc/vide"
```

## Étape 1. Dossier séparé, sans partage
```bash
CLAUDE_CONFIG_DIR="$HOME/essai-cc/A" claude
```

Attendu : il demande une connexion. **Ne te connecte pas**, quitte. Sinon, arrête-toi et note-le.

## Étape 2. Partage par un lien
```bash
ln -s "$HOME/.claude/.credentials.json" "$HOME/essai-cc/A/.credentials.json"
ln -s "$HOME/.claude/.credentials.json" "$HOME/essai-cc/B/.credentials.json"
```

Ouvre A et B dans deux terminaux, avec la commande de l'étape 1. Réponds aux questions
d'accueil (thème, dossier). Si une connexion est encore proposée, quitte et note-le. Sinon,
écris « réponds OK ».

| À regarder | Bon signe | Mauvais signe |
|---|---|---|
| réponse | MARQUE-A dans A, MARQUE-B dans B | demande de connexion |
| `/status` | ton compte habituel | autre compte, ou clé d'API |
| une session habituelle | répond encore | demande de connexion |

## Étape 3. Renouvellement

Laisse A, B et une session habituelle ouvertes. Écris « réponds OK » dans les trois, presque
en même temps, après quelques heures, puis le lendemain. Après chaque passage :

```bash
for d in A B; do test -L "$HOME/essai-cc/$d/.credentials.json" && echo "$d : lien gardé"; done
stat -L -c '%y' "$HOME/essai-cc/A/.credentials.json"
```

La seconde commande donne l'heure de la dernière écriture, sans lire le contenu. Si elle a
changé, un renouvellement a sans doute eu lieu. **Réussi** : heure changée, deux liens gardés,
trois réponses. **Échec** : un lien devenu fichier, ou une session qui demande une connexion.
Un succès ne prouve pas l'absence de conflit entre deux renouvellements simultanés.

## Étape 4. À distance

1. Dans A, tape `/remote-control` et écris depuis ton téléphone. Attendu : MARQUE-A.
2. Ouvre une session cloud et demande « quelle est ta marque ? ». Attendu : aucune, elle ne lit
   pas ta machine.

## Retour arrière

Quitte A et B, puis retire les liens. `rm` sur un lien laisse le vrai fichier en place.
```bash
for d in A B; do f="$HOME/essai-cc/$d/.credentials.json"; if test -L "$f"; then rm "$f"; else echo "$d : pas un lien, ne touche à rien"; fi; done
```

Ouvre une session normale, sans la variable. Si elle demande une connexion, tape `/login`.
Un lien devenu fichier contient une vraie connexion : supprime-le toi-même, sans l'ouvrir.

## Ce que tu me rapportes

Pour chaque étape : réussi ou échec, et le message affiché, sans contenu de fichier ni capture
de ton compte. Échec à l'étape 3 : pas de lien, il faudra une connexion par dossier, ou une
réponse officielle sur la variable citée dans `23-session-essais.md`.
