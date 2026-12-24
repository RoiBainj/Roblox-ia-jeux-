--!nonstrict
--[[
	CityKit — briques de construction réutilisées par tous les bâtiments de Developer City.

	Toutes les pièces sont ancrées, lisses, sans script. Les néons et décors fins ne collisionnent
	pas et ne projettent pas d'ombre (moins de calcul). Les animations sont jouées côté client
	(AI_CORE_CityFX) à partir des tags CollectionService posés ici :
		AIC_Spin  : tourne autour de son axe Y (attribut AIC_SpinSpeed, degrés/s)
		AIC_Pulse : intensité néon pulsée (Transparency oscillante)
		AIC_Bob   : flotte de haut en bas
]]

local CollectionService = game:GetService("CollectionService")

local Neo = require(script.Parent.NeoMeshes)

local Kit = {}

Kit.Palette = {
	Metal = Color3.fromRGB(104, 112, 130),
	MetalLight = Color3.fromRGB(202, 208, 220),
	Steel = Color3.fromRGB(164, 173, 190),
	Dark = Color3.fromRGB(18, 22, 34),
	Navy = Color3.fromRGB(98, 103, 120), -- ardoise
	Glass = Color3.fromRGB(150, 200, 235),
	Concrete = Color3.fromRGB(192, 196, 205),
	Stone = Color3.fromRGB(184, 189, 199),
	Tile = Color3.fromRGB(202, 206, 215),
	Road = Color3.fromRGB(62, 66, 78),
	Grass = Color3.fromRGB(116, 164, 76),
	Hedge = Color3.fromRGB(78, 128, 60),
	White = Color3.fromRGB(216, 220, 230),
	Warm = Color3.fromRGB(255, 220, 170),
	Gold = Color3.fromRGB(214, 172, 88),
	Cyan = Color3.fromRGB(72, 196, 246),
	Magenta = Color3.fromRGB(150, 118, 236), -- violet discret
}

-- Couleur d'accent assourdie : les néons soulignent, ils ne dominent pas.
function Kit.soft(color)
	return color:Lerp(Color3.fromRGB(74, 84, 108), 0.5)
end

