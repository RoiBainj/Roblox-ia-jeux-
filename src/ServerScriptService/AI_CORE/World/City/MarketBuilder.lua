--!nonstrict
--[[
	MarketBuilder — étapes 3 et 4 : le AI CORE MARKET central et ses départements.

	Architecture :
		- rez-de-chaussée dodécagonal (apothème 92, hauteur 32), 12 entrées vitrées alignées sur les
		  12 allées des studios ;
		- couronne vitrée (apothème 60, y 32 → 52) : galerie de la Developer Tower (Hall of Fame,
		  Developer Awards, statistiques mondiales, mur de classement), ouverte sur une terrasse
		  desservie par deux grands escaliers extérieurs ;
		- Developer Tower (modèle « HoloCore », toujours chargé) : 4 volumes à 12 pans, fenêtres
		  éclairées, 4 écrans géants, mât ;
		- esplanade : 5 stands du Developer Market, cafés, jardinières ;
		- atrium : 12 quais de transport (un par studio, orientés vers lui) ;
		- 6 départements (secteurs de 60°) : allée centrale, enseigne suspendue, comptoir + vendeur,
		  stands propres au département (Layout.STAND_SLOTS).

	MarketBuilder.build(folder, count) -> { model, departments = { [id] = { model, vendor, stands } },
	                                        hubPads = { [studioIndex] = Part }, screens = { board } }
]]

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Catalog = require(Shared:WaitForChild("CityCatalog"))
local ThemeScenes = require(Shared:WaitForChild("ThemeScenes"))
local Kit = require(script.Parent.CityKit)
local Layout = require(script.Parent.CityLayout)
local Decor = require(script.Parent.DecorMeshes)
local Neo = require(script.Parent.NeoMeshes)

local P = Kit.Palette
local MarketBuilder = {}

local APOTHEM = Layout.MARKET_RADIUS
local VERTEX = APOTHEM / math.cos(math.rad(15))
local SIDE = 2 * APOTHEM * math.tan(math.rad(15))
local H1 = 32 -- hauteur du rez-de-chaussée
local CROWN = 60 -- apothème de la couronne
local H2 = 52
local CORE_H = 170
local TERRACE = H1 + 1.54 -- dessus du toit du rez-de-chaussée : terrasse et galerie

local MENUS = {
	GameMarket = "store",
	PublishCenter = "publish",
	AIToolShop = "models",
	ModelMarket = "themes",
	HardwareShop = "hardware",
	MissionCenter = "missions",
}

-- Invite « Ouvrir » d'un stand : le client (AI_CORE_Stands) affiche le menu Catalog.Stands[menu].
-- `item` : article mis en avant. `text` : nom affiché, par défaut le titre du menu.
local function openPrompt(part, menu, opts)
	opts = opts or {}
	return Kit.prompt(
		part,
		"Ouvrir",
		opts.text or Catalog.Stands[menu].title,
		{ AIC_Action = "Stand", AIC_Menu = menu, AIC_Item = opts.item },
		{ name = "StandPrompt", distance = opts.distance or 9 }
	)
end

-- Repère tourné vers le centre, au rayon r et à l'angle a (radians).
local function facing(r, a, y)
	local pos = Layout.polar(r, a, y or 0)
	return CFrame.lookAt(pos, Vector3.new(0, pos.Y, 0))
end

-- PNJ vendeur : silhouette ancrée + Humanoid pour la plaque de nom.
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

-- Borne avec écran (cf : sol du stand).
local function kiosk(parent, cf, color, text)
	Kit.part(parent, "Kiosk", Vector3.new(2.4, 4, 1.6), cf * CFrame.new(0, 2, 0), P.Dark, Enum.Material.Metal)
	local s = Kit.neon(
		parent,
		"KioskScreen",
		Vector3.new(2, 1.4, 0.1),
		cf * CFrame.new(0, 3.4, -0.85),
		color,
		{ Transparency = 0.2 }
	)
	Kit.label(s, Enum.NormalId.Front, text, { color = Color3.new(0, 0, 0), maxDistance = 40 })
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
		kiosk(m, slot(i), color, "PUBLIER")
	end
end

DEPARTMENT_CONTENT.AIToolShop = function(m, slot, color)
	for i, model in ipairs(Catalog.Models) do
		local price = model.price == 0 and "Gratuit" or (("%d %s"):format(model.price, Catalog.Currency.symbol))
		local holo = pedestal(m, slot(i + 1), color, model.name, "Modèle IA · " .. price)
		holo:SetAttribute("AIC_ModelId", model.id)
	end
	for i = #Catalog.Models + 2, 10 do
		kiosk(m, slot(i), color, "MODÈLES")
	end
end

DEPARTMENT_CONTENT.ModelMarket = function(m, slot, color)
	-- un décor par stand : maquette de mini-parcours sur plateau tournant
	for i, theme in ipairs(Catalog.Themes) do
		local cf = slot(i + 1)
		local colors = ThemeScenes[theme.id]
		local turntable = Kit.cylinder(
			m,
			"Turntable",
			6,
			1,
			(cf * CFrame.new(0, 0.5, 0)).Position,
			Color3.fromRGB(230, 232, 240),
			Enum.Material.Marble
		)
		turntable:SetAttribute("AIC_ThemeId", theme.id)
		Kit.cylinder(m, "TurntableGlow", 6.2, 0.15, (cf * CFrame.new(0, 1.05, 0)).Position, color, Enum.Material.Neon)
		local base = cf * CFrame.new(0, 1.1, 0)
		local preview = Kit.model(m, "Preview")
		preview.WorldPivot = base -- axe de rotation : centre du plateau
		preview:SetAttribute("AIC_Category", theme.name)
		Kit.tag(preview, "AIC_Spin", { AIC_SpinSpeed = 25 })
		Kit.cylinder(preview, "Floor", 5.4, 0.3, (base * CFrame.new(0, 0.2, 0)).Position, colors[3])
		for k = 1, 3 do
			local at = base * CFrame.new(-3 + k * 1.5, 0.4 + k * 0.7, (k - 2) * 0.8)
			Kit.part(preview, "Platform", Vector3.new(1.3, 0.3, 1.3), at, colors[4], Enum.Material.SmoothPlastic)
			Kit.ball(preview, "Coin", 0.5, (at * CFrame.new(0, 0.7, 0)).Position, colors[5], Enum.Material.Neon)
		end
		Kit.neon(preview, "Flag", Vector3.new(0.3, 2.4, 0.3), base * CFrame.new(1.5, 3.8, 0.8), colors[6])
		local plate =
			Kit.part(m, "Plate", Vector3.new(5, 1.2, 0.2), cf * CFrame.new(0, 1.4, -3.3), P.Dark, Enum.Material.Metal)
		Kit.label(plate, Enum.NormalId.Front, theme.name, { color = color, maxDistance = 60, padding = 0.08 })
	end
	for i = #Catalog.Themes + 2, 10 do
		kiosk(m, slot(i), color, "DÉCORS")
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
		{ "Joue, crée, publie :", "récupère tes récompenses ici" },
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
		kiosk(m, slot(i), color, "QUÊTES")
	end
