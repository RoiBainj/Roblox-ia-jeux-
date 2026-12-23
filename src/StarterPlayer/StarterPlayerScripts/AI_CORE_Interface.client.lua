--!nonstrict
--[[
	AI_CORE_Interface — conversation pour créer un jeu + suivi de génération.

	Le moins de gestes possible : toucher une idée (ou écrire quelques mots + Entrée) lance la
	génération, puis un gros bouton « Jouer » apparaît. Les messages et suggestions suivants
	modifient le jeu (une conversation = un jeu). Les anciennes conversations sont dans
	« Historique », ce que l'assistant sait construire dans « Catalogue ».

	Le client n'envoie que des ACTIONS simples (Chat / ListChats / LoadChat / Catalog / Cancel / Resume) via
	AI_Request et affiche ce que le serveur renvoie sur AI_Update. Il ne décide de rien : le serveur
	valide le texte, vérifie l'autorisation et la propriété des conversations et des demandes.
	Aucun secret ici.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Config = require(Shared:WaitForChild("Config"))
local UITheme = require(Shared:WaitForChild("UITheme"))
local DevOS = Shared:WaitForChild("DevOS")
local AppRegistry = require(DevOS:WaitForChild("AppRegistry"))
local WindowManager = require(DevOS:WaitForChild("WindowManager"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local remotes = ReplicatedStorage:WaitForChild(Constants.Remotes.Folder, 30)
if not remotes then
	return -- le serveur n'a pas démarré le AI CORE : pas d'interface
end
local requestRemote = remotes:WaitForChild(Constants.Remotes.Request)
local updateRemote = remotes:WaitForChild(Constants.Remotes.Update)

local COLORS = UITheme.Colors -- palette commune (UITheme)

local STATUS_TEXT = {
	Pending = { "en attente", COLORS.muted },
	Running = { "en cours", COLORS.accent },
	Completed = { "terminé", COLORS.ok },
	NeedsReview = { "à revoir", COLORS.warn },
	Failed = { "échec", COLORS.danger },
	Cancelled = { "annulé", COLORS.muted },
}

local STATE_SUMMARY = {
	Completed = "Ton jeu est prêt !",
	NeedsReview = "Ton jeu est prêt, avec quelques réserves.",
	Failed = "La génération a échoué.",
	Cancelled = "Génération annulée.",
	Running = "Je construis ton jeu...",
	Pending = "Demande envoyée...",
}

local GREETING =
	"Une idée, même en deux mots, et je construis ton jeu. Touche une idée en dessous, ou écris la tienne : « zombies », « course dans la glace »..."

-- idées de départ, puis modifications : un clic suffit, le texte part tel quel
local SURPRISE = "Surprends-moi !"
local STARTERS = {
	SURPRISE,
	"Zombies",
	"Tour avec lave qui monte",
	"Défense de base",
	"1, 2, 3 soleil",
	"Simulateur d'animaux",
	"Course",
	"Pont de verre",
	"Hôtel hanté",
	"Catastrophes",
	"Jeu de tir",
	"Ma ferme",
	"Football",
	"Quiz",
	"Évasion de prison",
	"Livraison de pizzas",
	"Jeu des couleurs",
	"Sol qui s'effondre",
	"Balai tournant",
	"Labyrinthe hanté",
	"Simulateur",
	"Arène avec un boss",
	"Chasse au trésor",
	"Parcours de glace",
	"Survie",
}
local MODIFIERS = {
	"Plus difficile",
	"Plus facile",
	"Plus long",
	"Ajoute des zombies",
	"Ajoute un boss",
	"Ajoute un chrono",
	"Mets 3 vies",
	"Décor glace",
	"Décor nuit",
	"Décor jungle",
	"Autre version",
}

-- ------------------------------------------------------------------ construction de l'interface

local gui = Instance.new("ScreenGui")
gui.Name = "AI_CORE_Interface"
gui.ResetOnSpawn = false
gui.DisplayOrder = 10
gui.Parent = playerGui

local function corner(parent, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius or 8)
	c.Parent = parent
end

local function label(parent, props)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = UITheme.BodyFont
	l.TextColor3 = COLORS.text
	l.TextSize = 15
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextYAlignment = Enum.TextYAlignment.Top
	l.TextWrapped = true
	for k, v in pairs(props) do
		l[k] = v
	end
	l.Parent = parent
	return l
end

-- bouton en relief : accent = action principale, steel = secondaire
local function button(parent, text, color, props, icon)
	return UITheme.depthButton(parent, text, color, props, icon and { icon = icon } or nil)
end

-- largeur d'un bouton à logo : marges + logo + écart + texte
local function iconWidth(text, iconSize)
	return math.ceil(UITheme.textWidth(text, 13, UITheme.Font)) + (iconSize or 24) + 36
end

local function padded(frame, top, side)
	local p = Instance.new("UIPadding")
	p.PaddingTop, p.PaddingBottom = UDim.new(0, top), UDim.new(0, top)
	p.PaddingLeft, p.PaddingRight = UDim.new(0, side), UDim.new(0, side)
	p.Parent = frame
end

local function scrollList(parent, position, size, gap)
	local s = Instance.new("ScrollingFrame")
	s.Position = position
	s.Size = size
	s.CanvasSize = UDim2.fromOffset(0, 0)
	s.AutomaticCanvasSize = Enum.AutomaticSize.Y
	UITheme.styleField(s, 10)
	UITheme.styleScroll(s)
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, gap or 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = s
	padded(s, 10, 10)
	s.Parent = parent
	return s, layout
end

-- Le panneau s'ouvre désormais dans le bureau DevOS (app « Assistant IA »), au PC du studio :
-- plus de bouton flottant.
local UserInputService = game:GetService("UserInputService")
local TOUCH_ONLY = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

local panel = Instance.new("Frame")
panel.Name = "Panel"
-- à droite, sous la liste des joueurs : ne chevauche ni le chat (haut gauche) ni le bouton (bas gauche)
panel.AnchorPoint = Vector2.new(1, 0)
panel.Position = UDim2.new(1, -12, 0, 100)
panel.Size = UDim2.new(0.42, 0, 1, -112)
panel.Visible = false
panel.Parent = gui
UITheme.stylePanel(panel, 14)
local sizeLimit = Instance.new("UISizeConstraint")
sizeLimit.MinSize = Vector2.new(340, 584)
sizeLimit.MaxSize = Vector2.new(520, 800)
sizeLimit.Parent = panel
-- petits écrans (téléphone en paysage ≈ 375 px de haut) : le panneau doit tenir en entier,
-- on le réduit proportionnellement au lieu de le laisser déborder
local panelScale = Instance.new("UIScale")
panelScale.Parent = panel
local PANEL_MIN_H = sizeLimit.MinSize.Y
local function fitPanel()
	if panel.Parent ~= gui then
		-- dans une fenêtre DevOS : le panneau la remplit, réduit si elle est moins haute que lui.
		-- La UIScale réduit aussi le panneau lui-même : sa taille est agrandie d'autant.
		local h = panel.Parent.AbsoluteSize.Y
		if h <= 0 then
			return
		end
		-- hauteur en unités du panneau : on retire les réductions (UIScale) déjà appliquées
		-- au-dessus de lui, sinon le bureau DevOS réduit deux fois sur téléphone
		local above, node = 1, panel.Parent
		while node do
			local s = node:FindFirstChildOfClass("UIScale")
			if s then
				above *= s.Scale
			end
			node = node.Parent
		end
		local s = math.clamp(h / above / PANEL_MIN_H, 0.55, 1)
		panelScale.Scale = s
		panel.AnchorPoint = Vector2.zero
		panel.Position = UDim2.new()
		panel.Size = UDim2.fromScale(1 / s, 1 / s)
		return
	end
	local h = gui.AbsoluteSize.Y
	if h <= 0 then
		return
	end
	local top = TOUCH_ONLY and 8 or 100
	panel.Position = UDim2.new(1, -12, 0, top)
	panelScale.Scale = math.clamp((h - top - 12) / sizeLimit.MinSize.Y, 0.55, 1)
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitPanel)
task.defer(fitPanel)
padded(panel, 14, 14)

-- en-tête : la mascotte (elle change de pose selon ce que fait l'IA, et réagit au clic) + titre
local mascotButton = Instance.new("TextButton")
mascotButton.Name = "Mascot"
mascotButton.BackgroundTransparency = 1
mascotButton.Text = ""
mascotButton.Position = UDim2.fromOffset(0, -6)
mascotButton.Size = UDim2.fromOffset(42, 42)
mascotButton.Parent = panel
local mascot = UITheme.icon("robot", 42)
local pose = "robot"
local function setPose(name)
	if mascot and pose ~= name then
		pose = name
		mascot.Image = UITheme.imageId(name)
		UITheme.animateIcon(mascot, name)
	end
end
if mascot then
	mascot.AnchorPoint = Vector2.new(0.5, 0.5)
	mascot.Position = UDim2.fromScale(0.5, 0.5)
	mascot.Parent = mascotButton
	-- cliquer sur le robot : il fait son numéro, puis reprend sa pose
	local POSES = { "robot", "robot-fete", "robot-pense", "robot-code" }
	local clicks = 0
	mascotButton.Activated:Connect(function()
		clicks += 1
		local token = clicks
		local shown = POSES[clicks % #POSES + 1]
		mascot.Image = UITheme.imageId(shown)
		UITheme.play("Press", 1 + (clicks % #POSES) * 0.12)
		UITheme.animateIcon(mascot, shown, 3)
		task.delay(1.6, function()
			if token == clicks then
				mascot.Image = UITheme.imageId(pose)
			end
		end)
	end)
	-- poses chargées d'avance : pas de clignotement au premier changement
	task.spawn(function()
		local ids = {}
		for _, name in ipairs(POSES) do
			table.insert(ids, UITheme.imageId(name))
		end
		game:GetService("ContentProvider"):PreloadAsync(ids)
	end)
end
label(panel, {
	Text = "AI Studio",
	Font = UITheme.Font,
	TextSize = 20,
	Position = UDim2.fromOffset(50, 7),
	Size = UDim2.new(0.5, 0, 0, 20),
})
local headerMeta = label(panel, {
	Text = "une idée = un jeu",
	Font = UITheme.MonoFont,
	TextSize = 13,
	TextColor3 = COLORS.faint,
	TextXAlignment = Enum.TextXAlignment.Right,
	Position = UDim2.new(0.4, 0, 0, 10),
	Size = UDim2.new(0.6, 0, 0, 16),
	TextTruncate = Enum.TextTruncate.AtEnd,
	TextWrapped = false,
})

-- rangée d'onglets de même largeur, logo au-dessus du texte
local function topTab(index, text, color, icon)
	return UITheme.depthButton(panel, text, color, {
		Position = UDim2.new((index - 1) / 3, index > 1 and 2 or 0, 0, 40),
		Size = UDim2.new(1 / 3, -4, 0, 47),
		TextSize = 13,
	}, { icon = icon, iconSize = 26, stack = true })
end
local newButton = topTab(1, "Nouveau", COLORS.steel, "etincelles")
local historyButton = topTab(2, "Historique", COLORS.steel, "discussion")
local catalogButton = topTab(3, "Catalogue", COLORS.steel, "liste")

local divider = Instance.new("Frame")
divider.BackgroundColor3 = COLORS.border
divider.BackgroundTransparency = 0.4
divider.BorderSizePixel = 0
divider.Position = UDim2.fromOffset(0, 93)
divider.Size = UDim2.new(1, 0, 0, 1)
divider.Parent = panel

-- transcript de la conversation
-- du bas vers le haut : saisie, suggestions, suivi + bouton Jouer ; la conversation prend le reste
local COMPOSER_H, CHIPS_H, STATUS_H, GAP = 46, 102, 80, 8
local CHIPS_BOTTOM = COMPOSER_H + GAP
local STATUS_BOTTOM = CHIPS_BOTTOM + CHIPS_H + GAP
local CHAT_TOP = 102
local CHAT_SIZE = UDim2.new(1, 0, 1, -(CHAT_TOP + STATUS_BOTTOM + STATUS_H + GAP))
local chatScroll = scrollList(panel, UDim2.fromOffset(0, CHAT_TOP), CHAT_SIZE, 10)
chatScroll.BackgroundTransparency = 1 -- le transcript se lit directement sur la fenêtre
chatScroll:FindFirstChildOfClass("UIStroke").Enabled = false
chatScroll:FindFirstChildOfClass("UIPadding").PaddingLeft = UDim.new(0, 0)

-- liste des conversations passées (par-dessus le transcript)
local historyFrame = scrollList(panel, UDim2.fromOffset(0, CHAT_TOP), CHAT_SIZE, 4)
historyFrame.Visible = false
historyFrame.ZIndex = 5

-- catalogue (par-dessus le transcript, comme l'historique)
local catalogFrame = historyFrame:Clone()
catalogFrame.Name = "Catalog"
catalogFrame.Parent = panel

-- suggestions cliquables
local chips = Instance.new("ScrollingFrame")
chips.BackgroundTransparency = 1
chips.BorderSizePixel = 0
chips.AnchorPoint = Vector2.new(0, 1)
chips.Position = UDim2.new(0, 0, 1, -CHIPS_BOTTOM)
chips.Size = UDim2.new(1, 0, 0, CHIPS_H)
chips.ScrollBarThickness = 0
chips.ScrollBarImageTransparency = 1 -- sinon un trait blanc reste visible, même à 0
chips.ScrollingDirection = Enum.ScrollingDirection.Y
chips.CanvasSize = UDim2.fromOffset(0, 0)
chips.AutomaticCanvasSize = Enum.AutomaticSize.Y
chips.Parent = panel
local chipsLayout = Instance.new("UIListLayout")
chipsLayout.FillDirection = Enum.FillDirection.Horizontal
chipsLayout.Wraps = true -- tout se voit d'un coup, sans faire défiler
chipsLayout.Padding = UDim.new(0, 5)
chipsLayout.SortOrder = Enum.SortOrder.LayoutOrder
chipsLayout.Parent = chips
padded(chips, 1, 1) -- filets et survol non rognés

-- saisie sur une ligne : Entrée ou « Créer » envoie
local composer = Instance.new("Frame")
composer.AnchorPoint = Vector2.new(0, 1)
composer.Position = UDim2.fromScale(0, 1)
composer.Size = UDim2.new(1, 0, 0, COMPOSER_H)
composer.Parent = panel
UITheme.styleField(composer, 12)
local composerStroke = composer:FindFirstChildOfClass("UIStroke")
composerStroke.Transparency = 0

local input = Instance.new("TextBox")
input.BackgroundTransparency = 1
input.ClearTextOnFocus = false
input.MultiLine = false
input.ClipsDescendants = true
input.Font = UITheme.BodyFont
input.TextSize = 15
input.TextColor3 = COLORS.text
input.PlaceholderColor3 = COLORS.faint
input.PlaceholderText = "Ton idée en quelques mots…"
input.TextXAlignment = Enum.TextXAlignment.Left
input.TextYAlignment = Enum.TextYAlignment.Center
input.Text = ""
input.Position = UDim2.fromOffset(12, 0)
input.Size = UDim2.new(1, -(iconWidth("Envoyer", 40) + 28), 1, 0)
input.Parent = composer
-- le cadre s'éclaire quand on écrit
input.Focused:Connect(function()
	UITheme.tween(composerStroke, 0.15, { Color = COLORS.accent })
end)
input.FocusLost:Connect(function()
	UITheme.tween(composerStroke, 0.2, { Color = COLORS.border })
end)

-- ce logo est une barre très large : affiché plus grand que les autres
local sendButton = UITheme.depthButton(composer, "Envoyer", COLORS.accent, {
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -8, 0.5, 0),
	Size = UDim2.fromOffset(iconWidth("Envoyer", 40), 32),
	TextSize = 13,
	Font = UITheme.Font,
}, { icon = "envoyer", iconSize = 40 })

-- suivi : une phrase, une barre, puis « Jouer »
local statusArea = Instance.new("Frame")
statusArea.BackgroundTransparency = 1
statusArea.AnchorPoint = Vector2.new(0, 1)
statusArea.Position = UDim2.new(0, 0, 1, -STATUS_BOTTOM)
statusArea.Size = UDim2.new(1, 0, 0, STATUS_H)
statusArea.Parent = panel
local summaryLabel = label(statusArea, {
	Text = "",
	TextSize = 14,
	Position = UDim2.fromOffset(2, 0),
	Size = UDim2.new(1, -2, 0, 18),
	TextTruncate = Enum.TextTruncate.AtEnd,
	TextWrapped = false,
})
-- avancement : étapes terminées / étapes prévues
local stepTrack, setStepProgress = UITheme.progress(statusArea, COLORS.accent, 8)
stepTrack.Position = UDim2.fromOffset(0, 22)
stepTrack.Visible = false

local actions = Instance.new("Frame")
actions.BackgroundTransparency = 1
actions.Position = UDim2.fromOffset(0, 38)
actions.Size = UDim2.new(1, 0, 0, 40)
actions.Parent = statusArea
local actionsLayout = Instance.new("UIListLayout")
actionsLayout.FillDirection = Enum.FillDirection.Horizontal
actionsLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
actionsLayout.Padding = UDim.new(0, 6)
actionsLayout.SortOrder = Enum.SortOrder.LayoutOrder
actionsLayout.Parent = actions

-- Jouer : quitte le PC et lance le jeu construit (« Retour au PC » dans le HUD pour revenir)
local testButton = button(actions, "Jouer", COLORS.accent, {
	Size = UDim2.fromOffset(120, 38),
	TextSize = 18,
	LayoutOrder = 0,
	Visible = false,
}, "game")
local fill = Instance.new("UIFlexItem") -- prend toute la place laissée par les autres boutons
fill.FlexMode = Enum.UIFlexMode.Fill
fill.Parent = testButton
-- Publier : ouvre l'app BloxHub sur le formulaire de publication du jeu construit
local publishButton = button(actions, "Publier", COLORS.steel, {
	Size = UDim2.fromOffset(iconWidth("Publier"), 38),
	TextSize = 13,
	LayoutOrder = 1,
	Visible = false,
}, "fusee")
local cancelButton = button(actions, "Annuler", COLORS.steel, {
	Size = UDim2.fromOffset(UITheme.hasIcon("stop") and 96 or 78, 38),
	TextSize = 13,
	LayoutOrder = 2,
}, "stop")

-- ------------------------------------------------------------------ état local

local currentChat = nil -- conversationId courant (nil = nouveau jeu)
local currentRequestId = nil
local currentState = nil
local lastActionAt = 0

local function isActive(state)
	return state == "Pending" or state == "Running"
end

local function canResume(state)
	return state == "Failed" or state == "NeedsReview"
end

local hasBuilt = false -- la conversation courante a déjà produit un jeu : suggestions = modifications
local lastBuilt = {} -- mécaniques du dernier jeu construit : on ne propose pas de les ajouter à nouveau
local CHIP_MECHANIC = { ["Ajoute un chrono"] = "Timer", ["Ajoute des zombies"] = "Zombies", ["Mets 3 vies"] = "Lives" }

local function refreshControls()
	local active = isActive(currentState)
	sendButton.Active = not active
	sendButton:SetAttribute("Disabled", active) -- face estompée, pas d'enfoncement, son d'échec au clic
	testButton.Visible = hasBuilt and not active
	publishButton.Visible = hasBuilt and not active
	cancelButton.Visible = currentRequestId ~= nil and (active or canResume(currentState))
	cancelButton.Text = canResume(currentState) and "Reprendre" or "Annuler"
	cancelButton.BackgroundColor3 = canResume(currentState) and COLORS.warn or COLORS.steel
	local state = currentState and (STATUS_TEXT[currentState] or STATUS_TEXT.Pending)[1]
	headerMeta.Text = (currentChat and "ton jeu" or "nouveau jeu") .. (state and (" · " .. state) or "")
end

-- transcript ----------------------------------------------------------------

local chatOrder = 0
local function clearChat()
	for _, child in ipairs(chatScroll:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	chatOrder = 0
end

-- descend au dernier message, et y reste pendant que sa bulle prend sa taille finale
local followUntil = 0
local function stickToEnd()
	if os.clock() < followUntil then
		chatScroll.CanvasPosition = Vector2.new(0, math.max(0, chatScroll.AbsoluteCanvasSize.Y))
	end
end
chatScroll:GetPropertyChangedSignal("AbsoluteCanvasSize"):Connect(stickToEnd)
local function scrollToEnd()
	followUntil = os.clock() + 0.5
	task.defer(stickToEnd)
end

-- trois points qui sautent pendant que l'assistant prépare sa réponse
local typingRow = nil
local function setTyping(on)
	if typingRow then
		typingRow:Destroy()
		typingRow = nil
	end
	if not on then
		return
	end
	local row = Instance.new("Frame")
	row.Name = "Typing"
	row.BackgroundTransparency = 1
	row.Size = UDim2.new(1, 0, 0, 28)
	row.LayoutOrder = 1e6 -- toujours sous le dernier message
	row.Parent = chatScroll
	typingRow = row
	local thinker = UITheme.icon("robot-pense", 26)
	if thinker then
		thinker.Parent = row
	end
	local dots = {}
	for i = 1, 3 do
		local dot = Instance.new("Frame")
		dot.Size = UDim2.fromOffset(7, 7)
		dot.Position = UDim2.fromOffset(36 + (i - 1) * 12, 12)
		dot.BackgroundColor3 = COLORS.accent
		dot.BorderSizePixel = 0
		dot.Parent = row
		corner(dot, 4)
		dots[i] = dot
	end
	task.spawn(function()
		local started = os.clock()
		while typingRow == row and os.clock() - started < 20 do -- garde-fou : réponse perdue
			for i, dot in ipairs(dots) do
				local wave = math.max(0, math.sin((os.clock() - started) * 7 - i * 0.9))
				dot.Position = UDim2.fromOffset(36 + (i - 1) * 12, 12 - wave * 6)
			end
			task.wait()
		end
		if typingRow == row then
			setTyping(false)
		end
	end)
	scrollToEnd()
end

local function addBubble(role, text, color)
	if role ~= "user" then
		setTyping(false)
	end
	chatOrder += 1
	-- comme Claude Code : le joueur dans une bulle relevée à droite, l'assistant en texte libre
	-- précédé d'une pastille corail
	local isUser = role == "user"
	local row = Instance.new("Frame")
	row.BackgroundTransparency = 1
	row.Size = UDim2.fromScale(1, 0)
	row.AutomaticSize = Enum.AutomaticSize.Y
	row.LayoutOrder = chatOrder
	row.Parent = chatScroll
	local bubble
	local settled = not isActive(currentState) and not canResume(currentState) -- ni en cours, ni en échec
	if not isUser and settled and pose == "robot-pense" and not color then
		setPose("robot") -- la réponse est là : la mascotte ne réfléchit plus
	end
	if isUser then
		bubble = label(row, {
			Text = text,
			TextColor3 = color or COLORS.text,
			BackgroundTransparency = 0,
			BackgroundColor3 = COLORS.userBubble,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.fromScale(1, 0),
			Size = UDim2.fromScale(0.86, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
		})
		corner(bubble, 10)
		padded(bubble, 8, 12)
	else
		-- la mascotte parle ; pensive quand le message est coloré (avertissement, erreur)
		local face = UITheme.icon(color and "robot-pense" or "robot", 28)
		if face then
			face.Position = UDim2.fromOffset(0, -4)
			face.Parent = row
		end
		bubble = label(row, {
			Text = text,
			TextColor3 = color or COLORS.text,
			Position = UDim2.fromOffset(36, 2),
			Size = UDim2.new(1, -36, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LineHeight = 1.1,
		})
	end
	UITheme.pop(bubble, 0.94, 0.2)
	scrollToEnd()
	return bubble
end

local function showGreeting()
	clearChat()
	addBubble("assistant", GREETING)
end

-- suivi de génération ---------------------------------------------------------

local renderChips -- défini plus bas (suggestions)

local function render(status)
	currentRequestId = status.id
	local changed = status.state ~= currentState
	if changed then
		-- sons de résultat : uniquement sur l'état confirmé par le serveur, jamais au clic
		setPose(
			isActive(status.state) and "robot-code" or status.state == "Completed" and "robot-fete" or "robot-pense"
		)
		if status.state == "Completed" then
			UITheme.play("Success")
			UITheme.burst(panel, 30)
		elseif status.state == "Failed" then
			UITheme.play("Fail")
		end
	end
	currentState = status.state
	summaryLabel.Text = STATE_SUMMARY[status.state] or status.state
	summaryLabel.TextColor3 = (STATUS_TEXT[status.state] or STATUS_TEXT.Pending)[2]

	local done, total = 0, 0
	for _, step in ipairs(status.steps or {}) do
		total += 1
		if step.status == "Completed" or step.status == "NeedsReview" then
			done += 1
		end
		if isActive(status.state) and step.id == status.currentStep then
			summaryLabel.Text = step.name .. "..."
		end
	end
	stepTrack.Visible = total > 0
	setStepProgress(total > 0 and done / total or 0)
	stepTrack.Fill.BackgroundColor3 = isActive(status.state) and COLORS.accent
		or (STATUS_TEXT[status.state] or STATUS_TEXT.Pending)[2]

	local result = status.result
	if type(result) == "table" then
		local built = {}
		for _, v in ipairs(result.built or {}) do
			built[type(v) == "table" and v.id or v] = true
		end
		lastBuilt = built
		if hasBuilt then
			renderChips()
		end
	end
	-- réserves et erreurs : dites une fois, dans la conversation (le bilan du serveur s'y ajoute)
	if changed and not isActive(status.state) then
		for _, e in ipairs(status.errors or {}) do
			addBubble("assistant", ("Erreur %s : %s"):format(tostring(e.code), tostring(e.message)), COLORS.danger)
		end
		local reasons = type(result) == "table" and result.reviewReasons
		if reasons and #reasons > 0 then
			addBubble("assistant", "À revoir : " .. table.concat(reasons, " ; "), COLORS.warn)
		end
	end
	refreshControls()
end

local function showMessage(text, color)
	stepTrack.Visible = false
	summaryLabel.Text = text
	summaryLabel.TextColor3 = color or COLORS.text
end

-- suggestions ----------------------------------------------------------------

local sendMessage -- défini plus bas

function renderChips()
	for _, child in ipairs(chips:GetChildren()) do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end
	local list = {}
	for _, text in ipairs(hasBuilt and MODIFIERS or STARTERS) do
		if not (hasBuilt and CHIP_MECHANIC[text] and lastBuilt[CHIP_MECHANIC[text]]) then
			table.insert(list, text)
		end
	end
	for i, text in ipairs(list) do
		local chip = UITheme.depthButton(chips, text, text == SURPRISE and COLORS.accent or COLORS.botBubble, {
			Size = UDim2.fromOffset(UITheme.textWidth(text, 13, UITheme.BodyFont) + 26, 30),
			LayoutOrder = i,
			TextSize = 13,
			Font = UITheme.BodyFont,
		}, { radius = 15 })
		chip.Activated:Connect(function()
			sendMessage(text)
		end)
	end
	chips.CanvasPosition = Vector2.zero
end

-- catalogue ------------------------------------------------------------------

local STATUS_LABEL = {
	Implemented = { "jouable", COLORS.ok },
	Planned = { "prévu, pas encore programmé", COLORS.muted },
	Experimental = { "expérimental", COLORS.warn },
	Disabled = { "désactivé", COLORS.muted },
}

local function showCatalog(catalog)
	for _, child in ipairs(catalogFrame:GetChildren()) do
		if child:IsA("TextButton") or child:IsA("TextLabel") then
			child:Destroy()
		end
	end
	local order = 0
	local function line(text, color, bold)
		order += 1
		return label(catalogFrame, {
			Text = text,
			TextColor3 = color or COLORS.text,
			Font = bold and UITheme.MediumFont or UITheme.BodyFont,
			TextSize = 13,
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = order,
			ZIndex = 6,
		})
	end
	local mechanics = table.clone(catalog.mechanics or {})
	table.sort(mechanics, function(a, b)
		if (a.status == "Implemented") ~= (b.status == "Implemented") then
			return a.status == "Implemented"
		end
		return tostring(a.name) < tostring(b.name)
	end)
	line("MÉCANIQUES", COLORS.faint).Font = UITheme.MonoFont
	for _, m in ipairs(mechanics) do
		local st = STATUS_LABEL[m.status] or { tostring(m.status), COLORS.muted }
		line(("%s — %s"):format(tostring(m.name), st[1]), st[2], true)
		local words = (m.keywords and #m.keywords > 0) and ("mots : " .. table.concat(m.keywords, ", ")) or ""
		line(("%s %s"):format(tostring(m.description), words), COLORS.muted)
	end
	line("DÉCORS  ·  dis par ex. « décor lave »", COLORS.faint).Font = UITheme.MonoFont
	local names = {}
	for _, t in ipairs(catalog.themes or {}) do
		table.insert(names, tostring(t.name))
	end
	line(table.concat(names, " · "), COLORS.muted)
	catalogFrame.CanvasPosition = Vector2.zero
	catalogFrame.Visible = true
end

-- historique ------------------------------------------------------------------

local function clearHistory()
	for _, child in ipairs(historyFrame:GetChildren()) do
		if child:IsA("TextButton") or child:IsA("TextLabel") then
			child:Destroy()
		end
	end
end

local function showHistory(chats)
	clearHistory()
	if #chats == 0 then
		label(historyFrame, {
			Text = "Aucune conversation sauvegardée.",
			TextColor3 = COLORS.muted,
			ZIndex = 6,
			Size = UDim2.new(1, 0, 0, 20),
		})
	end
	for i, chat in ipairs(chats) do
		local b = button(
			historyFrame,
			("%s  (%d messages)"):format(tostring(chat.title), tonumber(chat.turns) or 0),
			COLORS.botBubble,
			{
				Size = UDim2.new(1, 0, 0, 34),
				LayoutOrder = i,
				TextSize = 14,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
				ZIndex = 6,
			}
		)
		b.Activated:Connect(function()
			requestRemote:FireServer("LoadChat", { conversationId = chat.id })
			if historyFrame.Parent ~= panel and WindowManager.main then
				WindowManager.main:open("assistant") -- conversation affichée dans l'Assistant IA
			else
				historyFrame.Visible = false
			end
		end)
	end
	historyFrame.Visible = true
end

-- ------------------------------------------------------------------ studio de la base (hub)

-- Le bureau de chaque base propose « Ouvrir mon studio ». L'invite n'est active que pour le
-- propriétaire (réglage LOCAL : chacun ne voit active que la sienne) ; le serveur décide toujours.
local ProximityPromptService = game:GetService("ProximityPromptService")

local function isMyStudioPrompt(prompt)
	return prompt:IsA("ProximityPrompt")
		and prompt:GetAttribute("AIC_Action") == "OpenStudio"
		and prompt:GetAttribute("AIC_Owner") == player.UserId
end

local function watchPrompt(prompt)
	if not prompt:IsA("ProximityPrompt") or prompt:GetAttribute("AIC_Action") ~= "OpenStudio" then
		return
	end
	local function refresh()
		prompt.Enabled = isMyStudioPrompt(prompt)
	end
	prompt:GetAttributeChangedSignal("AIC_Owner"):Connect(refresh)
	refresh()
end

task.spawn(function()
	local hubFolder = workspace:WaitForChild("AI_CORE_Hub", 30)
	if not hubFolder then
		return
	end
	for _, inst in ipairs(hubFolder:GetDescendants()) do
		watchPrompt(inst)
	end
	hubFolder.DescendantAdded:Connect(watchPrompt)
end)

-- réseau du PC (RemoteEvent créé par PCNet côté serveur)
local function sendPC(action, payload)
	local remote = ReplicatedStorage:FindFirstChild("AI_CORE_PC")
	if remote then
		remote:FireServer(action, payload)
	end
end

-- l'invite du bureau assoit le joueur au PC : le bureau DevOS s'ouvre (AI_CORE_DevOS)
ProximityPromptService.PromptTriggered:Connect(function(prompt)
	if isMyStudioPrompt(prompt) then
		local seat = prompt.Parent and prompt.Parent:FindFirstChild("PCSeat")
		if seat then
			sendPC("Sit", { seat = seat })
		end
	end
end)

-- ------------------------------------------------------------------ interactions

-- sons d'ouverture / fermeture (historique, catalogue) ; le panneau suit sa fenêtre DevOS
for _, frame in ipairs({ historyFrame, catalogFrame }) do
	frame:GetPropertyChangedSignal("Visible"):Connect(function()
		if panel.Visible then
			UITheme.play(frame.Visible and "Open" or "Close")
		end
	end)
end

input:GetPropertyChangedSignal("Text"):Connect(function()
	if #input.Text > Config.MaxPromptLength then
		input.Text = input.Text:sub(1, Config.MaxPromptLength)
	end
end)

-- l'historique et le catalogue recouvrent le transcript : on les masque pour écrire, sauf
-- quand ils sont affichés dans leur propre fenêtre « Mes projets »
local function hideOverlays()
	if historyFrame.Parent == panel then
		historyFrame.Visible = false
		catalogFrame.Visible = false
	end
end

-- anti-clics répétés côté client (le serveur limite aussi)
local function throttled()
	local now = os.clock()
	if now - lastActionAt < 0.5 then
		return true
	end
	lastActionAt = now
	return false
end

function sendMessage(text)
	if isActive(currentState) then
		showMessage("Génération en cours : attends la fin avant d'envoyer un autre message.", COLORS.warn)
		return
	end
	if throttled() then
		return
	end
	text = text:match("^%s*(.-)%s*$")
	if #text < 2 then
		showMessage("Écris d'abord un message.", COLORS.warn)
		return
	end
	hideOverlays()
	showMessage("Message envoyé...", COLORS.accent)
	setPose("robot-pense")
	setTyping(true)
	requestRemote:FireServer(
		"Chat",
		{ message = text, mode = Constants.Modes.CompleteGame, conversationId = currentChat }
	)
end

local function sendInput()
	local text = input.Text
	if text:match("^%s*$") then
		showMessage("Écris d'abord un message.", COLORS.warn)
		return
	end
	if isActive(currentState) then
		sendMessage(text) -- refusé avec une explication ; le texte reste dans le champ
		return
	end
	input.Text = ""
	sendMessage(text)
end
sendButton.Activated:Connect(sendInput)
input.FocusLost:Connect(function(enterPressed)
	if enterPressed then
		sendInput()
	end
end)

testButton.Activated:Connect(function()
	if throttled() then
		return
	end
	sendPC("Test")
end)

publishButton.Activated:Connect(function()
	local app = AppRegistry.get("bloxhub")
	if app and app.show then
		app.show("publish")
	end
end)

newButton.Activated:Connect(function()
	if isActive(currentState) then
		return
	end
	currentChat, currentRequestId, currentState = nil, nil, nil
	hasBuilt = false
	setPose("robot")
	hideOverlays()
	renderChips()
	showGreeting()
	stepTrack.Visible = false
	summaryLabel.Text = ""
	refreshControls()
end)

-- ------------------------------------------------------------------ apps du bureau DevOS

-- Assistant IA : le panneau entier, reparenté dans la fenêtre (et rendu au ScreenGui avant
-- qu'elle soit détruite, sinon fermer la fenêtre détruirait le panneau)
local panelStroke = panel:FindFirstChildOfClass("UIStroke")
local panelShadow = panel:FindFirstChildOfClass("UIShadow") -- la fenêtre DevOS a déjà la sienne
AppRegistry.register({
	id = "assistant",
	title = "Assistant IA",
	icon = "robot",
	order = 1,
	size = UDim2.fromScale(0.46, 0.92),
	mount = function(container)
		sizeLimit.Parent = nil
		panelStroke.Enabled = false
		panelShadow.Enabled = false
		panel.BackgroundTransparency = 1
		panel.Parent = container
		panel.Visible = true
		container:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitPanel)
		fitPanel()
	end,
	unmount = function()
		panel.Visible = false
		panel.Parent = gui
		sizeLimit.Parent = panel
		panelStroke.Enabled = true
		panelShadow.Enabled = true
		panel.BackgroundTransparency = 0
		panel.AnchorPoint = Vector2.new(1, 0)
		panel.Size = UDim2.new(0.42, 0, 1, -112)
		fitPanel()
	end,
})

-- Mes projets : historique des conversations et catalogue, sous deux onglets
local projectsTab = "history"
local projectsTabs = nil -- { history = bouton, catalog = bouton } quand la fenêtre est ouverte
local overlayPlacement = {}

local function selectProjectsTab(tab)
	projectsTab = tab
	if projectsTabs then
		for name, b in pairs(projectsTabs) do
			b.BackgroundColor3 = name == tab and COLORS.accent or COLORS.steel
		end
	end
	if tab == "history" then
		catalogFrame.Visible = false
		requestRemote:FireServer("ListChats", {})
	else
		historyFrame.Visible = false
		requestRemote:FireServer("Catalog", {})
	end
end

AppRegistry.register({
	id = "projets",
	title = "Mes projets",
	icon = "code",
	order = 2,
	size = UDim2.fromScale(0.42, 0.8),
	mount = function(container)
		projectsTabs = {
			history = button(container, "Historique", COLORS.steel, {
				Position = UDim2.fromOffset(12, 10),
				Size = UDim2.fromOffset(110, 30),
				TextSize = 13,
			}),
			catalog = button(container, "Catalogue", COLORS.steel, {
				Position = UDim2.fromOffset(128, 10),
				Size = UDim2.fromOffset(110, 30),
				TextSize = 13,
			}),
		}
		for name, b in pairs(projectsTabs) do
			b.Activated:Connect(function()
				selectProjectsTab(name)
			end)
		end
		for _, frame in ipairs({ historyFrame, catalogFrame }) do
			overlayPlacement[frame] = { frame.Position, frame.Size }
			frame.Visible = false
			frame.Parent = container
			frame.Position = UDim2.fromOffset(12, 50)
			frame.Size = UDim2.new(1, -24, 1, -62)
		end
		selectProjectsTab(projectsTab)
	end,
	unmount = function()
		projectsTabs = nil
		for frame, placement in pairs(overlayPlacement) do
			frame.Visible = false
			frame.Parent = panel
			frame.Position, frame.Size = placement[1], placement[2]
		end
		table.clear(overlayPlacement)
	end,
})

-- ouvre « Mes projets » sur un onglet ; false si le bureau DevOS n'est pas chargé
local function openProjects(tab)
	local wm = WindowManager.main
	if not wm then
		return false
	end
	if wm:isOpen("projets") then
		wm:open("projets")
		selectProjectsTab(tab)
	else
		projectsTab = tab -- le montage de la fenêtre charge cet onglet
		wm:open("projets")
	end
	return true
end

historyButton.Activated:Connect(function()
	if openProjects("history") then
		return
	end
	if historyFrame.Visible then
		historyFrame.Visible = false
		return
	end
	if throttled() then
		return
	end
	catalogFrame.Visible = false
	requestRemote:FireServer("ListChats", {})
end)

catalogButton.Activated:Connect(function()
	if openProjects("catalog") then
		return
	end
	if catalogFrame.Visible then
		catalogFrame.Visible = false
		return
	end
	if throttled() then
		return
	end
	historyFrame.Visible = false
	requestRemote:FireServer("Catalog", {})
end)

cancelButton.Activated:Connect(function()
	if not currentRequestId or throttled() then
		return
	end
	if canResume(currentState) then
		requestRemote:FireServer("Resume", { requestId = currentRequestId })
	else
		requestRemote:FireServer("Cancel", { requestId = currentRequestId })
	end
end)

updateRemote.OnClientEvent:Connect(function(message)
	if type(message) ~= "table" then
		return
	end
	if message.type == "Accepted" and type(message.requestId) == "string" then
		currentRequestId = message.requestId
		currentState = "Pending"
		refreshControls()
	elseif message.type == "ChatReply" then
		if message.action == "result" then
			-- résumé de fin de génération, poussé par le serveur : seulement pour la conversation affichée
			if message.conversationId ~= currentChat then
				return
			end
			for _, turn in ipairs(message.added or {}) do
				addBubble(turn.role, tostring(turn.text))
			end
			if not hasBuilt then
				hasBuilt = true
				renderChips()
				refreshControls()
			end
			return
		end
		setTyping(false)
		currentChat = message.conversationId
		for _, turn in ipairs(message.added or {}) do
			addBubble(turn.role, tostring(turn.text))
		end
		if message.action == "ask" then
			showMessage(
				message.error and "Impossible de lancer la génération." or "Touche une idée ou écris la tienne.",
				message.error and COLORS.danger or COLORS.muted
			)
		end
	elseif message.type == "Catalog" and type(message.catalog) == "table" then
		showCatalog(message.catalog)
	elseif message.type == "ChatList" and type(message.chats) == "table" then
		showHistory(message.chats)
	elseif message.type == "ChatHistory" and type(message.chat) == "table" then
		local chat = message.chat
		currentChat = chat.id
		currentRequestId, currentState = nil, nil
		clearChat()
		hasBuilt = (tonumber(chat.builds) or 0) > 0
		for _, turn in ipairs(chat.turns or {}) do
			addBubble(turn.role, tostring(turn.text))
		end
		renderChips()
		if chat.saveError then
			addBubble(
				"assistant",
				"Attention : la dernière sauvegarde de cette conversation a échoué ("
					.. tostring(chat.saveError)
					.. ").",
				COLORS.warn
			)
		end
		showMessage("Conversation chargée : écris pour modifier ce jeu.", COLORS.muted)
		refreshControls()
	elseif message.type == "Status" and type(message.status) == "table" then
		if currentRequestId == nil or message.status.id == currentRequestId then
			render(message.status)
		end
	elseif message.type == "Error" then
		setTyping(false)
		UITheme.play("Fail")
		-- erreur de validation/autorisation avant ou pendant la génération
		if currentState ~= nil and not isActive(currentState) then
			-- une erreur tardive (ex. reprise refusée) n'écrase pas le résultat affiché
			addBubble(
				"assistant",
				("Erreur %s : %s"):format(tostring(message.code), tostring(message.message)),
				COLORS.danger
			)
		else
			currentState = nil
			showMessage(("Refusé (%s) : %s"):format(tostring(message.code), tostring(message.message)), COLORS.danger)
			refreshControls()
		end
	end
end)

showGreeting()
renderChips()
refreshControls()
