--!nonstrict
--[[
	AI_CORE_Creator — dans un jeu :
	  - la carte du but, à l'entrée : le nom, le décor, une phrase. Elle se ferme seule après
	    Config.BriefSeconds, ou d'un appui n'importe où ;
	  - pour le créateur, chez lui : « Modifier » ⇄ « Tester » au même endroit, et « Publier » ;
	  - le robot, pendant qu'il modifie : quatre ordres simples, une phrase libre, une réponse.
	Le serveur décide de tout (attributs AIC_Brief, AIC_Own, AIC_Editing ; CreationNet).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("AI_CORE_Shared")
local Config = require(Shared:WaitForChild("Config"))
local Constants = require(Shared:WaitForChild("Constants"))
local CreationClient = require(Shared:WaitForChild("CreationClient"))
local Posters = require(Shared:WaitForChild("StorePosters"))
local UITheme = require(Shared:WaitForChild("UITheme"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local Attr = Constants.PlayerAttr
local C = UITheme.Colors
local ANSWER_TIMEOUT = 30 -- secondes sans réponse du robot : les boutons reviennent

local function make(class, parent, props): any
	local x = Instance.new(class) :: any
	for k, v in pairs(props) do
		x[k] = v
	end
	x.Parent = parent
	return x
end

local function text(parent, props)
	local l = make("TextLabel", nil, {
		BackgroundTransparency = 1,
		Font = UITheme.MediumFont,
		TextColor3 = C.text,
		TextSize = 20,
		TextWrapped = true,
	})
	for k, v in pairs(props) do
		l[k] = v
	end
	l.Parent = parent
	return l
end

local function toast(message)
	player:SetAttribute(Attr.Toast, message .. "|" .. tostring(os.clock()))
end

-- Deux calques à l'échelle : celui de la carte couvre tout l'écran, celui des boutons évite les bords.
local scales = {}
local function layerOf(gui)
	local layer = make("Frame", gui, { Name = "Layer", BackgroundTransparency = 1 })
	table.insert(scales, { layer = layer, scale = make("UIScale", layer, {}) })
	return layer
end
local cardGui = make("ScreenGui", playerGui, {
	Name = "AI_CORE_Brief",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	DisplayOrder = 24,
	Enabled = false,
})
local gui = make("ScreenGui", playerGui, {
	Name = "AI_CORE_Creator",
	ResetOnSpawn = false,
	DisplayOrder = 21,
	Enabled = false,
})

local veil = make("TextButton", cardGui, {
	Name = "Veil",
	AutoButtonColor = false,
	BackgroundColor3 = C.bg,
	BackgroundTransparency = 0.45,
	BorderSizePixel = 0,
	Selectable = false,
	Size = UDim2.fromScale(1, 1),
	Text = "",
})
local cardLayer, layer = layerOf(cardGui), layerOf(gui)

local function fit()
	local camera = Workspace.CurrentCamera
	local view = camera and camera.ViewportSize or Vector2.new(1280, 720)
	if view.X > 1 then
		local k = math.clamp(view.Y / 720, 0.72, 1)
		for _, entry in ipairs(scales) do
			entry.scale.Scale = k
			entry.layer.Size = UDim2.fromScale(1 / k, 1 / k)
		end
	end
end
if Workspace.CurrentCamera then
	Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
end
fit()

-- ------------------------------------------------------------------ carte du but

local context = make("InputContext", player, {
	Name = "AI_CORE_Brief",
	Enabled = false,
	Priority = 1500,
	Sink = true,
})
local readyAction = make("InputAction", context, { Name = "Ready", Type = Enum.InputActionType.Bool })
for _, key in ipairs({ Enum.KeyCode.Return, Enum.KeyCode.ButtonA }) do
	make("InputBinding", readyAction, { KeyCode = key })
end

local card = nil
local READY_TEXT = {
	[Enum.PreferredInput.Touch] = "Touche l'écran pour commencer",
	[Enum.PreferredInput.Gamepad] = "Appuie sur A pour commencer",
}

local function closeCard()
	if card then
		card:Destroy()
		card = nil
	end
	cardGui.Enabled, context.Enabled = false, false
end

local function openCard()
	closeCard()
	local theme = player:GetAttribute(Attr.Theme)
	card = make("Frame", cardLayer, {
		Name = "Card",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(500, 344),
	})
	UITheme.stylePanel(card, 22)
	local poster = make("Frame", card, {
		Name = "Poster",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(10, 10),
		Size = UDim2.new(1, -20, 0, 178),
	})
	Posters.draw(poster, type(theme) == "string" and theme or "Jungle", player:GetAttribute(Attr.Game))
	local title = text(poster, {
		Name = "Title",
		Position = UDim2.fromOffset(16, 0),
		Size = UDim2.new(1, -32, 1, 0),
		Text = tostring(player:GetAttribute(Attr.Title) or ""),
		TextSize = 40,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 80,
	})
	UITheme.gameText(title, 3.5)
	local goal = text(card, {
		Name = "Goal",
		Position = UDim2.fromOffset(24, 194),
		Size = UDim2.new(1, -48, 0, 90),
		Font = UITheme.Font,
		Text = tostring(player:GetAttribute(Attr.Objective) or ""),
		TextSize = 25,
	})
	make("UITextSizeConstraint", goal, { MaxTextSize = 25, MinTextSize = 16 })
	goal.TextScaled = true
	text(card, {
		Name = "Hint",
		Position = UDim2.new(0, 24, 1, -58),
		Size = UDim2.new(1, -48, 0, 24),
		Text = READY_TEXT[UserInputService.PreferredInput] or "Clique pour commencer",
		TextColor3 = C.muted,
		TextSize = 18,
	})
	local track, set = UITheme.progress(card, C.accent2, 10)
	track.Position = UDim2.new(0, 24, 1, -26)
	track.Size = UDim2.new(1, -48, 0, 10)
	cardGui.Enabled, context.Enabled = true, true
	UITheme.pop(card, 0.8, 0.3)

	local mine, ends = card, player:GetAttribute(Attr.Brief)
	task.spawn(function()
		while card == mine do
			local left = ends - Workspace:GetServerTimeNow()
			set(math.clamp(left / Config.BriefSeconds, 0, 1))
			task.wait(0.1)
		end
	end)
end

local function ready()
	if card then
		CreationClient.send("Ready")
		UITheme.play("Press")
		closeCard()
	end
end
veil.Activated:Connect(ready)
readyAction.Pressed:Connect(ready)

-- ------------------------------------------------------------------ barre du créateur

local WIDTH, HEIGHT = 164, 58
local bar = make("Frame", layer, {
	Name = "Bar",
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -14, 0, 12),
	Size = UDim2.fromOffset(WIDTH, 176),
	BackgroundTransparency = 1,
})
local function barButton(name, caption, color, y, options)
	return UITheme.depthButton(bar, caption, color, {
		Name = name,
		Position = UDim2.fromOffset(0, y),
		Size = UDim2.fromOffset(WIDTH, HEIGHT),
		TextSize = 24,
	}, options)
end
-- un seul des deux est visible : même place, l'un répond à l'autre
local modify = barButton("Modify", "Modifier", UITheme.Tints.projets, 0, { icon = "etincelles", iconSize = 28 })
local test = barButton("Test", "Tester", C.go, 0, { icon = "jeux", iconSize = 30 })
local publish = barButton("Publish", "Publier", C.accent, HEIGHT + 12, { icon = "fusee", iconSize = 28 })
local why = text(bar, {
	Name = "Why",
	Position = UDim2.fromOffset(-10, 2 * HEIGHT + 18),
	Size = UDim2.fromOffset(WIDTH + 14, 44),
	Text = "Finis ton jeu\npour le publier",
	TextSize = 18,
	TextYAlignment = Enum.TextYAlignment.Top,
})
UITheme.gameText(why, 2)
why.Font = UITheme.MediumFont

-- ------------------------------------------------------------------ robot

local ORDERS = {
	{ "harder", "Plus dur", C.stop },
	{ "easier", "Plus facile", C.go },
	{ "add", "Ajoute des pièces", UITheme.Tints.boutique },
	{ "theme", "Change le décor", UITheme.Tints.stats },
}
local HELLO = "Choisis, ou dis-le avec tes mots."
local robot = make("Frame", layer, {
	Name = "Robot",
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -(WIDTH + 34), 0, 12),
	Size = UDim2.fromOffset(372, 396),
	Visible = false,
})
UITheme.stylePanel(robot, 20)
UITheme.windowHeader(robot, {
	title = "Que veux-tu changer ?",
	color = UITheme.Tints.creer,
	icon = "robot",
	height = 52,
	radius = 20,
	reserve = 30,
})
local function page(name)
	return make("Frame", robot, {
		Name = name,
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(16, 62),
		Size = UDim2.new(1, -32, 1, -76),
		ZIndex = 3,
	})
end
local orders, confirm = page("Orders"), page("Confirm")
confirm.Visible = false

local answer = text(orders, { Name = "Answer", Size = UDim2.new(1, 0, 0, 62), Text = HELLO, TextSize = 19 })
local controls = {}
for i, order in ipairs(ORDERS) do
	local column, line = (i - 1) % 2, math.floor((i - 1) / 2)
	local b = UITheme.depthButton(orders, order[2], order[3], {
		Name = "Order_" .. order[1],
		Position = UDim2.new(column * 0.5, column * 5, 0, 68 + line * 66),
		Size = UDim2.new(0.5, -5, 0, 58),
		TextSize = 18,
	})
	controls[order[1]] = b
end
local input = make("TextBox", orders, {
	Name = "Wish",
	Position = UDim2.fromOffset(0, 202),
	Size = UDim2.new(1, -72, 0, 50),
	ClearTextOnFocus = false,
	Font = UITheme.MediumFont,
	PlaceholderText = "ou écris : décor glace…",
	PlaceholderColor3 = C.muted,
	Text = "",
	TextColor3 = C.text,
	TextSize = 19,
	TextTruncate = Enum.TextTruncate.AtEnd,
	TextXAlignment = Enum.TextXAlignment.Left,
})
UITheme.styleField(input, 12)
make("UIPadding", input, { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) })
UITheme.raiseOnFocus(input, robot)
controls.say = UITheme.depthButton(orders, "OK", C.accent, {
	Name = "Say",
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, 0, 0, 201),
	Size = UDim2.fromOffset(62, 52),
	TextSize = 20,
})
controls.other = UITheme.depthButton(orders, "Un autre jeu", C.steel, {
	Name = "Other",
	Position = UDim2.fromOffset(0, 268),
	Size = UDim2.new(1, 0, 0, 48),
	TextSize = 19,
})