end

-- présentoirs qui ouvrent le menu, et article mis en avant par ceux du matériel
local STAND_PARTS = { Arcade = true, Kiosk = true, Screen = true, EventStage = true, PortalField = true }
local STAND_ITEMS = {
	ServerRack = "ServerRack",
	AccessoryTable = "Monitor4K",
	GPUDisplay = "GPUNova",
	CoolingDisplay = "LiquidCooling",
}

local function department(parent, d, info)
	local menu = MENUS[info.id]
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
		vendor(m, CFrame.lookAt(behind, Layout.polar(58, phi, 0.5)), Catalog.Stands[menu].vendor, info.title, color)
	DEPARTMENT_CONTENT[info.id](m, slot, color)
	-- le vendeur et chaque présentoir ouvrent le menu du département
	openPrompt(v.PrimaryPart, menu, { text = Catalog.Stands[menu].vendor })
	for _, part in ipairs(m:GetDescendants()) do
		if part:IsA("BasePart") then
			local item = part:GetAttribute("AIC_ModelId")
				or part:GetAttribute("AIC_HardwareId")
				or part:GetAttribute("AIC_ThemeId")
				or STAND_ITEMS[part.Name]
			if item or STAND_PARTS[part.Name] then
				openPrompt(part, menu, { item = item, distance = 8 })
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
	Kit.neon(parent, "DoorFrame", Vector3.new(door * 2 + 1, 0.6, 1.1), cf * CFrame.new(0, 15.7, 0), P.Warm)
	Kit.slidingDoor(parent, cf * CFrame.new(0, 0.5, 0), door, 15, { AIC_DoorKind = "Market" })
	Kit.part(
		parent,
		"Cornice",
		Vector3.new(SIDE + 1, 1.5, 3),
		cf * CFrame.new(0, H1 + 0.25, 0),
		P.MetalLight,
		Enum.Material.Metal
	)
	Kit.neon(parent, "CorniceGlow", Vector3.new(SIDE + 1, 0.4, 0.4), cf * CFrame.new(0, H1 - 0.8, 1.6), P.Warm)
	-- auvent d'entrée (vers l'extérieur)
	Kit.part(
		parent,
		"Awning",
		Vector3.new(door * 2 + 6, 0.8, 8),
		cf * CFrame.new(0, 17, 4.4),
		P.MetalLight,
		Enum.Material.Metal
	)
	Kit.neon(parent, "AwningGlow", Vector3.new(door * 2 + 6, 0.2, 0.3), cf * CFrame.new(0, 16.5, 8.2), P.Warm)
	-- pilier d'angle (dissimulé par la colonne arborescente du modèle « MarketShell »)
	Kit.cylinder(
		parent,
		"Pillar",
		3,
		H1 + 2,
		Layout.polar(VERTEX, a + math.rad(15), (H1 + 2) / 2),
		P.White,
		Enum.Material.SmoothPlastic
	)
end

-- Repère tourné vers l'extérieur (-Z s'éloigne du centre).
local function outward(r, a, y)
	return facing(r, a, y) * CFrame.Angles(0, math.pi, 0)
end

-- Developer Tower. Le modèle garde le nom « HoloCore » et ses pièces « CoreShell » / « HoloLogo ».
local TIERS = {
	{ r = 40, y0 = 53.6, y1 = 83 },
	{ r = 33, y0 = 83, y1 = 143 },
	{ r = 27, y0 = 143, y1 = 203 },
	{ r = 20, y0 = 203, y1 = 253 },
	{ r = 12, y0 = 253, y1 = 277 },
}

