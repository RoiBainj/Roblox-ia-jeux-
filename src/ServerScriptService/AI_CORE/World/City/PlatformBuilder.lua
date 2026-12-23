--!nonstrict
--[[
	PlatformBuilder — étape 1 : l'île circulaire, la mer, l'esplanade, la route circulaire,
	les trottoirs, les 12 allées radiales, les parcs et l'éclairage public.

	PlatformBuilder.build(folder, count) -> Folder "Platform"
]]

local Kit = require(script.Parent.CityKit)
local Layout = require(script.Parent.CityLayout)
local Decor = require(script.Parent.DecorMeshes)
local Neo = require(script.Parent.NeoMeshes)

local P = Kit.Palette
local PlatformBuilder = {}

-- Assise invisible : le joueur s'assoit en marchant dessus, tourné vers -Z.
function PlatformBuilder.seat(parent, cf)
	local seat = Instance.new("Seat")
	seat.Name = "SitSpot"
	seat.Size = Vector3.new(2.4, 0.4, 2)
	seat.CFrame = cf
	seat.Anchored = true
	seat.Transparency = 1
	seat.CastShadow = false
	seat.Parent = parent
	return seat
end

-- Décors : version Blender (DecorMeshes) si les modèles sont importés, sinon blocs ci-dessous.
local function streetLight(parent, pos, facing, color, withLight)
	local base = CFrame.lookAt(pos, Vector3.new(facing.X, pos.Y, facing.Z))
	local mesh = Neo.place(parent, "LampNeo", base, { name = "StreetLight", tint = { glow = color } })
		or Decor.place(parent, "StreetLight", base, 1, color)
	if mesh then
		if withLight then
			local anchor = Kit.deco(mesh, "LightAnchor", Vector3.new(0.2, 0.2, 0.2), base * CFrame.new(Decor.LAMP_LENS))
			anchor.Transparency = 1
			Kit.light(anchor, color, 28, 1.2, "SpotLight").Face = Enum.NormalId.Bottom
		end
		return mesh
	end
	local m = Kit.model(parent, "StreetLight")
	Kit.part(m, "Pole", Vector3.new(0.8, 16, 0.8), base * CFrame.new(0, 8, 0), P.Metal, Enum.Material.Metal)
	Kit.part(m, "Arm", Vector3.new(0.6, 0.6, 5), base * CFrame.new(0, 15.7, -2.2), P.Metal, Enum.Material.Metal)
	local head = Kit.neon(m, "Lamp", Vector3.new(1.6, 0.4, 2.4), base * CFrame.new(0, 15.3, -4.2), color)
	Kit.neon(m, "Ring", Vector3.new(1.2, 0.3, 1.2), base * CFrame.new(0, 5, 0), color)
	if withLight then
		Kit.light(head, color, 28, 1.2, "SpotLight").Face = Enum.NormalId.Bottom
	end
	return m
end

-- essences de la ville : feuillus, pins parasols, cyprès, cerisiers en fleur
local SAKURA = Color3.fromRGB(255, 168, 200)
local NEO_TREES = {
	{ kind = "TreeRound", scale = 1.05 },
	{ kind = "TreeRound", scale = 1, tint = { leaves = SAKURA } },
	{ kind = "TreeUmbrella", scale = 1.1 },
	{ kind = "TreeRound", scale = 1.2, tint = { leaves = Color3.fromRGB(150, 190, 76) } },
	{ kind = "TreeUmbrella", scale = 1, tint = { leaves = SAKURA } },
	{ kind = "TreeSpire", scale = 1.1 },
}

