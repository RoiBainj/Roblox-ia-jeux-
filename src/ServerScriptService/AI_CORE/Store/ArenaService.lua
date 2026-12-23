--!nonstrict
--[[
	ArenaService — zones où se jouent les jeux du store, au large de la ville.

	ArenaService.new({ core, store, count?, parent?, beforeJoin?, clock?, wait? })
		:Play(player, gameKey) -> true | (false, raison)   rejoint la partie en cours ou la construit
		:Playing(gameKey) -> nombre de joueurs dans ce jeu sur ce serveur
		:Sweep()               vide les zones désertes

	Une zone = un créateur fictif pour le Core (identifiant très négatif : aucun vrai joueur ni
	joueur de test de Studio), donc le terrain de personne n'est touché.
]]

local ArenaService = {}
ArenaService.__index = ArenaService

local ZONE_RADIUS = 1300 -- l'île s'arrête à 620
local FLOOR = 190
local WALL = 60
local ZONE_ID = -1000000
local BUILD_TIMEOUT = 20

function ArenaService.new(deps)
	assert(type(deps) == "table" and deps.core and deps.store, "ArenaService.new : core et store requis")
	local self = setmetatable({
		_core = deps.core,
		_store = deps.store,
		_parent = deps.parent or workspace,
		_beforeJoin = deps.beforeJoin,
		_clock = deps.clock or os.clock,
		_wait = deps.wait or task.wait,
		_zones = {},
		_busy = {}, -- player -> true pendant un lancement
	}, ArenaService)
	local count = deps.count or 8
	for i = 1, count do
		local a = (i - 1) * 2 * math.pi / count
		self._zones[i] = {
			userId = ZONE_ID - i,
			origin = { x = math.floor(ZONE_RADIUS * math.sin(a)), y = 0, z = math.floor(-ZONE_RADIUS * math.cos(a)) },
			waiting = 0, -- joueurs en train d'entrer : la zone ne doit pas être vidée
		}
	end
	return self
end

function ArenaService:_players(zone)
	return zone.key and #self._core:GamePlayers(zone.userId) or 0
end

function ArenaService:_clear(zone)
	if zone.requestId then
		self._core:CleanupGame(zone.requestId)
	end
	if zone.floor then
		zone.floor:Destroy()
	end
	zone.key, zone.projectId, zone.build, zone.requestId, zone.floor = nil, nil, nil, nil, nil
end

-- sol et murs invisibles : on ne tombe pas dans le vide en sortant du parcours
function ArenaService:_buildFloor(zone)
	local model = Instance.new("Model")
	model.Name = "StoreZone"
	local center = Vector3.new(zone.origin.x, zone.origin.y, zone.origin.z)
	local function part(name, size, offset, transparency)
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.Size = size
		p.Position = center + offset
		p.Transparency = transparency
		p.Color = Color3.fromRGB(52, 56, 84)
		p.Material = Enum.Material.Slate
		p.CastShadow = false
		p.Parent = model
	end
	part("Floor", Vector3.new(FLOOR, 2, FLOOR), Vector3.new(0, -2.5, 0), 0)
	local half = FLOOR / 2
	for _, side in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
		local size = side[1] ~= 0 and Vector3.new(1, WALL, FLOOR) or Vector3.new(FLOOR, WALL, 1)
		part("Wall", size, Vector3.new(side[1] * half, WALL / 2 - 3, side[2] * half), 1)
	end
	model.Parent = self._parent
	zone.floor = model
end

function ArenaService:_enter(player, key)
	local entry = self._store:GetEntry(key)
	if not entry then
		return false, "Ce jeu n'est plus dans le store."
	end
	local zone, free
	for _, z in ipairs(self._zones) do
		if z.key == key and z.projectId == entry.projectId and z.build == entry.build then
			zone = z
			break
		end
		if not free and not z.building and z.waiting == 0 and self:_players(z) == 0 then
			free = z
		end
	end
	if not zone and not free then
		return false, "Toutes les zones de jeu sont occupées : réessaie dans un moment."
	end
	local mine = zone == nil
	if mine then
		zone = free
		self:_clear(zone)
		zone.key, zone.projectId, zone.build, zone.building = key, entry.projectId, entry.build, true
	end
	zone.waiting += 1
	local ok, why
	if mine then
		local ran, err = pcall(function()
			local structure = self._store:GetStructure(key)
			if not structure then
				why = "La sauvegarde de ce jeu est introuvable."
				return
			end
			self:_buildFloor(zone)
			local requestId, buildErr = self._core:BuildInZone(zone.userId, structure, zone.origin, entry.name)
			zone.requestId = requestId
			ok = requestId ~= nil
			why = type(buildErr) == "table" and buildErr.message or buildErr
		end)
		if not ran then
			warn("[AI_CORE] ArenaService : " .. tostring(err))
		end
		zone.building = false
		if not ok then
			self:_clear(zone)
		end
	else
		local limit = self._clock() + BUILD_TIMEOUT
		while zone.building and self._clock() < limit do
			self._wait(0.1)
		end
		ok = zone.key == key and zone.requestId ~= nil
	end
	if ok and typeof(player) == "Instance" and not player.Parent then
		ok = false -- parti pendant la construction
	end
	if ok then
		if self._beforeJoin then
			self._beforeJoin(player, Vector3.new(zone.origin.x, zone.origin.y, zone.origin.z))
		end
		local joined, err = self._core:JoinGame(player, zone.userId)
		ok = joined == true
		why = type(err) == "table" and err.message or err
	end
	zone.waiting -= 1
	if not ok then
		return false, tostring(why or "Ce jeu n'a pas pu être lancé.")
	end
	return true
end

function ArenaService:Play(player, key)
	if self._busy[player] then
		return false, "Le jeu se prépare déjà."
	end
	self._busy[player] = true
	local ran, ok, why = pcall(self._enter, self, player, key)
	self._busy[player] = nil
	if not ran then
		warn("[AI_CORE] ArenaService : " .. tostring(ok))
		return false, "Ce jeu n'a pas pu être lancé."
	end
	if ok then
		self._store:RecordPlay(player, key)
	end
	return ok, why
end

function ArenaService:Playing(key)
	local n = 0
	for _, z in ipairs(self._zones) do
		if z.key == key then
			n += self:_players(z)
		end
	end
	return n
end

function ArenaService:Sweep()
	for _, z in ipairs(self._zones) do
		if z.key and not z.building and z.waiting == 0 and self:_players(z) == 0 then
			self:_clear(z)
		end
	end
end

return ArenaService