text(confirm, {
	Name = "Question",
	Size = UDim2.new(1, 0, 0, 150),
	Text = "Ton jeu actuel sera remplacé sur ton terrain. Il reste dans « Mes projets ».",
	TextSize = 21,
})
local sure = UITheme.depthButton(confirm, "Choisir un autre jeu", C.accent, {
	Name = "Sure",
	Position = UDim2.fromOffset(0, 168),
	Size = UDim2.new(1, 0, 0, 58),
	TextSize = 21,
})
local back = UITheme.depthButton(confirm, "Garder celui-ci", C.steel, {
	Name = "Keep",
	Position = UDim2.fromOffset(0, 240),
	Size = UDim2.new(1, 0, 0, 52),
	TextSize = 19,
})

local asked = 0 -- numéro de la demande en attente ; 0 : aucune
local function setBusy(on)
	for _, b in pairs(controls) do
		b:SetAttribute("Disabled", on)
	end
	test:SetAttribute("Disabled", on)
	input.TextEditable = not on
end
local function say(message, color)
	answer.Text = message
	answer.TextColor3 = color or C.text
end
local function ask(wish)
	if controls.say:GetAttribute("Disabled") then
		return
	end
	asked += 1
	local mine = asked
	setBusy(true)
	say("Je m'en occupe…", C.muted)
	CreationClient.send("Modify", wish)
	task.delay(ANSWER_TIMEOUT, function()
		if asked == mine and controls.say:GetAttribute("Disabled") then
			setBusy(false)
			say("Pas de réponse. Réessaie.", C.warn)
		end
	end)