local function tree(parent, pos, scale)
	scale = scale or 1
	-- feuillus et conifères en alternance, orientation variée (déterministe : même ville à chaque fois)
	local h = math.floor(pos.X * 7 + pos.Z * 13) % 5
	local cf = CFrame.new(pos) * CFrame.Angles(0, math.rad(h * 72), 0)
	local species = NEO_TREES[math.floor(pos.X * 3 - pos.Z * 5) % #NEO_TREES + 1]
	local neo =
		Neo.place(parent, species.kind, cf, { name = "Tree", scale = scale * species.scale, tint = species.tint })
	if neo then
		return neo
	end
	local mesh = Decor.place(parent, h < 2 and "Pine" or "Tree", cf, scale * (h < 2 and 1.15 or 1))
	if mesh then
		return mesh
	end
	local m = Kit.model(parent, "Tree")
	Kit.cylinder(
		m,
		"Trunk",
		1.4 * scale,
		8 * scale,
		pos + Vector3.new(0, 4 * scale, 0),
		Color3.fromRGB(95, 70, 55),
		Enum.Material.Wood
	)
	Kit.ball(
		m,
		"Leaves",
		8 * scale,
		pos + Vector3.new(0, 9.5 * scale, 0),
		Color3.fromRGB(60, 160, 90),
		Enum.Material.Grass
	)
	Kit.ball(
		m,
		"Leaves",
		5.5 * scale,
		pos + Vector3.new(1.5 * scale, 12.5 * scale, 0.5 * scale),
		Color3.fromRGB(80, 185, 105),
		Enum.Material.Grass
	)
	return m
end

local function bench(parent, cf)
	local mesh = Decor.place(parent, "Bench", cf, 1, Kit.soft(P.Warm))
	if mesh then
		for _, x in ipairs({ -1.5, 1.5 }) do
			PlatformBuilder.seat(mesh, cf * CFrame.new(x, 1.9, 0))
		end
		return mesh
	end
	local m = Kit.model(parent, "Bench")
	Kit.part(m, "Seat", Vector3.new(6, 0.5, 2), cf * CFrame.new(0, 1.8, 0), P.MetalLight, Enum.Material.Metal)
	Kit.part(m, "Back", Vector3.new(6, 2, 0.4), cf * CFrame.new(0, 3, 0.8), P.MetalLight, Enum.Material.Metal)
	Kit.part(m, "Foot", Vector3.new(0.5, 1.6, 1.8), cf * CFrame.new(-2.5, 0.8, 0), P.Metal, Enum.Material.Metal)
	Kit.part(m, "Foot", Vector3.new(0.5, 1.6, 1.8), cf * CFrame.new(2.5, 0.8, 0), P.Metal, Enum.Material.Metal)
	Kit.neon(m, "Glow", Vector3.new(5.6, 0.15, 0.15), cf * CFrame.new(0, 1.5, -0.95), P.Cyan)
	return m
end

-- Station de métro : quai surélevé accessible par rampes, abri, portes palières, rame à l'arrêt.
-- `cf` : au sol, sur l'axe du parc à METRO_RADIUS - 9, -Z vers le centre-ville.
local METRO_RADIUS = 214
local STATION_NAMES = { [1] = "STATION NORD", [4] = "STATION EST", [7] = "STATION SUD", [10] = "STATION OUEST" }

local function train(parent, angle)
	local m = Kit.model(parent, "MetroTrain")
	for i = -1, 1 do
		local pos = Layout.polar(METRO_RADIUS, angle + i * 15 / METRO_RADIUS)
		local cf = CFrame.lookAt(pos, Vector3.new(0, 0, 0))
		Kit.part(m, "Body", Vector3.new(14, 3.2, 6.4), cf * CFrame.new(0, 3.8, 0), P.White, Enum.Material.SmoothPlastic)
		Kit.neon(m, "Windows", Vector3.new(14, 2.8, 6.2), cf * CFrame.new(0, 6.8, 0), Color3.fromRGB(92, 98, 106))
		Kit.part(m, "Roof", Vector3.new(14, 1.4, 6.4), cf * CFrame.new(0, 8.9, 0), P.White, Enum.Material.SmoothPlastic)
		Kit.neon(m, "Stripe", Vector3.new(14, 0.3, 6.5), cf * CFrame.new(0, 5.1, 0), P.Cyan)
		Kit.part(m, "Hanger", Vector3.new(3, 4.6, 1), cf * CFrame.new(0, 11.8, 0), P.Metal, Enum.Material.Metal)
		for _, x in ipairs({ -4, 4 }) do
			Kit.deco(
				m,
				"TrainDoor",
				Vector3.new(3.4, 5.4, 6.7),
				cf * CFrame.new(x, 5.2, 0),
				P.Steel,
				Enum.Material.Metal
			)
		end
		if i ~= 0 then
			-- nez incliné aux deux extrémités (+X local = angles décroissants)
			Kit.wedge(
				m,
				"Nose",
				Vector3.new(6.4, 7.4, 4),
				cf * CFrame.new(-i * 9, 5.9, 0) * CFrame.Angles(0, math.rad(i * 90), 0),
				P.Dark,
				Enum.Material.Glass
			)
		end
	end
end

local function station(parent, index, angle)
	local m = Kit.model(parent, "MetroStation_" .. index)
	local cf = CFrame.lookAt(Layout.polar(METRO_RADIUS - 9, angle), Vector3.new(0, 0, 0))
	local name = STATION_NAMES[index]
	Kit.part(m, "Quay", Vector3.new(34, 2, 9), cf * CFrame.new(0, 1, 0), P.Tile, Enum.Material.Concrete)
	Kit.wedge(m, "Ramp", Vector3.new(12, 2, 6), cf * CFrame.new(0, 1, -7.5), P.Stone, Enum.Material.Concrete)
	for _, s in ipairs({ -1, 1 }) do
		Kit.wedge(
			m,
			"Ramp",
			Vector3.new(8, 2, 6),
			cf * CFrame.new(s * 20, 1, 0) * CFrame.Angles(0, math.rad(s * -90), 0),
			P.Stone,
			Enum.Material.Concrete
		)
		Kit.part(
			m,
			"ShelterPost",
			Vector3.new(1, 10, 1),
			cf * CFrame.new(s * 14, 7, -3.6),
			P.MetalLight,
			Enum.Material.Metal
		)
		Kit.glass(m, "ShelterGlass", Vector3.new(7, 7, 0.3), cf * CFrame.new(s * 10.4, 5.6, -3.8))
	end
	Kit.deco(
		m,
		"SafetyLine",
		Vector3.new(34, 0.08, 0.8),
		cf * CFrame.new(0, 2.03, 3),
		P.Gold,
		Enum.Material.SmoothPlastic
	)
	-- portes palières : vitrages entre les ouvertures en face des portes de la rame
	for _, x in ipairs({ -15.4, -7.5, 0, 7.5, 15.4 }) do
		Kit.glass(m, "PlatformScreen", Vector3.new(x == 0 and 3 or 3.2, 6, 0.3), cf * CFrame.new(x, 5, 4.2))
	end
	if
		not Neo.place(
			m,
			"Canopy",
			cf * CFrame.new(0, -0.4, -3.4) * CFrame.Angles(0, math.pi, 0),
			{ scale = 1.14, name = "Shelter" }
		)
	then
		Kit.part(m, "Shelter", Vector3.new(38, 0.7, 11), cf * CFrame.new(0, 12.3, -0.6), P.Navy, Enum.Material.Metal)
		Kit.deco(
			m,
			"ShelterEdge",
			Vector3.new(38.4, 0.3, 11.4),
			cf * CFrame.new(0, 12.8, -0.6),
			P.MetalLight,
			Enum.Material.Metal
		)
	end
	local strip = Kit.neon(m, "ShelterLight", Vector3.new(30, 0.15, 0.6), cf * CFrame.new(0, 11.8, 0), P.Warm)
	Kit.light(strip, P.Warm, 26, 1.1)
	local sign = Kit.part(
		m,
		"StationSign",
		Vector3.new(18, 2.6, 0.5),
		cf * CFrame.new(0, 14.3, -5.6),
		P.Dark,
		Enum.Material.Metal
	)
	Kit.label(sign, Enum.NormalId.Front, "Ⓜ  " .. name, { color = P.White, ppu = 20, padding = 0.08 })
	Kit.adScreen(
		m,
		cf * CFrame.new(-10.4, 5.8, -3.5),
		5,
		3.4,
		"DIRECTIONS",
		"Market · Tower · Studios 1 à 12",
		P.Cyan,
		{ double = true }
	)
	Kit.adScreen(
		m,
		cf * CFrame.new(10.4, 5.8, -3.5),
		5,
		3.4,
		"ESPACE PUBLICITAIRE",
		"Votre jeu ici",
		P.Magenta,
		{ double = true }
	)
	bench(m, cf * CFrame.new(-10.4, 2, -2) * CFrame.Angles(0, math.pi, 0))
	Kit.person(m, cf * CFrame.new(-9.4, 2, -1.9) * CFrame.Angles(0, math.pi, 0), "sit", index)
	Kit.person(m, cf * CFrame.new(5, 2, 0) * CFrame.Angles(0, math.rad(160), 0), "phone", index + 1)
	Kit.person(m, cf * CFrame.new(13, 2, 1) * CFrame.Angles(0, math.rad(200), 0), "idle", index + 2)
	-- la rame roule côté client (AI_CORE_CityLife) ; sans les modèles, elle reste à quai
	if not Neo.available("TrainCar") then
		train(m, angle)
	end
end

-- Rail suspendu circulaire du métro.
local function metroLine(root, count)
	local line = Kit.model(root, "MetroLine")
	Kit.ring(line, "Rail", METRO_RADIUS, 2, 1.6, 15, 48, P.MetalLight, Enum.Material.Metal)
	for i = 1, count do
		for _, d in ipairs({ -8, 8 }) do
			local pos = Layout.polar(METRO_RADIUS, Layout.parkAngle(i, count) + math.rad(d))
			Kit.cylinder(line, "RailPost", 1.8, 14.2, pos + Vector3.new(0, 7.1, 0), P.Steel, Enum.Material.Metal)
			Kit.cylinder(line, "RailPostBase", 3, 1, pos + Vector3.new(0, 0.5, 0), P.Stone, Enum.Material.Concrete)
		end
	end
end

-- Jardin entre deux allées : bassin, promenade, haies, bancs, et selon le parc une terrasse,
-- une pergola ou une station de métro.
local function park(parent, index, count)
	local angle = Layout.parkAngle(index, count)
	local m = Kit.model(parent, "Park_" .. index)
	local center = Layout.polar(178, angle)
	local cf = CFrame.lookAt(center, Vector3.new(0, 0, 0))
	local stationHere = STATION_NAMES[index] ~= nil
	Kit.cylinder(m, "Lawn", 64, 0.3, center + Vector3.new(0, 0.05, 0), P.Grass, Enum.Material.Grass)
	Kit.part(m, "GardenPath", Vector3.new(7, 0.3, 74), cf * CFrame.new(0, 0.1, -3), P.Tile, Enum.Material.Pavement)
	Kit.cylinder(m, "PoolPath", 28, 0.3, center + Vector3.new(0, 0.13, 0), P.Tile, Enum.Material.Pavement)
	Kit.cylinder(m, "PoolRim", 16, 1.2, center + Vector3.new(0, 0.6, 0), P.Stone, Enum.Material.Concrete)
	local water = Kit.cylinder(
		m,
		"Pool",
		14.4,
		0.3,
		center + Vector3.new(0, 1.1, 0),
		Color3.fromRGB(48, 110, 160),
		Enum.Material.Glass
	)
	water.Transparency = 0.25
	water.CanCollide = false
	-- version Blender : fontaine sculptée ; le rebord en bloc reste comme collision invisible
	if Decor.place(m, "Fountain", CFrame.new(center), 1, Kit.soft(P.Cyan)) then
		m.PoolRim.Transparency = 1
		m.PoolRim.CastShadow = false
		water:Destroy()
	else
		Kit.cylinder(m, "Basin", 5, 0.5, center + Vector3.new(0, 2.4, 0), P.Stone, Enum.Material.Concrete)
		Kit.cylinder(m, "BasinFoot", 1.6, 2.4, center + Vector3.new(0, 1.2, 0), P.Stone, Enum.Material.Concrete)
	end
	for k, spot in ipairs({
		Vector3.new(16, 0, -5),
		Vector3.new(-16, 0, 5),
		Vector3.new(-8, 0, -18),
		Vector3.new(8, 0, 17),
	}) do
		Decor.place(m, "Bush", cf * CFrame.new(spot) * CFrame.Angles(0, math.rad(k * 97), 0))
	end
	for k, spot in ipairs({ Vector3.new(19, 0, 7), Vector3.new(-19, 0, -7) }) do
		Decor.place(m, "Rock", cf * CFrame.new(spot) * CFrame.Angles(0, math.rad(k * 140), 0))
	end
	-- salon de jardin en croissant, assises utilisables (Seat)
	local lounge = cf * CFrame.new(18, 0.1, -19) * CFrame.Angles(0, math.rad(140), 0)
	if not stationHere and Neo.place(m, "Lounge", lounge) then
		Kit.cylinder(m, "LoungeBlock", 10.4, 3.2, lounge * CFrame.new(0, 1.6, 0), P.White, nil, { Transparency = 1 })
		for i = -2, 2 do
			PlatformBuilder.seat(m, lounge * CFrame.Angles(0, math.rad(i * 36), 0) * CFrame.new(0, 1.8, -6.9))
		end
	end
	-- haies le long de la promenade
	for _, sx in ipairs({ -1, 1 }) do
		Kit.part(
			m,
			"GardenHedge",
			Vector3.new(1.6, 2, 11),
			cf * CFrame.new(sx * 5, 1, -21),
			P.Hedge,
			Enum.Material.Grass
		)
		Kit.bollard(m, (cf * CFrame.new(sx * 5, 0.2, -28)).Position)
		Kit.bollard(m, (cf * CFrame.new(sx * 12.6, 0.2, 0)).Position)
	end
	for k, spot in ipairs({
		Vector3.new(-22, 0, -11),
		Vector3.new(22, 0, -11),
		Vector3.new(-24, 0, 9),
		Vector3.new(24, 0, 9),
		Vector3.new(-13, 0, -24),
	}) do
		tree(m, (cf * CFrame.new(spot)).Position, 0.9 + (k % 2) * 0.25)
	end
	bench(m, cf * CFrame.new(-10, 0.2, -9.5) * CFrame.Angles(0, math.rad(225), 0))
	bench(m, cf * CFrame.new(10, 0.2, 9.5) * CFrame.Angles(0, math.rad(45), 0))
	Decor.place(m, "Bin", cf * CFrame.new(-13.5, 0.2, -6) * CFrame.Angles(0, math.rad(225), 0), 1, P.Warm)
	Kit.person(m, cf * CFrame.new(10, 0.2, 9.4) * CFrame.Angles(0, math.rad(45), 0), "sit", index + 2)
	Kit.person(
		m,
		cf * CFrame.new(-11, 0.2, 4) * CFrame.Angles(0, math.rad(-60), 0),
		index % 2 == 0 and "phone" or "idle",
		index
	)
	if stationHere then
		station(parent, index, angle)
	elseif index % 3 == 2 then
		-- terrasse : tables, parasols
		Kit.part(
			m,
			"Terrace",
			Vector3.new(30, 0.4, 13),
			cf * CFrame.new(0, 0.15, 24),
			P.Stone,
			Enum.Material.WoodPlanks
		)
		for _, x in ipairs({ -10, 0, 10 }) do
			local t = cf * CFrame.new(x, 0.35, 25)
			Kit.cylinder(m, "Table", 4, 0.3, t * CFrame.new(0, 2.6, 0), P.White, Enum.Material.SmoothPlastic)
			if not Neo.place(m, "Parasol", t, { tint = { white = x == 0 and SAKURA or nil } }) then
				Kit.cylinder(m, "ParasolPole", 0.4, 9, t * CFrame.new(0, 4.5, 0), P.MetalLight, Enum.Material.Metal)
				Kit.cylinder(
					m,
					"Parasol",
					8,
					0.4,
					t * CFrame.new(0, 9, 0),
					x == 0 and P.Navy or P.White,
					Enum.Material.Fabric
				)
			end
			for _, sx in ipairs({ -1, 1 }) do
				Kit.part(
					m,
					"Stool",
					Vector3.new(1.6, 1.7, 1.6),
					t * CFrame.new(sx * 3, 0.85, 0),
					P.Metal,
					Enum.Material.Metal
				)
			end
		end
		Kit.person(m, cf * CFrame.new(-7, 0.1, 25) * CFrame.Angles(0, math.rad(90), 0), "sit", index)
		Kit.person(m, cf * CFrame.new(7, 0.1, 25) * CFrame.Angles(0, math.rad(-90), 0), "sit", index + 3)
	elseif not Neo.place(m, "Pergola", cf * CFrame.new(0, 0, 24), { scale = 1.05 }) then
		-- pergola : portiques blancs au-dessus de la promenade
		for k = 0, 4 do
			local z = 16 + k * 3.4
			for _, sx in ipairs({ -1, 1 }) do
				Kit.part(
					m,
					"PergolaPost",
					Vector3.new(0.6, 9, 0.6),
					cf * CFrame.new(sx * 4.6, 4.5, z),
					P.White,
					Enum.Material.Metal
				)
			end
			Kit.part(
				m,
				"PergolaBeam",
				Vector3.new(11, 0.6, 0.6),
				cf * CFrame.new(0, 9.2, z),
				P.White,
				Enum.Material.Metal
			)
		end
		Kit.deco(
			m,
			"PergolaGreen",
			Vector3.new(8, 0.6, 13),
			cf * CFrame.new(0, 9.7, 22.8),
			P.Hedge,
			Enum.Material.Grass
		)
		Kit.neon(m, "PergolaLight", Vector3.new(0.3, 0.15, 13), cf * CFrame.new(0, 8.8, 22.8), P.Warm)
	end
	return m
end

function PlatformBuilder.build(folder, count)
	local root = Instance.new("Folder")
	root.Name = "Platform"
	root.Parent = folder

	local R = Layout.ISLAND_RADIUS
	-- île : dalle de 8 studs, dessus à y = 0 ; bordure en pierre et « falaise » métallique
	local island = Kit.cylinder(
		root,
		"Island",
		R * 2,
		8,
		Vector3.new(0, -4, 0),
		Color3.fromRGB(150, 150, 146),
		Enum.Material.Concrete
	)
	local disc = Neo.place(
		root,
		"IslandDisc",
		CFrame.new(0, 0.12, 0),
		{ name = "IslandLawn", tint = { green = Color3.fromRGB(150, 206, 100) } }
	)
	if disc then
		for _, part in ipairs(disc:GetChildren()) do
			part.Material = Enum.Material.Grass
		end
		-- l'île ne sert plus que de collision : sous l'esplanade, le vide accueille les reflets
		island.Transparency = 1
		island.CastShadow = false
	else
		Kit.cylinder(root, "IslandLawn", (R - 6) * 2, 0.2, Vector3.new(0, 0.02, 0), P.Grass, Enum.Material.Grass, {
			CanCollide = false,
		})
	end
	Kit.ring(root, "Rim", R - 1, 2, 1.2, 0.5, 96, P.Stone, Enum.Material.Concrete)
	Kit.ring(root, "Cliff", R + 2, 4, 6, -3.5, 96, P.Metal, Enum.Material.DiamondPlate)
	local sea = Kit.part(
		root,
		"Sea",
		Vector3.new(2048, 1, 2048),
		Vector3.new(0, -7, 0),
		Color3.fromRGB(14, 34, 66),
		Enum.Material.Glass
	)
	sea.Transparency = 0.15
	sea.Reflectance = 0.12
	sea.CastShadow = false

	-- esplanade du Market
	local plaza = Kit.cylinder(
		root,
		"Plaza",
		Layout.PLAZA_RADIUS * 2,
		0.3,
		Vector3.new(0, 0.1, 0),
		P.Tile,
		Enum.Material.Pavement
	)
	local inlay =
		Neo.place(root, "PlazaInlay", CFrame.new(0, 0.26, 0), { tint = { metal = Color3.fromRGB(196, 176, 132) } })
	if disc and inlay then
		-- pierre polie : opaque par défaut, AI_CORE_Mirror la rend translucide sur ordinateur
		plaza.Material = Enum.Material.SmoothPlastic
		plaza.Color = Color3.fromRGB(196, 203, 216)
		plaza.Reflectance = 0.12
		plaza:SetAttribute("AIC_Polished", true)
	end
	Kit.ring(root, "PlazaEdge", Layout.PLAZA_RADIUS - 0.5, 3, 0.3, 0.2, 64, P.Stone, Enum.Material.Concrete)
	-- calepinage sans modèle : un cercle et des joints rayonnants
	if not inlay then
		Kit.ring(root, "PlazaInlay", 124, 0.6, 0.04, 0.26, 48, P.Steel, Enum.Material.Metal, { CanCollide = false })
	end
	for i = 0, inlay and -1 or 23 do
		local a = math.rad(i * 15 + 7.5)
		Kit.span(
			root,
			"PlazaJoint",
			Layout.polar(95, a, 0.255),
			Layout.polar(129, a, 0.255),
			0.4,
			0.04,
			P.Stone,
			Enum.Material.Concrete,
			{ CanCollide = false }
		)
	end

	-- route circulaire : chaussée, ligne centrale en tirets, lignes de rive, bordures en pierre, trottoirs
	local RR, RW, SW = Layout.ROAD_RADIUS, Layout.ROAD_WIDTH, Layout.SIDEWALK_WIDTH
	Kit.ring(root, "Road", RR, RW, 0.3, 0.1, 64, P.Road, Enum.Material.Asphalt)
	local dashes = 96
	for i = 0, dashes - 1, 2 do
		local a0 = i * 2 * math.pi / dashes
		local a1 = (i + 1) * 2 * math.pi / dashes
		Kit.span(
			root,
			"LaneDash",
			Layout.polar(RR, a0, 0.3),
			Layout.polar(RR, a1, 0.3),
			0.6,
			0.05,
			P.White,
			Enum.Material.SmoothPlastic,
			{ CanCollide = false }
		)
	end
	for _, r in ipairs({ RR - RW / 2 + 1.6, RR + RW / 2 - 1.6 }) do
		Kit.ring(root, "EdgeLine", r, 0.4, 0.04, 0.26, 64, P.White, Enum.Material.SmoothPlastic, { CanCollide = false })
	end
	Kit.ring(root, "Sidewalk", RR - RW / 2 - SW / 2, SW, 0.5, 0.2, 64, P.Concrete, Enum.Material.Concrete)
	Kit.ring(root, "Sidewalk", RR + RW / 2 + SW / 2, SW, 0.5, 0.2, 64, P.Concrete, Enum.Material.Concrete)
	Kit.ring(root, "Curb", RR - RW / 2, 0.8, 0.6, 0.22, 64, P.Tile, Enum.Material.Concrete)
	Kit.ring(root, "Curb", RR + RW / 2, 0.8, 0.6, 0.22, 64, P.Tile, Enum.Material.Concrete)

	-- 12 allées radiales : esplanade -> route, puis route -> parvis du studio
	local inner = Layout.PLAZA_RADIUS - 2
	local roadIn = RR - RW / 2 - SW
	local roadOut = RR + RW / 2 + SW
	local lot = Layout.STUDIO_RADIUS - Layout.LOT_DEPTH / 2
	for i = 1, count do
		local a = Layout.studioAngle(i, count)
		local color = Layout.studioColor(i)
		local paths = Kit.model(root, "Path_" .. i)
		Kit.span(
			paths,
			"Walk",
			Layout.polar(inner, a, 0.15),
			Layout.polar(roadIn, a, 0.15),
			Layout.PATH_WIDTH,
			0.3,
			P.Tile,
			Enum.Material.Pavement
		)
		Kit.span(
			paths,
			"Walk",
			Layout.polar(roadOut, a, 0.15),
			Layout.polar(lot + 1, a, 0.15),
			Layout.PATH_WIDTH,
			0.3,
			P.Tile,
			Enum.Material.Pavement
		)
		-- passage piéton lumineux sur la route
		for k = -2, 2 do
			local off = Layout.polar(RR, a, 0.27) + (Layout.polar(1, a + math.pi / 2) * k * 2.6)
			Kit.part(
				paths,
				"Crosswalk",
				Vector3.new(1.4, 0.05, RW - 4),
				CFrame.lookAt(off, Vector3.new(0, 0.27, 0)),
				P.White,
				Enum.Material.SmoothPlastic,
				{
					CanCollide = false,
				}
			)
		end
		-- bordures de l'allée en métal ; la couleur du studio reste sur les flèches au sol
		local side = Layout.polar(Layout.PATH_WIDTH / 2, a + math.pi / 2)
		for _, s in ipairs({ -1, 1 }) do
			Kit.span(
				paths,
				"Edge",
				Layout.polar(inner, a, 0.35) + side * s,
				Layout.polar(roadIn, a, 0.35) + side * s,
				0.5,
				0.1,
				P.Steel,
				Enum.Material.Metal
			)
		end
		-- flèches lumineuses vers le studio (pulsées côté client)
		for k = 1, 3 do
			local arrow = Kit.neon(
				paths,
				"Arrow",
				Vector3.new(3, 0.08, 0.6),
				CFrame.lookAt(Layout.polar(140 + k * 22, a, 0.34), Layout.polar(400, a, 0.34)),
				Kit.soft(color)
			)
			Kit.tag(arrow, "AIC_Pulse", { AIC_PulsePhase = k * 0.4, AIC_PulseMin = 0.2, AIC_PulseMax = 0.6 })
		end
		-- éclairage le long de l'allée
		for _, r in ipairs({ 150, 200 }) do
			for _, s in ipairs({ -1, 1 }) do
				streetLight(paths, Layout.polar(r, a) + side * s * 1.6, Layout.polar(r, a) - side * s * 4, P.Warm)
			end
		end
	end

	-- éclairage de la route (trottoir extérieur) et parcs entre les allées
	for i = 0, 23 do
		local a = math.rad(i * 15 + 7.5)
		streetLight(root, Layout.polar(RR + RW / 2 + 3, a, 0.45), Vector3.new(0, 0, 0), P.Warm, true)
	end
	for i = 1, count do
		park(root, i, count)
	end
	metroLine(root, count)

	-- mobilier des allées : totem d'information et passants ; grands panneaux face à la route
	for i = 1, count do
		local a = Layout.studioAngle(i, count)
		local side = Layout.polar(1, a + math.pi / 2)
		local info = Layout.polar(221, a, 4.7) + side * 11
		Kit.adScreen(
			root,
			CFrame.lookAt(info, Vector3.new(0, 4.7, 0)),
			2.8,
			7,
			"STUDIO " .. i,
			"Espace publicitaire",
			Layout.studioColor(i),
			{ double = true, posts = 4.5, maxDistance = 120 }
		)
		local walker = Layout.polar(158 + i % 3 * 12, a, 0.3) + side * (i % 2 == 0 and 4 or -4)
		Kit.person(
			root,
			CFrame.lookAt(walker, Layout.polar(i % 2 == 0 and 80 or 260, a, 0.3)),
			i % 4 == 0 and "phone" or "idle",
			i
		)
		if i % 2 == 0 then
			local b = Layout.parkAngle(i, count)
			Kit.adScreen(
				root,
				CFrame.lookAt(Layout.polar(268, b, 14), Vector3.new(0, 14, 0)),
				26,
				11,
				"ESPACE PUBLICITAIRE",
				"Présentez votre prochain jeu",
				i % 4 == 0 and P.Magenta or P.Cyan,
				{ posts = 14, ppu = 16, maxDistance = 500 }
			)
			Kit.planter(root, CFrame.lookAt(Layout.polar(264, b), Vector3.new(0, 0, 0)), 24, 3)
		end
	end

	-- promenade derrière les studios, bosquets entre les zones de jeux
	Kit.ring(root, "Promenade", 350, 7, 0.3, 0.06, 64, P.Tile, Enum.Material.Pavement)
	for i = 1, count do
		local b = Layout.parkAngle(i, count)
		local side = Layout.polar(1, b + math.pi / 2)
		for _, s in ipairs({ -1, 1 }) do
			bench(
				root,
				CFrame.lookAt(Layout.polar(345, b, 0.1) + side * s * 7, Layout.polar(400, b, 0.1) + side * s * 7)
			)
		end
		for k, spot in ipairs({ { 402, 8 }, { 440, -7 }, { 492, 6 }, { 548, -8 } }) do
			tree(root, Layout.polar(spot[1], b) + side * spot[2], 1 + k % 2 * 0.3)
		end
	end

	-- palmiers du front de mer, entre les zones de jeux
	for i = 0, 59 do
		local a = math.rad(i * 6 + 3)
		local pos = Layout.polar(604 + i % 3 * 3, a)
		Neo.place(root, "TreePalm", CFrame.new(pos) * CFrame.Angles(0, i * 2.4, 0), { scale = 1 + i % 4 * 0.12 })
	end
	-- arbres d'ornement entre les zones de jeux (hors des zones, vérifié dans CityLayout)
	for i = 1, count do
		local a = Layout.parkAngle(i, count)
		for _, r in ipairs({ 300, 372 }) do
			tree(root, Layout.polar(r, a), 1.2)
		end
	end
	return root
end

-- Zone de jeux d'un studio (carré aligné sur les axes, HubPlotSize de côté).
-- Le jeu généré occupe au plus HubMaxMapSize (150) au centre : tout le décor ci-dessous reste
-- dans la marge de 5 studs du bord ou à l'extérieur, et le sol décoratif passe sous le jeu.
--   - dalle sombre + damier de 4×4 carreaux et grille lumineuse discrète ;
--   - emblème central (piste circulaire aux couleurs du studio), visible tant qu'aucun jeu ne le couvre ;
--   - muret périphérique à liseré néon, ouvert côté centre-ville ;
--   - portique d'entrée « ZONE DE JEUX · <studio> » ;
--   - 4 tours d'angle lumineuses ;
--   - allée reliant l'arrière du studio à l'entrée de la zone.
function PlatformBuilder.buildPlot(parent, index, count, plotSize)
	local center = Layout.plotCenter(index, count)
	local color = Kit.soft(Layout.studioColor(index))
	local h = plotSize / 2
	local zone = Kit.model(parent, "PlotDecor")
	local plot = Kit.part(
		parent,
		"Plot",
		Vector3.new(plotSize, 0.2, plotSize),
		center + Vector3.new(0, 0.05, 0),
		Color3.fromRGB(150, 157, 172),
		Enum.Material.SmoothPlastic
	)

	-- damier 4×4 et grille lumineuse
	local tiles = 4
	local tile = plotSize / tiles
	for ix = 0, tiles - 1 do
		for iz = 0, tiles - 1 do
			local pos = center + Vector3.new(-h + tile * (ix + 0.5), 0.17, -h + tile * (iz + 0.5))
			local shade = (ix + iz) % 2 == 0 and Color3.fromRGB(190, 196, 208) or Color3.fromRGB(176, 183, 197)
			Kit.deco(zone, "Tile", Vector3.new(tile - 0.6, 0.05, tile - 0.6), pos, shade, Enum.Material.SmoothPlastic)
		end
	end
	for k = 1, tiles - 1 do
		local off = -h + tile * k
		Kit.neon(
			zone,
			"GridLine",
			Vector3.new(0.3, 0.04, plotSize - 2),
			center + Vector3.new(off, 0.2, 0),
			color,
			{ Transparency = 0.8 }
		)
		Kit.neon(
			zone,
			"GridLine",
			Vector3.new(plotSize - 2, 0.04, 0.3),
			center + Vector3.new(0, 0.2, off),
			color,
			{ Transparency = 0.8 }
		)
	end
	-- emblème central
	Kit.cylinder(zone, "Emblem", 34, 0.05, center + Vector3.new(0, 0.22, 0), color, Enum.Material.Neon, {
		Transparency = 0.55,
		CanCollide = false,
		CanQuery = false,
		CastShadow = false,
	})
	Kit.cylinder(
		zone,
		"EmblemCore",
		28,
		0.06,
		center + Vector3.new(0, 0.24, 0),
		Color3.fromRGB(206, 211, 221),
		Enum.Material.SmoothPlastic,
		{
			CanCollide = false,
			CanQuery = false,
		}
	)
	local mark = Kit.neon(
		zone,
		"EmblemMark",
		Vector3.new(10, 0.06, 10),
		CFrame.new(center + Vector3.new(0, 0.27, 0)) * CFrame.Angles(0, math.rad(45), 0),
		color,
		{ Transparency = 0.3 }
	)
	Kit.tag(mark, "AIC_Pulse", { AIC_PulsePhase = index * 0.1, AIC_PulseMin = 0.2, AIC_PulseMax = 0.75 })

	-- côté tourné vers le centre-ville : l'entrée
	local entrance
	if math.abs(center.Z) >= math.abs(center.X) then
		entrance = Vector3.new(0, 0, center.Z > 0 and -1 or 1)
	else
		entrance = Vector3.new(center.X > 0 and -1 or 1, 0, 0)
	end
	local gap = 18
	local wallH = 1.4
	local inset = h - 1 -- dans la marge de 5 studs
	local function wall(a, b)
		local mid = (a + b) / 2
		local length = (b - a).Magnitude
		if length < 0.5 then
			return
		end
		local cf = CFrame.lookAt(mid, b)
		Kit.part(
			zone,
			"Curb",
			Vector3.new(1, wallH, length),
			cf * CFrame.new(0, wallH / 2, 0),
			P.Metal,
			Enum.Material.Metal
		)
		Kit.neon(zone, "CurbGlow", Vector3.new(1.05, 0.25, length), cf * CFrame.new(0, wallH + 0.1, 0), color)
	end
	for _, n in ipairs({ Vector3.new(1, 0, 0), Vector3.new(-1, 0, 0), Vector3.new(0, 0, 1), Vector3.new(0, 0, -1) }) do
		local side = Vector3.new(n.Z, 0, n.X) -- direction le long du côté
		local mid = center + n * inset + Vector3.new(0, 0.15, 0)
		local a, b = mid - side * inset, mid + side * inset
		if n == entrance then
			wall(a, mid - side * (gap / 2))
			wall(mid + side * (gap / 2), b)
		else
			wall(a, b)
		end
	end

	-- portique d'entrée (face au centre-ville)
	local gate = center + entrance * inset
	local along = Vector3.new(entrance.Z, 0, entrance.X)
	local arch = Neo.place(zone, "Gate", CFrame.lookAt(gate, gate + entrance), { tint = { glow = color } })
	for _, s in ipairs(arch and {} or { -1, 1 }) do
		local p = gate + along * s * (gap / 2 + 0.8)
		Kit.part(
			zone,
			"GatePillar",
			Vector3.new(1.6, 12, 1.6),
			p + Vector3.new(0, 6, 0),
			P.MetalLight,
			Enum.Material.Metal
		)
		Kit.neon(zone, "GatePillarGlow", Vector3.new(0.3, 11, 1.7), p + Vector3.new(0, 6, 0) + entrance * 0.7, color)
	end
	local beamPos = gate + Vector3.new(0, 12.8, 0)
	local beam = Kit.part(
		zone,
		"GateBeam",
		Vector3.new(gap + 4, 3, 1.2),
		CFrame.lookAt(beamPos, beamPos + entrance),
		Color3.fromRGB(10, 12, 20),
		Enum.Material.Metal
	)
	Kit.label(
		beam,
		Enum.NormalId.Front,
		"ZONE DE JEUX · " .. Layout.studioName(index),
		{ color = color, ppu = 20, maxDistance = 400, padding = 0.08 }
	)
	Kit.label(
		beam,
		Enum.NormalId.Back,
		"ZONE DE JEUX · " .. Layout.studioName(index),
		{ color = color, ppu = 20, maxDistance = 400, padding = 0.08, name = "LabelBack" }
	)
	Kit.neon(
		zone,
		"GateBeamGlow",
		Vector3.new(gap + 4.2, 0.4, 1.4),
		CFrame.lookAt(beamPos, beamPos + entrance) * CFrame.new(0, -1.7, 0),
		color
	)

	-- tours d'angle
	for _, cx in ipairs({ -1, 1 }) do
		for _, cz in ipairs({ -1, 1 }) do
			local p = center + Vector3.new(cx * (h + 2), 0, cz * (h + 2))
			if Neo.place(zone, "Pylon", CFrame.new(p), { scale = 1.25, tint = { glow = color } }) then
				continue
			end
			Kit.part(
				zone,
				"CornerTower",
				Vector3.new(2.4, 16, 2.4),
				p + Vector3.new(0, 8, 0),
				P.Metal,
				Enum.Material.Metal
			)
			Kit.neon(
				zone,
				"CornerStrip",
				Vector3.new(0.4, 12, 2.5),
				p + Vector3.new(0, 8, 0),
				color,
				{ Transparency = 0.2 }
			)
			local cap = Kit.neon(zone, "CornerCap", Vector3.new(2.6, 0.5, 2.6), p + Vector3.new(0, 16.3, 0), color)
			Kit.tag(cap, "AIC_Pulse", { AIC_PulsePhase = (cx + cz) * 0.25 + index * 0.1 })
		end
	end

	-- allée : arrière du studio -> entrée de la zone
	local studioBack = (Layout.studioCFrame(index, count) * CFrame.new(0, 0.15, Layout.LOT_DEPTH / 2 - 1)).Position
	local gateFloor = center + entrance * (h + 0.5) + Vector3.new(0, 0.15, 0)
	Kit.span(zone, "PlotPath", studioBack, gateFloor, 10, 0.3, P.Tile, Enum.Material.Marble)
	local dir = (gateFloor - studioBack).Unit
	local perp = Vector3.new(-dir.Z, 0, dir.X)
	for _, s in ipairs({ -1, 1 }) do
		Kit.span(
			zone,
			"PlotPathEdge",
			studioBack + perp * s * 5 + Vector3.new(0, 0.2, 0),
			gateFloor + perp * s * 5 + Vector3.new(0, 0.2, 0),
			0.4,
			0.1,
			P.Steel,
			Enum.Material.Metal
		)
	end
	return plot
end

return PlatformBuilder
