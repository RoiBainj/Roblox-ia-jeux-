# Création simple, étape 1 : comprendre et jouer en une minute — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** un nouveau joueur comprend le but en un écran, joue à son premier jeu en trois appuis, puis le finit et le publie.

**Architecture:** un service serveur `CreationService` (+ `CreationNet`) porte tout le parcours du créateur : studio
d'office, création, reprise, robot, état affiché. Il s'appuie sur `Core:Chat`, `StudioService` et `BloxHubService`
existants. Le runtime gagne une « tenue au départ » qui sert à la carte du but et au mode Modifier. Côté joueur, trois
scripts courts remplacent l'ancien panneau de l'Assistant.

**Tech Stack:** Luau, Rojo 7, suites de tests maison dans Studio, stylua, selene, luau-lsp.

**Spec:** `docs/superpowers/specs/2026-12-23-creation-simple-editeur-design.md`

## Global Constraints

- Arrivée → jeu jouable : **trois appuis au plus, moins de 60 secondes**.
- Textes exacts : « Crée ton jeu. », « Fais-y jouer les autres et deviens le studio n°1 ! », « Créer mon jeu »,
  « Continuer « Nom du jeu » », « Nouveau jeu », « Jouer », « Surprends-moi », « ou écris ton idée… », « Plus d'idées »,
  « Modifier », « Tester », « Plus dur », « Plus facile », « Ajoute des pièces », « Change le décor », « Un autre jeu »,
  « Finis ton jeu pour le publier », « Bravo, ton jeu se termine ! », « Publier », « Studio n°3 sur 7 ».
- Les six images, dans l'ordre : Parcours, Tour, Course, Arène, Survie, Trésor (`obby`, `tower`, `race`, `arena`, `survival`, `treasure`).
- Carte du but : 3 secondes, un appui la ferme, ni danger ni chrono pendant ce temps, jamais après « Rejouer ».
- L'écran d'arrivée attend l'appareil et le profil **5 secondes au plus**, puis ne change plus de bouton.
- Le serveur décide de tout ; « fini » est vérifié par le serveur, à la publication comme à la mise à jour.
- Aucun faux chiffre : une valeur inconnue n'est pas affichée.
- `UITheme`, `StorePosters`, `UITheme.tween` (respecte « Réduire les animations »), Input Action System, `PreferredInput`, `Player.Presence`.
- Les 259 tests actuels passent ; adaptés seulement là où la spec change une règle (publier exige « fini »).
- Rien n'est publié dans l'expérience sans l'accord de l'utilisateur. L'expérience reste privée, limite de joueurs ≤ 12.

**Lancer une suite** (« Run » dans les tâches) : `rojo build default.project.json -o RobloxAIStudio_testNN.rbxl`
(NN à partir de 96, jamais deux fois le même), ouvrir la place dans Studio, puis en mode Edit :
`print(require(game.ServerScriptService.AI_CORE.Tests.<Suite>)():run().passed)`. Une nouvelle suite s'ajoute à la main
dans `RunAll.lua` ; vérifier que son nom et son nombre de tests apparaissent dans la sortie.
**Avant chaque commit** : `stylua --check src` et `selene src` sans erreur.

## Review Focus

1. **Double appui** sur une image ou sur Publier : un seul jeu construit, un seul jeu publié. (tâches 2 et 4)
2. **Mourir ou réapparaître pendant la carte ou en mode Modifier** : toujours protégé, puis libéré ; jamais figé. (tâche 3)
3. **Sauvegarde Roblox en panne ou lente** : l'arrivée propose « Créer mon jeu », la création marche, « Continuer » explique l'échec. (tâches 1 et 4)
4. **Idée vide, très longue ou incompréhensible** : un jeu ou un message clair, jamais un écran de construction sans fin. (tâches 4 et 5)
5. **Partir pendant la construction** : aucune erreur, le studio est libéré. (tâche 4)

---

## Fichiers

| Fichier | Rôle |
|---|---|
| `src/ServerScriptService/AI_CORE/Creation/CreationService.lua` (nouveau) | parcours du créateur : créer, continuer, ouvrir, modifier, état |
| `src/ServerScriptService/AI_CORE/Creation/CreationNet.lua` (nouveau) | RemoteEvent `AI_CORE_Creation`, validation, limitation |
| `src/ServerScriptService/AI_CORE/Economy/StudioRanking.lua` (nouveau) | classement des studios, lignes du mur |
| `src/ReplicatedStorage/AI_CORE_Shared/CreateIdeas.lua` (nouveau) | les six images et les autres genres (données) |
| `src/ReplicatedStorage/AI_CORE_Shared/NextStep.lua` (nouveau) | la ligne d'objectif (fonction pure) |
| `src/ReplicatedStorage/AI_CORE_Shared/CreateScreen.lua` (nouveau) | écran de création, monté à l'arrivée, en ville et au PC |
| `src/StarterPlayer/StarterPlayerScripts/AI_CORE_Start.client.lua` (nouveau) | arrivée, création plein écran, vue de construction |
| `src/StarterPlayer/StarterPlayerScripts/AI_CORE_Creator.client.lua` (nouveau) | carte du but, Modifier ⇄ Tester, robot, Publier |
| `src/StarterPlayer/StarterPlayerScripts/AI_CORE_Projects.client.lua` (nouveau) | « Mes projets » et invite du bureau |
| `src/StarterPlayer/StarterPlayerScripts/AI_CORE_Interface.client.lua` | **supprimé** |
| `src/ServerScriptService/AI_CORE/Tests/CreationTests.lua` (nouveau) | tâches 3 à 7 |

