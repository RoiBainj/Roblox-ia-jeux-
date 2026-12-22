--!nonstrict
--[[
	MarketBuilder — étapes 3 et 4 : le AI CORE MARKET central et ses départements.

	Architecture :
		- rez-de-chaussée dodécagonal (apothème 92, hauteur 32), 12 entrées vitrées alignées sur les
		  12 allées des studios ;
		- couronne vitrée (apothème 60, y 32 → 52) portant l'enseigne « AI CORE MARKET » ;
		- 12 nervures qui montent des angles du bâtiment vers le noyau, cerclées d'un halo néon ;
		- noyau holographique central (tour de verre de 112 studs, colonne de lumière, anneaux et
		  écrans en rotation, balise) ;
		- atrium : 12 quais de transport (un par studio, orientés vers lui) ;
		- 6 départements (secteurs de 60°) : allée centrale, enseigne suspendue, comptoir + vendeur,
		  stands propres au département (Layout.STAND_SLOTS).

	MarketBuilder.build(folder, count) -> { model, departments = { [id] = { model, vendor, stands } },
	                                        hubPads = { [studioIndex] = Part }, screens = { board } }
]]

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Catalog = require(Shared:WaitForChild("CityCatalog"))
local Kit = require(script.Parent.CityKit)
local Layout = require(script.Parent.CityLayout)
local Decor = require(script.Parent.DecorMeshes)

local P = Kit.Palette
local MarketBuilder = {}

local APOTHEM = Layout.MARKET_RADIUS
local VERTEX = APOTHEM / math.cos(math.rad(15))
local SIDE = 2 * APOTHEM * math.tan(math.rad(15))
local H1 = 32 -- hauteur du rez-de-chaussée
local CROWN = 60 -- apothème de la couronne
local H2 = 52
local CORE_H = 170
local RIB_TOP = 150 -- hauteur où les nervures rejoignent le noyau

local VENDORS = {
	GameMarket = "ARIA",
	PublishCenter = "PIXEL",
	AIToolShop = "NEXUS",
	ModelMarket = "MODELA",
	HardwareShop = "VOLT",
	MissionCenter = "ATLAS",
}

-- Repère tourné vers le centre, au rayon r et à l'angle a (radians).
local function facing(r, a, y)
	local pos = Layout.polar(r, a, y or 0)
	return CFrame.lookAt(pos, Vector3.new(0, pos.Y, 0))
end

