--!nonstrict
--[[
	AI_CORE_GameFX — guidage et retours du jeu généré, 100 % LOCAUX (rien n'est répliqué ni décidé ici).

	Skills appliqués : roblox-world-level-design (guider sans texte), roblox-game-ux (l'objectif
	suivant toujours visible), roblox-animation-audio-feedback (chaque action a un retour clair).

	  - Trait lumineux de la tête du joueur vers le prochain objectif : l'objet le plus proche pas
	    encore ramassé, puis l'arrivée quand il y en a assez (Config.GuideBeamEnabled).
	  - Objets à ramasser qui flottent (copie visuelle locale ; la vraie pièce, touchée par le
	    serveur, ne bouge pas).
	  - Éclat + son au ramassage, au point de contrôle, flash rouge + son à la mort, confettis à la
	    victoire. Les sons de résultat suivent des attributs posés par le SERVEUR (résultat confirmé).
	  - À l'entrée dans un jeu, la caméra se place derrière le joueur, face au parcours.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Config = require(Shared:WaitForChild("Config"))
local UITheme = require(Shared:WaitForChild("UITheme"))
local GameFeel = require(Shared:WaitForChild("GameFeel"))

local Attr = Constants.PlayerAttr
local Tags = Constants.Tags
local player = Players.LocalPlayer

local FX_ON = Config.GameFXEnabled ~= false
local GUIDE_ON = Config.GuideBeamEnabled ~= false
if not FX_ON and not GUIDE_ON then
	return
end

local SEARCH_RADIUS = 260 -- au-delà, la cible appartient sûrement au jeu d'une autre base

-- ------------------------------------------------------------------ utilitaires

local function rootPart()
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart")
end

local function inGame()
	return type(player:GetAttribute(Attr.Objective)) == "string"
end

local function takenSet()
	local set = {}
	local raw = player:GetAttribute(Attr.Taken)
	if type(raw) == "string" then
		for n in raw:gmatch("%d+") do
			set[tonumber(n)] = true
		end
	end
	return set
end

local function nearest(tag, accept)
	local root = rootPart()
	if not root then
		return nil
	end
	local best, bestDist = nil, SEARCH_RADIUS
	for _, part in ipairs(CollectionService:GetTagged(tag)) do
		if part:IsA("BasePart") and part:IsDescendantOf(workspace) and (not accept or accept(part)) then
			local d = (part.Position - root.Position).Magnitude
			if d < bestDist then
				best, bestDist = part, d
			end
		end
	end
	return best
end

-- éclat de particules ponctuel (aucun asset requis)
local function burst(position, color, count, speed)
	if not FX_ON then
		return
	end
	local anchor = Instance.new("Attachment")
	anchor.WorldPosition = position
	anchor.Parent = workspace.Terrain
	local p = Instance.new("ParticleEmitter")
	p.Color = typeof(color) == "ColorSequence" and color or ColorSequence.new(color)
	p.LightEmission = 1
	p.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
	p.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
	p.Lifetime = NumberRange.new(0.35, 0.7)
	p.Speed = NumberRange.new(speed or 10, (speed or 10) * 1.6)
	p.SpreadAngle = Vector2.new(180, 180)
	p.Drag = 4
	p.Rate = 0
	p.Parent = anchor
	p:Emit(count or 16)
	task.delay(1.2, function()
		anchor:Destroy()
	end)
end

local visuals = {} -- [pièce réelle] = copie visuelle locale
local visualFolder = Instance.new("Folder")
visualFolder.Name = "AI_CORE_LocalFX"
visualFolder.Parent = workspace.CurrentCamera -- rendu local uniquement

-- anneau de lumière au sol qui s'élargit et s'efface
local function ring(position, color, radius, duration)
	if not FX_ON then
		return
	end
	local part = Instance.new("Part")
	part.Name = "AIC_FXRing"
	part.Shape = Enum.PartType.Cylinder
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Transparency = 0.2
	part.Size = Vector3.new(0.15, 1, 1)
	part.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
	part.Parent = workspace.CurrentCamera
	local d = radius * 2
	local tween = TweenService:Create(
		part,
		TweenInfo.new(duration or 0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.new(0.15, d, d), Transparency = 1 }
	)
	tween.Completed:Once(function()
		part:Destroy()
	end)
	tween:Play()
end

-- petit coup de focale (impact, victoire)
local function fovPunch(amount, duration)
	local cam = workspace.CurrentCamera
	if not FX_ON or not cam then
		return
	end
	local base = cam:GetAttribute("AIC_BaseFov") or cam.FieldOfView
	cam:SetAttribute("AIC_BaseFov", base)
	cam.FieldOfView = base + amount
	TweenService:Create(cam, TweenInfo.new(duration or 0.4, Enum.EasingStyle.Quad), { FieldOfView = base }):Play()
end

-- ------------------------------------------------------------------ balise d'arrivée et dangers

-- Colonne de lumière au-dessus de l'arrivée (visible de loin) et braises sur les zones de danger.
-- Copies locales : rien n'est ajouté aux pièces du serveur.
local decor = {} -- [pièce réelle] = Instance locale

local function addGoalBeacon(goal)
	if not FX_ON or decor[goal] or not goal:IsA("BasePart") then
		return
	end
	local beacon = Instance.new("Part")
	beacon.Name = "AIC_GoalBeacon"
	beacon.Shape = Enum.PartType.Cylinder
	beacon.Material = Enum.Material.Neon
	beacon.Color = goal.Color
	beacon.Transparency = 0.75
	beacon.Anchored = true
	beacon.CanCollide = false
	beacon.CanTouch = false
	beacon.CanQuery = false
	beacon.CastShadow = false
	local h = 60
	beacon.Size = Vector3.new(h, 2.2, 2.2)
	beacon.CFrame = CFrame.new(goal.Position + Vector3.new(0, h / 2 + goal.Size.Y / 2, 0))
		* CFrame.Angles(0, 0, math.rad(90))
	beacon:SetAttribute("AIC_BaseY", beacon.Position.Y)
	local sparkle = Instance.new("ParticleEmitter")
	sparkle.Color = ColorSequence.new(goal.Color, Color3.new(1, 1, 1))
	sparkle.LightEmission = 1
	sparkle.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) })
	sparkle.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	sparkle.Lifetime = NumberRange.new(1.2, 2)
	sparkle.Speed = NumberRange.new(4, 8)
	sparkle.EmissionDirection = Enum.NormalId.Right -- axe du cylindre = vertical
	sparkle.SpreadAngle = Vector2.new(15, 15)
	sparkle.Rate = 10
	sparkle.Parent = beacon
	beacon.Parent = visualFolder
	decor[goal] = beacon