Dans les tâches, `S/` = `src/ServerScriptService/AI_CORE/`, `R/` = `src/ReplicatedStorage/AI_CORE_Shared/`,
`P/` = `src/StarterPlayer/StarterPlayerScripts/`.

---

### Task 1: Savoir si un jeu a été fini

**Files:**
- Modify: `S/Storage/SaveManager.lua`, `S/Core.lua`, `S/Runtime/AdventureRuntime.lua` (résumé de victoire), `S/init.server.lua`
- Test: `S/Tests/PipelineTests.lua`, `S/Tests/ProgressTests.lua` (Q7)

**Interfaces — Produces:**
- `SaveManager:MarkFinished(userId, projectId, version) -> true | (nil, err)` : écrit `entry.finished = version` dans l'index.
  Une nouvelle version rend donc le jeu « pas fini » sans rien effacer. `ListProjects` renvoie en plus `finished: boolean`,
  `LoadProject` pose `record.finished: boolean`.
- Brouillon : `{ projectId, requestId, title, recipe?, pitch?, theme?, qualityScore, builtCount, build, version?, finished }`.
  `build = tostring(structure.seed)` : identifie une version même sans sauvegarde.
- `Core:MarkFinished(userId, requestId) -> boolean` : vrai si `requestId` est le jeu actuellement sur son terrain.
- `Core:BuildProjectOnPlot(userId, projectId, title?)` : restaure aussi le brouillon.
- `Core:GetProjectStructure(userId, projectId, version?)` ; `Core:BuildInZone(zoneUserId, structure, origin, title?)`.
- `AdventureRuntime.onWin(player, run)` : `run.ownerUserId` et `run.requestId` en plus.

- [ ] **Step 1: tests qui échouent** (PipelineTests, `env` de `TestEnv`, joueur 1001, jeu « Un obby avec 8 pièces »)

```lua
-- « fini » suit la version, survit à la reprise, disparaît à la modification
h.eq(core:GetLastDraft(1001).finished, false)
h.no(core:MarkFinished(1001, "autre-demande"))
h.ok(core:MarkFinished(1001, core:GetLastDraft(1001).requestId))
h.eq(core:GetLastDraft(1001).finished, true)
h.ok(core:BuildProjectOnPlot(1001, projectId))
h.eq(core:GetLastDraft(1001).finished, true, "gardé après reprise")
h.eq(core:GetLastDraft(1001).qualityScore, scoreAvant)
-- nouvelle version du même projet
h.eq(core:GetLastDraft(1001).finished, false, "retiré par une modification")
-- sauvegarde en panne (fakeDataStoreService({ failUpdate = true, failGet = true })) : même parcours, en mémoire
h.ok(core:MarkFinished(1001, core:GetLastDraft(1001).requestId))
h.ok(core:BuildProjectOnPlot(1001, projectId))
h.eq(core:GetLastDraft(1001).finished, true)
```
Q7 : `h.eq(got[1].requestId, container.Name)` et `h.eq(got[1].ownerUserId, container:GetAttribute("AIC_UserId"))`.

- [ ] **Step 2: Run** PipelineTests et ProgressTests → ces tests échouent (`MarkFinished` est nil).
- [ ] **Step 3: Implémenter.** `projectData` reçoit `qualityScore` et `builtCount`. Anciens projets sans ces champs :
  score `1` si `qualityPassed`, sinon `0.5` ; `builtCount` = nombre de mécaniques `buildable`. Une victoire arrivée avant la
  fin de la demande est retenue par `requestId` et reprise par l'étape « final ». Dans `init.server.lua`, `onWin` appelle
  `core:MarkFinished` quand `run.ownerUserId == player.UserId`.
- [ ] **Step 4: Run** → les deux suites passent.
- [ ] **Step 5: Commit** « Fini une fois : le jeu se souvient que son créateur l'a terminé ».

### Task 2: Publier seulement un jeu fini, et livrer la bonne version

