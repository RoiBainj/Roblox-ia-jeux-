--!nonstrict
--[[
	StoreNet — réseau du store (RemoteFunction ReplicatedStorage.AI_CORE_Store).

	Client : InvokeServer(action, payload) -> (true, données?) | (false, message)
		"Home" · "Following" · "Search" { text?, theme? } · "Game" { id } · "Creator" { userId }
		"Play" { id } · "Vote" { id, value } · "Review" { id, text } · "Report" { id, author }
		"Follow" { userId, on }
	Vote, Review et Report renvoient la page du jeu à jour ; Follow, celle du créateur.
	Actions en liste blanche, types vérifiés, 10 demandes d'affilée puis 2 par seconde.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Rules = require(ReplicatedStorage:WaitForChild("AI_CORE_Shared"):WaitForChild("StoreRules"))

local CAPACITY, REFILL = 10, 2

local StoreNet = {}
StoreNet.__index = StoreNet

local function isKey(v)
	return type(v) == "string" and #v <= 46 and v:match("^%-?%d+_%w+$") ~= nil
end
local function isUser(v)
	return type(v) == "number" and v % 1 == 0 and math.abs(v) < 2 ^ 53
end

-- réponse d'une lecture : (données) ou (nil, raison)
local function answer(data, why)
	if data == nil then
		return false, why
	end
	return true, data
end

local function thenGame(self, player, id, ok, why)
	if not ok then
		return false, why
	end
	return answer(self._store:Game(player, id))
end

local HANDLERS = {
	Home = function(self, player)
		return true, self._store:Home(player)
	end,
	Following = function(self, player)
		return true, self._store:Following(player)
	end,
	Search = function(self, player, p)
		local text = p.text == nil and "" or p.text
		if type(text) ~= "string" or #text > 100 or not utf8.len(text) then
			return false, "Recherche invalide."
		end
		if p.theme ~= nil and not Rules.isTheme(p.theme) then
			return false, "Décor inconnu."
		end
		return true, self._store:Search(player, text, p.theme)
	end,
	Game = function(self, player, p)
		if not isKey(p.id) then
			return false, "Jeu invalide."
		end
		return answer(self._store:Game(player, p.id))
	end,
	Creator = function(self, player, p)
		if not isUser(p.userId) then
			return false, "Créateur invalide."
		end
		return answer(self._store:Creator(player, p.userId))
	end,
	Play = function(self, player, p)
		if not isKey(p.id) then
			return false, "Jeu invalide."
		end
		return self._arenas:Play(player, p.id)
	end,
	Vote = function(self, player, p)
		if not isKey(p.id) then
			return false, "Jeu invalide."
		end
		return thenGame(self, player, p.id, self._store:Vote(player, p.id, p.value))
	end,
	Review = function(self, player, p)
		if not isKey(p.id) or type(p.text) ~= "string" or #p.text > 1000 then
			return false, "Avis invalide."
		end
		return thenGame(self, player, p.id, self._store:Review(player, p.id, p.text))
	end,
	Report = function(self, player, p)
		if not isKey(p.id) or not isUser(p.author) then
			return false, "Signalement invalide."
		end
		return thenGame(self, player, p.id, self._store:Report(player, p.id, p.author))
	end,
	Follow = function(self, player, p)
		if not isUser(p.userId) or type(p.on) ~= "boolean" then
			return false, "Créateur invalide."
		end
		local ok, why = self._store:Follow(player, p.userId, p.on)
		if not ok then
			return false, why
		end
		return answer(self._store:Creator(player, p.userId))
	end,
}

function StoreNet.new(deps)
	assert(deps and deps.store and deps.arenas, "StoreNet.new : store et arenas requis")
	return setmetatable({
		_store = deps.store,
		_arenas = deps.arenas,
		_clock = deps.clock or os.clock,
		_buckets = {},
	}, StoreNet)
end

function StoreNet:_allow(userId)
	local now = self._clock()
	local b = self._buckets[userId] or { tokens = CAPACITY, at = now }
	b.tokens = math.min(CAPACITY, b.tokens + (now - b.at) * REFILL)
	b.at = now
	self._buckets[userId] = b
	if b.tokens < 1 then
		return false
	end
	b.tokens -= 1
	return true
end

function StoreNet:Handle(player, action, payload)
	if not self:_allow(player.UserId) then
		return false, "Doucement ! Réessaie dans une seconde."
	end
	local handler = type(action) == "string" and HANDLERS[action]
	if not handler then
		return false, "Action inconnue."
	end
	if payload ~= nil and type(payload) ~= "table" then
		return false, "Données invalides."
	end
	local ran, ok, result = pcall(handler, self, player, payload or {})
	if not ran then
		warn("[AI_CORE] StoreNet " .. action .. " : " .. tostring(ok))
		return false, "Erreur interne."
	end
	return ok, result
end

function StoreNet:Init()
	local remote = Instance.new("RemoteFunction")
	remote.Name = "AI_CORE_Store"
	remote.OnServerInvoke = function(player, action, payload)
		return self:Handle(player, action, payload)
	end
	remote.Parent = ReplicatedStorage
	Players.PlayerRemoving:Connect(function(player)
		self._buckets[player.UserId] = nil
	end)
end

return StoreNet
