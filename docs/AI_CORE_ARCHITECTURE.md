# AI CORE — Architecture

## Flux

```
Client (RemoteEvent AI_Request)            Serveur
  action + payload  ──►  RemoteManager  (validation, limite, autorisation)
                              │
                              ▼
                            Core  (API publique, propriété de la demande)
                              │ crée la demande (RequestManager) puis PipelineManager:Run
                              ▼
 analyze → plan → profile → mechanics → dependencies → structure → build → tests → corrections → save → final
   Prompt   Planning  AIProfile  Registry+     Registry     GameBuilder  GameBuilder  Quality   Repair    Save    Core
   Engine   Engine    Manager    Innovation                 (structure)  (+Runtime)   Engine    Engine    Manager
```

Le Core ne contient pas la logique des moteurs : il valide les modules (`ModuleRegistry` + `DependencyManager`),
relie chaque étape à un moteur et décide de l'état final.

## Contrats

- Retour : `(résultat) | (nil|false, ErrorRecord)`. Pas d'exceptions pour les erreurs attendues ; `pcall` autour des handlers et builders.
- `ErrorRecord = { code, message, module?, step?, time, context? }` (codes dans `Constants.ErrorCode`). Le client ne reçoit que `code/message/step`.
- États de demande : `Pending, Running, Completed, Failed, NeedsReview, Cancelled` (transitions dans `StateManager`).
- États d'étape : `Pending, Running, Completed, Failed, NeedsReview`. Une étape n'est `Completed` qu'après le retour du handler **et** la validation de son résultat.
- Injection de dépendances : chaque module reçoit ses collaborateurs par `new(...)`. Seuls `Bootstrap` et `Core` connaissent la composition. Aucune dépendance circulaire ; `MechanicRegistry` ne dépend que de `DependencyManager`.

## Modularité

- **Nouvelle mécanique** : ajouter un ModuleScript de définitions dans `Engines/Mechanics/` (chargé automatiquement) ; si elle est programmée, un builder du même nom dans `Engines/Builders/`. `GameBuilder:SyncStatuses()` aligne les statuts : `Implemented` seulement si un builder existe.
- **Nouveau profil** : une entrée dans `AIProfiles.lua`. **Nouveau fournisseur IA** : `ProviderManager:Register` (désactivé par défaut).
- **Nouveau contrôle qualité** : `QualityEngine:RegisterCheck`. **Nouvelle correction** : `RepairEngine:RegisterFix`.
- **Règles de langage** : `PromptEngine:AddGenreRule / AddGoalRule / AddConstraintRule`.
- Modules optionnels : `InnovationEngine`, `RepairEngine`, `SaveManager`, `ProviderManager` (le pipeline signale leur absence en `NeedsReview`).

## Sécurité

- Aucun `loadstring`, aucune génération de Script : les builders sont des modules écrits à l'avance ; les paramètres passent par `MechanicRegistry:ValidateParams` (types, bornes, entiers, NaN, clés inconnues).
- `QualityEngine` refuse tout `LuaSourceContainer` dans le jeu généré (`no_scripts`).
- Chaque accès par demande passe par `RequestManager:GetOwned` ; le Core n'expose aucun module.
- `RemoteManager` : action en liste blanche, types et tailles vérifiés, seau à jetons par joueur (5 appels, +0,5/s), autorisation (Studio / créateur / `AllowedUserIds`).
- Le HUD client est en lecture seule (attributs du joueur posés par le serveur). Aucun secret dans le dépôt ni côté client.
- Stockage : clés par propriétaire (`U_<id>`, `P_<id>_<projet>_<n>`), identifiants validés par motif, taille bornée, `MemoryStoreService` jamais utilisé.

## Décisions et limites connues

1. **Analyse par règles** : pas de compréhension générale ; tout inconnu est signalé.
2. **Mécaniques non programmées** : planifiées, jamais construites, jamais annoncées comme faites.
3. **Collectibles partagés** : le premier joueur qui touche un objet le prend pour tous (adapté solo/coop simple).
4. **Jouabilité du parkour** : écart ≤ 7 studs, dénivelé ≤ 3 studs, déduits de la physique par défaut ; **non mesurés en jeu**.
5. **Reprise** : `ResumeRequest` ré-exécute les étapes non terminées ; les handlers sont idempotents (le builder nettoie avant de reconstruire). Maximum 2 reprises.
6. **Annulation** : coopérative. Une étape en cours se termine avant que l'annulation soit vue, puis le monde construit est retiré.
7. **Durée maximale** : vérifiée entre les étapes et par `CheckTimeouts`, pas par interruption d'un handler.
8. **Typage** : `--!strict` sur les fichiers de données partagés ; `--!nonstrict` ailleurs (entrées dynamiques et Instances).
9. **Profils** : l'expérience (`RecordOutcome`) vient du score du QualityEngine ; l'état est exportable (`Export/Import`) mais **pas encore persisté**.
10. **Jeux générés** : placés dans `workspace.AI_CORE_Generated/<requestId>` ; plusieurs jeux simultanés se chevauchent dans l'espace (pas de placement).
11. **SaveManager** : sauvegarde la structure (paramètres validés), pas les Instances ; le chargement n'est pas verrouillé contre des écritures concurrentes d'un même joueur.

