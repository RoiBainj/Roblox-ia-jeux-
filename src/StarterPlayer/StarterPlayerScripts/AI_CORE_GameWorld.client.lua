--!nonstrict
--[[
	AI_CORE_GameWorld — ce qui bouge dans un jeu généré, dessiné chez le joueur (rien n'est décidé ici).

	  - Obstacles mobiles et plateformes qui disparaissent : même calcul que le serveur
	    (Shared/Movers), à partir de l'heure du serveur.
	  - Lave qui monte : propre à chaque joueur (attribut AIC_Lava).
	  - Ennemis : le serveur déplace une pièce invisible dix fois par seconde ; le personnage,
	    sa barre de vie et ses animations sont construits et lissés ici.
	  - Boutique : prix au-dessus des dalles, machines et monument visibles une fois achetés.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Movers = require(Shared:WaitForChild("Movers"))
local PetRules = require(Shared:WaitForChild("PetRules"))
local UITheme = require(Shared:WaitForChild("UITheme"))
local Attr = Constants.PlayerAttr
local player = Players.LocalPlayer
local rgb = Color3.fromRGB

local VIEW = 260 -- au-delà, rien n'est animé

local folder = Instance.new("Folder")
folder.Name = "AI_CORE_GameWorld"
folder.Parent = workspace.CurrentCamera -- rendu local uniquement

-- appelle add pour les pièces déjà là et à venir
local function track(tag, add, remove)
	for _, part in ipairs(CollectionService:GetTagged(tag)) do
		task.spawn(add, part)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(add)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(remove)
end

local function sparks(position, color, count)
	local anchor = Instance.new("Attachment")
	anchor.WorldPosition = position
	anchor.Parent = workspace.Terrain
	local p = Instance.new("ParticleEmitter")
	p.Color = ColorSequence.new(color)
	p.LightEmission = 0.8
	p.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 0) })
	p.Lifetime = NumberRange.new(0.3, 0.6)
	p.Speed = NumberRange.new(10, 18)
	p.SpreadAngle = Vector2.new(180, 180)
	p.Drag = 4
	p.Rate = 0
	p.Parent = anchor
	p:Emit(count)
	task.delay(1, function()
		anchor:Destroy()
	end)
end

-- ------------------------------------------------------------------ obstacles mobiles

local moving = {} -- [pièce] = { transparency, collide } d'origine
track("AIC_Moving", function(part)
	moving[part] = { part.Transparency, part.CanCollide }
end, function(part)
	moving[part] = nil
end)

local function updateMoving(t, eye)
	for part, original in pairs(moving) do
		local kind = part:GetAttribute("AIC_Mover")
		-- AIC_Base arrive avec le démarrage du jeu : avant, la pièce n'est pas à sa place
		if not part:GetAttribute("AIC_Base") or (part.Position - eye).Magnitude > VIEW then
			continue
		end
		if kind == "Blink" then
			local state = Movers.blink(t, part:GetAttribute("AIC_Phase"))
			part.CanCollide = state ~= "gone" and original[2]
			part.Transparency = state == "gone" and 0.85
				or state == "warn" and (math.floor(t * 10) % 2 == 0 and 0.5 or original[1])
				or original[1]
		else
			part.CFrame = Movers.of(part, t)
		end
	end
end

-- ------------------------------------------------------------------ lave qui monte

local lavaPart = nil
local lava = nil -- { at, speed, base, rise }
local function readLava()
	local raw = player:GetAttribute(Attr.Lava)
	local values = {}
	for n in (type(raw) == "string" and raw or ""):gmatch("[^;]+") do
		table.insert(values, tonumber(n))
	end
	if #values < 7 then
		lava = nil
		if lavaPart then
			lavaPart:Destroy()
			lavaPart = nil
		end
		return
	end
	lava = { at = values[1], speed = values[2], base = values[3], rise = values[4] }
	if not lavaPart then
		lavaPart = Instance.new("Part")
		lavaPart.Name = "RisingLava"
		lavaPart.Anchored = true
		lavaPart.CanCollide, lavaPart.CanTouch, lavaPart.CanQuery = false, false, false
		lavaPart.CastShadow = false
		lavaPart.Material = Enum.Material.CrackedLava
		lavaPart.Color = rgb(255, 110, 30)
		lavaPart.Parent = folder
	end
	lavaPart.Size = Vector3.new(values[7], 1, values[7])
	lavaPart.Position = Vector3.new(values[5], values[3] - 1, values[6])
end
player:GetAttributeChangedSignal(Attr.Lava):Connect(readLava)
readLava()

