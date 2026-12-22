--!nonstrict
--[[
	AI_CORE_WorldFX — sons et effets visuels de Developer City, 100 % LOCAUX.

	Le serveur décide (portes, ascenseurs, transport) et pose seulement des attributs ; ce script
	les écoute et joue les retours chez chaque joueur :
	  - Porte (modèle AIC_Door, attribut AIC_DoorOpen) : souffle pneumatique spatialisé.
	  - Ascenseur (cabine AIC_Elevator, attribut AIC_Moving) : moteur en boucle pendant le trajet,
	    carillon + anneau lumineux à l'arrivée.
	  - Transport rapide (attributs joueur AIC_TransitFrom / AIC_TransitAt) : colonne d'énergie au
	    départ et à l'arrivée, flash d'écran, coup de focale, son de téléportation.
	Aucun asset image requis : particules et néons de base.
]]

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("AI_CORE_Shared")
local UITheme = require(Shared:WaitForChild("UITheme"))

local player = Players.LocalPlayer
local FX_DISTANCE = 160 -- au-delà, on ne joue ni son ni effet de porte / d'ascenseur
local CYAN = Color3.fromRGB(90, 220, 255)

local function cameraPos()
	local cam = workspace.CurrentCamera
	return cam and cam.CFrame.Position or Vector3.zero
end

local function near(position)
	return (position - cameraPos()).Magnitude < FX_DISTANCE
end

-- ------------------------------------------------------------------ primitives d'effet

-- anneau de lumière qui s'élargit et s'efface au sol
local function ring(position, color, radius, duration)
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

-- colonne de particules qui montent (téléportation)
local function column(position, color)
	local anchor = Instance.new("Attachment")
	anchor.WorldPosition = position - Vector3.new(0, 2.5, 0)
	anchor.Parent = workspace.Terrain
	local p = Instance.new("ParticleEmitter")
	p.Color = ColorSequence.new(color, Color3.new(1, 1, 1))
	p.LightEmission = 1
	p.LightInfluence = 0
	p.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.6),
		NumberSequenceKeypoint.new(0.6, 0.35),
		NumberSequenceKeypoint.new(1, 0),
	})
	p.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	p.Lifetime = NumberRange.new(0.5, 0.9)
	p.Speed = NumberRange.new(10, 18)
	p.SpreadAngle = Vector2.new(12, 12)
	p.EmissionDirection = Enum.NormalId.Top
	p.Shape = Enum.ParticleEmitterShape.Disc
	p.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	p.Drag = 1
	p.Rate = 0
	p.Parent = anchor
	p:Emit(40)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 14
	light.Brightness = 3
	light.Parent = anchor
	TweenService:Create(light, TweenInfo.new(0.8), { Brightness = 0 }):Play()
	task.delay(1.2, function()
		anchor:Destroy()
	end)
	ring(position - Vector3.new(0, 2.8, 0), color, 6, 0.55)
end

-- flash plein écran (blanc bleuté) + coup de focale
local flashGui = Instance.new("ScreenGui")
flashGui.Name = "AI_CORE_WorldFlash"
flashGui.IgnoreGuiInset = true
flashGui.ResetOnSpawn = false
flashGui.DisplayOrder = 31
flashGui.Parent = player:WaitForChild("PlayerGui")
local flash = Instance.new("Frame")
flash.Size = UDim2.fromScale(1, 1)
flash.BackgroundColor3 = Color3.fromRGB(210, 240, 255)
flash.BackgroundTransparency = 1
flash.BorderSizePixel = 0
flash.Parent = flashGui

