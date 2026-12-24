--!nonstrict
--[[
	_Course — parcours travaillés du builder Parkour :
	  layout 1 : serpentin de rangées reliées par des virages ;
	  layout 2 : tour en spirale autour d'un pilier, arrivée au sommet.
	Communs aux deux : barres qui tournent (« Hazard_k »), plateformes qui disparaissent, sol mortel,
	plateformes bonus à trampoline (state.bonusSpots, lues par Extras).

	Écrit dans ctx.state : platforms (dessus de chaque plateforme), specialPlatforms, itemSpots,
	bonusSpots, endPosition.
]]

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Util = require(script.Parent._Util)
local Tags = Constants.Tags

local SIZE = 6 -- plateforme normale
local BIG = 10 -- plateforme à barre tournante : la place d'attendre et d'esquiver
local STONE = Color3.fromRGB(120, 120, 140)
local START_STRIP = 12 -- bande de sol sûre au départ

local Course = {}

-- rôle de chaque plateforme : "bar", "vanish" ou nil. Jamais la première ni la dernière, et jamais
-- deux pièges de suite.
local function assignRoles(count, bars, vanish, random)
	local free = {}
	for i = 3, count - 1, 2 do
		table.insert(free, i)
	end
	Util.shuffle(free, random)
	local roles = {}
	for _, i in ipairs(free) do
		if bars > 0 then
			roles[i] = "bar"
			bars -= 1
		elseif vanish > 0 then
			roles[i] = "vanish"
			vanish -= 1
		end
	end
	return roles
end

local function platform(ctx, index, size, top, role)
	local p = Util.part(
		ctx,
		"Parkour",
		"Platform_" .. index,
		Vector3.new(size, 1, size),
		top - Vector3.new(0, 0.5, 0),
		STONE,
		Tags.Platform
	)
	p:SetAttribute("AIC_Index", index)
	if role == "vanish" then
		Util.mover(p, "Blink", 0, index * 1.3, 0)
	end
	table.insert(ctx.state.platforms, top)
	return p
end

local function bar(ctx, number, top, random)
	local direction = random:NextInteger(0, 1) == 0 and -1 or 1
	local h = Util.part(
		ctx,
		"Parkour",
		"Hazard_" .. number,
		Vector3.new(BIG - 0.6, 0.8, 0.8),
		top + Vector3.new(0, 1, 0),
		Color3.fromRGB(230, 50, 50),
		Tags.Hazard
	)
	h.Material = Enum.Material.Neon
	h.CanCollide = false
	Util.mover(h, "Spin", direction * random:NextNumber(1.1, 1.6), random:NextNumber(0, 6), 0)
	local hub = Util.part(
		ctx,
		"Parkour",
		"BarHub_" .. number,
		Vector3.new(1.4, 1.6, 1.4),
		top + Vector3.new(0, 0.8, 0),
		Color3.fromRGB(60, 60, 70)
	)
	Util.role(hub, "Wall")
end

local function deadlyFloor(ctx, fromX)
	local half = ctx.state.mapSize / 2
	local floor = Util.part(
		ctx,
		"Parkour",
		"DeadlyFloor",
		Vector3.new(half - fromX, 0.5, ctx.state.mapSize),
		Vector3.new((half + fromX) / 2, ctx.state.groundTop + 0.25, 0),
		Color3.fromRGB(200, 60, 40),
		Tags.Hazard
	)
	floor.Material = Enum.Material.Neon
	Util.role(floor, "Deadly")
end

local function bonusPlatform(ctx, number, top)
	local p =
		Util.part(ctx, "Parkour", "BonusPlatform_" .. number, Vector3.new(5, 1, 5), top - Vector3.new(0, 0.5, 0), STONE)
	Util.role(p, "Platform")
	ctx.state.bonusSpots[number] = top + Vector3.new(0, 0.2, 0)
end

local function itemSpots(state, roles, count)
	local spots = {}
	for i = 1, count do
		if roles[i] ~= "bar" then
			table.insert(spots, state.platforms[i] + Vector3.new(0, 2.5, 0))
		end
	end
	-- d'abord des emplacements répartis sur tout le parcours, puis les intermédiaires
	local ordered = {}
	for _, step in ipairs({ 3, 2, 1 }) do
		for i = step, #spots, 3 do
			table.insert(ordered, spots[i])
		end
	end
	return ordered