end
for _, order in ipairs(ORDERS) do
	controls[order[1]].Activated:Connect(function()
		ask({ order = order[1] })
	end)
end
local function askText()
	if input.Text:find("%S") then
		ask({ text = input.Text })
	end
end
controls.say.Activated:Connect(askText)
input.FocusLost:Connect(function(enter)
	if enter then
		askText()
	end
end)
controls.other.Activated:Connect(function()
	if not controls.other:GetAttribute("Disabled") then
		orders.Visible, confirm.Visible = false, true
		UITheme.selectOnGamepad(sure)
	end
end)
back.Activated:Connect(function()
	orders.Visible, confirm.Visible = true, false
	UITheme.selectOnGamepad(controls.harder)
end)
sure.Activated:Connect(function()
	orders.Visible, confirm.Visible = true, false
	local start = playerGui:FindFirstChild("AI_CORE_Start")
	local create = start and start:FindFirstChild("CreateEvent")
	if create then
		create:Fire()
	end
end)

CreationClient.on("Result", function(result)
	if result.action == "Modify" then
		asked += 1
		setBusy(false)
		say(result.text or HELLO, result.ok and C.ok or C.warn)
		if result.ok then
			input.Text = ""
			UITheme.play("Success")
		end
	elseif result.action == "Edit" and not result.ok and type(result.text) == "string" then
		toast(result.text)
	end
end)