end

local function addHazardEmbers(hazard)
	-- obstacles mobiles : les braises resteraient sur place
	if not FX_ON or decor[hazard] or not hazard:IsA("BasePart") or hazard:GetAttribute("AIC_Mover") then
		return
	end
	local area = hazard.Size.X * hazard.Size.Z
	local embers = Instance.new("ParticleEmitter")
	embers.Name = "AIC_HazardEmbers"
	embers.Color = ColorSequence.new(UITheme.Colors.danger, UITheme.Colors.warn)
	embers.LightEmission = 0.9
	embers.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 0) })
	embers.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	embers.Lifetime = NumberRange.new(0.6, 1.2)
	embers.Speed = NumberRange.new(2, 5)
	embers.SpreadAngle = Vector2.new(20, 20)
	embers.EmissionDirection = Enum.NormalId.Top
	embers.Rate = math.clamp(area / 6, 3, 18) -- peu de particules : le mobile reste fluide
	-- l'émetteur est sur une copie invisible locale (le serveur ne voit rien)
	local holder = Instance.new("Part")
	holder.Name = "AIC_HazardFX"
	holder.Transparency = 1
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanTouch = false
	holder.CanQuery = false
	holder.Size = Vector3.new(hazard.Size.X, 0.2, hazard.Size.Z)
	holder.CFrame = hazard.CFrame * CFrame.new(0, hazard.Size.Y / 2, 0)
	embers.Parent = holder
	holder.Parent = visualFolder
	decor[hazard] = holder
end

local function removeDecor(part)
	local d = decor[part]
	if d then
		d:Destroy()
		decor[part] = nil
	end
end

-- ------------------------------------------------------------------ objets qui flottent

