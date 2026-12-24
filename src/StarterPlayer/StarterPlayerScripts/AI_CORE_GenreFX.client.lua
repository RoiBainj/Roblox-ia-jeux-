--!nonstrict
--[[
	AI_CORE_GenreFX — dessin propre aux genres de Runtime/Modes (rien n'est décidé ici) :
	tirs (tourelles, blaster), météores et foudre, eau qui monte, pluie acide, potager, animaux qui
	suivent leur maître, créature des chambres.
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
local Neon = Enum.Material.Neon

local VIEW = 240

local folder = Instance.new("Folder")
folder.Name = "AI_CORE_GenreFX"
folder.Parent = workspace.CurrentCamera -- rendu local uniquement

local function make(name, size, color, material, shape, parent)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Shape = shape or Enum.PartType.Block
	p.Anchored = true
	p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = false, false, false, false
	p.Parent = parent or folder
	return p
end

local function near(position)
	return (position - workspace.CurrentCamera.CFrame.Position).Magnitude < VIEW
end

-- disparaît en s'étirant (éclair, impact)
local function fade(part, seconds, goal)
	goal = goal or {}
	goal.Transparency = 1
	TweenService:Create(part, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goal):Play()
	task.delay(seconds, part.Destroy, part)
end

local function track(tag, add, remove)
	for _, inst in ipairs(CollectionService:GetTagged(tag)) do
		task.spawn(add, inst)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(add)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(remove)
end

-- jeu auquel joue le joueur
local cachedGame = nil
local function currentGame()
	local id = player:GetAttribute(Attr.Game)
	if type(id) ~= "string" then
		cachedGame = nil
	elseif not cachedGame or cachedGame.Name ~= id or not cachedGame:IsDescendantOf(workspace) then
		cachedGame = workspace:FindFirstChild(id, true)
	end
	return cachedGame
end

-- ------------------------------------------------------------------ caméra au départ

-- la caméra se place derrière le personnage, donc face au jeu, quand il y entre
player:GetAttributeChangedSignal(Attr.Game):Connect(function()
	local id = player:GetAttribute(Attr.Game)
	if type(id) ~= "string" then
		return
	end
	local container
	for _ = 1, 20 do -- le personnage est posé sur le départ juste après l'attribut
		task.wait(0.1)
		container = currentGame()
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local spawn = container and container:FindFirstChildOfClass("SpawnLocation")
		if root and spawn and (root.Position - spawn.Position).Magnitude < 12 then
			if player:GetAttribute(Attr.Game) ~= id then
				return
			end
			local look = spawn.CFrame.LookVector
			local head = root.Position + Vector3.new(0, 1.5, 0)
			local distance = (workspace.CurrentCamera.CFrame.Position - head).Magnitude
			local back = head - look * math.clamp(distance, 0.5, 20) + Vector3.new(0, 4, 0)
			workspace.CurrentCamera.CFrame = CFrame.lookAt(back, head)
			return
		end
	end
end)

-- ------------------------------------------------------------------ tirs

local shooters = {}
track("AIC_Turret", function(part)
	if shooters[part] then
		return
	end
	shooters[part] = part:GetAttributeChangedSignal("AIC_Shot"):Connect(function()
		local to = part:GetAttribute("AIC_ShotAt")
		if typeof(to) ~= "Vector3" or not near(part.Position) then
			return
		end
		if part.Anchored then -- tourelle : se tourne vers sa cible
			part.CFrame = CFrame.lookAt(part.Position, Vector3.new(to.X, part.Position.Y, to.Z))
		end
		local from = part.Position
		local color = part.Anchored and part.Color or rgb(90, 230, 255)
		local beam = make("Shot", Vector3.new(0.35, 0.35, (to - from).Magnitude), color, Neon)
		beam.CFrame = CFrame.lookAt(from, to) * CFrame.new(0, 0, -beam.Size.Z / 2)
		fade(beam, 0.16, { Size = Vector3.new(0.05, 0.05, beam.Size.Z) })
		local flash = make("Impact", Vector3.one, color, Neon, Enum.PartType.Ball)
		flash.Position = to
		fade(flash, 0.2, { Size = Vector3.one * 3 })
		UITheme.playAt("Press", from)
	end)
end, function(part)
	if shooters[part] then
		shooters[part]:Disconnect()
		shooters[part] = nil
	end
end)

-- ------------------------------------------------------------------ météores et foudre

local strikes = {} -- [cercle au sol] = météore ou false (foudre)
track("AIC_Strike", function(part)
	task.defer(function() -- attributs reçus juste après la pièce
		if not part:IsDescendantOf(workspace) then
			return
		end
		local rock = false
		if part:GetAttribute("AIC_Kind") == "Meteor" then
			rock = make("Meteor", Vector3.one * 6, rgb(110, 60, 45), Enum.Material.CrackedLava, Enum.PartType.Ball)
			rock.Position = part.Position + Vector3.new(0, 300, 0)
			local fire = Instance.new("Fire")
			fire.Size, fire.Heat = 12, 20
			fire.Parent = rock
		end
		strikes[part] = rock
	end)
end, function(part)
	local rock = strikes[part]
	strikes[part] = nil
	if rock == nil then
		return
	end
	if rock then
		rock:Destroy()
	end
	if workspace:GetServerTimeNow() < (part:GetAttribute("AIC_At") or math.huge) - 0.3 then
		return -- jeu relancé : pas d'impact
	end
	local at = part.Position
	if rock then
		local blast = make("Blast", Vector3.one * 4, rgb(255, 150, 50), Neon, Enum.PartType.Ball)
		blast.Position = at
		fade(blast, 0.35, { Size = Vector3.one * 15 })
	else
		local bolt = make("Bolt", Vector3.new(1.2, 90, 1.2), rgb(255, 245, 170), Neon)
		bolt.Position = at + Vector3.new(0, 45, 0)
		fade(bolt, 0.3, { Size = Vector3.new(0.1, 90, 0.1) })
	end
	UITheme.playAt("Press", at)
end)

local function updateStrikes(t)
	for part, rock in pairs(strikes) do
		local left = math.max(0, (part:GetAttribute("AIC_At") or t) - t)
		if rock then
			rock.Position = part.Position + Vector3.new(left * 35, left * 90, 0)
		end
		part.Transparency = 0.35 + 0.3 * math.abs(math.sin(t * 12))
	end
end

-- ------------------------------------------------------------------ inondation et pluie acide

local waters = {}
track("AIC_Flood", function(part)
	waters[part] = { size = part.Size }
end, function(part)
	waters[part] = nil
end)

local function updateWater(t)
	for part, entry in pairs(waters) do
		local at = part:GetAttribute("AIC_At")
		local height = at and Movers.flood(t - at) * (part:GetAttribute("AIC_Height") or 0) or 0
		if height <= 0 then
			if entry.shown then
				part.Transparency, entry.shown = 1, false
			end
			continue
		end
		if not entry.shown then
			entry.shown, entry.base = true, part.Position.Y - part.Size.Y / 2
		end
		part.Size = Vector3.new(entry.size.X, height, entry.size.Z)
		part.Position = Vector3.new(part.Position.X, entry.base + height / 2, part.Position.Z)
		part.Transparency = 0.35
	end
end

local rain = make("Rain", Vector3.new(90, 1, 90), rgb(140, 255, 90))
rain.Transparency = 1
local drops = Instance.new("ParticleEmitter")
drops.Color = ColorSequence.new(rgb(150, 255, 90))
drops.LightEmission = 0.6
drops.Size = NumberSequence.new(0.35)
drops.Squash = NumberSequence.new(3)
drops.Lifetime = NumberRange.new(0.9)
drops.Speed = NumberRange.new(60)
drops.EmissionDirection = Enum.NormalId.Bottom
drops.Rate = 260
drops.Enabled = false
drops.Parent = rain

local function updateRain(container)
	local on = container ~= nil and container:GetAttribute("AIC_Rain") == true
	drops.Enabled = on
	if on then
		rain.Position = workspace.CurrentCamera.CFrame.Position + Vector3.new(0, 38, 0)
	end
end

-- ------------------------------------------------------------------ potager

local CROPS = { -- couleur du fruit, taille à maturité
	{ rgb(255, 140, 50), 2 },
	{ rgb(240, 60, 80), 2.6 },
	{ rgb(255, 120, 30), 3.8 },
	{ rgb(255, 215, 70), 4.4 },
}
local plants = {} -- [numéro de parcelle] = { model, fruit, leaf, at, grow, size, base }

local function clearPlants()
	for _, plant in pairs(plants) do
		plant.model:Destroy()
	end
	table.clear(plants)
end

local function readPlots()
	local container = currentGame()
	local raw = player:GetAttribute(Attr.Plots)
	if type(raw) ~= "string" or not container then
		clearPlants()
		return
	end
	local seen = {}
	for index, at, grow, level in raw:gmatch("(%d+):([%d%.]+):([%d%.]+):(%d+)") do
		seen[index] = true
		at, grow, level = tonumber(at), tonumber(grow), tonumber(level)
		local old = plants[index]
		local plot = container:FindFirstChild("Plot_" .. index)
		if plot and (not old or old.at ~= at) then
			if old then
				UITheme.play("Collect")
				old.model:Destroy()
			end
			local crop = CROPS[level] or CROPS[1]
			local model = Instance.new("Model")
			model.Name = "Plant"
			local leaf = make("Leaf", Vector3.one, rgb(80, 180, 80), Enum.Material.Grass, nil, model)
			local fruit = make("Fruit", Vector3.one, crop[1], nil, Enum.PartType.Ball, model)
			fruit.Material = level >= 4 and Neon or Enum.Material.SmoothPlastic
			model.Parent = folder
			plants[index] = {
				model = model,
				fruit = fruit,
				leaf = leaf,
				at = at,
				grow = grow,
				size = crop[2],
				base = plot.Position + Vector3.new(0, plot.Size.Y / 2, 0),
			}
		end
	end
	for index, plant in pairs(plants) do
		if not seen[index] then
			plant.model:Destroy()
			plants[index] = nil
		end
	end
end
player:GetAttributeChangedSignal(Attr.Plots):Connect(readPlots)
player:GetAttributeChangedSignal(Attr.Game):Connect(readPlots)

local function updatePlants(t)
	for _, plant in pairs(plants) do
		local x = math.clamp((t - plant.at) / plant.grow, 0, 1)
		local ripe = x >= 1
		local size = plant.size * (0.15 + 0.85 * x)
		local bounce = ripe and math.abs(math.sin(t * 4)) * 0.6 or 0
		plant.fruit.Size = Vector3.one * size
		plant.fruit.Position = plant.base + Vector3.new(0, size / 2 + bounce, 0)
		plant.leaf.Size = Vector3.new(size * 0.35, size * 0.7, size * 0.35)
		plant.leaf.Position = plant.base + Vector3.new(0, size * 1.15 + bounce, 0)
	end
end

-- ------------------------------------------------------------------ animaux

local teams = {} -- [joueur] = { raw, pets = { { model, body, parts, cframe } } }

local function buildPet(id)
	local pet = PetRules.Pets[id]
	local model = Instance.new("Model")
	model.Name = "Pet_" .. id
	local parts = {}
	local function piece(name, size, offset, color, shape, material)
		table.insert(parts, { part = make(name, size, color, material, shape, model), offset = offset })
	end
	local dark = rgb(35, 30, 40)
	local second = id == "Panda" and dark or pet.color:Lerp(dark, 0.25)
	piece("Body", Vector3.new(1.8, 1.7, 2), CFrame.new(), pet.color)
	piece("Snout", Vector3.new(0.9, 0.6, 0.5), CFrame.new(0, -0.3, -1.15), pet.color:Lerp(Color3.new(1, 1, 1), 0.5))
	local ear = id == "Lapin" and 1.5 or 0.7
	for _, side in ipairs({ -1, 1 }) do
		piece("Eye", Vector3.new(0.3, 0.45, 0.2), CFrame.new(side * 0.45, 0.25, -1.02), dark)
		piece("Ear", Vector3.new(0.5, ear, 0.35), CFrame.new(side * 0.6, 0.8 + ear / 2, 0.1), second)
		piece("Foot", Vector3.new(0.55, 0.4, 1.5), CFrame.new(side * 0.55, -1, 0), second)
		if id == "Dragon" then
			local wing = CFrame.new(side * 1.5, 0.4, 0.3) * CFrame.Angles(0, 0, side * 0.5)
			piece("Wing", Vector3.new(1.6, 0.15, 1.2), wing, rgb(255, 120, 70))
		end
	end
	if id == "Licorne" then
		piece("Horn", Vector3.new(0.3, 1.2, 0.3), CFrame.new(0, 1.3, -0.6), rgb(255, 215, 90), nil, Neon)
	elseif id == "Tigre" then
		piece("Stripe", Vector3.new(1.85, 1.75, 0.3), CFrame.new(0, 0, 0.3), dark)
	end
	piece("Tail", Vector3.new(0.35, 0.35, 0.9), CFrame.new(0, 0.2, 1.3), second)
	model.Parent = folder
	return { model = model, parts = parts, cframe = nil }
end

local function updatePets(dt, t)
	for _, owner in ipairs(Players:GetPlayers()) do
		local raw = owner:GetAttribute(Attr.Pets) or ""
		local team = teams[owner]
		if not team then
			team = { raw = "", pets = {} }
			teams[owner] = team
		end
		if team.raw ~= raw then
			for _, pet in ipairs(team.pets) do
				pet.model:Destroy()
			end
			team.raw, team.pets = raw, {}
			for id in raw:gmatch("[^,]+") do
				if PetRules.Pets[id] then
					table.insert(team.pets, buildPet(id))
				end
			end
		end
		local root = owner.Character and owner.Character:FindFirstChild("HumanoidRootPart")
		if not root or #team.pets == 0 or not near(root.Position) then
			continue
		end
		for i, pet in ipairs(team.pets) do
			local column = (i - 1) % 3 - (math.min(#team.pets, 3) - 1) / 2
			local row = math.floor((i - 1) / 3)
			local hop = math.abs(math.sin(t * 6 + i)) * 0.8
			local goal = root.CFrame * CFrame.new(column * 3, -1.7 + hop, 4.5 + row * 3)
			local before = pet.cframe
			pet.cframe = before
					and (before.Position - goal.Position).Magnitude < 40
					and before:Lerp(goal, 1 - math.exp(-7 * dt))
				or goal
			for _, piece in ipairs(pet.parts) do
				piece.part.CFrame = pet.cframe * piece.offset
			end
		end
	end
end

Players.PlayerRemoving:Connect(function(owner)
	local team = teams[owner]
	teams[owner] = nil
	for _, pet in ipairs(team and team.pets or {}) do
		pet.model:Destroy()
	end
end)

-- ------------------------------------------------------------------ créature des chambres

local creature = nil

local function updateCreature(container, t)
	local at = container and container:GetAttribute("AIC_RushAt")
	if not at then
		if creature then
			creature:Destroy()
			creature = nil
		end
		return
	end
	local origin = container:GetAttribute("AIC_Origin") or Vector3.zero
	local span = container:GetAttribute("AIC_RoomsSpan") or 0
	local x = origin.X - span / 2 - 10 + (t - at) * Movers.RUSH_SPEED
	if not creature then
		creature = Instance.new("Model")
		creature.Name = "Creature"
		local body = make("Body", Vector3.one * 9, rgb(15, 10, 20), nil, Enum.PartType.Ball, creature)
		creature.PrimaryPart = body
		local smoke = Instance.new("Smoke")
		smoke.Color, smoke.Size, smoke.Opacity, smoke.RiseVelocity = rgb(20, 10, 25), 9, 0.6, 2
		smoke.Parent = body
		local light = Instance.new("PointLight")
		light.Color, light.Range, light.Brightness = rgb(255, 40, 40), 30, 3
		light.Parent = body
		for _, side in ipairs({ -1, 1 }) do
			local eye = make("Eye", Vector3.one * 1.8, rgb(255, 50, 50), Neon, Enum.PartType.Ball, creature)
			eye.CFrame = body.CFrame * CFrame.new(side * 1.8, 1, -4)
		end
		make("Mouth", Vector3.new(4.5, 1.2, 0.6), rgb(255, 235, 220), Neon, nil, creature).CFrame = body.CFrame
			* CFrame.new(0, -1.6, -4.2)
		creature.Parent = folder
		UITheme.playAt("Press", Vector3.new(x, origin.Y + 5, origin.Z))
	end
	local shake = Vector3.new(0, math.sin(t * 40) * 0.4, math.sin(t * 31) * 0.6)
	local position = Vector3.new(x, origin.Y + 6, origin.Z) + shake
	creature:PivotTo(CFrame.lookAt(position, position + Vector3.xAxis))
	-- la caméra tremble quand elle approche
	local distance = (position - workspace.CurrentCamera.CFrame.Position).Magnitude
	if distance < 45 and player:GetAttribute(Attr.Won) ~= true then
		local strength = (1 - distance / 45) * 0.02
		workspace.CurrentCamera.CFrame *= CFrame.Angles(math.sin(t * 47) * strength, math.sin(t * 39) * strength, 0)
	end
end

RunService:BindToRenderStep("AI_CORE_GenreFX", Enum.RenderPriority.Camera.Value + 1, function(dt)
	local t = workspace:GetServerTimeNow()
	local container = currentGame()
	updateStrikes(t)
	updateWater(t)
	updateRain(container)
	updatePlants(t)
	updatePets(dt, t)
	updateCreature(container, t)
end)