-- Fenêtres de nuit : bureaux allumés (chaud, froid) ou éteints. Suite fixe : même ville à chaque fois.
local WINDOW_COLORS = {
	Color3.fromRGB(126, 116, 102),
	Color3.fromRGB(28, 36, 56),
	Color3.fromRGB(96, 104, 114),
	Color3.fromRGB(116, 104, 88),
	Color3.fromRGB(24, 32, 50),
	Color3.fromRGB(80, 72, 64),
	Color3.fromRGB(38, 48, 70),
}
function Kit.windowColor(seed)
	return WINDOW_COLORS[(seed * 5 + math.floor(seed / 3)) % #WINDOW_COLORS + 1]
end

local function apply(p, props)
	if props then
		for k, v in pairs(props) do
			p[k] = v
		end
	end
	return p
end

local function finish(p, parent, name, color, material)
	p.Name = name
	p.Anchored = true
	p.Color = color or Kit.Palette.Concrete
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- Pavé. `at` : CFrame ou Vector3.
function Kit.part(parent, name, size, at, color, material, props)
	local p = Instance.new("Part")
	p.Size = size
	p.CFrame = typeof(at) == "CFrame" and at or CFrame.new(at)
	finish(p, parent, name, color, material)
	return apply(p, props)
end

-- Décor fin : pas de collision, pas d'ombre, pas de requêtes tactiles.
function Kit.deco(parent, name, size, at, color, material, props)
	local p = Kit.part(parent, name, size, at, color, material, props)
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	return p
end

function Kit.neon(parent, name, size, at, color, props)
	return Kit.deco(parent, name, size, at, color, Enum.Material.Neon, props)
end

-- Baie vitrée éclairée la nuit (AI_CORE_Sky l'éteint en journée).
function Kit.window(parent, name, size, at, color, props)
	local p = Kit.neon(parent, name, size, at, color, props)
	CollectionService:AddTag(p, "AIC_NightWindow")
	return p
end

function Kit.glass(parent, name, size, at, props)
	local p = Kit.part(parent, name, size, at, Kit.Palette.Glass, Enum.Material.Glass, props)
	p.Transparency = 0.6
	p.Reflectance = 0.08
	p.CastShadow = false
	return p
end

-- Rampe (WedgePart) : partie haute du côté +Z local, pente vers -Z.
function Kit.wedge(parent, name, size, at, color, material, props)
	local p = Instance.new("WedgePart")
	p.Size = size
	p.CFrame = typeof(at) == "CFrame" and at or CFrame.new(at)
	finish(p, parent, name, color, material)
	return apply(p, props)
end

-- Cylindre vertical (axe Y) : `center` = centre du cylindre.
function Kit.cylinder(parent, name, diameter, height, center, color, material, props)
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Cylinder
	p.Size = Vector3.new(height, diameter, diameter)
	local cf = typeof(center) == "CFrame" and center or CFrame.new(center)
	p.CFrame = cf * CFrame.Angles(0, 0, math.rad(90))
	finish(p, parent, name, color, material)
	return apply(p, props)
end

function Kit.ball(parent, name, diameter, center, color, material, props)
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Ball
	p.Size = Vector3.new(diameter, diameter, diameter)
	p.CFrame = CFrame.new(center)
	finish(p, parent, name, color, material)
	return apply(p, props)
end

function Kit.light(part, color, range, brightness, kind)
	local l = Instance.new(kind or "PointLight")
	l.Color = color
	l.Range = range or 16
	l.Brightness = brightness or 1.5
	l.Shadows = false
	l.Parent = part
	return l
end

function Kit.tag(inst, tag, attrs)
	CollectionService:AddTag(inst, tag)
	if attrs then
		for k, v in pairs(attrs) do
			inst:SetAttribute(k, v)
		end
	end
	return inst
end

-- Texte sur une face d'une pièce. Renvoie le TextLabel.
function Kit.label(part, face, text, opts)
	opts = opts or {}
	local gui = Instance.new("SurfaceGui")
	gui.Name = opts.name or "Label"
	gui.Face = face or Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = opts.ppu or 30
	gui.LightInfluence = opts.lit and 1 or 0
	gui.Brightness = opts.brightness or 1.5
	gui.MaxDistance = opts.maxDistance or 400
	gui.Parent = part
	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextScaled = true
	label.Font = opts.font or Enum.Font.GothamBlack
	label.TextColor3 = opts.color or Color3.new(1, 1, 1)
	label.Text = text or ""
	label.Parent = gui
	if opts.stroke then
		local s = Instance.new("UIStroke")
		s.Color = opts.stroke
		s.Thickness = 2
		s.Parent = label
	end
	if opts.padding then
		local pad = Instance.new("UIPadding")
		local u = UDim.new(opts.padding, 0)
		pad.PaddingLeft, pad.PaddingRight, pad.PaddingTop, pad.PaddingBottom = u, u, u, u
		pad.Parent = label
	end
	return label
end

-- Panneau multi-lignes (statistiques, écrans) : renvoie { frame, lines = { TextLabel... } }
function Kit.board(part, face, title, lineCount, accent, opts)
	opts = opts or {}
	local gui = Instance.new("SurfaceGui")
	gui.Name = opts.name or "Board"
	gui.Face = face or Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = opts.ppu or 40
	gui.LightInfluence = 0
	gui.Brightness = 1.5
	gui.MaxDistance = opts.maxDistance or 200
	gui.Parent = part
	local frame = Instance.new("Frame")
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = Color3.fromRGB(8, 12, 22)
	frame.BackgroundTransparency = 0.05
	frame.Parent = gui
	local stroke = Instance.new("UIStroke")
	stroke.Color = accent
	stroke.Thickness = 6
	stroke.Parent = frame
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0.02, 0)
	layout.Parent = frame
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0.05, 0)
	pad.PaddingRight = UDim.new(0.05, 0)
	pad.PaddingTop = UDim.new(0.04, 0)
	pad.Parent = frame
	local head = Instance.new("TextLabel")
	head.Name = "Title"
	head.LayoutOrder = 0
	head.Size = UDim2.fromScale(1, 0.2)
	head.BackgroundTransparency = 1
	head.TextScaled = true
	head.Font = Enum.Font.GothamBlack
	head.TextColor3 = accent
	head.TextXAlignment = Enum.TextXAlignment.Left
	head.Text = title
	head.Parent = frame
	local lines = {}
	local h = math.min(0.14, 0.72 / math.max(1, lineCount))
	for i = 1, lineCount do
		local l = Instance.new("TextLabel")
		l.Name = "Line" .. i
		l.LayoutOrder = i
		l.Size = UDim2.fromScale(1, h)
		l.BackgroundTransparency = 1
		l.TextScaled = true
		l.Font = Enum.Font.GothamMedium
		l.TextColor3 = Color3.fromRGB(220, 230, 245)
		l.TextXAlignment = Enum.TextXAlignment.Left
		l.Text = ""
		l.Parent = frame
		lines[i] = l
	end
	return { frame = frame, title = head, lines = lines }
