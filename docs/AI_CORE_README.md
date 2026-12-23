# AI CORE — ROBLOX AI STUDIO (v0.6.0)

Noyau central qui reçoit une demande en langage naturel, l'analyse, planifie, construit une aventure
jouable simple, contrôle le résultat, tente des corrections connues et sauvegarde le projet.

## État honnête (lire avant tout)

| Élément | État |
|---|---|
| Code du noyau, moteurs, builders, runtime, réseau, stockage | **Implémenté** |
| Syntaxe Luau (stylua), lint (selene : 0 avertissement), typage (luau-lsp, mode nonstrict : 0 erreur), assemblage Rojo | **Vérifié statiquement** |
| Suites de tests (315 scénarios, 21 suites) | **Exécutées dans Roblox Studio : 315/315** (23/12/2026) |
| Jeu généré jouable (déplacement, sauts, collisions, HUD, victoire, points de contrôle, vies, chrono, Rejouer) | **Testé en Play** (1 joueur) |
| DataStore réel | **Non vérifié après le correctif 0.2.2** (le premier essai sur place publiée a révélé la limite de 50 caractères des clés) |
| Multijoueur | **Non testé** (Studio n'a pas pu ouvrir les fenêtres clients) |
| PC DevOS : s'asseoir au PC (invite E), bureau, fenêtres, Assistant IA, Mes projets, Tester → Retour au PC, Éteindre, mort assis au PC | **Testé en Play** (1 joueur, souris simulée par Studio) |
| BloxHub : publier (nom, icône, description), visites, j'aime, DevBux, Stats, niveau | **Testé en Play** (tick à 10 s dans la place de test ; 60 s par défaut) |
| Boutique : acheter un décor, décor verrouillé remplacé par Jungle, pub ×2, PC Advanced → écran 3D du poste | **Testé en Play** (DevBux crédités avec l'outil de débogage de Studio) |
| Mobile (iPhone paysage, simulateur) : bureau, Assistant IA, Boutique | **Vérifié visuellement** ; l'appui tactile sur l'invite n'a pas été simulé |
| « Mettre à jour… », « Mettre sur le terrain », vraie visite d'un 2e joueur, rattrapage hors ligne, sauvegarde réelle des profils (DataStore) | **Couverts par les tests seulement** (pas en Play : un seul joueur, place non publiée) |
| Icônes et objets 3D importés | **Ne se chargent pas dans les places locales non publiées** (« Requester does not have permission ») : les apps affichent l'initiale à la place |

Les tests exigent Studio : ils créent des `Instance`, des tags et un `workspace`, ce qu'aucun runtime Luau hors Roblox ne fournit.

## Ce que le AI CORE fait réellement

- Analyse par **règles et mots-clés** (français/anglais). Ce n'est pas un modèle de langage : ce qui n'est pas reconnu est renvoyé dans `unknownFeatures`.
- Construit aujourd'hui **7 mécaniques** : `Exploration` (carte + spawn), `Parkour` (plateformes + zones dangereuses), `Collectibles` (objets), `Progression` (arrivée + victoire), `Checkpoints` (points de contrôle), `Timer` (chrono + record + temps cible), `Lives` (vies ; à zéro, retour au départ).
- **6 décors** : Volcan (lave), Glace, Jungle, Espace, Bonbons, Nuit — couleurs et matériaux seulement, la géométrie et les règles ne changent pas.
- **Hub** : on arrive sur une place centrale bordée de **12 bases** (6 de chaque côté, n°1 la plus proche du centre ; réglable : `HubBaseCount`). Chaque joueur reçoit une base avec son **studio** (bureau « Ouvrir mon studio ») et un terrain où **son jeu est construit**. Les autres joueurs y jouent avec la dalle **« Jouer »** ; « Quitter » ramène devant son studio.
- **Conversation façon assistant** (gabarits inspirés des réponses de Claude, sans modèle) : récapitulatif à puces, questions numérotées avec exemples, plan annoncé, modifications décrites « avant → après », bilan honnête et idées de suite ; répond à « merci » et « aide » sans reconstruire.
- Chaque joueur a **sa partie** : ses objets, son point de contrôle, ses vies, son chrono, et un bouton **Rejouer**.
- Interface : conversation, **suggestions cliquables**, **Catalogue** (mécaniques avec leur statut réel + décors), Historique, résumé du jeu construit affiché en direct.
- Les 11 autres mécaniques (Missions, Vehicles, Zombies, Survival, Economy, Construction, Combat, Pets, Enemies, Farming, Shops) sont **planifiées mais pas construites** : le résultat les liste dans `notBuilt` et l'état final est `NeedsReview`.
- Les profils GPT/Claude/Gemini/Grok/Nova sont **simulés** (statistiques locales). Aucun modèle n'est appelé.
- Aucun script n'est généré à partir d'un prompt. Le comportement de jeu vient de `Runtime/AdventureRuntime` (écrit à l'avance, piloté par tags et attributs).

## Créer un jeu (0.6.0)

- Arrivée → **Créer mon jeu** → une image : le jeu est construit et le joueur y est. Une phrase ou « Surprends-moi » marchent aussi. Le studio est donné d'office (`Creation/CreationService`).
- Dans son jeu : **Modifier** (le robot), **Tester**, **Publier** (possible une fois le jeu fini par son créateur).
- La prochaine chose à faire est toujours affichée : `AI_CORE_Shared/NextStep`. Le rang vient de `Economy/StudioRanking`.
- Écrans : `AI_CORE_Start` (arrivée, création, construction), `AI_CORE_Creator` (carte du but, barre, robot), `AI_CORE_CityHUD` (ville). Réseau : `Creation/CreationNet` et `CreationClient`.

## PC DevOS, BloxHub et DevBux

- **Au PC** : l'invite du bureau de son studio assoit le joueur (le directeur au poste principal) ; la caméra glisse vers l'écran et le bureau **DevOS** s'ouvre : fenêtres, barre des tâches, menu Démarrer (« Éteindre »), solde en DevBux.
- **Apps** : Créer mon jeu (le même écran qu'en ville), Mes projets (historique), BloxHub (publier, mes jeux), Stats, Boutique.
- **Tester** lance son jeu ; **Retour au PC** (HUD) rassoit au même poste, les fenêtres sont conservées.
- **BloxHub** : chaque jeu publié reçoit des visites simulées chaque minute (`EconomyTickSeconds`) selon sa qualité, sa page, sa nouveauté, la pub et le PC du studio ; les visites rapportent des **DevBux** (DB) et font monter le niveau du studio (8 paliers). Les vraies visites (dalle « Jouer ») rapportent 10 DB. Hors ligne : rattrapage limité à 8 h. Formules : `AI_CORE_Shared/BloxHubRules`.
- **Boutique** : décors (Jungle, Glace, Nuit gratuits ; Volcan, Bonbons, Espace à acheter, par niveau), campagnes de pub (×2 10 min, ×3 30 min), matériel (réservé au directeur ; le PC acheté agrandit l'écran 3D du poste et donne +5 % de visites par palier) et outils IA. Un décor non acheté est remplacé par Jungle et l'Assistant le dit.
- Données **par joueur** (DataStore `AIC_Profiles_v1`, clé userId) ; sans accès aux API, profil en mémoire avec un avertissement.
- **Studio seulement** : `ServerStorage.AI_CORE_DebugGrant:Invoke(userId, devbux, visites)` crédite un profil pour tester la Boutique.
- Plan et notes de réalisation : `docs/superpowers/plans/2026-12-22-pc-devos.md`.

## Installation (Roblox Studio + Rojo 7.8)

1. Ouvrir un nouveau place vide.
2. Dans le dossier du projet : `rojo serve default.project.json`, puis connecter le plugin Rojo dans Studio.
   (Ou `rojo build default.project.json -o RobloxAIStudio.rbxl` et ouvrir le fichier.)
3. Activer *Game Settings → Security → Enable Studio Access to API Services* uniquement pour tester le vrai DataStore.
4. Lancer Play : la sortie doit afficher `[AI_CORE] Prêt (version 0.6.0).`

Arborescence installée :

```
ReplicatedStorage/AI_CORE_Shared        Types, Constants, Config, AIProfiles (aucun secret)
ServerScriptService/AI_CORE             Script (init.server.lua), Core, Bootstrap
  CoreSystems/  RequestManager, PipelineManager, StateManager, ErrorManager, DependencyManager, ModuleRegistry
  Engines/      PromptEngine, PlanningEngine, InnovationEngine, MechanicRegistry, GameBuilder, QualityEngine, RepairEngine
    Mechanics/  Definitions        (définitions des mécaniques)
    Builders/   Exploration, Parkour, Collectibles, Progression (+ _Util)
  AI/           AIProfileManager, ProviderManager
  Storage/      SaveManager
  Networking/   RemoteManager (Generate, Cancel, Status, Resume, Chat, ListChats, LoadChat)
  Runtime/      AdventureRuntime
  Tests/        TestHarness, TestEnv, CoreTests, PipelineTests, ValidationTests, RunAll
StarterPlayer/StarterPlayerScripts/AI_CORE_HUD   (LocalScript, lecture seule)
```

## Utilisation

Depuis le serveur (barre de commande Studio en Play, côté serveur) :

```lua
-- Le Core est construit par init.server.lua ; pour un essai manuel :
local Bootstrap = require(game.ServerScriptService.AI_CORE.Bootstrap)
local built = Bootstrap.build()
assert(built.core:Initialize())
local req = built.core:Generate(game.Players:GetPlayers()[1], "Crée un jeu d'aventure avec des plateformes, des pièces à ramasser et une zone d'arrivée", "CompleteGame")
print(req.state, req.result and req.result.built)
```

Depuis un client : `ReplicatedStorage.AI_CORE_Remotes.AI_Request:FireServer("Generate", { prompt = "...", mode = "CompleteGame" })`,
réponses sur `AI_Update`. Tout le monde peut créer ; avec `Config.RestrictToAllowList = true`, seuls Studio, le créateur du jeu et `Config.AllowedUserIds` sont autorisés.

## Documentation

- `AI_CORE_ARCHITECTURE.md` — architecture, contrats, décisions, limites.
- `AI_CORE_TESTING.md` — exécution des tests et scénarios manuels.
- `../AI_CORE_CHANGELOG.md` — historique depuis la 0.5 (avant : `AI_CORE_CHANGELOG.md` de ce dossier).
