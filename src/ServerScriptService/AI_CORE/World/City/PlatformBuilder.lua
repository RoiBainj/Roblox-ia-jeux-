--!nonstrict
--[[
	PlatformBuilder — étape 1 : l'île circulaire, la mer, l'esplanade, la route circulaire,
	les trottoirs, les 12 allées radiales, les parcs et l'éclairage public.

	PlatformBuilder.build(folder, count) -> Folder "Platform"
]]

local Kit = require(script.Parent.CityKit)
local Layout = require(script.Parent.CityLayout)
local Decor = require(script.Parent.DecorMeshes)

local P = Kit.Palette
local PlatformBuilder = {}

-- Décors : version Blender (DecorMeshes) si les modèles sont importés, sinon blocs ci-dessous.
local function streetLight(parent, pos, facing, color, withLight)
	local base = CFrame.lookAt(pos, Vector3.new(facing.X, pos.Y, facing.Z))
	local mesh = Decor.place(parent, "StreetLight", base, 1, color)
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

local function tree(parent, pos, scale)
	scale = scale or 1
	-- feuillus et conifères en alternance, orientation variée (déterministe : même ville à chaque fois)
	local h = math.floor(pos.X * 7 + pos.Z * 13) % 5
	local cf = CFrame.new(pos) * CFrame.Angles(0, math.rad(h * 72), 0)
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
	local mesh = Decor.place(parent, "Bench", cf)
	if mesh then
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

-- Parc entre deux allées : pelouse, arbres, bancs, bassin lumineux et « fleurs » holographiques.
local function park(parent, index, count)
	local angle = Layout.parkAngle(index, count)
	local m = Kit.model(parent, "Park_" .. index)
	local r = 178
	local center = Layout.polar(r, angle)
	local cf = CFrame.lookAt(center, Vector3.new(0, 0, 0))
	Kit.cylinder(m, "Lawn", 64, 0.3, center + Vector3.new(0, 0.05, 0), P.Grass, Enum.Material.Grass)
	Kit.cylinder(m, "PoolRim", 16, 1.2, center + Vector3.new(0, 0.6, 0), P.MetalLight, Enum.Material.Metal)
	local water = Kit.cylinder(
		m,
		"Pool",
		14,
		0.3,
		center + Vector3.new(0, 1.1, 0),
		Color3.fromRGB(40, 140, 220),
		Enum.Material.Glass
	)
	water.Transparency = 0.3
	water.CanCollide = false
	-- version Blender : fontaine sculptée ; le rebord en bloc reste comme collision invisible
	if Decor.place(m, "Fountain", CFrame.new(center), 1, Layout.studioColor(index)) then
		m.PoolRim.Transparency = 1
		m.PoolRim.CastShadow = false
		water:Destroy()
	end
	-- buissons fleuris et rochers (seulement si les modèles Blender sont disponibles)
	for k, spot in ipairs({
		Vector3.new(13, 0, -5),
		Vector3.new(-13, 0, 5),
		Vector3.new(-4, 0, -14),
		Vector3.new(4, 0, 14),
	}) do
		Decor.place(m, "Bush", cf * CFrame.new(spot) * CFrame.Angles(0, math.rad(k * 97), 0))
	end
	for k, spot in ipairs({ Vector3.new(16, 0, 8), Vector3.new(-16, 0, -8) }) do
		Decor.place(m, "Rock", cf * CFrame.new(spot) * CFrame.Angles(0, math.rad(k * 140), 0))
	end
	local holo =
		Kit.neon(m, "HoloFlower", Vector3.new(3, 3, 3), center + Vector3.new(0, 5, 0), Layout.studioColor(index))
	holo.Shape = Enum.PartType.Ball
	Kit.tag(holo, "AIC_Bob", { AIC_BobHeight = 1.2 })
	Kit.light(holo, Layout.studioColor(index), 18, 1)
	for k = 0, 4 do
		local a = math.rad(k * 72 + 20)
		tree(m, center + Vector3.new(math.cos(a) * 22, 0, math.sin(a) * 22), 0.9 + (k % 2) * 0.25)
	end
	bench(m, cf * CFrame.new(-9, 0, -10) * CFrame.Angles(0, math.rad(180), 0))
	bench(m, cf * CFrame.new(9, 0, 10))
	-- poubelle à côté de chaque banc (seulement si le modèle Blender est disponible)
	Decor.place(
		m,
		"Bin",
		cf * CFrame.new(-5, 0, -10) * CFrame.Angles(0, math.rad(180), 0),
		1,
		Layout.studioColor(index)
	)
	Decor.place(m, "Bin", cf * CFrame.new(5, 0, 10), 1, Layout.studioColor(index))
	return m
end

