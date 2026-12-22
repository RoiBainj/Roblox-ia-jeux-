# Changelog — AI CORE

## 0.4.4 — Audit sécurité / performance (skills roblox-audit, roblox-performance-optimization)

- Audit : aucune porte dérobée (`require(id)`, `loadstring`), aucun achat, sauvegardes en `UpdateAsync` pour les index ; `AI_Request` valide types, tailles et fréquence, et vérifie la propriété des demandes.
- Corrigé (AdventureRuntime) : une connexion `Died` s'ajoutait à chaque mort sans être retirée avant la fin de la partie ; l'anti-rebond de l'arrivée gardait les joueurs partis.
- Corrigé (CityNet) : la limitation de fréquence passe avant toute validation (une demande invalide coûte un jeton, ce qu'attendait déjà le test S9) ; une demande bloquée ou inconnue ne déclenche plus d'instantané complet de l'état, seulement un avis « trop de demandes » toutes les 2 s au plus.
- Signalé, non modifié : arrivée et objets validés par contact seulement (un tricheur qui se téléporte finit instantanément ; sans enjeu tant que les records ne sont pas sauvegardés).
- Vérifié : selene, luau-lsp, `rojo build` (test22). Non vérifié : suite de tests Studio.

## 0.4.3 — Guidage, retours de jeu, mobile (skills level design, game UX, feedback)

- **Départ orienté** : le spawn des jeux générés regarde le parcours (+X) ; avant, le joueur arrivait face au côté (-Z). La caméra se place derrière lui à l'entrée dans un jeu.
- **Repère d'arrivée** : colonne lumineuse de 40 studs au-dessus de l'arrivée (« GoalBeacon », sans collision ni contact), couleur du décor.
- **Trait de guidage** vers le prochain objectif (objet le plus proche, puis l'arrivée) ; `Config.GuideBeamEnabled` pour le couper (test d'onboarding à l'aveugle).
- **Retours** (script client `AI_CORE_GameFX`, local) : objets qui flottent, éclat + son au ramassage, éclat + flash + son au point de contrôle, flash rouge + son à la mort, confettis à la victoire, compteur d'objets qui saute. `Config.GameFXEnabled`.
- 3 sons de jeu générés : `assets/sfx/game_collect|game_checkpoint|game_hurt.wav` (IDs à coller dans `UITheme.Sounds` : Collect, Checkpoint, Hurt).
- **Mobile** : Rejouer / Quitter / AI Studio sortis de la zone du joystick (bas gauche) et agrandis ; panneau du studio réduit à l'échelle pour tenir sur un téléphone en paysage.
- Vérifié : selene sans nouvel avertissement, luau-lsp sans nouvelle erreur, `rojo build` réussi (test20). Non vérifié : Play, mobile, suite de tests Studio.

## 0.4.2 — Polish de l'interface (skill roblox-ui-polish)

- Nouveau module `AI_CORE_Shared/UITheme` : palette tirée de Developer City (métal sombre, acier, néon cyan/magenta), panneaux à liseré néon, **boutons en relief** (bord assombri dessous, la face s'enfonce à l'appui, survol éclairci, état désactivé par l'attribut `Disabled`).
- Interface du studio et HUD de jeu passés sur ce thème ; onglets secondaires en acier, actions principales en couleur (hiérarchie plus lisible).
- **Palette sonore UI** (6 catégories : survol, appui, ouverture, fermeture, succès, échec), un seul son par catégorie à la fois, SoundGroup « UI ». Succès seulement sur résultat confirmé par le serveur (génération terminée, victoire) ; échec sur erreur serveur ou clic sur un bouton désactivé.
- Sons générés dans `assets/sfx/*.wav` (sources `sfx/patches/`, page d'écoute `sfx/review.html`). **À importer dans Roblox puis coller les IDs dans `UITheme.Sounds`** : tant que c'est vide, l'UI reste silencieuse.
- Vérifié : selene 0/0, luau-lsp sans nouvelle erreur, `rojo build` réussi. Non vérifié : rendu en Play (desktop et mobile), sons dans Roblox.

## 0.4.1 — 12 bases

- 12 bases (au lieu de 6) : une place centrale dallée avec un repère lumineux et un panneau d'accueil, et deux rues (droite et gauche) de 6 bases face à face. Numérotation depuis la place vers l'extérieur : les premiers arrivés ont les bases les plus proches du centre.
- Test H12 : 12 bases par défaut, aucune sur la place, aucune ne se chevauche, la rue dessert toutes les bases.
- Vérifié : 82/82 tests dans Studio ; vue aérienne en Play (12 bases, base 1 attribuée).

## 0.4.0 — Hub, bases et conversation façon assistant

Ajouts
- **Hub** : place centrale + 6 bases (réglable). Chaque joueur reçoit une base : pavillon « Studio de <nom> », bureau avec l'invite « Ouvrir mon studio » (active seulement pour lui), dalle « Jouer », et un terrain où **son jeu est construit**. On apparaît devant son studio ; le bouton affiche « Mon studio · base N ».
- **Visiter les jeux des autres** : dalle « Jouer » de chaque base ; « Quitter » ramène devant son studio ; un seul jeu à la fois ; une modification du jeu garde les joueurs dans la nouvelle version.
- **Conversation façon assistant** (gabarits inspirés des réponses de Claude, toujours sans modèle externe) : récapitulatif à puces, questions numérotées avec exemples (« go » pour laisser choisir), plan annoncé avant de construire, modifications décrites avant → après, bilan (construit, réglages, décor, contrôles, sauvegarde, ce qui manque), idées de suite qui ne proposent pas ce qui existe déjà ; « merci » et « aide » ne reconstruisent rien.
- Suggestions de l'interface : les modifications déjà présentes (chrono, points de contrôle, vies) ne sont plus proposées.

Corrections
- Les jeux de deux créateurs ne se superposent plus : chacun est construit dans sa base.
- Le départ d'un jeu n'est plus un point d'apparition Roblox (avec plusieurs jeux, Roblox en choisissait un au hasard).

Vérifié
- 81/81 tests automatiques dans Studio (11 nouveaux) ; Selene 0/0.
- En Play (1 joueur) : base attribuée, studio ouvert depuis le bureau, conversation complète, jeu construit dans la base, Quitter, Jouer, suggestions filtrées.

Non vérifié
- Plusieurs joueurs (bases différentes, visites) ; déplacement au clavier jusqu'au bureau (déplacé par commande pendant le test).
- En serveur publié, seuls le créateur et la liste blanche peuvent utiliser le studio (`RestrictToAllowList`) : pour que tous les joueurs créent, il faut le désactiver (les limites de fréquence restent actives).

## 0.3.0 — Gameplay, décors et interface

Ajouts
- Mécaniques jouables : **Checkpoints** (réapparition sur le dernier point atteint), **Timer** (chrono, record de session, temps cible), **Lives** (vies ; à zéro, la partie recommence). Mots-clés FR/EN, quantités (« 4 checkpoints », « 3 vies », « 60 secondes », « 2 minutes »), réglages Facile/Difficile.
- **6 décors** (lave, glace, jungle, espace, bonbons, nuit) appliqués après construction ; ambiance nuit/espace côté client.
- **Une partie par joueur** : objets ramassés par joueur (masqués localement), points de contrôle, vies, chrono ; bouton **Rejouer** ; messages courts (point de contrôle, vie perdue, victoire en X s).
- Interface : **suggestions cliquables** (idées de départ, puis modifications), **Catalogue** (mécaniques + statut réel + décors), **résumé du jeu construit en direct** dans la conversation, bouton Catalogue, message « Génération en cours » si l'envoi est bloqué.
- Contrôles qualité : checkpoints posés sur des plateformes, chrono, vies, décor appliqué.

Corrections
- Une modification de jeu dans la conversation ne superpose plus deux jeux : la version précédente du même joueur est retirée.
- Conversation cumulée : la dernière quantité, le dernier décor et la dernière difficulté cités l'emportent (avant : « 8 pièces » puis « 20 pièces » gardait 8 ; « lave » puis « espace » gardait lave).
- Version affichée au démarrage lue dans `Constants` (affichait 0.1.0).

Vérifié
- 70/70 tests automatiques dans Studio (dont 14 nouveaux). Selene : 0 erreur, 0 avertissement.
- En Play (1 joueur, collisions réelles) : ramassage, point de contrôle, mort et réapparition sur le point, vies, Rejouer, décors, suggestions, catalogue, résumé en direct.

Non vérifié
- Multijoueur (2 clients) ; sauvegarde DataStore réelle après le correctif 0.2.2.
- Un défaut observé une fois (clics sur suggestions sans effet, build test9) n'a pas été reproduit.

## 0.2.2 — Correctif clés DataStore (trouvé sur une vraie place publiée)

- **Bug** : dans une place publiée avec l'accès API activé, la sauvegarde échouait : « KeyNameLimit: Key name exceeds the 50 character limit ». Les clés `P_<userId>_<GUID 36 car.>_<n>` et `C_<userId>_<GUID>` dépassaient 50 caractères. Les tests automatiques ne pouvaient pas le voir : le faux DataStore n'imposait pas la limite.
- **Correctif** : `SaveManager` condense les identifiants longs (> 20 car.) en un hachage déterministe de 17 caractères. Le faux DataStore des tests impose désormais la limite de 50 caractères ; test C12 ajouté.
- **Vérifié** : 56/56 tests automatiques en Studio. **Non vérifié** : réécriture réelle dans le DataStore après correctif (à relancer sur la place publiée « AI Studio test »).
- Interface : bouton et panneau déplacés (le chat Roblox masquait le bouton « AI Studio » en haut à gauche).

## 0.1.0 — 2026-12-21
- Aucun prototype « AI CORE v1.0 » n'existait (voir `AUDIT_PHASE0.md`) : base construite à partir de zéro.
- Noyau : `Core`, `RequestManager`, `StateManager`, `ErrorManager`, `PipelineManager` (11 étapes), `DependencyManager`, `ModuleRegistry`.
- Moteurs : `PromptEngine` (règles FR/EN), `PlanningEngine`, `InnovationEngine`, `MechanicRegistry` (15 mécaniques déclarées, 4 construites), `GameBuilder` + 4 builders, `QualityEngine` (11 contrôles), `RepairEngine` (7 corrections, snapshot et retour arrière).
- IA : `AIProfileManager` (5 profils simulés), `ProviderManager` (aucun fournisseur enregistré).
- Stockage : `SaveManager` (DataStore, index + versions, élagage, restauration, quotas/réessais).
- Réseau : `RemoteManager` (liste blanche d'actions, validation, limitation, autorisation).
- Runtime d'aventure pré-écrit + HUD client en lecture seule.
- Tests écrits (CoreTests, PipelineTests, ValidationTests) — **non exécutés**.
- Vérifications statiques : stylua, selene, luau-lsp, rojo build.

## 0.1.1 — 2026-12-21
- Interface client `AI_CORE_Interface` : saisie du prompt (compteur de caractères), choix du mode, suivi des 11 étapes, résultat honnête (construit / non construit / expérimental / à revoir), Annuler et Reprendre. Non testée dans Studio.

## 0.1.2 — 2026-12-21
- Premiers tests exécutés dans Studio : 44/44 après correction de `SaveManager` (validation explicite des données sérialisables).

## 0.1.3 — 2026-12-21
- Interface : le bouton « Reprendre » apparaît aussi pour une demande « À revoir » (NeedsReview), comme le serveur l'accepte.

## 0.1.4 — 2026-12-21
- Parkour : les zones de danger placées dans un écart sont plus étroites que l'écart et plus basses, pour ne plus tuer avant le saut.

## 0.1.5 — 2026-12-21
- Serveur : sol de sécurité `AI_CORE_Lobby` créé au démarrage (sous le sol généré). Avant la première génération le monde était vide : les joueurs tombaient dans le vide et mouriaient en boucle à chaque apparition.

## 0.1.6 — 2026-12-21
- Runtime : les joueurs déjà présents sont replacés sur le point d'apparition quand le jeu généré démarre.

## 0.2.0 — 2026-12-21
- **Conversation par jeu** (`CoreSystems/ConversationManager`) : l'assistant (règles, pas de modèle externe) pose au plus 2 tours de questions (type de jeu, but, difficulté/durée), puis génère à partir de TOUS les messages ; « go » lance tout de suite ; après une première génération chaque message est une modification (même projet, nouvelle version).
- **Sauvegarde des conversations** : `SaveManager` (`SaveConversation/LoadConversation/ListConversations`, clés `CI_<userId>` / `C_<userId>_<id>`, 20 conversations max, 60 tours max). Échec de sauvegarde exposé (`saveError`), jamais masqué.
- **Génération plus poussée** : la difficulté (Easy/Hard), la durée (Short) et les quantités citées (« 15 plateformes », « 8 pièces ») changent réellement les réglages des mécaniques (`PlanningEngine._paramOverrides` → `GameBuilder:CreateStructure`) ; réglages listés dans le résultat.
- Réseau : actions `Chat`, `ListChats`, `LoadChat` ; réponses `ChatReply`, `ChatList`, `ChatHistory`.
- Interface : transcript de chat, « Générer maintenant », « Nouveau jeu », « Historique ».
- Tests : `ConversationTests` (11) → 55/55 en Studio. Vérifié en Play : questions, génération avec réglages (12 plateformes, 8 pièces, écart max, 8 dangers), historique et rechargement.
- **Non vérifié** : écriture DataStore réelle (Studio : place non publiée → erreur affichée honnêtement), multijoueur.

## 0.2.1 — 2026-12-21
- Parkour : le décalage latéral des plateformes est une marche aléatoire (≤ 2 studs entre voisines, borné à ±2). Avant, deux plateformes voisines pouvaient ne plus se chevaucher (décalage jusqu'à 6 pour une largeur de 6) : le saut en ligne droite était impossible.
- Vérifié en Play (physique réelle, entrées injectées par Humanoid:Move/Jump) : 7 cibles sur 7 atteintes (6 plateformes + arrivée), 100 PV. Mort sur zone de danger + réapparition vérifiées au clavier réel. Clic Reprendre : 2 reprises OK, 3e refusée (RESUME_UNSAFE). 55/55 tests.
- Non faisable ici : multijoueur (Studio refuse d'ouvrir les fenêtres client : trop de fenêtres Studio déjà ouvertes) ; sauvegarde DataStore réelle (place non publiée).

## 0.5.0 — 2026-12-22 — Developer City (étapes 1 à 4 du prompt `PROMPT_DEVELOPER_CITY.md`)
- **Ville circulaire** (`World/City/`) remplaçant la rue du hub : île de 620 studs de rayon, mer, esplanade, route circulaire (r 240) avec tirets, bordures néon et trottoirs, 12 allées radiales Market → studios, 12 parcs, éclairage public, arbres.
- **12 studios à 30° exactement**, tournés vers le centre (`StudioBuilder`) : bâtiment vitré sur 2 niveaux (mezzanine + escalier), poste principal `Desk` + 6 postes de travail interactifs (`OpenStudio`), mur d'écrans, salle de réunion, enseigne sur le toit, totem au bord de la route, panneau de statistiques, scène de présentation avec dalle « Jouer », espace personnalisable, quai de transport, zone de jeux (carré aligné sur les axes, ≥ 175 studs entre deux zones).
- **AI CORE MARKET** (`MarketBuilder`) : bâtiment dodécagonal à 12 entrées alignées sur les allées, couronne vitrée « AI CORE MARKET », 12 nervures + halo, noyau holographique de 112 studs (toujours chargé avec StreamingEnabled), anneaux et écrans tournants, 12 quais de transport dans l'atrium.
- **6 départements** (secteurs de 60°) : Game Market, Publish Center, AI Tool Shop (9 outils du catalogue), Model Market (5 aperçus 3D tournants), Hardware Shop (5 PC du catalogue + accessoires), Mission Center (ajouté pour les missions/événements de l'économie). Chaque département : enseigne, comptoir, vendeur PNJ.
- **Transport rapide** (`TransportService`) : destinations calculées par le serveur, délai de 1,5 s par joueur.
- **Catalogue partagé** `AI_CORE_Shared/CityCatalog` (outils, matériel, catégories de modèles) : source unique des prix pour les étapes 6-7.
- **Animations d'ambiance côté client** (`AI_CORE_CityFX`, tags `AIC_Spin` / `AIC_Bob` / `AIC_Pulse`, limitées à 450 studs de la caméra). `Workspace.StreamingEnabled = true` dans `default.project.json`.
- Tests : `CityTests` (7) + `HubTests` H3/H12 réécrits pour la disposition circulaire.
- Vérifié : stylua, selene (0/0), luau-lsp (0 erreur), `rojo build`. **Studio (2026-12-22, test15) : 89 tests réussis, 0 échoué** (dont CityTests 7/7 ; ville = 4451 pièces, 67 lumières). Play : le joueur apparaît devant son studio (base 1), enseigne / statistiques / vitrine affichées ; vues aériennes dans `captures/`. Non testé : transport rapide par clic réel, multijoueur.
- Non fait (étapes suivantes) : portes et ascenseurs, dialogues des vendeurs, rejoindre / créer un studio au choix (la base reste attribuée automatiquement à l'arrivée), boutiques et économie, sauvegarde des studios.

## 0.5.1 — 2026-12-22 — zones de jeux habillées
- `PlatformBuilder.buildPlot` : damier 4×4, grille lumineuse, emblème central pulsé, muret périphérique à liseré néon ouvert côté centre-ville, portique « ZONE DE JEUX · <studio> », 4 tours d'angle, allée depuis l'arrière du studio. Taille inchangée (160 studs) ; tout le décor solide reste hors de l'emprise maximale d'un jeu (150 studs).
- Tests : CityTests C2 vérifie le portique (côté centre) et l'absence de décor solide dans l'emprise du jeu.
- Studio (test16) : 89 réussis, 0 échoué ; ville = 5063 pièces, 67 lumières. Captures : `captures/zones_de_jeux.jpg`, `captures/zone_de_jeux_portique.jpg`.

## 0.5.2 — 2026-12-22 — centre spectaculaire, studios variés
- Market : noyau porté à 170 studs, nervures jusqu'à 150 studs, 2 halos, tambour vitré (3e niveau), 3 anneaux tournants, 4 satellites en orbite, logo holographique « AI CORE » tournant au sommet, 12 colonnes de lumière pulsées et 8 projecteurs qui balaient le ciel sur l'esplanade.
- `CityAtmosphere` (appliqué par `HubManager:Start`) : ambiance de nuit néon (ClockTime 18.3), brume, Bloom, étalonnage léger.
- Studios : 4 silhouettes en alternance (`CityLayout.STUDIO_STYLES`) — Tower (3 étages + héliport), Dome (dôme de verre + anneau incliné tournant), Twin (deux tours + passerelle), Spire (flèche étagée + anneau + antenne). Le rez-de-chaussée et ses fonctions restent identiques.
- Tests : C3 vérifie le noyau ≥ 170, le logo, les 8 projecteurs et les 4 silhouettes. Studio (test17) : 89 réussis, 0 échoué ; ville = 5409 pièces, 67 lumières. Captures : `captures/market_nuit.jpg`, `captures/studios_dome_twin.jpg`.
- Après la vérification : Bloom adouci (0.7 → 0.5) car les néons de route éblouissaient un peu (non revérifié visuellement).

## 0.5.3 — 2026-12-22 — coucher de soleil
- `CityAtmosphere` : ClockTime 18.3 → 17.8 (17.6 = encore plein jour, 17.95 = ciel verdâtre : valeurs essayées en Play), brume rosée, ambiances plus chaudes. Les zones de jeux et l'intérieur des studios sont mieux éclairés ; les néons restent visibles. Capture : `captures/market_coucher_de_soleil.jpg`.

## 0.6.0 — 2026-12-22 — étape 5 : interactions
- **Studios** (`StudioService` + `CityNet`, RemoteEvent `AI_CORE_City`) : fonder un studio libre, demander à rejoindre, invitations (expirent après 2 min), accepter / refuser, exclure, quitter, renommer (filtré par `TextService`, 3 à 24 caractères). 4 personnes max par studio (`Config.StudioMaxMembers`). Départ du directeur → studio libéré, membres prévenus. Plus d'attribution automatique à l'arrivée (`Config.HubAutoAssign = false`).
- **Portes coulissantes automatiques** (`DoorService`) : 12 portes de studios (directeur et membres ; tout le monde si le studio est libre ; refus notifié) et 12 entrées du Market (ouvertes à tous).
- **Ascenseurs** (`ElevatorService`) : un par studio, du rez-de-chaussée à la terrasse du toit (passerelle + garde-corps vitré), boutons d'appel en bas et en haut.
- **Vendeurs et stands** : « Parler » aux 6 vendeurs, « Consulter » les outils IA, le matériel et les stands (fiches tirées de `CityCatalog`).
- **Interface joueur** `AI_CORE_CityUI` : panneau Studios, fenêtre d'invitation, fiches, bandeaux de zone (département, studio, zone de jeux), notifications de refus.
- `CityLayout` déplacé dans `AI_CORE_Shared` (utilisé par le client) ; le module serveur renvoie vers lui.
- HUD : les messages courts dont le suffixe est `os.clock()` (« texte|190.10… ») s'affichaient avec ce suffixe ; le motif accepte maintenant les décimales.
- Tests : `StudioTests` (9). Studio (test21) : **98 réussis, 0 échoué**.
- Vérifié en Play (1 joueur) : fonder Echo Labs depuis le panneau, ouverture de la porte pour le directeur, montée en ascenseur avec le personnage (cabine 28,7, personnage 31,9), dialogue du vendeur ARIA. Corrigé pendant la vérification : plafond du puits d'ascenseur trop bas (3 → 9 studs libres), boutons d'appel qui masquaient l'invite de la cabine (portée 4).
- **Non testé** : invitations et demandes entre deux vrais joueurs, refus de porte pour un visiteur (couverts par les tests automatiques seulement), descente en ascenseur.
- Limites : un visiteur peut entrer derrière un membre pendant que la porte est ouverte ; seuls les directeurs génèrent des jeux (les membres entrent et figurent dans l'équipe) ; les studios ne sont pas encore sauvegardés (étape 6).

## 0.5.4 — 2026-12-22 — décors modélisés dans Blender
- `tools/blender/decor_props.py` (Blender 5.3, sans interface) : arbre feuillu (couronne en grappe lissée, tronc évasé avec branches), conifère à 4 étages, lampadaire (fût conique, socle octogonal, bras courbe, tête profilée, lentille et anneau néon), banc (lattes en bois, flancs en fonte, liseré néon). Arêtes biseautées. Export : `assets/meshes/<pièce>.fbx` (9 pièces, 44 à 1 920 triangles chacune) + `manifest.json` (tailles et centres en studs). Aperçu : `captures/blender/decor_ensemble.png`.
- `World/City/DecorMeshes` : pose ces décors en MeshPart (couleur et matériau Roblox par pièce, collision en boîte, pas de collision sur les feuillages et néons). Pièces lues dans `ServerStorage.AI_CORE_Decor` ou `DecorMeshes.MESH_IDS`. Tant qu'une pièce manque, l'ancienne version en blocs est construite (aucun changement visible avant l'import).
- `PlatformBuilder` : lampadaires, arbres (feuillus et conifères en alternance, orientation variée) et bancs passent par `DecorMeshes`.
- Vérifié : stylua, selene (0/0), luau-lsp (0 erreur), `rojo build`. **Non vérifié dans Studio** : les modèles ne sont pas encore importés dans Roblox (identifiants vides).

## 0.6.1 — 2026-12-22 — interfaces au style Claude Code / Codex
- `UITheme` refait : neutres chauds presque noirs (fond, surface, surface relevée), filets de 1 px au lieu des néons et dégradés, un seul accent (corail Claude) pour l'action principale et les repères ; polices BuilderSans (interface) et Code (statuts, chiffres). Nouveaux utilitaires `stroke`, `styleField`, `styleScroll`, `onColor`, `lighten`.
- Boutons plats : surface + filet, légère réduction à l'appui, couleur du texte choisie selon le fond. L'API `depthButton` (nom gardé) et les sons sont inchangés ; l'enfant « Edge » n'existe plus.
- AI Studio : en-tête avec pastille corail et méta en chasse fixe (mode · conversation · état), messages du joueur en bulle à droite, assistant en texte libre avec pastille, zone de saisie façon composer (champ + compteur + Annuler / Générer / Envoyer dans le même cadre), suggestions en pilules, étapes de génération en liste de tâches (○ ● ✓ ✕) en chasse fixe.
- HUD de jeu : panneaux sur la même surface, stats en chasse fixe, victoire avec liseré vert, « Rejouer » en corail.
- Developer City (`AI_CORE_CityUI`) : palette locale remplacée par `UITheme`, boutons du thème (sons compris), titres de section discrets en capitales, fiches avec pastille de couleur du stand, bandeau de zone neutre avec trait de couleur, un seul `UIStroke` par fiche (avant, chaque ouverture en ajoutait un).
- Vérifié : stylua, selene (0/0), luau-lsp (0 erreur ; 1 avertissement préexistant), `rojo build` → `RobloxAIStudio_test23.rbxl`.
- **Vérifié en Play** (place test21 synchronisée par Rojo, 1 joueur) : panneau AI Studio (conversation, suggestions, composer, catalogue, liste des étapes, bouton Reprendre), panneau Studios (fonder Nova Forge, refus de renommage affiché), HUD de jeu (objectif, compteur, Rejouer / Quitter). Corrigé pendant la vérification : « ✕ » absent de la police Code → « × » ; texte des lignes Directeur / membres / demandes trop gros (taille plafonnée à 16) ; champ Renommer aligné à gauche. Symboles × ✓ ● ○ – ! contrôlés à l'écran.
- Non vu : écran de victoire, fiches des vendeurs / stands, fenêtre d'invitation, bandeau de zone (code relu seulement).

## 0.5.5 — 2026-12-22 — décors Blender, lot 2
- `tools/blender/decor_props2.py` (outils communs dans `tools/blender/bkit.py`) : bureau (plateau biseauté, caisson à 3 tiroirs, pieds en tube, liserés néon), fauteuil de bureau (assise et dossier rembourrés, accoudoirs, piétement 5 branches à roulettes), fontaine (bassin Ø 16 sculpté, coupe centrale, eau, anneau néon), buisson fleuri, rocher. 11 pièces ajoutées à `assets/meshes/` et au manifeste (40 à 2 128 triangles). Aperçus : `captures/blender/decor2_ensemble.png`, `captures/blender/decor2_poste.png`.
- `DecorMeshes` : décors `Desk`, `Chair`, `Fountain`, `Bush`, `Rock` ; transparence par pièce (eau).
- `StudioBuilder` : les 7 postes de chaque studio utilisent le bureau et le fauteuil Blender ; le bloc « Desk » / « Workstation » reste (collision et invite « Ouvrir AI CORE ») mais devient invisible.
- `PlatformBuilder` : fontaine sculptée dans les 12 parcs (rebord en bloc gardé comme collision invisible) ; 4 buissons fleuris et 2 rochers par parc, posés seulement si les modèles sont disponibles.
- Vérifié : stylua, selene (0/0), luau-lsp (0 erreur), `rojo build`. **Non vérifié dans Studio** : modèles pas encore envoyés sur Roblox (clé Open Cloud absente).

## 0.6.2 — 2026-12-22 — sons et effets visuels
- **9 sons** (synthèse, `sfx/patches/*.json` → `assets/sfx/*.wav`, A majeur pentatonique comme la palette UI) : `game_win`, `game_start`, `game_respawn`, `city_door`, `city_elevator_ding`, `city_elevator_hum` (boucle), `city_teleport`, `city_notify`, `city_zone`. Contrôle automatique : 9/9 OK (niveau, crête, direction de hauteur). Page d'écoute : `sfx/review/review.html` (manche v2).
- `UITheme` : catégories `Win`, `GameStart`, `Respawn`, `Door`, `ElevatorDing`, `ElevatorHum`, `Teleport`, `Notify`, `Zone` ; nouveau `UITheme.playAt(catégorie, position|pièce, {loop, minDistance, maxDistance})` pour les sons spatialisés (SoundGroup « World »).
- Serveur (attributs seulement, aucune décision côté client) : `AIC_DoorOpen` sur les portes, `AIC_Moving` sur les cabines d'ascenseur, `AIC_TransitFrom` / `AIC_TransitAt` sur le joueur au transport rapide.
- Nouveau script client `AI_CORE_WorldFX` : son des portes, moteur + carillon + anneau lumineux des ascenseurs, transport (colonnes de particules au départ et à l'arrivée, flash, coup de focale, flou bref).
- `AI_CORE_GameFX` : entrée en jeu (son, anneau, éclat, flash), réapparition (son, scintillement), balise lumineuse au-dessus de l'arrivée, braises sur les zones de danger, anneaux au ramassage et au point de contrôle, victoire renforcée (anneaux, 2e salve de confettis, coup de focale, balise qui s'élargit), mort (éclat rouge, focale).
- HUD : victoire → son `Win`. `AI_CORE_CityUI` : son `Zone` au bandeau, `Notify` à l'invitation, `Fail` sur un refus, `Success` + confettis quand on fonde ou rejoint un studio.
- Vérifié : stylua, selene (0/0), luau-lsp (0 erreur ; 1 avertissement préexistant), `rojo build` → `RobloxAIStudio_test24.rbxl`.
- **Studio (test21 synchronisé par Rojo) : 98 réussis, 0 échoué.**
- **Vérifié en Play** (1 joueur, mesures par sondes dans la console client) : transport (flash, focale 70 → 78,7, flou, 2 anneaux, arrivée à Echo Labs) ; portes (état ouvert / fermé reçu) ; ascenseur (montée à 28,7, anneau à l'arrivée) ; `playAt` (son 3D créé dans le SoundGroup World puis détruit ; version en boucle) ; studio fondé (confettis) ; jeu généré : anneau et éclat d'entrée, 8 objets flottants, balise d'arrivée, braises du danger, anneau et éclat au ramassage, flash rouge à la mort, effet de réapparition, victoire (focale 75,6, balise élargie 2,2 → 5,7, confettis, anneaux). Aucune erreur de script dans la sortie.
- **Non vérifié** : le son lui-même (identifiants vides → aucun son ne joue ; les sons restent muets tant qu'ils ne sont pas importés), effets du point de contrôle (le jeu testé n'en avait pas), bandeau et notification d'invitation, multijoueur.

## 0.6.3 — 2026-12-22 — icônes
- **28 icônes** dessinées pour le projet (`tools/icons/make_icons.py` → `assets/icons/svg/*.svg`, PNG 256 px dans `assets/icons/png/`, rendus par Edge sans fenêtre). Un seul style (règle du skill roblox-ui-polish) : grille 24, trait 2,25 arrondi, blanc sur transparent (teinté en jeu par `ImageColor3`). Planche d'aperçu : `assets/icons/sheet.html`.
- `UITheme.Icons` (identifiants, vides tant que non importés), `UITheme.icon`, `UITheme.hasIcon`, `UITheme.labelIcon` (icône collée au texte centré d'une étiquette) ; `depthButton(..., { icon = "nom" })` : icône + texte centrés ensemble, teinte et transparence du texte, icône masquée si le bouton est trop étroit (mesure via `TextBounds`, juste malgré les `UIScale`).
- Branchées : AI Studio (bouton d'ouverture, Annuler / Générer / Envoyer), HUD (Rejouer, Quitter, objectif, compteur, statistiques, victoire), Developer City (Studios, Fonder, Demander, Inviter, Exclure, Accepter, Refuser, Renommer, Quitter / Fermer le studio, Fermer les fiches, notification, invitation, épingle du bandeau de zone teintée de la couleur de la zone). Rangée d'onglets d'AI Studio laissée sans icônes (trop étroite à 42 % de l'écran). Boutons du panneau Studios recalés à droite selon leur largeur (`placeRight`).
- **Sans identifiant, l'interface reste exactement en texte seul.** Envoi : `tools/roblox/upload_ui_assets.py icons` (Open Cloud, type « Image » ; `sounds` pour les 18 sons en type « Audio ») écrit les identifiants dans `UITheme.lua` (testé hors ligne avec de faux identifiants).
- Vérifié : stylua, selene (0/0), luau-lsp (0 erreur), `rojo build` → `RobloxAIStudio_test25.rbxl`. **Studio : 98 réussis, 0 échoué.** En Play avec une icône provisoire de Studio à la place des vraies : placement et teinte vérifiés (panneau Studios, AI Studio, HUD, invitation, victoire). Corrigé pendant la vérification : icônes toutes masquées dans AI Studio (échelle `UIScale` non prise en compte), icônes d'étiquettes collées au bord au lieu du texte.
- **Non vérifié** : les vraies icônes dans le jeu (pas de clé Open Cloud ici), l'affichage mobile.

## Publication — 2026-12-22
- Expérience **« Roblox AI Studio »** créée et publiée depuis Studio (code de 0.6.3 synchronisé par Rojo), **privée** (fenêtre « Gérer l'audience » fermée sans « Publier publiquement »). Place `100553233811972`, expérience (GameId) `10792684789`. Création en équipe activée : Studio a rouvert la place en session d'équipe, éclairage migré de Compatibility vers Voxel par Studio (avis affiché à l'ouverture).
- Vérifié dans la place publiée : `AI_CORE_WorldFX` présent, `UITheme.Icons` présent, 67 éléments dans `ServerScriptService.AI_CORE`.
- **Pas fait** : icônes et sons toujours sans identifiant (le jeu est muet et sans icônes). L'import du Gestionnaire des contenus de cette version de Studio n'accepte que la 3D (FBX, OBJ, GLB, GLTF). Reste : `tools/roblox/upload_ui_assets.py` avec une clé Open Cloud, ou l'envoi un par un sur le Creator Hub. Non testé : partie en ligne, sauvegarde DataStore réelle, multijoueur.
- Pour republier après un changement de code : se connecter à Rojo dans la session d'équipe, puis Fichier > Publier.

## 0.5.6 — 2026-12-22 — décors Blender envoyés sur Roblox
- `tools/roblox/upload_meshes.py` : 20 pièces envoyées par Open Cloud (assets « Model », créateur = compte utilisateur), identifiants dans `assets/meshes/uploaded.json` et dans `DecorMeshes.MODEL_IDS`. Les 20 sont **Approved** (modération vérifiée par l'API).
- `DecorMeshes` charge les pièces avec `InsertService:LoadAsset` ; si une pièce échoue (hors ligne, refus), l'avertissement est affiché et l'ancienne version en blocs est construite.
- `tools/roblox/set_key.ps1` : saisie masquée de la clé Open Cloud (variables `ROBLOX_API_KEY`, `ROBLOX_CREATOR_ID`).
- Piège rencontré : une clé sans aucun système d'API répond « Invalid Grant » ; il faut le système `assets` avec `asset:read` + `asset:write`.
- Vérifié : stylua, selene (0/0), luau-lsp (0 erreur), `rojo build` (`RobloxAIStudio_test22.rbxl`). **Non vérifié dans Studio** : chargement réel des modèles par `LoadAsset`, rendu en jeu.

## Icônes et sons sur Roblox — 2026-12-22
- Envoyés par le Creator Hub (navigateur intégré, compte rolbainj1) : **28 icônes** en type « Image » et **18 sons** en type « Audio » (contrat de licence audio accepté avec l'accord de l'utilisateur ; quota audio affiché : 2000 par mois). Accès « Restreint » : utilisables par les expériences du compte.
- Identifiants dans `assets/uploaded_ui.json` et écrits dans `UITheme.Icons` / `UITheme.Sounds` par `tools/roblox/upload_ui_assets.py --write-only`. Build : `RobloxAIStudio_test26.rbxl`.
- **Pas encore republié** : il faut synchroniser par Rojo dans la session d'équipe « Roblox AI Studio » puis Fichier > Publier (l'accès plein écran à Studio n'a pas été accordé à temps). Les sons passent encore la modération Roblox : certains peuvent rester muets quelques minutes après l'envoi.

## 0.5.7 — 2026-12-22 — permission d'expérience pour les décors Blender
- Test Studio (test22, fichier local non publié) : `LoadAsset` / `GetObjects` refusent les 20 modèles (« Requester does not have permission for Asset ») ; les blocs de secours s'affichent. L'import 3D de Studio n'a rien produit (file d'attente en « Échec de l'importation », sans message).
- `tools/roblox/grant_universe.py` : autorise l'univers 10792684789 (« Roblox AI Studio ») à utiliser les 20 assets (API Asset Permissions, sujet Universe, action Use). Réponse 200, 20/20 accordés. Clé : système `asset-permissions` (write) ajouté.
- **Non vérifié** : chargement réel des modèles dans l'expérience publiée (il faut publier le build dans la place 100553233811972 puis lancer le jeu).
