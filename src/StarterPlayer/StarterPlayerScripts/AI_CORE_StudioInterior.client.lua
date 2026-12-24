--!nonstrict
--[[
	AI_CORE_StudioInterior — habille le studio le plus proche du joueur (InteriorDresser), un seul à la fois.

	L'état vient des attributs publiés par le serveur (HubManager:ApplyStudioState) :
	  Base_i   : AIC_RoomGear, AIC_GameName / Theme / Visits, AIC_StudioPublished / Visits / Level
	  bureaux  : AIC_DeskIndex, AIC_DeskUser, AIC_DeskName, AIC_Gear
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

local current -- { index, base, handle }

local function unmount()
	if current then
		current.handle:Destroy()
		current = nil
	end
end

local function refresh()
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
	for _, desk in ipairs(base:GetChildren()) do
		local i = desk:GetAttribute("AIC_DeskIndex")
		if i then
			local gear = StudioGear.decode(desk:GetAttribute("AIC_Gear"))
			h:SetDesk(i, gear, desk:GetAttribute("AIC_DeskName"))
			local mine = desk:GetAttribute("AIC_DeskUser") == player.UserId
			h:SetGhosts(i, mine and StudioGear.ghosts(gear) or {})
		end
	end
end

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
		refresh()
	end
end

RunService.Heartbeat:Connect(function(dt)
	if current then
		current.handle:Step(dt)
	end
end)

while true do
	local ok, err = pcall(update)
	if not ok then
		warn("[AI CORE] intérieur du studio :", err)
	end
	task.wait(PERIOD)
end
