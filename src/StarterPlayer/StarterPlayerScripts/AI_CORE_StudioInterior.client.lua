--!nonstrict
--[[
	AI_CORE_StudioInterior — habille le studio le plus proche du joueur (InteriorDresser), un seul à la fois.

	L'état vient des attributs publiés par le serveur (HubManager:ApplyStudioState) :
	  Base_i   : AIC_RoomGear, AIC_GameName / Theme / Visits, AIC_StudioPublished / Visits / Level
	  bureaux  : AIC_DeskIndex, AIC_DeskUser, AIC_DeskName, AIC_Gear
	Sur son bureau : invite « Améliorer mon poste » (touche R) et hologrammes cliquables, qui ouvrent le
	menu du matériel (AI_CORE_Stands). Un article acheté se matérialise au studio : tout de suite, ou à la
	prochaine arrivée s'il a été acheté ailleurs.
	Les hologrammes n'apparaissent que sur le bureau du joueur (et en salle serveur s'il est directeur).
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("AI_CORE_Shared")
local CityLayout = require(Shared:WaitForChild("CityLayout"))
local InteriorDresser = require(Shared:WaitForChild("InteriorDresser"))
local StudioGear = require(Shared:WaitForChild("StudioGear"))
local InteriorLayout = require(Shared:WaitForChild("InteriorLayout"))
local GearModels = require(Shared:WaitForChild("GearModels"))
local UITheme = require(Shared:WaitForChild("UITheme"))

local NEAR, FAR, PERIOD = 90, 110, 0.5

local player = Players.LocalPlayer
local hub = workspace:WaitForChild("AI_CORE_Hub", 90)
if not hub then
	return
end
local templates = ReplicatedStorage:WaitForChild("AI_CORE_Neo", 60) -- nil : décors en blocs

local folder = Instance.new("Folder")
folder.Name = "AI_CORE_Interior"
folder.Parent = workspace

-- point d'ancrage du menu ouvert depuis un hologramme : le menu se ferme quand on s'en éloigne
local function invisible(name)
	local p = GearModels.frozen(Instance.new("Part"))
	p.Name = name
	p.Size = Vector3.one
	p.Transparency = 1
	return p
end
local anchor = invisible("StandAnchor")
local anchorPrompt = Instance.new("ProximityPrompt")
anchorPrompt.Name = "StandPrompt"
anchorPrompt.Enabled = false
anchorPrompt.MaxActivationDistance = 16
anchorPrompt.Parent = anchor
anchor.Parent = folder

local upgrade = invisible("UpgradeSpot")
local upgradePrompt = Instance.new("ProximityPrompt")
upgradePrompt.Name = "UpgradePrompt"
upgradePrompt.ActionText = "Améliorer mon poste"
upgradePrompt.ObjectText = "Matériel"
upgradePrompt.KeyboardKeyCode = Enum.KeyCode.R
upgradePrompt.GamepadKeyCode = Enum.KeyCode.ButtonY
upgradePrompt.RequiresLineOfSight = false
upgradePrompt.MaxActivationDistance = 9
upgradePrompt.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
upgradePrompt:SetAttribute("AIC_Action", "Stand")
upgradePrompt:SetAttribute("AIC_Menu", "hardware")
upgradePrompt.Parent = upgrade

local current -- { index, base, handle }
local seen = nil -- matériel déjà montré au joueur ; nil tant que son profil n'est pas arrivé
local wanted = nil -- { id, at } : article à montrer après « Voir au studio »
local bought = 0 -- heure du dernier achat accepté (le son de réussite est déjà joué)

-- hologrammes : un clic (ou un appui) ouvre le menu sur l'article
local function clickable(ghosts)
	for _, model in ipairs(ghosts:GetChildren()) do
		if not model:FindFirstChildOfClass("ClickDetector") then
			local id = model:GetAttribute("AIC_Item")
			local detector = Instance.new("ClickDetector")
			detector.MaxActivationDistance = 24
			detector.MouseClick:Connect(function()
				anchor.CFrame = CFrame.new(model:GetPivot().Position)
				player:SetAttribute("AIC_OpenStand", ("hardware|%s|%.2f"):format(id, os.clock()))
			end)
			detector.Parent = model
		end
	end
end

-- dans la salle, et rien devant les yeux (écran du PC, menu)
local function inside(root, cf)
	local at = root and cf:PointToObjectSpace(root.Position)
	return at
		and math.abs(at.X) < InteriorLayout.HALF_WIDTH + 1
		and at.Z > InteriorLayout.FRONT - 1
		and at.Z < InteriorLayout.BACK + 1
		and not player:GetAttribute("AIC_AtPC")
		and not player:GetAttribute("AIC_StandMenu") -- le menu cacherait l'apparition
end

local function unmount()
	if current then
		current.handle:Destroy()
		current = nil
		upgrade.Parent = nil
	end
end

local function refresh(root)
	local base, h = current.base, current.handle
	h:SetRoom(StudioGear.decode(base:GetAttribute("AIC_RoomGear")))
	local game = base:GetAttribute("AIC_GameName")
	h:SetHeart(game and {
		name = game,
		theme = base:GetAttribute("AIC_GameTheme"),
		visits = base:GetAttribute("AIC_GameVisits"),
	} or nil)
	h:SetTrophies({
		published = base:GetAttribute("AIC_StudioPublished"),
		visits = base:GetAttribute("AIC_StudioVisits"),
		level = base:GetAttribute("AIC_StudioLevel"),
	})
	local mineIndex, mineGear
	for _, desk in ipairs(base:GetChildren()) do
		local i = desk:GetAttribute("AIC_DeskIndex")
		if i then
			local gear = StudioGear.decode(desk:GetAttribute("AIC_Gear"))
			local mine = desk:GetAttribute("AIC_DeskUser") == player.UserId
			h:SetDesk(i, gear, desk:GetAttribute("AIC_DeskName"), not mine)
			h:SetGhosts(i, mine and StudioGear.ghosts(gear) or {})
			if mine then
				mineIndex, mineGear = i, gear
			end
		end
	end
	if not mineIndex then
		upgrade.Parent = nil
		return
	end
	local cf = CityLayout.studioCFrame(current.index)
	upgrade.CFrame = cf * InteriorLayout.DESKS[mineIndex] * CFrame.new(3.4, 3.2, -1)
	upgrade.Parent = folder
	local ghosts = h.folder:FindFirstChild("Ghosts" .. mineIndex)
	if ghosts then
		clickable(ghosts)
	end
	if wanted and os.clock() - wanted.at > 8 then
		wanted = nil
	end
	if (seen or wanted) and inside(root, cf) then
		local added = seen and StudioGear.added(seen, mineGear) or {}
		if wanted and not table.find(added, wanted.id) then
			table.insert(added, wanted.id)
		end
		if #added > 0 then
			seen, wanted = mineGear, nil
			h:Materialize(mineIndex, added)
			if os.clock() - bought > 3 then
				UITheme.play("Success")
			end
		end
	end
end

player:GetAttributeChangedSignal("AIC_ViewGear"):Connect(function()
	local id = string.match(player:GetAttribute("AIC_ViewGear") or "", "^(%w+)|")
	wanted = id and { id = id, at = os.clock() }
	-- la caméra se place derrière le personnage, face à l'article
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local camera = workspace.CurrentCamera
	if id and root and camera then
		task.wait() -- le déplacement vient du serveur : il peut arriver juste après l'attribut
		local cf = root.CFrame
		camera.CFrame = CFrame.lookAt(cf * Vector3.new(2, 4, 9), cf * Vector3.new(0, 0, -5))
	end
end)

local function nearest()
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not root then
		return nil
	end
	local best, bestDistance = nil, NEAR
	for i = 1, CityLayout.MAX_STUDIOS do
		local offset = CityLayout.studioCFrame(i).Position - root.Position
		local d = Vector3.new(offset.X, 0, offset.Z).Magnitude
		if current and current.index == i and d < FAR then
			d = math.min(d, NEAR - 1) - 6 -- garde le studio en place à la frontière
		end
		if d < bestDistance then
			best, bestDistance = i, d
		end
	end
	return best, root
end

local function update()
	local index, root = nearest()
	if current and (not current.base:IsDescendantOf(workspace) or (root and index ~= current.index)) then
		unmount()
	end
	if index and not current then
		local base = hub:FindFirstChild("Base_" .. index)
		if not base then
			return
		end
		current = {
			index = index,
			base = base,
			handle = InteriorDresser.mount(base, index, templates, {
				calm = GuiService.ReducedMotionEnabled,
				light = UserInputService.PreferredInput == Enum.PreferredInput.Touch,
				parent = folder,
			}),
		}
	end
	if current then
		refresh(root)
	end
end

RunService.Heartbeat:Connect(function(dt)
	if current then
		current.handle:Step(dt)
	end
end)

-- le premier état reçu donne le matériel déjà acheté : lui n'est pas une nouveauté
task.spawn(function()
	local remote = ReplicatedStorage:WaitForChild("AI_CORE_Economy", 30)
	if not remote then
		return
	end
	remote.OnClientEvent:Connect(function(kind, a, b)
		if kind == "State" and not seen and type(a) == "table" and a.shop then
			local owned = {}
			for _, item in ipairs(a.shop.items) do
				owned[item.id] = item.kind == "hardware" and item.owned == true
			end
			seen = StudioGear.of(owned)
		elseif kind == "Result" and a == "Buy" and b then
			bought = os.clock()
		end
	end)
	if not seen then
		remote:FireServer("GetState")
	end
end)

while true do
	local ok, err = pcall(update)
	if not ok then
		warn("[AI CORE] intérieur du studio :", err)
	end
	task.wait(PERIOD)
end
