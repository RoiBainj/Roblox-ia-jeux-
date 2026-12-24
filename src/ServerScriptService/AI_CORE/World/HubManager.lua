--!nonstrict
--[[
	HubManager — Developer City : la ville circulaire et les 12 studios des joueurs.

	La construction est déléguée aux modules de World/City :
		CityLayout       géométrie pure (rayons, angles de 30°, zones de jeux)
		PlatformBuilder  île, routes, allées, parcs, éclairage, zones de jeux (étape 1)
		StudioBuilder    un studio complet par base (étape 2)
		MarketBuilder    AI CORE MARKET central et ses départements (étapes 3-4)
		TransportService transport rapide entre les secteurs
		Attractions      tremplins, bornes du spectacle et de la visite aérienne
		NeoMeshes        maillages « Lotus » (tour, pétales, arbres, enveloppes…)
		Landscape        terrain : plage, lagon, pelouses (écrit au démarrage)
	HubManager garde l'état des bases (propriétaires, panneaux) et l'API utilisée par le Core.

	Chaque base (Base_<n>) a :
	  - un studio sur 2 niveaux : poste principal « Desk » + 6 postes de travail (invites
	    « OpenStudio », actives seulement pour le propriétaire, réglage client) ;
	  - une enseigne lumineuse, un totem au bord de la route, un panneau de statistiques ;
	  - une scène de présentation avec la dalle « Jouer » (n'importe quel joueur rejoint le jeu) ;
	  - un espace personnalisable et un quai de transport ;
	  - une zone de jeux (HubPlotSize x HubPlotSize, alignée sur les axes) où le jeu est construit.
	Une base est attribuée à l'arrivée du joueur (la première libre) et libérée à son départ.
	Le hub ne crée aucun script : les invites déclenchent des callbacks serveur.

	API :
		HubManager.new({ config, parent? })
		:Build()                       -> dossier du hub (idempotent)
		:Assign(player) -> index?      :Release(player)
		:GetBaseIndex(userId) -> index?
		:GetPlotOrigin(userId) -> ({ x, y, z, base }) | (nil, message)
		:GetReturnCFrame(userId) -> CFrame   (devant son studio, ou l'esplanade du Market)
		:GetStudioName(index) -> string
		:ApplyStudioState(index, pcTier, state) matériel, jeu et trophées en attributs (ShopService:Sync)
		:SetStudioStats(index, { games?, published?, players?, level? })
		:Start() / :Destroy()          (Start relie Players, les invites « Jouer » et le transport)
		hub.onPlay = function(player, ownerUserId) end   (branché par init.server)
		hub.onRelease = function(userId) end             studio rendu : le Core vide son terrain
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local City = script.Parent.City
local Layout = require(City.CityLayout)
local PlatformBuilder = require(City.PlatformBuilder)
local StudioBuilder = require(City.StudioBuilder)
local MarketBuilder = require(City.MarketBuilder)
local TransportService = require(City.TransportService)
local CityAtmosphere = require(City.CityAtmosphere)
local StudioService = require(City.StudioService)
local CityNet = require(City.CityNet)
local DoorService = require(City.DoorService)
local ElevatorService = require(City.ElevatorService)
local NeoMeshes = require(City.NeoMeshes)
local NeoMeshData = require(City.NeoMeshData)
local Landscape = require(City.Landscape)
local Attractions = require(City.Attractions)

-- décors que les clients clonent eux-mêmes (AI_CORE_CityLife, AI_CORE_Mirror)
local CLIENT_KINDS = {
	"TrainCar",
	"TrainNose",
	"HoverCar",
	"Drone",
	"Whale",
	"Bird",
	"SkyCluster",
	"Ridge",
	"Lily",
	"NeoTowerMirror",
	"TreeSpire", -- plantes des studios
	"Flowers",
}
-- et ceux de l'intérieur des studios (AI_CORE_StudioInterior) : matériel, mobilier, coque, pièces centrales
for kind in pairs(NeoMeshData) do
	for _, prefix in ipairs({ "Gear", "Studio", "Room", "Heart", "Server", "Core" }) do
		if string.sub(kind, 1, #prefix) == prefix then
			table.insert(CLIENT_KINDS, kind)
		end
	end
end

local HubManager = {}
HubManager.__index = HubManager

function HubManager.new(deps)
	assert(type(deps) == "table" and deps.config, "HubManager.new: config requise")
	local count = deps.config.HubBaseCount
	assert(
		type(count) == "number" and count >= 1 and count <= Layout.MAX_STUDIOS,
		"HubManager.new: HubBaseCount doit être entre 1 et 12"
	)
	return setmetatable({
		_config = deps.config,
		_parent = deps.parent or workspace,
		_owners = {}, -- [index] = userId
		_names = {}, -- [index] = nom affiché du propriétaire
		_stats = {}, -- [index] = { games, published, players, level }
		_customNames = {}, -- [index] = nom choisi par le directeur (filtré par TextService)
		_memberNames = {}, -- [index] = { noms affichés des membres }
		_bases = {}, -- [index] = handles de StudioBuilder
		_connections = {},
		_folder = nil,
		_transport = nil,
		market = nil,
		onPlay = nil,
		onRelease = nil,
	}, HubManager)
end

function HubManager:Init()
	return true
end

function HubManager:GetStudioName(index)
	return self._customNames[index] or Layout.studioName(index)
end

function HubManager:GetStudioCount()
	return self._config.HubBaseCount
end

function HubManager:GetOwner(index)
	return self._owners[index]
end

function HubManager:GetOwnerName(index)
	return self._names[index]
end

-- Nom choisi par le directeur (déjà filtré) : enseigne, totem, portique de la zone, quai du Market.
function HubManager:SetStudioName(index, name)
	self._customNames[index] = name
	self:_setSign(index)
end

function HubManager:SetMembers(index, names)
	self._memberNames[index] = names
	self:_setSign(index)
end

function HubManager:_setSign(index)
	local base = self._bases[index]
	if not base then
		return
	end
	local owner = self._owners[index]
	local studio = self:GetStudioName(index)
	local ownerName = owner and tostring(self._names[index]) or nil
	local stats = self._stats[index] or { games = 0, published = 0, players = 0, level = 1 }
	base.label.Text = studio
	base.pylonLabel.Text = owner and (studio .. "\n\nStudio de\n" .. ownerName) or (studio .. "\n\nPLACE\nLIBRE")
	local lines = base.stats.lines
	lines[1].Text = owner and ("Directeur : " .. ownerName) or ("Base %d — place libre"):format(index)
	local members = self._memberNames[index] or {}
	local size = (owner and 1 or 0) + #members
	lines[2].Text = ("Équipe : %d / %d"):format(size, self._config.StudioMaxMembers or 4)
	lines[3].Text = ("Niveau du studio : %d"):format(stats.level)
	lines[4].Text = ("Jeux créés : %d"):format(stats.games)
	lines[5].Text = ("Jeux publiés : %d"):format(stats.published)
	base.model:SetAttribute("AIC_StudioName", studio)
	local gate = base.model:FindFirstChild("PlotDecor") and base.model.PlotDecor:FindFirstChild("GateBeam")
	if gate then
		for _, gui in ipairs(gate:GetChildren()) do
			if gui:IsA("SurfaceGui") and gui:FindFirstChild("Text") then
				gui.Text.Text = "ZONE DE JEUX · " .. studio
			end
		end
	end
	local padSign = self.market and self.market.hubSigns and self.market.hubSigns[index]
	if padSign then
		padSign.Text = studio
	end
	local padPrompt = self.market and self.market.hubPads and self.market.hubPads[index]
	if padPrompt and padPrompt:FindFirstChild("TransitPrompt") then
		padPrompt.TransitPrompt.ActionText = "Aller à " .. studio
	end
	local show = base.showcase.lines
	if owner then
		show[1].Text = "Jeu en cours de " .. ownerName
		show[2].Text = stats.games > 0 and "Monte sur la dalle verte pour jouer." or "Aucun jeu créé pour l'instant."
		show[3].Text = "Construit dans la zone de jeux du studio."
	else
		show[1].Text = "Studio disponible"
		show[2].Text = "Une place est libre dans cette base."
		show[3].Text = ""
	end
	for _, prompt in ipairs(base.studioPrompts) do
		prompt:SetAttribute("AIC_Owner", owner or 0)
	end
	base.playPrompt.ObjectText = owner and ("Jeu de " .. ownerName) or "Base libre"
	base.playPrompt.Enabled = owner ~= nil
end

function HubManager:SetStudioStats(index, patch)
	local stats = self._stats[index] or { games = 0, published = 0, players = 0, level = 1 }
	for k, v in pairs(patch or {}) do
		if stats[k] ~= nil and type(v) == "number" then
			stats[k] = v
		end
	end
	self._stats[index] = stats
	self:_setSign(index)
end

-- L'état calculé par ShopService devient des attributs : chaque client habille le studio avec.
function HubManager:ApplyStudioState(index, pcTier, state)
	local base = self._bases[index]
	if not base then
		return
	end
	local game, trophies = state.game or {}, state.trophies or {}
	base.model:SetAttribute("AIC_PCTier", pcTier)
	base.model:SetAttribute("AIC_RoomGear", state.room)
	base.model:SetAttribute("AIC_GameName", game.name)
	base.model:SetAttribute("AIC_GameTheme", game.theme)
	base.model:SetAttribute("AIC_GameVisits", game.visits)
	base.model:SetAttribute("AIC_StudioPublished", trophies.published)
	base.model:SetAttribute("AIC_StudioVisits", trophies.visits)
	base.model:SetAttribute("AIC_StudioLevel", trophies.level)
	for _, desk in ipairs(base.model:GetChildren()) do
		local info = state.desks[desk:GetAttribute("AIC_DeskIndex")]
		if info then
			desk:SetAttribute("AIC_DeskUser", info.userId)
			desk:SetAttribute("AIC_DeskName", info.name)
			desk:SetAttribute("AIC_Gear", info.gear)
		end
	end
	local stats = self._stats[index]
	local published, level = trophies.published or 0, trophies.level or 1
	if stats.published ~= published or stats.level ~= level then
		self:SetStudioStats(index, { published = published, level = level })
	end
end

function HubManager:Build()
	if self._folder and self._folder.Parent then
		return self._folder
	end
	NeoMeshes.preload()
	local folder = Instance.new("Folder")
	folder.Name = "AI_CORE_Hub"
	local count = self._config.HubBaseCount

	PlatformBuilder.build(folder, count)
	self.market = MarketBuilder.build(folder, count)
	for index = 1, count do
		local handles = StudioBuilder.build(folder, index, count)
		PlatformBuilder.buildPlot(handles.model, index, count, self._config.HubPlotSize)
		self._bases[index] = handles
		self._stats[index] = self._stats[index] or { games = 0, published = 0, players = 0, level = 1 }
		self:_setSign(index)
	end

	Attractions.build(folder)

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "HubSpawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(12, 1, 12)
	spawn.CFrame = CFrame.lookAt(Layout.SPAWN_POSITION, Vector3.new(0, 0, 0))
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Transparency = 1 -- le dessin au sol est posé par Attractions
	spawn.CanCollide = false
	spawn.CastShadow = false
	spawn.Parent = folder

	-- parenté en dernier : une seule réplication du monde entier
	folder.Parent = self._parent
	self._folder = folder
	return folder
end

function HubManager:GetBaseIndex(userId)
	for index, owner in pairs(self._owners) do
		if owner == userId then
			return index
		end
	end
	return nil
end

-- Attribue une base : la première libre, ou `wanted` si elle est libre.
function HubManager:Assign(player, wanted)
	local existing = self:GetBaseIndex(player.UserId)
	if existing then
		return existing
	end
	for index = 1, self._config.HubBaseCount do
		if self._owners[index] == nil and (wanted == nil or wanted == index) then
			self._owners[index] = player.UserId
			self._names[index] = player.DisplayName or player.Name or ("Joueur " .. player.UserId)
			self:_setSign(index)
			if typeof(player) == "Instance" then
				player:SetAttribute("AIC_Base", index)
			end
			return index
		end
	end
	return nil
end

function HubManager:Release(player)
	local index = self:GetBaseIndex(player.UserId)
	if index then
		self._owners[index] = nil
		self._names[index] = nil
		self._customNames[index] = nil
		self._memberNames[index] = nil
		self:_setSign(index)
		if typeof(player) == "Instance" then
			player:SetAttribute("AIC_Base", nil)
		end
		if self.onRelease then
			self.onRelease(player.UserId)
		end
	end
end

function HubManager:GetPlotOrigin(userId)
	local index = self:GetBaseIndex(userId)
	if not index then
		return nil, ("Tu n'as pas de base : les %d bases sont occupées."):format(self._config.HubBaseCount)
	end
	local c = Layout.plotCenter(index, self._config.HubBaseCount)
	return { x = c.X, y = 0, z = c.Z, base = index }
end

function HubManager:GetReturnCFrame(userId)
	local index = userId and self:GetBaseIndex(userId)
	if not index then
		return CFrame.lookAt(Layout.SPAWN_POSITION + Vector3.new(0, 4, 0), Vector3.new(0, 4, 0))
	end
	return Layout.studioArrival(index, self._config.HubBaseCount)
end

-- Branche les joueurs (attribution / libération / arrivée devant son studio) et les invites « Jouer ».
function HubManager:Start()
	self:Build()
	CityAtmosphere.apply()
	-- gabarits des éléments animés par chaque client (tramway, voitures, baleine, horizon…)
	NeoMeshes.export(ReplicatedStorage, CLIENT_KINDS)
	task.spawn(function()
		local ok, err = pcall(Landscape.apply, self._folder)
		if not ok then
			warn("[HubManager] terrain non écrit : " .. tostring(err))
		end
	end)
	table.insert(self._connections, Attractions.start(self._folder))
	-- entreprises (fonder / rejoindre / inviter), réseau, portes, ascenseurs, transport
	self.studios = StudioService.new({ hub = self, maxMembers = self._config.StudioMaxMembers })
	self._net = CityNet.new({ studios = self.studios })
	self._net:Init() -- gère aussi le départ des joueurs (studio libéré, membres prévenus)
	self._doors = DoorService.new({ studios = self.studios })
	self._doors:Bind(self._folder)
	self._doors:Start()
	self._elevators = ElevatorService.new()
	self._elevators:Bind(self._folder)
	self._transport = TransportService.new({ count = self._config.HubBaseCount })
	self._transport:Bind(self._folder)

	-- HubAutoAssign (ancien comportement) : une base attribuée d'office à l'arrivée. Par défaut,
	-- le joueur arrive sur l'esplanade et fonde ou rejoint un studio depuis le panneau Studios.
	if self._config.HubAutoAssign then
		local function onPlayer(player)
			local index
			for i = 1, self._config.HubBaseCount do
				if not self._owners[i] and self.studios:Claim(player, i) then
					index = i
					break
				end
			end
			if index and player.Character then
				player.Character:PivotTo(self:GetReturnCFrame(player.UserId))
			end
		end
		for _, player in ipairs(Players:GetPlayers()) do
			onPlayer(player)
		end
		table.insert(self._connections, Players.PlayerAdded:Connect(onPlayer))
	end

	for index, base in pairs(self._bases) do
		table.insert(
			self._connections,
			base.playPrompt.Triggered:Connect(function(player)
				local owner = self._owners[index]
				if owner and self.onPlay then
					self.onPlay(player, owner)
				end
			end)
		)
	end
end

function HubManager:Destroy()
	for _, c in ipairs(self._connections) do
		c:Disconnect()
	end
	table.clear(self._connections)
	for _, key in ipairs({ "_transport", "_doors", "_elevators", "_net" }) do
		if self[key] then
			self[key]:Destroy()
			self[key] = nil
		end
	end
	if self._folder then
		self._folder:Destroy()
		self._folder = nil
	end
end

return HubManager
