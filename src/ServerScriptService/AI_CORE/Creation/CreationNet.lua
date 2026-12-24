--!nonstrict
--[[
	CreationNet — réseau de la création (RemoteEvent ReplicatedStorage.AI_CORE_Creation).

	Client -> serveur : FireServer(action, payload)
		"GetState"                               réponse "State"
		"Projects"                               réponse "Projects"
		"Create"   { id? | text? | surprise?, leave? }
		"Continue" { leave? }
		"Open"     { projectId, leave? }
		"Ready"                                  « j'ai lu » : ferme la carte du but
		"Edit"     { on }                        Modifier / Tester son jeu
		"Modify"   { order? | text? }            le robot ; sa phrase revient dans "Result"
	Serveur -> client : FireClient(kind, data)
		"State", "Projects", "Building" { origin }, "Built" { ok, text? }
		"Result" { action, ok, text?, code? }

	Sécurité : actions en liste blanche, types vérifiés, seau à jetons par joueur (6 jetons, +1/s).
	CreationNet.new({ creation, runtime, canUse?, clock? })
	:Handle(player, action, payload) -> (ok, texte?, code?, limité?)       :Init()
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local REMOTE_NAME = "AI_CORE_Creation"
local CAPACITY, REFILL = 6, 1

local CreationNet = {}
CreationNet.__index = CreationNet

local HANDLERS = {
	GetState = function(self, player)
		self._creation:_pushState(player.UserId)
		return true
	end,
	Projects = function(self, player)
		self._creation.push(player.UserId, "Projects", self._creation:Projects(player.UserId))
		return true
	end,
	Create = function(self, player, p)
		return self._creation:Create(player, p)
	end,
	Continue = function(self, player, p)
		return self._creation:Continue(player, p.leave == true)
	end,
	Open = function(self, player, p)
		return self._creation:Open(player, p.projectId, p.leave == true)
	end,
	Modify = function(self, player, p)
		return self._creation:Modify(player, p)
	end,
	Ready = function(self, player)
		self._runtime.Ready(player)
		return true
	end,
	Edit = function(self, player, p)
		if type(p.on) ~= "boolean" then
			return false, "Données invalides."
		end
		return self._runtime.SetEditing(player, p.on)
	end,
}
-- celles qui construisent : soumises à la liste blanche tant qu'elle est active
local BUILDS = { Create = true, Continue = true, Open = true, Modify = true }
-- sans réponse à attendre côté client
local SILENT = { GetState = true, Projects = true, Ready = true }

function CreationNet.new(deps)
	assert(deps and deps.creation and deps.runtime, "CreationNet.new : creation et runtime requis")
	return setmetatable({
		_creation = deps.creation,
		_runtime = deps.runtime,
		_canUse = deps.canUse,
		_clock = deps.clock or os.clock,
		_buckets = {},
	}, CreationNet)
end

function CreationNet:_allow(userId)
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

function CreationNet:Handle(player, action, payload)
	if not self:_allow(player.UserId) then
		return false, "Doucement ! Réessaie dans une seconde.", nil, true
	end
	local handler = type(action) == "string" and HANDLERS[action]
	if not handler then
		return false, "Action inconnue."
	end
	if payload ~= nil and type(payload) ~= "table" then
		return false, "Données invalides."
	end
	if BUILDS[action] and self._canUse and not self._canUse(player) then
		return false, "La création n'est pas encore ouverte à tous."
	end
	local ran, ok, text, code = pcall(handler, self, player, payload or {})
	if not ran then
		warn("[AI_CORE] CreationNet " .. action .. " : " .. tostring(ok))
		return false, "Erreur interne."
	end
	return ok, text, code
end

function CreationNet:Init()
	local remote = Instance.new("RemoteEvent")
	remote.Name = REMOTE_NAME
	self._creation.push = function(userId, kind, data)
		local player = Players:GetPlayerByUserId(userId)
		if player then
			remote:FireClient(player, kind, data)
		end
	end
	remote.OnServerEvent:Connect(function(player, action, payload)
		local ok, text, code = self:Handle(player, action, payload)
		if type(action) == "string" and HANDLERS[action] and not (ok and SILENT[action]) then
			remote:FireClient(player, "Result", { action = action, ok = ok == true, text = text, code = code })
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		self._buckets[player.UserId] = nil
	end)
	remote.Parent = ReplicatedStorage
end

return CreationNet
