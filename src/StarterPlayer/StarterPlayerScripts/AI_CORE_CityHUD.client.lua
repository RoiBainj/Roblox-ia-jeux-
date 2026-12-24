--!nonstrict
--[[
	AI_CORE_CityHUD — écran de jeu en ville.

	  - « Créer mon jeu », en bas au centre, et Jeux (store) : les seuls boutons avant le premier jeu ;
	  - ensuite Boutique et Studios à gauche, Mes jeux et Progrès à droite, et les compteurs ;
	  - la ligne d'objectif, en haut : une seule chose à faire (NextStep), un appui la fait. Elle reste
	    affichée quand le joueur modifie son jeu ;
	  - compteurs : visites et DevBux, en bas à gauche (en haut à gauche au tactile, le joystick
	    occupe le bas) ;
	  - Boutique et Mes jeux ouvrent en ville les mêmes applications qu'au PC (AppRegistry). Une
	    application n'est montée qu'à un endroit : l'ouvrir ici la ferme au PC, et inversement.
	  - derrière la fenêtre ouverte, un fond animé à son thème (Backdrop).
	Masqué au PC (AIC_AtPC) et pendant un jeu généré (AIC_Objective).
	Le client ne décide de rien : soldes et visites sont des attributs posés par le serveur.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("AI_CORE_Shared")
local UITheme = require(Shared:WaitForChild("UITheme"))
local Backdrop = require(Shared:WaitForChild("Backdrop"))
local Constants = require(Shared:WaitForChild("Constants"))
local CreationClient = require(Shared:WaitForChild("CreationClient"))
local DevOS = Shared:WaitForChild("DevOS")
local AppRegistry = require(DevOS:WaitForChild("AppRegistry"))
local WindowManager = require(DevOS:WaitForChild("WindowManager"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local Attr = Constants.PlayerAttr
local C = UITheme.Colors
local MARGIN = 16
local COLUMN = 116 -- largeur réservée aux boutons de chaque côté

local gui = Instance.new("ScreenGui")
gui.Name = "AI_CORE_CityHUD"
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.DisplayOrder = 14
gui.Parent = playerGui

-- calque réduit sur petit écran (agrandi d'autant pour couvrir tout l'écran, comme DevOS)
local layer = Instance.new("Frame")
layer.Name = "Layer"
layer.BackgroundTransparency = 1
layer.Parent = gui
local scale = Instance.new("UIScale")
scale.Parent = layer

local function column(name, anchorX, position)
	local f = Instance.new("Frame")
	f.Name = name
	f.BackgroundTransparency = 1
	f.AnchorPoint = Vector2.new(anchorX, 0.5)
	f.Position = position
	f.AutomaticSize = Enum.AutomaticSize.XY
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 18)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Parent = f
	f.Parent = layer
	return f
end
local left = column("Left", 0, UDim2.new(0, MARGIN, 0.5, 0))
local right = column("Right", 1, UDim2.new(1, -MARGIN, 0.5, 0))

local shopButton = UITheme.hudButton(left, "Boutique", "boutique", UITheme.Tints.boutique, { LayoutOrder = 1 })
local studiosButton = UITheme.hudButton(left, "Studios", "studios", UITheme.Tints.studios, { LayoutOrder = 2 })
local storeButton = UITheme.hudButton(right, "Jeux", "bloxhub", C.accent, { LayoutOrder = 1 })
local gamesButton = UITheme.hudButton(right, "Mes jeux", "jeux", UITheme.Tints.projets, { LayoutOrder = 2 })
local progressButton = UITheme.hudButton(right, "Progrès", "victoire", UITheme.Tints.progres, { LayoutOrder = 3 })

local createButton = UITheme.depthButton(layer, "Créer mon jeu", C.accent, {
	Name = "Create",
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -16),
	Size = UDim2.fromOffset(300, 74),
	TextSize = 30,
}, { icon = "baguette", iconSize = 46, radius = 20, depth = 6, outline = 3 })

-- pastille : nombre de récompenses à récupérer
local badge = Instance.new("TextLabel")
badge.Name = "Badge"
badge.AnchorPoint = Vector2.new(0.5, 0.5)
badge.Position = UDim2.new(1, -6, 0, 6)
badge.Size = UDim2.fromOffset(28, 28)
badge.BackgroundColor3 = C.danger
badge.TextColor3 = Color3.new(1, 1, 1)
badge.Font = UITheme.Font
badge.TextSize = 17
badge.ZIndex = 8
UITheme.corner(badge, 14)
badge.Parent = progressButton
local function refreshBadge()
	local n = player:GetAttribute("AIC_Claimable") or 0
	badge.Text = tostring(n)
	badge.Visible = n > 0
end
player:GetAttributeChangedSignal("AIC_Claimable"):Connect(refreshBadge)
refreshBadge()

-- ------------------------------------------------------------------ compteurs

local counters = Instance.new("Frame")
counters.Name = "Counters"
counters.BackgroundTransparency = 1
counters.AutomaticSize = Enum.AutomaticSize.XY
counters.Parent = layer
local countersLayout = Instance.new("UIListLayout")
countersLayout.SortOrder = Enum.SortOrder.LayoutOrder
countersLayout.Parent = counters

local function counter(order, logo, attribute, color, pattern)
	local l = Instance.new("TextLabel")
	l.Name = attribute
	l.LayoutOrder = order
	l.AutomaticSize = Enum.AutomaticSize.X
	l.Size = UDim2.fromOffset(0, 40)
	l.TextSize = 28
	l.TextColor3 = color
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Text = ""
	UITheme.gameText(l)
	l.Parent = counters
	UITheme.labelIcon(l, logo, { size = 38, gap = 8 })
	local function refresh()
		local value = player:GetAttribute(attribute)
		l.Visible = type(value) == "number"
		if l.Visible then
			UITheme.countTo(l, value, function(n)
				return (pattern or "%s"):format(UITheme.short(n))
			end)
		end
	end
	player:GetAttributeChangedSignal(attribute):Connect(refresh)
	refresh()
	return l
end
counter(0, "etincelles", "AIC_Level", Color3.fromRGB(190, 255, 214), "Niveau %s")
counter(1, "visites", "AIC_TotalVisits", Color3.fromRGB(168, 214, 255))
counter(2, "devbux", "AIC_DevBux", Color3.fromRGB(255, 214, 92))

-- ------------------------------------------------------------------ ligne d'objectif

-- à part : elle reste affichée quand le joueur modifie son jeu, où le reste de cet écran est masqué
local stepGui = Instance.new("ScreenGui")
stepGui.Name = "AI_CORE_Step"
stepGui.ResetOnSpawn = false
stepGui.DisplayOrder = 14
stepGui.Enabled = false
stepGui.Parent = playerGui
local stepRow = Instance.new("Frame")
stepRow.Name = "Row"
stepRow.BackgroundTransparency = 1
stepRow.AutomaticSize = Enum.AutomaticSize.XY
stepRow.Parent = stepGui
local stepScale = Instance.new("UIScale")
stepScale.Parent = stepRow
local stepLayout = Instance.new("UIListLayout")
stepLayout.FillDirection = Enum.FillDirection.Horizontal
stepLayout.VerticalAlignment = Enum.VerticalAlignment.Center
stepLayout.SortOrder = Enum.SortOrder.LayoutOrder
stepLayout.Padding = UDim.new(0, 12)
stepLayout.Parent = stepRow
local stepButton = UITheme.depthButton(stepRow, "", C.steel, {
	Name = "Step",
	LayoutOrder = 1,
	Size = UDim2.fromOffset(300, 48),
	TextSize = 22,
}, { icon = "objectif", iconSize = 28, radius = 16 })
local stepBar, setStepBar = UITheme.progress(stepButton:FindFirstChild("Top"), C.accent2, 8)
stepBar.AnchorPoint = Vector2.new(0.5, 1)
stepBar.Position = UDim2.new(0.5, 0, 1, -4)
stepBar.Size = UDim2.new(1, -32, 0, 8)
stepBar.ZIndex = stepButton.ZIndex + 4
stepBar:FindFirstChild("Fill").ZIndex = stepButton.ZIndex + 5
local rankLabel = Instance.new("TextLabel")
rankLabel.Name = "Rank"
rankLabel.LayoutOrder = 2
rankLabel.AutomaticSize = Enum.AutomaticSize.X
rankLabel.Size = UDim2.fromOffset(0, 40)
rankLabel.TextSize = 22
rankLabel.TextColor3 = C.accent2
UITheme.gameText(rankLabel)
rankLabel.Parent = stepRow

-- ------------------------------------------------------------------ fenêtres en ville

local desktop = Instance.new("Frame")
desktop.Name = "Windows"
desktop.BackgroundTransparency = 1
desktop.Position = UDim2.fromOffset(COLUMN, 0)
desktop.Size = UDim2.new(1, -2 * COLUMN, 1, 0)
desktop.ZIndex = 10
desktop.Parent = layer

local function screenHeight()
	local camera = Workspace.CurrentCamera
	return camera and camera.ViewportSize.Y or 720
end
local wm = WindowManager.new(desktop, {
	getScale = function()
		return scale.Scale
	end,
	compact = function()
		return screenHeight() < 500
	end,
	big = true,
})

-- panneau Studios : il appartient à AI_CORE_CityUI, qui l'expose par un BindableEvent
local cityGui = nil
task.spawn(function()
	cityGui = playerGui:WaitForChild("AI_CORE_CityUI", 60)
end)
local function studiosPanel(action) -- "toggle" ou "close"
	local event = cityGui and cityGui:FindFirstChild("StudiosPanelEvent")
	if event then
		event:Fire(action)
	end
end

-- écran bas : la fenêtre passerait sur les compteurs, on les masque tant qu'elle est ouverte
local function refreshCounters()
	local state = CreationClient.state
	counters.Visible = state ~= nil
		and state.hasGame == true
		and (screenHeight() >= 500 or #desktop:GetChildren() == 0 and not player:GetAttribute("AIC_StudiosOpen"))
end
desktop.ChildAdded:Connect(refreshCounters)
desktop.ChildRemoved:Connect(function()
	task.defer(refreshCounters)
end)

-- fond animé : celui de la fenêtre au premier plan, sinon celui du panneau Studios
local refreshStep -- définie plus bas : la ligne laisse la place à une fenêtre ouverte
local function refreshBackdrop()
	local id = gui.Enabled and (wm:focused() or player:GetAttribute("AIC_StudiosOpen") and "studios")
	if id then
		Backdrop.show(id)
	else
		Backdrop.hide()
	end
	createButton.Visible = not id
	refreshStep()
end
wm.changed.Event:Connect(refreshBackdrop)
player:GetAttributeChangedSignal("AIC_StudiosOpen"):Connect(function()
	refreshBackdrop()
	refreshCounters()
end)
gui:GetPropertyChangedSignal("Enabled"):Connect(refreshBackdrop)
Backdrop.preload()

local APPS = { "boutique", "stats", "store", "progres", "bloxhub" }
local function closeWindows()
	for _, id in ipairs(APPS) do
		if wm:isOpen(id) then
			wm:close(id)
		end
	end
end
local function toggleApp(id)
	player:SetAttribute("AIC_StandMenu", nil) -- une seule fenêtre à la fois (AI_CORE_Stands)
	local wasOpen = wm:isVisible(id)
	closeWindows()
	studiosPanel("close")
	if wasOpen or not AppRegistry.get(id) then
		return
	end
	local pc = WindowManager.main
	if pc and pc:isOpen(id) then
		pc:close(id) -- une application n'est montée qu'à un seul endroit
	end
	wm:open(id)
	UITheme.play("Open")
end
-- ouvre une application en ville depuis un autre script (fiche du jeu quitté, AI_CORE_Store)
WindowManager.city = function(id)
	if gui.Enabled and not wm:isVisible(id) then
		toggleApp(id)
	end
end
storeButton.Activated:Connect(function()
	toggleApp("store")
end)
shopButton.Activated:Connect(function()
	toggleApp("boutique")
end)
gamesButton.Activated:Connect(function()
	toggleApp("stats")
end)
progressButton.Activated:Connect(function()
	toggleApp("progres")
end)
studiosButton.Activated:Connect(function()
	player:SetAttribute("AIC_StandMenu", nil)
	closeWindows()
	studiosPanel("toggle")
end)

local function openCreate()
	player:SetAttribute("AIC_StandMenu", nil)
	closeWindows()
	studiosPanel("close")
	local start = playerGui:FindFirstChild("AI_CORE_Start")
	local event = start and start:FindFirstChild("CreateEvent")
	if event then
		event:Fire()
	end
end
createButton.Activated:Connect(openCreate)

-- menu d'un stand ouvert : les autres fenêtres se ferment
player:GetAttributeChangedSignal("AIC_StandMenu"):Connect(function()
	refreshStep()
	if player:GetAttribute("AIC_StandMenu") then
		closeWindows()
		studiosPanel("close")
	end
end)

-- ------------------------------------------------------------------ visibilité et mise en page

local function refreshVisible()
	local show = player:GetAttribute("AIC_AtPC") == nil
		and player:GetAttribute("AIC_StartOpen") == nil
		and type(player:GetAttribute("AIC_Objective")) ~= "string"
	if not show then
		closeWindows()
		studiosPanel("close")
	end
	gui.Enabled = show
end
player:GetAttributeChangedSignal("AIC_AtPC"):Connect(refreshVisible)
player:GetAttributeChangedSignal("AIC_Objective"):Connect(refreshVisible)
player:GetAttributeChangedSignal("AIC_StartOpen"):Connect(refreshVisible)

-- ------------------------------------------------------------------ une seule chose à faire

local PUBLISHING, PUBLISHED = "Publication…", "Publié !"
local STEP_COLORS = { publish = C.accent, finish = C.go }
local notice = nil -- « Publication… » puis « Publié ! », jusqu'à l'étape suivante ; la ligne n'agit pas

local function isEditing()
	return player:GetAttribute(Attr.Editing) == true
end

-- à gauche quand la fenêtre du robot est ouverte ; au tactile, entre les compteurs et « Jeux »
local function placeStep()
	local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	local x = isEditing() and 0 or touch and 1 or 0.5
	local offset = x == 0 and MARGIN or x == 1 and -(COLUMN + 4) * scale.Scale or 0
	stepRow.AnchorPoint = Vector2.new(x, 0)
	stepRow.Position = UDim2.new(x, offset, 0, touch and 2 or 6)
	-- petit écran : le rang passe sous la ligne
	stepLayout.FillDirection = touch and Enum.FillDirection.Vertical or Enum.FillDirection.Horizontal
	stepLayout.HorizontalAlignment = x == 1 and Enum.HorizontalAlignment.Right or Enum.HorizontalAlignment.Left
	stepLayout.Padding = UDim.new(0, touch and 0 or 12)
end

function refreshStep()
	local state = CreationClient.state
	local step = state and state.step
	local editing = isEditing()
	local free = gui.Enabled
		and not wm:focused()
		and not player:GetAttribute("AIC_StudiosOpen")
		and not player:GetAttribute("AIC_StandMenu")
	stepGui.Enabled = step ~= nil and (free or editing and player:GetAttribute("AIC_StartOpen") == nil)
	if not step then
		return
	end
	stepButton.Text = notice or step.text
	stepButton:SetAttribute("Disabled", notice ~= nil)
	stepButton.BackgroundColor3 = STEP_COLORS[step.id] or C.steel
	local width = UITheme.textWidth(stepButton.Text, stepButton.TextSize, stepButton.Font)
	stepButton.Size = UDim2.fromOffset(width + 72, step.goal and 60 or 48)
	stepBar.Visible = step.goal ~= nil
	if step.goal then
		setStepBar((step.value or 0) / math.max(1, step.goal))
	end
	local rank = state.rank
	rankLabel.Visible = rank ~= nil
	if rank then
		rankLabel.Text = ("Studio n°%d sur %d"):format(rank.place, rank.total)
	end
	placeStep()
end

-- avant le premier jeu : créer, ou jouer à ceux des autres ; le reste vient ensuite
local function refreshButtons()
	local hasGame = CreationClient.state ~= nil and CreationClient.state.hasGame == true
	for _, b in ipairs({ shopButton, studiosButton, gamesButton, progressButton }) do
		b.Visible = hasGame
	end
	refreshCounters()
end

stepButton.Activated:Connect(function()
	local state = CreationClient.state
	local id = state and state.step and state.step.id
	if notice or not id then
		return
	elseif id == "create" then
		openCreate()
	elseif id == "finish" then
		if isEditing() then
			CreationClient.send("Edit", { on = false })
		else
			CreationClient.send("Continue")
		end
	elseif id == "publish" then
		if state.draft and CreationClient.publish(state.draft.page, state.draft.projectId) then
			notice = PUBLISHING
			refreshStep()
		end
	elseif not isEditing() then
		toggleApp("stats")
	end
end)
CreationClient.on("Published", function(result)
	if notice == PUBLISHING then
		notice = result.ok and PUBLISHED or nil
		refreshStep()
		if not result.ok or gui.Enabled then -- dans son jeu, AI_CORE_Creator annonce la réussite
			local text = result.ok and "Publié ! Les autres peuvent y jouer." or tostring(result.text or "Réessaie.")
			player:SetAttribute(Attr.Toast, text .. "|" .. tostring(os.clock()))
		end
		if result.ok then
			UITheme.play("Success")
			UITheme.burst(layer, 40) -- pas dans la ligne : sa taille suit son contenu
		end
	end
end)
CreationClient.on("State", function()
	if notice == PUBLISHED then
		notice = nil
	end
	refreshButtons()
	refreshStep()
end)
player:GetAttributeChangedSignal(Attr.Editing):Connect(refreshStep)

local function fit()
	scale.Scale = math.clamp(screenHeight() / 720, 0.6, 1)
	stepScale.Scale = math.clamp(screenHeight() / 720, 0.75, 1)
	placeStep()
	refreshCounters()
	-- téléphone : la liste des joueurs de Roblox recouvre le bouton « Jeux » et prend ses appuis
	pcall(function()
		local intro = player:GetAttribute("AIC_Intro") ~= nil -- rien par-dessus l'écran de chargement
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, not intro and screenHeight() >= 500)
	end)
	layer.Size = UDim2.fromScale(1 / scale.Scale, 1 / scale.Scale)
	local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	countersLayout.FillDirection = touch and Enum.FillDirection.Horizontal or Enum.FillDirection.Vertical
	countersLayout.Padding = UDim.new(0, touch and 18 or 4)
	counters.AnchorPoint = Vector2.new(0, touch and 0 or 1)
	counters.Position = touch and UDim2.fromOffset(MARGIN, 4) or UDim2.new(0, MARGIN, 1, -12)
	-- tactile : la colonne monte sous les compteurs, au-dessus du joystick
	left.AnchorPoint = Vector2.new(0, touch and 0 or 0.5)
	left.Position = touch and UDim2.fromOffset(MARGIN, 58) or UDim2.new(0, MARGIN, 0.5, -30)
	right.Position = UDim2.new(1, -MARGIN, touch and 0.35 or 0.5, 0)
end
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(fit)
player:GetAttributeChangedSignal("AIC_Intro"):Connect(fit)
if Workspace.CurrentCamera then
	Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
end
fit()
refreshButtons()
refreshVisible()
refreshBackdrop()
