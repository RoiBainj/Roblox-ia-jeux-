--!nonstrict
--[[
	AI_CORE — point d'entrée serveur. Assemble, initialise et expose le réseau.
	Ne contient aucune logique métier (voir Core et les moteurs).

	Installation et tests : voir docs/AI_CORE_README.md et docs/AI_CORE_TESTING.md.
]]

local Bootstrap = require(script.Bootstrap)
local RemoteManager = require(script.Networking.RemoteManager)
local Constants = require(game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared"):WaitForChild("Constants"))

local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared"):WaitForChild("Config"))
local StoreRules =
	require(game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared"):WaitForChild("StoreRules"))
local HubManager = require(script.World.HubManager)
local PetModels = require(script.World.PetModels)
local GearViewer = require(script.World.City.GearViewer)
local PCService = require(script.World.PC.PCService)
local PCNet = require(script.World.PC.PCNet)
local PlayerProfile = require(script.Economy.PlayerProfile)
local BloxHubService = require(script.Economy.BloxHubService)
local EconomyNet = require(script.Economy.EconomyNet)
local StudioRanking = require(script.Economy.StudioRanking)
local ProgressService = require(script.Economy.ProgressService)
local ProgressNet = require(script.Economy.ProgressNet)
local AdventureRuntime = require(script.Runtime.AdventureRuntime)
local ShopService = require(script.Economy.ShopService)
local StoreService = require(script.Store.StoreService)
local ArenaService = require(script.Store.ArenaService)
local StoreNet = require(script.Store.StoreNet)
local CreationService = require(script.Creation.CreationService)
local CreationNet = require(script.Creation.CreationNet)

-- Apparition différée : Players.CharacterAutoLoads est à false dans default.project.json. La ville
-- met plusieurs secondes à se construire (chargement des décors) ; un personnage apparu avant elle
-- tombait dans le vide et mourait. Appelée quand le sol et le HubSpawn existent.
local function openSpawns()
	local Players = game:GetService("Players")
	Players.CharacterAutoLoads = true -- arrivées suivantes et réapparitions : gérées par Roblox
	for _, player in ipairs(Players:GetPlayers()) do
		if not player.Character then
			task.spawn(player.LoadCharacterAsync, player)
		end
	end
end

-- Hub : place centrale + une base (studio + terrain) par joueur. Chaque jeu est construit dans
-- la base de son créateur.
local hub = Config.HubEnabled and HubManager.new({ config = Config, parent = workspace }) or nil

local built = Bootstrap.build({ hub = hub })
local core = built.core

local ok, errs = core:Initialize()
if not ok then
	for _, e in ipairs(errs) do
		warn(("[AI_CORE] Initialisation impossible : %s — %s"):format(tostring(e.code), tostring(e.message)))
	end
	openSpawns() -- sans ça, personne n'apparaîtrait
	return
end

-- Sans hub : sol de sécurité (avant la première génération le monde est vide et les joueurs
-- tomberaient dans le vide en boucle). Il est placé sous le sol généré (dessus à y = -0.5).
local Workspace = game:GetService("Workspace")
local remotes = RemoteManager.new({ config = built.config, errors = built.errors, core = core })
if hub then
	task.spawn(PetModels.load) -- compagnons IA, sans retarder la ville
	hub:Start()
	-- BloxHub : profils joueurs (DevBux, jeux publiés), simulation des visites, vraies visites
	local Players = game:GetService("Players")
	local shop
	local bloxhub = BloxHubService.new({
		profiles = PlayerProfile.new(),
		core = core,
		studios = hub.studios,
		strict = not game:GetService("RunService"):IsStudio(),
		-- bonus du PC : celui du studio du joueur (acheté par le directeur en Boutique)
		pcTierOf = function(userId)
			local index = hub.studios:RoleOf(userId)
			return (index and shop) and shop:PCTierOf(index) or 1
		end,
		bonusOf = function(userId)
			local index = hub.studios:RoleOf(userId)
			return (index and shop) and shop:BonusOf(index) or 0
		end,
	})
	shop = ShopService.new({
		bloxhub = bloxhub,
		studios = hub.studios,
		onHardware = function(index, tier, state)
			hub:ApplyStudioState(index, tier, state)
		end,
	})
	local pc = PCService.new({ studios = hub.studios, core = core })
	local viewer = GearViewer.new({
		studios = hub.studios,
		count = hub:GetStudioCount(),
		stand = function(player)
			pc:Stand(player)
		end,
	})
	EconomyNet.new({ bloxhub = bloxhub, shop = shop, viewer = viewer }):Init()
	-- Progression : chaque victoire confirmée par le runtime donne étoiles, XP et avance les quêtes
	local progress = ProgressService.new({ bloxhub = bloxhub })
	local progressNet = ProgressNet.new({ progress = progress })
	progressNet:Init()
	AdventureRuntime.onWin = function(player, run)
		local own = run.ownerUserId == player.UserId and core:MarkFinished(player.UserId, run.requestId)
		local summary = progress:Win(player, run)
		if summary then
			summary.own = own or nil -- son jeu se termine : l'écran de fin propose de le publier
		end
		progressNet:SendWin(player, summary)
	end
	-- Studio seulement : ServerStorage.AI_CORE_DebugGrant:Invoke(userId, devbux, visites) crédite
	-- un profil pour tester la Boutique en Play sans attendre des dizaines de ticks
	if game:GetService("RunService"):IsStudio() then
		local grant = Instance.new("BindableFunction")
		grant.Name = "AI_CORE_DebugGrant"
		grant.OnInvoke = function(userId, devbux, visits)
			local profile = bloxhub:GetProfile(userId)
			if not profile then
				return false
			end
			profile.devbux += tonumber(devbux) or 0
			profile.totalVisits += tonumber(visits) or 0
			bloxhub:Commit(userId)
			return true
		end
		grant.Parent = game:GetService("ServerStorage")
	end
	-- Boutique : l'Assistant IA n'utilise que les décors débloqués par le joueur
	core:SetProfileSource(function(userId)
		return bloxhub:GetProfile(userId)
	end)
	-- Store : catalogue commun à tous les serveurs, jeux joués dans des zones au large de la ville
	local arenas
	local store = StoreService.new({
		core = core,
		strict = not game:GetService("RunService"):IsStudio(),
		playing = function(key)
			return arenas and arenas:Playing(key) or 0
		end,
	})
	arenas = ArenaService.new({
		core = core,
		store = store,
		count = Config.StoreZoneCount,
		beforeJoin = function(player, position)
			pc:Stand(player) -- lancé depuis le PC : libère le siège
			pcall(player.RequestStreamAroundAsync, player, position, 3)
		end,
	})
	local function syncStore(player)
		local profile = bloxhub:GetProfile(player.UserId)
		if profile then
			store:SyncGames(player, profile.games)
			bloxhub:SettleStoreVisits(player.UserId, store:VisitsOf(player.UserId))
		end
	end
	bloxhub.published = function(player)
		task.spawn(syncStore, player)
	end
	store.visited = function(ownerUserId)
		bloxhub:SettleStoreVisits(ownerUserId, store:VisitsOf(ownerUserId))
	end
	StoreNet.new({ store = store, arenas = arenas }):Init()
	local catalogReady = false
	task.spawn(function()
		catalogReady = store:Refresh() or true
		while true do
			task.wait(math.max(30, Config.StoreRefreshSeconds))
			arenas:Sweep()
			store:Refresh()
			for _, player in ipairs(Players:GetPlayers()) do
				syncStore(player)
			end
		end
	end)
	hub.onPlay = function(player, ownerUserId)
		local joined, err = core:JoinGame(player, ownerUserId)
		if not joined and err then
			player:SetAttribute("AIC_Toast", tostring(err.message) .. "|" .. tostring(os.clock()))
		elseif joined and player.UserId ~= ownerUserId then
			bloxhub:RecordRealVisit(ownerUserId, player)
			local published = bloxhub:PublishedOnPlot(ownerUserId)
			if published then
				store:MarkPlayed(player, StoreRules.gameKey(ownerUserId, published)) -- peut noter le jeu
			end
		end
	end
	-- Créer, continuer, ouvrir : un appui, studio attribué d'office
	local creation = CreationService.new({
		core = core,
		studios = hub.studios,
		hub = hub,
		runtime = AdventureRuntime,
		bloxhub = bloxhub,
		save = built.deps.SaveManager,
		pc = pc,
	})
	CreationNet.new({
		creation = creation,
		runtime = AdventureRuntime,
		canUse = function(player)
			return remotes:CanUse(player)
		end,
	}):Init()
	creation.onRanking = function(ordered)
		local labels = hub.market and hub.market.leaderboard or {}
		for i, line in ipairs(StudioRanking.lines(ordered, #labels)) do
			labels[i].Text = line
		end
	end
	-- équipe, profils ou jeux changés : matériel visible recalculé, une fois par seconde au plus
	local syncing = false
	local function syncStudios()
		if syncing then
			return
		end
		syncing = true
		task.delay(1, function()
			syncing = false
			shop:Sync()
		end)
	end
	core.onPlotChanged = syncStudios
	-- solde, visites, studios : l'état de création suit, sans prendre la place des rappels déjà posés
	for _, source in ipairs({ bloxhub, hub.studios }) do
		local previous = source.changed
		source.changed = function(...)
			if previous then
				previous(...)
			end
			creation:Refresh()
			syncStudios()
		end
	end
	local function onJoin(player)
		task.spawn(function()
			if not bloxhub:OnJoin(player) then
				return -- parti pendant la lecture de son profil
			end
			task.spawn(creation.OnJoin, creation, player)
			progress:OnJoin(player)
			shop:ApplyHardware(player.UserId) -- PC du studio, si le joueur en est le directeur
			store:OnJoin(player)
			while not catalogReady do
				task.wait(0.5)
			end
			if player.Parent then
				syncStore(player)
			else
				store:OnLeave(player)
			end
		end)
	end
	for _, player in ipairs(Players:GetPlayers()) do
		onJoin(player)
	end
	Players.PlayerAdded:Connect(onJoin)
	Players.PlayerRemoving:Connect(function(player)
		creation:OnLeave(player)
		progress:OnLeave(player)
		bloxhub:OnLeave(player)
		store:OnLeave(player)
	end)
	game:BindToClose(function()
		bloxhub:SaveAll()
		store:SaveAll()
	end)
	task.spawn(function()
		local interval = math.max(5, tonumber(Config.EconomyTickSeconds) or 60)
		while true do
			task.wait(interval)
			bloxhub:TickAll(interval / 60)
		end
	end)
	-- PC DevOS : s'asseoir au poste de son studio, tester son jeu, revenir au PC
	PCNet.new({ pc = pc }):Init()
elseif not Workspace:FindFirstChild("AI_CORE_Lobby") then
	local lobby = Instance.new("Part")
	lobby.Name = "AI_CORE_Lobby"
	lobby.Anchored = true
	lobby.Size = Vector3.new(200, 1, 200)
	lobby.Position = Vector3.new(0, -1, 0)
	lobby.Color = Color3.fromRGB(120, 120, 130)
	lobby.Material = Enum.Material.Concrete
	lobby.Parent = Workspace
end

remotes:Init()
openSpawns()
print(("[AI_CORE] Prêt (version %s)."):format(Constants.ENGINE_VERSION))

if built.config.RunTestsOnStart and game:GetService("RunService"):IsStudio() then
	task.spawn(function()
		local runner = require(script.Tests.RunAll)
		runner.run()
	end)
end
