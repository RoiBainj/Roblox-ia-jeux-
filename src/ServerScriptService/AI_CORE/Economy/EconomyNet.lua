--!nonstrict
--[[
	EconomyNet — réseau de BloxHub et des DevBux (RemoteEvent ReplicatedStorage.AI_CORE_Economy).

	Client -> serveur : FireServer(action, payload)
		"GetState"                                   renvoie l'état (solde, niveau, jeux)
		"Publish"   { name, icon, description?, projectId? }  publier le jeu du terrain (celui-là seulement)
		"Update"    { gameId }                       remplacer un jeu publié par le dernier jeu généré
		"SetOnPlot" { gameId }                       directeur : mettre ce jeu sur le terrain
		"Buy"       { itemId }                       stands et Boutique : décor, modèle IA ou matériel
		"Equip"     { itemId }                       équiper un modèle IA déjà acheté
		"ViewGear"  { itemId }                       « Voir au studio » : aller devant cet article
		"BuyAd"     { gameId, adId }                 Boutique : campagne de pub pour un de ses jeux
	Serveur -> client : FireClient("State", snapshot) après chaque changement (et chaque tick) ;
	                    FireClient("Result", action, ok, message)

	Sécurité : actions en liste blanche, types et tailles vérifiés, seau à jetons par joueur
	(6 jetons, +1/s). Toutes les décisions (filtrage, brouillon, propriétaire) : BloxHubService.

	EconomyNet.new({ bloxhub, shop?, viewer?, clock? }) ; :Handle(player, action, payload) -> (ok, message?, limité?)
	L'état envoyé contient aussi le catalogue de la Boutique (snapshot.shop) quand shop est fourni.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Rules = require(ReplicatedStorage:WaitForChild("AI_CORE_Shared"):WaitForChild("BloxHubRules"))

local REMOTE_NAME = "AI_CORE_Economy"

local EconomyNet = {}
EconomyNet.__index = EconomyNet

local function text(v, maxChars)
	if type(v) ~= "string" then
		return false
	end
	local len = utf8.len(v)
	return len ~= nil and len <= maxChars
end

local function gameId(v)
	return type(v) == "string" and #v > 0 and #v <= 64
end

local HANDLERS = {
	GetState = function()
		return true
	end,
	Buy = function(_, player, p, shop)
		if not shop then
			return false, "Boutique indisponible."
		end
		if not gameId(p.itemId) then
			return false, "Article invalide."
		end
		return shop:Buy(player, p.itemId)
	end,
	Equip = function(_, player, p, shop)
		if not shop then
			return false, "Boutique indisponible."
		end
		if not gameId(p.itemId) then
			return false, "Modèle invalide."
		end
		return shop:Equip(player, p.itemId)
	end,
	ViewGear = function(_, player, p, _, viewer)
		if not viewer then
			return false, "Indisponible."
		end
		if not gameId(p.itemId) then
			return false, "Article invalide."
		end
		return viewer:View(player, p.itemId)
	end,
	BuyAd = function(_, player, p, shop)
		if not shop then
			return false, "Boutique indisponible."
		end
		if not gameId(p.gameId) or not gameId(p.adId) then
			return false, "Campagne invalide."
		end
		return shop:BuyAd(player, p.gameId, p.adId)
	end,
	Publish = function(hub, player, p)
		if not text(p.name, Rules.NAME_MAX) then
			return false, ("Nom invalide (%d caractères au plus)."):format(Rules.NAME_MAX)
		end
		if not text(p.icon, 64) then
			return false, "Icône invalide."
		end
		if p.description ~= nil and not text(p.description, Rules.DESCRIPTION_MAX) then
			return false, ("Description trop longue (%d caractères au plus)."):format(Rules.DESCRIPTION_MAX)
		end
		return hub:Publish(
			player,
			{ name = p.name, icon = p.icon, description = p.description, projectId = p.projectId }
		)
	end,
	Update = function(hub, player, p)
		if not gameId(p.gameId) then
			return false, "Jeu invalide."
		end
		return hub:Update(player, p.gameId)
	end,
	SetOnPlot = function(hub, player, p)
		if not gameId(p.gameId) then
			return false, "Jeu invalide."
		end
		return hub:SetOnPlot(player, p.gameId)
	end,
}

function EconomyNet.new(deps)
	assert(deps and deps.bloxhub, "EconomyNet.new : bloxhub requis")
	return setmetatable({
		_hub = deps.bloxhub,
		_shop = deps.shop,
		_viewer = deps.viewer,
		_clock = deps.clock or os.clock,
		_buckets = {},
		_limitedNotice = {},
		_connections = {},
		remote = nil,
	}, EconomyNet)
end

function EconomyNet:_allow(userId)
	local now = self._clock()
	local b = self._buckets[userId] or { tokens = 6, at = now }
	b.tokens = math.min(6, b.tokens + (now - b.at) * 1)
	b.at = now
	self._buckets[userId] = b
	if b.tokens < 1 then
		return false
	end
	b.tokens -= 1
	return true
end

-- Traite une demande (RemoteEvent et tests). 3e valeur : true si bloquée par la limitation.
function EconomyNet:Handle(player, action, payload)
	-- la limitation passe avant toute validation : une demande invalide coûte aussi un jeton
	if not self:_allow(player.UserId) then
		return false, "Trop de demandes : patiente une seconde.", true
	end
	if type(action) ~= "string" or not HANDLERS[action] then
		return false, "Action inconnue."
	end
	if payload ~= nil and type(payload) ~= "table" then
		return false, "Données invalides."
	end
	local ok, a, b = pcall(HANDLERS[action], self._hub, player, payload or {}, self._shop, self._viewer)
	if not ok then
		warn("[AI_CORE] EconomyNet " .. action .. " : " .. tostring(a))
		return false, "Erreur interne."
	end
	return a, b
end

function EconomyNet:SendState(player)
	if self.remote and player.Parent then
		local snapshot = self._hub:Snapshot(player.UserId)
		if snapshot then
			snapshot.shop = self._shop and self._shop:Catalog(player.UserId) or nil
			self.remote:FireClient(player, "State", snapshot)
		end
	end
end

function EconomyNet:Init()
	local remote = ReplicatedStorage:FindFirstChild(REMOTE_NAME)
	if not remote then
		remote = Instance.new("RemoteEvent")
		remote.Name = REMOTE_NAME
		remote.Parent = ReplicatedStorage
	end
	self.remote = remote
	-- chaque changement côté serveur (tick, visite réelle, achat...) renvoie l'état au joueur
	self._hub.changed = function(userId)
		local player = Players:GetPlayerByUserId(userId)
		if player then
			self:SendState(player)
		end
	end
	table.insert(
		self._connections,
		remote.OnServerEvent:Connect(function(player, action, payload)
			local ok, msg, limited = self:Handle(player, action, payload)
			if limited then
				local now = self._clock()
				if not self._limitedNotice[player.UserId] or now - self._limitedNotice[player.UserId] > 2 then
					self._limitedNotice[player.UserId] = now
					remote:FireClient(player, "Result", tostring(action), false, msg)
				end
				return
			end
			if type(action) ~= "string" or not HANDLERS[action] then
				return
			end
			if action ~= "GetState" then
				remote:FireClient(player, "Result", action, ok == true, type(msg) == "string" and msg or nil)
			end
			self:SendState(player)
		end)
	)
	table.insert(
		self._connections,
		Players.PlayerRemoving:Connect(function(player)
			self._buckets[player.UserId] = nil
			self._limitedNotice[player.UserId] = nil
		end)
	)
end

function EconomyNet:Destroy()
	for _, c in ipairs(self._connections) do
		c:Disconnect()
	end
	table.clear(self._connections)
end

return EconomyNet
