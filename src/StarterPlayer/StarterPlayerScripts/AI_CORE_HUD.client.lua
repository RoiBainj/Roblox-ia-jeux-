--!nonstrict
--[[
	AI_CORE_HUD — interface de jeu de l'aventure générée.

	Affiche ce que le serveur (AdventureRuntime) pose en attributs sur le joueur : objectif,
	objets, chrono, vies, points de contrôle, messages courts, victoire.
	Effets LOCAUX uniquement (rien n'est répliqué, rien n'est décidé ici) :
	  - les objets déjà ramassés par CE joueur sont masqués chez lui (les autres joueurs ont leur
	    propre partie et les voient encore) ;
	  - ambiance du décor (heure du jour) pour les décors Espace / Nuit.
	Le bouton « Rejouer » envoie seulement l'action "Restart" ; le serveur relance la partie.
	Aucun secret ici.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Constants = require(ReplicatedStorage:WaitForChild("AI_CORE_Shared"):WaitForChild("Constants"))
local ProgressRules = require(ReplicatedStorage:WaitForChild("AI_CORE_Shared"):WaitForChild("ProgressRules"))
local UITheme = require(ReplicatedStorage:WaitForChild("AI_CORE_Shared"):WaitForChild("UITheme"))
local COLORS = UITheme.Colors
local Attr = Constants.PlayerAttr

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local gui = Instance.new("ScreenGui")
gui.Name = "AI_CORE_HUD"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = false
gui.Enabled = false -- visible seulement quand un jeu généré est actif
gui.Parent = playerGui

-- bulle : même surface que les fenêtres, taille calculée d'après le texte (UITheme.fitBubble)
local function makeLabel(parent, name, textSize, logo, logoSize)
	local label = Instance.new("TextLabel")
	label.Name = name
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.TextColor3 = COLORS.text
	label.Font = UITheme.Font
	label.Text = ""
	UITheme.stylePanel(label, 14)
	label.BackgroundTransparency = 0.08
	label.Parent = parent
	UITheme.fitBubble(label, { textSize = textSize, maxWidth = 620, logo = logo, logoSize = logoSize or 26 })
	return label
end

local function stack(parent, name, direction)
	local f = Instance.new("Frame")
	f.Name = name
	f.BackgroundTransparency = 1
	f.AutomaticSize = Enum.AutomaticSize.XY
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = direction
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 8)
	layout.Parent = f
	f.Parent = parent
	return f
end

-- bulle de la maquette : hauteur fixe au minimum, largeur selon le texte ; l'échelle vient de sa zone
local function bubble(parent, name, textSize, width, height)
	local label = Instance.new("TextLabel")
	label.Name = name
	label.Size = UDim2.fromOffset(width, height)
	label.AutomaticSize = Enum.AutomaticSize.XY
	label.TextColor3 = COLORS.text
	label.Font = UITheme.Font
	label.TextSize = textSize
	label.TextWrapped = true
	label.Text = ""
	UITheme.stylePanel(label, 14)
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(640, 200)
	limit.Parent = label
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 18), UDim.new(0, 18)
	pad.Parent = label
	label.Parent = parent
	return label
end

local function image(parent, id, size, position)
	if not id then
		return nil
	end
	local img = Instance.new("ImageLabel")
	img.Name = "Icon"
	img.BackgroundTransparency = 1
	img.Image = id
	img.ScaleType = Enum.ScaleType.Fit
	img.AnchorPoint = Vector2.new(0, 0.5)
	img.Size = UDim2.fromOffset(size, size)
	img.Position = position
	img.ZIndex = 3
	img.Parent = parent
	return img
end

-- en haut au centre : objectif, barre de progression, puis les consignes du moment
local top = stack(gui, "Top", Enum.FillDirection.Vertical)
top.AnchorPoint = Vector2.new(0.5, 0)
top.Position = UDim2.new(0.5, 0, 0, 8)
local objectiveLabel = bubble(top, "Objective", 26, 460, 58)
objectiveLabel.LayoutOrder = 1
local objectivePad = objectiveLabel:FindFirstChildOfClass("UIPadding")
objectivePad.PaddingLeft, objectivePad.PaddingRight = UDim.new(0, 64), UDim.new(0, 40)
-- le trophée déborde à gauche (le UIPadding décale les enfants : on le retranche)
image(objectiveLabel, UITheme.imageId("victoire"), 72, UDim2.new(0, -72, 0.5, 0))

