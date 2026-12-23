--!nonstrict
--[[
	StudioBuilder — étape 2 : un studio de développement complet sur son lot.

	Repère local (Layout.studioCFrame) : origine au centre du lot, -Z vers le centre-ville.
		z -42 .. -10   parvis : enseigne-totem, panneau de statistiques, scène de présentation
		               des jeux (écran + dalle « Jouer »), quai de transport
		z -10 .. +34   bâtiment principal sur 2 niveaux (x ±32, hauteur 28) :
		               rez-de-chaussée = salle de développement (poste principal « Desk » +
		               6 postes de travail, mur d'écrans), mezzanine = salle de réunion / lounge
		x +34 .. +46   espace personnalisable (côté droit)

	StudioBuilder.build(parent, index, count) -> handles
		{ model, label, subLabel, pylonLabel, studioPrompts = {...}, playPrompt,
		  stats = board, showcase = board, station = Part }

	Les invites « OpenStudio » (poste principal + postes de travail) ouvrent l'interface AI CORE :
	seul le propriétaire les voit actives (réglage client), le serveur vérifie toujours.
]]

local Kit = require(script.Parent.CityKit)
local Decor = require(script.Parent.DecorMeshes)
local Neo = require(script.Parent.NeoMeshes)
local Layout = require(script.Parent.CityLayout)

local P = Kit.Palette
local StudioBuilder = {}

local W, D0, D1, H, FLOOR2 = 32, -10, 34, 28, 14 -- demi-largeur, façade, fond, hauteur, 2e niveau

-- Identité de chaque studio : habillage de façade, teinte des murs et des menuiseries.
local WHITE, NAVY, ANTHRACITE = P.White, P.Navy, P.Metal
local LOOKS = {
	{ facade = "Fins", wall = NAVY, trim = WHITE },
	{ facade = "Louvers", wall = WHITE, trim = ANTHRACITE },
	{ facade = "Columns", wall = ANTHRACITE, trim = P.MetalLight },
	{ facade = "Portal", wall = WHITE, trim = NAVY },
	{ facade = "Diagrid", wall = NAVY, trim = P.MetalLight },
	{ facade = "Panels", wall = ANTHRACITE, trim = WHITE },
	{ facade = "Louvers", wall = NAVY, trim = P.Gold },
	{ facade = "Fins", wall = WHITE, trim = P.Steel },
	{ facade = "Portal", wall = ANTHRACITE, trim = WHITE },
	{ facade = "Columns", wall = WHITE, trim = WHITE },
	{ facade = "Panels", wall = NAVY, trim = P.MetalLight },
	{ facade = "Diagrid", wall = P.Stone, trim = WHITE },
}
local function look(index)
	return LOOKS[(index - 1) % #LOOKS + 1]
end

local function workstation(model, cf, accent, name, index, prompts)
	local desk =
		Kit.part(model, name, Vector3.new(7, 3, 3.2), cf * CFrame.new(0, 2.1, 0), P.Dark, Enum.Material.SmoothPlastic)
	-- version Blender : le bloc « Desk » reste (collision + invite) mais devient invisible
	local meshDesk = Decor.place(model, "Desk", cf, 1, accent)
	if meshDesk then
		desk.Transparency = 1
		desk.CastShadow = false
	else
		Kit.neon(model, "DeskGlow", Vector3.new(6.8, 0.12, 0.12), cf * CFrame.new(0, 3.55, -1.62), accent)
	end
	for _, x in ipairs({ -1.6, 1.6 }) do
		Kit.part(
			model,
			"MonitorStand",
			Vector3.new(0.3, 1, 0.3),
			cf * CFrame.new(x, 4.1, 0.9),
			P.Metal,
			Enum.Material.Metal
		)
		local screen = Kit.part(
			model,
			"Monitor",
			Vector3.new(3, 1.9, 0.2),
			cf * CFrame.new(x, 5.4, 0.9) * CFrame.Angles(0, math.rad(-x * 6), 0),
			P.Dark,
			Enum.Material.Glass
		)
		local gui = Instance.new("SurfaceGui")
		gui.Name = "Screen"
		gui.Face = Enum.NormalId.Front
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 40
		gui.LightInfluence = 0
		gui.MaxDistance = 60
		gui.Parent = screen
		local code = Instance.new("TextLabel")
		code.Name = "Code"
		code.Size = UDim2.fromScale(1, 1)
		code.BackgroundColor3 = Color3.fromRGB(6, 10, 20)
		code.TextSize = 9
		code.Font = Enum.Font.Code
		code.TextXAlignment = Enum.TextXAlignment.Left
		code.TextYAlignment = Enum.TextYAlignment.Top
		code.TextColor3 = accent
		code.Text = 'local studio = AICore.open()\nstudio:build("world")\n> génération prête_'
		code.Parent = gui
	end
	Kit.part(
		model,
		"Keyboard",
		Vector3.new(2.6, 0.15, 0.9),
		cf * CFrame.new(0, 3.68, -0.6),
		P.Metal,
		Enum.Material.Metal
	)
	-- fauteuil (tourné vers le bureau)
	if not Decor.place(model, "Chair", cf * CFrame.new(0, 0, -3)) then
		Kit.part(
			model,
			"ChairSeat",
			Vector3.new(2.4, 0.5, 2.4),
			cf * CFrame.new(0, 1.6, -3),
			P.Metal,
			Enum.Material.Fabric
		)
		Kit.part(
			model,
			"ChairBack",
			Vector3.new(2.4, 2.8, 0.4),
			cf * CFrame.new(0, 3.1, -4.1),
			P.Metal,
			Enum.Material.Fabric
		)
		Kit.part(
			model,
			"ChairFoot",
			Vector3.new(0.5, 1.2, 0.5),
			cf * CFrame.new(0, 0.9, -3),
			P.MetalLight,
			Enum.Material.Metal
		)
	end
	-- PC DevOS : siège géré par le serveur (Disabled : on ne s'y assoit pas en marchant dessus)
	-- et zone invisible devant les écrans, que la caméra du bureau DevOS vise
	local seat = Instance.new("Seat")
	seat.Name = "PCSeat"
	seat.Size = Vector3.new(2.4, 0.5, 2.4)
	seat.CFrame = cf * CFrame.new(0, 1.6, -3) * CFrame.Angles(0, math.pi, 0) -- regarde le bureau
	seat.Anchored = true
	seat.CanCollide = false
	seat.Transparency = 1
	seat.Disabled = true
	seat:SetAttribute("AIC_BaseIndex", index)
	seat:SetAttribute("AIC_Main", name == "Desk")
	seat.Parent = desk
	local pcScreen = Kit.deco(desk, "PCScreen", Vector3.new(6.2, 1.9, 0.05), cf * CFrame.new(0, 5.4, 0.75), P.Dark)
	pcScreen.Transparency = 1 -- face avant (LookVector) tournée vers le fauteuil
	local prompt = Kit.prompt(desk, "Ouvrir AI CORE", "Poste de travail", {
		AIC_Action = "OpenStudio",
		AIC_BaseIndex = index,
		AIC_Owner = 0,
	}, { name = "StudioPrompt", distance = 9 })
	prompts[#prompts + 1] = prompt
	return desk
end

local function building(model, cf, accent, index, prompts)
	local function at(x, y, z)
		return cf * CFrame.new(x, y, z)
	end
	local style = look(index)
	local glow = Kit.soft(accent)
	local depth = D1 - D0
	local midZ = (D0 + D1) / 2
	-- sol, socle et plafond
	Kit.part(
		model,
		"Floor",
		Vector3.new(W * 2, 0.6, depth),
		at(0, 0.3, midZ),
		Color3.fromRGB(206, 210, 219),
		Enum.Material.Marble
	)
	Kit.neon(model, "FloorTrim", Vector3.new(W * 2, 0.2, 0.4), at(0, 0.62, D0 + 0.3), glow)
	-- mur du fond et murs latéraux (métal + bandeaux néon extérieurs)
	Kit.part(model, "WallBack", Vector3.new(W * 2, H, 1), at(0, H / 2, D1 - 0.5), style.wall, Enum.Material.Metal)
	for _, s in ipairs({ -1, 1 }) do
		Kit.part(
			model,
			"WallSide",
			Vector3.new(1, H, depth),
			at(s * (W - 0.5), H / 2, midZ),
			style.wall,
			Enum.Material.Metal
		)
		-- fenêtres éclairées sur deux niveaux, séparées par des trumeaux
		for k, y in ipairs({ 7, FLOOR2 + 7 }) do
			Kit.window(
				model,
				"SideWindow",
				Vector3.new(1.1, 6, depth - 8),
				at(s * (W - 0.5), y, midZ),
				Kit.windowColor(index * 3 + k * 2 + s)
			)
		end
		for z = D0 + 8, D1 - 8, 7 do
			Kit.deco(
				model,
				"SideFin",
				Vector3.new(1.4, H - 4, 0.6),
				at(s * (W - 0.5), H / 2, z),
				style.trim,
				Enum.Material.Metal
			)
		end
		Kit.deco(
			model,
			"SideBand",
			Vector3.new(0.4, 0.8, depth),
			at(s * (W + 0.1), FLOOR2, midZ),
			style.trim,
			Enum.Material.Metal
		)
	end
	-- façade vitrée avec entrée (porte coulissante ajoutée à l'étape 5) et meneaux
	local doorHalf, doorH = 5, 11
	local paneW = W - doorHalf
	for _, s in ipairs({ -1, 1 }) do
		Kit.glass(model, "Facade", Vector3.new(paneW, H, 0.6), at(s * (doorHalf + paneW / 2), H / 2, D0))
	end
	Kit.glass(model, "Facade", Vector3.new(doorHalf * 2, H - doorH, 0.6), at(0, doorH + (H - doorH) / 2, D0))
	for x = -W + 1, W - 1, 9 do
		if math.abs(x) > doorHalf + 1 then
			Kit.part(model, "Mullion", Vector3.new(0.5, H, 0.8), at(x, H / 2, D0), P.MetalLight, Enum.Material.Metal)
		end
	end
	Kit.part(model, "Transom", Vector3.new(W * 2, 0.8, 0.9), at(0, FLOOR2, D0), P.MetalLight, Enum.Material.Metal)
	Kit.slidingDoor(model, at(0, 0.6, D0), doorHalf, doorH - 0.6, { AIC_DoorKind = "Studio", AIC_BaseIndex = index })
	Kit.neon(model, "DoorFrame", Vector3.new(doorHalf * 2 + 1, 0.4, 1), at(0, doorH + 0.2, D0), glow)
	for _, s in ipairs({ -1, 1 }) do
		Kit.deco(
			model,
			"DoorFrame",
			Vector3.new(0.6, doorH, 1),
			at(s * (doorHalf + 0.3), doorH / 2, D0),
			style.trim,
			Enum.Material.Metal
		)
	end
	-- auvent d'entrée
	if
		not Neo.place(
			model,
			"Canopy",
			at(0, 0.2, D0 - 9.5) * CFrame.Angles(0, math.pi, 0),
			{ scale = 0.88, tint = { glow = glow } }
		)
	then
		Kit.part(model, "Canopy", Vector3.new(20, 0.8, 8), at(0, doorH + 3, D0 - 4), style.trim, Enum.Material.Metal)
		Kit.neon(model, "CanopyGlow", Vector3.new(20, 0.2, 0.3), at(0, doorH + 2.5, D0 - 7.8), P.Warm)
	end

	-- toit + couronne lumineuse + équipements techniques
	Kit.part(
		model,
		"Roof",
		Vector3.new(W * 2 + 2, 1, depth + 2),
		at(0, H + 0.5, midZ),
		P.Concrete,
		Enum.Material.SmoothPlastic
	)
	Kit.neon(model, "RoofCrown", Vector3.new(W * 2 + 2.2, 0.5, 0.5), at(0, H + 1.1, D0 - 1), glow)
	Kit.deco(
		model,
		"RoofCrown",
		Vector3.new(W * 2 + 2.2, 0.5, 0.5),
		at(0, H + 1.1, D1 + 1),
		style.trim,
		Enum.Material.Metal
	)

	-- mezzanine (2e niveau, de z = 10 au fond) avec garde-corps vitré
	local mz0 = 10
	Kit.part(
		model,
		"Mezzanine",
		Vector3.new(W * 2 - 2, 1, D1 - mz0 - 1),
		at(0, FLOOR2, (mz0 + D1 - 1) / 2),
		Color3.fromRGB(196, 201, 212),
		Enum.Material.Marble
	)
	Kit.glass(model, "Railing", Vector3.new(W * 2 - 16, 3.5, 0.3), at(6, FLOOR2 + 2.25, mz0 + 0.2))
	Kit.neon(model, "RailGlow", Vector3.new(W * 2 - 16, 0.2, 0.4), at(6, FLOOR2 + 4.1, mz0 + 0.2), glow)
	-- escalier (rampe à marches visuelles) le long du mur gauche
	Kit.wedge(
		model,
		"Stairs",
		Vector3.new(7, FLOOR2 - 0.1, 19),
		at(-W + 4.5, (FLOOR2 + 0.6) / 2, mz0 - 9.5),
		P.MetalLight,
		Enum.Material.DiamondPlate
	)

	-- rez-de-chaussée : salle de développement
	local lead =
		workstation(model, at(10, 0.6, -1) * CFrame.Angles(0, math.rad(180), 0), accent, "Desk", index, prompts)
	lead:SetAttribute("AIC_Lead", true)
	lead:SetAttribute("AIC_DeskIndex", 1)
	for row = 0, 1 do
		for col = -1, 1 do
			local desk = workstation(model, at(col * 14 + 4, 0.6, 16 + row * 10), accent, "Workstation", index, prompts)
			desk:SetAttribute("AIC_DeskIndex", row * 3 + col + 3)
		end
	end
	-- mur d'écrans de la salle de développement
	local wall =
		Kit.part(model, "DevScreen", Vector3.new(36, 9, 0.4), at(4, 6.5, D1 - 1.2), P.Dark, Enum.Material.Glass)
	local dev = Kit.board(wall, Enum.NormalId.Front, "SALLE DE DÉVELOPPEMENT", 3, accent, { ppu = 20 })
	dev.lines[1].Text = "Pipeline AI CORE : analyse → plan → construction → tests"
	dev.lines[2].Text = "Ouvre un poste de travail pour créer ou modifier ton jeu."
	dev.lines[3].Text = "Les jeux sont construits dans la zone de jeux derrière le studio."

	-- mezzanine : salle de réunion + lounge
	Kit.part(
		model,
		"MeetingTable",
		Vector3.new(14, 0.6, 6),
		at(8, FLOOR2 + 3.2, 24),
		Color3.fromRGB(230, 232, 240),
		Enum.Material.Marble
	)
	Kit.part(model, "TableBase", Vector3.new(2, 2.4, 2), at(8, FLOOR2 + 1.7, 24), P.Metal, Enum.Material.Metal)
	for _, x in ipairs({ 3, 8, 13 }) do
		for _, z in ipairs({ 20, 28 }) do
			Kit.part(model, "Seat", Vector3.new(2, 2, 2), at(x, FLOOR2 + 1.5, z), P.Steel, Enum.Material.Fabric)
		end
	end
	local holo = Kit.part(
		model,
		"MeetingHolo",
		Vector3.new(16, 8, 0.3),
		at(8, FLOOR2 + 7, D1 - 1.2),
		P.Dark,
		Enum.Material.Glass
	)
	Kit.label(holo, Enum.NormalId.Front, "ROADMAP DU STUDIO", { color = accent, padding = 0.25 })
	for k = 0, 2 do
		Kit.part(
			model,
			"Sofa",
			Vector3.new(6, 2, 3),
			at(-20, FLOOR2 + 1.5, 16 + k * 6),
			Color3.fromRGB(60, 64, 90),
			Enum.Material.Fabric
		)
	end
	Kit.cylinder(
		model,
		"Plant",
		2.4,
		3,
		at(-24, FLOOR2 + 2, 31).Position,
		Color3.fromRGB(60, 160, 90),
		Enum.Material.Grass
	)

	-- lumière intérieure (2 sources par studio)
	Kit.light(
		Kit.neon(model, "CeilingPanel", Vector3.new(30, 0.2, 6), at(4, FLOOR2 - 0.6, 21), Color3.fromRGB(220, 235, 255)),
		Color3.fromRGB(220, 235, 255),
		30,
		1.2
	)
	Kit.light(
		Kit.neon(model, "CeilingPanel", Vector3.new(30, 0.2, 6), at(4, H - 0.6, 22), Color3.fromRGB(220, 235, 255)),
		Color3.fromRGB(220, 235, 255),
		26,
		1
	)
end

local WRAPS = { "WrapWave", "WrapFlow", "WrapArch" }

-- Habillage extérieur de la façade principale (l'entrée, |x| < 11, reste dégagée).
local function dressFacade(model, cf, accent, index)
	local style = look(index)
	local trim = style.trim
	local function deco(name, size, x, y, z, rot)
		local c = cf * CFrame.new(x, y, z)
		return Kit.deco(model, name, size, rot and c * rot or c, trim, Enum.Material.Metal)
	end
	-- enveloppe courbe autour du bâtiment ; sans le modèle, habillage en lames droites
	local wrap =
		Neo.place(model, WRAPS[(index - 1) % #WRAPS + 1], cf, { name = "Wrap", tint = { glow = Kit.soft(accent) } })
	for _, s in ipairs(wrap and {} or { -1, 1 }) do
		if style.facade == "Fins" then
			for k = 0, 4 do
				deco("FacadeFin", Vector3.new(0.7, H, 2.2), s * (13 + k * 4.6), H / 2, D0 - 1.3)
			end
		elseif style.facade == "Louvers" then
			for k = 0, 6 do
				deco(
					"FacadeLouver",
					Vector3.new(20, 0.5, 1.8),
					s * 22,
					9 + k * 2.8,
					D0 - 1.2,
					CFrame.Angles(math.rad(20), 0, 0)
				)
			end
			deco("FacadePost", Vector3.new(0.8, H, 1.2), s * 12, H / 2, D0 - 1)
		elseif style.facade == "Columns" then
			for k = 0, 2 do
				Kit.cylinder(
					model,
					"FacadeColumn",
					2,
					H,
					cf * CFrame.new(s * (14 + k * 8), H / 2, D0 - 2.6),
					trim,
					Enum.Material.Concrete
				)
			end
			deco("FacadeLintel", Vector3.new(21, 2, 3.4), s * 22, H - 1, D0 - 2)
		elseif style.facade == "Portal" then
			deco("PortalPylon", Vector3.new(4, H + 0.8, 4.4), s * 31, (H + 0.8) / 2, D0 - 1.8)
			deco("PortalBand", Vector3.new(17, 1, 1.4), s * 20.5, FLOOR2, D0 - 1)
			for k = 0, 2 do
				deco("FacadeFin", Vector3.new(0.5, H - 2, 1.4), s * (13 + k * 5), H / 2, D0 - 1)
			end
		elseif style.facade == "Diagrid" then
			for k = 0, 2 do
				for _, d in ipairs({ -1, 1 }) do
					deco(
						"FacadeBrace",
						Vector3.new(0.7, 15.6, 0.7),
						s * (15.3 + k * 6.6),
						H / 2 + d * 7,
						D0 - 0.9,
						CFrame.Angles(0, 0, math.rad(s * d * 25))
					)
				end
			end
		else -- Panels
			for k = 0, 3 do
				local h = 9 + (k * 5 + index) % 3 * 4
				Kit.deco(
					model,
					"FacadePanel",
					Vector3.new(4.2, h, 1),
					cf * CFrame.new(s * (14 + k * 5), k % 2 == 0 and H - h / 2 or h / 2, D0 - 0.9),
					k % 2 == 0 and trim or style.wall,
					Enum.Material.Metal
				)
			end
		end
	end
	if style.facade == "Portal" and not wrap then
		deco("PortalLintel", Vector3.new(66, 3, 4.4), 0, H - 1, D0 - 1.8)
	end
	-- support de logo au-dessus de l'entrée
	Kit.part(model, "LogoFrame", Vector3.new(9, 9, 0.6), cf * CFrame.new(0, 21, D0 - 1.2), trim, Enum.Material.Metal)
	local logo = Kit.deco(
		model,
		"LogoPanel",
		Vector3.new(8.2, 8.2, 0.8),
		cf * CFrame.new(0, 21, D0 - 1.25),
		P.Dark,
		Enum.Material.SmoothPlastic
	)
	Kit.label(logo, Enum.NormalId.Front, "◆", { color = accent, ppu = 20, padding = 0.12, maxDistance = 500 })
end

-- Parvis : jardinières, vitrine à trophées et visiteurs.
local function forecourt(model, cf, index)
	local function at(x, y, z)
		return cf * CFrame.new(x, y, z)
	end
	for _, s in ipairs({ -1, 1 }) do
		Kit.planter(model, at(s * 10.5, 0.2, -36), 4, 9)
	end
	Kit.part(model, "RewardPlinth", Vector3.new(4, 2, 4), at(-11, 1.2, -20), P.Stone, Enum.Material.Concrete)
	Kit.trophy(model, at(-11, 2.2, -20), index % 2 == 0 and P.Gold or P.MetalLight)
	Kit.glass(model, "RewardCase", Vector3.new(3.4, 3.6, 3.4), at(-11, 4, -20))
	local plate =
		Kit.deco(model, "RewardPlate", Vector3.new(3.4, 1, 0.1), at(-11, 1.3, -22.06), P.Dark, Enum.Material.Metal)
	Kit.label(plate, Enum.NormalId.Front, "RÉCOMPENSES", { color = P.White, maxDistance = 60, padding = 0.1 })
	Kit.person(
		model,
		at(-8.5, 0.35, -28) * CFrame.Angles(0, math.rad(200), 0),
		index % 2 == 0 and "talk" or "wave",
		index
	)
	if index % 2 == 0 then
		Kit.person(model, at(-9.6, 0.35, -24.6) * CFrame.Angles(0, math.rad(20), 0), "idle", index + 3)
	end
end

-- Couronnement propre à chaque studio (au-dessus du toit ; l'intérieur reste identique).
-- La sortie de l'ascenseur (x > 27, z > 30) et l'enseigne (z < 0) restent dégagées.
local ROOFTOPS = {
	-- 1 : tour à redans et héliport
	function(m, at, top, glow, c, index)
		Kit.tower(
			m,
			"TowerCore",
			at(0, top, 21),
			Vector3.new(44, 21, 22),
			{ seed = index, color = c.wall, trim = c.trim, fins = 8 }
		)
		Kit.tower(
			m,
			"TowerCore",
			at(-6, top + 21.8, 22),
			Vector3.new(26, 21, 16),
			{ seed = index + 4, color = c.wall, trim = c.trim }
		)
		Kit.cylinder(m, "Helipad", 13, 0.3, at(-6, top + 43.9, 22), P.Dark, Enum.Material.Metal)
		Kit.cylinder(m, "HelipadRing", 13.6, 0.2, at(-6, top + 43.8, 22), glow, Enum.Material.Neon)
	end,
	-- 2 : dôme de verre nervuré
	function(m, at, top, glow, c)
		Kit.cylinder(m, "DomeDrum", 30, 6, at(0, top + 3, 18), c.trim, Enum.Material.Metal)
		Kit.cylinder(m, "DomeWindows", 30.3, 2.6, at(0, top + 3, 18), P.Warm:Lerp(P.Dark, 0.35), Enum.Material.Neon)
		local dome = Kit.ball(m, "Dome", 28, at(0, top + 6, 18).Position, P.Glass, Enum.Material.Glass)
		dome.Transparency = 0.4
		local core =
			Kit.ball(m, "DomeCore", 9, at(0, top + 11, 18).Position, P.Warm:Lerp(P.Dark, 0.25), Enum.Material.Neon)
		core.CastShadow = false
		for k = 0, 3 do
			local rib = Kit.deco(
				m,
				"DomeRib",
				Vector3.new(0.5, 28.6, 28.6),
				at(0, top + 6, 18) * CFrame.Angles(0, math.rad(k * 45), 0) * CFrame.Angles(0, 0, 0),
				c.trim,
				Enum.Material.Metal
			)
			rib.Shape = Enum.PartType.Cylinder
			rib.Transparency = 0.75
		end
		Kit.cylinder(m, "DomeRing", 30.6, 0.4, at(0, top + 6.1, 18), glow, Enum.Material.Neon)
	end,
	-- 3 : tours jumelles et passerelle
	function(m, at, top, glow, c, index)
		for _, s in ipairs({ -1, 1 }) do
			Kit.tower(
				m,
				"TwinTower",
				at(s * 17, top, 20),
				Vector3.new(12, s < 0 and 42 or 35, 14),
				{ seed = index + s, color = c.wall, trim = c.trim, fins = 4 }
			)
		end
		Kit.glass(m, "SkyBridge", Vector3.new(22, 4, 6), at(0, top + 24, 20))
		Kit.part(m, "SkyBridgeFloor", Vector3.new(22, 0.6, 6.4), at(0, top + 21.8, 20), c.trim, Enum.Material.Metal)
		Kit.neon(m, "SkyBridgeGlow", Vector3.new(22, 0.2, 0.3), at(0, top + 26.1, 17), glow)
	end,
	-- 4 : flèche étagée
	function(m, at, top, glow, c, index)
		local y = top
		for k, t in ipairs({ { 24, 14 }, { 17, 14 }, { 10, 14 } }) do
			Kit.tower(
				m,
				"SpireTier",
				at(0, y, 20),
				Vector3.new(t[1], t[2], t[1]),
				{ seed = index + k, color = P.Navy, trim = c.wall, fins = 5 - k }
			)
			y += t[2] + 0.8
		end
		Kit.cylinder(m, "SpireMast", 1.2, 22, at(0, y + 11, 20), P.MetalLight, Enum.Material.Metal)
		Kit.ball(m, "SpireTip", 1.8, at(0, y + 22.5, 20).Position, glow, Enum.Material.Neon)
	end,
	-- 5 : tour torsadée, chaque étage pivote
	function(m, at, top, glow, c, index)
		for k = 0, 7 do
			local cf = at(0, top + k * 6, 19) * CFrame.Angles(0, math.rad(k * 11), 0)
			local w = 24 - k * 0.8
			Kit.part(
				m,
				"TwistFloor",
				Vector3.new(w, 1.4, w - 5),
				cf * CFrame.new(0, 0.7, 0),
				k % 2 == 0 and c.trim or c.wall,
				Enum.Material.Metal
			)
			Kit.neon(
				m,
				"TwistWindows",
				Vector3.new(w - 1.6, 4.6, w - 6.6),
				cf * CFrame.new(0, 3.7, 0),
				Kit.windowColor(index + k)
			)
			for _, x in ipairs({ -1, 1 }) do
				Kit.deco(
					m,
					"TwistFin",
					Vector3.new(0.5, 4.6, w - 5.6),
					cf * CFrame.new(x * w * 0.24, 3.7, 0),
					c.wall,
					Enum.Material.Metal
				)
			end
		end
		Kit.part(
			m,
			"TwistCap",
			Vector3.new(17, 1, 12),
			at(0, top + 48.5, 19) * CFrame.Angles(0, math.rad(88), 0),
			c.trim,
			Enum.Material.Metal
		)
		Kit.neon(
			m,
			"TwistGlow",
			Vector3.new(17.3, 0.3, 12.3),
			at(0, top + 48.1, 19) * CFrame.Angles(0, math.rad(88), 0),
			glow
		)
	end,
	-- 6 : halle voûtée
	function(m, at, top, glow, c)
		local along = CFrame.Angles(0, 0, math.rad(90)) -- cylindre couché le long de X
		local vault = Kit.cylinder(m, "Vault", 26, 46, at(0, top, 18) * along, P.Glass, Enum.Material.Glass)
		vault.Transparency = 0.45
		for k = -2, 2 do
			Kit.cylinder(m, "VaultRib", 27, 1.2, at(k * 11, top, 18) * along, c.trim, Enum.Material.Metal)
		end
		Kit.part(
			m,
			"VaultGallery",
			Vector3.new(42, 3, 14),
			at(0, top + 1.5, 18),
			P.Warm:Lerp(P.Dark, 0.4),
			Enum.Material.Neon
		)
		Kit.neon(m, "VaultRidge", Vector3.new(46, 0.4, 0.6), at(0, top + 13.5, 18), glow)
	end,
	-- 7 : tours asymétriques et jardin suspendu
	function(m, at, top, glow, c, index)
		Kit.tower(
			m,
			"HighTower",
			at(-13, top, 21),
			Vector3.new(16, 49, 16),
			{ seed = index, color = c.wall, trim = c.trim, fins = 4 }
		)
		Kit.tower(
			m,
			"LowTower",
			at(11, top, 20),
			Vector3.new(24, 21, 18),
			{ seed = index + 2, color = c.wall, trim = c.trim }
		)
		Kit.deco(m, "SkyGarden", Vector3.new(22, 0.6, 16), at(11, top + 22.1, 20), P.Grass, Enum.Material.Grass)
		for k = 0, 2 do
			Kit.ball(m, "SkyTree", 5, at(4 + k * 7, top + 25, 18 + k % 2 * 5).Position, P.Hedge, Enum.Material.Grass)
		end
		Kit.neon(m, "HighTowerCrown", Vector3.new(16.4, 0.4, 16.4), at(-13, top + 50, 21), glow)
	end,
	-- 8 : voiles blanches
	function(m, at, top, glow, c, index)
		Kit.tower(
			m,
			"SailBase",
			at(0, top, 20),
			Vector3.new(40, 14, 18),
			{ seed = index, color = P.Navy, trim = c.trim, fins = 7 }
		)
		for k = 0, 3 do
			local h = 18 + k * 9
			Kit.wedge(
				m,
				"Sail",
				Vector3.new(1.4, h, 20),
				at(-15 + k * 10, top + 14.8 + h / 2, 20),
				P.White,
				Enum.Material.SmoothPlastic
			)
			Kit.neon(m, "SailLine", Vector3.new(1.6, 0.3, 20), at(-15 + k * 10, top + 15, 20), glow)
		end
	end,
	-- 9 : tour ronde à plateaux
	function(m, at, top, glow, c, index)
		for k = 0, 6 do
			local d = 24 - math.abs(k - 2) * 1.6
			Kit.cylinder(
				m,
				"RoundWindows",
				d - 2.5,
				5,
				at(0, top + k * 6.4 + 3.6, 20),
				Kit.windowColor(index + k * 2),
				Enum.Material.Neon
			)
			Kit.cylinder(m, "RoundPlate", d, 1.4, at(0, top + k * 6.4 + 0.7, 20), c.trim, Enum.Material.SmoothPlastic)
			Kit.cylinder(m, "RoundCore", d - 7, 5.2, at(0, top + k * 6.4 + 3.6, 20), c.wall, Enum.Material.Metal)
		end
		Kit.cylinder(m, "RoundCap", 16, 1.6, at(0, top + 45.6, 20), c.trim, Enum.Material.SmoothPlastic)
		Kit.cylinder(m, "RoundGlow", 16.4, 0.4, at(0, top + 45, 20), glow, Enum.Material.Neon)
		for k = 0, 7 do
			local a = math.rad(k * 45)
			Kit.deco(
				m,
				"RoundFin",
				Vector3.new(0.5, 44, 0.8),
				at(math.sin(a) * 10.2, top + 22, 20 + math.cos(a) * 10.2),
				P.MetalLight,
				Enum.Material.Metal
			)
		end
	end,
	-- 10 : terrasses jardin en gradins
	function(m, at, top, glow, c, index)
		local y = top
		for k, w in ipairs({ 44, 34, 24, 14 }) do
			local d = 24 - k * 3
			Kit.tower(
				m,
				"GardenTier",
				at(0, y, 22),
				Vector3.new(w, 8, d),
				{ seed = index + k, color = P.Navy, trim = c.trim, fins = 7 - k }
			)
			y += 8.8
			Kit.deco(
				m,
				"GardenTerrace",
				Vector3.new(w - 1, 0.5, d - 1),
				at(0, y + 0.2, 22),
				P.Grass,
				Enum.Material.Grass
			)
			for _, s in ipairs({ -1, 1 }) do
				Kit.ball(
					m,
					"GardenTree",
					3.6,
					at(s * (w / 2 - 2.6), y + 1.8, 22).Position,
					P.Hedge,
					Enum.Material.Grass
				)
			end
		end
		Kit.neon(m, "GardenGlow", Vector3.new(44.6, 0.3, 21.6), at(0, top + 0.3, 22), glow)
	end,
	-- 11 : arche monumentale
	function(m, at, top, glow, c, index)
		for _, s in ipairs({ -1, 1 }) do
			Kit.tower(
				m,
				"ArchLeg",
				at(s * 17, top, 20),
				Vector3.new(11, 35, 14),
				{ seed = index + s * 2, color = c.wall, trim = c.trim, fins = 4 }
			)
		end
		Kit.tower(
			m,
			"ArchBeam",
			at(0, top + 35.8, 20),
			Vector3.new(46, 9, 15),
			{ seed = index, color = c.wall, trim = c.trim, fins = 9, floor = 9 }
		)
		Kit.neon(m, "ArchGlow", Vector3.new(22, 0.3, 0.4), at(0, top + 35.6, 13), glow)
	end,
	-- 12 : prismes pivotés
	function(m, at, top, glow, c, index)
		local y = top
		for k, w in ipairs({ 21, 16, 11 }) do
			Kit.tower(
				m,
				"Prism",
				at(0, y, 20) * CFrame.Angles(0, math.rad(k % 2 * 45), 0),
				Vector3.new(w, 14, w),
				{ seed = index + k, color = c.wall, trim = c.trim, fins = 5 - k }
			)
			y += 14.8
		end
		local gem = Kit.part(
			m,
			"PrismGem",
			Vector3.new(6, 6, 6),
			at(0, y + 4, 20) * CFrame.Angles(math.rad(45), math.rad(45), 0),
			P.Gold,
			Enum.Material.Metal
		)
		gem.CanCollide = false
		Kit.neon(m, "PrismGlow", Vector3.new(11.6, 0.3, 11.6), at(0, y + 0.1, 20), glow)
	end,
}

-- Couronnes « Lotus » : { modèle, x, z, échelle, rotation }… une composition par studio.
local CROWNS = {
	{ { "CrownTwist", 0, 19, 1, 0 } },
	{ { "CrownDiscs", 0, 19, 1.12, 0 } },
	{ { "CrownHelix", -13, 20, 0.92, 0 }, { "CrownHelix", 12, 20, 0.7, 180 } },
	{ { "CrownSail", 0, 20, 1, 0 } },
	{ { "CrownHalo", 0, 20, 1.1, 0 } },
	{ { "CrownCocoon", 0, 20, 1.05, 0 } },
	{ { "CrownDiscs", -12, 20, 0.86, 40 }, { "CrownTwist", 13, 21, 0.68, 30 } },
	{ { "CrownHelix", 0, 20, 1.08, 90 } },
	{ { "CrownCocoon", -13, 20, 0.86, 0 }, { "CrownCocoon", 12, 21, 0.62, 45 } },
	{ { "CrownTwist", 0, 20, 1.15, 45 } },
	{ { "CrownHalo", 0, 20, 1, 0 } },
	{ { "CrownSail", 0, 20, 0.92, 180 } },
}

local function crown(model, cf, accent, index)
	local list = CROWNS[(index - 1) % #CROWNS + 1]
	for _, c in ipairs(list) do
		if not Neo.available(c[1]) then
			return false
		end
	end
	local group = Kit.model(model, "Rooftop")
	for _, c in ipairs(list) do
		local at = cf * CFrame.new(c[2], H + 1, c[3]) * CFrame.Angles(0, math.rad(c[5]), 0)
		Neo.place(group, c[1], at, { scale = c[4], tint = { glow = accent } })
	end
	-- jardin de toit de part et d'autre
	for _, s in ipairs({ -1, 1 }) do
		Neo.place(group, "TreeUmbrella", cf * CFrame.new(s * 25, H + 1, 12), { scale = 0.62, name = "RoofTree" })
	end
	return true
end

local function rooftop(model, cf, accent, index)
	local function at(x, y, z)
		return cf * CFrame.new(x, y, z)
	end
	for _, s in ipairs({ -1, 1 }) do
		Kit.planter(model, at(s * 26, H + 1, -5), 8, 2.4)
	end
	if crown(model, cf, accent, index) then
		return
	end
	ROOFTOPS[(index - 1) % #ROOFTOPS + 1](Kit.model(model, "Rooftop"), at, H + 1, Kit.soft(accent), look(index), index)
end

function StudioBuilder.build(parent, index, count)
	local cf = Layout.studioCFrame(index, count)
	local accent = Layout.studioColor(index)
	local name = Layout.studioName(index)
	local model = Kit.model(parent, "Base_" .. index)
	model:SetAttribute("AIC_BaseIndex", index)
	model:SetAttribute("AIC_StudioName", name)
	model.WorldPivot = cf
	model:GetAttributeChangedSignal("AIC_PCTier"):Connect(function()
		StudioBuilder.applyPCTier(model, model:GetAttribute("AIC_PCTier"))
	end)
	local function at(x, y, z)
		return cf * CFrame.new(x, y, z)
	end
	local prompts = {}

	-- lot : dalle, liseré, allée d'entrée
	Kit.part(
		model,
		"Lot",
		Vector3.new(Layout.LOT_WIDTH, 0.4, Layout.LOT_DEPTH),
		at(0, 0, 0),
		P.Concrete,
		Enum.Material.Concrete
	)
	Kit.part(model, "EntryWalk", Vector3.new(14, 0.2, 32), at(0, 0.25, -26), P.Tile, Enum.Material.Pavement)
	for _, s in ipairs({ -1, 1 }) do
		Kit.deco(
			model,
			"LotEdge",
			Vector3.new(0.5, 0.15, Layout.LOT_DEPTH),
			at(s * Layout.LOT_WIDTH / 2, 0.25, 0),
			P.Steel,
			Enum.Material.Metal
		)
	end
	Kit.neon(
		model,
		"LotEdge",
		Vector3.new(Layout.LOT_WIDTH, 0.15, 0.5),
		at(0, 0.25, -Layout.LOT_DEPTH / 2),
		Kit.soft(accent)
	)

	building(model, cf, accent, index, prompts)
	local style = Layout.studioStyle(index)
	model:SetAttribute("AIC_StudioStyle", style)
	rooftop(model, cf, accent, index)
	dressFacade(model, cf, accent, index)
	forecourt(model, cf, index)

	-- ascenseur extérieur vers la terrasse du toit (arrière droit) + passerelle + garde-corps
	local EX, EZ = 39, 36
	local shaftH = H + 10 -- 9 studs libres au-dessus de la cabine en haut (personnage ≈ 5)
	Kit.part(model, "ElevatorPit", Vector3.new(7, 0.3, 7), at(EX, 0.3, EZ), P.Dark, Enum.Material.DiamondPlate)
	for _, side in ipairs({ { 3.6, 0, 0.4, 7.4 }, { 0, -3.6, 7.4, 0.4 }, { 0, 3.6, 7.4, 0.4 } }) do
		Kit.glass(
			model,
			"ElevatorShaft",
			Vector3.new(side[3], shaftH, side[4]),
			at(EX + side[1], shaftH / 2, EZ + side[2])
		)
	end
	for _, c in ipairs({ { -3.6, -3.6 }, { 3.6, -3.6 }, { -3.6, 3.6 }, { 3.6, 3.6 } }) do
		Kit.deco(
			model,
			"ElevatorFrame",
			Vector3.new(0.5, shaftH, 0.5),
			at(EX + c[1], shaftH / 2, EZ + c[2]),
			P.MetalLight,
			Enum.Material.Metal
		)
	end
	Kit.part(
		model,
		"ElevatorTop",
		Vector3.new(7.6, 0.6, 7.6),
		at(EX, shaftH + 0.3, EZ),
		P.MetalLight,
		Enum.Material.Metal
	)
	local car = Kit.part(
		model,
		"ElevatorCar",
		Vector3.new(6.6, 0.6, 6.6),
		at(EX, 0.75, EZ),
		P.MetalLight,
		Enum.Material.DiamondPlate
	)
	car:SetAttribute("AIC_Elevator", true)
	car:SetAttribute("AIC_LowY", 0.75)
	car:SetAttribute("AIC_HighY", H + 0.7) -- dessus de la cabine au niveau du toit (y = H + 1)
	car:SetAttribute("AIC_BaseIndex", index)
	Kit.light(car, accent, 10, 1)
	Kit.prompt(
		car,
		"Monter / descendre",
		"Ascenseur",
		{ AIC_Action = "Elevator", AIC_Call = "Toggle" },
		{ name = "ElevatorPrompt", distance = 6 }
	)
	-- boutons d'appel en bas et sur le toit
	local callLow = Kit.part(
		model,
		"ElevatorCallLow",
		Vector3.new(0.8, 1.6, 0.8),
		at(EX - 2, 3.2, EZ - 4.6),
		P.Dark,
		Enum.Material.Metal
	)
	Kit.neon(model, "CallGlow", Vector3.new(0.5, 0.5, 0.9), at(EX - 2, 3.6, EZ - 4.6 - 0.45), accent)
	Kit.prompt(
		callLow,
		"Appeler l'ascenseur",
		"Rez-de-chaussée",
		{ AIC_Action = "Elevator", AIC_Call = "Low", AIC_BaseIndex = index },
		{ name = "ElevatorCall", distance = 4 }
	)
	Kit.part(
		model,
		"ElevatorBridge",
		Vector3.new(3.4, 1, 6.6),
		at(W + 2.4, H + 0.5, EZ),
		P.MetalLight,
		Enum.Material.DiamondPlate
	)
	local callHigh = Kit.part(
		model,
		"ElevatorCallHigh",
		Vector3.new(0.8, 1.6, 0.8),
		at(W - 1, H + 2.8, EZ - 4),
		P.Dark,
		Enum.Material.Metal
	)
	Kit.prompt(
		callHigh,
		"Appeler l'ascenseur",
		"Terrasse du toit",
		{ AIC_Action = "Elevator", AIC_Call = "High", AIC_BaseIndex = index },
		{ name = "ElevatorCall", distance = 4 }
	)
	-- garde-corps vitré autour de la terrasse (ouvert vers la passerelle)
	local roofTop = H + 1
	local rw, rz0, rz1 = W + 1, D0 - 1, D1 + 1
	local function rail(a0, b0)
		local mid = (a0 + b0) / 2
		local len = (b0 - a0).Magnitude
		Kit.glass(model, "RoofRail", Vector3.new(0.3, 3, len), CFrame.lookAt(mid, b0) * CFrame.new(0, 1.5, 0))
	end
	local function p(x, z)
		return at(x, roofTop, z).Position
	end
	-- à l'avant, le verre s'arrête à l'enseigne : placé devant, il en masquerait le texte
	for _, s in ipairs({ -1, 1 }) do
		rail(p(s * rw, rz0), p(s * 20.6, rz0))
		rail(p(s * 20.6, rz0), p(s * 20.6, D0 + 1.4))
	end
	rail(p(-rw, rz1), p(rw, rz1))
	rail(p(-rw, rz0), p(-rw, rz1))
	rail(p(rw, rz0), p(rw, EZ - 3.4)) -- l'ouverture mène à la passerelle de l'ascenseur

	-- enseigne lumineuse sur le toit (face au centre-ville)
	local sign = Kit.part(
		model,
		"Sign",
		Vector3.new(40, 7, 1),
		at(0, H + 5, D0 + 1),
		Color3.fromRGB(10, 12, 20),
		Enum.Material.Metal
	)
	local label =
		Kit.label(sign, Enum.NormalId.Front, name, { color = accent, ppu = 20, maxDistance = 900, padding = 0.04 })
	Kit.deco(model, "SignFrame", Vector3.new(40.6, 0.5, 1.2), at(0, H + 8.7, D0 + 1), P.MetalLight, Enum.Material.Metal)
	Kit.neon(model, "SignFrame", Vector3.new(40.6, 0.5, 1.2), at(0, H + 1.3, D0 + 1), Kit.soft(accent))
	-- totem au bord de la route : nom + propriétaire
	local pylon = Kit.part(
		model,
		"Pylon",
		Vector3.new(5, 20, 1.4),
		at(-40, 10, -38),
		Color3.fromRGB(12, 14, 22),
		Enum.Material.Metal
	)
	local pylonLabel =
		Kit.label(pylon, Enum.NormalId.Front, name, { color = accent, ppu = 20, maxDistance = 500, padding = 0.1 })
	pylonLabel.TextWrapped = true
	Kit.deco(model, "PylonEdge", Vector3.new(0.4, 20, 1.6), at(-42.7, 10, -38), P.MetalLight, Enum.Material.Metal)
	Kit.deco(model, "PylonEdge", Vector3.new(0.4, 20, 1.6), at(-37.3, 10, -38), P.MetalLight, Enum.Material.Metal)
	Kit.neon(model, "PylonCap", Vector3.new(5.8, 0.6, 1.8), at(-40, 20.3, -38), Kit.soft(accent))

	-- panneau des statistiques du studio (parvis gauche)
	Kit.part(model, "StatsPost", Vector3.new(1.2, 6, 1.2), at(-22, 3, -26), P.Metal, Enum.Material.Metal)
	local statsPart =
		Kit.part(model, "StatsPanel", Vector3.new(14, 9, 0.6), at(-22, 10.5, -26), P.Dark, Enum.Material.Metal)
	local stats = Kit.board(statsPart, Enum.NormalId.Front, "STATISTIQUES", 5, accent, { ppu = 24 })
	local subLabel = stats.lines[1]

	-- scène de présentation des jeux (parvis droit) : estrade, écran géant, dalle « Jouer »
	Kit.cylinder(model, "Stage", 20, 0.8, at(24, 0.4, -26).Position, Color3.fromRGB(30, 34, 46), Enum.Material.Metal)
	local stageGlow =
		Kit.cylinder(model, "StageGlow", 20.6, 0.2, at(24, 0.75, -26).Position, Kit.soft(accent), Enum.Material.Neon)
	stageGlow.CanCollide = false
	for _, x in ipairs({ 17, 31 }) do
		Kit.part(model, "ScreenPost", Vector3.new(0.8, 14, 0.8), at(x, 7.5, -21), P.Metal, Enum.Material.Metal)
	end
	local showcasePart =
		Kit.part(model, "ShowcaseScreen", Vector3.new(15, 8.5, 0.5), at(24, 10, -21), P.Dark, Enum.Material.Glass)
	local showcase = Kit.board(showcasePart, Enum.NormalId.Front, "VITRINE DES JEUX", 3, accent, { ppu = 24 })
	local pad = Kit.neon(model, "PlayPad", Vector3.new(8, 0.4, 6), at(24, 1, -28), Color3.fromRGB(80, 230, 120))
	pad.CanCollide = true
	pad.CanQuery = true
	Kit.tag(pad, "AIC_Pulse", { AIC_PulsePhase = 0 })
	local playPrompt = Kit.prompt(
		pad,
		"Jouer",
		"Jeu du studio",
		{ AIC_Action = "Play", AIC_BaseIndex = index },
		{ name = "PlayPrompt" }
	)

	-- espace personnalisable (côté droit) : dalle quadrillée réservée aux décorations du studio
	Kit.part(
		model,
		"CustomArea",
		Vector3.new(12, 0.3, 36),
		at(40, 0.3, 12),
		Color3.fromRGB(52, 58, 72),
		Enum.Material.Slate
	)
	for k = 0, 6 do
		Kit.deco(
			model,
			"CustomGrid",
			Vector3.new(12, 0.08, 0.15),
			at(40, 0.48, -6 + k * 6),
			P.Steel,
			Enum.Material.Metal
		)
	end
	local customSign =
		Kit.part(model, "CustomSign", Vector3.new(10, 2.4, 0.4), at(40, 2.2, -7), P.Dark, Enum.Material.Metal)
	Kit.label(customSign, Enum.NormalId.Front, "ESPACE PERSONNALISABLE", { color = accent, padding = 0.1 })
	local customArea = model:FindFirstChild("CustomArea")
	customArea:SetAttribute("AIC_CustomSlots", 6)

	-- quai de transport rapide (côté gauche)
	local st = Layout.STUDIO_STATION_LOCAL
	local station = Kit.cylinder(
		model,
		"TransitPad",
		10,
		0.6,
		at(st.X, 0.5, st.Z).Position,
		Color3.fromRGB(28, 32, 44),
		Enum.Material.Metal
	)
	local ring = Kit.cylinder(
		model,
		"TransitGlow",
		10.6,
		0.2,
		at(st.X, 0.7, st.Z).Position,
		Kit.soft(P.Cyan),
		Enum.Material.Neon
	)
	ring.CanCollide = false
	for _, s in ipairs({ -1, 1 }) do
		Kit.part(
			model,
			"TransitArch",
			Vector3.new(0.8, 12, 0.8),
			at(st.X + s * 5, 6.5, st.Z),
			P.MetalLight,
			Enum.Material.Metal
		)
	end
	-- abri de métro au-dessus du quai de transport rapide
	Kit.part(model, "TransitShelter", Vector3.new(13, 0.6, 11), at(st.X, 12.8, st.Z), P.Navy, Enum.Material.Metal)
	Kit.neon(model, "TransitShelterLight", Vector3.new(9, 0.15, 0.6), at(st.X, 12.4, st.Z), P.Warm)
	Kit.glass(model, "TransitShelterGlass", Vector3.new(9, 8, 0.3), at(st.X, 5, st.Z + 5))
	local archTop = Kit.deco(
		model,
		"TransitArchTop",
		Vector3.new(11, 1.8, 0.4),
		at(st.X, 14, st.Z - 5),
		P.Dark,
		Enum.Material.Metal
	)
	Kit.label(archTop, Enum.NormalId.Front, "Ⓜ TRANSPORT RAPIDE", { color = P.White, padding = 0.06 })
	Kit.prompt(
		station,
		"AI CORE Market",
		"Transport rapide",
		{ AIC_Action = "Transit", AIC_Target = "Market", AIC_From = index },
		{ name = "TransitMarket", key = Enum.KeyCode.E }
	)
	Kit.prompt(
		station,
		"Studio suivant →",
		"Transport rapide",
		{ AIC_Action = "Transit", AIC_Target = "Next", AIC_From = index },
		{ name = "TransitNext", key = Enum.KeyCode.R }
	)
	Kit.prompt(
		station,
		"← Studio précédent",
		"Transport rapide",
		{ AIC_Action = "Transit", AIC_Target = "Prev", AIC_From = index },
		{ name = "TransitPrev", key = Enum.KeyCode.F }
	)

	-- chaque studio commence avec le PC Starter (écran du palier 1) ; la Boutique le fait évoluer
	StudioBuilder.applyPCTier(model, model:GetAttribute("AIC_PCTier") or 1)

	return {
		model = model,
		label = label,
		subLabel = subLabel,
		pylonLabel = pylonLabel,
		studioPrompts = prompts,
		studioPrompt = prompts[1],
		playPrompt = playPrompt,
		stats = stats,
		showcase = showcase,
		station = station,
		cframe = cf,
	}
end

-- PC DevOS : l'écran du poste principal grandit et change de néon avec le PC du studio
-- (tier 1 = PC Starter ... 5 = AI Supercomputer, acheté en Boutique par le directeur).
local TIER_GLOW = {
	Color3.fromRGB(120, 130, 150), -- PC Starter : gris
	Color3.fromRGB(80, 200, 255), -- Advanced : cyan
	Color3.fromRGB(120, 255, 140), -- Professional : vert
	Color3.fromRGB(255, 170, 60), -- Ultimate : orange
	Color3.fromRGB(255, 80, 220), -- AI Supercomputer : magenta
}

local function mainDesk(model)
	for _, d in ipairs(model:GetDescendants()) do
		if d.Name == "PCSeat" and d:GetAttribute("AIC_Main") == true and d.Parent then
			return d.Parent
		end
	end
	return nil
end

function StudioBuilder.applyPCTier(model, tier)
	tier = math.clamp(math.floor(tonumber(tier) or 1), 1, #TIER_GLOW)
	local desk = model and mainDesk(model)
	local target = desk and desk:FindFirstChild("PCScreen")
	if not target then
		return false
	end
	-- écran derrière les moniteurs, plus large et plus haut à chaque palier
	local size = Vector3.new(3.2 + tier * 0.9, 1.6 + tier * 0.45, 0.2)
	local cf = target.CFrame * CFrame.new(0, 0.25 + tier * 0.2, 0.7)
	local screen = desk:FindFirstChild("TierScreen")
		or Kit.deco(desk, "TierScreen", size, cf, Color3.fromRGB(10, 14, 26), Enum.Material.Glass)
	screen.Size, screen.CFrame = size, cf
	local glow = desk:FindFirstChild("TierGlow")
		or Kit.neon(desk, "TierGlow", Vector3.new(1, 0.15, 0.15), cf, TIER_GLOW[tier])
	glow.Size = Vector3.new(size.X, 0.15, 0.15)
	glow.CFrame = cf * CFrame.new(0, size.Y / 2 + 0.1, 0)
	glow.Color = TIER_GLOW[tier]
	model:SetAttribute("AIC_PCTierShown", tier)
	return true
end

return StudioBuilder