local function updateLava(t)
	if not lavaPart then
		return
	end
	local height = math.clamp((t - lava.at) * lava.speed, 0, lava.rise)
	-- une nappe pleine jusqu'au sol : on ne voit jamais dessous
	local size, position = lavaPart.Size, lavaPart.Position
	lavaPart.Size = Vector3.new(size.X, math.max(0.1, height), size.Z)
	lavaPart.Position = Vector3.new(position.X, lava.base + height / 2, position.Z)
	lavaPart.Transparency = height > 0 and 0 or 1
end

-- ------------------------------------------------------------------ ennemis

local LOOKS = {
	Zombie = { skin = rgb(110, 165, 90), body = rgb(60, 85, 130), legs = rgb(55, 50, 70), eyes = rgb(255, 70, 50) },
	Monster = { skin = rgb(150, 70, 190), body = rgb(120, 50, 160), legs = rgb(80, 35, 110), eyes = rgb(255, 230, 80) },
	Ghost = { skin = rgb(235, 240, 255), body = rgb(215, 225, 255), legs = rgb(215, 225, 255), eyes = rgb(20, 20, 40) },
}
local Ball, Block = Enum.PartType.Ball, Enum.PartType.Block

-- pièces : { nom, forme, taille, position (origine : centre), couleur, transparence? }
local function bodyParts(kind, variant)
	local look = LOOKS[kind] or LOOKS.Monster
	local list
	if kind == "Ghost" then
		list = {
			{ "Head", Ball, Vector3.new(3, 3, 3), Vector3.new(0, 0.8, 0), look.skin, 0.25 },
			{ "Body", Block, Vector3.new(2.6, 2.4, 2.4), Vector3.new(0, -0.6, 0), look.body, 0.35 },
			{ "LegL", Block, Vector3.new(1, 1.2, 1), Vector3.new(-0.7, -2.2, 0), look.legs, 0.5 },
			{ "LegR", Block, Vector3.new(1, 1.2, 1), Vector3.new(0.7, -2.2, 0), look.legs, 0.5 },
			{ "EyeL", Ball, Vector3.new(0.6, 0.6, 0.6), Vector3.new(-0.6, 1, -1.35), look.eyes },
			{ "EyeR", Ball, Vector3.new(0.6, 0.6, 0.6), Vector3.new(0.6, 1, -1.35), look.eyes },
		}
	else
		list = {
			{ "Head", Block, Vector3.new(1.7, 1.6, 1.6), Vector3.new(0, 1.7, 0), look.skin },
			{ "Body", Block, Vector3.new(2, 2, 1.1), Vector3.new(0, -0.1, 0), look.body },
			{ "ArmL", Block, Vector3.new(0.8, 0.8, 2.2), Vector3.new(-1.4, 0.5, -1), look.skin },
			{ "ArmR", Block, Vector3.new(0.8, 0.8, 2.2), Vector3.new(1.4, 0.5, -1), look.skin },
			{ "LegL", Block, Vector3.new(0.85, 1.4, 0.9), Vector3.new(-0.5, -1.8, 0), look.legs },
			{ "LegR", Block, Vector3.new(0.85, 1.4, 0.9), Vector3.new(0.5, -1.8, 0), look.legs },
			{ "EyeL", Ball, Vector3.new(0.4, 0.4, 0.4), Vector3.new(-0.4, 1.8, -0.8), look.eyes },
			{ "EyeR", Ball, Vector3.new(0.4, 0.4, 0.4), Vector3.new(0.4, 1.8, -0.8), look.eyes },
		}
	end
	if kind == "Monster" or variant == "Boss" then
		local horn = variant == "Boss" and rgb(255, 200, 60) or rgb(240, 235, 215)
		table.insert(list, { "HornL", Block, Vector3.new(0.35, 1.1, 0.35), Vector3.new(-0.7, 2.9, 0), horn })
		table.insert(list, { "HornR", Block, Vector3.new(0.35, 1.1, 0.35), Vector3.new(0.7, 2.9, 0), horn })
	end
	return list
end

local VARIANT_TINT = { Fast = rgb(255, 170, 60), Tank = rgb(120, 40, 40), Boss = rgb(200, 30, 40) }

local enemies = {} -- [pièce du serveur] = visuel

local function healthBar(parent, scale, boss)
	local board = Instance.new("BillboardGui")
	board.Size = UDim2.fromOffset(boss and 150 or 60, boss and 14 or 8)
	board.StudsOffsetWorldSpace = Vector3.new(0, 3.6 * scale + 0.6, 0)
	board.MaxDistance = 130
	board.Adornee = parent
	board.Enabled = boss -- les autres : seulement une fois blessés
	board.Parent = parent
	local track_, set = UITheme.progress(board, UITheme.Colors.danger, 8)
	track_.Size = UDim2.fromScale(1, 1)
	set(1)
	return board, set