local progressRow = Instance.new("Frame")
progressRow.Name = "ProgressRow"
progressRow.BackgroundTransparency = 1
progressRow.Size = UDim2.fromOffset(620, 40)
progressRow.LayoutOrder = 2
progressRow.Parent = top
local counterTrack, setCounterProgress = UITheme.progress(progressRow, COLORS.go, 24)
counterTrack.AnchorPoint = Vector2.new(0, 0.5)
counterTrack.Position = UDim2.fromScale(0, 0.5)
local counterLabel = bubble(progressRow, "Counter", 23, 104, 38)
counterLabel.AnchorPoint = Vector2.new(0.5, 0.5)
counterLabel.Position = UDim2.fromScale(0.5, 0.5)
counterLabel.ZIndex = 3

local statusLabel = bubble(top, "Status", 21, 0, 40) -- vagues, temps à tenir, argent (GameModes)
statusLabel.LayoutOrder = 3
statusLabel.Visible = false
local powersLabel = bubble(top, "Powers", 18, 0, 36)
powersLabel.LayoutOrder = 4
powersLabel.TextColor3 = COLORS.accent2
-- consigne du moment (couleur annoncée, question, « Ne bouge plus ! ») : à lire avant tout le reste
local bannerLabel = bubble(top, "Banner", 30, 0, 52)
bannerLabel.LayoutOrder = 5
bannerLabel.Visible = false
local BANNER_COLORS = { info = COLORS.steel, ok = Color3.fromRGB(30, 120, 70), danger = Color3.fromRGB(160, 35, 50) }

-- en haut à droite : une pastille par compteur, son icône déborde à gauche
local side = stack(gui, "Stats", Enum.FillDirection.Vertical)
side.AnchorPoint = Vector2.new(1, 0)
side.Position = UDim2.new(1, -14, 0, 10)
local sideLayout = side:FindFirstChildOfClass("UIListLayout")
sideLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
sideLayout.Padding = UDim.new(0, 10)

local function pill(name, order, iconName)
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.Size = UDim2.fromOffset(170, 56)
	frame.LayoutOrder = order
	UITheme.stylePanel(frame, 16)
	local value = Instance.new("TextLabel")
	value.Name = "Value"
	value.BackgroundTransparency = 1
	value.Position = UDim2.fromOffset(44, 0)
	value.Size = UDim2.new(1, -52, 1, 0)
	value.Font = UITheme.Font
	value.TextSize = 32
	value.TextColor3 = COLORS.text
	value.Text = ""
	value.Parent = frame
	local icon = image(frame, UITheme.imageId(iconName), 66, UDim2.new(0, -22, 0.5, 0))
	frame.Parent = side
	return value, icon
end

local function chip(name, order, color, textColor)
	local label = bubble(side, name, 20, 120, 32)
	label.LayoutOrder = order
	label.BackgroundColor3 = color
	label.TextColor3 = textColor
	label.Visible = false
	return label
end

local chronoLabel = pill("Chrono", 1, "chrono")
local recordLabel = chip("Record", 2, COLORS.panel, COLORS.muted)
local livesLabel = pill("Lives", 3, "vies")
local scoreLabel, scoreIcon = pill("Score", 4, "etincelles")
if scoreIcon then -- étoile : première image de la planche animée
	scoreIcon.Image = UITheme.Effects.star
	scoreIcon.ImageRectSize = Vector2.new(256, 256)
end
local comboLabel = chip("Combo", 5, COLORS.accent2, COLORS.ink)
local checkpointLabel = pill("Checkpoint", 6, "zone")

local topScale, sideScale = Instance.new("UIScale"), Instance.new("UIScale")
topScale.Parent, sideScale.Parent = top, side

-- messages courts : visibles même hors d'un jeu (ex. « ce joueur n'a pas encore de jeu »)
local toastGui = Instance.new("ScreenGui")
toastGui.Name = "AI_CORE_Toast"
toastGui.ResetOnSpawn = false
toastGui.DisplayOrder = 20
toastGui.Parent = playerGui
local toastLabel = makeLabel(toastGui, "Toast", 18)
toastLabel.Position = UDim2.fromScale(0.5, 0.26)
toastLabel.BackgroundColor3 = COLORS.steel
toastLabel.Visible = false
local winLabel = makeLabel(gui, "Win", 40, "victoire", 58)
winLabel.Position = UDim2.fromScale(0.5, 0.42)
winLabel.Visible = false
winLabel.TextColor3 = COLORS.ok
local winStroke = winLabel:FindFirstChildOfClass("UIStroke")
winStroke.Color = COLORS.ok -- liseré vert
winStroke.Thickness = 3
UITheme.popOnShow(winLabel, 0.6)
UITheme.popOnShow(toastLabel, 0.85)