end

-- Anneau segmenté (route, néons, bords) : `segments` pavés tangents au cercle de rayon `radius`.
function Kit.ring(parent, name, radius, width, thickness, y, segments, color, material, props)
	local parts = {}
	local step = 2 * math.pi / segments
	local length = 2 * (radius + width / 2) * math.tan(step / 2) + 0.05 -- jointif au bord extérieur
	for i = 0, segments - 1 do
		local a = i * step
		local pos = Vector3.new(radius * math.sin(a), y, -radius * math.cos(a))
		local cf = CFrame.lookAt(pos, Vector3.new(0, y, 0)) -- -Z vers le centre : X tangent
		local p
		if material == Enum.Material.Neon then
			p = Kit.neon(parent, name, Vector3.new(length, thickness, width), cf, color, props)
		else
			p = Kit.part(parent, name, Vector3.new(length, thickness, width), cf, color, material, props)
		end
		parts[#parts + 1] = p
	end
	return parts
end

-- Pavé tendu entre deux points au sol (allées, rails, bordures).
function Kit.span(parent, name, a, b, width, thickness, color, material, props)
	local mid = (a + b) / 2
	local length = (b - a).Magnitude
	local cf = CFrame.lookAt(mid, b) -- -Z le long du segment
	if material == Enum.Material.Neon then
		return Kit.neon(parent, name, Vector3.new(width, thickness, length), cf, color, props)
	end
	return Kit.part(parent, name, Vector3.new(width, thickness, length), cf, color, material, props)
end

-- Porte coulissante vitrée à deux battants. `cf` : bas-centre de l'ouverture (X le long du mur).
-- DoorService l'ouvre en faisant glisser chaque battant de `halfWidth` vers l'extérieur.
function Kit.slidingDoor(parent, cf, halfWidth, height, attrs)
	local m = Kit.model(parent, "Door")
	m:SetAttribute("AIC_Door", true)
	m:SetAttribute("AIC_DoorSlide", halfWidth * 0.95)
	for k, v in pairs(attrs or {}) do
		m:SetAttribute(k, v)
	end
	for _, s in ipairs({ -1, 1 }) do
		local panel = Kit.part(
			m,
			s < 0 and "DoorLeft" or "DoorRight",
			Vector3.new(halfWidth - 0.1, height, 0.4),
			cf * CFrame.new(s * halfWidth / 2, height / 2, 0),
			Kit.Palette.Glass,
			Enum.Material.Glass
		)
		panel.Transparency = 0.45
		panel.Reflectance = 0.2
		panel.CastShadow = false
		panel:SetAttribute("AIC_Side", s)
	end
	m.PrimaryPart = m:FindFirstChild("DoorLeft")
	return m
end

function Kit.model(parent, name)
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

function Kit.prompt(parent, action, objectText, attrs, opts)
	opts = opts or {}
	local p = Instance.new("ProximityPrompt")
	p.Name = opts.name or (tostring(attrs and attrs.AIC_Action or "Action") .. "Prompt")
	p.ActionText = action
	p.ObjectText = objectText or ""
	p.HoldDuration = opts.hold or 0
	p.MaxActivationDistance = opts.distance or 10
	p.RequiresLineOfSight = false
	p.KeyboardKeyCode = opts.key or Enum.KeyCode.E
	if attrs then
		for k, v in pairs(attrs) do
			p:SetAttribute(k, v)
		end
	end
	p.Parent = parent
	return p
end

-- Volume vitré à étages éclairés. `cf` : centre de la base. opts : { seed, color, trim, fins, floor }
function Kit.tower(parent, name, cf, size, opts)
	opts = opts or {}
	local w, h, d = size.X, size.Y, size.Z
	local seed = opts.seed or 1
	local detail = opts.detail or 1 -- épaisseur des montants (réduite pour les maquettes)
	local trim = opts.trim or Kit.Palette.MetalLight
	Kit.part(parent, name, size, cf * CFrame.new(0, h / 2, 0), opts.color or Kit.Palette.Navy, Enum.Material.Metal)
	local floors = math.max(1, math.floor(h / (opts.floor or 7)))
	local fh = h / floors
	for k = 1, floors do
		for _, s in ipairs({ -1, 1 }) do
			Kit.window(
				parent,
				"Windows",
				Vector3.new(w / 2 + 0.05, fh * 0.55, d + 0.2),
				cf * CFrame.new(s * (w / 4 + 0.025), (k - 0.5) * fh, 0),
				Kit.windowColor(seed * 3 + k * 2 + s)
			)
		end
	end
	local fins = opts.fins or 5
	for i = 0, fins - 1 do
		local x = fins == 1 and 0 or (w / 2 - 0.3 * detail) * (2 * i / (fins - 1) - 1) -- montants, façades latérales libres
		Kit.deco(
			parent,
			"Fin",
			Vector3.new(0.5 * detail, h, d + 0.8 * detail),
			cf * CFrame.new(x, h / 2, 0),
			trim,
			Enum.Material.Metal
		)
	end
	Kit.part(
		parent,
		"Cap",
		Vector3.new(w + detail, 0.8 * detail, d + detail),
		cf * CFrame.new(0, h + 0.4 * detail, 0),
		trim,
		Enum.Material.Metal
	)
end

-- Écran : fond dégradé, titre et sous-titre sur une face d'une pièce.
function Kit.screen(part, face, title, sub, color, opts)
	opts = opts or {}
	local gui = Instance.new("SurfaceGui")
	gui.Name = opts.name or "Screen"
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = opts.ppu or 24
	gui.LightInfluence = 0
	gui.Brightness = 1.2
	gui.MaxDistance = opts.maxDistance or 300
	gui.Parent = part
	local bg = Instance.new("Frame")
	bg.Name = "Content" -- surface libre : le contenu pourra être remplacé plus tard
	bg.Size = UDim2.fromScale(1, 1)
	bg.BorderSizePixel = 0
	bg.BackgroundColor3 = Color3.new(1, 1, 1)
	bg.Parent = gui
	local grad = Instance.new("UIGradient")
	grad.Rotation = 60
	grad.Color = ColorSequence.new(Color3.fromRGB(14, 20, 38), color:Lerp(Color3.fromRGB(14, 20, 38), 0.55))
	grad.Parent = bg
	for i, t in ipairs({ title, sub }) do
		if t and t ~= "" then
			local l = Instance.new("TextLabel")
			l.Name = i == 1 and "Title" or "Sub"
			l.BackgroundTransparency = 1
			l.Position = UDim2.fromScale(0.08, i == 1 and 0.16 or 0.58)
			l.Size = UDim2.fromScale(0.84, i == 1 and 0.38 or 0.28)
			l.TextScaled = true
			l.TextWrapped = true
			l.Font = i == 1 and Enum.Font.GothamBlack or Enum.Font.GothamMedium
			l.TextColor3 = i == 1 and Color3.fromRGB(240, 244, 252) or Color3.fromRGB(186, 200, 222)
			l.Text = t
			l.Parent = bg
		end
	end
	return gui
end

-- Support publicitaire : cadre métal et écran (une ou deux faces). `cf` : centre, avant = -Z.
function Kit.adScreen(parent, cf, w, h, title, sub, color, opts)
	opts = opts or {}
	local m = Kit.model(parent, "AdScreen")
	Kit.part(m, "Frame", Vector3.new(w + 0.8, h + 0.8, 0.7), cf, Kit.Palette.MetalLight, Enum.Material.Metal)
	local s = Kit.part(m, "Display", Vector3.new(w, h, 0.9), cf, Kit.Palette.Dark, Enum.Material.SmoothPlastic)
	Kit.screen(s, Enum.NormalId.Front, title, sub, color, opts)
	if opts.double then
		Kit.screen(s, Enum.NormalId.Back, title, sub, color, opts)
	end
	if opts.posts then -- hauteur du sol sous le centre
		for _, x in ipairs(w > 6 and { -w * 0.35, w * 0.35 } or { 0 }) do
			local len = opts.posts - h / 2
			Kit.part(
				m,
				"Post",
				Vector3.new(0.8, len, 0.6),
				cf * CFrame.new(x, -h / 2 - len / 2, 0),
				Kit.Palette.Metal,
				Enum.Material.Metal
			)
		end
	end
	return m
end

-- Jardinière : bac et haie taillée.
function Kit.planter(parent, cf, w, d, h)
	h = h or 1.8
	Kit.part(
		parent,
		"Planter",
		Vector3.new(w, 1.2, d),
		cf * CFrame.new(0, 0.6, 0),
		Kit.Palette.Stone,
		Enum.Material.Concrete
	)
	-- massif fleuri au-dessus d'une haie basse ; haie seule si le modèle manque
	local flowers = d >= 2.4 and math.max(1, math.floor(w / 7)) or 0
	for i = 1, flowers do
		local x = (i - (flowers + 1) / 2) * w / flowers
		if
			not Neo.place(parent, "Flowers", cf * CFrame.new(x, 1.5, 0), { scale = math.min(1, d / 5), shadow = false })
		then
			flowers = 0
			break
		end
	end
	if flowers > 0 then
		h = 0.5
	end
	Kit.deco(
		parent,
		"Hedge",
		Vector3.new(w - 0.6, h, d - 0.6),
		cf * CFrame.new(0, 1.2 + h / 2, 0),
		Kit.Palette.Hedge,
		Enum.Material.Grass
	)
end

function Kit.bollard(parent, pos, color)
	Kit.cylinder(parent, "Bollard", 0.8, 2.6, pos + Vector3.new(0, 1.3, 0), Kit.Palette.Metal, Enum.Material.Metal)
	Kit.cylinder(
		parent,
		"BollardGlow",
		0.84,
		0.3,
		pos + Vector3.new(0, 2.3, 0),
		color or Kit.Palette.Warm,
		Enum.Material.Neon,
		{
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
		}
	)
end

-- Trophée décoratif : socle, tige, coupe (hauteur 2,6).
function Kit.trophy(parent, cf, color)
	color = color or Kit.Palette.Gold
	Kit.deco(
		parent,
		"TrophyBase",
		Vector3.new(1.3, 0.5, 1.3),
		cf * CFrame.new(0, 0.25, 0),
		Kit.Palette.Dark,
		Enum.Material.Marble
	)
	local stem = Kit.cylinder(parent, "TrophyStem", 0.4, 1, cf * CFrame.new(0, 1, 0), color, Enum.Material.Metal)
	local cup = Kit.ball(parent, "TrophyCup", 1.5, (cf * CFrame.new(0, 1.9, 0)).Position, color, Enum.Material.Metal)
	for _, p in ipairs({ stem, cup }) do
		p.CanCollide = false
		p.CanTouch = false
	end
end

-- Personnage décoratif immobile. `cf` : pieds au sol, regard = -Z. pose : idle, talk, wave, phone, sit
local SHIRTS = {
	Color3.fromRGB(52, 84, 140),
	Color3.fromRGB(196, 202, 214),
	Color3.fromRGB(88, 74, 140),
	Color3.fromRGB(44, 48, 60),
	Color3.fromRGB(56, 120, 130),
	Color3.fromRGB(176, 140, 80),
}
local SKINS = {
	Color3.fromRGB(204, 166, 138),
	Color3.fromRGB(140, 96, 70),
	Color3.fromRGB(176, 132, 100),
	Color3.fromRGB(94, 64, 50),
}
local HAIRS = {
	Color3.fromRGB(40, 30, 28),
	Color3.fromRGB(110, 74, 44),
	Color3.fromRGB(24, 24, 30),
	Color3.fromRGB(190, 160, 110),
}
function Kit.person(parent, cf, pose, seed)
	seed = seed or 1
	local m = Kit.model(parent, "Citizen")
	local shirt = SHIRTS[seed % #SHIRTS + 1]
	local skin = SKINS[(seed * 3) % #SKINS + 1]
	local sit = pose == "sit"
	local lift = sit and 0.1 or 0
	local function limb(name, size, at, color)
		return Kit.deco(m, name, size, cf * at, color, Enum.Material.SmoothPlastic)
	end
	limb("Torso", Vector3.new(2, 2, 1), CFrame.new(0, 3 + lift, 0), shirt)
	local head = limb(
		"Head",
		Vector3.new(1.2, 1.2, 1.2),
		CFrame.new(0, 4.6 + lift, 0) * CFrame.Angles(0, math.rad(seed * 37 % 50 - 25), 0),
		skin
	)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Head
	mesh.Scale = Vector3.new(1.25, 1.25, 1.25)
	mesh.Parent = head
	local face = Instance.new("Decal")
	face.Texture = "rbxasset://textures/face.png"
	face.Parent = head
	limb("Hair", Vector3.new(1.35, 0.5, 1.35), CFrame.new(0, 5.2 + lift, 0.08), HAIRS[(seed * 5) % #HAIRS + 1])
	local left, right = 0, 0 -- levée des bras vers l'avant, en degrés
	if pose == "talk" then
		left, right = 35, 60
	elseif pose == "wave" then
		right = 165
	elseif pose == "phone" then
		right = 100
	elseif sit then
		left, right = 45, 45
	else
		left, right = 6, -8
	end
	for _, arm in ipairs({ { "Left Arm", -1.5, left }, { "Right Arm", 1.5, right } }) do
		limb(
			arm[1],
			Vector3.new(0.95, 2, 0.95),
			CFrame.new(arm[2], 3.8 + lift, 0) * CFrame.Angles(math.rad(arm[3]), 0, 0) * CFrame.new(0, -0.8, 0),
			skin
		)
	end
	limb(
		"Legs",
		Vector3.new(1.95, 2, 0.95),
		sit and CFrame.new(0, 2.5, -1.2) * CFrame.Angles(math.rad(90), 0, 0) or CFrame.new(0, 1, 0),
		Kit.Palette.Dark
	)
	return m
end

return Kit
