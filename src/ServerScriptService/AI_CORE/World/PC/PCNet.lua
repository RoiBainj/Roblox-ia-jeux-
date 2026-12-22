--!nonstrict
--[[
	PCNet — réseau du PC DevOS (RemoteEvent ReplicatedStorage.AI_CORE_PC).

	Client -> serveur : FireServer(action, payload)
		"Sit"    { seat: Seat }   s'asseoir à un poste (siège « PCSeat » d'un studio)
		"Stand"                   se lever (Éteindre)
		"Test"                    tester son jeu depuis le PC
		"Return"                  revenir au PC après un test
	Serveur -> client : FireClient("Result", action, ok, message)

	Sécurité : actions en liste blanche, types vérifiés, siège réel (Instance Seat nommée
	PCSeat, dans le workspace) et proche du personnage, seau à jetons par joueur (6 jetons,
	+1/s). Les décisions (quel studio, quel poste) sont prises par PCService.

	PCNet.new({ pc, clock? }) ; :Handle(player, action, payload) -> (ok, message?, limité?)
	:Init() crée le RemoteEvent et branche CharacterAdded / PlayerRemoving sur PCService.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local REMOTE_NAME = "AI_CORE_PC"
local MAX_SEAT_DISTANCE = 16 -- l'invite du bureau porte à 9 studs ; marge pour la latence

local PCNet = {}
PCNet.__index = PCNet

local function nearSeat(player, seat)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return root ~= nil and (root.Position - seat.Position).Magnitude <= MAX_SEAT_DISTANCE
end

local HANDLERS = {
	Sit = function(pc, player, p)
		local seat = p.seat
		if typeof(seat) ~= "Instance" or not seat:IsA("Seat") or seat.Name ~= "PCSeat" then
			return false, "Poste invalide."
		end
		if not seat:IsDescendantOf(workspace) then
			return false, "Poste invalide."
		end
		if not nearSeat(player, seat) then
			return false, "Approche-toi du poste."
		end
		return pc:Sit(player, seat)
	end,
	Stand = function(pc, player)
		return pc:Stand(player)
	end,
	Test = function(pc, player)
		return pc:StartTest(player)
	end,
	Return = function(pc, player)
		return pc:ReturnToPC(player)
	end,
}

function PCNet.new(deps)
	assert(deps and deps.pc, "PCNet.new : pc requis")
	return setmetatable({
		_pc = deps.pc,
		_clock = deps.clock or os.clock,
		_buckets = {},
		_limitedNotice = {},
		_connections = {},
		remote = nil,
	}, PCNet)
end

function PCNet:_allow(userId)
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
function PCNet:Handle(player, action, payload)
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
	local ok, a, b = pcall(HANDLERS[action], self._pc, player, payload or {})
	if not ok then
		warn("[AI_CORE] PCNet " .. action .. " : " .. tostring(a))
		return false, "Erreur interne."
	end
	return a, b
end

function PCNet:Init()
	local remote = ReplicatedStorage:FindFirstChild(REMOTE_NAME)
	if not remote then
		remote = Instance.new("RemoteEvent")
		remote.Name = REMOTE_NAME
		remote.Parent = ReplicatedStorage
	end
	self.remote = remote
	table.insert(
		self._connections,
		remote.OnServerEvent:Connect(function(player, action, payload)
			local ok, msg, limited = self:Handle(player, action, payload)
			if limited then
				-- un seul avis par fenêtre de 2 s, pour ne pas inonder le client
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
			remote:FireClient(player, "Result", action, ok == true, type(msg) == "string" and msg or nil)
		end)
	)
	local function watch(player)
		table.insert(
			self._connections,
			player.CharacterAdded:Connect(function()
				self._pc:OnCharacterAdded(player)
			end)
		)
	end
	for _, player in ipairs(Players:GetPlayers()) do
		watch(player)
	end
	table.insert(self._connections, Players.PlayerAdded:Connect(watch))
	table.insert(
		self._connections,
		Players.PlayerRemoving:Connect(function(player)
			self._pc:OnPlayerRemoving(player)
			self._buckets[player.UserId] = nil
			self._limitedNotice[player.UserId] = nil
		end)
	)
end

function PCNet:Destroy()
	for _, c in ipairs(self._connections) do
		c:Disconnect()
	end
	table.clear(self._connections)
end

return PCNet