-- boutons : « Rejouer » en bas à gauche, « Quitter » (rouge) en bas à droite
local replayButton = UITheme.depthButton(gui, "🔄 Rejouer", COLORS.off, {
	Name = "Replay",
	AnchorPoint = Vector2.new(0, 1),
}, { depth = 6, radius = 16, outline = 3 })
local leaveButton = UITheme.depthButton(gui, "✖️ Quitter", COLORS.stop, {
	Name = "Leave",
}, { depth = 6, radius = 16, outline = 3 })

-- le compteur d'objets « saute » quand il augmente (retour visuel immédiat)
local lastCollected = player:GetAttribute(Attr.Collected) or 0
player:GetAttributeChangedSignal(Attr.Collected):Connect(function()
	local value = player:GetAttribute(Attr.Collected) or 0
	if value > lastCollected then
		UITheme.pop(counterLabel, 1.25, 0.25)
	end
	lastCollected = value
end)

local remotes = ReplicatedStorage:WaitForChild(Constants.Remotes.Folder, 30)
local requestRemote = remotes and remotes:WaitForChild(Constants.Remotes.Request, 10)
local lastReplay = 0
replayButton.Activated:Connect(function()
	if not requestRemote or os.clock() - lastReplay < 1.5 then
		return
	end
	lastReplay = os.clock()
	requestRemote:FireServer("Restart", {})
end)
leaveButton.Activated:Connect(function()
	if not requestRemote or os.clock() - lastReplay < 1.5 then
		return
	end
	lastReplay = os.clock()
	requestRemote:FireServer("LeaveGame", {})
end)

-- « Retour au PC » : pendant un test lancé depuis le PC (attribut AIC_ReturnToPC posé par le
-- serveur). Dans le ScreenGui des messages, toujours actif : le bouton reste là même si le jeu
-- n'a pas d'objectif affiché, ou après « Quitter ».
local returnButton = UITheme.depthButton(toastGui, "Retour au PC", COLORS.accent, {
	Name = "ReturnToPC",
	AnchorPoint = Vector2.new(0, 1),
	Visible = false,
}, { icon = "code" })

-- Taille selon l'écran (1280 x 720 = 1). Tactile : joystick en bas à gauche et saut en bas à droite,
-- les boutons montent à gauche, l'un sous l'autre. Suit l'appareil en direct.
local UserInputService = game:GetService("UserInputService")
local function place()
	local camera = workspace.CurrentCamera
	local view = camera and camera.ViewportSize.X > 1 and camera.ViewportSize or Vector2.new(1280, 720)
	local k = math.clamp(math.min(view.X / 1280, view.Y / 720), 0.6, 1)
	topScale.Scale, sideScale.Scale = k, k
	local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	local width, height = math.floor(210 * k), math.max(44, math.floor(68 * k))
	for _, button in ipairs({ replayButton, leaveButton, returnButton }) do
		button.Size = UDim2.fromOffset(button == returnButton and width + 40 or width, height)
		button.TextSize = math.max(18, math.floor(30 * k))
	end
	leaveButton.AnchorPoint = Vector2.new(touch and 0 or 1, touch and 0 or 1)
	replayButton.AnchorPoint = Vector2.new(0, touch and 0 or 1)
	returnButton.AnchorPoint = Vector2.new(0, touch and 0 or 1)
	if touch then
		for i, button in ipairs({ replayButton, leaveButton, returnButton }) do
			button.Position = UDim2.new(0, 12, 0.24, (i - 1) * (height + 8))
		end
	else
		replayButton.Position = UDim2.new(0, 16, 1, -16)
		leaveButton.Position = UDim2.new(1, -16, 1, -16)
		returnButton.Position = UDim2.new(0, width + 32, 1, -16)
	end
end
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(place)
if workspace.CurrentCamera then
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(place)
end
place()

local function refreshReturn()
	returnButton.Visible = player:GetAttribute("AIC_ReturnToPC") == true
