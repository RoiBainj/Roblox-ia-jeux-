--!nonstrict
--[[
	CityNet — réseau de Developer City (RemoteEvent ReplicatedStorage.AI_CORE_City).

	Client -> serveur : FireServer(action, payload)
		"GetState"                            -> renvoie l'état des studios
		"Claim"         { index }             fonder un studio libre
		"Leave"                               quitter son studio (le directeur le libère)
		"Invite"        { userId }            directeur : inviter un joueur
		"RespondInvite" { accept }            répondre à son invitation
		"RequestJoin"   { index }             demander à rejoindre un studio
		"AnswerRequest" { userId, accept }    directeur : accepter / refuser une demande
		"Kick"          { userId }            directeur : exclure un membre
		"Rename"        { name }              directeur : renommer (filtré par TextService)
	Serveur -> client : FireClient("State", snapshot) ; FireClient("Result", action, ok, message)

	Sécurité : actions en liste blanche, types et tailles vérifiés, seau à jetons par joueur
	(6 jetons, +1/s). Toutes les décisions sont prises par StudioService.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local REMOTE_NAME = "AI_CORE_City"

local CityNet = {}
CityNet.__index = CityNet

local function num(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge and v == math.floor(v)
end

local HANDLERS = {
	GetState = function()
		return true
	end,
	Claim = function(studios, player, p)
		if not num(p.index) then
			return false, "Studio invalide."
		end
		return studios:Claim(player, p.index)
	end,
	Leave = function(studios, player)
		return studios:Leave(player)
	end,
	Invite = function(studios, player, p)
		if not num(p.userId) then
			return false, "Joueur invalide."
		end
		return studios:Invite(player, p.userId)
	end,
	RespondInvite = function(studios, player, p)
		return studios:RespondInvite(player, p.accept == true)
	end,
	RequestJoin = function(studios, player, p)
		if not num(p.index) then
			return false, "Studio invalide."
		end
		return studios:RequestJoin(player, p.index)
	end,
	AnswerRequest = function(studios, player, p)
		if not num(p.userId) then
			return false, "Joueur invalide."
		end
		return studios:AnswerRequest(player, p.userId, p.accept == true)
	end,
	Kick = function(studios, player, p)
		if not num(p.userId) then
			return false, "Joueur invalide."
		end
		return studios:Kick(player, p.userId)
	end,
	Rename = function(studios, player, p)
		if type(p.name) ~= "string" or #p.name > 100 then
			return false, "Nom invalide."
		end
		return studios:Rename(player, p.name)
	end,
}

function CityNet.new(deps)
	assert(deps and deps.studios, "CityNet.new: studios requis")
	return setmetatable({
		_studios = deps.studios,
		_clock = deps.clock or os.clock,
		_buckets = {},
		_limitedNotice = {}, -- [userId] = moment du dernier avis « trop de demandes »
		_connections = {},
		remote = nil,
	}, CityNet)
end

function CityNet:_allow(userId)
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

-- Traite une demande (utilisé par le RemoteEvent et par les tests).
-- 3e valeur renvoyée : true quand la demande a été bloquée par la limitation de fréquence.
function CityNet:Handle(player, action, payload)
	-- la limitation passe AVANT toute validation : une demande invalide coûte aussi un jeton,
	-- sinon un client peut envoyer des actions bidon en boucle sans jamais être freiné
	if not self:_allow(player.UserId) then
		return false, "Trop de demandes : patiente une seconde.", true
	end
	if type(action) ~= "string" or not HANDLERS[action] then
		return false, "Action inconnue."
	end
	if payload ~= nil and type(payload) ~= "table" then
		return false, "Données invalides."
	end
	local ok, a, b = pcall(HANDLERS[action], self._studios, player, payload or {})
	if not ok then
		warn("[AI_CORE] CityNet " .. action .. " : " .. tostring(a))
		return false, "Erreur interne."
	end
	return a, b
end

function CityNet:SendState(player)
	if self.remote then
		self.remote:FireClient(player, "State", self._studios:Snapshot(player.UserId))
	end
end

function CityNet:Broadcast()
	for _, player in ipairs(Players:GetPlayers()) do
		self:SendState(player)
	end
end

function CityNet:Init()
	local remote = ReplicatedStorage:FindFirstChild(REMOTE_NAME)
	if not remote then
		remote = Instance.new("RemoteEvent")
		remote.Name = REMOTE_NAME
		remote.Parent = ReplicatedStorage
	end
	self.remote = remote
	self._studios.changed = function()
		self:Broadcast()
	end
	table.insert(
		self._connections,
		remote.OnServerEvent:Connect(function(player, action, payload)
			local ok, msg, limited = self:Handle(player, action, payload)
			if limited then
				-- bloqué : on ne recalcule ni ne renvoie l'état (sinon chaque envoi coûte un
				-- instantané complet au serveur). Un seul avis par fenêtre, pour l'interface.
				local now = self._clock()
				if not self._limitedNotice[player.UserId] or now - self._limitedNotice[player.UserId] > 2 then
					self._limitedNotice[player.UserId] = now
					remote:FireClient(player, "Result", tostring(action), false, msg)
				end
				return
			end
			if type(action) ~= "string" or not HANDLERS[action] then
				return -- action inconnue : rien à renvoyer
			end
			if action ~= "GetState" then
				remote:FireClient(player, "Result", action, ok == true, type(msg) == "string" and msg or nil)
			end
			self:SendState(player)
		end)
	)
	table.insert(
		self._connections,
		Players.PlayerAdded:Connect(function(player)
			self:Broadcast()
			task.delay(2, function()
				if player.Parent then
					self:SendState(player)
				end
			end)
		end)
	)
	table.insert(
		self._connections,
		Players.PlayerRemoving:Connect(function(player)
			self._studios:OnPlayerRemoving(player)
			self._buckets[player.UserId] = nil
			self._limitedNotice[player.UserId] = nil
			task.defer(function()
				self:Broadcast()
			end)
		end)
	)
end

function CityNet:Destroy()
	for _, c in ipairs(self._connections) do
		c:Disconnect()
	end
	table.clear(self._connections)
end

return CityNet
