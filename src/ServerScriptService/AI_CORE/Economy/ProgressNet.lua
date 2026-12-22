--!nonstrict
--[[
	ProgressNet — réseau de la progression (RemoteEvent ReplicatedStorage.AI_CORE_Progress).

	Client -> serveur : FireServer(action, payload)
		"GetState" · "ClaimDaily" · "ClaimQuest" { id } · "EquipTrail" { id }  (id "" = aucune)
	Serveur -> client : "State", snapshot · "Result", action, ok, message · "Win", résumé

	Sécurité : liste blanche, types et tailles vérifiés, seau à jetons par joueur (6 jetons, +2/s).
	ProgressNet.new({ progress, clock? }) ; :Handle(player, action, payload) -> (ok, message?)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ProgressNet = {}
ProgressNet.__index = ProgressNet

local function shortId(v)
	return type(v) == "string" and #v <= 32
end

local HANDLERS = {
	GetState = function()
		return true
	end,
	ClaimDaily = function(service, player)
		return service:ClaimDaily(player)
	end,
	ClaimQuest = function(service, player, p)
		if not shortId(p.id) then
			return false, "Quête invalide."
		end
		return service:ClaimQuest(player, p.id)
	end,
	EquipTrail = function(service, player, p)
		if not shortId(p.id) then
			return false, "Traînée invalide."
		end
		return service:EquipTrail(player, p.id)
	end,
}

function ProgressNet.new(deps)
	assert(deps and deps.progress, "ProgressNet.new : progress requis")
	return setmetatable({
		_service = deps.progress,
		_clock = deps.clock or os.clock,
		_buckets = {},
		remote = nil,
	}, ProgressNet)
end

function ProgressNet:_allow(userId)
	local now = self._clock()
	local b = self._buckets[userId] or { tokens = 6, at = now }
	b.tokens = math.min(6, b.tokens + (now - b.at) * 2)
	b.at = now
	self._buckets[userId] = b
	if b.tokens < 1 then
		return false
	end
	b.tokens -= 1
	return true
end

function ProgressNet:Handle(player, action, payload)
	if not self:_allow(player.UserId) then
		return false, "Trop de demandes : patiente une seconde."
	end
	if type(action) ~= "string" or not HANDLERS[action] then
		return false, "Action inconnue."
	end
	if payload ~= nil and type(payload) ~= "table" then
		return false, "Données invalides."
	end
	return HANDLERS[action](self._service, player, payload or {})
end

function ProgressNet:SendState(player)
	local snapshot = self.remote and player.Parent and self._service:Snapshot(player.UserId)
	if snapshot then
		self.remote:FireClient(player, "State", snapshot)
	end
end

function ProgressNet:SendWin(player, summary)
	if self.remote and summary and typeof(player) == "Instance" and player.Parent then
		self.remote:FireClient(player, "Win", summary)
	end
end

function ProgressNet:Init()
	local remote = Instance.new("RemoteEvent")
	remote.Name = "AI_CORE_Progress"
	remote.Parent = ReplicatedStorage
	self.remote = remote
	self._service.changed = function(player)
		self:SendState(player)
	end
	remote.OnServerEvent:Connect(function(player, action, payload)
		local ok, message = self:Handle(player, action, payload)
		if action == "GetState" then
			if ok then
				self:SendState(player)
			end
		elseif type(action) == "string" and HANDLERS[action] then
			remote:FireClient(player, "Result", action, ok == true, message)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		self._buckets[player.UserId] = nil
	end)
end

return ProgressNet