end
player:GetAttributeChangedSignal("AIC_ReturnToPC"):Connect(refreshReturn)
refreshReturn()
local lastReturn = 0
returnButton.Activated:Connect(function()
	local remote = ReplicatedStorage:FindFirstChild("AI_CORE_PC")
	if not remote or os.clock() - lastReturn < 1.5 then
		return
	end
	lastReturn = os.clock()
	remote:FireServer("Return")
end)

-- ------------------------------------------------------------------ objets ramassés (local)

local function indexSet(name)
	local set = {}
	local raw = player:GetAttribute(name)
	if type(raw) == "string" then
		for n in raw:gmatch("%d+") do
			set[tonumber(n)] = true
		end
	end
	return set
end

local TAKEN_BY_TAG = {
	[Constants.Tags.Collectible] = Attr.Taken,
	[Constants.Tags.Bonus] = Attr.Bonus,
	[Constants.Tags.PowerUp] = Attr.PowersTaken,
}

local function applyTaken()
	for tag, name in pairs(TAKEN_BY_TAG) do
		local set = indexSet(name)
		for _, part in ipairs(CollectionService:GetTagged(tag)) do
			if part:IsA("BasePart") then
				local taken = set[part:GetAttribute("AIC_Index")] == true
				part.Transparency = taken and 1 or 0
				local badge = part:FindFirstChild("Badge")
				if badge then
					badge.Enabled = not taken
				end
			end
		end
	end
end
for tag in pairs(TAKEN_BY_TAG) do
	CollectionService:GetInstanceAddedSignal(tag):Connect(function()
		task.defer(applyTaken)
	end)
end

-- ------------------------------------------------------------------ messages courts

-- toujours sous les bulles du haut : sur un petit écran, 26 % de la hauteur tombe dessus
local function placeToast()
	local bottom = gui.Enabled and top.Position.Y.Offset + top.AbsoluteSize.Y + 12 or 0
	toastLabel.Position = UDim2.new(0.5, 0, 0, math.max(bottom, toastGui.AbsoluteSize.Y * 0.26))
end
top:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeToast)
gui:GetPropertyChangedSignal("Enabled"):Connect(placeToast)
toastGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeToast)
placeToast()

local toastToken = 0
local toastWaiting = false -- reçu pendant la carte du but
local function showToast()
	local raw = player:GetAttribute(Attr.Toast)
	if type(raw) ~= "string" then
		toastLabel.Visible = false
		return
	end
	toastWaiting = player:GetAttribute(Attr.Brief) ~= nil
	if toastWaiting then
		return -- la carte du but d'abord : le message vient quand elle se ferme
	end
	local text = raw:match("^(.*)|[%d%.]+$") or raw -- suffixe : compteur ou horloge (os.clock)
	toastToken += 1
	local token = toastToken
	toastLabel.Text = text
	toastLabel.Visible = true
	task.delay(3.5, function()
		if token == toastToken then
			toastLabel.Visible = false
		end
	end)
end

-- ------------------------------------------------------------------ affichage

