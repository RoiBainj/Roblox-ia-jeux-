# Intérieur des studios et matériel visible — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 12 intérieurs de studio originaux au style Lotus, où chaque matériel acheté au shop se voit, avec un lien studio ↔ shop dans les deux sens.

**Architecture:** Le serveur garde la coque (sols, murs, bureaux, sièges, invites) et publie l'état du matériel en
attributs. Chaque appareil habille seulement le studio le plus proche (thème, matériel, hologrammes) avec des
gabarits Blender exportés dans `ReplicatedStorage.AI_CORE_Neo`. Des modules partagés purs portent règles,
positions et thèmes, donc serveur, client et tests lisent les mêmes valeurs.

**Tech Stack:** Luau, Rojo 7, suites de tests maison dans Studio, stylua, selene, luau-lsp, Blender 5.3 (Python), Open Cloud.

**Spec:** `docs/superpowers/specs/2026-12-23-interieur-studios-design.md`

## Global Constraints

- Noms conservés : `Desk` (1), `Workstation` (6), `StudioPrompt`, `PCSeat` (`AIC_BaseIndex`, `AIC_Main`), `PCScreen`,
  `Floor`, `WallBack`, `Facade`, `Roof`, `Mezzanine`, `Stairs`, `DevScreen`. Aucun script dans la ville.
- Ville : moins de 9 000 pièces, 80 lumières au plus ; **pas plus qu'à la mesure de la tâche 1**.
- Côté joueur : 60 000 triangles au plus par intérieur habillé, 1 500 par objet de matériel, 6 lumières sans ombre.
- Chemins d'au moins 5 studs ; la porte (x ±5, z -10), l'ascenseur et l'escalier restent dégagés.
- Le client n'envoie que des demandes ; achats, prix, bonus et destinations sont décidés par le serveur.
- Seuls les achats du directeur donnent des bonus. Texte exact pour un membre :
  « Pour ton bureau. Le bonus compte quand tu diriges un studio. »
- Autres textes exacts : « Améliorer mon poste », « Voir au studio », « Crée ton premier jeu ».
- Aucun faux chiffre : une valeur inconnue n'est pas affichée. Aucun personnage ni logo existant.
- `GuiService.ReducedMotionEnabled` coupe rotations, flux et apparitions animées (l'objet apparaît d'un coup).
- Modèle Blender absent = version en blocs, jamais une erreur.
- Rien n'est publié dans l'expérience sans l'accord de l'utilisateur.

**Lancer une suite** (« Run ») : `rojo build default.project.json -o RobloxAIStudio_testNN.rbxl` (NN à partir de 102,
jamais deux fois le même), ouvrir la place dans Studio, puis en Edit :
`print(require(game.ServerScriptService.AI_CORE.Tests.<Suite>)():run().passed)`. Une suite neuve s'ajoute dans
`RunAll.lua` ; vérifier son nom et son nombre de tests dans la sortie.
**Avant chaque commit** : `stylua --check src`, `selene src`. Commits par chemin (`git add -- <fichiers>`), car une
sauvegarde automatique et d'autres sessions écrivent aussi sur cette branche.

## Review Focus

1. **Achat puis départ du studio, ou directeur qui part** : son matériel et son bonus disparaissent, rien ne reste au suivant. (tâche 2)
2. **Profil pas encore chargé quand on rejoint** : bureau de départ, puis mise à jour dès l'arrivée du profil. (tâche 2)
3. **« Voir au studio » pendant un jeu, assis au PC, mort ou sans studio** : refus clair, ou lever puis déplacer ; jamais bloqué dans un meuble. (tâche 3)
4. **Attribut de matériel inconnu ou abîmé** : ignoré, l'intérieur s'affiche. (tâche 1)
5. **Aller-retour rapide entre deux studios, ou zone déchargée par le streaming** : pas de doublon ni de pièces oubliées. (tâche 6)

## Fichiers