end

local function serpentine(ctx, params)
	local state, random = ctx.state, ctx.random
	local gap = params.maxGap
	local half = state.mapSize / 2
	local left = -half + START_STRIP + 4
	local right = half - 14 -- place de l'arrivée
	local count = params.platformCount
	local roles = assignRoles(count, params.hazardCount, params.vanishCount or 0, random)

	-- 1) trace à plat : avance, tourne au bord, revient
	local spots = {}
	local x, z, direction, turning = left + SIZE / 2, 0, 1, 0
	local previous = SIZE
	for i = 1, count do
		local size = roles[i] == "bar" and BIG or SIZE
		if i > 1 then
			local step = previous / 2 + gap + size / 2
			local nextX = x + direction * step
			if turning > 0 or nextX + size / 2 > right or nextX - size / 2 < left then
				z += step
				turning = turning > 0 and turning - 1 or 1 -- deux pas de côté : des rangées bien séparées
				if turning == 0 then
					direction = -direction
				end
			else
				x = nextX
			end
		end
		table.insert(spots, { x = x, z = z, size = size })
		previous = size
	end
	-- arrivée dans le prolongement, sur un îlot
	local step = previous / 2 + gap + 6
	local endX, endZ = x + direction * step, z
	if endX > half - 7 or endX < left then
		endX, endZ = x, z + step
	end

	-- 2) centré sur la carte ; s'il déborde, on resserre le nombre de plateformes
	local shift = -endZ / 2
	if endZ / 2 > half - 8 then
		return false
	end

	state.platforms = {}
	local height, bars = 3, 0
	for i, spot in ipairs(spots) do
		if i > 1 then
			height = math.clamp(height + random:NextInteger(-1, 2), 3, 9)
		end
		local top = Vector3.new(spot.x, state.groundTop + height, spot.z + shift)
		platform(ctx, i, spot.size, top, roles[i])
		if roles[i] == "bar" then
			bars += 1
			bar(ctx, bars, top, random)
		end
	end
	local goalTop = Vector3.new(endX, state.groundTop + height, endZ + shift)
	Util.role(
		Util.part(ctx, "Parkour", "GoalIsland", Vector3.new(12, 1, 12), goalTop - Vector3.new(0, 0.5, 0), STONE),
		"Platform"
	)
	state.endPosition = goalTop + Vector3.new(0, 0.5, 0)
	Util.moveSpawn(ctx, Vector3.new(state.startX, 1, shift), Vector3.new(0, 1, shift))

	-- plateformes bonus : vers l'extérieur du serpentin, là où il y a de la place
	state.bonusSpots = {}
	local function clearSpot(i, side)
		local base = state.platforms[i]
		local spot = base + Vector3.new(0, 0, side * (spots[i].size / 2 + 3 + 2.5))
		if math.abs(spot.Z) > half - 3 or (spot - goalTop).Magnitude < 11 then
			return nil
		end
		for _, other in ipairs(state.bonusSpots) do
			if (other - spot).Magnitude < 7 then
				return nil
			end
		end
		for j, other in ipairs(state.platforms) do
			local room = spots[j].size / 2 + 3
			if j ~= i and math.abs(other.X - spot.X) < room and math.abs(other.Z - spot.Z) < room then
				return nil
			end
		end
		return spot
	end
	for k = 1, 3 do
		local middle = math.clamp(math.floor(count * (k - 0.5) / 3) + 1, 1, count)
		for step_ = 0, 2 * count do -- la plateforme voulue, puis ses voisines de proche en proche
			local i = middle + (step_ % 2 == 0 and 1 or -1) * math.ceil(step_ / 2)
			local spot = i >= 1 and i <= count and (clearSpot(i, -1) or clearSpot(i, 1))
			if spot then
				bonusPlatform(ctx, #state.bonusSpots + 1, spot)
				break
			end
		end
	end
	return true, roles
end

local function tower(ctx, params)
	local state, random = ctx.state, ctx.random
	local gap = params.maxGap
	local half = state.mapSize / 2
	local left = -half + START_STRIP + 4
	local radius = math.min(20, (half - 4 - left) / 2 - SIZE)
	local center = Vector3.new(left + SIZE / 2 + radius, 0, 0)
	local count = params.platformCount
	-- pas de grande plateforme ici : les barres tournent sur des plateformes normales, plus lentes
	local roles = assignRoles(count, 0, params.vanishCount or 0, random)

	state.platforms = {}
	local step = 2 * math.asin(math.min(1, (SIZE + gap) / (2 * radius)))
	local angle, height = math.pi, 2.5
	local direction = random:NextInteger(0, 1) == 0 and -1 or 1
	local rise = math.max(2, math.min(2.6, 30 / (2 * math.pi / step))) -- un tour ≈ 25 à 30 studs
	for i = 1, count do
		if i > 1 then
			angle += direction * step
			height += rise
		end
		local top = center + Vector3.new(math.cos(angle) * radius, state.groundTop + height, math.sin(angle) * radius)
		platform(ctx, i, SIZE, top, roles[i])
	end
	local last = state.platforms[count]

	-- pilier, passerelle vers le sommet, arrivée
	local topY = last.Y
	local pillar = Util.part(
		ctx,
		"Parkour",
		"Pillar",
		Vector3.new(16, topY - state.groundTop, 16),
		center + Vector3.new(0, (topY + state.groundTop) / 2, 0),
		STONE
	)
	Util.role(pillar, "Wall")
	local flat = Vector3.new(last.X - center.X, 0, last.Z - center.Z)
	local length = flat.Magnitude - 2
	local bridge =
		Util.part(ctx, "Parkour", "Bridge", Vector3.new(5, 0.8, length), Vector3.zero, Color3.fromRGB(150, 130, 100))
	local middle = center + flat.Unit * (length / 2 + 0.5) + Vector3.new(0, topY - 0.42, 0)
	bridge.CFrame = CFrame.lookAt(middle, middle + flat.Unit)
	Util.role(bridge, "Platform")
	state.endPosition = center + Vector3.new(0, topY + 0.5, 0)
	state.towerTop = topY

	-- pièges : blocs qui sortent du pilier et balaient la spirale
	local placed = 0
	for k = 1, params.hazardCount do
		local i = math.floor(count * k / (params.hazardCount + 1)) + 1
		if i > 2 and i < count and not roles[i] then
			placed += 1
			roles[i] = "bar"
			local top = state.platforms[i]
			local out = Vector3.new(top.X - center.X, 0, top.Z - center.Z).Unit
			local h = Util.part(
				ctx,
				"Parkour",
				"Hazard_" .. placed,
				Vector3.new(2, 2.4, 2),
				Vector3.zero,
				Color3.fromRGB(230, 50, 50),
				Tags.Hazard
			)
			local position = top + Vector3.new(0, 1.3, 0) - out
			h.CFrame = CFrame.lookAt(position, position + out)
			h.Material = Enum.Material.Neon
			h.CanCollide = false
			Util.mover(h, "Slide", 1.5, random:NextNumber(0, 6), 6)
		end
	end

	state.bonusSpots = {}
	for k = 1, 3 do
		local i = math.clamp(math.floor(count * (k - 0.5) / 3) + 1, 1, count)
		local top = state.platforms[i]
		local out = Vector3.new(top.X - center.X, 0, top.Z - center.Z).Unit
		bonusPlatform(ctx, k, top + out * (SIZE / 2 + 3 + 3.5))
	end
	return true, roles
end

function Course.build(ctx, params)
	local state = ctx.state
	local shape = params.layout == 2 and tower or serpentine
	local try = table.clone(params)
	local ok, roles = shape(ctx, try)
	while not ok and try.platformCount > 4 do
		try.platformCount -= 1 -- carte trop petite : parcours plus court plutôt qu'un échec
		ok, roles = shape(ctx, try)
	end
	if not ok then
		return false, "carte trop petite pour ce parcours"
	end
	state.specialPlatforms = roles
	state.itemSpots = itemSpots(state, roles, #state.platforms)
	if params.deadly == 1 then
		deadlyFloor(ctx, -state.mapSize / 2 + START_STRIP)
	end
	return true
end

return Course
