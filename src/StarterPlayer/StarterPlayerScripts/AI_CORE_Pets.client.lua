--!nonstrict
--[[
	AI_CORE_Pets — l'IA équipée suit chaque joueur : modèle 3D, aura, lignes de code et tokens.

	Tout est local (rien ne passe par le réseau) : le serveur donne seulement l'IA équipée
	(attribut AIPets.ATTRIBUTE du joueur) et les modèles (ReplicatedStorage.AI_CORE_Pets).
	Les effets grandissent avec le rang (AIPets : champ fx). Loin de la caméra, ils s'arrêtent.
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("AI_CORE_Shared")
local AIPets = require(Shared:WaitForChild("AIPets"))
local Parts = require(Shared:WaitForChild("AIPetParts"))
local UITheme = require(Shared:WaitForChild("UITheme"))

local localPlayer = Players.LocalPlayer
local OFFSET = Vector3.new(3.4, -1.7, 2.6) -- à droite, un peu plus bas que le torse, derrière
local FX_DISTANCE, TEXT_DISTANCE, HIDE_DISTANCE = 90, 60, 220
local SNAP_DISTANCE = 45 -- téléportation : le compagnon réapparaît à côté du joueur
local IMPORT_TURN = CFrame.Angles(0, math.pi, 0) -- l'import FBX de Roblox retourne chaque pièce
local INK = Color3.fromRGB(12, 14, 40)
local MAX_TEXTS = 70
local TEXTURE = "rbxasset://textures/particles/"
local CHIP_COLORS = {
	Color3.fromRGB(255, 196, 60),
	Color3.fromRGB(90, 220, 140),
	Color3.fromRGB(90, 180, 255),
	Color3.fromRGB(255, 120, 190),
	Color3.fromRGB(180, 140, 255),
}

local calm = GuiService.ReducedMotionEnabled
local rng = Random.new()
local world = Instance.new("Folder")
world.Name = "AI_CORE_PetWorld"
world.Parent = workspace

-- ------------------------------------------------------------------ textes flottants

local texts, freeTexts = {}, {}

-- étiquette : ligne de code (texte coloré) ou token (pastille)
local function makeText(anchor)
	if not anchor then
		anchor = Instance.new("Attachment")
		anchor.Name = "AI_CORE_PetText"
		anchor.Parent = workspace.Terrain
	end
	local gui = Instance.new("BillboardGui")
	gui.LightInfluence = 0
	gui.MaxDistance = TEXT_DISTANCE + 20
	gui.Adornee = anchor
	gui.Parent = anchor
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BorderSizePixel = 0
	label.TextScaled = true
	label.Parent = gui
	UITheme.corner(label, 100)
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0.12, 0)
	pad.PaddingBottom = UDim.new(0.12, 0)
	pad.Parent = label
	local stroke = Instance.new("UIStroke")
	stroke.Color = INK
	stroke.Parent = label
	return { anchor = anchor, gui = gui, label = label, stroke = stroke }
end

local function styleChip(t, value, height)
	t.gui.Size = UDim2.fromScale(math.max(1.25, utf8.len(value) * 0.52 + 0.5) * height, height)
	t.label.Text = value
	t.label.Font = Enum.Font.FredokaOne
	t.label.TextColor3 = INK
	t.label.BackgroundColor3 = CHIP_COLORS[rng:NextInteger(1, #CHIP_COLORS)]
	t.stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	t.stroke.Thickness = 2
	t.solid = true
end

local function styleCode(t, value, color, height)
	t.gui.Size = UDim2.fromScale(utf8.len(value) * 0.62 * height, height)
	t.label.Text = value
	t.label.Font = Enum.Font.Code
	t.label.TextColor3 = color
	t.stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	t.stroke.Thickness = 1.5
	t.solid = false
end

local function setFade(t, fade)
	t.label.TextTransparency = fade
	t.label.BackgroundTransparency = t.solid and fade or 1
	t.stroke.Transparency = fade
end

local function spawnText(position, velocity, gravity, life, style)
	if #texts >= MAX_TEXTS then
		return
	end
	local t = table.remove(freeTexts) or makeText()
	style(t)
	t.position, t.velocity, t.gravity, t.life, t.age = position, velocity, gravity, life, 0
	t.anchor.WorldPosition = position
	setFade(t, 1)
	t.gui.Enabled = true
	table.insert(texts, t)
end

local function stepTexts(dt)
	for i = #texts, 1, -1 do
		local t = texts[i]
		t.age += dt
		if t.age >= t.life then
			t.gui.Enabled = false
			texts[i] = texts[#texts]
			texts[#texts] = nil
			table.insert(freeTexts, t)
		else
			t.velocity += Vector3.new(0, -t.gravity * dt, 0)
			t.position += t.velocity * dt
			t.anchor.WorldPosition = t.position
			local k = t.age / t.life
			setFade(t, k < 0.12 and 1 - k / 0.12 or math.max(0, (k - 0.6) / 0.4))
		end
	end
end

-- ------------------------------------------------------------------ construction

local function piece(parent, root, part, c0)
	part.Anchored = false
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Massless = true
	local weld = Instance.new("Weld")
	weld.Part0 = root
	weld.Part1 = part
	weld.C0 = c0
	weld.Parent = part
	part.Parent = parent
	return weld
end

-- robot simplifié, si le modèle 3D n'est pas disponible
local function simpleBody(model, root, pet)
	local s = pet.scale
	local function block(shape, size, at, color, material)
		local p = Instance.new("Part")
		p.Shape = shape
		p.Size = size * s
		p.Color = color
		p.Material = material or Enum.Material.SmoothPlastic
		piece(model, root, p, CFrame.new(at * s))
	end
	block(Enum.PartType.Ball, Vector3.one * 2.2, Vector3.new(0, 1.65, 0), pet.color)
	block(Enum.PartType.Ball, Vector3.one * 1.1, Vector3.new(0, 0.55, 0), pet.color)
	block(Enum.PartType.Block, Vector3.new(1.5, 0.9, 0.3), Vector3.new(0, 1.6, -1), INK)
	for _, x in ipairs({ -0.35, 0.35 }) do
		block(Enum.PartType.Ball, Vector3.one * 0.32, Vector3.new(x, 1.62, -1.15), pet.color2, Enum.Material.Neon)
	end
end

local function meshBody(model, root, pet, templates)
	local animated = {}
	for _, spec in ipairs(Parts[pet.key]) do
		local part = templates[spec.part]:Clone()
		part.Size = spec.size * pet.scale
		part.Color = spec.color
		part.Material = spec.neon and Enum.Material.Neon or Enum.Material.SmoothPlastic
		part.CastShadow = spec.part == "main"
		local c0 = CFrame.new(spec.center * pet.scale) * IMPORT_TURN
		local weld = piece(model, root, part, c0)
		if spec.group then
			local pivot = CFrame.new(spec.pivot * pet.scale)
			table.insert(animated, {
				weld = weld,
				group = spec.group,
				axis = spec.axis,
				pivot = pivot,
				rest = pivot:Inverse() * c0,
			})
		end
	end
	return animated
end

-- disque transparent portant un cercle de caractères
local function codeRing(model, root, pet, diameter)
	local part = Instance.new("Part")
	part.Size = Vector3.new(diameter, 0.05, diameter)
	part.Transparency = 1
	part.CastShadow = false
	local weld = piece(model, root, part, CFrame.identity)
	local text = table.concat(pet.code, "  ")
	local chars = {}
	for _, code in utf8.codes(text) do
		table.insert(chars, utf8.char(code))
	end
	local count = math.floor(diameter * 7)
	local guis = {}
	for _, face in ipairs({ Enum.NormalId.Top, Enum.NormalId.Bottom }) do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.LightInfluence = 0
		gui.Brightness = 2
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 40
		gui.MaxDistance = FX_DISTANCE
		gui.Parent = part
		local circle = Instance.new("Frame")
		circle.AnchorPoint = Vector2.new(0.5, 0.5)
		circle.Position = UDim2.fromScale(0.5, 0.5)
		circle.Size = UDim2.fromScale(0.8, 0.8)
		circle.BackgroundTransparency = 1
		circle.Parent = gui
		UITheme.corner(circle, 10000)
		local line = Instance.new("UIStroke")
		line.Color = pet.color
		line.Thickness = 3
		line.Transparency = 0.25
		line.Parent = circle
		for i = 1, count do
			local char = chars[(i - 1) % #chars + 1]
			if char ~= " " then
				local a = (i / count) * 2 * math.pi
				local l = Instance.new("TextLabel")
				l.BackgroundTransparency = 1
				l.AnchorPoint = Vector2.new(0.5, 0.5)
				l.Size = UDim2.fromOffset(24, 26)
				l.Position = UDim2.fromScale(0.5 + math.sin(a) * 0.455, 0.5 - math.cos(a) * 0.455)
				l.Rotation = math.deg(a)
				l.Font = Enum.Font.Code
				l.TextSize = 25
				l.TextColor3 = i % 3 == 0 and pet.color2 or pet.color
				l.Text = char
				l.Parent = gui
			end
		end
		table.insert(guis, gui)
	end
	return { weld = weld, guis = guis }
end

local function emitter(parent, texture, color, props)
	local e = Instance.new("ParticleEmitter")
	e.Texture = TEXTURE .. texture
	e.Color = color
	e.LightEmission = 1
	e.LightInfluence = 0
	for k, v in pairs(props) do
		e[k] = v
	end
	e.Parent = parent
	return e
end

local function fadeInOut(peak)
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.3, peak),
		NumberSequenceKeypoint.new(0.7, peak),
		NumberSequenceKeypoint.new(1, 1),
	})
end

local function attach(root, position)
	local a = Instance.new("Attachment")
	a.Position = position
	a.Parent = root
	return a
end

local function buildFx(pet, model, root, own)
	local fx, s = pet.fx, pet.scale
	local colors = ColorSequence.new(pet.color, pet.color2)
	local center = attach(root, Vector3.new(0, 1.5 * s, 0))
	local share = own and 1 or 0.5 -- les compagnons des autres sont plus discrets
	local list = {}

	table.insert(
		list,
		emitter(attach(root, Vector3.new(0, 1.7 * s + 0.4, 0)), "smoke_main.dds", ColorSequence.new(pet.color), {
			Rate = 4,
			Lifetime = NumberRange.new(1.6, 2.2),
			Speed = NumberRange.new(0),
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-25, 25),
			Size = NumberSequence.new(fx.glow * 0.7, fx.glow),
			Transparency = fadeInOut(0.6),
			LockedToPart = true,
			ZOffset = -1.2,
		})
	)
	local sparkles = emitter(center, "sparkles_main.dds", colors, {
		Rate = fx.sparkles * share,
		Lifetime = NumberRange.new(0.7, 1.5),
		Speed = NumberRange.new(0.5, 1.8),
		SpreadAngle = Vector2.new(180, 180),
		Acceleration = Vector3.new(0, 1.6, 0),
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.25, 0.22 + 0.02 * fx.orbit),
			NumberSequenceKeypoint.new(1, 0),
		}),
		Shape = Enum.ParticleEmitterShape.Sphere,
	})
	table.insert(list, sparkles)

	local light = Instance.new("PointLight")
	light.Color = pet.color
	light.Range = fx.light
	light.Brightness = 0.9
	light.Shadows = false
	light.Parent = center

	if fx.trail then
		local trail = Instance.new("Trail")
		trail.Attachment0 = attach(root, Vector3.new(0, 2.1 * s, 0.5 * s))
		trail.Attachment1 = attach(root, Vector3.new(0, 0.5 * s, 0.5 * s))
		trail.Color = colors
		trail.LightEmission = 1
		trail.LightInfluence = 0
		trail.Lifetime = 0.25 + fx.orbit * 0.05
		trail.Transparency = NumberSequence.new(0.45, 1)
		trail.WidthScale = NumberSequence.new(1, 0)
		trail.FaceCamera = true
		trail.Parent = root
		table.insert(list, trail)
	end

	local wave
	if fx.pillar then
		local bottom = attach(root, Vector3.new(0, -0.6, 0))
		local top = attach(root, Vector3.new(0, 13, 0))
		for i = 1, 4 do -- faisceaux emboîtés : bords doux
			local beam = Instance.new("Beam")
			beam.Attachment0, beam.Attachment1 = bottom, top
			beam.Width0, beam.Width1 = i * 0.65, i * 0.4
			beam.FaceCamera = true
			beam.Color = colors
			beam.LightEmission = 1
			beam.LightInfluence = 0
			beam.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.84),
				NumberSequenceKeypoint.new(0.4, 0.93),
				NumberSequenceKeypoint.new(1, 1),
			})
			beam.ZOffset = -1.5
			beam.Parent = root
			table.insert(list, beam)
		end
	end
	if fx.rings > 0 then
		wave = emitter(center, "explosion01_shockwave_main.dds", ColorSequence.new(pet.color2), {
			Enabled = false,
			Lifetime = NumberRange.new(0.7),
			Speed = NumberRange.new(0),
			Size = NumberSequence.new(0.5, fx.glow * 1.5),
			Transparency = NumberSequence.new(0.35, 1),
			LockedToPart = true,
			ZOffset = -1,
		})
	end

	local rings = {}
	for i = 1, fx.rings do
		table.insert(rings, codeRing(model, root, pet, 4.4 + i * 0.9))
	end
	local chips = {}
	for i = 1, fx.orbit do
		local t = makeText(attach(root, Vector3.zero))
		styleChip(t, pet.tokens[(i - 1) % #pet.tokens + 1], 0.5)
		t.label.BackgroundColor3 = i % 2 == 0 and pet.color2 or pet.color
		setFade(t, 0.05)
		table.insert(chips, t)
	end
	return {
		list = list,
		light = light,
		sparkles = sparkles,
		wave = wave,
		rings = rings,
		chips = chips,
		center = center,
		codeAt = 0.5,
		tokenAt = 1,
		waveAt = 3,
	}
end

-- ------------------------------------------------------------------ compagnons

local pets = {} -- player -> compagnon

local function templatesOf(key)
	local folder = ReplicatedStorage:FindFirstChild(AIPets.FOLDER)
	folder = folder and folder:FindFirstChild(key)
	if not folder then
		return nil
	end
	local out = {}
	for _, spec in ipairs(Parts[key]) do
		out[spec.part] = folder:FindFirstChild(spec.part)
		if not out[spec.part] then
			return nil -- encore en cours de réplication
		end
	end
	return out
end

local function removePet(player)
	local p = pets[player]
	if p then
		pets[player] = nil
		p.model:Destroy()
	end
end

local function makePet(player, modelId)
	local pet = AIPets.of(modelId)
	removePet(player)
	if not pet then
		return
	end
	local model = Instance.new("Model")
	model.Name = "Pet_" .. player.Name
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.one * 0.2
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide, root.CanTouch, root.CanQuery = false, false, false
	root.CastShadow = false
	root.Parent = model
	model.PrimaryPart = root
	local templates = templatesOf(pet.key)
	local animated = templates and meshBody(model, root, pet, templates) or {}
	if not templates then
		simpleBody(model, root, pet)
	end
	pets[player] = {
		pet = pet,
		modelId = modelId,
		detailed = templates ~= nil,
		model = model,
		root = root,
		animated = animated,
		fx = buildFx(pet, model, root, player == localPlayer),
		yaw = 0,
		idle = 0,
		clock = rng:NextNumber(0, 10),
		active = true,
	}
end

local function burst(p, amount)
	local origin = p.fx.center.WorldPosition + Vector3.new(0, 2.2 * p.pet.scale, 0)
	for _ = 1, amount do
		local a = rng:NextNumber(0, 2 * math.pi)
		local out = Vector3.new(math.cos(a), 0, math.sin(a)) * rng:NextNumber(1.5, 3.5)
		spawnText(
			origin + out * 0.25,
			out + Vector3.new(0, rng:NextNumber(4, 6.5), 0),
			9,
			rng:NextNumber(1.1, 1.6),
			function(t)
				styleChip(t, p.pet.tokens[rng:NextInteger(1, #p.pet.tokens)], 0.46)
			end
		)
	end
end

local function codeLine(p, cameraRight)
	local side = rng:NextInteger(0, 1) * 2 - 1
	local at = p.fx.center.WorldPosition
		+ cameraRight * side * rng:NextNumber(1.4, 2.6) * p.pet.scale / 0.7
		+ Vector3.new(0, rng:NextNumber(-0.6, 0.8), 0)
	spawnText(at, Vector3.new(0, rng:NextNumber(1, 1.7), 0), 0, rng:NextNumber(1.8, 2.6), function(t)
		local color = rng:NextInteger(1, 3) == 1 and p.pet.color2 or p.pet.color
		styleCode(t, p.pet.code[rng:NextInteger(1, #p.pet.code)], color, 0.5)
	end)
end

local function setActive(p, active)
	if p.active == active then
		return
	end
	p.active = active
	for _, e in ipairs(p.fx.list) do
		e.Enabled = active
	end
	p.fx.light.Enabled = active
	for _, r in ipairs(p.fx.rings) do
		for _, gui in ipairs(r.guis) do
			gui.Enabled = active
		end
	end
	for _, t in ipairs(p.fx.chips) do
		t.gui.Enabled = active
	end
end

local function angleStep(from, to, k)
	return from + ((to - from + math.pi) % (2 * math.pi) - math.pi) * k
end

local function animate(p, moving)
	local t = p.clock
	for _, a in ipairs(p.animated) do
		local turn = CFrame.identity
		if a.group == "globe" then
			turn = CFrame.Angles(0, t * 0.9, 0)
		elseif a.group == "ring" then
			turn = CFrame.fromAxisAngle(a.axis, t * 1.3)
		else
			local side = a.group:sub(-1) == "L" and 1 or -1
			local wing = a.group:sub(1, 4) == "wing"
			local speed = wing and (moving and 11 or 4) or 9
			local swing = wing and (moving and 0.42 or 0.2) or 0.12
			turn = wing and CFrame.Angles(0, side * (math.sin(t * speed) * swing + 0.1), 0)
				or CFrame.Angles(0, 0, side * math.sin(t * speed) * swing)
		end
		a.weld.C0 = a.pivot * turn * a.rest
	end
	for i, r in ipairs(p.fx.rings) do
		local dir = i % 2 == 0 and -1 or 1
		if i == 1 then
			r.weld.C0 = CFrame.new(0, -0.35, 0) * CFrame.Angles(0, t * 0.6, 0)
		else
			r.weld.C0 = CFrame.new(0, (i == 2 and 0.9 or 3.4) * p.pet.scale, 0)
				* CFrame.Angles(math.rad(6) * dir, 0, math.rad(5) * dir)
				* CFrame.Angles(0, t * 0.5 * dir, 0)
		end
	end
	for i, c in ipairs(p.fx.chips) do
		local a = t * 0.9 + i / #p.fx.chips * 2 * math.pi
		c.anchor.Position = Vector3.new(math.cos(a) * 2.9, 0.15 + math.sin(a * 2 + i) * 0.35, math.sin(a) * 2.9)
	end
end

local function stepPet(player, p, dt, camera)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local body = humanoid and humanoid.RootPart
	if not body or humanoid.Health <= 0 then
		p.model.Parent = nil
		p.position = nil
		return
	end
	local flat = body.CFrame.LookVector * Vector3.new(1, 0, 1)
	flat = flat.Magnitude > 0.05 and flat.Unit or Vector3.zAxis
	local facing = CFrame.lookAt(Vector3.zero, flat)
	local target = body.Position + facing * OFFSET
	if not p.position or (p.position - target).Magnitude > SNAP_DISTANCE then
		p.position = target
		p.yaw = math.atan2(-flat.X, -flat.Z)
		p.greet = true
	end
	p.position = p.position:Lerp(target, 1 - math.exp(-7 * dt))
	p.clock += dt

	local away = (camera.CFrame.Position - p.position).Magnitude
	if away > HIDE_DISTANCE then
		p.model.Parent = nil
		return
	end
	local velocity = body.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
	local moving = velocity.Magnitude > 2
	p.idle = moving and 0 or p.idle + dt
	-- en marche il regarde devant lui ; à l'arrêt il se tourne vers la caméra
	local look = moving and velocity.Unit or flat
	if p.idle > 0.8 then
		look = (camera.CFrame.Position - p.position) * Vector3.new(1, 0, 1)
	end
	if look.Magnitude > 0.05 then
		p.yaw = angleStep(p.yaw, math.atan2(-look.X, -look.Z), 1 - math.exp(-6 * dt))
	end
	local bob = calm and 0 or math.sin(p.clock * 2.4) * 0.22
	local lean = moving and -0.16 or 0
	p.lean = (p.lean or 0) + (lean - (p.lean or 0)) * (1 - math.exp(-6 * dt))
	p.root.CFrame = CFrame.new(p.position + Vector3.new(0, bob, 0))
		* CFrame.Angles(0, p.yaw, 0)
		* CFrame.Angles(p.lean, 0, calm and 0 or math.sin(p.clock * 1.7) * 0.05)
	p.model.Parent = world

	setActive(p, away < FX_DISTANCE)
	if not p.active then
		return
	end
	if not calm then
		animate(p, moving)
	end
	local fx, spec = p.fx, p.pet.fx
	if p.greet then -- apparition ou changement d'IA
		p.greet = false
		fx.sparkles:Emit(20 + spec.sparkles)
		if fx.wave then
			fx.wave:Emit(1)
		end
		burst(p, calm and 0 or spec.tokens + 2)
	end
	if calm or away > TEXT_DISTANCE then
		return
	end
	local rate = player == localPlayer and 1 or 0.4
	fx.codeAt -= dt * rate
	if fx.codeAt <= 0 then
		fx.codeAt = spec.codeEvery * rng:NextNumber(0.7, 1.3)
		codeLine(p, camera.CFrame.RightVector)
	end
	fx.tokenAt -= dt * rate
	if fx.tokenAt <= 0 then
		fx.tokenAt = spec.tokenEvery * rng:NextNumber(0.8, 1.2)
		burst(p, spec.tokens)
	end
	if spec.pillar then
		fx.waveAt -= dt
		if fx.waveAt <= 0 then
			fx.waveAt = 3.5
			fx.wave:Emit(1)
		end
	end
end

RunService.PreRender:Connect(function(dt)
	local camera = workspace.CurrentCamera
	for _, player in ipairs(Players:GetPlayers()) do
		local modelId = player:GetAttribute(AIPets.ATTRIBUTE)
		local p = pets[player]
		-- IA changée, ou modèle 3D arrivé après coup
		if modelId ~= (p and p.modelId) or (p and not p.detailed and templatesOf(p.pet.key)) then
			makePet(player, modelId)
			p = pets[player]
		end
		if p then
			stepPet(player, p, dt, camera)
		end
	end
	stepTexts(dt)
end)
Players.PlayerRemoving:Connect(removePet)
