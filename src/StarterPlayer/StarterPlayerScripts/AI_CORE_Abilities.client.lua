--!nonstrict
--[[
	AI_CORE_Abilities — mouvements spéciaux pendant un jeu généré, sur le personnage du joueur :
	  - trampolines (tag AIC_JumpPad) : grand saut dès qu'on marche dessus ;
	  - ruée (niveau ProgressRules.DASH_LEVEL) : F, manette R1, ou bouton à l'écran.
	Le double saut est dans AI_CORE_JumpAssist. Le serveur garde la main sur les objets et l'XP.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local ProgressRules = require(Shared:WaitForChild("ProgressRules"))
local UITheme = require(Shared:WaitForChild("UITheme"))

local player = Players.LocalPlayer
local PAD_SPEED = 82 -- environ 17 studs de haut
local DASH_SPEED, DASH_SECONDS, DASH_COOLDOWN = 70, 0.18, 2.5

local function body()
	if type(player:GetAttribute(Constants.PlayerAttr.Objective)) ~= "string" then
		return nil
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = humanoid and humanoid.RootPart
	if not root or humanoid.Health <= 0 or root.Anchored then
		return nil
	end
	return humanoid, root
end

-- ------------------------------------------------------------------ bouton et touches

local gui = Instance.new("ScreenGui")
gui.Name = "AI_CORE_Abilities"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")
local button = UITheme.depthButton(gui, "Ruée", UITheme.Tints.projets, {
	Name = "Dash",
	AnchorPoint = Vector2.new(1, 1),
	Size = UDim2.fromOffset(120, 44),
	TextSize = 16,
}, { icon = "bolt" })

local context = Instance.new("InputContext")
context.Name = "AI_CORE_Abilities"
context.Enabled = false
local action = Instance.new("InputAction")
action.Name = "Dash"
action.Type = Enum.InputActionType.Bool
for _, key in ipairs({ Enum.KeyCode.F, Enum.KeyCode.ButtonR1 }) do
	local binding = Instance.new("InputBinding")
	binding.KeyCode = key
	binding.Parent = action
end
action.Parent = context
context.Parent = player

local function unlocked()
	return (player:GetAttribute("AIC_Level") or 1) >= ProgressRules.DASH_LEVEL
end

local function refresh()
	local inGame = type(player:GetAttribute(Constants.PlayerAttr.Objective)) == "string"
	local usable = inGame
		and unlocked()
		and player:GetAttribute(Constants.PlayerAttr.Won) ~= true
		and player:GetAttribute(Constants.PlayerAttr.Editing) ~= true
	gui.Enabled = usable
	context.Enabled = usable
	local input = UserInputService.PreferredInput
	button.Text = input == Enum.PreferredInput.Touch and "Ruée"
		or input == Enum.PreferredInput.Gamepad and "Ruée (R1)"
		or "Ruée (F)"
	-- tactile : juste au-dessus du bouton de saut de Roblox, plus grand et plus haut sur tablette
	local size = gui.AbsoluteSize
	local lift = math.min(size.X, size.Y) <= 500 and 104 or 226
	button.Position = input == Enum.PreferredInput.Touch and UDim2.new(1, -24, 1, -lift) or UDim2.new(1, -16, 1, -98) -- au-dessus de « Quitter »
end
local WATCHED = {
	Constants.PlayerAttr.Objective,
	Constants.PlayerAttr.Won,
	Constants.PlayerAttr.Editing,
	"AIC_Level",
}
for _, name in ipairs(WATCHED) do
	player:GetAttributeChangedSignal(name):Connect(refresh)
end
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refresh)
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(refresh)
refresh()

-- ------------------------------------------------------------------ ruée

local dashUntil, readyAt, direction = 0, 0, Vector3.zero

local function dash()
	local humanoid, root = body()
	local t = os.clock()
	if not humanoid or not unlocked() or t < readyAt then
		return
	end
	local wanted = humanoid.MoveDirection
	if wanted.Magnitude < 0.1 then
		wanted = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	end
	if wanted.Magnitude < 0.01 then
		return
	end
	direction = wanted.Unit
	dashUntil, readyAt = t + DASH_SECONDS, t + DASH_COOLDOWN
	UITheme.play("Teleport", 1.6)
	button:SetAttribute("Disabled", true)
	task.delay(DASH_COOLDOWN, function()
		button:SetAttribute("Disabled", nil)
	end)
end
action.Pressed:Connect(dash)
button.Activated:Connect(dash)

-- ------------------------------------------------------------------ boucle

local lastBounce = 0
RunService.PreSimulation:Connect(function()
	local humanoid, root = body()
	if not humanoid then
		return
	end
	local t = os.clock()
	if t < dashUntil then
		root.AssemblyLinearVelocity = direction * DASH_SPEED -- à plat : la ruée franchit un écart
	end
	if t - lastBounce < 0.5 then
		return
	end
	for _, pad in ipairs(CollectionService:GetTagged(Constants.Tags.JumpPad)) do
		local offset = root.Position - pad.Position
		if
			math.abs(offset.X) <= pad.Size.X / 2 + 0.5
			and math.abs(offset.Z) <= pad.Size.Z / 2 + 0.5
			and offset.Y > 0
			and offset.Y < 4.5
		then
			lastBounce = t
			dashUntil = 0
			humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
			local v = root.AssemblyLinearVelocity
			root.AssemblyLinearVelocity = Vector3.new(v.X * 0.4, PAD_SPEED, v.Z * 0.4)
			UITheme.play("Press", 0.7)
			break
		end
	end
end)