**Files:**
- Modify: `S/Economy/BloxHubService.lua`, `R/BloxHubRules.lua`, `S/Store/StoreService.lua`, `S/Store/ArenaService.lua`
- Test: `S/Tests/EconomyTests.lua`, `S/Tests/StoreTests.lua` ; adapter `ShopTests.lua` (brouillons `finished = true`)

**Interfaces:**
- Consumes: brouillon et `GetProjectStructure(…, version?)`, `BuildInZone(…, title?)` de la tâche 1.
- Produces: `Rules.defaultPage(draft) -> { name, icon, description }` ; jeu publié avec `build` et `version` ;
  `Snapshot(userId).draft = { title, projectId, finished, published, gameId?, page }`.

Défaut existant corrigé ici : le store ne recopie un jeu que si son `projectId` change. Mettre à jour le même projet ne
livrait donc jamais la nouvelle version aux autres joueurs.

- [ ] **Step 1: tests qui échouent**

```lua
-- EconomyTests
env.core.drafts[1] = draft("proj1", { finished = false })
local okP, why = env.hub:Publish(p, PAGE)
eq(okP, false); eq(why, "Finis ton jeu pour le publier.")
eq((env.hub:Update(p, publishedId)), false, "mise à jour refusée aussi")
-- double appui : un seul jeu
local _, a = env.hub:Publish(p, PAGE); local _, b = env.hub:Publish(p, PAGE)
eq(a, b); eq(#env.hub:Snapshot(1).games, 1)
-- état du brouillon
eq(snap.draft.published, true); eq(snap.draft.gameId, a)
env.core.drafts[1].build = "autre"; eq(env.hub:Snapshot(1).draft.published, false)
-- page proposée
local page = Rules.defaultPage({ title = "La Tour Infinie", recipe = "tower", pitch = "grimpe jusqu'au sommet sans tomber" })
eq(page.name, "La Tour Infinie"); ok(Rules.isIcon(page.icon)); eq(page.description, "Grimpe jusqu'au sommet sans tomber")
eq(Rules.defaultPage({ title = "" }).name, "Mon jeu"); ok(utf8.len(Rules.defaultPage({ title = ("é"):rep(60) }).name) <= Rules.NAME_MAX)
-- StoreTests : même projet, nouvelle version
g.build, g.version = "b2", 2
eq(env.store:SyncGames(env.owner, { g }), 1, "recopié"); eq(env.lastVersionAsked, 2)
eq(env.store:SyncGames(env.owner, { g }), 0, "rien de neuf")
```

- [ ] **Step 2: Run** EconomyTests, StoreTests → échec.
- [ ] **Step 3: Implémenter.** Sans brouillon : « Crée d'abord un jeu. ». `Publish` d'un projet déjà publié met à jour ce jeu et
  sa page. Icônes par genre : obby `flag`, tower `trophy`, race `timer`, arena `target`, survival `heart`, treasure `gem`,
  sinon `game`. Une zone du store n'est partagée que si `projectId` **et** `build` sont identiques, et porte le nom publié.
- [ ] **Step 4: Run** EconomyTests, StoreTests, ShopTests → tout passe.
- [ ] **Step 5: Commit** « Publier : seulement un jeu fini, en un appui, et la mise à jour arrive aux joueurs ».

### Task 3: Tenir le joueur au départ (carte du but et mode Modifier)

**Files:**
- Modify: `S/Runtime/AdventureRuntime.lua`, `S/Engines/GameBuilder.lua` (attribut `AIC_Title`), `R/Constants.lua`, `R/Config.lua`
- Create: `S/Tests/CreationTests.lua` ; Modify: `S/Tests/RunAll.lua`

**Interfaces — Produces:**
- `Constants.PlayerAttr.Title = "AIC_Title"`, `.Brief = "AIC_Brief"` (heure serveur de fin de carte), `.Editing = "AIC_Editing"` (true).
- `Config.BriefSeconds = 3`.
- `controller.enter(player)` : `initPlayer`, départ, puis tenue de `BriefSeconds`, ou illimitée si le joueur modifie son jeu.
  Utilisé par `controller.join` et par l'arrivée d'office du créateur ; `initPlayer` seul ne tient personne (tests actuels).
- `controller.release(player) -> boolean` : libère, remet la partie à zéro, place au départ.
- `AdventureRuntime.Ready(player) -> boolean` : ferme la carte ; sans effet en mode Modifier.
- `AdventureRuntime.SetEditing(player, on) -> (boolean, raison?)` : créateur dans son propre jeu seulement.

- [ ] **Step 1: tests qui échouent** (`withGame` comme dans ProgressTests, joueur simulé, horloge = `workspace:GetServerTimeNow`)

