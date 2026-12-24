--!nonstrict
--[[
	AI_CORE_Mirror — reflets de l'esplanade : le sol devient une pierre polie où la ville se reflète.

	Roblox n'offre pas de lancer de rayons : le reflet est une vraie copie symétrique de la ville,
	placée SOUS le sol, visible à travers une dalle translucide. Il suit donc la caméra, la lumière,
	la nuit, les pétales qui bougent et les personnages, comme un miroir.

	Symétrie d'une pièce : p' = S·p, R' = S·R·Sx, avec S = miroir vertical et Sx = miroir de l'axe X de
	la pièce. R' reste une rotation ; exact pour toute pièce symétrique gauche-droite, ce que sont les
	blocs, cylindres et décors de l'esplanade. La tour, torsadée, a son propre maillage inversé.

	Ordinateur et console seulement, qualité graphique 5 ou plus (ou automatique). Ailleurs, la dalle
	reste opaque. Aucune collision, aucune ombre, aucun effet sur le jeu.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

if UserInputService.PreferredInput == Enum.PreferredInput.Touch then
	return
end
local quality = UserSettings():GetService("UserGameSettings").SavedQualityLevel.Value
if quality > 0 and quality < 5 then
	return
end

local Layout = require(ReplicatedStorage:WaitForChild("AI_CORE_Shared"):WaitForChild("CityLayout"))
local hub = workspace:WaitForChild("AI_CORE_Hub", 90)
local platform = hub and hub:WaitForChild("Platform", 30)
local plaza = platform and platform:WaitForChild("Plaza", 30)
if not plaza or not plaza:GetAttribute("AIC_Polished") then
	return
end

local PLANE = plaza.Position.Y + plaza.Size.X / 2 -- cylindre couché : l'épaisseur est sur X
local RADIUS = Layout.PLAZA_RADIUS
local MAX_PARTS = 900
local ACTIVE_DISTANCE = 330 -- au-delà, le reflet n'est plus visible : on cesse de le mettre à jour

local folder = Instance.new("Folder")
folder.Name = "AI_CORE_Mirror"

local function mirrored(cf)
	local x, y, z, a, b, c, d, e, f, g, h, i = cf:GetComponents()
	return CFrame.new(x, 2 * PLANE - y, z, -a, b, c, d, -e, -f, -g, h, i)
end

local KEEP = { AIC_NightWindow = true, AIC_NightGlow = true }
local function copy(part)
	local c = part:Clone()
	for _, child in ipairs(c:GetChildren()) do
		if not (child:IsA("DataModelMesh") or child:IsA("SurfaceAppearance") or child:IsA("Decal")) then
			child:Destroy()
		end
	end
	for _, tag in ipairs(CollectionService:GetTags(c)) do
		if not KEEP[tag] then
			CollectionService:RemoveTag(c, tag)
		end
	end
	c.Anchored = true
	c.CanCollide, c.CanTouch, c.CanQuery = false, false, false
	c.CastShadow = false
	c.CFrame = mirrored(part.CFrame)
	return c
end

-- ------------------------------------------------------------------ décor fixe

local function wanted(part)
	if part.Transparency > 0.85 or part.Material == Enum.Material.ForceField then
		return false
	end
	local p, s = part.Position, part.Size
	local r = Vector2.new(p.X, p.Z).Magnitude
	local big = math.max(s.X, s.Y, s.Z)
	if p.Y + big / 2 < PLANE + 1 or r > RADIUS + 46 then
		return false
	end
	if part.Name:find("^neotower_") then
		return false -- remplacée par son maillage inversé
	end
	if big > 24 then
		return p.Y > 3
	end
	-- l'intérieur du Market est caché par ses propres murs : inutile de le doubler
	return big > 2.2 and r > 86 and p.Y < 60
end

local moving = {} -- { pièce d'origine, copie } : pétales du lotus
local count = 0

local function buildStatic()
	for _, part in ipairs(hub:GetDescendants()) do
		if count >= MAX_PARTS then
			break
		end
		if part:IsA("BasePart") and wanted(part) then
			local c = copy(part)
			c.Parent = folder
			count += 1
			if part.Parent and part.Parent.Name == "Petal" then
				table.insert(moving, { part, c })
			end
			if count % 60 == 0 then
				task.wait()
			end
		end
	end
	local neo = ReplicatedStorage:FindFirstChild("AI_CORE_Neo")
	local tower = hub:FindFirstChild("NeoTower", true)
	local template = neo and neo:FindFirstChild("NeoTowerMirror")
	if template and tower then
		local base = tower:GetPivot().Position
		for _, src in ipairs(template:GetChildren()) do
			if src:IsA("BasePart") then
				local c = src:Clone()
				c.CFrame = CFrame.new(base.X, 2 * PLANE - base.Y, base.Z) * src.CFrame
				c.CastShadow = false
				c.Parent = folder
			end
		end
	end
end

-- ------------------------------------------------------------------ personnages

local twins = {} -- [Model] = { model, pairs }

local function dropTwin(character)
	if twins[character] then
		twins[character].model:Destroy()
		twins[character] = nil
	end
end

local function makeTwin(character)
	local model = Instance.new("Model")
	model.Name = "Reflet"
	local links = {}
	for _, d in ipairs(character:GetDescendants()) do
		if d:IsA("BasePart") and d.Transparency < 0.9 and not d:FindFirstChildWhichIsA("WrapLayer") then
			local c = copy(d)
			c.Parent = model
			table.insert(links, { d, c })
		elseif d:IsA("Shirt") or d:IsA("Pants") or d:IsA("ShirtGraphic") or d:IsA("BodyColors") then
			d:Clone().Parent = model
		end
	end
	-- les vêtements classiques ne s'affichent que sur un modèle qui possède un Humanoid
	local humanoid = Instance.new("Humanoid")
	humanoid.EvaluateStateMachine = false
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.Parent = model
	model.Parent = folder
	twins[character] = { model = model, links = links, parts = #character:GetChildren() }
end

local parts, frames = {}, {}
local slow = 0
local function update(dt)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local cam = camera.CFrame.Position
	local active = Vector2.new(cam.X, cam.Z).Magnitude < ACTIVE_DISTANCE and cam.Y < 220
	folder.Parent = active and workspace or nil
	if not active then
		return
	end
	table.clear(parts)
	table.clear(frames)
	slow += dt
	if slow > 0.05 then
		slow = 0
		for _, pair in ipairs(moving) do
			if pair[1].Parent then
				table.insert(parts, pair[2])
				table.insert(frames, mirrored(pair[1].CFrame))
			end
		end
	end
	local seen = {}
	for _, player in ipairs(Players:GetPlayers()) do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local p = root and root.Position
		if p and Vector2.new(p.X, p.Z).Magnitude < RADIUS + 4 and p.Y < 40 and (p - cam).Magnitude < 160 then
			seen[character] = true
			local twin = twins[character]
			-- accessoire ajouté ou retiré : la copie est refaite
			if twin and twin.parts ~= #character:GetChildren() then
				dropTwin(character)
				twin = nil
			end
			if not twin then
				makeTwin(character)
				twin = twins[character]
			end
			for _, link in ipairs(twin.links) do
				table.insert(parts, link[2])
				table.insert(frames, mirrored(link[1].CFrame))
				link[2].LocalTransparencyModifier = link[1].LocalTransparencyModifier
			end
		end
	end
	for character in pairs(twins) do
		if not seen[character] then
			dropTwin(character)
		end
	end
	if #parts > 0 then
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

-- ------------------------------------------------------------------ démarrage

if not game:IsLoaded() then
	game.Loaded:Wait()
end
task.wait(4) -- laisse arriver le décor du centre-ville (streaming)
buildStatic()
folder.Parent = workspace
plaza.CastShadow = false
plaza.Reflectance = 0.12
plaza.Color = Color3.fromRGB(150, 146, 152)
plaza.Transparency = 0.3
RunService.RenderStepped:Connect(update)