local function clock(seconds)
	return ("%02d:%02d"):format(seconds // 60, seconds % 60)
end

local function fmt(seconds)
	return (("%.1f s"):format(seconds):gsub("%.", ",")) -- virgule décimale
end

local function show(label, text)
	label.Visible = text ~= nil
	if text and label.Text ~= text then
		label.Text = text
	end
end

-- une pastille (ou une étiquette) n'apparaît que si elle a quelque chose à dire
local function showPill(value, text)
	value.Parent.Visible = text ~= nil
	if text then
		value.Text = text
	end
end

local function refreshStats()
	local chrono, lives, checkpoint, record
	local runStart = player:GetAttribute(Attr.RunStart)
	if type(runStart) == "number" then
		local finish = player:GetAttribute(Attr.FinishTime)
		local elapsed = type(finish) == "number" and finish or math.max(0, workspace:GetServerTimeNow() - runStart)
		chrono = clock(math.floor(elapsed))
		local best = player:GetAttribute(Attr.BestTime)
		if type(best) == "number" then
			record = "record " .. fmt(best)
		end
	end
	local left = player:GetAttribute(Attr.Lives)
	if type(left) == "number" and type(player:GetAttribute(Attr.MaxLives)) == "number" then
		lives = tostring(left)
	end
	local total = player:GetAttribute(Attr.CheckpointTotal)
	if type(total) == "number" and total > 0 then
		checkpoint = ("%d / %d"):format(player:GetAttribute(Attr.Checkpoint) or 0, total)
	end
	showPill(chronoLabel, chrono)
	show(recordLabel, record)
	showPill(livesLabel, lives)
	showPill(checkpointLabel, checkpoint)
	local score, combo = player:GetAttribute(Attr.Score) or 0, player:GetAttribute(Attr.Combo) or 1
	showPill(scoreLabel, score > 0 and UITheme.number(score) or nil)
	show(comboLabel, score > 0 and combo > 1 and ("x%d Combo !"):format(combo) or nil)

	local powers = {}
	for kind, untilTime in (player:GetAttribute(Attr.Powers) or ""):gmatch("(%a+)=([%d%.]+)") do
		local power, ends = ProgressRules.POWERS[kind], tonumber(untilTime) or 0
		if power then
			local seconds = math.ceil(ends - workspace:GetServerTimeNow())
			table.insert(
				powers,
				ends > 0 and ("%s %s %d s"):format(power.emoji, power.name, math.max(seconds, 0))
					or ("%s %s"):format(power.emoji, power.name)
			)
		end
	end
	show(powersLabel, #powers > 0 and table.concat(powers, "    ") or nil)
end

local wonShown, winToken = false, 0
local function refresh()
	local objective = player:GetAttribute(Attr.Objective)
	gui.Enabled = type(objective) == "string"
	if not gui.Enabled then
		return
	end
	local editing = player:GetAttribute(Attr.Editing) == true -- le créateur modifie : ni but ni compteurs
	top.Visible = not editing and player:GetAttribute(Attr.Won) ~= true -- l'écran de fin prend la place
	side.Visible = top.Visible
	replayButton.Visible = not editing
	local required = player:GetAttribute(Attr.Required) or 0
	local collected = player:GetAttribute(Attr.Collected) or 0
	objectiveLabel.Text = objective
	local bonusTotal = player:GetAttribute(Attr.BonusTotal) or 0
	local parts = {}
	if required > 0 then
		table.insert(parts, ("%d / %d"):format(collected, required))
	end
	if bonusTotal > 0 then
		local found = 0
		for _ in pairs(indexSet(Attr.Bonus)) do
			found += 1
		end
		table.insert(parts, ("⭐ %d / %d"):format(found, bonusTotal))
	end
	local status = player:GetAttribute(Attr.Status)
	statusLabel.Text = type(status) == "string" and status or ""
	statusLabel.Visible = statusLabel.Text ~= ""
	counterLabel.Text = table.concat(parts, "     ")
	counterLabel.Visible = #parts > 0
	progressRow.Visible = #parts > 0
	counterTrack.Visible = required > 0
	setCounterProgress(required > 0 and collected / required or 0)
	refreshStats()
	local won = player:GetAttribute(Attr.Won) == true
	local kind, banner = (player:GetAttribute(Attr.Banner) or ""):match("^(%l+)|(.+)$")
	bannerLabel.Visible = banner ~= nil and not won
	if banner then
		bannerLabel.Text = banner
		bannerLabel.BackgroundColor3 = BANNER_COLORS[kind] or COLORS.steel
	end
	if won and not wonShown then
		UITheme.play("Win") -- victoire posée par le serveur : résultat confirmé
		UITheme.burst(gui, 40)
		winLabel.Visible = true
		winToken += 1
		local token = winToken
		task.delay(1.4, function() -- laisse la place à l'écran de fin (AI_CORE_Progress)
			if token == winToken then
				winLabel.Visible = false
			end
		end)
	elseif not won then
		winToken += 1
		winLabel.Visible = false
	end
	wonShown = won
	local finish = player:GetAttribute(Attr.FinishTime)
	winLabel.Text = type(finish) == "number" and ("Victoire ! " .. fmt(finish)) or "Victoire !"
end

for _, name in pairs(Attr) do
	player:GetAttributeChangedSignal(name):Connect(function()
		if name == Attr.Taken or name == Attr.Bonus or name == Attr.PowersTaken then
			applyTaken()
		elseif name == Attr.Toast or (name == Attr.Brief and toastWaiting) then
			showToast()
		end
		refresh()
	end)
end

-- le chrono avance à l'écran (le temps officiel est calculé par le serveur à la victoire)
local accumulator = 0
RunService.Heartbeat:Connect(function(dt)
	accumulator += dt
	if accumulator < 0.1 or not gui.Enabled or not (chronoLabel.Parent.Visible or powersLabel.Visible) then
		return
	end
	accumulator = 0
	refreshStats()
end)

refresh()
applyTaken()
