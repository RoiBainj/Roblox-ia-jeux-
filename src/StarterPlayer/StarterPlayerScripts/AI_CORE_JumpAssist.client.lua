--!nonstrict
-- AI_CORE_JumpAssist — marge de saut pendant un jeu généré (règles : AI_CORE_Shared/GameFeel).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local GameFeel = require(Shared:WaitForChild("GameFeel"))

local player = Players.LocalPlayer
local jump = GameFeel.newJump()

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
	if humanoid and jump:request(os.clock(), grounded(humanoid)) then
		forceJump(humanoid)
	end
end)

RunService.Heartbeat:Connect(function()
	local humanoid = humanoidInGame()
	if not humanoid then
		return
	end
	-- vitesse verticale positive : le saut est parti (le sol reste détecté une image ou deux)
	local root = humanoid.RootPart
	local rising = root ~= nil and root.AssemblyLinearVelocity.Y > 10
	if rising then
		jump:jumped()
	elseif jump:step(os.clock(), grounded(humanoid)) then
		forceJump(humanoid)
	end
end)
