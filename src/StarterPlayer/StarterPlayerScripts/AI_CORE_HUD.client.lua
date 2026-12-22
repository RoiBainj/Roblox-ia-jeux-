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
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Constants = require(ReplicatedStorage:WaitForChild("AI_CORE_Shared"):WaitForChild("Constants"))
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

local function makeLabel(name, position, size, maxText)
	local label = Instance.new("TextLabel")
	label.Name = name
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.Position = position
	label.Size = size
	label.TextColor3 = COLORS.text
	label.Font = UITheme.MediumFont
	label.TextScaled = true
	label.Parent = gui
	UITheme.stylePanel(label, 12) -- même surface que les fenêtres
	label.BackgroundTransparency = 0.08
	local constraint = Instance.new("UITextSizeConstraint")
	constraint.MaxTextSize = maxText or 22
	constraint.Parent = label
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft, padding.PaddingRight = UDim.new(0, 14), UDim.new(0, 14)
	padding.PaddingTop, padding.PaddingBottom = UDim.new(0, 2), UDim.new(0, 3)
	padding.Parent = label
	return label
end

local objectiveLabel = makeLabel("Objective", UDim2.fromScale(0.5, 0.02), UDim2.fromScale(0.5, 0.06))
local counterLabel = makeLabel("Counter", UDim2.fromScale(0.5, 0.09), UDim2.fromScale(0.25, 0.06))
local statsLabel = makeLabel("Stats", UDim2.fromScale(0.5, 0.16), UDim2.fromScale(0.36, 0.045), 18)
statsLabel.Font = UITheme.MonoFont -- chrono / vies / contrôles : chiffres alignés
statsLabel.TextColor3 = COLORS.muted
objectiveLabel.Font = UITheme.Font
-- messages courts : visibles même hors d'un jeu (ex. « ce joueur n'a pas encore de jeu »)
local toastGui = Instance.new("ScreenGui")
toastGui.Name = "AI_CORE_Toast"
toastGui.ResetOnSpawn = false
toastGui.DisplayOrder = 20
toastGui.Parent = playerGui
local toastLabel = makeLabel("Toast", UDim2.fromScale(0.5, 0.22), UDim2.fromScale(0.42, 0.055), 20)
toastLabel.Parent = toastGui
toastLabel.BackgroundColor3 = COLORS.steel
toastLabel.Visible = false
local winLabel = makeLabel("Win", UDim2.fromScale(0.5, 0.4), UDim2.fromScale(0.4, 0.15), 40)
winLabel.Text = "Victoire !"
winLabel.Visible = false
winLabel.Font = UITheme.Font
winLabel.TextColor3 = COLORS.ok
local winStroke = winLabel:FindFirstChildOfClass("UIStroke")
winStroke.Color = COLORS.ok -- liseré vert
winStroke.Thickness = 2
UITheme.popOnShow(winLabel, 0.6)
UITheme.popOnShow(toastLabel, 0.85)

-- boutons (au-dessus du bouton « AI Studio ») ; « Rejouer » = action principale, « Quitter » secondaire
local replayButton = UITheme.depthButton(gui, "Rejouer", COLORS.accent, {
	Name = "Replay",
	AnchorPoint = Vector2.new(0, 1),
	Position = UDim2.new(0, 12, 1, -56),
	Size = UDim2.fromOffset(110, 36),
	TextSize = 14,
}, { icon = "replay" })
local leaveButton = UITheme.depthButton(gui, "Quitter", COLORS.steel, {
	Name = "Leave",
	AnchorPoint = Vector2.new(0, 1),
	Position = UDim2.new(0, 128, 1, -56),
	Size = UDim2.fromOffset(110, 36),
	TextSize = 14,
}, { icon = "exit" })

-- icônes en tête des étiquettes (absentes tant que les images ne sont pas importées)
UITheme.labelIcon(objectiveLabel, "target", { size = 22, color = COLORS.accent })
UITheme.labelIcon(counterLabel, "gem", { size = 20, color = COLORS.accent2 })
UITheme.labelIcon(statsLabel, "timer", { size = 16, color = COLORS.muted })
UITheme.labelIcon(winLabel, "trophy", { size = 40, color = COLORS.ok, gap = 12 })

-- Mobile : le joystick tactile occupe le bas gauche. On remonte les boutons au milieu de l'écran
-- (côté gauche), hors de la zone du pouce, avec des cibles plus grandes.
local UserInputService = game:GetService("UserInputService")
if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
	replayButton.AnchorPoint = Vector2.new(0, 0)
	replayButton.Position = UDim2.new(0, 12, 0.3, 0)
	replayButton.Size = UDim2.fromOffset(120, 44)
	leaveButton.AnchorPoint = Vector2.new(0, 0)
	leaveButton.Position = UDim2.new(0, 12, 0.3, 52)
	leaveButton.Size = UDim2.fromOffset(120, 44)
end