| Fichier | Rôle |
|---|---|
| Créer `Shared/StudioGear.lua` | règles pures : liste du matériel, codage, hologrammes à montrer |
| Créer `Shared/InteriorLayout.lua` | positions locales : bureaux, salle serveur, cœur, points de vue |
| Créer `Shared/InteriorThemes.lua` | les 12 fiches de thème |
| Créer `Shared/GearModels.lua` | construit le modèle 3D d'un article (gabarit ou blocs) |
| Créer `Shared/InteriorDresser.lua` | pose un thème, le cœur, le salon, les trophées, le niveau de salle |
| Créer `World/City/StudioInterior.lua` | coque serveur de l'intérieur, sortie de `StudioBuilder` |
| Créer `World/City/GearViewer.lua` | « Voir au studio » |
| Créer `StarterPlayerScripts/AI_CORE_StudioInterior.client.lua` | choisit le studio proche, monte / démonte, animations d'achat |
| Créer `tools/blender/studio_interior.py` | modèles Blender |
| Créer `Tests/InteriorTests.lua` | suite du chantier |
| Modifier | `ShopService`, `StudioService`, `EconomyNet`, `BloxHubService` (instantané), `init.server`, `StudioBuilder`, `HubManager`, `NeoMeshes`, `ShopUI`, `AI_CORE_Stands`, `AI_CORE_DevOSApps`, `default.project.json`, `RunAll`, `ShopTests`, `StandTests`, `CityTests` |

(`Shared` = `src/ReplicatedStorage/AI_CORE_Shared`, le reste sous `src/ServerScriptService/AI_CORE`.)

---

### Task 1: Règles, positions et thèmes partagés

**Files:** Create `StudioGear.lua`, `InteriorLayout.lua`, `InteriorThemes.lua`, `Tests/InteriorTests.lua` ; Modify `RunAll.lua`

**Interfaces — Produces:**
```lua
type Gear = { pc: number, items: { [string]: boolean } } -- pc 1..5 ; items = ids hors PC
StudioGear.ITEMS : { string } -- ProMouse, MechKeyboard, Monitor4K, LiquidCooling, CPUQuantum, GPUNova, ServerRack
StudioGear.STARTER : Gear -- { pc = 1, items = {} }
StudioGear.of(purchases: { [string]: boolean }?) -> Gear
StudioGear.encode(gear) -> string            -- "3|ProMouse,GPUNova", ordre de ITEMS
StudioGear.decode(text: any) -> Gear         -- valeur invalide -> STARTER ; id inconnu ignoré ; pc borné 1..5
StudioGear.ghosts(gear) -> { string }        -- ids non possédés, plus le PC du niveau suivant
StudioGear.added(before, after) -> { string } -- ids à animer (le nouveau PC compris)
StudioGear.pcId(tier: number) -> string
InteriorLayout.DESKS : { CFrame }            -- 7 repères locaux ; [1] = directeur
InteriorLayout.HEART, .SERVER_ROOM, .DEV_SCREEN, .TROPHIES, .LOUNGE : CFrame
InteriorLayout.serverSlot(itemId) -> CFrame? -- LiquidCooling, CPUQuantum, ServerRack
InteriorLayout.view(deskIndex, itemId) -> CFrame -- repère local, debout, tourné vers l'objet
type Theme = { name, floor = {material, color, pattern}, wall = {material, color, trim}, ceiling = {kind, color}, core: string, plants: number }
InteriorThemes[1..12] : Theme                -- core = nom du décor Blender, "Core" .. nom sans espace
```
Valeurs : `DESKS[1]` = (18, 0.6, -2) tourné de 180° ; les 6 autres : x ∈ {-8, 6, 20}, z ∈ {16.5, 28}, d'abord la
rangée avant. `HEART` = (0, 0.6, 2.5), rayon 4,5. `SERVER_ROOM` = centre (-24.5, 0.6, 22.5), 13 × 21, porte côté x = -18, z 14 à 20.
`TROPHIES` = mur droit x = 30,8, z 12 à 32. `LOUNGE` = mezzanine, y 14,5, x < -6. Thèmes : tableau de la spec, une fiche par ligne.

