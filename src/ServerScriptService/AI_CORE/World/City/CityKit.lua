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

local Kit = {}

Kit.Palette = {
	Metal = Color3.fromRGB(58, 62, 74),
	MetalLight = Color3.fromRGB(150, 156, 170),
	Steel = Color3.fromRGB(105, 110, 124),
	Dark = Color3.fromRGB(24, 26, 34),
	Glass = Color3.fromRGB(150, 210, 255),
	Concrete = Color3.fromRGB(170, 172, 180),
	Tile = Color3.fromRGB(205, 208, 216),
	Road = Color3.fromRGB(38, 40, 48),
	Grass = Color3.fromRGB(70, 150, 85),
	White = Color3.fromRGB(240, 242, 248),
	Cyan = Color3.fromRGB(0, 210, 255),
	Magenta = Color3.fromRGB(255, 60, 190),
}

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

function Kit.glass(parent, name, size, at, props)
	local p = Kit.part(parent, name, size, at, Kit.Palette.Glass, Enum.Material.Glass, props)
	p.Transparency = 0.55
	p.Reflectance = 0.15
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
	local length = 2 * radius * math.tan(step / 2) + 0.05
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

return Kit