local function tower(model)
	local core = Kit.model(model, "HoloCore")
	-- StreamingEnabled : la tour reste chargée partout, c'est le repère de toute la ville
	core.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	-- pied de la tour dans l'atrium : socle en marbre, fût et colonnes
	Kit.cylinder(core, "CoreBase", 34, 3, Vector3.new(0, 1.5, 0), P.White, Enum.Material.Marble)
	Kit.cylinder(core, "CoreBaseGlow", 34.4, 0.3, Vector3.new(0, 3.1, 0), P.Gold, Enum.Material.Metal)
	Kit.cylinder(core, "CoreShell", 28, CORE_H, Vector3.new(0, CORE_H / 2, 0), P.Navy, Enum.Material.Metal)
	for k = 0, 11 do
		local a = math.rad(k * 30)
		Kit.deco(core, "CoreFin", Vector3.new(0.8, 50, 1), facing(14.2, a, 28), P.MetalLight, Enum.Material.Metal)
		Kit.neon(
			core,
			"CoreLight",
			Vector3.new(0.5, 44, 0.3),
			facing(14, a + math.rad(15), 27),
			P.Warm:Lerp(P.Dark, 0.3)
		)
	end
	for k = 0, 3 do
		local plate = Kit.deco(
			core,
			"CoreSign",
			Vector3.new(16, 3, 0.4),
			outward(16, math.rad(k * 90), 12),
			P.Dark,
			Enum.Material.Metal
		)
		Kit.label(
			plate,
			Enum.NormalId.Front,
			"Ⓜ STATION CENTRALE",
			{ color = P.White, ppu = 20, padding = 0.08, maxDistance = 150 }
		)
	end
	Kit.cylinder(core, "TowerSoffit", 82, 0.8, Vector3.new(0, 53.6, 0), P.Metal, Enum.Material.Metal)
	Kit.ring(core, "SoffitLight", 30, 0.8, 0.2, 53.1, 24, P.Warm, Enum.Material.Neon)

	-- version « Lotus » : tour torsadée et deux couronnes de pétales, ouvertes le jour et refermées
	-- la nuit (AI_CORE_CityLife) ; sans les modèles, l'ancienne tour à redans est construite
	local neo = Neo.available("NeoTower") and Neo.available("PetalOuter") and Neo.available("PetalInner")
	if neo then
		Neo.place(core, "NeoTower", CFrame.new(0, 54.2, 0))
		for k = 0, 11 do
			local petal = Neo.place(core, "PetalOuter", outward(57, math.rad(k * 30 + 15), 53.4), { name = "Petal" })
			Kit.tag(petal, "AIC_Petal", { AIC_PetalClose = 30, AIC_PetalPhase = k / 12 })
		end
		for k = 0, 8 do
			local petal = Neo.place(core, "PetalInner", outward(47, math.rad(k * 40), 54), { name = "Petal" })
			Kit.tag(petal, "AIC_Petal", { AIC_PetalClose = 13, AIC_PetalPhase = k / 9 })
		end
	end

	for t, tier in ipairs(neo and {} or TIERS) do
		local side = 2 * tier.r * math.tan(math.rad(15))
		local h = tier.y1 - tier.y0
		local floors = math.floor(h / 10)
		local fh = h / floors
		for k = 0, 11 do
			local a = math.rad(k * 30)
			local cf = outward(tier.r, a, 0)
			Kit.part(
				core,
				"TowerFacade",
				Vector3.new(side + 0.3, h, 1),
				cf * CFrame.new(0, tier.y0 + h / 2, 0),
				P.Navy,
				Enum.Material.Metal
			)
			for f = 1, floors do
				Kit.neon(
					core,
					"TowerWindows",
					Vector3.new(side - 1.6, fh * 0.58, 0.3),
					cf * CFrame.new(0, tier.y0 + (f - 0.5) * fh, -0.5),
					Kit.windowColor(k * 7 + f * 3 + t * 5)
				)
			end
			Kit.part(
				core,
				"TowerFin",
				Vector3.new(1, h + 3, 2.6),
				outward(tier.r / math.cos(math.rad(15)), a + math.rad(15), tier.y0 + h / 2 + 1.5),
				t % 2 == 1 and P.White or P.MetalLight,
				Enum.Material.Metal
			)
		end
		Kit.cylinder(
			core,
			"TowerRoof",
			tier.r * 2 + 1,
			1,
			Vector3.new(0, tier.y1, 0),
			P.MetalLight,
			Enum.Material.Metal
		)
		Kit.cylinder(
			core,
			"TowerRoofLight",
			tier.r * 2 + 2.2,
			0.4,
			Vector3.new(0, tier.y1 - 0.9, 0),
			t == #TIERS and P.Gold or Kit.soft(P.Cyan),
			Enum.Material.Neon
		)
	end
	if not neo then
		Kit.cylinder(core, "Mast", 2.4, 44, Vector3.new(0, 299, 0), P.MetalLight, Enum.Material.Metal)
	end
	local tip = Kit.ball(core, "MastLight", 4, Vector3.new(0, neo and 357 or 322, 0), P.Cyan, Enum.Material.Neon)
	Kit.light(tip, P.Cyan, 60, 2)

	-- 4 écrans géants, face aux grandes allées
	for k = 0, 3 do
		local cf = neo and outward(37, math.rad(k * 90), 158) or outward(42, math.rad(k * 90), 101)
		Kit.part(core, "GiantScreenArm", Vector3.new(30, 3, 9), cf * CFrame.new(0, 0, 5), P.Metal, Enum.Material.Metal)
		Kit.adScreen(
			core,
			cf,
			46,
			25,
			k % 2 == 0 and "DEVELOPER TOWER" or "ESPACE PUBLICITAIRE",
			k % 2 == 0 and "Neo Developer City · campus mondial du jeu vidéo" or "Votre jeu, vu par toute la ville",
			k % 2 == 0 and P.Cyan or P.Magenta,
			{ ppu = 14, maxDistance = 1500, name = "GiantScreen" }
		)
	end

	-- enseigne au sommet, en rotation lente
	local logoY = neo and 372 or 290
	local logo = Kit.model(core, "HoloLogo")
	for k = 0, 1 do
		local panel = Kit.deco(
			logo,
			"LogoPanel",
			Vector3.new(44, 9, 0.2),
			CFrame.new(0, logoY, 0) * CFrame.Angles(0, math.rad(k * 90), 0),
			P.Dark,
			Enum.Material.SmoothPlastic
		)
		panel.Transparency = 1
		for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
			Kit.label(
				panel,
				face,
				"DEV TOWER",
				{ color = P.White, ppu = 10, maxDistance = 3000, name = "Logo" .. face.Name }
			)
		end
	end
	logo.WorldPivot = CFrame.new(0, logoY, 0)
	Kit.tag(logo, "AIC_Spin", { AIC_SpinSpeed = 6 })
	return core
end