```lua
ctl.enter(p)
h.ok(p:GetAttribute(Attr.Brief) > 0); h.eq(p:GetAttribute(Attr.Title), container:GetAttribute("AIC_Title"))
h.no(ctl.hitHazard(p), "pas de danger"); h.no(ctl.collect(p, item)); h.no(ctl.reachGoal(p))
h.ok(AdventureRuntime.Ready(p)); h.eq(p:GetAttribute(Attr.Brief), nil)
h.ok(math.abs(ctl.stateOf(p).startedAt - workspace:GetServerTimeNow()) < 0.2, "chrono lancé à la fermeture")
h.ok(ctl.hitHazard(p)); h.no(AdventureRuntime.Ready(p), "déjà fermée")
-- fin toute seule
ctl.enter(p); ctl.stateOf(p).heldUntil = 1; ctl.update(p); h.eq(p:GetAttribute(Attr.Brief), nil)
-- Rejouer ne la remontre pas
ctl.reset(p); h.eq(p:GetAttribute(Attr.Brief), nil)
-- Modifier (container.AIC_UserId = p.UserId)
h.ok(AdventureRuntime.SetEditing(p, true)); h.no(ctl.hitHazard(p)); h.no(AdventureRuntime.Ready(p))
ctl.died(p); h.no(ctl.hitHazard(p), "toujours protégé après une mort")
h.ok(AdventureRuntime.SetEditing(p, false)); h.eq(p:GetAttribute(Attr.Editing), nil); h.ok(ctl.hitHazard(p))
h.no(AdventureRuntime.SetEditing(visiteur, true), "visiteur refusé")
```
Et : `SetEditing(p, true)` puis reconstruction et `enter` dans le nouveau jeu → `Attr.Editing` toujours vrai, pas de carte.

- [ ] **Step 2: Run** CreationTests → échec.
- [ ] **Step 3: Implémenter.** Pendant la tenue : `HumanoidRootPart.Anchored = true` (reposé après une réapparition), joueur absent
  des `actors` (ennemis, règles de genre), ramassage, bonus, pouvoirs, drapeaux et arrivée ignorés. `release` désancre toujours,
  `removePlayer` aussi. L'état « modifie » vit hors du contrôleur ; `LeavePlayer` et le départ du joueur l'effacent.
- [ ] **Step 4: Run** CreationTests, GameplayTests, HubTests, ProgressTests, MiniGameTests, GenreTests → tout passe.
- [ ] **Step 5: Commit** « Entrée en jeu : trois secondes protégées pour lire le but ».

### Task 4: Créer, continuer, ouvrir

**Files:**
- Create: `S/Creation/CreationService.lua`, `S/Creation/CreationNet.lua`, `R/CreateIdeas.lua`
- Modify: `S/World/City/StudioService.lua`, `S/World/HubManager.lua`, `S/World/PC/PCService.lua`, `S/Core.lua`, `S/Engines/Recipes.lua`, `S/init.server.lua`
- Test: `S/Tests/CreationTests.lua`, `S/Tests/StudioTests.lua`, `S/Tests/HubTests.lua`, `S/Tests/PCTests.lua`