-- le compteur d'objets « saute » quand il augmente (retour visuel immédiat)
-- et une barre fine montre ce qu'il reste à trouver
local counterTrack, setCounterProgress = UITheme.progress(counterLabel, COLORS.accent2, 3)
counterTrack.AnchorPoint = Vector2.new(0, 1)
counterTrack.Position = UDim2.new(0, 0, 1, 4) -- au ras du bord : le texte garde sa taille sur téléphone
local counterPad = counterLabel:FindFirstChildOfClass("UIPadding")
counterPad.PaddingTop, counterPad.PaddingBottom = UDim.new(0, 2), UDim.new(0, 5)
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
	Position = UDim2.new(0, 244, 1, -56),
	Size = UDim2.fromOffset(140, 36),
	TextSize = 14,
	Visible = false,
}, { icon = "studio" })
if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
	returnButton.AnchorPoint = Vector2.new(0, 0)
	returnButton.Position = UDim2.new(0, 12, 0.3, 104)
	returnButton.Size = UDim2.fromOffset(140, 44)
end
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

local function takenSet()
	local set = {}
	local raw = player:GetAttribute(Attr.Taken)
	if type(raw) == "string" then
		for n in raw:gmatch("%d+") do
			set[tonumber(n)] = true
		end
	end
	return set
end

local function applyTaken()
	local set = takenSet()
	for _, part in ipairs(CollectionService:GetTagged(Constants.Tags.Collectible)) do
		if part:IsA("BasePart") then
			part.Transparency = set[part:GetAttribute("AIC_Index")] and 1 or 0
		end
	end
end
CollectionService:GetInstanceAddedSignal(Constants.Tags.Collectible):Connect(function()
	task.defer(applyTaken)
end)

-- ------------------------------------------------------------------ ambiance du décor (local)

local defaultClock = Lighting.ClockTime
local AMBIENCE = { Space = 0, Night = 0.5 }
local function applyTheme()
	local theme = player:GetAttribute(Attr.Theme)
	Lighting.ClockTime = AMBIENCE[theme] or defaultClock
end

-- ------------------------------------------------------------------ messages courts

local toastToken = 0
local function showToast()
	local raw = player:GetAttribute(Attr.Toast)
	if type(raw) ~= "string" then
		toastLabel.Visible = false
		return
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

local function fmt(seconds)
	return ("%.1f s"):format(seconds)
end

local function statsText()
	local parts = {}
	local runStart = player:GetAttribute(Attr.RunStart)
	if type(runStart) == "number" then
		local finish = player:GetAttribute(Attr.FinishTime)
		local elapsed = type(finish) == "number" and finish or math.max(0, workspace:GetServerTimeNow() - runStart)
		local chrono = "Chrono " .. fmt(elapsed)
		local best = player:GetAttribute(Attr.BestTime)
		if type(best) == "number" then
			chrono ..= " (record " .. fmt(best) .. ")"
		end
		table.insert(parts, chrono)
	end
	local lives, maxLives = player:GetAttribute(Attr.Lives), player:GetAttribute(Attr.MaxLives)
	if type(lives) == "number" and type(maxLives) == "number" then
		table.insert(parts, ("Vies %d/%d"):format(lives, maxLives))
	end
	local total = player:GetAttribute(Attr.CheckpointTotal)
	if type(total) == "number" and total > 0 then
		table.insert(parts, ("Contrôle %d/%d"):format(player:GetAttribute(Attr.Checkpoint) or 0, total))
	end
	return table.concat(parts, "  ·  ")
end

local function refresh()
	local objective = player:GetAttribute(Attr.Objective)
	gui.Enabled = type(objective) == "string"
	if not gui.Enabled then
		return
	end
	local required = player:GetAttribute(Attr.Required) or 0
	local collected = player:GetAttribute(Attr.Collected) or 0
	objectiveLabel.Text = objective
	counterLabel.Text = required > 0 and ("Objets : %d / %d"):format(collected, required) or ""
	counterLabel.Visible = required > 0
	setCounterProgress(required > 0 and collected / required or 0)
	local stats = statsText()
	statsLabel.Text = stats
	statsLabel.Visible = stats ~= ""
	local won = player:GetAttribute(Attr.Won) == true
	if won and not winLabel.Visible then
		UITheme.play("Win") -- victoire posée par le serveur : résultat confirmé
		UITheme.burst(gui, 40)
	end
	winLabel.Visible = won
	local finish = player:GetAttribute(Attr.FinishTime)
	winLabel.Text = type(finish) == "number" and ("Victoire ! " .. fmt(finish)) or "Victoire !"
end

for _, name in pairs(Attr) do
	player:GetAttributeChangedSignal(name):Connect(function()
		if name == Attr.Taken then
			applyTaken()
		elseif name == Attr.Theme then
			applyTheme()
		elseif name == Attr.Toast then
			showToast()
		end
		refresh()
	end)
end

-- le chrono avance à l'écran (le temps officiel est calculé par le serveur à la victoire)
local accumulator = 0
RunService.Heartbeat:Connect(function(dt)
	accumulator += dt
	if accumulator < 0.1 or not gui.Enabled or not statsLabel.Visible then
		return
	end
	accumulator = 0
	statsLabel.Text = statsText()
end)

refresh()
applyTaken()
applyTheme()