local function addVisual(part)
	if not FX_ON or visuals[part] or not part:IsA("BasePart") then
		return
	end
	local v = part:Clone()
	for _, child in ipairs(v:GetChildren()) do
		if not child:IsA("Light") then
			child:Destroy()
		end
	end
	for _, tag in ipairs(CollectionService:GetTags(v)) do
		CollectionService:RemoveTag(v, tag)
	end
	v.Name = "Visual"
	v.Anchored = true
	v.CanCollide = false
	v.CanTouch = false
	v.CanQuery = false
	v.Parent = visualFolder
	visuals[part] = v
	part.LocalTransparencyModifier = 1 -- la vraie pièce reste en place (contact serveur), on voit la copie
end

local function removeVisual(part)
	local v = visuals[part]
	if v then
		v:Destroy()
		visuals[part] = nil
	end
end

for _, tag in ipairs({ Tags.Collectible, Tags.Bonus, Tags.PowerUp }) do
	for _, part in ipairs(CollectionService:GetTagged(tag)) do
		addVisual(part)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(function(part)
		task.defer(addVisual, part)
	end)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(removeVisual)
end

for tag, add in pairs({ [Tags.Goal] = addGoalBeacon, [Tags.Hazard] = addHazardEmbers }) do
	for _, part in ipairs(CollectionService:GetTagged(tag)) do
		add(part)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(function(part)
		task.defer(add, part)
	end)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(removeDecor)
end

-- ------------------------------------------------------------------ trait de guidage

local beam, targetAttachment, sourceAttachment = nil, nil, nil

local function ensureBeam()
	local root = rootPart()
	if not root then
		return nil
	end
	if not sourceAttachment or sourceAttachment.Parent ~= root then
		if sourceAttachment then
			sourceAttachment:Destroy()
		end
		sourceAttachment = Instance.new("Attachment")
		sourceAttachment.Name = "AIC_GuideFrom"
		sourceAttachment.Position = Vector3.new(0, 1.5, 0)
		sourceAttachment.Parent = root
	end
	if not targetAttachment then
		targetAttachment = Instance.new("Attachment")
		targetAttachment.Name = "AIC_GuideTo"
		targetAttachment.Parent = workspace.Terrain
	end
	if not beam then
		beam = Instance.new("Beam")
		beam.Name = "AIC_Guide"
		beam.FaceCamera = true
		beam.LightEmission = 1
		beam.Segments = 16
		beam.Width0, beam.Width1 = 0.35, 0.12
		beam.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.85),
			NumberSequenceKeypoint.new(0.15, 0.35),
			NumberSequenceKeypoint.new(1, 0.1),
		})
		beam.Parent = workspace.Terrain
	end
	beam.Attachment0 = sourceAttachment
	beam.Attachment1 = targetAttachment
	return beam
end