end

local function addEnemy(part)
	if not part:IsA("BasePart") or enemies[part] or not part:IsDescendantOf(workspace) then
		return
	end
	local kind, variant = part:GetAttribute("AIC_Kind"), part:GetAttribute("AIC_Variant")
	local scale = part:GetAttribute("AIC_Scale") or 1
	local model = Instance.new("Model")
	model.Name = "EnemyVisual"
	local visual = {
		model = model,
		cframe = part.CFrame,
		scale = scale,
		ghost = kind == "Ghost",
		color = (LOOKS[kind] or LOOKS.Monster).skin,
		pieces = {},
		walk = math.random() * 6,
		lunge = 0,
		flash = 0,
		connections = {},
	}
	local tint = VARIANT_TINT[variant]
	for _, spec in ipairs(bodyParts(kind, variant)) do
		local p = Instance.new("Part")
		p.Name, p.Shape, p.Size = spec[1], spec[2], spec[3] * scale
		p.Color = spec[1] == "Body" and tint or spec[5]
		p.Transparency = spec[6] or 0
		p.Material = spec[1]:sub(1, 3) == "Eye" and Enum.Material.Neon or Enum.Material.SmoothPlastic
		p.Anchored = true
		p.CanCollide, p.CanTouch, p.CanQuery = false, false, false
		p.CastShadow = spec[1] == "Body"
		p.CFrame = part.CFrame
		p.Parent = model
		table.insert(visual.pieces, { part = p, offset = spec[4] * scale, name = spec[1], color = p.Color })
	end
	model.Parent = folder
	local maxHp = part:GetAttribute("AIC_MaxHP") or 1
	local board, setBar = healthBar(visual.pieces[1].part, scale, variant == "Boss")
	table.insert(
		visual.connections,
		part:GetAttributeChangedSignal("AIC_HP"):Connect(function()
			local hp = part:GetAttribute("AIC_HP") or 0
			board.Enabled = true
			setBar(hp / maxHp)
			visual.flash = 0.12
			sparks(part.Position, Color3.new(1, 1, 1), 8)
			UITheme.playAt("Press", part.Position)
		end)
	)
	table.insert(
		visual.connections,
		part:GetAttributeChangedSignal("AIC_Hit"):Connect(function()
			visual.lunge = 0.3
		end)
	)
	enemies[part] = visual
	sparks(part.Position, visual.color, 14)
end

local function removeEnemy(part)
	local visual = enemies[part]
	if not visual then
		return
	end
	enemies[part] = nil
	for _, connection in ipairs(visual.connections) do
		connection:Disconnect()
	end
	if (part:GetAttribute("AIC_HP") or 1) <= 0 then -- éliminé (et non jeu relancé)
		sparks(visual.cframe.Position, visual.color, 30 * visual.scale)
		UITheme.playAt("Collect", visual.cframe.Position)
	end
	visual.model:Destroy()
end

-- les attributs arrivent avec la pièce, mais après l'ajout du tag côté réseau
track("AIC_Enemy", function(part)
	task.defer(addEnemy, part)
end, removeEnemy)

local function updateEnemies(dt, t, eye)
	for part, visual in pairs(enemies) do
		local target = part.CFrame
		local before = visual.cframe.Position
		-- loin ou téléporté : pas de lissage
		local far = (target.Position - before).Magnitude > 25
		visual.cframe = far and target or visual.cframe:Lerp(target, 1 - math.exp(-9 * dt))
		if (visual.cframe.Position - eye).Magnitude > VIEW then
			continue
		end
		local speed = (visual.cframe.Position - before).Magnitude / math.max(dt, 1e-3)
		visual.walk += math.min(speed, 16) * dt * 0.9 / visual.scale
		visual.lunge = math.max(0, visual.lunge - dt)
		visual.flash = math.max(0, visual.flash - dt)
		local swing = math.sin(visual.walk) * math.min(speed / 6, 1)
		local hover = visual.ghost and math.sin(t * 2 + visual.walk) * 0.5 + 0.4 or math.abs(swing) * 0.25
		local lean = visual.lunge > 0 and -0.5 or 0
		local base = visual.cframe * CFrame.new(0, hover * visual.scale, 0) * CFrame.Angles(lean, 0, swing * 0.08)
		for _, piece in ipairs(visual.pieces) do
			local side = piece.name:sub(-1) == "L" and 1 or -1
			local cf = base * CFrame.new(piece.offset)
			if piece.name:sub(1, 3) == "Leg" then
				cf *= CFrame.Angles(swing * 0.7 * side, 0, 0)
			elseif piece.name:sub(1, 3) == "Arm" then
				cf *= CFrame.Angles(swing * 0.25 * side + (visual.lunge > 0 and 0.6 or 0), 0, 0)
			end
			piece.part.CFrame = cf
			piece.part.Color = visual.flash > 0 and Color3.new(1, 1, 1) or piece.color
		end
	end