-- Grand escalier : volée droite depuis l'esplanade, palier, puis volée le long de chaque façade
-- voisine jusqu'à la terrasse. `a` : angle d'un pilier d'angle du bâtiment.
local function grandStair(m, a)
	local LAND = 17
	local base = outward(104.5, a, 0)
	-- volée 1 : marches flottantes lumineuses (r 104,5 → 129) sur une rampe invisible, pour monter sans à-coups
	local foot, head = base * CFrame.new(0, 0.2, -24.5), base * CFrame.new(0, LAND, 0)
	local ramp = Kit.span(m, "Stair", foot.Position, head.Position, 12, 0.6, P.Tile, Enum.Material.SmoothPlastic)
	ramp.CFrame *= CFrame.new(0, -0.3, 0)
	ramp.Transparency = 1
	ramp.CastShadow = false
	local STEPS = 17
	for k = 1, STEPS do
		local u = (k - 0.5) / STEPS
		local at = base * CFrame.new(0, 0.2 + (LAND - 0.2) * u, -24.5 * (1 - u))
		Kit.deco(m, "StairTread", Vector3.new(11.8, 0.4, 1.75), at, P.White, Enum.Material.SmoothPlastic)
		Kit.neon(m, "StairGlow", Vector3.new(11.4, 0.1, 0.12), at * CFrame.new(0, -0.24, -0.8), P.Warm)
	end
	for _, s in ipairs({ -1, 1 }) do
		local lo = (foot * CFrame.new(s * 6.3, 0, 0)).Position
		local hi = (head * CFrame.new(s * 6.3, 0, 0)).Position
		Kit.span(m, "StairStringer", lo, hi, 0.5, 1.1, P.White, Enum.Material.SmoothPlastic)
		Kit.span(
			m,
			"StairGuard",
			lo + Vector3.new(0, 2.2, 0),
			hi + Vector3.new(0, 2.2, 0),
			0.2,
			3.4,
			P.Glass,
			Enum.Material.Glass,
			{ Transparency = 0.6 }
		)
		Kit.span(
			m,
			"StairRailTop",
			lo + Vector3.new(0, 4, 0),
			hi + Vector3.new(0, 4, 0),
			0.45,
			0.25,
			P.White,
			Enum.Material.Metal
		)
	end
	-- palier suspendu sur quatre fûts
	Kit.part(
		m,
		"StairLanding",
		Vector3.new(22, 0.8, 9),
		base * CFrame.new(0, LAND - 0.4, 4.5),
		P.White,
		Enum.Material.SmoothPlastic
	)
	for _, z in ipairs({ 0.1, 8.9 }) do
		Kit.neon(m, "StairGlow", Vector3.new(22, 0.14, 0.14), base * CFrame.new(0, LAND - 0.86, z), P.Warm)
	end
	for _, x in ipairs({ -9, 9 }) do
		for _, z in ipairs({ 1.6, 7.4 }) do
			Kit.cylinder(
				m,
				"StairColumn",
				1.1,
				LAND - 1,
				base * CFrame.new(x, (LAND - 1) / 2, z),
				P.White,
				Enum.Material.SmoothPlastic
			)
		end
	end
	-- volées 2 : de part et d'autre
	for _, s in ipairs({ 1, -1 }) do
		local face = facing(APOTHEM, a - s * math.rad(15), 0) -- X le long de la façade, +Z vers l'extérieur
		local z = 5.2
		local p0 = (face * CFrame.new(-s * 20, LAND, z)).Position
		local p1 = (face * CFrame.new(s * 3, TERRACE, z)).Position
		local cf = CFrame.lookAt((p0 + p1) / 2, p1)
		local len = (p1 - p0).Magnitude
		Kit.part(m, "Stair", Vector3.new(6, 1, len + 0.6), cf * CFrame.new(0, -0.5, 0), P.Tile, Enum.Material.Concrete)
		for k = 1, 9 do
			Kit.deco(
				m,
				"StairEdge",
				Vector3.new(5.8, 0.08, 0.4),
				cf * CFrame.new(0, 0.03, len * (k / 10 - 0.5)),
				P.Stone,
				Enum.Material.Metal
			)
		end
		for _, x in ipairs({ -3, 3 }) do
			Kit.glass(m, "StairGuard", Vector3.new(0.25, 3.4, len), cf * CFrame.new(x, 1.7, 0))
		end
		-- palier haut, au-dessus de la corniche
		Kit.part(
			m,
			"TopLanding",
			Vector3.new(8, 0.6, 9.4),
			face * CFrame.new(s * 7, TERRACE - 0.28, 3.5),
			P.Tile,
			Enum.Material.Concrete
		)
		Kit.glass(m, "StairGuard", Vector3.new(8, 3.4, 0.25), face * CFrame.new(s * 7, TERRACE + 1.7, 8.1))
		Kit.glass(m, "StairGuard", Vector3.new(0.25, 3.4, 9), face * CFrame.new(s * 11, TERRACE + 1.7, 3.6))
		Kit.part(
			m,
			"StairProp",
			Vector3.new(1, TERRACE - 0.6, 1),
			face * CFrame.new(s * 10, (TERRACE - 0.6) / 2, 7.6),
			P.MetalLight,
			Enum.Material.Metal
		)
	end
	local sign = Kit.deco(
		m,
		"StairSign",
		Vector3.new(16, 3, 0.4),
		base * CFrame.new(0, LAND + 8.5, 6.5),
		P.Dark,
		Enum.Material.Metal
	)
	Kit.label(sign, Enum.NormalId.Front, "DEVELOPER TOWER  ↑", { color = P.White, ppu = 20, padding = 0.08 })
	for _, x in ipairs({ -7, 7 }) do
		Kit.part(
			m,
			"StairSignPost",
			Vector3.new(0.5, 10, 0.5),
			base * CFrame.new(x, LAND + 5, 6.8),
			P.MetalLight,
			Enum.Material.Metal
		)
	end
end

-- Titre d'une salle : panneau suspendu, lisible des deux côtés.
local function roomSign(m, a, text)
	local sign = Kit.deco(m, "RoomSign", Vector3.new(24, 3, 0.5), outward(40, a, 48), P.Dark, Enum.Material.Metal)
	for _, f in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
		Kit.label(sign, f, text, { color = P.Gold, ppu = 20, padding = 0.06, name = "Label" .. f.Name })
	end
	Kit.neon(m, "RoomSignGlow", Vector3.new(24, 0.15, 0.6), outward(40, a, 46.4), P.Warm)
end