-- la pièce fait-elle partie du jeu en cours (et non de celui d'une base voisine) ?
local function mine(part)
	local id = player:GetAttribute(Attr.Game)
	return type(id) ~= "string" or part:FindFirstAncestor(id) ~= nil
end

-- simulateur : la dalle la moins chère encore à acheter si on peut la payer, sinon une pièce
local function shopTarget(money)
	local owned = {}
	for n in (player:GetAttribute(Attr.Owned) or ""):gmatch("%d+") do
		owned[tonumber(n)] = true
	end
	local best = nil
	for _, pad in ipairs(CollectionService:GetTagged("AIC_Pad")) do
		local price = pad:GetAttribute("AIC_Price")
		-- un œuf s'achète sans fin : le guide ne le montre que pour le premier animal
		local done = owned[pad:GetAttribute("AIC_Index")]
			or (pad:GetAttribute("AIC_Kind") == "Egg" and (player:GetAttribute(Attr.Pets) or "") ~= "")
		if mine(pad) and not done and price <= money then
			if not best or price < best:GetAttribute("AIC_Price") then
				best = pad
			end
		end
	end
	if best then
		return best
	end
	local taken = takenSet()
	return nearest(Tags.Collectible, function(part)
		return mine(part) and not taken[part:GetAttribute("AIC_Index")]
	end)
end

local function currentTarget()
	local wanted = player:GetAttribute(Attr.Target) -- choisi par le genre (maison à livrer, parcelle mûre)
	if typeof(wanted) == "Vector3" then
		return { Position = wanted, Color = UITheme.Colors.accent2 }
	end
	local required = player:GetAttribute(Attr.Required) or 0
	local collected = player:GetAttribute(Attr.Collected) or 0
	if collected < required then
		local taken = takenSet()
		local item = nearest(Tags.Collectible, function(part)
			return mine(part) and not taken[part:GetAttribute("AIC_Index")] and part.Transparency < 1
		end)
		if item then
			return item
		end
	end
	local goal = nearest(Tags.Goal, mine)
	local money = player:GetAttribute(Attr.Money)
	if not goal and type(money) == "number" then
		return shopTarget(money)
	end
	-- course, longs parcours : le prochain point de contrôle, plutôt que l'arrivée derrière les murs
	local reached = player:GetAttribute(Attr.Checkpoint) or 0
	local nextPoint = nil
	for _, part in ipairs(CollectionService:GetTagged(Tags.Checkpoint)) do
		local order = part:GetAttribute("AIC_Order")
		if order and order > reached and mine(part) then
			if not nextPoint or order < nextPoint:GetAttribute("AIC_Order") then
				nextPoint = part
			end
		end
	end
	return nextPoint or goal
end

local guideTimer = 0
local function updateGuide(dt)
	guideTimer += dt
	if guideTimer < 0.2 then
		return
	end
	guideTimer = 0
	local show = GUIDE_ON and inGame() and player:GetAttribute(Attr.Won) ~= true
	local target = show and currentTarget() or nil
	local root = rootPart()
	if target and root and (target.Position - root.Position).Magnitude > 5 then
		local b = ensureBeam()
		if b then
			targetAttachment.WorldPosition = target.Position + Vector3.new(0, 1, 0)
			b.Color = ColorSequence.new(UITheme.Colors.accent, target.Color)
			b.Enabled = true
		end
	elseif beam then
		beam.Enabled = false
	end
end

-- ------------------------------------------------------------------ boucle d'animation

RunService.RenderStepped:Connect(function(dt)
	updateGuide(dt)
	if not FX_ON then
		return
	end
	local root = rootPart()
	local t = os.clock()
	for part, d in pairs(decor) do
		if not part.Parent then
			removeDecor(part)
		elseif d.Name == "AIC_GoalBeacon" then
			d.Transparency = 0.7 + math.sin(t * 2.5) * 0.08
		end
	end
	for part, v in pairs(visuals) do
		if not part.Parent then
			removeVisual(part)
		else
			local hidden = part.Transparency >= 1
			local near = root and (part.Position - root.Position).Magnitude < 150
			v.Transparency = hidden and 1 or part.Transparency
			if near and not hidden then
				local phase = (part:GetAttribute("AIC_Index") or 0) * 0.7
				local bob = math.sin(t * 2.2 + phase) * 0.4
				local pulse = 1 + math.sin(t * 4 + phase) * 0.06
				v.Size = part.Size * pulse
				v.CFrame = part.CFrame * CFrame.new(0, bob, 0) * CFrame.Angles(0, t * 1.5, 0)
			else
				v.CFrame = part.CFrame
			end
		end
	end
end)

-- ------------------------------------------------------------------ retours sur les événements serveur

local flashGui = Instance.new("ScreenGui")
flashGui.Name = "AI_CORE_Flash"
flashGui.IgnoreGuiInset = true
flashGui.ResetOnSpawn = false
flashGui.DisplayOrder = 30
flashGui.Parent = player:WaitForChild("PlayerGui")
local flash = Instance.new("Frame")
flash.Size = UDim2.fromScale(1, 1)
flash.BackgroundColor3 = UITheme.Colors.danger
flash.BackgroundTransparency = 1
flash.BorderSizePixel = 0
flash.Parent = flashGui

local function screenFlash(color)
	if not FX_ON then
		return
	end
	flash.BackgroundColor3 = color
	flash.BackgroundTransparency = 0.55
	TweenService:Create(flash, TweenInfo.new(0.45, Enum.EasingStyle.Quad), { BackgroundTransparency = 1 }):Play()
end

-- la copie de l'objet ramassé file vers le joueur
local function flyToPlayer(part)
	local root = rootPart()
	local visual = visuals[part]
	if not FX_ON or not root or not visual then
		return
	end
	local ghost = visual:Clone()
	ghost.Name = "AIC_Fly"
	ghost.Transparency = 0
	ghost.Parent = workspace.CurrentCamera
	local tween = TweenService:Create(
		ghost,
		TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.In),
		{ Position = root.Position, Size = ghost.Size * 0.2, Transparency = 0.4 }
	)
	tween.Completed:Once(function()
		ghost:Destroy()
	end)
	tween:Play()
