--!nonstrict
-- AI_CORE_JumpAssist — marge de saut pendant un jeu généré (règles : AI_CORE_Shared/GameFeel),
-- et double saut à partir du niveau ProgressRules.DOUBLE_JUMP_LEVEL.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local GameFeel = require(Shared:WaitForChild("GameFeel"))

local ProgressRules = require(Shared:WaitForChild("ProgressRules"))
local UITheme = require(Shared:WaitForChild("UITheme"))

local player = Players.LocalPlayer
local jump = GameFeel.newJump()
local air = GameFeel.newAirJump()

local function humanoidInGame()
	if type(player:GetAttribute(Constants.PlayerAttr.Objective)) ~= "string" then
		return nil
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	-- puissance de saut à 0 : assis au PC, on ne touche à rien
	if not humanoid or humanoid.Health <= 0 then
		return nil
	end
	local power = if humanoid.UseJumpPower then humanoid.JumpPower else humanoid.JumpHeight
	return if power > 0 then humanoid else nil
end

local function grounded(humanoid)
	return humanoid.FloorMaterial ~= Enum.Material.Air
end

local function forceJump(humanoid)
	humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
end

UserInputService.JumpRequest:Connect(function()
	local humanoid = humanoidInGame()
	if not humanoid then
		return
	end
	local t, onGround = os.clock(), grounded(humanoid)
	local unlocked = (player:GetAttribute("AIC_Level") or 1) >= ProgressRules.DOUBLE_JUMP_LEVEL
	local double = air:request(t, onGround, unlocked) -- toujours appelé : il suit les appuis maintenus
	if jump:request(t, onGround) then
		air.leftAt = t -- la marge du bord a servi : le double saut reste disponible
		forceJump(humanoid)
	elseif double then
		air.used = true
		jump.requestedAt = -math.huge -- cet appui a servi : pas de saut en plus à l'atterrissage
		forceJump(humanoid)
		UITheme.play("Hover", 1.3)
	end
end)

RunService.Heartbeat:Connect(function()
	local humanoid = humanoidInGame()
	if not humanoid then
		return
	end
	-- vitesse verticale positive : le saut est parti (le sol reste détecté une image ou deux)
	local root = humanoid.RootPart
	air:step(os.clock(), grounded(humanoid))
	local rising = root ~= nil and root.AssemblyLinearVelocity.Y > 10
	if rising then
		jump:jumped()
	elseif jump:step(os.clock(), grounded(humanoid)) then
		forceJump(humanoid)
	end
end)