end

-- ------------------------------------------------------------------ boutique

local pads = {} -- [dalle] = { label, color }

local function owned()
	local set = {}
	for n in (player:GetAttribute(Attr.Owned) or ""):gmatch("%d+") do
		set[tonumber(n)] = true
	end
	return set
end

local function refreshShop()
	local mine, money = owned(), player:GetAttribute(Attr.Money) or 0
	for pad, entry in pairs(pads) do
		local price = pad:GetAttribute("AIC_Price") or 0
		local bought = mine[pad:GetAttribute("AIC_Index")] == true
		local text = pad:GetAttribute("AIC_Text") or ""
		entry.label.Text = bought and (text .. "\nacheté") or ("%s\n💰 %d"):format(text, price)
		if pad:GetAttribute("AIC_Kind") == "Egg" then -- les chances se voient avant d'ouvrir
			entry.label.Text ..= "\n" .. PetRules.odds(pad:GetAttribute("AIC_Value"))
		end
		entry.label.TextColor3 = bought and UITheme.Colors.muted
			or money >= price and UITheme.Colors.ok
			or UITheme.Colors.text
		pad.Transparency = bought and 0.8 or money >= price and 0 or 0.45
	end
	-- machines et monument : silhouette tant qu'ils ne sont pas achetés
	for pad in pairs(pads) do
		local container = pad.Parent
		if container and not pads[pad].pieces then
			pads[pad].pieces = {}
			for _, inst in ipairs(container:GetChildren()) do
				if inst:GetAttribute("AIC_PadIndex") == pad:GetAttribute("AIC_Index") then
					table.insert(pads[pad].pieces, inst)
				end
			end
		end
		for _, piece in ipairs(pads[pad].pieces or {}) do
			piece.Transparency = mine[pad:GetAttribute("AIC_Index")] and 0 or 0.85
		end
	end
end

track("AIC_Pad", function(pad)
	task.wait() -- le reste du jeu arrive avec la dalle
	if not pad:IsA("BasePart") or not pad:IsDescendantOf(workspace) then
		return
	end
	local board = Instance.new("BillboardGui")
	board.Size = pad:GetAttribute("AIC_Kind") == "Egg" and UDim2.fromOffset(230, 74) or UDim2.fromOffset(150, 50)
	board.StudsOffsetWorldSpace = Vector3.new(0, 5, 0)
	board.MaxDistance = 70
	board.Adornee = pad
	board.Parent = folder
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.TextSize = 18
	text.TextWrapped = true
	UITheme.gameText(text)
	text.Parent = board
	pads[pad] = { label = text, board = board }
	refreshShop()
end, function(pad)
	if pads[pad] then
		pads[pad].board:Destroy()
		pads[pad] = nil
	end
end)

local lastOwned = owned()
player:GetAttributeChangedSignal(Attr.Money):Connect(refreshShop)
player:GetAttributeChangedSignal(Attr.Owned):Connect(function()
	local mine = owned()
	for pad, entry in pairs(pads) do
		local index = pad:GetAttribute("AIC_Index")
		-- le même numéro existe dans le jeu des voisins : seule la dalle toute proche fête l'achat
		local near = (pad.Position - workspace.CurrentCamera.CFrame.Position).Magnitude < 60
		if mine[index] and not lastOwned[index] and near then
			UITheme.play("Success", 1.1)
			sparks(pad.Position + Vector3.new(0, 2, 0), UITheme.Colors.ok, 34)
			for _, piece in ipairs(entry.pieces or {}) do
				local size = piece.Size
				piece.Size = size * 0.3
				TweenService:Create(piece, TweenInfo.new(0.6, Enum.EasingStyle.Back), { Size = size }):Play()
			end
		end
	end
	lastOwned = mine
	refreshShop()
end)

-- ------------------------------------------------------------------ boucle

RunService.RenderStepped:Connect(function(dt)
	local t = workspace:GetServerTimeNow()
	local eye = workspace.CurrentCamera.CFrame.Position
	updateMoving(t, eye)
	updateLava(t)
	updateEnemies(dt, t, eye)
end)