-- PNJ vendeur : silhouette ancrée + Humanoid pour la plaque de nom (dialogue branché à l'étape 5).
local function vendor(parent, cf, name, role, color)
	local m = Kit.model(parent, "Vendor")
	m:SetAttribute("AIC_Vendor", name)
	local skin = Color3.fromRGB(235, 200, 170)
	local torso =
		Kit.part(m, "Torso", Vector3.new(2, 2, 1), cf * CFrame.new(0, 3, 0), color, Enum.Material.SmoothPlastic)
	local head =
		Kit.part(m, "Head", Vector3.new(1.2, 1.2, 1.2), cf * CFrame.new(0, 4.6, 0), skin, Enum.Material.SmoothPlastic)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Head
	mesh.Scale = Vector3.new(1.25, 1.25, 1.25)
	mesh.Parent = head
	Kit.part(m, "Left Arm", Vector3.new(1, 2, 1), cf * CFrame.new(-1.5, 3, 0), skin)
	Kit.part(m, "Right Arm", Vector3.new(1, 2, 1), cf * CFrame.new(1.5, 3, 0), skin)
	Kit.part(m, "Left Leg", Vector3.new(1, 2, 1), cf * CFrame.new(-0.5, 1, 0), P.Dark)
	Kit.part(m, "Right Leg", Vector3.new(1, 2, 1), cf * CFrame.new(0.5, 1, 0), P.Dark)
	Kit.neon(m, "Badge", Vector3.new(0.6, 0.6, 0.1), cf * CFrame.new(0.5, 3.4, -0.55), P.Cyan)
	local hum = Instance.new("Humanoid")
	hum.DisplayName = ("%s · %s"):format(name, role)
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
	hum.NameDisplayDistance = 40
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	hum.BreakJointsOnDeath = false
	hum.Parent = m
	m.PrimaryPart = torso
	return m
end

local function counter(parent, cf, color)
	-- version Blender (comptoir arrondi), sinon les blocs ci-dessous
	if Decor.place(parent, "Counter", cf, 1, color) then
		return
	end
	Kit.part(
		parent,
		"Counter",
		Vector3.new(9, 3.2, 2.6),
		cf * CFrame.new(0, 1.6, 0),
		Color3.fromRGB(235, 238, 245),
		Enum.Material.Marble
	)
	Kit.neon(parent, "CounterGlow", Vector3.new(9.1, 0.2, 0.2), cf * CFrame.new(0, 0.4, -1.35), color)
	Kit.part(parent, "CounterTop", Vector3.new(9.4, 0.3, 3), cf * CFrame.new(0, 3.35, 0), P.Dark, Enum.Material.Glass)
end

-- Écran posé sur pied, face à l'allée (cf déjà orienté).
local function screenStand(parent, cf, w, h, title, lines, color)
	Kit.part(parent, "Stand", Vector3.new(1, 4, 1), cf * CFrame.new(0, 2, 0), P.Metal, Enum.Material.Metal)
	local s = Kit.part(
		parent,
		"Screen",
		Vector3.new(w, h, 0.4),
		cf * CFrame.new(0, 4 + h / 2, 0),
		P.Dark,
		Enum.Material.Glass
	)
	local b = Kit.board(s, Enum.NormalId.Front, title, #lines, color, { ppu = 30 })
	for i, t in ipairs(lines) do
		b.lines[i].Text = t
	end
	return b
end

local function pedestal(parent, cf, color, title, subtitle)
	Kit.cylinder(
		parent,
		"Pedestal",
		3.2,
		3,
		(cf * CFrame.new(0, 1.5, 0)).Position,
		Color3.fromRGB(230, 232, 240),
		Enum.Material.Marble
	)
	Kit.cylinder(parent, "PedestalGlow", 3.4, 0.2, (cf * CFrame.new(0, 3.05, 0)).Position, color, Enum.Material.Neon)
	local holo = Kit.neon(
		parent,
		"Hologram",
		Vector3.new(1.6, 1.6, 1.6),
		cf * CFrame.new(0, 5, 0),
		color,
		{ Transparency = 0.25 }
	)
	Kit.tag(holo, "AIC_Spin", { AIC_SpinSpeed = 60 })
	Kit.tag(holo, "AIC_Bob", { AIC_BobHeight = 0.5 })
	local plate = Kit.part(
		parent,
		"Plate",
		Vector3.new(4, 1.6, 0.2),
		cf * CFrame.new(0, 2.2, -1.75) * CFrame.Angles(math.rad(-20), 0, 0),
		P.Dark,
		Enum.Material.Metal
	)
	Kit.label(
		plate,
		Enum.NormalId.Front,
		title .. "\n" .. subtitle,
		{ color = color, ppu = 40, maxDistance = 60, padding = 0.05, font = Enum.Font.GothamBold }
	)
	return holo
end

-- Contenu propre à chaque département. `slot(i)` renvoie le repère du stand i (face à l'allée).
local DEPARTMENT_CONTENT = {}

DEPARTMENT_CONTENT.GameMarket = function(m, slot, color)
	local sections = { "NOUVEAUTÉS", "POPULAIRES", "CLASSEMENTS", "RECOMMANDÉS", "STUDIOS" }
	for i = 2, 6 do
		screenStand(
			m,
			slot(i),
			8,
			5,
			sections[i - 1],
			{ "Aucun jeu publié pour l'instant.", "Publie ton jeu au Publish Center." },
			color
		)
	end
	for i = 7, 10 do
		local cf = slot(i)
		Kit.part(m, "Arcade", Vector3.new(3, 6, 2.5), cf * CFrame.new(0, 3, 0), P.Dark, Enum.Material.Metal)
		local s = Kit.neon(
			m,
			"ArcadeScreen",
			Vector3.new(2.4, 1.8, 0.1),
			cf * CFrame.new(0, 4.4, -1.3),
			color,
			{ Transparency = 0.2 }
		)
		Kit.label(s, Enum.NormalId.Front, "JOUER", { color = Color3.new(0, 0, 0), maxDistance = 50 })
	end
end

DEPARTMENT_CONTENT.PublishCenter = function(m, slot, color)
	-- portail de publication
	local cf = slot(4)
	for _, x in ipairs({ -4, 4 }) do
		Kit.part(
			m,
			"PortalPillar",
			Vector3.new(1.2, 12, 1.2),
			cf * CFrame.new(x, 6, 0),
			P.MetalLight,
			Enum.Material.Metal
		)
	end
	local top = Kit.neon(m, "PortalTop", Vector3.new(9.2, 1.2, 1.2), cf * CFrame.new(0, 12.6, 0), color)
	Kit.label(top, Enum.NormalId.Front, "PUBLISH", { color = Color3.new(0, 0, 0) })
	local field =
		Kit.neon(m, "PortalField", Vector3.new(6.8, 11.4, 0.2), cf * CFrame.new(0, 6, 0), color, { Transparency = 0.7 })
	Kit.tag(field, "AIC_Pulse", { AIC_PulsePhase = 0 })
	screenStand(
		m,
		slot(2),
		8,
		5,
		"PUBLIER UN JEU",
		{ "1. Choisis un jeu de ton studio", "2. Description + miniature", "3. Validation puis modération" },
		color
	)
	screenStand(m, slot(3), 8, 5, "STATISTIQUES", { "Joueurs, favoris, versions", "par jeu publié" }, color)
	screenStand(m, slot(5), 8, 5, "VERSIONS", { "Mises à jour et historique", "des jeux publiés" }, color)
	screenStand(
		m,
		slot(6),
		8,
		5,
		"MODÉRATION",
		{ "Chaque publication est vérifiée", "avant d'apparaître au Game Market" },
		color
	)
	for i = 7, 10 do
		local c = slot(i)
		Kit.part(m, "Terminal", Vector3.new(2.4, 4, 1.6), c * CFrame.new(0, 2, 0), P.Dark, Enum.Material.Metal)
		Kit.neon(
			m,
			"TerminalScreen",
			Vector3.new(2, 1.4, 0.1),
			c * CFrame.new(0, 3.4, -0.85),
			color,
			{ Transparency = 0.3 }
		)
	end
end

DEPARTMENT_CONTENT.AIToolShop = function(m, slot, color)
	for i, tool in ipairs(Catalog.Tools) do
		local price = tool.unlock == "level" and ("Niveau " .. tool.level)
			or (("%d %s"):format(tool.price, Catalog.Currency.symbol))
		local holo = pedestal(m, slot(i + 1), color, tool.name, tool.category .. " · " .. price)
		holo:SetAttribute("AIC_ToolId", tool.id)
	end
end

DEPARTMENT_CONTENT.ModelMarket = function(m, slot, color)
	-- aperçus 3D : un modèle d'exemple par stand, sur plateau tournant
	local function turntable(i, title)
		local cf = slot(i)
		Kit.cylinder(
			m,
			"Turntable",
			6,
			1,
			(cf * CFrame.new(0, 0.5, 0)).Position,
			Color3.fromRGB(230, 232, 240),
			Enum.Material.Marble
		)
		Kit.cylinder(m, "TurntableGlow", 6.2, 0.15, (cf * CFrame.new(0, 1.05, 0)).Position, color, Enum.Material.Neon)
		local preview = Kit.model(m, "Preview")
		preview.WorldPivot = cf * CFrame.new(0, 1.1, 0) -- axe de rotation : centre du plateau
		preview:SetAttribute("AIC_Category", title)
		Kit.tag(preview, "AIC_Spin", { AIC_SpinSpeed = 25 })
		local plate =
			Kit.part(m, "Plate", Vector3.new(5, 1.2, 0.2), cf * CFrame.new(0, 1.4, -3.3), P.Dark, Enum.Material.Metal)
		Kit.label(plate, Enum.NormalId.Front, title, { color = color, maxDistance = 60, padding = 0.08 })
		return preview, cf * CFrame.new(0, 1.1, 0)
	end
	local pv, base = turntable(2, "Bâtiments")
	Kit.part(pv, "House", Vector3.new(3, 2.4, 3), base * CFrame.new(0, 1.2, 0), P.White, Enum.Material.SmoothPlastic)
	Kit.glass(pv, "HouseGlass", Vector3.new(3.1, 1, 3.1), base * CFrame.new(0, 1.6, 0))
	Kit.neon(pv, "HouseRoof", Vector3.new(3.4, 0.3, 3.4), base * CFrame.new(0, 2.55, 0), color)
	pv, base = turntable(3, "Véhicules")
	Kit.part(
		pv,
		"Body",
		Vector3.new(2.2, 0.9, 4),
		base * CFrame.new(0, 1, 0),
		Color3.fromRGB(220, 60, 70),
		Enum.Material.SmoothPlastic
	)
	Kit.glass(pv, "Cabin", Vector3.new(1.8, 0.8, 1.8), base * CFrame.new(0, 1.8, 0.2))
	for _, x in ipairs({ -1.1, 1.1 }) do
		for _, z in ipairs({ -1.3, 1.3 }) do
			Kit.cylinder(
				pv,
				"Wheel",
				0.9,
				0.4,
				base * CFrame.new(x, 0.5, z) * CFrame.Angles(0, 0, math.rad(-90)),
				P.Dark,
				Enum.Material.SmoothPlastic
			)
		end
	end
	pv, base = turntable(4, "Personnages")
	Kit.part(pv, "Body", Vector3.new(1.4, 1.6, 0.8), base * CFrame.new(0, 2.2, 0), color)
	Kit.ball(pv, "Head", 1.1, (base * CFrame.new(0, 3.5, 0)).Position, Color3.fromRGB(235, 200, 170))
	Kit.part(pv, "Legs", Vector3.new(1.2, 1.4, 0.7), base * CFrame.new(0, 0.7, 0), P.Dark)
	pv, base = turntable(5, "Décors")
	Kit.cylinder(
		pv,
		"Trunk",
		0.5,
		2,
		(base * CFrame.new(0, 1, 0)).Position,
		Color3.fromRGB(95, 70, 55),
		Enum.Material.Wood
	)
	Kit.ball(
		pv,
		"Leaves",
		2.4,
		(base * CFrame.new(0, 2.6, 0)).Position,
		Color3.fromRGB(70, 170, 95),
		Enum.Material.Grass
	)
	pv, base = turntable(6, "Objets interactifs")
	Kit.part(
		pv,
		"Crate",
		Vector3.new(2, 2, 2),
		base * CFrame.new(0, 1, 0),
		Color3.fromRGB(160, 120, 70),
		Enum.Material.WoodPlanks
	)
	Kit.neon(pv, "Button", Vector3.new(0.8, 0.3, 0.8), base * CFrame.new(0, 2.15, 0), color)
	-- terminaux de recherche / filtres (interface branchée à l'étape 6)
	for i = 7, 10 do
		local c = slot(i)
		Kit.part(m, "SearchKiosk", Vector3.new(2.4, 4, 1.6), c * CFrame.new(0, 2, 0), P.Dark, Enum.Material.Metal)
		local s = Kit.neon(
			m,
			"KioskScreen",
			Vector3.new(2, 1.4, 0.1),
			c * CFrame.new(0, 3.4, -0.85),
			color,
			{ Transparency = 0.2 }
		)
		Kit.label(s, Enum.NormalId.Front, "RECHERCHE", { color = Color3.new(0, 0, 0), maxDistance = 40 })
	end
end

DEPARTMENT_CONTENT.HardwareShop = function(m, slot, color)
	-- les 5 PC du catalogue, de plus en plus imposants
	local pcs = {}
	for _, h in ipairs(Catalog.Hardware) do
		if h.kind == "PC" then
			pcs[#pcs + 1] = h
		end
	end
	for i, h in ipairs(pcs) do
		local cf = slot(i + 1)
		local s = 0.7 + h.tier * 0.22
		Kit.part(
			m,
			"Display",
			Vector3.new(5, 2, 4),
			cf * CFrame.new(0, 1, 0),
			Color3.fromRGB(230, 232, 240),
			Enum.Material.Marble
		)
		local tower = Kit.part(
			m,
			"Tower",
			Vector3.new(1.4 * s, 2.6 * s, 2.4 * s),
			cf * CFrame.new(0, 2 + 1.3 * s, 0.3),
			P.Dark,
			Enum.Material.Metal
		)
		tower:SetAttribute("AIC_HardwareId", h.id)
		Kit.neon(
			m,
			"TowerGlow",
			Vector3.new(0.15, 2.4 * s, 0.15),
			cf * CFrame.new(-0.7 * s - 0.05, 2 + 1.3 * s, -0.9 * s + 0.3),
			color
		)
		local plate =
			Kit.part(m, "Plate", Vector3.new(4.6, 1, 0.2), cf * CFrame.new(0, 1.2, -2.1), P.Dark, Enum.Material.Metal)
		local price = h.price == 0 and "Offert" or (("%d %s"):format(h.price, Catalog.Currency.symbol))
		Kit.label(
			plate,
			Enum.NormalId.Front,
			h.name .. " · " .. price,
			{ color = color, maxDistance = 60, padding = 0.06, font = Enum.Font.GothamBold }
		)
	end
	-- baie de serveurs et accessoires
	local rack = slot(7)
	Kit.part(m, "ServerRack", Vector3.new(3, 8, 2.4), rack * CFrame.new(0, 4, 0), P.Dark, Enum.Material.Metal)
	for k = 0, 5 do
		local led =
			Kit.neon(m, "RackLed", Vector3.new(2.4, 0.15, 0.1), rack * CFrame.new(0, 1.2 + k * 1.2, -1.25), color)
		Kit.tag(led, "AIC_Pulse", { AIC_PulsePhase = k * 0.25 })
	end
	local acc = slot(8)
	Kit.part(
		m,
		"AccessoryTable",
		Vector3.new(5, 2.6, 3),
		acc * CFrame.new(0, 1.3, 0),
		Color3.fromRGB(230, 232, 240),
		Enum.Material.Marble
	)
	Kit.part(m, "Monitor", Vector3.new(3, 1.8, 0.2), acc * CFrame.new(0, 3.8, 0.6), P.Dark, Enum.Material.Glass)
	Kit.part(
		m,
		"Keyboard",
		Vector3.new(2.4, 0.15, 0.8),
		acc * CFrame.new(-0.6, 2.7, -0.6),
		P.Metal,
		Enum.Material.Metal
	)
	Kit.part(m, "Mouse", Vector3.new(0.4, 0.2, 0.6), acc * CFrame.new(1.3, 2.7, -0.6), P.Metal, Enum.Material.Metal)
	local gpu = slot(9)
	Kit.part(
		m,
		"GPUDisplay",
		Vector3.new(4, 2.6, 3),
		gpu * CFrame.new(0, 1.3, 0),
		Color3.fromRGB(230, 232, 240),
		Enum.Material.Marble
	)
	Kit.part(m, "GPU", Vector3.new(3, 0.6, 1.2), gpu * CFrame.new(0, 2.9, 0), P.Dark, Enum.Material.Metal)
	Kit.neon(m, "GPUFan", Vector3.new(0.9, 0.1, 0.9), gpu * CFrame.new(-0.7, 3.25, 0), color)
	Kit.neon(m, "GPUFan", Vector3.new(0.9, 0.1, 0.9), gpu * CFrame.new(0.7, 3.25, 0), color)
	local cool = slot(10)
	Kit.part(
		m,
		"CoolingDisplay",
		Vector3.new(4, 2.6, 3),
		cool * CFrame.new(0, 1.3, 0),
		Color3.fromRGB(230, 232, 240),
		Enum.Material.Marble
	)
	local tube = Kit.cylinder(
		m,
		"CoolantTube",
		0.8,
		3,
		(cool * CFrame.new(0, 4.1, 0)).Position,
		Color3.fromRGB(60, 200, 255),
		Enum.Material.Glass
	)
	tube.Transparency = 0.3
end

DEPARTMENT_CONTENT.MissionCenter = function(m, slot, color)
	screenStand(
		m,
		slot(2),
		10,
		6,
		"MISSIONS DU JOUR",
		{ "Missions branchées à l'étape 6", "(système économique)" },
		color
	)
	screenStand(m, slot(3), 10, 6, "ÉVÉNEMENTS", { "Concours de création", "Game jams entre studios" }, color)
	-- scène d'événements
	local cf = slot(5)
	Kit.cylinder(
		m,
		"EventStage",
		12,
		1,
		(cf * CFrame.new(0, 0.5, 0)).Position,
		Color3.fromRGB(30, 34, 46),
		Enum.Material.Metal
	)
	Kit.cylinder(m, "EventGlow", 12.4, 0.2, (cf * CFrame.new(0, 1.05, 0)).Position, color, Enum.Material.Neon)
	local trophy = Kit.neon(m, "Trophy", Vector3.new(1.6, 2.6, 1.6), cf * CFrame.new(0, 3, 0), color)
	Kit.tag(trophy, "AIC_Spin", { AIC_SpinSpeed = 40 })
	screenStand(
		m,
		slot(6),
		10,
		6,
		"CLASSEMENT DES STUDIOS",
		{ "Basé sur les jeux publiés,", "les joueurs et les missions" },
		color
	)
	for i = 7, 10 do
		local c = slot(i)
		Kit.part(m, "MissionKiosk", Vector3.new(2.4, 4, 1.6), c * CFrame.new(0, 2, 0), P.Dark, Enum.Material.Metal)
		Kit.neon(
			m,
			"KioskScreen",
			Vector3.new(2, 1.4, 0.1),
			c * CFrame.new(0, 3.4, -0.85),
			color,
			{ Transparency = 0.2 }
		)
	end
end

local function department(parent, d, info)
	local m = Kit.model(parent, "Dept_" .. info.id)
	m:SetAttribute("AIC_Department", info.id)
	local phi = Layout.departmentAngle(d)
	local color = info.color
	-- stand i : repère au sol, -Z tourné vers l'allée centrale du secteur
	local function slot(i)
		local s = Layout.STAND_SLOTS[i]
		local a = phi + math.rad(s[2])
		local pos = Layout.polar(s[1], a, 0.5)
		local aisle = Layout.polar(s[1], phi, 0.5)
		return CFrame.lookAt(pos, aisle)
	end
	-- sol du secteur : bande colorée le long de l'allée
	Kit.span(
		m,
		"AisleFloor",
		Layout.polar(32, phi, 0.52),
		Layout.polar(APOTHEM - 1, phi, 0.52),
		Layout.AISLE_HALF_WIDTH * 2,
		0.05,
		Color3.fromRGB(40, 44, 58),
		Enum.Material.Glass
	)
	for _, s in ipairs({ -1, 1 }) do
		local off = Layout.polar(Layout.AISLE_HALF_WIDTH, phi + math.pi / 2) * s
		Kit.span(
			m,
			"AisleEdge",
			Layout.polar(32, phi, 0.58) + off,
			Layout.polar(APOTHEM - 1, phi, 0.58) + off,
			0.4,
			0.05,
			color,
			Enum.Material.Neon
		)
	end
	-- enseigne suspendue au-dessus de l'allée, face à l'atrium
	local signCf = facing(50, phi, 22)
	local sign = Kit.part(m, "DeptSign", Vector3.new(24, 6, 1), signCf, Color3.fromRGB(10, 12, 20), Enum.Material.Metal)
	Kit.label(
		sign,
		Enum.NormalId.Front,
		info.letter .. ". " .. info.title,
		{ color = color, ppu = 20, maxDistance = 300, padding = 0.05 }
	)
	Kit.label(
		sign,
		Enum.NormalId.Back,
		info.letter .. ". " .. info.title,
		{ color = color, ppu = 20, maxDistance = 300, padding = 0.05, name = "LabelBack" }
	)
	Kit.neon(m, "DeptSignGlow", Vector3.new(24.4, 0.4, 1.2), signCf * CFrame.new(0, -3.2, 0), color)
	for _, x in ipairs({ -10, 10 }) do
		Kit.deco(
			m,
			"SignCable",
			Vector3.new(0.15, H1 - 25, 0.15),
			signCf * CFrame.new(x, (H1 - 22) / 2 + 3, 0),
			P.MetalLight,
			Enum.Material.Metal
		)
	end
	-- comptoir + vendeur (stand 1)
	local c = slot(1)
	counter(m, c, color)
	-- le vendeur se tient derrière le comptoir et regarde l'allée
	local behind = (c * CFrame.new(0, 0, 2.6)).Position
	local v =
		vendor(m, CFrame.lookAt(behind, Layout.polar(58, phi, 0.5)), VENDORS[info.id] or "AGENT", info.title, color)
	DEPARTMENT_CONTENT[info.id](m, slot, color)
	-- interactions : parler au vendeur, consulter les stands (fiches affichées par le client)
	Kit.prompt(
		v.PrimaryPart,
		"Parler",
		VENDORS[info.id] or "Vendeur",
		{ AIC_Action = "Vendor", AIC_Department = info.id },
		{ name = "VendorPrompt", distance = 9 }
	)
	local INFO_PARTS = {
		Arcade = true,
		Terminal = true,
		SearchKiosk = true,
		MissionKiosk = true,
		Screen = true,
		Turntable = true,
		ServerRack = true,
		AccessoryTable = true,
		GPUDisplay = true,
		CoolingDisplay = true,
		EventStage = true,
		PortalField = true,
	}
	for _, part in ipairs(m:GetDescendants()) do
		if part:IsA("BasePart") then
			if part:GetAttribute("AIC_ToolId") then
				Kit.prompt(
					part,
					"Consulter",
					"Outil IA",
					{ AIC_Action = "ToolInfo", AIC_ToolId = part:GetAttribute("AIC_ToolId") },
					{ name = "InfoPrompt", distance = 8 }
				)
			elseif part:GetAttribute("AIC_HardwareId") then
				Kit.prompt(
					part,
					"Consulter",
					"Matériel",
					{ AIC_Action = "HardwareInfo", AIC_HardwareId = part:GetAttribute("AIC_HardwareId") },
					{ name = "InfoPrompt", distance = 8 }
				)
			elseif INFO_PARTS[part.Name] then
				Kit.prompt(
					part,
					"Consulter",
					info.title,
					{ AIC_Action = "DeptInfo", AIC_Department = info.id, AIC_Stand = part.Name },
					{ name = "InfoPrompt", distance = 8 }
				)
			end
		end
	end
	return { model = m, vendor = v }
end

local function wallSegment(parent, k)
	local a = math.rad(k * 30)
	local cf = facing(APOTHEM, a, 0) -- -Z vers le centre, X le long du mur
	local door = 6
	local pane = SIDE / 2 - door
	for _, s in ipairs({ -1, 1 }) do
		Kit.glass(
			parent,
			"Facade",
			Vector3.new(pane, H1 - 2, 0.8),
			cf * CFrame.new(s * (door + pane / 2), (H1 - 2) / 2 + 0.5, 0)
		)
		for _, y in ipairs({ 9, 18 }) do
			Kit.part(
				parent,
				"FacadeBeam",
				Vector3.new(pane, 0.6, 1),
				cf * CFrame.new(s * (door + pane / 2), y, 0),
				P.MetalLight,
				Enum.Material.Metal
			)
		end
	end
	Kit.glass(parent, "Facade", Vector3.new(door * 2, H1 - 16, 0.8), cf * CFrame.new(0, 16 + (H1 - 16) / 2, 0))
	Kit.neon(parent, "DoorFrame", Vector3.new(door * 2 + 1, 0.6, 1.1), cf * CFrame.new(0, 15.7, 0), P.Cyan)
	Kit.slidingDoor(parent, cf * CFrame.new(0, 0.5, 0), door, 15, { AIC_DoorKind = "Market" })
	Kit.part(
		parent,
		"Cornice",
		Vector3.new(SIDE + 1, 1.5, 3),
		cf * CFrame.new(0, H1 + 0.25, 0),
		P.MetalLight,
		Enum.Material.Metal
	)
	Kit.neon(parent, "CorniceGlow", Vector3.new(SIDE + 1, 0.4, 0.4), cf * CFrame.new(0, H1 - 0.8, -1.6), P.Cyan)
	Kit.neon(parent, "CorniceGlow", Vector3.new(SIDE + 1, 0.4, 0.4), cf * CFrame.new(0, H1 - 0.8, 1.6), P.Magenta)
	-- auvent d'entrée (vers l'extérieur)
	Kit.part(
		parent,
		"Awning",
		Vector3.new(door * 2 + 6, 0.8, 8),
		cf * CFrame.new(0, 17, 4.4),
		P.MetalLight,
		Enum.Material.Metal
	)
	Kit.neon(parent, "AwningGlow", Vector3.new(door * 2 + 6, 0.2, 0.3), cf * CFrame.new(0, 16.5, 8.3), P.Cyan)
	-- pilier d'angle
	Kit.cylinder(
		parent,
		"Pillar",
		3,
		H1 + 2,
		Layout.polar(VERTEX, a + math.rad(15), (H1 + 2) / 2),
		P.Steel,
		Enum.Material.Metal
	)
end

function MarketBuilder.build(folder, count)
	local model = Kit.model(folder, "AI_CORE_Market")
	local exterior = Kit.model(model, "Building")

	-- sol intérieur
	Kit.cylinder(
		exterior,
		"MarketFloor",
		APOTHEM * 2 + 2,
		0.4,
		Vector3.new(0, 0.3, 0),
		Color3.fromRGB(30, 33, 44),
		Enum.Material.Marble
	)
	Kit.ring(exterior, "FloorInlay", 30, 1, 0.1, 0.52, 48, P.Cyan, Enum.Material.Neon)
	Kit.ring(exterior, "FloorInlay", 52, 0.6, 0.1, 0.52, 48, P.Magenta, Enum.Material.Neon)

	-- rez-de-chaussée : 12 façades avec entrées
	for k = 0, 11 do
		wallSegment(exterior, k)
	end
	-- toit du rez-de-chaussée (12 dalles rayonnantes, de r 36 au bord)
	for k = 0, 11 do
		local a = math.rad(k * 30)
		local inner, outer = 34, APOTHEM + 1
		local cf =
			CFrame.lookAt(Layout.polar((inner + outer) / 2, a, H1 + 1 + (k % 2) * 0.04), Vector3.new(0, H1 + 1, 0))
		Kit.part(
			exterior,
			"Roof",
			Vector3.new(SIDE + 2, 1, outer - inner),
			cf,
			Color3.fromRGB(46, 50, 64),
			Enum.Material.Metal
		)
		Kit.neon(
			exterior,
			"Skylight",
			Vector3.new(SIDE * 0.5, 0.2, (outer - inner) * 0.6),
			cf * CFrame.new(0, -0.6, 0),
			Color3.fromRGB(220, 235, 255)
		)
	end
	-- couronne vitrée et enseigne « AI CORE MARKET »
	local crownSide = 2 * CROWN * math.tan(math.rad(15))
	for k = 0, 11 do
		local a = math.rad(k * 30 + 15)
		local cf = facing(CROWN, a, 0)
		Kit.glass(exterior, "CrownGlass", Vector3.new(crownSide, 10, 0.8), cf * CFrame.new(0, H1 + 7, 0))
		local band = Kit.part(
			exterior,
			"CrownBand",
			Vector3.new(crownSide + 0.4, 9, 1),
			cf * CFrame.new(0, H1 + 16.5, 0),
			Color3.fromRGB(12, 14, 22),
			Enum.Material.Metal
		)
		Kit.label(
			band,
			Enum.NormalId.Back,
			k % 2 == 0 and "AI CORE MARKET" or "DEVELOPER CITY",
			{ color = k % 2 == 0 and P.Cyan or P.Magenta, ppu = 12, maxDistance = 1500, padding = 0.06 }
		)
		Kit.neon(exterior, "CrownGlow", Vector3.new(crownSide + 0.6, 0.5, 1.2), cf * CFrame.new(0, H2 + 0.3, 0), P.Cyan)
	end
	for k = 0, 11 do
		local a = math.rad(k * 30)
		local cf =
			CFrame.lookAt(Layout.polar((34 + CROWN) / 2, a, H2 + 0.8 + (k % 2) * 0.04), Vector3.new(0, H2 + 0.8, 0))
		Kit.part(
			exterior,
			"CrownRoof",
			Vector3.new(2 * CROWN * math.tan(math.rad(15)) + 2, 1, CROWN - 34 + 1),
			cf,
			Color3.fromRGB(46, 50, 64),
			Enum.Material.Metal
		)
	end

	-- 12 nervures vers le noyau + halo néon
	for k = 0, 11 do
		local a = math.rad(k * 30 + 15)
		local from = Layout.polar(VERTEX, a, H1 + 1)
		local to = Layout.polar(18, a, RIB_TOP)
		Kit.span(exterior, "Rib", from, to, 1.6, 1.6, P.MetalLight, Enum.Material.Metal)
		Kit.span(
			exterior,
			"RibGlow",
			from + Vector3.new(0, 1, 0),
			to + Vector3.new(0, 1, 0),
			0.4,
			0.4,
			P.Cyan,
			Enum.Material.Neon
		)
	end
	-- halos posés sur les nervures (hauteur de la nervure au rayon du halo)
	local function ribHeight(r)
		return H1 + 1 + (VERTEX - r) / (VERTEX - 18) * (RIB_TOP - H1 - 1)
	end
	Kit.ring(exterior, "Halo", 50, 1.2, 1.2, ribHeight(50), 48, P.Magenta, Enum.Material.Neon)
	Kit.ring(exterior, "Halo", 30, 1, 1, ribHeight(30), 36, P.Cyan, Enum.Material.Neon)

	-- 3e niveau : tambour vitré (apothème 40) au-dessus de la couronne
	local drumSide = 2 * 40 * math.tan(math.rad(15))
	for k = 0, 11 do
		local cf = facing(40, math.rad(k * 30 + 15), 0)
		Kit.glass(exterior, "DrumGlass", Vector3.new(drumSide, 16, 0.6), cf * CFrame.new(0, H2 + 9.3, 0))
		Kit.neon(
			exterior,
			"DrumGlow",
			Vector3.new(drumSide + 0.4, 0.5, 0.8),
			cf * CFrame.new(0, H2 + 17.5, 0),
			P.Magenta
		)
		Kit.neon(exterior, "DrumGlow", Vector3.new(drumSide + 0.4, 0.3, 0.8), cf * CFrame.new(0, H2 + 5, 0), P.Cyan)
	end

	-- esplanade : colonnes de lumière entre les allées et projecteurs qui balaient le ciel
	local plazaFx = Kit.model(model, "PlazaFX")
	for k = 0, 11 do
		local a = math.rad(k * 30 + 15)
		local base = Layout.polar(120, a, 0)
		Kit.cylinder(plazaFx, "LightColumnBase", 4, 1, base + Vector3.new(0, 0.5, 0), P.Metal, Enum.Material.Metal)
		local col = Kit.cylinder(
			plazaFx,
			"LightColumn",
			1.6,
			30,
			base + Vector3.new(0, 16, 0),
			k % 2 == 0 and P.Cyan or P.Magenta,
			Enum.Material.Neon,
			{
				Transparency = 0.35,
				CanCollide = false,
				CanQuery = false,
				CastShadow = false,
			}
		)
		Kit.tag(col, "AIC_Pulse", { AIC_PulsePhase = k / 12, AIC_PulseMin = 0.2, AIC_PulseMax = 0.8 })
	end
	for k = 0, 7 do
		local a = math.rad(k * 45 + 22.5)
		local base = Layout.polar(122, a, 1)
		local sweep = Kit.model(plazaFx, "Searchlight")
		Kit.cylinder(sweep, "SearchlightBase", 5, 2, base + Vector3.new(0, 1, 0), P.Steel, Enum.Material.DiamondPlate)
		-- faisceau incliné vers l'extérieur ; la rotation du modèle autour de sa base le fait balayer
		local tip = base + Layout.polar(80, a) + Vector3.new(0, 220, 0)
		Kit.span(
			sweep,
			"Beam",
			base + Vector3.new(0, 2, 0),
			tip,
			3,
			3,
			k % 2 == 0 and P.Cyan or P.Magenta,
			Enum.Material.Neon,
			{ Transparency = 0.8 }
		)
		sweep.WorldPivot = CFrame.new(base)
		Kit.tag(sweep, "AIC_Spin", { AIC_SpinSpeed = k % 2 == 0 and 7 or -7 })
	end

	-- noyau holographique
	local core = Kit.model(model, "HoloCore")
	-- StreamingEnabled : le noyau reste chargé partout, c'est le repère de toute la ville
	core.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	Kit.cylinder(core, "CoreBase", 34, 3, Vector3.new(0, 1.5, 0), Color3.fromRGB(230, 232, 240), Enum.Material.Marble)
	Kit.cylinder(core, "CoreBaseGlow", 34.4, 0.3, Vector3.new(0, 3.1, 0), P.Cyan, Enum.Material.Neon)
	local shell = Kit.cylinder(
		core,
		"CoreShell",
		28,
		CORE_H,
		Vector3.new(0, CORE_H / 2, 0),
		Color3.fromRGB(120, 200, 255),
		Enum.Material.Glass
	)
	shell.Transparency = 0.6
	shell.Reflectance = 0.2
	local column =
		Kit.cylinder(core, "CoreColumn", 8, CORE_H, Vector3.new(0, CORE_H / 2, 0), P.Cyan, Enum.Material.Neon)
	column.CanCollide = false
	Kit.tag(column, "AIC_Pulse", { AIC_PulsePhase = 0, AIC_PulseMin = 0, AIC_PulseMax = 0.35 })
	for y = 16, CORE_H - 8, 24 do
		Kit.ring(core, "CoreBand", 14.2, 0.5, 0.6, y, 16, P.Magenta, Enum.Material.Neon)
	end
	local crown = Kit.neon(
		core,
		"CoreCrown",
		Vector3.new(16, 16, 16),
		Vector3.new(0, CORE_H + 6, 0),
		P.Cyan,
		{ Transparency = 0.15 }
	)
	crown.Shape = Enum.PartType.Ball
	Kit.tag(crown, "AIC_Pulse", { AIC_PulsePhase = 0.5, AIC_PulseMin = 0, AIC_PulseMax = 0.4 })
	Kit.light(crown, P.Cyan, 60, 3)
	local beam =
		Kit.neon(core, "Beacon", Vector3.new(2, 120, 2), Vector3.new(0, CORE_H + 70, 0), P.Cyan, { Transparency = 0.5 })
	beam.Shape = Enum.PartType.Cylinder
	beam.CFrame = CFrame.new(0, CORE_H + 70, 0) * CFrame.Angles(0, 0, math.rad(90))
	beam.Size = Vector3.new(120, 2, 2)
	-- anneaux et écrans holographiques en rotation (animés côté client)
	for i, spec in ipairs({
		{ r = 26, y = 70, speed = 12 },
		{ r = 22, y = 105, speed = -18 },
		{ r = 30, y = 158, speed = 9 },
	}) do
		local ring = Kit.model(core, "HoloRing_" .. i)
		Kit.ring(
			ring,
			"RingSegment",
			spec.r,
			0.8,
			0.8,
			spec.y,
			24,
			i % 2 == 1 and P.Cyan or P.Magenta,
			Enum.Material.Neon
		)
		ring.WorldPivot = CFrame.new(0, spec.y, 0)
		Kit.tag(ring, "AIC_Spin", { AIC_SpinSpeed = spec.speed })
	end
	-- satellites holographiques en orbite autour du noyau
	local orbit = Kit.model(core, "HoloOrbit")
	for k = 0, 3 do
		local sat = Kit.neon(
			orbit,
			"Satellite",
			Vector3.new(4, 4, 4),
			Layout.polar(40, math.rad(k * 90), 88),
			k % 2 == 0 and P.Magenta or P.Cyan,
			{ Transparency = 0.2 }
		)
		sat.Shape = Enum.PartType.Ball
	end
	orbit.WorldPivot = CFrame.new(0, 88, 0)
	Kit.tag(orbit, "AIC_Spin", { AIC_SpinSpeed = 20 })
	-- logo holographique « AI CORE » au-dessus de la couronne (deux panneaux croisés, en rotation)
	local logo = Kit.model(core, "HoloLogo")
	for k = 0, 1 do
		local panel = Kit.deco(
			logo,
			"LogoPanel",
			Vector3.new(44, 12, 0.2),
			CFrame.new(0, CORE_H + 26, 0) * CFrame.Angles(0, math.rad(k * 90), 0),
			P.Dark,
			Enum.Material.Glass
		)
		panel.Transparency = 1
		for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
			Kit.label(
				panel,
				face,
				"AI CORE",
				{ color = P.Cyan, stroke = P.Magenta, ppu = 10, maxDistance = 3000, name = "Logo" .. face.Name }
			)
		end
	end
	logo.WorldPivot = CFrame.new(0, CORE_H + 26, 0)
	Kit.tag(logo, "AIC_Spin", { AIC_SpinSpeed = 14 })

	local screens = Kit.model(core, "HoloScreens")
	screens.WorldPivot = CFrame.new(0, 44, 0)
	Kit.tag(screens, "AIC_Spin", { AIC_SpinSpeed = 8 })
	local boards = {}
	local headlines = {
		{ "AI CORE MARKET", { "Le cœur de Developer City", ("%d studios · 6 départements"):format(count) } },
		{ "GAME MARKET", { "Découvre et joue aux jeux", "des studios de la ville" } },
		{ "AI TOOL SHOP", { ("%d outils IA"):format(#Catalog.Tools), "à débloquer ou acheter" } },
		{ "HARDWARE SHOP", { "Du PC Starter", "à l'AI Supercomputer" } },
	}
	for i = 1, 4 do
		local a = math.rad((i - 1) * 90)
		local cf = CFrame.lookAt(Layout.polar(26, a, 44), Layout.polar(60, a, 44)) -- face vers l'extérieur
		local s = Kit.deco(
			screens,
			"HoloScreen",
			Vector3.new(18, 10, 0.3),
			cf,
			Color3.fromRGB(8, 12, 22),
			Enum.Material.Glass
		)
		s.Transparency = 0.2
		local h = headlines[i]
		local b = Kit.board(
			s,
			Enum.NormalId.Front,
			h[1],
			#h[2],
			i % 2 == 1 and P.Cyan or P.Magenta,
			{ ppu = 16, maxDistance = 400 }
		)
		for j, t in ipairs(h[2]) do
			b.lines[j].Text = t
		end
		boards[i] = b
	end

	-- atrium : quais de transport vers chaque studio (orientés vers lui)
	local hubPads = {}
	local hubSigns = {}
	local transit = Kit.model(model, "TransitHub")
	for i = 1, count do
		local a = Layout.studioAngle(i, count)
		local pos = Layout.polar(Layout.HUB_STATION_RADIUS, a, 0.6)
		local pad =
			Kit.cylinder(transit, "HubPad_" .. i, 6.5, 0.4, pos, Color3.fromRGB(28, 32, 44), Enum.Material.Metal)
		pad:SetAttribute("AIC_TransitTarget", i)
		local glow = Kit.cylinder(
			transit,
			"HubPadGlow",
			7,
			0.15,
			pos + Vector3.new(0, 0.25, 0),
			Layout.studioColor(i),
			Enum.Material.Neon
		)
		glow.CanCollide = false
		-- version Blender : le cylindre « HubPad » reste (collision, invite, attribut) mais devient invisible
		if Decor.place(transit, "HubPad", CFrame.new(pos - Vector3.new(0, 0.2, 0)), 1, Layout.studioColor(i)) then
			pad.Transparency = 1
			pad.CastShadow = false
			glow:Destroy()
		end
		local post = Kit.part(
			transit,
			"HubPadSign",
			Vector3.new(6, 2.2, 0.3),
			CFrame.lookAt(Layout.polar(Layout.HUB_STATION_RADIUS + 4.5, a, 3.5), Vector3.new(0, 3.5, 0)),
			Color3.fromRGB(10, 12, 20),
			Enum.Material.Metal
		)
		hubSigns[i] = Kit.label(
			post,
			Enum.NormalId.Front,
			Layout.studioName(i),
			{ color = Layout.studioColor(i), maxDistance = 80, padding = 0.08, name = "Destination" }
		)
		Kit.prompt(
			pad,
			"Aller à " .. Layout.studioName(i),
			"Transport rapide",
			{ AIC_Action = "Transit", AIC_Target = "Studio", AIC_To = i },
			{ name = "TransitPrompt", distance = 6 }
		)
		hubPads[i] = pad
	end

	-- départements
	local departments = {}
	for d, info in ipairs(Layout.DEPARTMENTS) do
		departments[info.id] = department(model, d, info)
	end

	-- éclairage intérieur (peu de sources : une par département + le noyau)
	for d = 1, #Layout.DEPARTMENTS do
		local p = Kit.neon(
			model,
			"DeptLight",
			Vector3.new(10, 0.2, 10),
			Layout.polar(70, Layout.departmentAngle(d), H1 - 0.6),
			Color3.fromRGB(230, 240, 255)
		)
		Kit.light(p, Color3.fromRGB(230, 240, 255), 40, 1.2)
	end

	return { model = model, departments = departments, hubPads = hubPads, hubSigns = hubSigns, screens = boards }
end

return MarketBuilder