-- Galerie de la tour (couronne vitrée, r 36 → 59, sol à TERRACE).
-- -> les lignes du mur MEILLEURS STUDIOS
local function gallery(m)
	Kit.ring(m, "AtriumRail", 36, 0.3, 3.4, TERRACE + 1.7, 24, P.Glass, Enum.Material.Glass, { Transparency = 0.55 })
	Kit.ring(m, "AtriumRailTop", 36, 0.6, 0.25, TERRACE + 3.5, 24, P.White, Enum.Material.Metal)
	Kit.ring(m, "GalleryLight", 48, 0.6, 0.2, H2 - 0.4, 24, P.Warm, Enum.Material.Neon)
	for k = 0, 3 do
		local lamp =
			Kit.neon(m, "GalleryLamp", Vector3.new(6, 0.2, 2), facing(48, math.rad(30 + k * 90), H2 - 0.6), P.Warm)
		Kit.light(lamp, P.Warm, 34, 0.55)
	end

	-- A. HALL OF FAME (210°) : portraits encadrés ; emplacements libres, aucun faux nom
	local hall = Kit.model(m, "HallOfFame")
	roomSign(hall, math.rad(210), "HALL OF FAME")
	for i = 1, 8 do
		local cf = facing(56, math.rad(210 + (i - 4.5) * 9.4), TERRACE)
		Kit.part(hall, "PortraitFrame", Vector3.new(6, 8, 0.5), cf * CFrame.new(0, 6, 0), P.Gold, Enum.Material.Metal)
		local canvas = Kit.part(
			hall,
			"Portrait",
			Vector3.new(5.2, 7.2, 0.7),
			cf * CFrame.new(0, 6, 0),
			P.Dark,
			Enum.Material.SmoothPlastic
		)
		Kit.screen(canvas, Enum.NormalId.Front, "N° " .. i, "Emplacement à décerner", P.Gold, { maxDistance = 120 })
		Kit.part(
			hall,
			"PortraitStand",
			Vector3.new(3, 2, 1.4),
			cf * CFrame.new(0, 1, 0.3),
			P.Stone,
			Enum.Material.Marble
		)
	end
	for _, d in ipairs({ -20, 0, 20 }) do
		local cf = facing(46, math.rad(210 + d), TERRACE)
		Kit.cylinder(hall, "Plinth", 3, 2.6, cf * CFrame.new(0, 1.3, 0), P.White, Enum.Material.Marble)
		Kit.trophy(hall, cf * CFrame.new(0, 2.6, 0))
	end

	-- B. DEVELOPER AWARDS (120°) : une vitrine par prix, podium
	local awards = Kit.model(m, "DeveloperAwards")
	roomSign(awards, math.rad(120), "DEVELOPER AWARDS")
	for i, title in ipairs({
		"MEILLEUR JEU",
		"MEILLEUR STUDIO",
		"MEILLEURE INNOVATION",
		"MEILLEUR DÉVELOPPEUR",
		"MEILLEURE PROGRESSION",
	}) do
		local cf = facing(54, math.rad(120 + (i - 3) * 14), TERRACE)
		Kit.part(awards, "AwardPlinth", Vector3.new(5, 3, 5), cf * CFrame.new(0, 1.5, 0), P.Navy, Enum.Material.Marble)
		Kit.trophy(awards, cf * CFrame.new(0, 3, 0), i % 2 == 1 and P.Gold or P.MetalLight)
		Kit.glass(awards, "AwardCase", Vector3.new(4.4, 4.6, 4.4), cf * CFrame.new(0, 5.3, 0))
		Kit.part(awards, "AwardTop", Vector3.new(5, 0.4, 5), cf * CFrame.new(0, 7.8, 0), P.Gold, Enum.Material.Metal)
		local plate = Kit.deco(
			awards,
			"AwardPlate",
			Vector3.new(4.8, 1.4, 0.1),
			cf * CFrame.new(0, 1.8, -2.56),
			P.Dark,
			Enum.Material.Metal
		)
		Kit.label(plate, Enum.NormalId.Front, title, { color = P.White, ppu = 40, padding = 0.06, maxDistance = 80 })
	end
	for i, h in ipairs({ 1.6, 2.4, 1 }) do
		Kit.part(
			awards,
			"Podium",
			Vector3.new(3.4, h, 3.4),
			facing(43, math.rad(120), TERRACE) * CFrame.new((i - 2) * 3.4, h / 2, 0),
			i == 2 and P.Gold or P.White,
			Enum.Material.Marble
		)
	end

	-- C. GLOBAL STATISTICS (30°) : écrans prêts à recevoir des chiffres
	local stats = Kit.model(m, "GlobalStatistics")
	roomSign(stats, math.rad(30), "GLOBAL STATISTICS")
	for i, t in ipairs({ "JOUEURS", "JEUX PUBLIÉS", "VISITES", "STUDIOS" }) do
		Kit.adScreen(
			stats,
			facing(56, math.rad(30 + (i - 2.5) * 17), TERRACE + 6.6),
			13,
			8,
			t,
			"Données à venir",
			P.Cyan,
			{ posts = 6.6, maxDistance = 150 }
		)
	end
	for _, d in ipairs({ -16, 16 }) do
		Kit.part(
			stats,
			"Console",
			Vector3.new(6, 3, 2.4),
			facing(46, math.rad(30 + d), TERRACE + 1.5),
			P.Navy,
			Enum.Material.Metal
		)
		Kit.neon(
			stats,
			"ConsoleTop",
			Vector3.new(5.4, 0.1, 1.8),
			facing(46, math.rad(30 + d), TERRACE + 3.05),
			Kit.soft(P.Cyan)
		)
	end

	-- D. LEADERBOARD WALL (300°)
	local board = Kit.model(m, "LeaderboardWall")
	roomSign(board, math.rad(300), "LEADERBOARD WALL")
	local wall = Kit.part(
		board,
		"Wall",
		Vector3.new(26, 13, 1.2),
		facing(55, math.rad(300), TERRACE + 6.5),
		P.Navy,
		Enum.Material.Metal
	)
	local lines = Kit.board(wall, Enum.NormalId.Front, "MEILLEURS STUDIOS", 5, P.Gold, { ppu = 24 }).lines
	for i, l in ipairs(lines) do
		l.Text = ("%d.   —"):format(i)
	end
	for _, s in ipairs({ -1, 1 }) do
		Kit.part(
			board,
			"WallPillar",
			Vector3.new(1.6, 14.5, 2),
			facing(55, math.rad(300), TERRACE + 7.25) * CFrame.new(s * 13.8, 0, 0),
			P.Gold,
			Enum.Material.Metal
		)
	end

	-- visiteurs
	for i, v in ipairs({
		{ 47, 196, "idle" },
		{ 50, 224, "phone" },
		{ 46, 110, "talk" },
		{ 48, 134, "idle" },
		{ 48, 30, "talk" },
		{ 45, 293, "idle" },
		{ 46, 308, "wave" },
	}) do
		Kit.person(m, outward(v[1], math.rad(v[2]), TERRACE), v[3], i + 2)
	end
	return lines
end

-- Maquettes des cinq niveaux de prestige d'un studio (réduites).
local function prestige(m, cf, level)
	Kit.part(m, "ModelBase", Vector3.new(7, 2.4, 7), cf * CFrame.new(0, 1.2, 0), P.White, Enum.Material.Marble)
	local c = cf * CFrame.new(0, 2.4, 0)
	local function block(w, h, d, x, z, seed)
		Kit.tower(m, "ScaleModel", c * CFrame.new(x, 0, z), Vector3.new(w, h, d), {
			seed = seed,
			floor = 1.3,
			detail = 0.35,
			fins = 3,
			trim = level >= 4 and P.Gold or P.MetalLight,
			color = level % 2 == 0 and P.Navy or P.Stone,
		})
	end
	if level == 1 then
		block(3, 1.3, 2.4, 0, 0, 1)
	elseif level == 2 then
		block(4.6, 2.6, 3, 0, 0, 2)
	elseif level == 3 then
		block(4.4, 5, 3.4, 0, 0, 3)
	elseif level == 4 then
		block(5.4, 2.6, 4.6, 0, 0, 4)
		block(3, 7.4, 2.8, 0.6, 0.4, 5)
	else
		block(5.6, 2.6, 5, 0, 0, 6)
		block(3.6, 9, 3.4, 0, 0, 7)
		block(2, 12.5, 2, 0, 0, 8)
	end
	local names = { "BUREAU INDÉPENDANT", "STUDIO PROFESSIONNEL", "IMMEUBLE", "SIÈGE PREMIUM", "TOUR PRESTIGIEUSE" }
	local plate = Kit.deco(
		m,
		"ModelPlate",
		Vector3.new(6.4, 1.6, 0.1),
		cf * CFrame.new(0, 1.2, -3.56),
		P.Dark,
		Enum.Material.Metal
	)
	Kit.label(
		plate,
		Enum.NormalId.Front,
		("NIVEAU %d · %s"):format(level, names[level]),
		{ color = P.White, ppu = 40, padding = 0.06, maxDistance = 90 }
	)
end