## Hub, bases et conversation (0.4.0)

- `World/HubManager` (module optionnel du Core, créé par `init.server`) : rue centrale + `HubBaseCount` bases (pavillon studio, panneau, bureau avec invite « Ouvrir mon studio », dalle « Jouer », terrain `HubPlotSize`). Attribution de la première base libre à l'arrivée, libération au départ, première apparition devant son studio. `GetPlotOrigin(userId)` renvoie une table `{x, y, z}` (sérialisable dans la sauvegarde).
- Étape `structure` : origine = base du créateur ; carte limitée à `HubMaxMapSize`. Sans base libre : échec clair.
- `GameBuilder` : le container est un `Model` construit autour de l'origine puis déplacé (`PivotTo`) ; positions relatives inchangées, donc contrôles qualité valides. Le départ du jeu (`SpawnLocation`) est désactivé comme point d'apparition Roblox : c'est le runtime qui place les joueurs.
- `AdventureRuntime` : un joueur joue à UN jeu à la fois (`JoinPlayer` / `LeavePlayer` / `PlayersIn`) ; le créateur rejoint son jeu à la construction, les visiteurs par la dalle « Jouer ». Réapparition sur le point de contrôle ou au départ du jeu. Une modification garde les joueurs dans la nouvelle version.
- Réseau : action `LeaveGame` (ouverte à tous). L'invite du studio n'est active, côté client, que pour le propriétaire de la base.
- `ConversationManager` : gabarits (récap → questions numérotées → plan → avant/après → bilan → suite), petites phrases et aide sans reconstruction, `lastDetected` sauvegardé pour décrire les modifications.

## Gameplay, décors et interface (0.3.0)

- Nouvelles mécaniques `Checkpoints`, `Timer`, `Lives` : définitions dans `Engines/Mechanics/Gameplay.lua`, builders dans `Engines/Builders/`. Timer et Lives ne créent aucune pièce : ils posent des attributs sur le container (`AIC_TimerEnabled`, `AIC_ParSeconds`, `AIC_Lives`) lus par le runtime.
- `Engines/Themes.lua` : décor appliqué par `GameBuilder` après les builders (couleurs/matériaux par rôle : sol, plateforme, danger, objet, arrivée, point de contrôle, spawn). Les dangers restent en Neon vif, aucune plateforme glissante. L'ambiance (heure du jour) est réglée côté client par le HUD.
- `Runtime/AdventureRuntime` : une partie PAR JOUEUR (objets `AIC_Taken`, point de contrôle, vies, chrono, record). Un contrôleur par jeu (`GetController`) expose les règles pour les tests. `ResetPlayer` sert le bouton « Rejouer ».
- `GameBuilder:Build` retire la version précédente du jeu du même joueur (attribut `AIC_UserId`).
- `PromptEngine` : familles exclusives (`Difficulty:`, `Theme:`) — la dernière citée gagne ; quantités : la dernière citée gagne (conversation cumulée).
- Réseau : actions `Catalog` (réservée) et `Restart` (ouverte à tout joueur, ne touche que sa partie) ; le résumé de fin de génération est poussé en direct (`ChatReply`, `action = "result"`) via `Core:OnConversation`.
- `QualityEngine` : contrôles `checkpoints_on_platforms`, `timer_configured`, `lives_configured`, `theme_applied`.

## Conversation par jeu (0.2.0)
`ConversationManager` (module optionnel du Core) garde en mémoire les conversations du joueur et les persiste via `SaveManager` (`CI_<userId>` index, `C_<userId>_<id>` enregistrement). Flux : `RemoteManager` (`Chat`) → `Core:Chat` → `ConversationManager:Message` → soit questions (`ask`), soit `CreateRequest` avec la demande reconstruite (`build`) puis `StartRequest`. À la fin du pipeline, `Core:_noteConversation` ajoute le résumé (construit / non construit / réglages / qualité) et sauvegarde. Le projet d'une conversation garde le même `projectId` : chaque modification = nouvelle version.