function PlatformBuilder.build(folder, count)
	local root = Instance.new("Folder")
	root.Name = "Platform"
	root.Parent = folder

	local R = Layout.ISLAND_RADIUS
	-- île : dalle de 8 studs, dessus à y = 0 ; liseré néon et « falaise » métallique
	Kit.cylinder(root, "Island", R * 2, 8, Vector3.new(0, -4, 0), Color3.fromRGB(62, 66, 78), Enum.Material.Concrete)
	Kit.cylinder(
		root,
		"IslandLawn",
		(R - 6) * 2,
		0.2,
		Vector3.new(0, 0.02, 0),
		Color3.fromRGB(58, 120, 72),
		Enum.Material.Grass,
		{
			CanCollide = false,
		}
	)
	Kit.ring(root, "Rim", R - 1, 2, 1.2, 0.5, 96, P.Cyan, Enum.Material.Neon)
	Kit.ring(root, "Cliff", R + 2, 4, 6, -3.5, 96, P.Metal, Enum.Material.DiamondPlate)
	local sea = Kit.part(
		root,
		"Sea",
		Vector3.new(2048, 1, 2048),
		Vector3.new(0, -7, 0),
		Color3.fromRGB(20, 70, 120),
		Enum.Material.Glass
	)
	sea.Transparency = 0.15
	sea.Reflectance = 0.25
	sea.CastShadow = false

	-- esplanade du Market
	Kit.cylinder(root, "Plaza", Layout.PLAZA_RADIUS * 2, 0.3, Vector3.new(0, 0.1, 0), P.Tile, Enum.Material.Marble)
	Kit.ring(root, "PlazaEdge", Layout.PLAZA_RADIUS, 1.5, 0.3, 0.3, 64, P.Cyan, Enum.Material.Neon)
	Kit.ring(root, "PlazaInlay", 112, 0.8, 0.3, 0.28, 64, P.Magenta, Enum.Material.Neon)

	-- route circulaire : chaussée, ligne centrale en tirets, bordures néon, trottoirs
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
			Enum.Material.Neon
		)
	end
	Kit.ring(root, "Sidewalk", RR - RW / 2 - SW / 2, SW, 0.5, 0.2, 64, P.Concrete, Enum.Material.Concrete)
	Kit.ring(root, "Sidewalk", RR + RW / 2 + SW / 2, SW, 0.5, 0.2, 64, P.Concrete, Enum.Material.Concrete)
	Kit.ring(root, "Curb", RR - RW / 2, 0.6, 0.6, 0.35, 64, P.Cyan, Enum.Material.Neon)
	Kit.ring(root, "Curb", RR + RW / 2, 0.6, 0.6, 0.35, 64, P.Cyan, Enum.Material.Neon)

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
			Enum.Material.Marble
		)
		Kit.span(
			paths,
			"Walk",
			Layout.polar(roadOut, a, 0.15),
			Layout.polar(lot + 1, a, 0.15),
			Layout.PATH_WIDTH,
			0.3,
			P.Tile,
			Enum.Material.Marble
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
		-- bordures néon de l'allée (couleur du studio) : la ville se lit depuis le centre
		local side = Layout.polar(Layout.PATH_WIDTH / 2, a + math.pi / 2)
		for _, s in ipairs({ -1, 1 }) do
			Kit.span(
				paths,
				"Edge",
				Layout.polar(inner, a, 0.35) + side * s,
				Layout.polar(roadIn, a, 0.35) + side * s,
				0.5,
				0.1,
				color,
				Enum.Material.Neon
			)
		end
		-- flèches lumineuses vers le studio (pulsées côté client)
		for k = 1, 3 do
			local arrow = Kit.neon(
				paths,
				"Arrow",
				Vector3.new(4, 0.08, 1.2),
				CFrame.lookAt(Layout.polar(140 + k * 22, a, 0.34), Layout.polar(400, a, 0.34)),
				color
			)
			Kit.tag(arrow, "AIC_Pulse", { AIC_PulsePhase = k * 0.4 })
		end
		-- éclairage le long de l'allée
		for _, r in ipairs({ 150, 200 }) do
			for _, s in ipairs({ -1, 1 }) do
				streetLight(paths, Layout.polar(r, a) + side * s * 1.6, Layout.polar(r, a) - side * s * 4, color)
			end
		end
	end

	-- éclairage de la route (trottoir extérieur) et parcs entre les allées
	for i = 0, 23 do
		local a = math.rad(i * 15 + 7.5)
		streetLight(root, Layout.polar(RR + RW / 2 + 3, a, 0.45), Vector3.new(0, 0, 0), P.Cyan, true)
	end
	for i = 1, count do
		park(root, i, count)
	end

	-- arbres d'ornement entre les zones de jeux (hors des zones, vérifié dans CityLayout)
	for i = 1, count do
		local a = Layout.parkAngle(i, count)
		for _, r in ipairs({ 300, 360 }) do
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
	local color = Layout.studioColor(index)
	local h = plotSize / 2
	local zone = Kit.model(parent, "PlotDecor")
	local plot = Kit.part(
		parent,
		"Plot",
		Vector3.new(plotSize, 0.2, plotSize),
		center + Vector3.new(0, 0.05, 0),
		Color3.fromRGB(40, 45, 56),
		Enum.Material.Slate
	)

	-- damier 4×4 et grille lumineuse
	local tiles = 4
	local tile = plotSize / tiles
	for ix = 0, tiles - 1 do
		for iz = 0, tiles - 1 do
			local pos = center + Vector3.new(-h + tile * (ix + 0.5), 0.17, -h + tile * (iz + 0.5))
			local shade = (ix + iz) % 2 == 0 and Color3.fromRGB(52, 58, 72) or Color3.fromRGB(44, 49, 62)
			Kit.deco(zone, "Tile", Vector3.new(tile - 0.6, 0.05, tile - 0.6), pos, shade, Enum.Material.Slate)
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
			{ Transparency = 0.65 }
		)
		Kit.neon(
			zone,
			"GridLine",
			Vector3.new(plotSize - 2, 0.04, 0.3),
			center + Vector3.new(0, 0.2, off),
			color,
			{ Transparency = 0.65 }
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
		Color3.fromRGB(30, 34, 44),
		Enum.Material.Slate,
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
	for _, s in ipairs({ -1, 1 }) do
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
				Vector3.new(2.5, 12, 0.3),
				p + Vector3.new(0, 8, 0),
				color,
				{ Transparency = 0.2 }
			)
			local cap = Kit.neon(zone, "CornerCap", Vector3.new(3, 1.2, 3), p + Vector3.new(0, 16.6, 0), color)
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
			color,
			Enum.Material.Neon
		)
	end
	return plot
end

return PlatformBuilder