local function cafe(m, cf, seed)
	Kit.cylinder(m, "Table", 4, 0.3, cf * CFrame.new(0, 2.7, 0), P.White, Enum.Material.SmoothPlastic)
	Kit.cylinder(m, "TableFoot", 0.6, 2.6, cf * CFrame.new(0, 1.3, 0), P.Metal, Enum.Material.Metal)
	local bloom = seed % 2 == 0 and { white = Color3.fromRGB(255, 196, 216) } or nil
	if not Neo.place(m, "Parasol", cf, { tint = bloom }) then
		Kit.cylinder(
			m,
			"Parasol",
			8,
			0.4,
			cf * CFrame.new(0, 9, 0),
			seed % 2 == 0 and P.Navy or P.White,
			Enum.Material.Fabric
		)
		Kit.cylinder(m, "ParasolPole", 0.35, 6.2, cf * CFrame.new(0, 6, 0), P.MetalLight, Enum.Material.Metal)
	end
	for _, s in ipairs({ -1, 1 }) do
		Kit.part(m, "Stool", Vector3.new(1.6, 1.9, 1.6), cf * CFrame.new(s * 3, 0.95, 0), P.Metal, Enum.Material.Metal)
	end
	Kit.person(m, cf * CFrame.new(3, 0, 0) * CFrame.Angles(0, math.rad(90), 0), "sit", seed)
end

-- Terrasse autour de la galerie (r 62 → 91).
local function terrace(m)
	for k = 0, 11 do
		local face = facing(APOTHEM - 1, math.rad(k * 30), TERRACE + 1.7)
		-- escaliers à 165° et 345° : ouverture vers le palier haut des façades voisines
		local s = (k == 5 or k == 11) and 1 or (k == 6 or k == 0) and -1 or nil
		if s then
			-- ouverture de x = 3·s à 11·s
			local far, near = SIDE / 2 - 11, SIDE / 2 + 3
			Kit.glass(m, "TerraceRail", Vector3.new(far, 3.4, 0.3), face * CFrame.new(s * (11 + far / 2), 0, 0))
			Kit.glass(m, "TerraceRail", Vector3.new(near, 3.4, 0.3), face * CFrame.new(s * (3 - near / 2), 0, 0))
		else
			Kit.glass(m, "TerraceRail", Vector3.new(SIDE, 3.4, 0.3), face)
		end
		if k % 3 ~= 0 then
			Kit.planter(m, facing(86, math.rad(k * 30), TERRACE), 16, 3)
		end
	end
	-- E. EVENT CENTER (255°) : scène, écran, gradins
	local event = Kit.model(m, "EventCenter")
	local a = math.rad(255)
	Kit.part(event, "EventStage", Vector3.new(22, 1.6, 9), facing(84, a, TERRACE + 0.8), P.Navy, Enum.Material.Marble)
	Kit.neon(event, "StageEdge", Vector3.new(22, 0.15, 0.2), facing(79.4, a, TERRACE + 1.5), P.Gold)
	Kit.adScreen(
		event,
		facing(88, a, TERRACE + 9),
		20,
		11,
		"EVENT CENTER",
		"Cérémonies et game jams",
		P.Gold,
		{ posts = 9 }
	)
	Kit.part(
		event,
		"Lectern",
		Vector3.new(2, 3.4, 1.4),
		facing(82, a, TERRACE + 3.3) * CFrame.new(6, 0, 0),
		P.White,
		Enum.Material.Marble
	)
	Kit.person(event, facing(84, a, TERRACE + 1.6) * CFrame.new(6, 0, 0), "talk", 4)
	for row = 0, 1 do
		for i = -2, 2 do
			if i ~= 0 then
				local seat = outward(73 - row * 5, a, TERRACE) * CFrame.new(i * 4.4, 0, 0)
				Kit.part(
					event,
					"EventSeat",
					Vector3.new(3.4, 1.9, 1.8),
					seat * CFrame.new(0, 0.95, 0),
					P.Steel,
					Enum.Material.Fabric
				)
				if (i + row) % 2 == 0 then
					Kit.person(event, seat, "sit", i + row * 3 + 5)
				end
			end
		end
	end
	-- sièges sociaux évolutifs (75°)
	local levels = Kit.model(m, "PrestigeModels")
	for i = 1, 5 do
		prestige(levels, facing(80, math.rad(75 + (i - 3) * 9), TERRACE), i)
	end
	-- cafés et passants
	for i, d in ipairs({ 112, 128, 202, 218, 292, 308, 22, 38 }) do
		cafe(m, facing(74, math.rad(d), TERRACE), i)
	end
	for i, v in ipairs({ { 72, 70, "idle" }, { 70, 84, "phone" }, { 78, 172, "wave" }, { 76, 350, "idle" } }) do
		Kit.person(m, outward(v[1], math.rad(v[2]), TERRACE), v[3], i + 7)
	end
end

