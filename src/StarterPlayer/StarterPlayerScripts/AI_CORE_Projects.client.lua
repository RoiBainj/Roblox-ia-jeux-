--!nonstrict
--[[
	AI_CORE_Projects — le bureau de son studio.

	  - l'invite du poste (OpenStudio) assoit le joueur au PC ; elle n'est active que chez son
	    propriétaire (réglage local, le serveur décide toujours) ;
	  - application « Mes projets » : tous ses jeux, le plus récent d'abord. Un appui ouvre le jeu
	    sur son terrain (CreationNet "Open").
]]

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("AI_CORE_Shared")
local UITheme = require(Shared:WaitForChild("UITheme"))
local ShopUI = require(Shared:WaitForChild("ShopUI"))
local CreationClient = require(Shared:WaitForChild("CreationClient"))
local DevOS = Shared:WaitForChild("DevOS")
local AppRegistry = require(DevOS:WaitForChild("AppRegistry"))
local WindowManager = require(DevOS:WaitForChild("WindowManager"))

local player = Players.LocalPlayer
local C = UITheme.Colors

-- ------------------------------------------------------------------ s'asseoir au PC

local function isMyPrompt(prompt)
	return prompt:IsA("ProximityPrompt")
		and prompt:GetAttribute("AIC_Action") == "OpenStudio"
		and prompt:GetAttribute("AIC_Owner") == player.UserId
end

local function watch(prompt)
	if not prompt:IsA("ProximityPrompt") or prompt:GetAttribute("AIC_Action") ~= "OpenStudio" then
		return
	end
	local function refresh()
		prompt.Enabled = isMyPrompt(prompt)
	end
	prompt:GetAttributeChangedSignal("AIC_Owner"):Connect(refresh)
	refresh()
end

task.spawn(function()
	local city = workspace:WaitForChild("AI_CORE_Hub", 30)
	if city then
		for _, inst in ipairs(city:GetDescendants()) do
			watch(inst)
		end
		city.DescendantAdded:Connect(watch)
	end
end)

ProximityPromptService.PromptTriggered:Connect(function(prompt)
	local seat = isMyPrompt(prompt) and prompt.Parent and prompt.Parent:FindFirstChild("PCSeat")
	local remote = ReplicatedStorage:FindFirstChild("AI_CORE_PC")
	if seat and remote then
		remote:FireServer("Sit", { seat = seat }) -- le bureau s'ouvre ensuite (AI_CORE_DevOS)
	end
end)

-- ------------------------------------------------------------------ Mes projets

local body = nil -- liste de la fenêtre ouverte
local projects = nil
local sent = false

local function label(parent, props)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = UITheme.MediumFont
	l.TextColor3 = C.text
	l.TextSize = 16
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextTruncate = Enum.TextTruncate.AtEnd
	for k, v in pairs(props) do
		l[k] = v
	end
	l.Parent = parent
	return l
end

local function row(project, order)
	local card = Instance.new("TextButton")
	card.Name = "Project"
	card.AutoButtonColor = false
	card.LayoutOrder = order
	card.Size = UDim2.new(1, -14, 0, 70)
	card.Text = ""
	UITheme.styleCard(card, 14)
	local name = tostring(project.name or "Jeu")
	local tile = UITheme.tile(card, {
		color = ShopUI.THEME_COLORS[project.theme] or C.accent,
		size = 48,
		letter = name:sub(1, 1):upper(),
	})
	tile.Position = UDim2.fromOffset(12, 11)
	label(card, {
		Position = UDim2.fromOffset(74, 12),
		Size = UDim2.new(1, -196, 0, 24),
		Font = UITheme.Font,
		TextSize = 20,
		Text = name,
	})
	local state = CreationClient.state
	local onPlot = state and state.draft and state.draft.projectId == project.projectId
	local when = type(project.updatedAt) == "number" and os.date("%d/%m/%Y", project.updatedAt) or ""
	label(card, {
		Position = UDim2.fromOffset(74, 38),
		Size = UDim2.new(1, -196, 0, 20),
		TextColor3 = C.muted,
		Text = onPlot and "Sur ton terrain" or when,
	})
	label(card, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -16, 0.5, 0),
		Size = UDim2.fromOffset(100, 24),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = project.finished and C.ok or C.muted,
		Text = project.finished and "Fini" or "À finir",
	})
	card.Activated:Connect(function()
		if sent then
			return
		end
		sent = true
		UITheme.play("Press")
		CreationClient.send("Open", { projectId = project.projectId })
	end)
	card.Parent = body
end

local function render()
	if not body then
		return
	end
	for _, child in ipairs(body:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	if not projects then
		label(body, { Size = UDim2.new(1, -14, 0, 40), Text = "Chargement…", TextColor3 = C.muted })
	elseif #projects == 0 then
		label(body, { Size = UDim2.new(1, -14, 0, 40), Text = "Aucun jeu pour l'instant.", TextSize = 18 })
		local create = UITheme.depthButton(body, "Créer mon jeu", C.accent, {
			LayoutOrder = 2,
			Size = UDim2.fromOffset(220, 52),
			TextSize = 20,
		})
		create.Activated:Connect(function()
			if WindowManager.main then
				WindowManager.main:open("creer")
			end
		end)
	else
		for i, project in ipairs(projects) do
			row(project, i)
		end
	end
end

CreationClient.on("Projects", function(list)
	projects = list
	sent = false
	render()
end)
CreationClient.on("Result", function(result)
	if result.action == "Open" then
		sent = false
	end
end)

AppRegistry.register({
	id = "projets",
	title = "Mes projets",
	icon = "code",
	order = 2,
	size = UDim2.fromScale(0.42, 0.8),
	mount = function(container)
		body = Instance.new("ScrollingFrame")
		body.Name = "List"
		body.BackgroundTransparency = 1
		body.Position = UDim2.fromOffset(12, 12)
		body.Size = UDim2.new(1, -18, 1, -24)
		body.CanvasSize = UDim2.new()
		body.AutomaticCanvasSize = Enum.AutomaticSize.Y
		UITheme.styleScroll(body)
		local pad = Instance.new("UIPadding")
		pad.PaddingTop, pad.PaddingLeft = UDim.new(0, 4), UDim.new(0, 4)
		pad.PaddingBottom = UDim.new(0, 10)
		pad.Parent = body
		local layout = Instance.new("UIListLayout")
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.Padding = UDim.new(0, 14)
		layout.Parent = body
		body.Parent = container
		sent = false
		render()
		CreationClient.send("Projects")
	end,
	unmount = function()
		body = nil
	end,
})
