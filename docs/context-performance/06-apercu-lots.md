# Aperçu des lots

Aperçu seulement. La roadmap sera écrite après validation de l'architecture.
Effort, coût et gain sont qualitatifs.

| Lot | Contenu | Dépend de | Effort | Gain | Risque de régression |
|---|---|---|---|---|---|
| 1. Fin d'Advisor | six consignes, relecture des constats majeurs rejetés, tests et décisions à amender | rien, **échéance le 5 janvier** | moyen | élevé | un contrôle oublié : relire chaque mention |
| 2. Fournisseurs | liste privée, lanceur unique, refus des appels directs | rien | moyen | élevé (sécurité) | refuser un usage légitime |
| 3. Mesures | extracteur sans texte, prix à jour, durée de conservation | rien | faible | élevé (indirect) | fuite de texte : test dédié |
| 4. Routeur | réponse exacte, route gardée jusqu'au réveil, phase `apply` retirée | 1 | faible | faible | niveau conservé trop longtemps |
| 5. Autonomie | trois catégories, journal des ajustements, compteur d'échecs | 1 | moyen | élevé | décision classée à tort en ajustement |
| 6. Contrats | contrôle avant exécution, liste de sortie, reprise ciblée | 3, 5 | moyen | élevé | critères plus faciles au lieu de plus clairs |
| 7. Consultation | demande, réponse, budget, agent Claude, mesure de valeur | 1, 2, 3 | moyen | moyen, à prouver | attente en plus |
| 8. Exécutants typés | tâches génériques les plus fréquentes | 3 | moyen | moyen | consigne utile oubliée |
| 9. Mémoire | banc élargi, solution la plus simple, magasin privé, promotion | 3 | élevé | moyen | fuite entre projets |
| 10. Codex | adaptateur en lecture seule | 2, 7, accord | moyen | à prouver | confidentialité |
| 11. Infrastructure | version figée, floor-guard, parallélisme | 3 | moyen | moyen | configuration active |
| 12. Observation adaptative | journal par chantier | 3, 6 | faible | plus tard | conclusions trop rapides |

```mermaid
flowchart LR
  L1[1 Fin d'Advisor] --> L4[4 Routeur]
  L1 --> L5[5 Autonomie]
  L1 --> L7[7 Consultation]
  L2[2 Fournisseurs] --> L7
  L3[3 Mesures] --> L7
  L3 --> L6[6 Contrats]
  L5 --> L6
  L7 --> L10[10 Codex]
  L2 --> L10
  L3 --> L8[8 Exécutants typés]
  L3 --> L9[9 Mémoire]
  L3 --> L11[11 Infrastructure]
  L3 --> L12[12 Observation]
  L6 --> L12
```

- **Indépendants dès le départ** : 1, 2 et 3.
- **Jamais en même temps** : 1, 4, 5 et 7, qui modifient les mêmes textes
  (`CLAUDE.global.md`, `lib/effort-shift.md`, contrôles).
- Chaque lot touche la configuration utilisée par toutes les sessions : fusion
  entre deux sessions, après ton accord.

## Décisions attendues

| Décision | Recommandation | Bloque |
|---|---|---|
| Architecture (05) | valider avec les quatre frontières | tout |
| Lot 1 en premier | oui, à cause du 5 janvier | lot 1 |
| Codex sur des projets personnels | oui, avec l'option d'entraînement coupée et des avis demandés à la main | lot 10 seulement |
| Modèle local | reporter jusqu'à une machine adaptée | rien |