-- Présentoirs des stands de l'esplanade. `cf` : sol du stand, -Z vers les visiteurs.
local STANDS = {
	{
		angle = 105,
		menu = "themes",
		title = "MODEL MARKET",
		sub = "Des décors pour tes jeux",
		color = P.Gold,
		fill = function(m, cf)
			Kit.part(
				m,
				"House",
				Vector3.new(2.6, 2, 2.6),
				cf * CFrame.new(-7, 4, 0),
				P.White,
				Enum.Material.SmoothPlastic
			)
			Kit.part(
				m,
				"HouseRoof",
				Vector3.new(3, 0.5, 3),
				cf * CFrame.new(-7, 5.2, 0),
				P.Navy,
				Enum.Material.SmoothPlastic
			)
			Kit.part(
				m,
				"Car",
				Vector3.new(3, 0.9, 1.6),
				cf * CFrame.new(0, 3.7, 0),
				Color3.fromRGB(170, 60, 64),
				Enum.Material.SmoothPlastic
			)
			Kit.part(
				m,
				"CarCabin",
				Vector3.new(1.5, 0.8, 1.4),
				cf * CFrame.new(0.2, 4.5, 0),
				P.Dark,
				Enum.Material.Glass
			)
			Kit.cylinder(
				m,
				"MiniTrunk",
				0.5,
				1.4,
				cf * CFrame.new(7, 3.7, 0),
				Color3.fromRGB(95, 70, 55),
				Enum.Material.Wood
			)
			Kit.ball(m, "MiniTree", 2.2, (cf * CFrame.new(7, 5.2, 0)).Position, P.Hedge, Enum.Material.Grass)
		end,
	},
	{
		angle = 135,
		menu = "models",
		title = "AI TOOLS SHOP",
		sub = "Une meilleure IA, des jeux plus riches",
		color = P.Magenta,
		fill = function(m, cf)
			for i, x in ipairs({ -7, 0, 7 }) do
				Kit.part(
					m,
					"RobotBody",
					Vector3.new(1.6, 1.6, 1.2),
					cf * CFrame.new(x, 3.8, 0),
					P.White,
					Enum.Material.SmoothPlastic
				)
				Kit.part(
					m,
					"RobotHead",
					Vector3.new(1.9, 1.3, 1.4),
					cf * CFrame.new(x, 5.4, 0),
					P.White,
					Enum.Material.SmoothPlastic
				)
				Kit.neon(
					m,
					"RobotVisor",
					Vector3.new(1.5, 0.5, 0.1),
					cf * CFrame.new(x, 5.4, -0.72),
					i == 2 and P.Cyan or P.Magenta
				)
			end
		end,
	},
	{
		angle = 195,
		menu = "store",
		title = "GAME MARKET",
		sub = "Les jeux des studios",
		color = P.Cyan,
		fill = function(m, cf)
			for _, x in ipairs({ -7, 0, 7 }) do
				Kit.adScreen(
					m,
					cf * CFrame.new(x, 5, 0),
					5,
					3.2,
					"JEU À LA UNE",
					"Emplacement libre",
					P.Cyan,
					{ maxDistance = 100 }
				)
			end
		end,
	},
	{
		angle = 225,
		menu = "hardware",
		title = "HARDWARE SHOP",
		sub = "Ordinateurs et composants",
		color = P.Cyan,
		fill = function(m, cf)
			Kit.part(m, "PC", Vector3.new(1.4, 2.8, 2.4), cf * CFrame.new(-8, 4.4, 0), P.Dark, Enum.Material.Metal)
			Kit.neon(m, "PCLight", Vector3.new(0.9, 2.2, 0.1), cf * CFrame.new(-8, 4.4, -1.22), Kit.soft(P.Cyan))
			Kit.part(
				m,
				"PCMonitor",
				Vector3.new(3, 1.9, 0.2),
				cf * CFrame.new(-5.4, 4.4, 0),
				P.Dark,
				Enum.Material.Glass
			)
			Kit.part(
				m,
				"GraphicsCard",
				Vector3.new(3.6, 1.2, 0.6),
				cf * CFrame.new(0, 3.9, 0),
				P.Metal,
				Enum.Material.Metal
			)
			for _, x in ipairs({ -0.9, 0.9 }) do
				Kit.cylinder(
					m,
					"Fan",
					0.9,
					0.7,
					cf * CFrame.new(x, 3.9, 0) * CFrame.Angles(math.rad(90), 0, 0),
					P.MetalLight,
					Enum.Material.Metal
				)
			end
			Kit.part(
				m,
				"Processor",
				Vector3.new(1.6, 0.3, 1.6),
				cf * CFrame.new(5.4, 3.5, 0),
				P.Gold,
				Enum.Material.Metal
			)
			for k = 0, 2 do
				Kit.part(
					m,
					"Memory",
					Vector3.new(0.2, 1, 2.2),
					cf * CFrame.new(7.6 + k * 0.6, 3.8, 0),
					P.Hedge,
					Enum.Material.SmoothPlastic
				)
			end
		end,
	},
	{
		angle = 255,
		menu = "business",
		title = "BUSINESS CENTER",
		sub = "Chiffres et publicité de tes jeux",
		color = P.Gold,
		fill = function(m, cf)
			for _, x in ipairs({ -7, 7 }) do
				Kit.part(
					m,
					"BusinessScreen",
					Vector3.new(3, 1.9, 0.2),
					cf * CFrame.new(x, 4.3, 0),
					P.Dark,
					Enum.Material.Glass
				)
			end
			for k = 0, 3 do
				Kit.part(
					m,
					"ChartBar",
					Vector3.new(0.8, 1 + k * 0.7, 0.8),
					cf * CFrame.new(-1.8 + k * 1.2, 3.5 + k * 0.35, 0),
					k == 3 and P.Gold or P.MetalLight,
					Enum.Material.Metal
				)
			end
		end,
	},
}