end

local streak, lastPickup = 0, -math.huge
local lastTaken = takenSet()
player:GetAttributeChangedSignal(Attr.Taken):Connect(function()
	local now = takenSet()
	local root = rootPart()
	for index in pairs(now) do
		if not lastTaken[index] and root then
			local part = nearest(Tags.Collectible, function(p)
				return p:GetAttribute("AIC_Index") == index
			end)
			if part then
				flyToPlayer(part)
				burst(part.Position, part.Color, 18, 12)
				ring(part.Position - Vector3.new(0, part.Size.Y / 2, 0), part.Color, 3.5, 0.35)
			end
			local t = os.clock()
			streak = if t - lastPickup <= GameFeel.ComboWindowSeconds then streak + 1 else 1
			lastPickup = t
			UITheme.play("Collect", GameFeel.comboPitch(streak))
		end
	end
	lastTaken = now
end)

-- « +20 » qui s'envole au-dessus du joueur à chaque gain de score
local lastScore = player:GetAttribute(Attr.Score) or 0
player:GetAttributeChangedSignal(Attr.Score):Connect(function()
	local score = player:GetAttribute(Attr.Score) or 0
	local gain, root = score - lastScore, rootPart()
	lastScore = score
	if gain <= 0 or not root or not FX_ON then
		return
	end
	local combo = player:GetAttribute(Attr.Combo) or 1
	local anchor = Instance.new("Attachment")
	anchor.WorldPosition = root.Position + Vector3.new(math.random(-15, 15) / 10, 3, 0)
	anchor.Parent = workspace.Terrain
	local board = Instance.new("BillboardGui")
	board.Size = UDim2.fromOffset(120, 44)
	board.AlwaysOnTop = true
	board.Adornee = anchor
	board.Parent = anchor
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.Text = "+" .. gain
	text.TextSize = 22 + math.min(gain, 50) * 0.3
	text.TextColor3 = combo > 1 and UITheme.Colors.accent2 or UITheme.Colors.text
	local stroke = UITheme.gameText(text):FindFirstChildOfClass("UIStroke")
	text.Parent = board
	local info = TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(anchor, info, { WorldPosition = anchor.WorldPosition + Vector3.new(0, 3.5, 0) }):Play()
	TweenService:Create(text, info, { TextTransparency = 1 }):Play()
	TweenService:Create(stroke, info, { Transparency = 1 }):Play()
	task.delay(0.9, function()
		anchor:Destroy()
	end)
end)

-- étoile bonus ou pouvoir ramassé : éclat à l'endroit de l'objet
local function watchPickup(attribute, tag, sound, pitch)
	local previous = player:GetAttribute(attribute) or ""
	player:GetAttributeChangedSignal(attribute):Connect(function()
		local value = player:GetAttribute(attribute) or ""
		local had = {}
		for n in previous:gmatch("%d+") do
			had[n] = true
		end
		previous = value
		for n in value:gmatch("%d+") do
			local part = not had[n]
				and nearest(tag, function(p)
					return p:GetAttribute("AIC_Index") == tonumber(n)
				end)
			if part then
				flyToPlayer(part)
				burst(part.Position, part.Color, 34, 16)
				ring(part.Position, part.Color, 7, 0.5)
				UITheme.play(sound, pitch)
			end
		end
	end)
end
watchPickup(Attr.Bonus, Tags.Bonus, "Success", 1.15)
watchPickup(Attr.PowersTaken, Tags.PowerUp, "Success", 0.9)