**Interfaces:**
- Consumes: tâches 1 et 3 ; `Core:Chat`, `Core:StartRequest`, `HubManager:GetReturnCFrame/GetPlotOrigin`.
- Produces:
  - `CreateIdeas.MAIN`, `CreateIdeas.MORE` : listes de `{ id, name, line, theme }`.
  - `Recipes.PromptFor(id) -> string` : phrase qui redonne toujours ce genre.
  - `StudioService:ClaimFree(player) -> (index) | (nil, raison, code)` ; `code` = `"member"` ou `"full"`.
  - `Core:ClearPlot(userId)` : retire le jeu du terrain et le brouillon en mémoire ; appelé par `HubManager.onRelease(userId)`,
    déclenché dans `HubManager:Release` (départ du joueur ou studio quitté).
  - `PCService:StandForGame(player)` : se lever en gardant « Retour au PC » (remplace l'ancien bouton Jouer de l'Assistant).
  - `CreationService.new({ core, studios, hub, runtime, bloxhub, save?, pc? })`
    - `:OnJoin(player)`, `:OnLeave(player)`
    - `:Create(player, { id? | text? | surprise?, leave? }) -> (ok, raison?, code?)`
    - `:Continue(player)`, `:Open(player, projectId) -> (ok, raison?)`, `:Projects(userId) -> { { projectId, name, updatedAt, finished } }` (récent d'abord)
    - `:State(userId)` (complété tâche 6), `.push(userId, kind, data)` posé par le réseau
  - `CreationNet` : actions `GetState`, `Projects`, `Create`, `Continue`, `Open`, `Ready`, `Edit { on }`, `Modify { order? | text? }` ;
    réponses `State`, `Projects`, `Building { origin }`, `Built { ok, text? }`, `Result { action, ok, text?, code? }`. Rafale de 6, puis 1 par seconde.
    `Modify` et le contenu complet de `State` sont branchés aux tâches 5 et 6.

Défaut existant corrigé ici : le jeu d'un créateur parti reste sur le terrain. Avec le studio attribué d'office, le créateur
suivant construirait par-dessus.

- [ ] **Step 1: tests qui échouent**

```lua
-- les images couvrent exactement les genres du générateur
eq(#Ideas.MAIN, 6); eq(#Ideas.MAIN + #Ideas.MORE, #Recipes.List())
for _, r in Recipes.List() do eq(planOf(Recipes.PromptFor(r.id)).recipe, r.id) end
-- studio d'office
eq(studios:ClaimFree(alice), 1); eq(studios:ClaimFree(alice), 1, "déjà directrice")
local i, _, code = studios:ClaimFree(membreDeAlice); eq(i, nil); eq(code, "member")
-- 12 studios pris : code "full"
-- création sans studio : attribué, construit, joué
ok(creation:Create(p, { id = "tower" })); eq(core:GetLastDraft(p.UserId).recipe, "tower")
-- double appui pendant la construction
eq((creation:Create(p, { id = "race" })), false); eq(demandesLancees, 1)
-- membre d'un autre studio
local okC, _, c = creation:Create(membre, { id = "obby" }); eq(okC, false); eq(c, "member")
ok(creation:Create(membre, { id = "obby", leave = true }))
-- idées difficiles
eq((creation:Create(p, { text = "   " })), false); eq((creation:Create(p, { text = ("a"):rep(201) })), false)
ok(creation:Create(p, { text = "zzz qsdf" }), "un jeu quand même")
eq((creation:Create(p, { id = "inconnu" })), false); ok(creation:Create(p, { surprise = true }))
-- échec du générateur : message, et on peut recommencer
eq(dernierPush.kind, "Built"); eq(dernierPush.data.ok, false); ok(creation:Create(p, { id = "obby" }))
-- départ pendant la construction (OnLeave et studio libéré au moment de « Building »)
eq(creation:State(p.UserId), nil); eq(#jeuxDe(p.UserId), 0, "rien ne reste sur le terrain")
-- HubTests : A crée puis part, B reçoit le même studio et crée
eq(#jeuxDe(A), 0); eq(#jeuxDe(B), 1)
-- PCTests : lancé depuis le PC, on peut y revenir
pc:StandForGame(p); eq(p:GetAttribute("AIC_ReturnToPC"), true); ok(pc:ReturnToPC(p)); eq(p:GetAttribute("AIC_AtPC"), 1)
-- continuer = le plus récent ; sauvegarde illisible = message
ok(creation:Continue(p)); eq(core:GetPlotProjectId(p.UserId), plusRecent)
local okK, why = creation:Continue(sansSauvegarde); eq(okK, false); ok(#why > 0)
eq((creation:Open(p, "projet-de-quelqu-un-d-autre")), false)
-- réseau : action inconnue, mauvais types, 7e demande d'affilée refusées
```

- [ ] **Step 2: Run** CreationTests, StudioTests, HubTests, PCTests → échec.
- [ ] **Step 3: Implémenter.** Ordre de `Create` : valider → un seul à la fois → studio → se lever du PC (`StandForGame`) → placer le personnage devant
  son studio et `RequestStreamAroundAsync` sur le terrain → `Building` → `Core:Chat` (nouvelle conversation, mode `CompleteGame`) →
  `StartRequest` → `Built`. Réussi si le brouillon porte ce `requestId`. Joueur parti entre-temps : `ClearPlot`. Textes :
  « Tous les studios sont pris sur ce serveur. Joue aux jeux des autres en attendant ! »,
  « Tu fais partie d'un autre studio. Le quitter pour créer le tien ? »,
  « Je n'ai pas réussi à construire ce jeu. Réessaie ou choisis une autre image. »,
  « Écris ton idée en quelques mots (200 caractères au plus). »
  Une liste de projets illisible vaut « aucun projet », état prêt.
- [ ] **Step 4: Run** → passe ; `CreationTests` apparaît dans `RunAll`.
- [ ] **Step 5: Commit** « Créer en un appui : studio d'office, reprise du dernier jeu ».

### Task 5: Le robot de Modifier

**Files:**
- Modify: `S/CoreSystems/ConversationManager.lua`, `S/Core.lua`, `S/Creation/CreationService.lua`
- Test: `S/Tests/ConversationTests.lua`, `S/Tests/CreationTests.lua`

**Interfaces — Produces:**
- `ConversationManager:Adopt(userId, { projectId, title, prompt }) -> conversationId` : reprend un projet dont la discussion n'existe plus.
- `ConversationManager:Message(userId, text, conversationId, onlyIfChanged?)` et `Core:Chat(…, mode, onlyIfChanged?)` :
  `reply.changes: { string }` ; rien de nouveau et `onlyIfChanged` → `action = "ask"`, `reply.unchanged = true`, phrase non retenue.
- `CreationService:Modify(player, { order = "harder"|"easier"|"add"|"theme" } | { text }) -> (ok, phrase)`.

- [ ] **Step 1: tests qui échouent**

```lua
for _, id in { "obby", "tower", "race", "arena", "survival", "treasure" } do
	-- créer id, puis :
	ok(modify("harder")); eq(draft().recipe, id, "le genre ne change jamais"); eq(draft().finished, false)
	local _, t = modify("harder"); eq(t, "Ton jeu est déjà au plus dur."); eq(versionApres, versionAvant, "rien reconstruit")
	ok(modify("easier"))
	local before = pieces(); ok(modify("add")); eq(pieces(), math.min(before + 5, maxPieces))
	local theme = draft().theme; ok(modify("theme")); ok(draft().theme ~= theme); ok(ThemeGate.isUnlocked(draft().theme, profil))
end
eq(select(2, modifyText("bla bla")), "Je n'ai pas compris. Essaie « plus dur », « décor glace » ou « ajoute des ennemis ».")
ok(select(2, modifyText("décor glace")):find("Glace", 1, true))
eq((creation:Modify(sansJeu, { order = "harder" })), false)
-- projet ouvert dont la discussion a été effacée : modify("harder") garde le même projectId
```

- [ ] **Step 2: Run** → échec.
- [ ] **Step 3: Implémenter.** Un ordre envoie `Recipes.PromptFor(genre actuel)` suivi de la demande, car le dernier genre cité gagne.
  Pièces : nombre actuel + 5, borné par le maximum du registre. Décor : le suivant parmi les décors débloqués. Une seule phrase :
  « C'est fait : ton jeu est plus dur. », « C'est fait : ton jeu est plus facile. », « C'est fait : %d pièces à ramasser. »,
  « C'est fait : nouveau décor, %s. », « Ce type de jeu n'a pas de pièces. », « Ton jeu a déjà le maximum de pièces. » ;
  texte libre : « C'est fait. » + `changes` séparés par « ; ». Décor verrouillé demandé : dire lequel, et celui posé à la place.
- [ ] **Step 4: Run** ConversationTests, HubTests, ShopTests, CreationTests → tout passe.
- [ ] **Step 5: Commit** « Robot : quatre ordres simples et une phrase en réponse ».

### Task 6: La prochaine étape et le classement

**Files:**
- Create: `R/NextStep.lua`, `S/Economy/StudioRanking.lua`
- Modify: `S/World/City/MarketBuilder.lua` (exposer `leaderboard`), `S/Creation/CreationService.lua`, `S/init.server.lua`
- Test: `S/Tests/CreationTests.lua`

**Interfaces — Produces:**
- `NextStep.of({ hasGame, current = { finished, published }?, visits, level, levelAt, nextLevelAt }) -> { id, text, value?, goal? }`.
- `StudioRanking.order({ { index, name, visits } }) -> { { index, name, visits, place } }` ; `StudioRanking.lines(ordered, count) -> { string }`.
- `CreationService:State(userId) -> { ready, hasGame, busy, latest = { projectId, name, theme }?, draft?, step, rank = { place, total }? }`.
  `latest.name` est le nom publié s'il existe. `draft` vient de `BloxHubService:Snapshot`.

- [ ] **Step 1: tests qui échouent**

```lua
eq(of({ hasGame = false }).text, "Crée ton premier jeu")
eq(of({ hasGame = true, current = { finished = false } }).text, "Finis ton jeu pour le publier")
eq(of({ hasGame = true, current = { finished = true, published = false } }).text, "Publie ton jeu")
local s = of({ hasGame = true, current = { finished = true, published = true }, visits = 3 })
eq(s.text, "Attire 10 visites (3 / 10)"); eq(s.value, 3); eq(s.goal, 10)
eq(of(PUBLIE_AVEC({ visits = 250, level = 2, levelAt = 200, nextLevelAt = 800 })).text, "Studio niveau 3 : 250 / 800 visites")
eq(of(PUBLIE_AVEC({ visits = 60000, level = 8 })).text, "Studio au niveau maximum")
-- classement : visites décroissantes, ex æquo au même rang
eq(places({ 5, 90, 90, 1 }), "90:1 90:1 5:3 1:4")
eq(lines[1], "1.   Alpha — 90 visites"); eq(lines[5], "5.   —"); eq(#lines, 5)
-- pas de rang sans studio, ni avec 0 visite
eq(creation:State(nouveau).rank, nil)
```

- [ ] **Step 2: Run** → échec.
- [ ] **Step 3: Implémenter.** Visites d'un studio = `totalVisits` du profil de son directeur ; profil non chargé → studio absent du
  classement. Le mur et les états sont renvoyés après `bloxhub.changed` et `studios.changed` (en gardant le rappel déjà posé par
  `EconomyNet`), au plus une fois par seconde.
- [ ] **Step 4: Run** CreationTests, CityTests, EconomyTests → passe.
- [ ] **Step 5: Commit** « Toujours une prochaine étape, et un vrai classement des studios ».

### Task 7: Écran d'arrivée, création en images, fin de l'Assistant

**Files:**
- Create: `R/CreateScreen.lua`, `P/AI_CORE_Start.client.lua`, `P/AI_CORE_Projects.client.lua`
- Delete: `P/AI_CORE_Interface.client.lua`
- Modify: `default.project.json`, `P/AI_CORE_DevOS.client.lua` (ouvre `creer` au lieu de `assistant`, liste `hideOtherGuis`), `P/AI_CORE_DevOSApps.client.lua` et `P/AI_CORE_Store.client.lua` (textes qui citent l'Assistant)
- Test: `S/Tests/DevOSTests.lua`, puis Play

**Interfaces:**
- Consumes: `CreationNet`, `CreateIdeas`, `Posters.draw`, `WindowManager.city("store")`.
- Produces: `CreateScreen.mount(parent, { onPick = (wish) -> () }) -> { destroy, setBusy(on), message(text) }` ;
  application DevOS `creer` (« Créer mon jeu », ordre 1) ; `BindableEvent` `CreateEvent` dans le ScreenGui `AI_CORE_Start`
  (ouvre la création depuis la ville) ; attribut local `AIC_StartOpen`.

- [ ] **Step 1: test qui échoue** (DevOSTests)

```lua
local picked
local screen = CreateScreen.mount(frame, { onPick = function(w) picked = w end })
eq(#boutons(frame, "Idea_"), 6); ok(frame:FindFirstChild("Surprise", true)); ok(frame:FindFirstChild("More", true))
screen.setBusy(true); ok(frame:FindFirstChild("Idea_obby", true):GetAttribute("Disabled"))
screen.destroy(); eq(#frame:GetChildren(), 0)
```

- [ ] **Step 2: Run** DevOSTests → échec, puis implémenter `CreateScreen` : six affiches (3 × 2 ; 2 colonnes en portrait), nom et une ligne
  par genre, « Surprends-moi », champ d'une ligne (200 caractères), « Plus d'idées » déplie les 17 autres. **Run** → passe.
- [ ] **Step 3: `AI_CORE_Start`.** À la connexion seulement (pas après une mort) : attendre `Player.Presence == Connected` et
  `State.ready`, 5 s au plus, puis flouter la ville et afficher l'arrivée, avec les boutons figés. Sans jeu : Créer mon jeu, Jouer.
  Avec un jeu : Continuer « Nom », Nouveau jeu, Jouer. Croix, Échap et B ferment ; à la manette, le gros bouton est sélectionné.
  Pendant `Building` : caméra à `origin + (110, 90, 110)` vers le terrain, « Ton jeu se construit… » et la barre d'étapes nourrie par
  `AI_Update` (`Status`), que ce script écoute désormais seul. `Built` rend toujours la caméra ; en échec, retour à la création avec le message.
  `code = "member"` : question et boutons Quitter et créer / Annuler. `code = "full"` : message et Jouer.
- [ ] **Step 4: `AI_CORE_Projects`.** Reprend de l'ancien fichier l'invite du bureau (`OpenStudio` → `Sit`). « Mes projets » : liste
  récente d'abord, « fini » ou non ; un appui envoie `Open`.
- [ ] **Step 5: vérifier en Play** (ordinateur, puis téléphone simulé) : arrivée → image → jeu en trois appuis, temps mesuré ;
  le PC ouvre la même création ; `grep -rn '"assistant"' src/StarterPlayer` ne renvoie rien ; aucune erreur ni
  « event queue exhausted » dans la console.
- [ ] **Step 6: Commit** « Arrivée et création en images ; l'ancien Assistant est retiré ».

### Task 8: Dans le jeu : but, Modifier, Publier

**Files:**
- Create: `P/AI_CORE_Creator.client.lua`
- Modify: `P/AI_CORE_Progress.client.lua` (écran de fin), `S/init.server.lua` (résumé de victoire), `P/AI_CORE_HUD.client.lua`, `default.project.json`
- Test: Play

**Interfaces — Consumes:** `Attr.Brief/Title/Editing/Objective/Theme` ; `State.draft` ; `AI_CORE_Economy` `Publish` (met à jour si déjà publié).
Le résumé de victoire reçoit `own = true` quand `Core:MarkFinished` a répondu vrai.

- [ ] **Step 1: carte du but.** Visible tant que `Attr.Brief` est posé : nom, affiche du décor, la phrase d'`Objective`. Un appui
  n'importe où (ou Entrée, A) envoie `Ready` et la ferme aussitôt.
- [ ] **Step 2: barre du créateur**, seulement dans son propre jeu : **Modifier** ⇄ **Tester** au même endroit, et **Publier**, grisé avec
  « Finis ton jeu pour le publier » tant que `draft.finished` est faux, « Publié » si `draft.published`. Modifier envoie
  `Edit { on = true }` et ouvre le robot : quatre boutons, un champ, la réponse, « Un autre jeu » (confirmation : « Ton jeu actuel sera
  remplacé sur ton terrain. Il reste dans « Mes projets ». »). Tester ferme et envoie `Edit { on = false }`.
- [ ] **Step 3: écran de fin** du créateur : « Bravo, ton jeu se termine ! », icône et nom déjà remplis et modifiables, gros **Publier**.
  Le bouton se bloque dès l'appui et ne dit « Publié ! » qu'après la réponse du serveur.
- [ ] **Step 4: vérifier en Play** : carte à l'entrée de son jeu et d'un jeu du store, pas après Rejouer ; chrono à 0 à sa fermeture ;
  mourir puis fermer la carte ne fige pas ; les quatre ordres du robot ; finir → Publier en un appui ; modifier → bouton de nouveau
  grisé ; la version mise à jour est celle qu'on joue depuis le store. Mêmes contrôles au doigt sur téléphone simulé : rien sous le joystick ni sous le saut.
- [ ] **Step 5: Commit** « Dans son jeu : le but, Modifier, Publier ».

### Task 9: La ville

**Files:**
- Modify: `P/AI_CORE_CityHUD.client.lua`, `P/AI_CORE_DevOSApps.client.lua` (formulaire BloxHub : page déjà remplie, bouton « Finis ton jeu pour le publier »)
- Test: Play

- [ ] **Step 1:** gros bouton **Créer mon jeu** (tire `CreateEvent`). Tant que `State.hasGame` est faux : seulement **Créer mon jeu** et
  **Jeux** ; ensuite Boutique, Studios, Mes jeux, Progrès et compteurs. Un état pas encore reçu affiche les deux boutons de base.
- [ ] **Step 2:** la ligne d'objectif remplace `hint` : `step.text`, barre si `goal`, « Studio n°3 sur 7 » si `rank`. Elle reste visible
  en mode Modifier, et laisse la place au but en mode Tester. Un appui agit : créer, rejoindre son jeu, ou publier.
- [ ] **Step 3: vérifier en Play** : nouveau joueur, joueur avec un jeu, joueur publié (`AI_CORE_DebugGrant`), téléphone simulé ;
  mur « MEILLEURS STUDIOS » rempli avec deux joueurs simulés (Serveur & Clients).
- [ ] **Step 4: Commit** « Ville : un seul conseil à la fois, et le rang du studio ».

### Task 10: Ouvrir à tous et tout vérifier

**Files:**
- Modify: `R/Config.lua` (`RestrictToAllowList = false`), `R/Constants.lua` (version), `docs/AI_CORE_CHANGELOG.md`, `docs/AI_CORE_TESTING.md`, `docs/AI_CORE_README.md`
- Test: `S/Tests/ValidationTests.lua`

- [ ] **Step 1:** test : `Config.RestrictToAllowList == false`, et une liste imposée à `true` refuse toujours un inconnu. **Run** → échec, changer la valeur, **Run** → passe.
- [ ] **Step 2:** `RunAll.run()` : 0 échec, au moins 259 tests plus les nouveaux, `CreationTests` dans la liste. `stylua --check src`, `selene src`, `luau-lsp analyze` : 0 erreur.
- [ ] **Step 3:** en Play, du début à la fin : les six images, un genre de « Plus d'idées », Surprends-moi, une idée écrite. Noter
  les appuis et les secondes jusqu'au jeu jouable.
- [ ] **Step 4:** journal : ce qui est vérifié et ce qui ne l'est pas (vrai téléphone, sauvegarde réelle, plusieurs vrais joueurs). **Commit** « Création ouverte à tous, journal ».
- [ ] **Step 5:** donner la place à l'utilisateur pour essai. **Ne pas publier** sans son accord ; avant de publier, vérifier que la limite de joueurs est ≤ 12.

## Écarts et choix à connaître

- **« Un autre jeu »** : la spec dit « Tes pièces seront remplacées ». À l'étape 1 personne n'a encore posé de pièce : le texte parle
  du jeu, la phrase prévue arrive à l'étape 2.
- **Robot à l'étape 1** : il reconstruit le jeu, donc le parcours change de forme à chaque demande. L'étape 2 corrige cela.
- **Rang** : caché tant que le studio n'a aucune visite, sinon tous les nouveaux seraient « n°1 ».
- **Jeux publiés avant cette version** : à finir une fois avant leur prochaine mise à jour. Ils restent jouables dans le store.
- **Visites** : le jeu ajoute déjà des visites simulées à chaque jeu publié ; « Attire 10 visites » les compte aussi.