-- Esplanade : stands ouverts, cafés, jardinières et bornes lumineuses.
local function plaza(m)
	for i, stand in ipairs(STANDS) do
		local s = Kit.model(m, "Stand_" .. i)
		local cf = outward(109, math.rad(stand.angle), 0.25)
		Kit.part(
			s,
			"StandFloor",
			Vector3.new(26, 0.3, 13),
			cf * CFrame.new(0, 0.1, 0),
			P.Navy,
			Enum.Material.WoodPlanks
		)
		Kit.part(s, "StandBack", Vector3.new(26, 11, 0.6), cf * CFrame.new(0, 5.7, 6), P.Navy, Enum.Material.Metal)
		local sail = Neo.place(
			s,
			"Canopy",
			cf * CFrame.new(0, -0.6, 0.4) * CFrame.Angles(0, math.pi, 0),
			{ name = "StandRoof", scale = 0.94, tint = { glow = stand.color } }
		)
		for _, x in ipairs(sail and {} or { -12.4, 12.4 }) do
			Kit.part(
				s,
				"StandPost",
				Vector3.new(0.7, 11.4, 0.7),
				cf * CFrame.new(x, 5.8, -5.6),
				P.MetalLight,
				Enum.Material.Metal
			)
		end
		if not sail then
			Kit.part(
				s,
				"StandRoof",
				Vector3.new(29, 0.7, 15),
				cf * CFrame.new(0, 11.8, 0) * CFrame.Angles(math.rad(4), 0, 0),
				P.White,
				Enum.Material.Metal
			)
		end
		Kit.neon(s, "StandLight", Vector3.new(24, 0.15, 0.6), cf * CFrame.new(0, 11, 0), P.Warm)
		local sign = Kit.part(
			s,
			"StandSign",
			Vector3.new(24, 2.8, 0.5),
			cf * CFrame.new(0, 13.8, -6.8),
			P.Dark,
			Enum.Material.Metal
		)
		Kit.label(sign, Enum.NormalId.Front, stand.title, { color = stand.color, ppu = 20, padding = 0.08 })
		local tableTop =
			Kit.part(s, "StandTable", Vector3.new(21, 3, 3), cf * CFrame.new(0, 1.75, 0), P.White, Enum.Material.Marble)
		openPrompt(tableTop, stand.menu, { distance = 14 })
		stand.fill(s, cf)
		Kit.adScreen(s, cf * CFrame.new(0, 7.4, 5.4), 16, 5, stand.title, stand.sub, stand.color, { maxDistance = 150 })
		Kit.person(s, cf * CFrame.new(-3.5, 0.25, 3.4), "talk", i + 1)
		Kit.person(
			s,
			cf * CFrame.new(-4, 0.25, -4.6) * CFrame.Angles(0, math.pi, 0),
			i % 2 == 0 and "phone" or "idle",
			i + 4
		)
		Kit.person(s, cf * CFrame.new(5, 0.25, -4.2) * CFrame.Angles(0, math.rad(160), 0), "idle", i + 9)
	end
	-- cafés entre les entrées
	for i, d in ipairs({ 15, 75, 285 }) do
		for _, off in ipairs({ -5.5, 5.5 }) do
			cafe(m, outward(110, math.rad(d + off), 0.25), i + math.floor(off))
		end
		Kit.planter(m, outward(120, math.rad(d), 0.25), 14, 3)
	end
	-- îlots plantés et avis d'exemple
	for _, d in ipairs({ 45, 315 }) do
		local cf = outward(110, math.rad(d), 0.25)
		Kit.planter(m, cf, 22, 8, 2.2)
		for _, x in ipairs({ -7, 0, 7 }) do
			local pos = (cf * CFrame.new(x, 1, 0)).Position
			local sakura = { leaves = Color3.fromRGB(255, 168, 200) }
			if
				not Neo.place(m, "TreeRound", CFrame.new(pos) * CFrame.Angles(0, x, 0), { tint = sakura })
				and not Decor.place(m, "Tree", CFrame.new(pos), 1)
			then
				Kit.cylinder(
					m,
					"Trunk",
					1,
					7,
					pos + Vector3.new(0, 3.5, 0),
					Color3.fromRGB(95, 70, 55),
					Enum.Material.Wood
				)
				Kit.ball(m, "Leaves", 6.5, pos + Vector3.new(0, 8.5, 0), P.Hedge, Enum.Material.Grass)
			end
		end
		Kit.adScreen(
			m,
			cf * CFrame.new(0, 6, -7),
			13,
			5.5,
			"« Trop bien, j'y rejoue ! »",
			"Exemple d'avis · texte fictif",
			P.Magenta,
			{ posts = 6, double = true, maxDistance = 150 }
		)
	end
	-- 8 bornes lumineuses (elles remplacent les faisceaux et gardent leur nom)
	for k = 0, 7 do
		local b = Kit.model(m, "Searchlight")
		local pos = Layout.polar(126, math.rad(k * 45 + 22.5), 0.25)
		if Neo.place(b, "Pylon", CFrame.new(pos), { scale = 0.72, tint = { glow = P.Warm } }) then
			Kit.cylinder(b, "LampBase", 2, 9, pos + Vector3.new(0, 4.5, 0), P.White, nil, { Transparency = 1 })
			continue
		end
		Kit.cylinder(b, "LampBase", 2.4, 1, pos + Vector3.new(0, 0.5, 0), P.Stone, Enum.Material.Concrete)
		Kit.part(
			b,
			"LampPost",
			Vector3.new(0.9, 11, 0.9),
			pos + Vector3.new(0, 6, 0),
			P.MetalLight,
			Enum.Material.Metal
		)
		Kit.neon(b, "LampGlow", Vector3.new(1, 4, 1), pos + Vector3.new(0, 9.4, 0), P.Warm)
	end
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
		Color3.fromRGB(212, 216, 224),
		Enum.Material.Marble,
		{ Reflectance = 0.06 }
	)
	Neo.place(exterior, "MarketShell", CFrame.new())
	Kit.ring(exterior, "FloorInlay", 30, 1, 0.1, 0.52, 48, P.Gold, Enum.Material.Metal)
	Kit.ring(exterior, "FloorInlay", 52, 0.6, 0.1, 0.52, 48, P.Steel, Enum.Material.Metal)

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
		Kit.part(exterior, "Roof", Vector3.new(SIDE + 2, 1, outer - inner), cf, P.Stone, Enum.Material.Concrete)
		Kit.neon(
			exterior,
			"Skylight",
			Vector3.new(SIDE * 0.12, 0.2, (outer - inner) * 0.7),
			cf * CFrame.new(0, -0.6, 0),
			P.Warm
		)
	end
	-- couronne vitrée et enseigne « AI CORE MARKET »
	local crownSide = 2 * CROWN * math.tan(math.rad(15))
	for k = 0, 11 do
		local a = math.rad(k * 30 + 15)
		local cf = facing(CROWN, a, 0)
		if k % 3 == 2 then
			-- portail ouvert vers la terrasse
			for _, s in ipairs({ -1, 1 }) do
				Kit.glass(
					exterior,
					"CrownGlass",
					Vector3.new((crownSide - 14) / 2, 10, 0.8),
					cf * CFrame.new(s * (crownSide + 14) / 4, H1 + 7, 0)
				)
				Kit.part(
					exterior,
					"PortalFrame",
					Vector3.new(0.8, 10.4, 1.6),
					cf * CFrame.new(s * 7, H1 + 6.8, 0),
					P.Gold,
					Enum.Material.Metal
				)
			end
		else
			Kit.glass(exterior, "CrownGlass", Vector3.new(crownSide, 10, 0.8), cf * CFrame.new(0, H1 + 7, 0))
		end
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
			k % 2 == 0 and "DEVELOPER MARKET" or "NEO DEVELOPER CITY",
			{ color = k % 2 == 0 and P.White or P.Cyan, ppu = 12, maxDistance = 1500, padding = 0.06 }
		)
		Kit.neon(
			exterior,
			"CrownGlow",
			Vector3.new(crownSide + 0.6, 0.5, 1.2),
			cf * CFrame.new(0, H2 + 0.3, 0),
			Kit.soft(P.Cyan)
		)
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
			P.Concrete,
			Enum.Material.SmoothPlastic
		)
	end

	-- esplanade, galerie, terrasse
	plaza(Kit.model(model, "PlazaFX"))
	local leaderboard = gallery(Kit.model(model, "TowerGallery"))
	terrace(Kit.model(model, "TowerTerrace"))
	for _, a in ipairs({ 165, 345 }) do
		grandStair(Kit.model(model, "GrandStair"), math.rad(a))
	end

	local core = tower(model)

	local screens = Kit.model(core, "HoloScreens")
	screens.WorldPivot = CFrame.new(0, 44, 0)
	Kit.tag(screens, "AIC_Spin", { AIC_SpinSpeed = 4 })
	local boards = {}
	local headlines = {
		{ "DEVELOPER MARKET", { "Le cœur de Neo Developer City", ("%d studios · 6 départements"):format(count) } },
		{ "GAME MARKET", { "Découvre et joue aux jeux", "des studios de la ville" } },
		{ "AI TOOL SHOP", { ("%d modèles IA"):format(#Catalog.Models), "pour des jeux plus riches" } },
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
		-- vers le bas : une PointLight traverse le plafond et blanchit la base des pétales
		local lamp = Kit.light(p, Color3.fromRGB(230, 240, 255), 40, 1.6, "SpotLight")
		lamp.Face, lamp.Angle = Enum.NormalId.Bottom, 150
	end

	return {
		model = model,
		departments = departments,
		hubPads = hubPads,
		hubSigns = hubSigns,
		screens = boards,
		leaderboard = leaderboard, -- { TextLabel } : une ligne par studio
	}
end

return MarketBuilder
