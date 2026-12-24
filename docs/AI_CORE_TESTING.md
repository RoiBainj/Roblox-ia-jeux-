# AI CORE — Tests

## Statut

**Tests automatiques exécutés dans Roblox Studio (2026-12-21, mode Edit, faux DataStore) : 44 réussis, 0 échoué.**
Un premier passage donnait 43/44 : `JSONEncode` accepte une fonction dans une table, `SaveManager` valide désormais
lui-même la sérialisabilité (corrigé, retesté). **Testé en Play (Studio, 1 joueur, 2026-12-21)** : interface (ouverture, saisie, Générer, suivi des étapes, résultat),
génération (4 mécaniques, 10 plateformes, 10 objets, 1 arrivée, 3 dangers, qualité 100 %), HUD, logique objets 10/10 puis
victoire (personnage téléporté sur les objets et l'arrivée par commande). Sauvegarde : « à revoir : projet non sauvegardé »
(fichier local non publié, sans accès DataStore). **Échec de sauvegarde réel testé (4 essais, réglage API de Studio jamais pris en compte, cause non élucidée)** (expérience publiée, accès API non actif : `StudioAccessToApisNotAllowed`, 3 tentatives, génération terminée « à revoir : projet non sauvegardé », pas de plantage). **Annuler / Reprendre testés en Play (actions envoyées par script depuis le client, pas par clic)** : Annuler pendant
l'étape de sauvegarde -> état Cancelled et le reste. Reprendre 2 fois sur une demande NeedsReview -> Running puis NeedsReview ;
3e reprise refusée `RESUME_UNSAFE`. Limite constatée : après une annulation, les tentatives de sauvegarde en cours se terminent
quand même (une écriture réussie pourrait aboutir après l'annulation). Bouton « Reprendre » étendu à NeedsReview (non retesté
par clic). **Non testés** : clic sur les boutons Annuler/Reprendre, écriture DataStore réussie, multijoueur, sauts réels entre
plateformes, mort sur zone de danger, boutons Annuler/Reprendre. Autres vérifications faites :

| Vérification | Outil | Résultat |
|---|---|---|
| Syntaxe Luau de tous les fichiers | stylua | aucune erreur d'analyse |
| Lint | selene (std roblox) | 0 erreur, 0 avertissement |
| Typage (mode nonstrict, définitions Roblox) | luau-lsp analyze | 0 erreur |
| Assemblage du projet | `rojo build` | réussi |

Statut « Testé automatiquement » atteint pour la logique serveur ; « Testé dans Roblox » (jeu généré, interface) pas encore.

## Exécution dans Studio

1. Synchroniser le projet (voir README), ouvrir Studio, lancer **Play** (ou rester en Edit).
2. Barre de commande (côté serveur) :

```lua
require(game.ServerScriptService.AI_CORE.Tests.RunAll).run()
```

Chaque suite imprime `N réussis, M échoués` puis le détail des échecs. Les tests utilisent un faux DataStore, un
horloge simulée et un dossier jetable `workspace.AI_CORE_TestParent` (supprimé après chaque test).
Option : `Config.RunTestsOnStart = true` lance les tests au démarrage en Studio.

## Couverture prévue (correspondance avec les 12 exigences)

| # | Exigence | Test |
|---|---|---|
| 1 | Initialisation | CoreTests « 1. Initialisation » |
| 2 | Enregistrement des modules | CoreTests « 2. » |
| 3 | Création d'une demande | CoreTests « 3. » |
| 4 | Validation du prompt | CoreTests « 4. », « 4b. » ; ValidationTests « 4c.–4g. » |
| 5 | États | CoreTests « 5. » |
| 6 | Annulation | CoreTests « 6. » ; PipelineTests « 6b. » (en cours de génération) |
| 7 | Gestion des erreurs | CoreTests « 7.–7d. » ; PipelineTests « 7e. », « 7f. » |
| 8 | Sélection d'un profil | ValidationTests « 8. », « 8b. » |
| 9 | Planification | ValidationTests « 9.–9c. » |
| 10 | Recherche des mécaniques | ValidationTests « 10. », « 10b. » |
| 11 | Pipeline complet | PipelineTests « 11.–11d. » |
| 12 | Permissions | CoreTests « 12. » ; ValidationTests « 12b. » |

Cas limites couverts : prompt vide, trop long, non-chaîne, mode inconnu, module absent, module invalide, dépendance
manquante, cycle, erreur de génération, reprise, demande annulée, joueur non autorisé, joueur invalide, doublon,
trop de demandes, timeout, sauvegarde en échec / quota / trop volumineuse, requêtes réseau mal formées, limitation de fréquence,
sabotage du monde (arrivée supprimée, script injecté, plateforme déplacée) puis réparation.

## Scénarios manuels obligatoires dans Studio (jeu jouable)

Aucun test automatique ne remplace ces vérifications :

1. Générer `Crée un jeu d'aventure avec des plateformes, des pièces à ramasser et une zone d'arrivée` (Mode `CompleteGame`).
2. Se faire apparaître sur le `Spawn` ; vérifier que le HUD s'affiche (objectif, compteur).
3. Franchir les 10 plateformes sans tricher : **chaque saut est-il faisable ?** (hypothèse non mesurée)
4. Toucher un objet : le compteur augmente, l'objet disparaît. Toucher une zone rouge : le joueur meurt et réapparaît.
5. Toucher l'arrivée **avant** d'avoir tous les objets : rien. Après : « Victoire ! ».
6. Lancer une 2e génération pendant la 1re : refus `TOO_MANY_REQUESTS`. Annuler : le monde disparaît.
7. Avec « Enable Studio Access to API Services » : sauvegarder puis `SaveManager:LoadProject` / `RestoreVersion` sur le vrai DataStore.
8. Test multijoueur local (2 joueurs) : le 2e ne peut ni lire ni annuler la demande du 1er via `AI_Request`.

### Sauts et zones de danger (Play, 2026-12-21)
- **Zone de danger : testé en Play.** Les 3 zones tuent le joueur et il réapparaît (3/3, téléportation sur la zone).
- **Défaut trouvé et corrigé** : dans un écart entre plateformes, la zone de danger (4x1x4) recouvrait tout l'écart (4 studs) et tuait le joueur
  avant le décollage. Elle est maintenant plus étroite que l'écart (marge 1,5 stud de chaque côté) et plus basse (0,4). 44/44 tests après correction.
- **Sauts : NON concluant.** Déplacement et saut scriptés (ni clavier ni manette). Résultats 4/9 et 5/9, échecs surtout quand le décalage
  latéral entre plateformes est de 3 à 5 studs, que mon script (avance en ligne droite) ne corrige pas. Écart de 4 studs et montée de +2 studs
  jamais prouvés franchissables ni infranchissables. À tester à la main.

### Mort en boucle à l'apparition (Play, 2026-12-21)
- Cause probable (non reproduite chez l'utilisateur) : monde vide avant la première génération. Après correction : joueur vivant sur le sol d'accueil avant génération, génération ensuite OK (vérifié visuellement en Play, 1 joueur).
- Corrigé ensuite (0.1.6) : les joueurs présents sont replacés sur le spawn à la fin de la génération. Vérifié en Play (1 joueur) : (0, 2.4, 0.9) -> (-58, 4.4, 0), vivant. 44/44 tests. Multijoueur non testé.

## Conversation (0.2.0)
- Automatique : `Tests.ConversationTests` (11 tests, faux DataStore) — questions, « go », limite de tours de questions, modification = nouvelle version du même projet, réglages (difficulté/quantités), sauvegarde/rechargement, propriété par joueur, échec de sauvegarde, validation réseau, limite de conversations.
- Manuel (fait en Play, 1 joueur) : message vague → questions ; réponse avec difficulté + quantités → génération ; « Historique » liste la conversation, un clic la recharge. La sauvegarde réelle exige une place publiée avec accès API activé.
- Limites : l'assistant ne comprend que des mots-clés ; on ajoute ou précise, on ne retire pas un élément déjà demandé.

## Gameplay (0.3.0)
- Automatique : `Tests.GameplayTests` (14 tests) — analyse (chrono, checkpoints, vies, décor, quantités, minutes → secondes), la dernière quantité / le dernier décor / la dernière difficulté cités l'emportent, génération complète décorée, objets par joueur, arrivée refusée puis victoire chronométrée, points de contrôle, vies, Rejouer (record conservé), un seul jeu actif par joueur, décor sans changement de géométrie, catalogue, Rejouer ouvert à tous / Catalogue réservé, résumé poussé en direct.
- Les règles du runtime y sont appelées directement (joueurs simulés) : ces tests ne couvrent pas la physique.
- Manuel (fait en Play le 21/12/2026, 1 joueur, collisions réelles) : objet ramassé (Taken = 1), point de contrôle 2 retenu, mort → réapparition à 2 studs du point de contrôle avec une vie de moins, objet masqué localement, Rejouer (0 objet, vies rendues, retour au spawn), suggestions de modification (vies, décor espace, chrono), catalogue, résumé en direct.
- Observé une fois et NON reproduit : en build test9, des clics sur les suggestions de modification n'envoyaient rien (le clic était bien reçu). Le build suivant affiche « Génération en cours… » si l'envoi est bloqué ; à surveiller.

## Hub et conversation (0.4.0)
- Automatique : `Tests.HubTests` (11 tests) — hub complet et idempotent, attribution / libération / refus quand tout est pris, terrains séparés et hors de la rue, jeu construit et centré dans la base (carte limitée, contrôles qualité valides, départ non utilisé comme point d'apparition), deux créateurs sans chevauchement, refus sans base, rejoindre/quitter (un seul jeu à la fois, HUD vidé), modification qui garde les joueurs, conversation (récap à puces, questions numérotées avec exemples, plan, « Volcan → Espace », « 8 → 20 », bilan, « merci » et « aide » sans reconstruction).
- Manuel (fait en Play le 21/12/2026, 1 joueur) : apparition devant « Studio de <nom> », invite « Ouvrir mon studio » au bureau (E), conversation (récap + 3 questions → plan → bilan), jeu construit sur le terrain de la base avec décor jungle, Quitter (retour devant le studio, HUD masqué), dalle « Jouer » (message d'accueil, placement au départ, chrono relancé), suggestions sans le chrono déjà présent.
- Non vérifié : marche réelle au clavier jusqu'au bureau (le personnage a été déplacé par commande pendant le test), plusieurs joueurs dans des bases différentes.

## Création simple (0.6.0)
- Automatique : `Tests.CreationTests` (34 tests) — studio d'office, création par image / phrase / surprise, reprise, robot, prochaine étape, classement ; `EconomyTests` (finir avant de publier, un seul jeu pour deux appuis, l'étape suivante part aussitôt) ; `ValidationTests` « 12c. » (accès ouvert à tous).
- Manuel (fait en Play le 23/12/2026, 1 joueur, ordinateur et iPhone 16 simulé) : arrivée → image → jeu (2 appuis), carte du but, Modifier / Tester / Publier, les 23 images une par une, ville avant et après le premier jeu, formulaire BloxHub déjà rempli.
- À faire à la main : vrai téléphone (clavier, pouces), manette, partir puis revenir (« Continuer ») dans une place avec sauvegarde, deux créateurs en même temps (rang et mur « MEILLEURS STUDIOS »).

## Scénario multijoueur (à faire à la main)
Fermer les autres fenêtres Studio, puis mode « Serveur & Clients » avec 2 clients : chaque client ouvre son panneau, envoie un message ; vérifier que l'historique de chacun ne montre que ses conversations, que chaque joueur ramasse ses propres objets (un objet pris par A reste visible pour B), que les points de contrôle, vies et chrono sont propres à chacun, et que « Rejouer » ne relance que la partie de celui qui clique. Vérifier aussi : chaque joueur reçoit une base différente, son jeu est construit sur son terrain, le joueur B peut jouer au jeu de A avec la dalle « Jouer » de la base de A, et l'invite « Ouvrir mon studio » n'est active que dans sa propre base.
