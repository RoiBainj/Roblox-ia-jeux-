--!nonstrict
--[[
	AI_CORE_Tutorial — après la démo (TutorialDemo), le robot montre le vrai bouton du moment.

	  - création : il saute d'image en image ;
	  - premier jeu : « À toi de jouer ! », puis il laisse la place ;
	  - jeu fini : il montre « Publier » (écran de fin, barre du créateur ou ligne d'objectif) ;
	  - publié : il fête ça, et c'est terminé.
	Actif seulement si l'attribut local AIC_Coach est posé (AI_CORE_Start, joueur sans jeu).
	Il ne prend jamais un appui : tout ce qui est dessous reste cliquable.
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local CreationClient = require(Shared:WaitForChild("CreationClient"))
local Mascot = require(Shared:WaitForChild("Mascot"))
local UITheme = require(Shared:WaitForChild("UITheme"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local Attr = Constants.PlayerAttr
local C = UITheme.Colors
local COACH = "AIC_Coach"
local CARD_TIME = 1.3 -- secondes sur chaque image
local JUMP_TIME = 0.42
local PLAY_TIME, PARTY_TIME = 3.5, 3

local running = false

local function visible(object)
	local x = object
	while x and x ~= playerGui do
		if x:IsA("GuiObject") and not x.Visible or x:IsA("LayerCollector") and not x.Enabled then
			return false
		end
		x = x.Parent
	end
	return x == playerGui
end

local function find(gui, name)
	local screen = playerGui:FindFirstChild(gui)
	local object = screen and screen:FindFirstChild(name, true)
	return object and object:IsA("GuiObject") and visible(object) and object or nil
end

-- les images de l'écran de création, dans l'ordre affiché
local function cards()
	local grid = find("AI_CORE_Start", "Ideas")
	local list = {}
	for _, x in ipairs(grid and grid:GetChildren() or {}) do
		if x:IsA("GuiButton") and x:GetAttribute("Disabled") ~= true then
			table.insert(list, x)
		end
	end
	table.sort(list, function(a, b)
		return a.LayoutOrder < b.LayoutOrder
	end)
	return list
end

-- le bouton « Publier » visible en ce moment
local function publishButton()
	local draft = CreationClient.state and CreationClient.state.draft
	if not draft or not draft.finished or draft.published then
		return nil
	end
	local button = find("AI_CORE_Results", "Publish")
	if not button and player:GetAttribute(Attr.Won) ~= true then
		button = find("AI_CORE_Creator", "Publish") or find("AI_CORE_Step", "Step")
	end
	return button and button:GetAttribute("Disabled") ~= true and button or nil
end

local function coach()
	local gui = Instance.new("ScreenGui")
	gui.Name = "AI_CORE_Tutorial"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 48
	gui.Parent = playerGui

	local halo = Instance.new("Frame")
	halo.Name = "Halo"
	halo.BackgroundTransparency = 1
	halo.Visible = false
	UITheme.corner(halo, 18)
	local ring = Instance.new("UIStroke")
	ring.Color = C.accent2
	ring.Thickness = 6
	ring.Parent = halo
	halo.Parent = gui

	local portrait = Mascot.portrait(gui, { AnchorPoint = Vector2.new(0.5, 1), Visible = false, ZIndex = 3 })
	local frame, robot = portrait.frame, portrait.mascot
	local bubble = Instance.new("TextLabel")
	bubble.Name = "Bubble"
	bubble.AnchorPoint = Vector2.new(0.5, 1)
	bubble.AutomaticSize = Enum.AutomaticSize.XY
	bubble.BackgroundColor3 = Color3.new(1, 1, 1)
	bubble.Font = UITheme.Font
	bubble.TextColor3 = C.ink
	bubble.TextSize = 28
	bubble.Visible = false
	bubble.ZIndex = 4
	UITheme.corner(bubble, 18)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 18), UDim.new(0, 18)
	pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 10), UDim.new(0, 10)
	pad.Parent = bubble
	local edge = Instance.new("UIStroke")
	edge.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	edge.Color = C.ink
	edge.Thickness = 4
	edge.Parent = bubble
	bubble.Parent = gui

	local target = nil -- élément montré
	local from, spot, jumped = nil, nil, 0 -- saut en cours (pixels)
	local card, cardAt = 0, 0
	local playUntil, partyUntil = nil, nil
	local beside = nil -- place à côté du bouton « Publier » : la fête a lieu là, sans rien cacher

	local function hide()
		target, spot = nil, nil
		halo.Visible, frame.Visible, bubble.Visible = false, false, false
	end
	local function say(text)
		if text and (bubble.Text ~= text or not bubble.Visible) then
			bubble.Text = text
			UITheme.pop(bubble, 0.4, 0.3)
		end
		bubble.Visible = text ~= nil
	end

	-- place le robot debout en `goal` ; il y saute quand la cible change
	local function stand(goal, size, pose, turn, key)
		local now = os.clock()
		if key ~= target or not spot then
			from, jumped = spot or goal + Vector2.new(0, size), now
			target = key
			robot:bounce(-0.15)
		end
		local k = GuiService.ReducedMotionEnabled and 1 or math.clamp((now - jumped) / JUMP_TIME, 0, 1)
		local at = from:Lerp(goal, k) - Vector2.new(0, 4 * size * 0.55 * k * (1 - k))
		if k == 1 and robot.pose == "jump" then
			robot:bounce(0.3)
		end
		robot.pose = k < 1 and "jump" or pose
		spot = k < 1 and at or goal
		robot.cframe = CFrame.Angles(0, math.pi + turn, 0)
		frame.Size = UDim2.fromOffset(size, size)
		frame.Position = UDim2.fromOffset(at.X, at.Y)
		frame.Visible = true
		bubble.Position = UDim2.fromOffset(at.X, at.Y - size * 0.98)
	end
	local function circle(object)
		local pulse = GuiService.ReducedMotionEnabled and 4 or 5 + math.sin(os.clock() * 7) * 4
		local at = object.AbsolutePosition - gui.AbsolutePosition
		halo.Position = UDim2.fromOffset(at.X - pulse, at.Y - pulse)
		halo.Size = UDim2.fromOffset(object.AbsoluteSize.X + 2 * pulse, object.AbsoluteSize.Y + 2 * pulse)
		halo.Visible = true
		return at
	end

	local function step()
		local now, screen = os.clock(), gui.AbsoluteSize
		local size = math.clamp(screen.Y * 0.24, 96, 190)
		if partyUntil then
			if now > partyUntil then
				return false
			end
			halo.Visible = false
			say("Bravo !")
			stand(beside or Vector2.new(screen.X / 2, screen.Y * 0.9), size, "cheer", 0, "party")
			return true
		end

		local list = cards()
		if #list > 0 then
			if card == 0 or now - cardAt > CARD_TIME then
				card, cardAt = card % #list + 1, now
			end
			local object = list[math.min(card, #list)]
			local at = circle(object)
			local small = math.min(size, object.AbsoluteSize.Y * 0.72)
			say(nil)
			stand(
				at + Vector2.new(object.AbsoluteSize.X - small * 0.42, object.AbsoluteSize.Y),
				small,
				"wave",
				0.35,
				object
			)
			return true
		end

		local button = publishButton()
		if button then
			local at = circle(button)
			local wide = button.AbsoluteSize
			-- du côté où il reste de la place, tourné vers le bouton
			local right = at.X + wide.X + size < screen.X
			local x = right and at.X + wide.X + size * 0.5 or at.X - size * 0.5
			say(nil)
			beside = Vector2.new(x, math.max(size, at.Y + wide.Y / 2 + size / 2))
			stand(beside, size, "point", right and -0.95 or 0.95, button)
			return true
		end

		local playing = player:GetAttribute(Attr.Own) == true
			and type(player:GetAttribute(Attr.Objective)) == "string"
			and player:GetAttribute(Attr.Brief) == nil
			and player:GetAttribute(Attr.Editing) ~= true
			and player:GetAttribute(Attr.Won) ~= true
			and player:GetAttribute("AIC_StartOpen") == nil
		if playing then
			playUntil = playUntil or now + PLAY_TIME
			if now < playUntil then
				halo.Visible = false
				say("À toi de jouer !")
				stand(Vector2.new(screen.X * 0.3, screen.Y * 0.8), size, "wave", 0, "play") -- à côté du personnage
				return true
			end
		end
		hide()
		return true
	end

	CreationClient.on("Published", function(result)
		if result.ok and gui.Parent and not partyUntil then
			partyUntil = os.clock() + PARTY_TIME
		end
	end)
	local connection
	connection = RunService.RenderStepped:Connect(function(dt)
		if step() then
			if frame.Visible then
				portrait.step(dt)
			end
		else
			connection:Disconnect()
			gui:Destroy()
			running = false
			player:SetAttribute(COACH, nil)
		end
	end)
end

local function refresh()
	if player:GetAttribute(COACH) == true and not running then
		running = true
		coach()
	end
end
player:GetAttributeChangedSignal(COACH):Connect(refresh)
refresh()