- [ ] **Step 1: Écrire les tests**
```lua
T:test("I1. codage aller-retour, valeurs abîmées ignorées", function()
	local g = StudioGear.of({ PCProfessional = true, PCAdvanced = true, GPUNova = true, Lava = true })
	eq(StudioGear.encode(g), "3|GPUNova")
	eq(StudioGear.encode(StudioGear.decode("3|GPUNova")), "3|GPUNova")
	for _, bad in ipairs({ "", "x|y", "9|Truc,ProMouse", 12 }) do ok(StudioGear.decode(bad).pc >= 1, "lisible") end
	eq(StudioGear.encode(StudioGear.decode("9|Truc,ProMouse")), "5|ProMouse")
	eq(StudioGear.encode(StudioGear.decode(nil)), "1|")
end)
T:test("I2. hologrammes : seulement le PC suivant, rien au niveau 5 complet", function()
	local ghosts = StudioGear.ghosts(StudioGear.STARTER)
	eq(#ghosts, 8) ; ok(table.find(ghosts, "PCAdvanced")) ; no(table.find(ghosts, "PCUltimate"))
end) -- et : tout possédé -> 0
T:test("I3. chaque matériel du catalogue a une place", ...) -- ITEMS + pcId(1..5) = exactement les ids de Catalog.Hardware
T:test("I4. 7 bureaux dans la salle, à 5 studs du cœur, de la porte et de l'escalier", ...)
	-- emprise bureau + fauteuil : x ±3.5, z -4.5..+1.6 ; escalier x -31..-24, z -9..10 ; porte x ±5, z -10..-5
T:test("I5. 12 thèmes complets, pièces centrales et couples sol/mur tous différents", ...)
T:test("I6. points de vue : 7 bureaux × 12 articles, dans la salle et hors des meubles", ...)
```
- [ ] **Step 2:** Run `InteriorTests` → ERREUR DE CHARGEMENT (modules absents).
- [ ] **Step 3:** Écrire les trois modules.
- [ ] **Step 4:** Run → 6 réussis. Run `CityTests` et **noter pièces et lumières** (« [CityTests] ville : … ») ici : `____ / ____`.
- [ ] **Step 5:** Commit « Intérieur : règles du matériel, plan et 12 thèmes ».

### Task 2: Le matériel de toute l'équipe, côté serveur

**Files:** Modify `StudioService.lua`, `ShopService.lua`, `init.server.lua`, `BloxHubService.lua` ; Test `InteriorTests`, `ShopTests`, `StandTests`

