
## 0.5.8 — 2026-12-22 — build publié dans l'expérience par Open Cloud
- `tools/roblox/publish_place.py` : envoie un `.rbxl` dans une place (API Place Publishing, version `Saved` ou `Published`). La publication par Studio échouait (liste des expériences : « Échec de la récupération », session web de Studio sans authentification).
- Clé Open Cloud : système `universe-places` (write) **limité à l'expérience « Roblox AI Studio »**, en plus de `assets` (read/write) et `asset-permissions` (write).
- `RobloxAIStudio_test23.rbxl` (stylua, selene, luau-lsp, `rojo build` OK) envoyé dans la place 100553233811972 (univers 10792684789) : **version 5, `Saved`** (pas encore en ligne). Expérience toujours privée.
- **Non vérifié** : affichage des 20 modèles Blender dans la place (permission d'univers accordée, mais aucun Play dans l'expérience publiée n'a encore été fait).
- **Republié le 2026-12-22 : version 6** de la place `100553233811972` (expérience `10792684789`, toujours privée), envoyée en « Published » par `tools/roblox/publish_place.py` (clé Open Cloud de l'utilisateur, limitée à cette expérience), depuis `rojo build` → `RobloxAIStudio_pub.rbxl` avec les 28 icônes et les 18 sons.
- Vérifié avant : dans une place locale (non rattachée à l'expérience), les icônes sont placées mais leurs images ne se chargent pas (« Authentication required to access Asset ») : c'est attendu pour des contenus « Restreints ». **Non vérifié dans la place publiée** : la session de Studio demande une reconnexion au compte Roblox.
- 2026-12-22 : `RobloxAIStudio_test23.rbxl` publié en ligne (`Published`) dans la place 100553233811972 : **version 7**. Expérience toujours privée (propriétaire seul). Affichage des décors Blender en jeu : à vérifier.

## 0.5.9 — 2026-12-22 — décors Blender, lot 3
- `tools/blender/decor_props3.py` : comptoir arrondi des départements (marbre, plateau en verre sombre, 2 liserés néon), quai de transport de l'atrium (plateforme Ø 7, 6 nervures, 3 anneaux néon + point central), poubelle de parc (cylindre arrondi, fente, bandeau néon). 7 pièces (320 à 1 628 triangles). Aperçus : `captures/blender/decor3_*.png`.
- Envoyées par Open Cloud (27 pièces au total, toutes Approved) et autorisées pour l'univers 10792684789.
- `DecorMeshes` : décors `Counter`, `HubPad`, `Bin`. `MarketBuilder` : comptoir Blender dans les 6 départements (le modèle garde le nom `Counter`) ; 12 quais de l'atrium en Blender, le cylindre `HubPad_i` reste (collision, invite, attribut) mais invisible. `PlatformBuilder` : une poubelle à côté de chaque banc des parcs. `StudioBuilder` non modifié (fichier en cours de travail dans une autre session).
- Vérifié : stylua, selene (0/0), luau-lsp (0 erreur), `rojo build`. **Non publié, non vérifié en jeu.**

## 0.5.10 — 2026-12-22 — interfaces plus belles et plus vivantes
- `UITheme` : palette bleu nuit (à la place du charbon chaud), corail pour l'action principale, or pour les DevBux, une couleur par application (`UITheme.Tints`) ; boutons en relief, ombres `UIShadow`, apparitions en ressort, compteurs animés, confettis (respecte « Réduire les animations »).
- DevOS : fond d'écran au crépuscule, dock flottant, solde animé, menu Démarrer, fenêtres arrondies. Boutique : décors illustrés, prix en rouge si trop cher. Stats, BloxHub, Assistant (points de saisie, barre d'étapes), HUD de jeu et panneaux de la ville repris sur ce thème.
- Vérifié (test44) : 146 tests réussis, 0 échec ; stylua, selene 0/0. Play sur ordinateur et iPhone 13 simulé pendant le travail.
- **Non vérifié** : icônes et sons réels (ne se chargent pas en place locale), onglet Publicité, « Mes projets », fenêtres vendeur et invitation, vrai écran tactile.
- **Publié le 2026-12-22 : version 9** de la place `100553233811972` (`Published`, commit 9a5dcad). Pas encore contrôlé en jeu dans la place publiée.

## 0.5.11 — 2026-12-22 — correction : mort à l'arrivée dans le jeu
- Cause : la ville met environ 5 s à se construire (chargement des décors), mais Roblox faisait apparaître le joueur après 1 à 2 s : il tombait dans le vide et mourait avant de réapparaître au lobby.
- `default.project.json` : `Players.CharacterAutoLoads = false`. `init.server.lua` : `openSpawns()` fait apparaître les joueurs présents et réactive l'apparition automatique une fois la ville prête.
- Vérifié en Play (test45, un joueur) : une seule apparition, sur le `HubSpawn`, sans mort ; réapparition au lobby après une mort.
- **Publié le 2026-12-22 : version 10** de la place `100553233811972` (`Published`, commit a53135b). Pas encore contrôlé en jeu dans la place publiée.

## 0.5.12 — 2026-12-22 — confort et sensations dans les jeux générés
- Réapparition en 1,5 s (`Players.RespawnTime`).
- Saut : marge de 0,12 s après le bord, appui mémorisé 0,15 s avant l'atterrissage (`GameFeel`, `AI_CORE_JumpAssist`), pendant un jeu généré seulement.
- Plus de vies : retour au départ avec les objets conservés ; le chrono continue. « Rejouer » remet tout à zéro.
- Aimant : objets ramassés à 5 studs (serveur) ; la copie visible vole vers le joueur ; son plus aigu en série (max 1,6).
- Vérifié (test46) : 153 tests réussis, 0 échec ; selene 0/0 ; en Play : aimant, réapparition (1,84 s mesurées), objets conservés, saut normal (un seul), marge au bord.
- **Non vérifié** : appui juste avant l'atterrissage en Play, sons (ne se chargent pas en place locale), tactile. **Non publié.**
- **Publié le 2026-12-22 : version 11** de la place `100553233811972` (`Published`, commit a88def8). Expérience toujours privée. Pas encore contrôlé en jeu dans la place publiée.

## 0.5.13 — 2026-12-22 — logos, pièce DevBux et bulles ajustées
- 18 logos originaux (`tools/icons/make_logos.py` → `assets/logos/`), envoyés par Open Cloud et autorisés pour l'univers 10792684789. Pièce DevBux : hexagone doré avec un « D », à la place de « DB » dans les fenêtres.
- Ville (`AI_CORE_CityHUD`) : boutons carrés Boutique et Studios à gauche, Mes jeux à droite, compteurs visites / DevBux en bas à gauche (en haut à gauche au tactile, à cause du joystick). Boutique et Mes jeux s'ouvrent en ville ; créer un jeu reste au PC.
- `UITheme.fitBubble` : une bulle suit la longueur de son texte, marges égales. Utilisé par le HUD de jeu, les messages et les bannières. Boutons du panneau Studios à la largeur de leur texte.
- HUD de jeu : message court toujours sous les bulles du haut ; boutons placés selon `PreferredInput` (suit l'appareil en direct).
- Piège Roblox constaté en Play : `IsLoaded` n'émet pas de signal de changement, et une image rognée hors de sa zone ne se charge pas. `UITheme` surveille donc le chargement (`whenLoaded`).
- Vérifié (place d'aperçu locale, logos injectés) : 155 tests réussis, 0 échec ; stylua, selene 0/0 ; Play sur ordinateur, iPhone 6 Plus et iPhone 7 simulés ; aucun texte débordant sur les écrans ouverts (ville, HUD, Assistant).
- luau-lsp : 2 alertes, sur des lignes non modifiées ici (`Core.lua:524`, `AI_CORE_Interface.client.lua:955`).
- **Non vérifié** : logos chargés depuis Roblox dans la place publiée, invitation de studio, onglet Publicité, vrai téléphone.
- **Publié le 2026-12-22 : version 13** de la place `100553233811972` (`Published`, commit 7ac5395, `RobloxAIStudio_test48.rbxl`). Contient aussi les 10 sons Sonniss de la version 12. Expérience toujours privée. Pas encore contrôlé en jeu dans la place publiée.

## 0.5.14 — 2026-12-22 — mascotte, icônes de l'atelier IA et animations au clic
- 16 icônes découpées dans `assets/icones_ia/planche.webp` (`tools/icons/cut_sheet.py`), envoyées par Open Cloud et autorisées pour l'univers 10792684789.
- Assistant : robot mascotte cliquable, qui change de pose (réfléchit, construit, fête, échec) ; onglets, Tester, Publier, Générer, Envoyer avec logo ; confettis quand un jeu est terminé.
- `UITheme.Moves` : un mouvement par icône au clic, avec étincelles ; clics rapprochés = son plus aigu et plus d'étincelles. Coupé par « Réduire les animations ». L'action du bouton n'est pas retardée.
- Corrigé : à l'appui, un bouton de largeur fixe pouvait cacher son icône. `upload_ui_assets.py` : plantage sur les sons `v2_`.
- Vérifié : 156 tests réussis, 0 échec ; stylua, selene 0/0 ; vrais clics sur ordinateur (ville, Assistant, dock) ; mise en page sur iPhone 7 simulé. Ensuite, seule la largeur de 4 boutons a changé (+8 px, contrôlée en direct).
- **Non vérifié** : images et sons dans la place publiée, vrai téléphone, pose « fête » en fin de génération (la sauvegarde manque en local, donc « à revoir »).
- **Publié le 2026-12-22 : version 14** de la place `100553233811972` (`Published`, commit a692c12, `RobloxAIStudio_test49.rbxl`). Expérience toujours privée. Pas encore contrôlé en jeu dans la place publiée.

## 0.5.15 — 2026-12-22 — store « Jeux » : jouer aux jeux de tout le monde
- Bouton « Jeux » en ville et application au PC : à la une, rangées (dont nouveautés et mieux notés), recherche, filtres par décor, fiche d'un jeu (jouer, pouces, avis, signaler), page d'un créateur, abonnements. Affiches dessinées par décor (`StorePosters`).
- Serveur (`Store/`) : catalogue partagé entre serveurs (`AIC_Store_v1`), jeux rejoués dans 8 zones à part même si le créateur est absent. Voter ou écrire un avis demande d'avoir joué ; jamais sur son propre jeu ; avis filtrés.
- Vérifié en Studio : 174 tests réussis (dont 18 du store) ; Play avec 8 jeux de démonstration : jouer, quitter, fiche rouverte, pouce, abonnement, avis ; accueil et fiche sur iPhone simulé en paysage.
- **Non vérifié** : DataStore réel, deux joueurs ou deux serveurs réels, recherche au clavier, pages créateur et « Suivis » à l'écran, vrai téléphone, icônes des jeux (ne se chargent pas en place locale). **Publié le 2026-12-22 : version 15** de la place `100553233811972` (`Published`, expérience toujours privée) : store du commit a87f9ad, ville du commit 4d43639 (sans la refonte en cours) ; 174 tests réussis sur ce fichier. Pas encore contrôlé en jeu dans la place publiée.

## 0.5.16 — 2026-12-22 — refonte visuelle « Neo Developer City »
- Seuls les 5 scripts qui dessinent la ville changent (`CityKit`, `CityAtmosphere`, `PlatformBuilder`, `StudioBuilder`, `MarketBuilder`) ; aucun service, remote, sauvegarde ou interface modifié, aucun script ajouté.
- Nuit bleue, matières sobres, néons réduits aux contours et enseignes. Parcs (haies, terrasses, pergolas), métro décoratif (rail circulaire, 4 stations, rames à l'arrêt), promenade derrière les studios, panneaux publicitaires, habitants immobiles.
- 12 studios : façade et couronnement propres à chacun, support de logo, vitrine de récompense, abri de métro. Intérieurs inchangés.
- Centre : Developer Tower (4 écrans géants), galerie (Hall of Fame, Awards, statistiques, classement : emplacements vides), terrasse (Event Center, maquettes des 5 niveaux de siège), 2 grands escaliers, 5 stands.
- Corrigé : le garde-corps en verre du toit masquait le bas des enseignes des studios ; fentes d'herbe entre les dalles de la route.
- Vérifié en Studio : 174 tests, 0 échec ; invites, portes, ascenseurs, sièges et bases identiques à avant (371 éléments : mêmes noms, attributs et positions). En Play : 2 escaliers montés et descendus, entrée à pied dans les 12 studios, transport, ascenseur, 4 boutons, création et lancement d'un jeu.
- 8 868 pièces (5 901 avant), 75 lumières (79 avant).
- **Non vérifié** : place publiée avec les décors Blender, fluidité sur un vrai téléphone.
- **Publié le 2026-12-22 : version 16** de la place `100553233811972` (`Published`, commit 3013537, `RobloxAIStudio_test53.rbxl`). Expérience toujours privée. Pas encore contrôlé en jeu dans la place publiée.

## 0.5.17 — 2026-12-22 — bonus, pouvoirs et progression
- Chaque jeu généré avec un parcours (3 plateformes ou plus) reçoit 3 trampolines, 3 étoiles bonus en hauteur et 1 à 4 pouvoirs (vitesse, aimant, bouclier), posés par `Engines/Extras`. Les jeux déjà sauvegardés en profitent à leur reconstruction.
- `AdventureRuntime` : score avec combo (jusqu'à x5), pouvoirs, bouclier avec répit de 2,5 s ; `onWin(player, run)` à la victoire.
- Côté joueur : ruée au niveau 2 (F, R1, bouton tactile ; `AI_CORE_Abilities`), double saut au niveau 4 (`AI_CORE_JumpAssist`), points qui s'envolent, écran de fin à 3 étoiles (`AI_CORE_Progress`).
- Progression sauvegardée dans le profil (`progress`) : 30 niveaux, récompenses en DevBux, 7 traînées, 3 quêtes par jour, cadeau du jour. XP réduite quand on refait le même jeu le même jour. Application « Progrès » en ville et au PC. Règles : `ProgressRules` ; serveur : `ProgressService`, `ProgressNet`.
- Vérifié : 191 tests, 0 échec (dont 17 de `ProgressTests`) ; stylua, selene 0/0. Play : trampolines, pouvoirs, bouclier, ruée (clavier et appui tactile simulé), double saut, écran de fin, Rejouer, quêtes, cadeau et traînée ; mise en page sur iPhone 17 Pro simulé.
- **Non vérifié** : sauvegarde réelle (DataStore absent en local), manette, tablette après le déplacement du bouton « Ruée », sons, vrai téléphone, triche sur les déplacements (saut et ruée sont calculés côté joueur).
- **Publié le 2026-12-22 : version 17** de la place `100553233811972` (`Published`, `RobloxAIStudio_test59.rbxl` : commit 04cf426 + `Extras`, `AI_CORE_Abilities`, `AI_CORE_Progress` du commit 0c780fd, sans la génération de mini-jeux en cours). Expérience toujours privée. Pas encore contrôlé en jeu dans la place publiée.

## 0.5.18 — 2026-12-22 — une idée en deux mots donne un vrai mini-jeu
- **Plus de questions** : n'importe quelle idée (« zombies », « tour », « course dans la glace ») lance la construction tout de suite. « Surprends-moi ! » (ou « go » sans rien d'autre) invente l'idée et la montre. « sans pièces », « plus difficile », « ajoute un boss » modifient le jeu en cours.
- **8 genres complets** (`Engines/Recipes`) : parcours, tour, arène, survie, labyrinthe, course, simulateur, chasse au trésor ; ils se combinent (« tour avec des zombies »). Le genre complète ce que le joueur n'a pas précisé ; ce qu'il a demandé reste prioritaire.
- **Nouvelles mécaniques jouables** : ennemis par vagues avec 3 variantes et un boss, épée, survie au temps, lave qui monte, plateformes mobiles ou qui disparaissent, labyrinthe, course avec accélérateurs, argent, améliorations et monument à acheter (`EnemyRuntime`, `GameModes`, `Movers`, `Builders/_Course` et nouveaux builders). Décor autour du terrain (`Engines/Scenery`).
- **Contrôle qualité** : labyrinthe résoluble, ennemis prêts, jeu gagnable. Réparation du parcours : points de contrôle et arrivée reconstruits avec les plateformes.
- **Écran simplifié** : idées en un clic, une seule ligne de texte (Entrée pour envoyer), une phrase d'avancement, un grand bouton « Jouer ». Les réglages de mode, le bouton « Générer » et le journal d'étapes ont disparu.
- Côté joueur : `AI_CORE_GameWorld` (ennemis animés, lave, plateformes, boutique), ligne d'état dans le HUD, guide limité au jeu en cours et pointé vers le prochain point de contrôle.
- Correction : « Retour au PC » pendant une mort laissait le joueur debout et sans bouton ; il est maintenant refusé jusqu'à la réapparition.
- Course : toutes les portes sont obligatoires, dans l'ordre. Deuxième étoile de l'écran de fin possible dans tous les genres (chrono en course, victoire en arène).
- Les jeux déjà sauvegardés gardent leur ancien terrain (réglages absents = ancien comportement).
- Vérifié : 233 tests, 0 échec ; stylua, selene 0/0. Play (test60 à test66) : zombies, tour avec lave, labyrinthe, simulateur, course, surprise ; un clic sur une idée puis « Jouer », vagues et boss jusqu'à la victoire, lave mortelle, achat, retour au PC.
- **Non vérifié** : téléphone et manette, plusieurs joueurs dans le même jeu, sauvegarde réelle (DataStore absent en local), équilibrage par de vrais joueurs.
- **Publié le 2026-12-22 : version 18** de la place `100553233811972` (`Published`, `RobloxAIStudio_test66.rbxl` ; 233 tests réussis sur ce fichier). Contient aussi les stands (0.5.19) et le fond animé en cours, avant ses retouches du commit 712acc4. Expérience toujours privée. Pas encore contrôlé en jeu dans la place publiée.

## 0.5.19 — 2026-12-22 — stands utilisables
- Chaque stand et chaque vendeur de la ville a une invite « Ouvrir » : Modèles IA, Matériel, Décors, Business Center (chiffres et pub) ; Game Market, Publish Center et Mission Center ouvrent l'application correspondante. Fenêtre : `AI_CORE_Stands.client.lua` ; pièces communes avec la Boutique du PC : `ShopUI`, `ThemeScenes`.
- 5 modèles IA (Pixie, Nova, Atlas, Orion, Zénith) en DevBux : plus le modèle est bon, plus les jeux créés sont riches (`Engines/ModelBoost.lua`). Les quantités demandées par le joueur sont respectées. Ils remplacent les 9 outils IA sans effet.
- Le matériel (réservé au directeur) augmente vraiment les visites ou les gains hors ligne. Un PC inférieur à celui du studio n'est plus vendu.
- Vérifié en Play (un joueur) : les 7 menus, achat d'un modèle et de matériel, jeu créé avec Zénith, affichage sur iPhone 6 Plus simulé.
- **Non vérifié** : place publiée, sauvegarde réelle (DataStore indisponible en local), vrai écran tactile.
- Les nouveaux genres de mini-jeux sont enrichis aussi ; en « facile », pas d'ennemis en plus ni de labyrinthe agrandi. Fusionné dans `pc-devos` : 232 tests, 0 échec.

## 0.5.20 — 2026-12-22 — icônes 3D et fonds animés des fenêtres
- 16 logos en version 3D et 14 images d'effets (`assets/logos/png3d`, `assets/fx`, `tools/icons/make_fx.py`), envoyés par Open Cloud et autorisés pour l'univers 10792684789.
- `Backdrop` : un fond animé par fenêtre de la ville (Boutique, Jeux, Mes jeux, Progrès, Studios), gerbe de pièces après un achat, un cadeau ou une quête. Il s'efface pendant la marche, s'allège sur téléphone ou si le jeu rame, et reste fixe avec « Réduire les animations ».
- Ouverture des fenêtres en ressort, lignes en cascade, boutons du HUD animés. Le conseil du haut se cache quand une fenêtre est ouverte.
- Vérifié : 233 tests, 0 échec ; stylua, selene 0/0. Play sur une copie avec les images intégrées : les 5 fenêtres, achat, cadeau, marche, fermeture, iPhone 13 simulé, animations réduites (forcées dans la copie).
- **Non vérifié** : chargement des images envoyées dans la place publiée, vrai téléphone, fenêtres du PC en jeu.
- **Publié le 2026-12-22 : version 19** de la place `100553233811972` (`Published`, `rojo build` du commit 7229955 ; 233 tests réussis sur ce fichier). Expérience toujours privée. Pas encore contrôlé en jeu dans la place publiée.

## 0.5.21 — 2026-12-23 — les menus au style de la maquette
- Fenêtres de la ville (Boutique, Jeux, Mes jeux, Progrès, Studios) et menus des stands : en-tête coloré à pois avec le logo 3D qui dépasse, contour épais, croix rouge, cartes de couleur, titres cernés, boutons en relief, prix sur bouton vert (gris si trop cher). Pièces communes dans `UITheme` et `WindowManager` (option `big`) ; les fenêtres du PC en héritent, en plus compact.
- Boutique : bandeau « À la une » (prochain décor à acheter), onglets à logo à droite, articles en grille. Studios : vraie fenêtre avec une croix, les compteurs restent visibles.
- Téléphone : la liste des joueurs de Roblox recouvrait le bouton « Jeux » et bloquait ses appuis ; elle est masquée sur petit écran.
- Stands : l'article visé garde son cadre doré et s'affiche en entier.
- Vérifié : 233 tests, 0 échec ; stylua, selene 0/0, sur une copie du commit 2e4ad15 avec ces seuls changements. Play avec les images intégrées : les 5 fenêtres, stand Matériel, achat d'un décor, studio fondé, bureau du PC, iPhone 13 simulé.
- **Non vérifié** : place publiée, vrai téléphone, les autres stands un par un, écran de fin de partie, avec les nouveaux genres en cours dans l'autre session.
- **Publié le 2026-12-23 : version 20** de la place `100553233811972` (`Published`, commit 2e4ad15 + les fichiers de menus du commit 59147c5, sans les nouveaux genres ni les compagnons IA ; 233 tests réussis sur ce code). Expérience toujours privée. Pas encore contrôlé en jeu dans la place publiée.

## 0.5.22 — 2026-12-23 — compagnons IA
- L'IA équipée suit chaque joueur en 3D (`AI_CORE_Pets.client.lua`, affichage local) : Pixie, Nova, Atlas, Orion, Zénith, modélisés d'après les images de l'utilisateur (`tools/blender/ai_pets.py` → `assets/pets/*.fbx`, `AIPetParts`). Elle flotte à droite derrière lui, regarde devant en marche et vers la caméra à l'arrêt ; flammes, globe, anneau et ailes animés.
- Effets par rang (`AIPets`, champ `fx`) : aura, étincelles, lignes de code, tokens ; traînée dès Nova, anneaux de code et tokens en orbite dès Atlas, colonne de lumière et ondes pour Zénith. Réduits pour les autres joueurs, coupés au loin, calmes avec « Réduire les animations ».
- Serveur : attribut `AIC_Model` (`BloxHubService`), modèles chargés par `World/PetModels.lua` ; modèle absent = robot simplifié.
- Icônes des 5 IA dans le menu Modèles IA et la boutique du PC (`UITheme.Logos.ia_*`). 5 modèles et 5 images envoyés par Open Cloud, autorisés pour l'univers 10792684789.
- Vérifié (pets_8, avec les vrais assets) : 237 tests réussis (256 après la fusion), 0 échec ; selene 0/0 ; en Play : suivi, achat de Zénith, mort et réapparition, icônes du stand, 60 images/s (un joueur, ordinateur).
- **Non vérifié** : place publiée, vrai téléphone, plusieurs joueurs, boutique du PC, jeu généré.
- **Publié le 2026-12-23 : version 21** de la place `100553233811972` (`Published`, `rojo build` du commit 0784062 : compagnons IA, menus de la maquette et nouveaux genres de mini-jeux, sans les retouches du commit 22e2a99 ; 256 tests réussis sur ce code). Pas encore contrôlé en jeu dans la place publiée.

## 0.5.23 — 2026-12-23 — quinze nouveaux genres de mini-jeux
- 23 genres au lieu de 8, reconnus en quelques mots : jeu des couleurs, sol qui s'effondre, pont de verre, 1-2-3 soleil, balai tournant, catastrophes, défense de base, jeu de tir, ferme, simulateur d'animaux, quiz, livraison, infiltration, football, chambres hantées. Spécification : `docs/superpowers/specs/2026-12-22-nouveaux-genres-design.md`.
- Un genre = un terrain (`Engines/Builders`), des règles côté serveur (`Runtime/Modes`) et son dessin (`AI_CORE_GenreFX`). Difficulté, durée et quantités (« 3 manches », « 5 questions ») s'y appliquent.
- Genre cité avant « avec » : c'est lui qui compte, la suite est un ajout. Un ajout impossible est refusé et dit au joueur.
- Œufs d'animaux : payés en pièces du mini-jeu seulement (ni Robux ni DevBux), chances affichées.
- Retouches après essai : la caméra démarre face au jeu, répit au départ du sol qui s'effondre, visée automatique de près et recul des monstres au tir, vitres et panneaux du quiz lisibles.
- Vérifié (test71) : 256 tests réussis, 0 échec ; stylua, selene 0/0, luau-lsp sans nouvelle alerte ; les 15 genres lancés un par un en Play (un joueur, ordinateur).
- **Non vérifié** : partie complète jouée à la main jusqu'à la victoire (simulée dans les tests), téléphone, manette, plusieurs joueurs, sons, place publiée.
- **Publié le 2026-12-23 : version 22** de la place `100553233811972` (`Published`, `rojo build` du commit 3fe7238). La version 21 contenait déjà les genres, sans les retouches ni la règle « avec ». Expérience toujours privée. Pas encore contrôlé en jeu dans la place publiée.

## 0.5.24 — 2026-12-23 — refonte visuelle : la ville du Lotus
- Ville redessinée : 37 décors Blender courbes (`tools/blender/neo_city.py`, `neo_kit.py` → `assets/meshes/neo/`) : Developer Tower torsadée dans un lotus géant (pétales ouverts le jour, refermés la nuit), 6 couronnes et 3 types de façades pour les studios, tramway, voitures volantes, arbres, palmiers, kiosques. Si un modèle manque, l'ancienne version en blocs est construite.
- Île en terrain Roblox (`Landscape`) : plages, eau, herbe haute, montagnes ; villes lointaines dessinées côté joueur.
- Lumière (`AI_CORE_Sky`) : `LightingStyle.Realistic`, cycle de 16 min commun à tous (jour, heure dorée, coucher, nuit, aube), fenêtres et lampes allumées la nuit. Une ambiance par thème de jeu généré (Lave, Glace, Jungle, Espace, Bonbon, Nuit), en fondu.
- Reflets (`AI_CORE_Mirror`) : Roblox ne propose pas de ray tracing ; une copie de la ville renversée sous le sol poli de la place donne de vrais reflets. Ordinateur seulement, coupés en qualité graphique basse.
- Interactions (`Attractions`, `AI_CORE_CityPlay`) : 12 tremplins, visite aérienne avec « Passer », spectacle lumineux, dalles qui s'allument sous les pas, cercles d'arrivée animés. Vie (`AI_CORE_CityLife`) : tramway, trafic aérien, passants, oiseaux, baleine holographique, 100 % côté joueur.
- `upload_neo.py` n'envoie que les pièces modifiées et met à jour les assets existants sans changer leur numéro. `grant_universe.py --neo` prépare l'autorisation des décors.
- Corrigé en route : modèles aux faces retournées (vitres du tramway invisibles), deux étiquettes en conflit (`AIC_Spin` → `AIC_RingSweep`, `AIC_JumpPad` → `AIC_CityPad`), ambiance Lave trop sombre.
- Vérifié (test94) : 259 tests réussis, 0 échec ; stylua, selene 0/0. luau-lsp : aucune alerte sur les fichiers modifiés. En Play sur ordinateur, un joueur (test88 à test94) : tremplins, visite, spectacle, escalier, ascenseur, jeu généré avec ses trampolines, les 6 ambiances, retour en ville ; console propre ; 58 à 61 images/s sur trois points de vue.
- Coût : environ 3,5 fois plus de triangles qu'avant (ordinateur, qualité 1 : 0,9 à 1,1 M, contre 0,24 à 0,31 M). iPhone 16 simulé, qualité 1 : 0,8 à 0,9 M.
- **Non vérifié** : vrai téléphone (fluidité, chauffe), plusieurs joueurs, manette, « Réduire les animations », place publiée.
- **Publié le 2026-12-23 : version 23** de la place `100553233811972` (`Published`, `rojo build` du commit 1b84641, fichier identique à test94 ; 259 tests réussis sur ce code). Les 37 décors sont autorisés pour l'univers 10792684789 (0 erreur). Pas encore contrôlé en jeu dans la place publiée ; si un décor ne se charge pas, il s'affiche en blocs.

## 0.6.0 — 2026-12-23 — créer un jeu en deux appuis (étape 1)
- Arrivée : un écran dit le but (« Crée ton jeu. Fais-y jouer les autres et deviens le studio n°1 ! ») et propose **Créer mon jeu** ou **Continuer**. Création en images (6, puis 17 dans « Plus d'idées »), « Surprends-moi » ou une phrase. Le studio est donné d'office ; plus besoin d'aller au PC. L'ancien Assistant est retiré (`AI_CORE_Interface`), « Mes projets » reste au PC.
- Dans son jeu : une carte annonce le but à chaque entrée (3 s ou un appui), puis une barre **Modifier / Tester / Publier**. Le robot a quatre ordres (plus dur, plus facile, ajoute des pièces, change le décor) et comprend une phrase.
- Publier : il faut avoir fini son jeu une fois ; la page est déjà remplie, un appui suffit. Vaut aussi pour la mise à jour d'un jeu publié avant cette version.
- Ville : seuls « Créer mon jeu » et « Jeux » au début, le reste après le premier jeu. Une seule ligne dit quoi faire ensuite (`NextStep`) et agit quand on appuie dessus ; elle montre le rang du studio. Le mur « MEILLEURS STUDIOS » affiche les vrais studios du serveur.
- **Création ouverte à tous** : `RestrictToAllowList = false`. L'expérience reste privée.
- Vérifié (Studio) : 315 tests, 0 échec ; stylua, selene 0/0. luau-lsp : aucune erreur de type dans le code du jeu, 2 anciennes alertes ; les fichiers `CreationTests` et `ProgressTests` sont trop gros pour lui. En Play sur ordinateur et iPhone 16 simulé, un joueur : 2 appuis de l'arrivée au jeu, prêt 0,65 s après le deuxième ; les 23 images, « Surprends-moi » et deux phrases donnent un jeu ; robot, publication, nom refusé, autre jeu.
- **Non vérifié** : vrai téléphone et son clavier, manette, vraie sauvegarde (« Continuer » après être parti), plusieurs vrais joueurs, mur avec plusieurs studios en jeu.
- **Non publié.** Avant de publier : limite de joueurs ≤ 12.

## 2026-12-23 — tutoriel joué par le robot
- Joueur sans jeu : à l'arrivée, le robot corail (vraie 3D, `Mascot`) joue une démo de 16 s (`TutorialDemo`) : il crée un jeu, le finit, le publie, les autres arrivent, puis « À toi ! ». Un appui passe à la scène suivante ; « Passer » mène à l'écran d'arrivée. Le bouton « Démo » de l'arrivée la rejoue.
- Ensuite il montre les vrais boutons (`AI_CORE_Tutorial`) : les images de création, puis « Publier » une fois le jeu fini.
- Vérifié en Play (ordinateur, un joueur) : de la démo à la publication. **Non vérifié** : téléphone, manette, sons, « Réduire les animations ». Les dernières positions des bulles « À toi de jouer ! » et « Bravo ! » n'ont pas été revues à l'écran.
- **Publié le 2026-12-23 : version 25** de la place `100553233811972` (`Published`, commit 37d136d, avec la nouvelle interface de test du jeu). 319 tests réussis sur ce fichier exact. Pas encore contrôlé en jeu dans la place publiée.

## 2026-12-24 — intro de chargement animée
- `src/ReplicatedFirst/AI_CORE_Intro.client.lua` (premier script lancé) : la demande « Crée-moi une ville de jeux ! » s'écrit, la ville jaillit du sol, le robot surfe entre les immeubles en musique pendant le vrai chargement (barre réelle, 8 s au moins, 40 s au plus), puis des carreaux s'ouvrent sur la vraie ville et la caméra plonge vers le joueur. Aucune image à télécharger.
- Interface cachée pendant toute l'intro (HUD, invites « E », liste des joueurs, commandes tactiles) : attributs `AIC_Intro`, `AIC_StartOpen`, `AIC_StartReady`. `AI_CORE_Start` n'ouvre la démo ou l'arrivée qu'à la fin. Une erreur de l'intro rend le jeu au joueur.
- La caméra du jeu regarde le ciel vide pendant le vol : sinon la vraie ville est dessinée derrière l'écran (41 → 59 images/s mesurées).
- Musique : « Not Gonna Wait (b 30) », APM Music (Creator Store, 9038584502), 126 BPM mesurés ; constante `MUSIC`.
- Vérifié (Studio, un joueur) : 355 tests, 0 échec ; stylua, selene 0/0 ; Play sur ordinateur et iPhone 16 simulé, vidéo regardée du début à la démo. Pendant la construction de la ville, creux à 6-20 images/s (serveur et client sur la même machine).
- **Non vérifié** : vrai téléphone, « Réduire les animations », joueur qui a déjà un jeu (écran « Continuer »), place publiée et ses sons. **Non publié.**