-- ------------------------------------------------------------------ affichage

-- en jeu, les compteurs occupent le haut à droite : la barre passe dessous (à côté, sous la barre de progression, sur un écran bas)
local function placeBar()
	local camera = Workspace.CurrentCamera
	local low = camera ~= nil and camera.ViewportSize.Y < 500
	if player:GetAttribute(Attr.Editing) == true then
		bar.Position = UDim2.new(1, -14, 0, 12)
	else
		bar.Position = low and UDim2.new(1, -230, 0, 140) or UDim2.new(1, -14, 0, 330)
	end
end
if Workspace.CurrentCamera then
	Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(placeBar)
end

local wasEditing = false
local function refresh()
	local brief = player:GetAttribute(Attr.Brief)
	if type(brief) ~= "number" then
		closeCard()
	end
	gui.Enabled = player:GetAttribute(Attr.Own) == true
		and type(player:GetAttribute(Attr.Objective)) == "string"
		and brief == nil
		and player:GetAttribute(Attr.Won) ~= true
		and player:GetAttribute("AIC_StartOpen") == nil
	local editing = player:GetAttribute(Attr.Editing) == true
	modify.Visible, test.Visible, robot.Visible = not editing, editing, editing
	placeBar()
	if editing and not wasEditing then
		orders.Visible, confirm.Visible = true, false
		say(HELLO)
		setBusy(false)
		UITheme.selectOnGamepad(controls.harder)
	end
	wasEditing = editing
end

local publishing = false
local function refreshPublish()
	local draft = CreationClient.state and CreationClient.state.draft
	local finished, online = draft and draft.finished, draft and draft.published
	publish:SetAttribute("Disabled", publishing or not finished or online == true)
	publish.Text = publishing and "Envoi…" or online and "Publié" or "Publier"
	why.Visible = not finished
end

for _, name in ipairs({ Attr.Own, Attr.Objective, Attr.Won, Attr.Editing, "AIC_StartOpen" }) do
	player:GetAttributeChangedSignal(name):Connect(refresh)
end
player:GetAttributeChangedSignal(Attr.Brief):Connect(function()
	refresh()
	if type(player:GetAttribute(Attr.Brief)) == "number" then
		openCard()
	end
end)
CreationClient.on("State", refreshPublish)
CreationClient.on("Published", function(result)
	publishing = false
	refreshPublish()
	if result.ok and gui.Enabled then
		UITheme.burst(layer, 40)
		toast("Publié ! Les autres peuvent y jouer.")
	end
end)

modify.Activated:Connect(function()
	CreationClient.send("Edit", { on = true })
end)
test.Activated:Connect(function()
	if not test:GetAttribute("Disabled") then
		CreationClient.send("Edit", { on = false })
	end
end)
publish.Activated:Connect(function()
	local draft = CreationClient.state and CreationClient.state.draft
	if publishing or not draft or draft.published then
		return
	elseif not draft.finished then
		toast("Finis ton jeu pour le publier.")
		return
	end
	publishing = CreationClient.publish(draft.page, draft.projectId)
	refreshPublish()
end)

refresh()
refreshPublish()
if type(player:GetAttribute(Attr.Brief)) == "number" then
	openCard()
end