**Interfaces**
- Consumes : `StudioGear.of/encode`.
- Produces :
```lua
StudioService:Crew(index) -> { owner: number?, seats: { [number]: { userId: number, name: string } } }
	-- seats[2..7] ; une place stable par membre : la plus petite libre à son arrivée
ShopService:Sync(index?)  -- recalcule un studio, ou tous ; appelle onHardware(index, tier, state)
	-- state = { room = "3|GPUNova", desks = { [1] = {userId, name, gear}, ... [7] } } ; gear encodé
ShopService:ApplyHardware(userId) -- conservé : Sync(index du studio du joueur)
```
Attributs écrits par `init.server` : `Base_i.AIC_PCTier`, `Base_i.AIC_RoomGear`, et sur chaque bureau
`AIC_DeskIndex` (1..7), `AIC_DeskUser` (0 si personne), `AIC_DeskName`, `AIC_Gear`. Bureau sans membre = `"1|"`, 0, `""`.
`BloxHubService:PlotGame(userId) -> { name: string, theme: string?, visits: number? }?` : jeu posé sur le terrain
(brouillon ou publié ; `visits` seulement s'il est publié). `Sync` l'écrit sur `Base_i` : `AIC_GameName`,
`AIC_GameTheme`, `AIC_GameVisits` ; nil = attribut effacé.
Mur des trophées : `Base_i.AIC_StudioPublished`, `AIC_StudioVisits`, `AIC_StudioLevel`, lus dans le profil du directeur
(`#games`, `totalVisits`, `Rules.levelFor`) ; sans directeur, effacés. Ne pas lire `StatsPanel` : aucun service n'appelle
`HubManager:SetStudioStats` aujourd'hui, il reste à zéro. `Sync` l'appelle donc aussi avec `published` et `level`.

- [ ] **Step 1: Écrire les tests** (`InteriorTests`, avec de vrais `StudioService` et `ShopService` sur profils factices)
```lua
"G1. un membre achète : débité, son bureau change, ni niveau ni bonus du studio"
	-- PCTierOf(1) == 1, BonusOf(1) == 0, desks[2].gear == "2|", room == "1|"
"G2. le directeur achète : salle, bureau 1, niveau et bonus"
"G3. le directeur part, un autre fonde : PCTierOf == 1, BonusOf == 0, tous les bureaux de départ"
"G4. fonder un studio après la connexion applique le matériel déjà acheté"
"G5. le premier membre part : le second garde sa place ; un nouveau prend la place libérée"
"G6. profil absent à l'adhésion : \"1|\", puis le bon matériel après ApplyHardware"
"G7. sans studio : refus « Rejoins ou fonde un studio pour acheter du matériel. », solde inchangé"
"G8. PlotGame : nil sans jeu ; brouillon sans visites ; publié avec ses vraies visites"
"G9. trophées : valeurs du directeur, effacées à son départ ; StatsPanel affiche les mêmes"
```
Dans `ShopTests`, « matériel refusé à un membre » devient « matériel d'un membre : achat accepté, sans bonus ».
- [ ] **Step 2:** Run → G1 à G9 échouent.
- [ ] **Step 3:** Implémenter. `Buy` refuse le matériel seulement si `RoleOf` renvoie nil ; message d'un PC dépassé :
  « Tu as déjà un meilleur PC. ». Dans `init.server`, appeler `shop:Sync()` dans l'enveloppe existante de
  `hub.studios.changed` et `bloxhub.changed` (regroupés, une fois par seconde au plus), et `ApplyHardware` à l'arrivée comme aujourd'hui. L'instantané de `BloxHubService` gagne `role`.
- [ ] **Step 4:** Run `InteriorTests`, `ShopTests`, `StandTests`, `StudioTests`, `EconomyTests` → 0 échec.
- [ ] **Step 5:** Commit « Matériel : chaque membre équipe son bureau, le bonus suit le directeur ».

### Task 3: « Voir au studio » (serveur)

**Files:** Create `GearViewer.lua` ; Modify `EconomyNet.lua`, `init.server.lua` ; Test `InteriorTests`

**Interfaces**
- Consumes : `StudioService:Crew`, `InteriorLayout.view`, `Layout.studioCFrame`, `PCService:Stand`.
- Produces : `GearViewer.new({ studios, count, stand: (player) -> (), clock? })`, `:Resolve(userId, itemId) -> CFrame? , string?`,
  `:View(player, itemId) -> (boolean, string?)` ; action réseau `"ViewGear" { itemId }` ; attribut joueur `AIC_ViewGear = "itemId|horodatage"`.

- [ ] **Step 1: Écrire les tests**
```lua
"V1. directeur : devant le bureau 1, ou en salle serveur pour LiquidCooling, CPUQuantum, ServerRack"
"V2. membre : toujours devant son bureau"
"V3. refus : article inconnu, sans studio, en jeu (AIC_Objective texte), Humanoid.Health = 0, deux demandes en 1,5 s"
"V4. assis au PC (AIC_AtPC) : stand appelé une fois avant le déplacement"
"V5. EconomyNet : itemId absent ou de plus de 64 caractères refusé sans erreur"
```
- [ ] **Step 2:** Run → échec.
- [ ] **Step 3:** Implémenter comme `TransportService:Travel` (`RequestStreamAroundAsync` protégé, `PivotTo`, attributs `AIC_Transit*`).
- [ ] **Step 4:** Run → réussi.
- [ ] **Step 5:** Commit « Voir au studio : le serveur dépose devant l'objet ».

### Task 4: Modèles Blender et envoi

**Files:** Create `tools/blender/studio_interior.py` ; Modify `tools/blender/neo_kit.py` (`LOOK`), `NeoMeshes.lua` (`LOOKS`), `NeoMeshData.lua` (généré)

**Interfaces — Produces** (décors, tous via `export_kind`, origine au sol, avant = -Z Roblox) :
- Matériel, 1 500 triangles au plus : `GearPC1`…`GearPC5`, `GearScreen`, `GearScreen4K`, `GearMouse`, `GearKeyboard`,
  `GearCooling`, `GearCoolingTank`, `GearCPU`, `GearCPUColumn`, `GearGPU`, `GearServer`.
- Mobilier : `StudioDesk`, `StudioChair`, `StudioSofa`, `StudioArcade`, `StudioVending`, `StudioTable`, `StudioShelf`.
- Coque : `RoomRib` (arche blanche courbe), `RoomRing` (anneau de plafond), `HeartPlinth`, `ServerGlass`.
- 12 pièces centrales, 6 000 triangles au plus : `CoreNovaForge`, `CorePixelHorizon`, `CoreQuantumBricks`, `CoreNeonArcade`,
  `CoreSkylineGames`, `CoreByteTitans`, `CoreEchoLabs`, `CoreLumenWorks`, `CoreOrbitStudio`, `CoreVertexDynamics`,
  `CoreCyberNest`, `CorePrismInteractive`. Pièces mobiles séparées, suffixe précédé de `spin`, `float` ou `pulse`
  (ex. `coreorbitstudio_spin1_metal`).
- Nouvelles matières : `copper`, `screen`, `crystal`, `fabric`.

- [ ] **Step 1:** Écrire le script : même structure que `neo_city.py` (`KINDS`, `--shots`), avec un refus d'export au-dessus des budgets.
- [ ] **Step 2:** `"C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup -P tools/blender/studio_interior.py -- --shots captures/blender/interieur`
  → 38 lignes `[neo]`, aucune erreur. **Regarder chaque image** ; corriger ce qui est vide, retourné ou cubique.
- [ ] **Step 3:** `python tools/roblox/upload_neo.py` avec la clé lue depuis l'environnement utilisateur → 38 identifiants, 0 ÉCHEC,
  les 37 anciens décors non renvoyés. Puis `python tools/roblox/grant_universe.py 10792684789 --neo` → 0 erreur.
- [ ] **Step 4:** Run `CityTests` → inchangé.
- [ ] **Step 5:** Commit « Studios : 38 modèles Blender (matériel, mobilier, pièces centrales) ».

### Task 5: La coque de l'intérieur

**Files:** Create `StudioInterior.lua` ; Modify `StudioBuilder.lua`, `HubManager.lua` (`CLIENT_KINDS` + les 38 décors) ; Test `CityTests`, `ShopTests`, `InteriorTests`

**Interfaces**
- Consumes : `InteriorLayout`, décors `StudioDesk`, `StudioChair`.
- Produces : `StudioInterior.build(model, cf, accent, index, prompts)` ; attribut `AIC_DeskIndex` sur les 7 bureaux ;
  pièces invisibles `InteriorAnchor` (attribut `AIC_Zone` = `Heart`, `Server`, `Trophies`, `Lounge`).

- [ ] **Step 1: Écrire les tests**
```lua
"C11. chaque studio : 7 bureaux numérotés aux places d'InteriorLayout, 4 zones, aucun ancien mobilier"
	-- aucun MeetingHolo, Sofa, TableBase, TierScreen, Monitor
"C12. de la porte à chaque siège, à la salle serveur et à l'escalier : chemin libre" -- PathfindingService, AgentRadius 2
```
Supprimer le test « applyPCTier agrandit l'écran » (remplacé par G1, G2 et D2).
- [ ] **Step 2:** Run → échec.
- [ ] **Step 3:** Déplacer l'intérieur de `StudioBuilder.building` (mezzanine, escalier, bureaux, écran mural, lumières) dans
  `StudioInterior`, au nouveau plan ; retirer `workstation`, `applyPCTier`, `TIER_GLOW`, `mainDesk`. `PCScreen` garde sa
  place devant le fauteuil (caméra du DevOS).
- [ ] **Step 4:** Run `CityTests`, `HubTests`, `PCTests`, `InteriorTests` → 0 échec, pièces et lumières ≤ mesure de la tâche 1.
- [ ] **Step 5:** En Play : s'asseoir au poste principal, le bureau DevOS s'ouvre bien cadré. Commit « Studios : nouvelle coque intérieure ».

### Task 6: Habillage côté joueur, un studio complet

**Files:** Create `GearModels.lua`, `InteriorDresser.lua`, `AI_CORE_StudioInterior.client.lua` ; Modify `default.project.json` ; Test `InteriorTests`

**Interfaces**
- Consumes : attributs de la tâche 2, gabarits `AI_CORE_Neo`, `StudioGear`, `InteriorThemes`, `InteriorLayout`.
- Produces :
```lua
GearModels.build(itemId, accent: Color3, templates: Instance?) -> Model -- pivot au pied ; blocs si gabarit absent
GearModels.desk(gear, accent, templates) -> Model                       -- poste complet, enfants nommés par itemId
InteriorDresser.mount(base: Model, themeIndex, templates, opts: { calm: boolean, light: boolean }) -> Handle
	Handle:SetRoom(gear) ; Handle:SetDesk(i, gear, name) ; Handle:SetGhosts(i, ids) ; Handle:SetHeart(info?) ; Handle:Step(dt) ; Handle:Destroy()
```

- [ ] **Step 1: Écrire les tests** (sans gabarits, donc en blocs)
```lua
"D1. chaque article et chaque PC donnent un modèle non vide, ancré, sans collision"
"D2. desk(\"1|\") < desk(\"5|\") en largeur d'écran ; chaque article ajouté crée un enfant à son nom"
"D3. mount puis Destroy : aucun enfant restant ; deux mount de suite sur la même base : un seul habillage"
"D4. les 12 thèmes se montent ; 6 lumières au plus, aucune avec Shadows"
"D5. SetRoom 1 à 5 : le nombre de pièces croît à chaque niveau, et revient en redescendant"
"D6. SetGhosts : pièces en ForceField avec le prix ; vide la liste = tout disparaît"
```
- [ ] **Step 2:** Run → échec.
- [ ] **Step 3:** Implémenter `GearModels` et `InteriorDresser` (niveaux de salle 1 à 5 de la spec, cumulés). Cœur : nom, décor et
  visites du jeu posé (attributs `AIC_Game*`), sinon « Crée ton premier jeu » ; trophées depuis `AIC_Studio*`.
- [ ] **Step 4:** Implémenter le script : toutes les 0,5 s, studio le plus proche à moins de 90 studs du centre du lot ; démontage au-delà de
  110 studs ou si la base quitte le monde ; hologrammes seulement au bureau dont `AIC_DeskUser` est le joueur, et en salle
  serveur s'il est au bureau 1. `light` = tactile (moins de décors secondaires). Déclarer le script dans `default.project.json`.
- [ ] **Step 5:** Run → 0 échec. En Play sur Nova Forge : jour et nuit, PC 1 à 5, chaque article. Mesurer triangles et images/s,
  ordinateur et iPhone simulé (`SetDeviceAsync("iphone_16")`) ; dépasser 60 000 triangles = simplifier avant de continuer.
- [ ] **Step 6:** Commit « Studios : intérieur habillé par l'appareil, matériel et hologrammes ».

### Task 7: Lien studio ↔ shop

**Files:** Modify `ShopUI.lua`, `AI_CORE_Stands.client.lua`, `AI_CORE_DevOSApps.client.lua`, `AI_CORE_StudioInterior.client.lua` ; Test `StandTests`, `InteriorTests`

**Interfaces**
- Consumes : `GearModels.build`, action `ViewGear`, `StudioGear.added`, `state.role`.
- Produces : `ShopUI.preview(parent, itemId, spinning: boolean) -> ViewportFrame` ; `ShopUI.bonusNote(state, item) -> string?` ;
  statut `"director"` remplacé par `"nostudio"` (« Fonde ou rejoins un studio »).

- [ ] **Step 1: Écrire les tests**
```lua
"statusOf : membre -> buy ; sans studio -> nostudio ; directeur -> buy"
"bonusNote : texte exact pour un membre, nil pour un directeur"
"preview : un modèle et une caméra pour chacun des 12 articles"
"added : \"1|\" -> \"2|ProMouse\" = { \"PCAdvanced\", \"ProMouse\" } ; état identique ou plus bas = {}"
```
- [ ] **Step 2:** Run → échec.
- [ ] **Step 3:** Cartes du matériel (stand et boutique du PC) : aperçu 3D à la place de l'icône, il tourne seulement sur la carte choisie ;
  note de bonus ; bouton « Voir au studio » sur un article possédé et après « Acheté ! ».
- [ ] **Step 4:** Dans le studio : une invite « Améliorer mon poste » par bureau du joueur (touche R, `AIC_Action = "Stand"`,
  `AIC_Menu = "hardware"`), et `ClickDetector` sur chaque hologramme, qui ouvre le même menu sur cet article (`AIC_Item`).
- [ ] **Step 5:** Achat : matérialisation de 1,2 s avec lumière et `UITheme.play("Success")`. Le dernier matériel vu est gardé en mémoire
  par joueur ; acheté ailleurs, l'animation part à la prochaine arrivée au studio, une seule fois.
- [ ] **Step 6:** Run `StandTests`, `InteriorTests`, `ShopTests` → 0 échec. En Play : hologramme → achat → animation ; Market → achat →
  « Voir au studio » → animation. Refaire au tactile simulé.
- [ ] **Step 7:** Commit « Shop et studio reliés dans les deux sens ».

### Task 8: Les 12 intérieurs, vérification complète, journal

**Files:** Modify `InteriorThemes.lua`, `InteriorDresser.lua` (réglages), `AI_CORE_CHANGELOG.md` ; Create `captures/interieurs/*.jpg`

- [ ] **Step 1:** En Play, visiter les 12 studios de jour et de nuit, une capture chacun. Pour chaque studio : reconnaissable sans lire son nom,
  textes lisibles, rien qui flotte ou se traverse. Corriger.
- [ ] **Step 2:** Mesurer triangles et images/s des 12 (ordinateur et iPhone simulé) ; aucun au-dessus de 60 000 triangles.
- [ ] **Step 3:** Deux joueurs (Studio, serveur + 2 clients) : bureau du membre, hologrammes invisibles pour l'autre, départ du directeur.
- [ ] **Step 4:** « Réduire les animations » : plus de rotation ni de flux.
- [ ] **Step 5:** Run `RunAll` → 0 échec, `InteriorTests` présent ; stylua, selene 0/0 ; luau-lsp sans nouvelle alerte.
- [ ] **Step 6:** Journal : fait, vérifié, **non vérifié** (vrai téléphone, vraie équipe, place publiée). Commit. Demander l'accord avant toute publication.