local function teleportFlash()
	flash.BackgroundTransparency = 0.25
	TweenService:Create(flash, TweenInfo.new(0.5, Enum.EasingStyle.Quad), { BackgroundTransparency = 1 }):Play()
	local cam = workspace.CurrentCamera
	if cam then
		local base = cam:GetAttribute("AIC_BaseFov") or cam.FieldOfView -- partagé avec AI_CORE_GameFX
		cam:SetAttribute("AIC_BaseFov", base)
		cam.FieldOfView = base + 12
		TweenService:Create(cam, TweenInfo.new(0.45, Enum.EasingStyle.Quad), { FieldOfView = base }):Play()
	end
	-- léger flou de mouvement pendant l'arrivée
	local blur = Instance.new("BlurEffect")
	blur.Size = 14
	blur.Parent = Lighting
	local t = TweenService:Create(blur, TweenInfo.new(0.4), { Size = 0 })
	t.Completed:Once(function()
		blur:Destroy()
	end)
	t:Play()
end

-- ------------------------------------------------------------------ portes

local function doorCenter(model)
	local sum, n = Vector3.zero, 0
	for _, p in ipairs(model:GetChildren()) do
		if p:IsA("BasePart") and p:GetAttribute("AIC_Side") then
			sum += p.Position
			n += 1
		end
	end
	return n > 0 and sum / n or model:GetPivot().Position
end

local watchedDoors = {}
local function watchDoor(model)
	if watchedDoors[model] or not model:IsA("Model") or not model:GetAttribute("AIC_Door") then
		return
	end
	watchedDoors[model] = true
	local center = doorCenter(model) -- position fermée : ne bouge pas
	model:GetAttributeChangedSignal("AIC_DoorOpen"):Connect(function()
		if near(center) then
			UITheme.playAt("Door", center, { minDistance = 8, maxDistance = 60 })
		end
	end)
	model.AncestryChanged:Connect(function(_, parent)
		if not parent then
			watchedDoors[model] = nil
		end
	end)
end

-- ------------------------------------------------------------------ ascenseurs

local watchedCars = {}
local function watchCar(car)
	if watchedCars[car] or not car:IsA("BasePart") or not car:GetAttribute("AIC_Elevator") then
		return
	end
	watchedCars[car] = true
	local hum = nil
	car:GetAttributeChangedSignal("AIC_Moving"):Connect(function()
		local moving = car:GetAttribute("AIC_Moving") == true
		if moving then
			if near(car.Position) and not hum then
				hum = UITheme.playAt("ElevatorHum", car, { loop = true, minDistance = 6, maxDistance = 40 })
			end
		else
			if hum then
				hum:Destroy()
				hum = nil
			end
			if near(car.Position) then
				UITheme.playAt("ElevatorDing", car, { minDistance = 8, maxDistance = 60 })
				ring(car.Position + Vector3.new(0, car.Size.Y / 2 + 0.1, 0), CYAN, 5, 0.5)
			end
		end
	end)
	car.AncestryChanged:Connect(function(_, parent)
		if not parent then
			watchedCars[car] = nil
			if hum then
				hum:Destroy()
				hum = nil
			end
		end
	end)
end

-- Les portes et cabines n'ont pas de tag : on les trouve par attribut (StreamingEnabled : elles
-- peuvent arriver plus tard, d'où DescendantAdded).
local function consider(inst)
	if inst:GetAttribute("AIC_Door") then
		watchDoor(inst)
	elseif inst:GetAttribute("AIC_Elevator") then
		watchCar(inst)
	end
end
for _, inst in ipairs(workspace:GetDescendants()) do
	consider(inst)
end
workspace.DescendantAdded:Connect(consider) -- les attributs répliqués arrivent avec l'objet

-- ------------------------------------------------------------------ transport rapide

player:GetAttributeChangedSignal("AIC_TransitAt"):Connect(function()
	local from = player:GetAttribute("AIC_TransitFrom")
	if typeof(from) == "Vector3" then
		column(from, CYAN)
	end
	UITheme.play("Teleport")
	teleportFlash()
	-- arrivée : on attend que le personnage soit déplacé (la position est répliquée juste après)
	task.delay(0.15, function()
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root then
			column(root.Position, UITheme.Colors.accent)
		end
	end)
end)