local lastCheckpoint = player:GetAttribute(Attr.Checkpoint) or 0
player:GetAttributeChangedSignal(Attr.Checkpoint):Connect(function()
	local order = player:GetAttribute(Attr.Checkpoint) or 0
	if order > lastCheckpoint then
		local pad = nearest(Tags.Checkpoint, function(p)
			return p:GetAttribute("AIC_Order") == order
		end)
		if pad then
			burst(pad.Position + Vector3.new(0, 1, 0), pad.Color, 28, 14)
			ring(pad.Position + Vector3.new(0, pad.Size.Y / 2 + 0.1, 0), pad.Color, 9, 0.6)
		end
		screenFlash(UITheme.Colors.accent)
		UITheme.play("Checkpoint")
	end
	lastCheckpoint = order
end)

player:GetAttributeChangedSignal(Attr.Won):Connect(function()
	local root = rootPart()
	if player:GetAttribute(Attr.Won) == true and root then
		local confetti = ColorSequence.new({
			ColorSequenceKeypoint.new(0, UITheme.Colors.accent),
			ColorSequenceKeypoint.new(0.5, UITheme.Colors.accent2),
			ColorSequenceKeypoint.new(1, UITheme.Colors.warn),
		})
		burst(root.Position + Vector3.new(0, 3, 0), confetti, 60, 22)
		ring(root.Position - Vector3.new(0, 2.8, 0), UITheme.Colors.accent, 14, 0.8)
		task.delay(0.15, ring, root.Position - Vector3.new(0, 2.8, 0), UITheme.Colors.accent2, 9, 0.7)
		task.delay(0.3, burst, root.Position + Vector3.new(0, 6, 0), confetti, 40, 18)
		fovPunch(8, 0.6)
		local goal = nearest(Tags.Goal)
		local beacon = goal and decor[goal]
		if beacon then -- la balise s'élargit puis reprend sa taille
			local size = beacon.Size
			beacon.Size = Vector3.new(size.X, size.Y * 3, size.Z * 3)
			TweenService:Create(beacon, TweenInfo.new(0.9, Enum.EasingStyle.Quad), { Size = size }):Play()
		end
	end
end)

-- mort pendant une partie : son + flash rouge
local function watchCharacter(character)
	-- réapparition pendant une partie : son + scintillement
	task.delay(0.3, function()
		local root = character:FindFirstChild("HumanoidRootPart")
		if root and inGame() and player:GetAttribute(Attr.Won) ~= true then
			UITheme.play("Respawn")
			burst(root.Position, ColorSequence.new(UITheme.Colors.accent2, Color3.new(1, 1, 1)), 22, 6)
			ring(root.Position - Vector3.new(0, 2.8, 0), UITheme.Colors.accent2, 5, 0.5)
		end
	end)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid then
		return
	end
	humanoid.Died:Connect(function()
		if inGame() then
			screenFlash(UITheme.Colors.danger)
			UITheme.play("Hurt")
			fovPunch(-6, 0.35)
			local root = character:FindFirstChild("HumanoidRootPart")
			if root then
				burst(root.Position, UITheme.Colors.danger, 24, 14)
			end
		end
	end)
end
if player.Character then
	task.spawn(watchCharacter, player.Character)
end
player.CharacterAdded:Connect(watchCharacter)

-- ------------------------------------------------------------------ caméra à l'entrée dans un jeu

local wasInGame = inGame()
player:GetAttributeChangedSignal(Attr.Objective):Connect(function()
	local now = inGame()
	if now and not wasInGame then
		task.delay(0.35, function() -- laisse le serveur téléporter le personnage sur le départ
			local root = rootPart()
			UITheme.play("GameStart")
			if root then
				ring(root.Position - Vector3.new(0, 2.8, 0), UITheme.Colors.accent, 10, 0.7)
				burst(root.Position, UITheme.Colors.accent, 26, 10)
			end
			screenFlash(UITheme.Colors.accent)
			local camera = workspace.CurrentCamera
			if root and camera and camera.CameraType == Enum.CameraType.Custom then
				local look = root.CFrame.LookVector
				local eye = root.Position - look * 14 + Vector3.new(0, 7, 0)
				camera.CFrame = CFrame.lookAt(eye, root.Position + look * 12)
			end
		end)
	end
	wasInGame = now
end)
