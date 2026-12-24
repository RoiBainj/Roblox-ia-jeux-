--!nonstrict
--[[
	AI_CORE_DevOSApps — applications BloxHub, Stats et Boutique du bureau DevOS.

	BloxHub (navigateur, barre d'adresse « bloxhub.dev/… ») :
		Publier  : nom, icône (grille), description → « Publier » le dernier jeu généré,
		           ou « Mettre à jour… » un jeu déjà publié avec ce jeu
		Mes jeux : cartes (icône, nom, visites, j'aime, en ligne, « Sur le terrain »),
		           « Mettre sur le terrain » pour le directeur du studio
	Stats : solde, niveau et progression vers le palier suivant ; par jeu : visites, j'aime,
	        taux de retour, DevBux gagnés et mini-courbe des 30 derniers relevés (gardés ici).

	Boutique : Décors, Publicité (choix du jeu puis de la campagne), Studio (matériel et modèles IA) ;
	chaque carte montre son prix, puis « Acheté » ou « Niveau N requis ».

	Le client n'envoie que des demandes (RemoteEvent AI_CORE_Economy) ; le serveur décide de tout
	(EconomyNet / BloxHubService) et renvoie l'état complet à chaque changement.
	Autres scripts : AppRegistry.get("bloxhub").show("publish" | "games") ouvre l'app sur un onglet.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("AI_CORE_Shared")
local UITheme = require(Shared:WaitForChild("UITheme"))
local Backdrop = require(Shared:WaitForChild("Backdrop"))
local Rules = require(Shared:WaitForChild("BloxHubRules"))
local ShopUI = require(Shared:WaitForChild("ShopUI"))
local AIPets = require(Shared:WaitForChild("AIPets"))
local DevOS = Shared:WaitForChild("DevOS")
local AppRegistry = require(DevOS:WaitForChild("AppRegistry"))
local WindowManager = require(DevOS:WaitForChild("WindowManager"))

local player = Players.LocalPlayer
local C = UITheme.Colors
local HISTORY = 30 -- relevés gardés pour les mini-courbes

local state = nil -- dernier instantané reçu du serveur
local history = {} -- gameId -> { visites gagnées à chaque relevé }
local lastVisits = {} -- gameId -> visites au relevé précédent
local listeners = {} -- fonctions appelées à chaque nouvel état

local remote
local function send(action, payload)
	if remote then
		remote:FireServer(action, payload)
	end
end

-- ------------------------------------------------------------------ petits composants

local label = ShopUI.label

local function list(parent, position, size, gap)
	local s = Instance.new("ScrollingFrame")
	s.BackgroundTransparency = 1
	s.Position = position
	s.Size = size
	s.CanvasSize = UDim2.new()
	s.AutomaticCanvasSize = Enum.AutomaticSize.Y
	UITheme.styleScroll(s)
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, gap or 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = s
	-- marge pour les filets et le cadre de sélection, sinon rognés par la zone défilante
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 4), UDim.new(0, 6)
	pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 4), UDim.new(0, 12)
	pad.Parent = s
	s.Parent = parent
	return s
end

local function clear(frame)
	for _, c in ipairs(frame:GetChildren()) do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
end

local function textBox(parent, props)
	local box = Instance.new("TextBox")
	box.ClearTextOnFocus = false
	box.Font = UITheme.BodyFont
	box.TextSize = 14
	box.TextColor3 = C.text
	box.PlaceholderColor3 = C.faint
	box.TextXAlignment = Enum.TextXAlignment.Left
	box.Text = ""
	for k, v in pairs(props) do
		box[k] = v
	end
	UITheme.styleField(box, 8)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 10), UDim.new(0, 10)
	pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 6), UDim.new(0, 6)
	pad.Parent = box
	box.Parent = parent
	return box
end

local fmt = UITheme.number

-- une couleur stable par icône de jeu
local GAME_TINTS = {
	UITheme.Tints.bloxhub,
	Color3.fromRGB(240, 156, 36),
	UITheme.Tints.stats,
	UITheme.Tints.boutique,
	UITheme.Tints.creer,
	UITheme.Tints.projets,
}
-- icône d'un jeu (l'image peut ne pas se charger : l'initiale du nom reste lisible dessous)
local function gameIcon(parent, iconId, name, size)
	local index = table.find(Rules.ICONS, iconId) or 1
	return UITheme.tile(parent, {
		color = GAME_TINTS[(index - 1) % #GAME_TINTS + 1],
		size = size,
		image = iconId,
		letter = tostring(name or "?"):sub(1, 1):upper(),
	})
end

-- ------------------------------------------------------------------ app BloxHub

local bloxhub = { tab = "publish", mounted = nil }

local function mountBloxHub(container)
	local ui = {}
	bloxhub.mounted = ui

	-- barre du navigateur
	local bar = Instance.new("Frame")
	bar.BackgroundColor3 = C.bg
	bar.BorderSizePixel = 0
	bar.Size = UDim2.new(1, 0, 0, 48)
	bar.Parent = container
	label(bar, {
		Position = UDim2.fromOffset(12, 0),
		Size = UDim2.fromOffset(40, 44),
		Text = "‹  ›",
		TextColor3 = C.faint,
		TextSize = 18,
	})
	local address = Instance.new("Frame")
	address.Position = UDim2.fromOffset(56, 8)
	address.Size = UDim2.new(1, -310, 0, 28)
	address.Parent = bar
	UITheme.styleField(address, 14)
	ui.url = label(address, {
		Position = UDim2.fromOffset(14, 0),
		Size = UDim2.new(1, -28, 1, 0),
		Font = UITheme.MonoFont,
		TextSize = 13,
		TextColor3 = C.muted,
	})
	ui.tabs = {}
	for i, t in ipairs({ { "publish", "Publier" }, { "games", "Mes jeux" } }) do
		local b = UITheme.depthButton(bar, t[2], C.steel, {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -12 - (2 - i) * 118, 0, 8),
			Size = UDim2.fromOffset(112, 34),
			TextSize = 16,
		})
		b.Activated:Connect(function()
			bloxhub.select(t[1])
		end)
		ui.tabs[t[1]] = b
	end

	local body = Instance.new("Frame")
	body.BackgroundTransparency = 1
	body.Position = UDim2.fromOffset(16, 58)
	body.Size = UDim2.new(1, -32, 1, -66)
	body.Parent = container

	-- ---------- onglet Publier
	local publish = list(body, UDim2.new(), UDim2.fromScale(1, 1), 10)
	ui.publish = publish
	ui.draft = label(publish, { Size = UDim2.new(1, -8, 0, 22), LayoutOrder = 1, TextColor3 = C.muted })
	label(publish, { Size = UDim2.new(1, 0, 0, 18), LayoutOrder = 2, Text = "Nom du jeu", Font = UITheme.MediumFont })
	ui.name = textBox(publish, {
		Size = UDim2.new(1, -8, 0, 34),
		LayoutOrder = 3,
		PlaceholderText = ("De %d à %d caractères"):format(Rules.NAME_MIN, Rules.NAME_MAX),
	})
	label(publish, { Size = UDim2.new(1, 0, 0, 18), LayoutOrder = 4, Text = "Icône", Font = UITheme.MediumFont })
	local grid = Instance.new("Frame")
	grid.BackgroundTransparency = 1
	grid.Size = UDim2.new(1, -8, 0, 0)
	grid.AutomaticSize = Enum.AutomaticSize.Y
	grid.LayoutOrder = 5
	grid.Parent = publish
	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.CellSize = UDim2.fromOffset(64, 64)
	gridLayout.CellPadding = UDim2.fromOffset(8, 8)
	gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gridLayout.Parent = grid
	ui.iconButtons = {}
	ui.icon = ui.icon or Rules.ICONS[1]
	for i, id in ipairs(Rules.ICONS) do
		local b = Instance.new("TextButton")
		b.Name = Rules.ICON_NAMES[i]
		b.Text = ""
		b.AutoButtonColor = false
		b.BackgroundTransparency = 1
		b.LayoutOrder = i
		b.Parent = grid
		local icon = gameIcon(b, id, Rules.ICON_NAMES[i], 62)
		icon.Active = false
		icon:FindFirstChildOfClass("UIStroke"):Destroy() -- remplacé par le cadre de sélection
		local stroke = UITheme.stroke(icon, C.text, 1)
		stroke.Thickness = 3
		b.Activated:Connect(function()
			ui.icon = id
			UITheme.pop(icon, 0.85)
			UITheme.play("Press")
			bloxhub.render()
		end)
		ui.iconButtons[id] = stroke
	end
	label(publish, { Size = UDim2.new(1, 0, 0, 18), LayoutOrder = 6, Text = "Description", Font = UITheme.MediumFont })
	ui.description = textBox(publish, {
		Size = UDim2.new(1, -8, 0, 70),
		LayoutOrder = 7,
		MultiLine = true,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		PlaceholderText = ("Ce qu'on fait dans ton jeu (%d caractères au plus)"):format(Rules.DESCRIPTION_MAX),
	})
	ui.counter = label(publish, {
		Size = UDim2.new(1, -8, 0, 16),
		LayoutOrder = 8,
		Font = UITheme.MonoFont,
		TextSize = 12,
		TextColor3 = C.faint,
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	local function count()
		local len = utf8.len(ui.description.Text) or #ui.description.Text
		if len > Rules.DESCRIPTION_MAX then
			ui.description.Text =
				ui.description.Text:sub(1, utf8.offset(ui.description.Text, Rules.DESCRIPTION_MAX + 1) - 1)
			return
		end
		ui.counter.Text = ("%d / %d"):format(len, Rules.DESCRIPTION_MAX)
	end
	ui.description:GetPropertyChangedSignal("Text"):Connect(count)
	count()

	local actions = Instance.new("Frame")
	actions.BackgroundTransparency = 1
	actions.Size = UDim2.new(1, -8, 0, 44)
	actions.LayoutOrder = 9
	actions.Parent = publish
	local actionsLayout = Instance.new("UIListLayout")
	actionsLayout.FillDirection = Enum.FillDirection.Horizontal
	actionsLayout.Padding = UDim.new(0, 8)
	actionsLayout.Parent = actions
	ui.publishButton = UITheme.depthButton(actions, "Publier", C.go, {
		Size = UDim2.fromOffset(140, 42),
		TextSize = 18,
	}, { icon = "fusee" })
	ui.updateButton = UITheme.depthButton(actions, "Remplacer un autre jeu…", C.steel, {
		Size = UDim2.fromOffset(230, 42),
		TextSize = 16,
	})
	ui.message = label(publish, { Size = UDim2.new(1, -8, 0, 20), LayoutOrder = 10, TextColor3 = C.muted })
	ui.updateList = Instance.new("Frame")
	ui.updateList.BackgroundTransparency = 1
	ui.updateList.Size = UDim2.new(1, -8, 0, 0)
	ui.updateList.AutomaticSize = Enum.AutomaticSize.Y
	ui.updateList.LayoutOrder = 11
	ui.updateList.Visible = false
	ui.updateList.Parent = publish
	local ulLayout = Instance.new("UIListLayout")
	ulLayout.Padding = UDim.new(0, 6)
	ulLayout.Parent = ui.updateList

	ui.publishButton.Activated:Connect(function()
		if ui.publishButton:GetAttribute("Disabled") then
			return
		end
		ui.message.TextColor3 = C.muted
		ui.message.Text = "Publication…"
		send("Publish", {
			name = ui.name.Text,
			icon = ui.icon,
			description = ui.description.Text,
			projectId = ui.projectId,
		})
	end)
	ui.updateButton.Activated:Connect(function()
		ui.updateList.Visible = not ui.updateList.Visible
		bloxhub.render()
	end)

	-- ---------- onglet Mes jeux
	ui.games = list(body, UDim2.new(), UDim2.fromScale(1, 1), 14)

	send("GetState")
	bloxhub.render()
end

local function gameCard(parent, g, order, isOwner)
	local card = Instance.new("Frame")
	card.Size = UDim2.new(1, -10, 0, 84)
	card.LayoutOrder = order
	card.Parent = parent
	UITheme.styleCard(card, 14)
	gameIcon(card, g.page and g.page.icon, g.page and g.page.name, 60).Position = UDim2.fromOffset(12, 12)
	label(card, {
		Position = UDim2.fromOffset(86, 12),
		Size = UDim2.new(1, -300, 0, 22),
		Text = g.page and g.page.name or g.title,
		Font = UITheme.Font,
		TextSize = 19,
	})
	label(card, {
		Position = UDim2.fromOffset(86, 36),
		Size = UDim2.new(1, -300, 0, 18),
		Text = ("%s visites · %s j'aime · En ligne : %s"):format(
			fmt(g.stats.visits),
			fmt(g.stats.likes),
			fmt(g.onlineNow)
		),
		Font = UITheme.MonoFont,
		TextSize = 13,
		TextColor3 = C.muted,
	})
	label(card, {
		Position = UDim2.fromOffset(86, 56),
		Size = UDim2.new(1, -300, 0, 16),
		Text = g.page and g.page.description ~= "" and g.page.description or "Pas de description",
		TextSize = 13,
		TextColor3 = C.muted,
	})
	if g.onPlot then
		local badge = label(card, {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -14, 0.5, 0),
			Size = UDim2.fromOffset(130, 28),
			Text = "Sur le terrain",
			TextXAlignment = Enum.TextXAlignment.Center,
			Font = UITheme.MediumFont,
			TextSize = 13,
			TextColor3 = C.ok,
		})
		UITheme.stroke(badge, C.ok, 0.3)
		UITheme.corner(badge, 14)
	elseif isOwner then
		local b = UITheme.depthButton(card, "Mettre sur le terrain", C.steel, {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -14, 0.5, 0),
			Size = UDim2.fromOffset(196, 40),
			TextSize = 15,
		}, { icon = "pin" })
		b.Activated:Connect(function()
			send("SetOnPlot", { gameId = g.id })
		end)
	end
	return card
end

function bloxhub.render()
	local ui = bloxhub.mounted
	if not ui then
		return
	end
	ui.url.Text = "bloxhub.dev/" .. (bloxhub.tab == "publish" and "publier" or "mes-jeux")
	for name, b in pairs(ui.tabs) do
		b.BackgroundColor3 = name == bloxhub.tab and C.accent or C.steel
	end
	ui.publish.Visible = bloxhub.tab == "publish"
	ui.games.Visible = bloxhub.tab == "games"
	local draft = state and state.draft
	ui.draft.Text = draft and ("Jeu à publier : « %s »"):format(draft.title)
		or "Aucun jeu à publier : crée le tien d'abord."
	ui.draft.TextColor3 = draft and C.text or C.warn
	-- la page est déjà remplie ; un nouveau jeu la remplit à nouveau, pas une simple mise à jour de l'état
	local key = draft and ("%s|%s"):format(draft.projectId, draft.page.name)
	if key and key ~= ui.filled then
		ui.filled, ui.projectId = key, draft.projectId
		ui.name.Text, ui.description.Text, ui.icon = draft.page.name, draft.page.description or "", draft.page.icon
	end
	for id, stroke in pairs(ui.iconButtons) do
		stroke.Transparency = id == ui.icon and 0 or 1
	end
	local ready = draft ~= nil and draft.finished
	ui.publishButton.Text = draft and not ready and "Finis ton jeu pour le publier"
		or draft and draft.published and "Mettre à jour la page"
		or "Publier"
	ui.publishButton.Size =
		UDim2.fromOffset(UITheme.textWidth(ui.publishButton.Text, 18, ui.publishButton.Font) + 70, 42)
	ui.publishButton:SetAttribute("Disabled", not ready)
	ui.updateButton.Visible = ready and #state.games > (draft.gameId and 1 or 0)

	clear(ui.updateList)
	if ui.updateList.Visible and state then
		for i, g in ipairs(state.games) do
			local b =
				UITheme.depthButton(ui.updateList, "Remplacer « " .. (g.page.name or g.title) .. " »", C.steel, {
					Size = UDim2.new(1, 0, 0, 32),
					LayoutOrder = i,
					TextSize = 13,
				})
			b.Activated:Connect(function()
				ui.message.TextColor3 = C.muted
				ui.message.Text = "Mise à jour…"
				send("Update", { gameId = g.id })
			end)
		end
	end

	clear(ui.games)
	local games = state and state.games or {}
	if #games == 0 then
		label(ui.games, {
			Size = UDim2.new(1, -8, 0, 24),
			Text = "Aucun jeu publié pour l'instant.",
			TextColor3 = C.muted,
		})
	end
	for i, g in ipairs(games) do
		gameCard(ui.games, g, i, state.isOwner)
	end
end

function bloxhub.select(tab)
	bloxhub.tab = tab
	UITheme.play("Press")
	bloxhub.render()
end

function bloxhub.show(tab)
	bloxhub.tab = tab or bloxhub.tab
	if WindowManager.main then
		WindowManager.main:open("bloxhub")
	end
	bloxhub.render()
end

AppRegistry.register({
	id = "bloxhub",
	title = "BloxHub",
	icon = "bloxhub",
	order = 3,
	size = UDim2.fromScale(0.6, 0.86),
	mount = mountBloxHub,
	unmount = function()
		bloxhub.mounted = nil
	end,
	show = bloxhub.show,
})
table.insert(listeners, bloxhub.render)

-- ------------------------------------------------------------------ app Stats

local stats = { mounted = nil }

local function sparkline(parent, values)
	local frame = Instance.new("Frame")
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.fromOffset(HISTORY * 5, 38)
	frame.Parent = parent
	local top = 1
	for _, v in ipairs(values) do
		top = math.max(top, v)
	end
	for i, v in ipairs(values) do
		local bar = Instance.new("Frame")
		bar.BorderSizePixel = 0
		bar.BackgroundColor3 = UITheme.Tints.stats
		bar.BackgroundTransparency = i == #values and 0 or 0.35 -- le dernier relevé ressort
		UITheme.corner(bar, 2)
		bar.AnchorPoint = Vector2.new(0, 1)
		bar.Position = UDim2.new(0, (HISTORY - #values + i - 1) * 5, 1, 0)
		bar.Size = UDim2.new(0, 3, math.max(0.04, v / top), 0)
		bar.Parent = frame
	end
	return frame
end

local function mountStats(container)
	local ui = {}
	stats.mounted = ui
	local head = Instance.new("Frame")
	head.Name = "Head"
	head.Position = UDim2.fromOffset(18, 18)
	head.Size = UDim2.new(1, -36, 0, 98)
	head.Parent = container
	UITheme.styleCard(head, 16, UITheme.Tints.projets)
	ui.balance = label(head, {
		Position = UDim2.fromOffset(16, 8),
		Size = UDim2.new(1, -32, 0, 38),
		Font = UITheme.Font,
		TextSize = 32,
		TextColor3 = C.accent2,
	})
	UITheme.outline(ui.balance, 2.5)
	UITheme.money(ui.balance, 38)
	ui.level = label(head, {
		Position = UDim2.fromOffset(16, 47),
		Size = UDim2.new(1, -32, 0, 20),
		Font = UITheme.MediumFont,
		TextSize = 17,
	})
	UITheme.outline(ui.level, 1)
	local track, setProgress = UITheme.progress(head, C.accent2, 14)
	track.Position = UDim2.fromOffset(16, 73)
	track.Size = UDim2.new(1, -32, 0, 14)
	ui.setProgress = setProgress
	ui.games = list(container, UDim2.fromOffset(14, 126), UDim2.new(1, -26, 1, -132), 14)
	send("GetState")
	stats.render()
end

function stats.render()
	local ui = stats.mounted
	if not ui then
		return
	end
	if state then
		UITheme.countTo(ui.balance, state.devbux, fmt)
	else
		ui.balance.Text = "—"
	end
	if state then
		local nextAt = state.nextLevelAt
		ui.level.Text = nextAt
				and ("Niveau %d · %s / %s visites pour le niveau %d"):format(
					state.level,
					fmt(state.totalVisits),
					fmt(nextAt),
					state.level + 1
				)
			or ("Niveau %d (maximum) · %s visites"):format(state.level, fmt(state.totalVisits))
		local progress = nextAt and (state.totalVisits - state.levelAt) / math.max(1, nextAt - state.levelAt) or 1
		ui.setProgress(progress)
	end
	clear(ui.games)
	for i, g in ipairs(state and state.games or {}) do
		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, -4, 0, 80)
		row.LayoutOrder = i
		row.Parent = ui.games
		UITheme.styleCard(row, 15)
		gameIcon(row, g.page.icon, g.page.name, 56).Position = UDim2.fromOffset(12, 12)
		local name = label(row, {
			Position = UDim2.fromOffset(82, 9),
			Size = UDim2.new(1, -258, 0, 26),
			Text = g.page.name or g.title,
			Font = UITheme.Font,
			TextSize = 21,
		})
		UITheme.outline(name, 2)
		local numbers = Instance.new("Frame")
		numbers.Name = "Numbers"
		numbers.BackgroundTransparency = 1
		numbers.Position = UDim2.fromOffset(82, 40)
		numbers.Size = UDim2.new(1, -258, 0, 28)
		numbers.ClipsDescendants = true
		numbers.Parent = row
		local flow = Instance.new("UIListLayout")
		flow.FillDirection = Enum.FillDirection.Horizontal
		flow.VerticalAlignment = Enum.VerticalAlignment.Center
		flow.SortOrder = Enum.SortOrder.LayoutOrder
		flow.Padding = UDim.new(0, 16)
		flow.Parent = numbers
		for n, entry in ipairs({
			{ "visites", UITheme.short(g.stats.visits), C.text },
			{ "vies", UITheme.short(g.stats.likes), C.text },
			{ "devbux", UITheme.short(g.stats.devbux), C.accent2 },
			{ nil, ("retour %d %%"):format(math.floor((g.returnRate or 0) * 100 + 0.5)), C.muted },
		}) do
			local logo, text, color = entry[1], entry[2], entry[3]
			local l = label(numbers, {
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromOffset(0, 26),
				LayoutOrder = n,
				Text = text,
				Font = logo and UITheme.Font or UITheme.BodyFont,
				TextSize = 15,
				TextColor3 = color,
				TextTruncate = Enum.TextTruncate.None,
			})
			if logo then
				UITheme.labelIcon(l, logo, { size = 22, gap = 5 })
			end
		end
		local line = sparkline(row, history[g.id] or {})
		line.AnchorPoint = Vector2.new(1, 0.5)
		line.Position = UDim2.new(1, -14, 0.5, 0)
	end
	if not state or #state.games == 0 then
		local empty = Instance.new("Frame")
		empty.Size = UDim2.new(1, -4, 0, 96)
		empty.Parent = ui.games
		UITheme.styleCard(empty, 15)
		local logo = UITheme.icon("jeux", 70)
		if logo then
			logo.AnchorPoint = Vector2.new(0, 0.5)
			logo.Position = UDim2.new(0, 14, 0.5, 0)
			logo.Parent = empty
			UITheme.float(logo, 3, 5)
		end
		UITheme.outline(
			label(empty, {
				Position = UDim2.fromOffset(98, 14),
				Size = UDim2.new(1, -112, 0, 28),
				Text = "Aucun jeu publié",
				Font = UITheme.Font,
				TextSize = 22,
			}),
			2
		)
		label(empty, {
			Position = UDim2.fromOffset(98, 44),
			Size = UDim2.new(1, -112, 0, 38),
			Text = "Publie un jeu sur BloxHub pour voir ses statistiques ici.",
			TextSize = 18,
			TextWrapped = true,
			TextColor3 = C.muted,
			TextYAlignment = Enum.TextYAlignment.Top,
		})
	end
end

AppRegistry.register({
	id = "stats",
	title = "Mes jeux",
	icon = "stats",
	color = UITheme.Tints.projets,
	order = 4,
	size = UDim2.fromScale(0.62, 0.78),
	mount = mountStats,
	unmount = function()
		stats.mounted = nil
	end,
})
table.insert(listeners, stats.render)

-- ------------------------------------------------------------------ app Boutique

local boutique = { tab = "themes", mounted = nil, gameId = nil }

-- onglets de la colonne de droite : { nom interne, texte, logo, couleur }
local SHOP_TABS = {
	{ "themes", "Décors", "studios", Color3.fromRGB(217, 154, 31) },
	{ "ads", "Pub", "pub", UITheme.Tints.bloxhub },
	{ "studio", "Studio", "materiel", UITheme.Tints.progres },
}
local SHOP_SIDE = 118 -- largeur de la colonne
local AD_COLORS = { UITheme.Tints.bloxhub, UITheme.Tints.projets, UITheme.Tints.progres }
local HARDWARE_COLORS = {
	Color3.fromRGB(30, 158, 154),
	Color3.fromRGB(217, 154, 31),
	Color3.fromRGB(194, 72, 87),
	UITheme.Tints.bloxhub,
}

local function mountBoutique(container)
	local ui = {}
	boutique.mounted = ui
	local side = Instance.new("Frame")
	side.Name = "Side"
	side.BackgroundTransparency = 1
	side.AnchorPoint = Vector2.new(1, 0)
	side.Position = UDim2.new(1, -14, 0, 14)
	side.Size = UDim2.new(0, SHOP_SIDE, 1, -24)
	side.Parent = container
	ui.balance = label(side, {
		Size = UDim2.new(1, 0, 0, 40),
		Font = UITheme.Font,
		TextSize = 20,
		TextColor3 = C.accent2,
		TextXAlignment = Enum.TextXAlignment.Center,
		BackgroundTransparency = 0,
		BackgroundColor3 = C.bg,
	})
	UITheme.corner(ui.balance, 13)
	UITheme.stroke(ui.balance, C.ink).Thickness = 3
	UITheme.outline(ui.balance, 2)
	UITheme.money(ui.balance, 28)
	ui.tabs = {}
	for i, t in ipairs(SHOP_TABS) do
		local b = UITheme.depthButton(side, t[2], C.row, {
			Name = "Tab_" .. t[1],
			Position = UDim2.fromOffset(0, 54 + (i - 1) * 104),
			Size = UDim2.new(1, 0, 0, 92),
			TextSize = 19,
			TextYAlignment = Enum.TextYAlignment.Bottom,
		}, { icon = t[3], iconSize = 54, stack = true, radius = 15, depth = 5, outline = 3 })
		b.Activated:Connect(function()
			boutique.tab = t[1]
			ui.message.Text = "" -- le résultat du dernier achat ne suit pas d'un onglet à l'autre
			ui.list.CanvasPosition = Vector2.zero
			boutique.render()
			UITheme.cascade(ui.list)
		end)
		ui.tabs[t[1]] = { button = b, color = t[4] }
	end
	ui.message = label(container, {
		Position = UDim2.fromOffset(110, 6),
		Size = UDim2.new(1, -SHOP_SIDE - 140, 0, 24),
		Font = UITheme.Font,
		TextSize = 17,
		TextColor3 = C.muted,
	})
	ui.list = list(container, UDim2.fromOffset(12, 32), UDim2.new(1, -SHOP_SIDE - 36, 1, -38), 10)
	send("GetState")
	boutique.render()
end

-- bandeau arc-en-ciel : le prochain décor à acheter
local function featured(parent, order, it, onBuy)
	local banner = Instance.new("Frame")
	banner.Name = "Featured"
	banner.LayoutOrder = order
	banner.Size = UDim2.new(1, -4, 0, 124)
	banner.BackgroundColor3 = Color3.new(1, 1, 1)
	banner.BorderSizePixel = 0
	UITheme.corner(banner, 18)
	UITheme.stroke(banner, C.ink).Thickness = 3
	local rainbow = Instance.new("UIGradient")
	rainbow.Rotation = 14
	rainbow.Offset = Vector2.new(-0.25, 0)
	rainbow.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(240, 82, 98)),
		ColorSequenceKeypoint.new(0.25, Color3.fromRGB(246, 160, 52)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(52, 190, 110)),
		ColorSequenceKeypoint.new(0.75, Color3.fromRGB(56, 140, 246)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(176, 84, 240)),
	})
	rainbow.Parent = banner
	UITheme.loop(rainbow, 3, { Offset = Vector2.new(0.25, 0), Rotation = 24 })
	UITheme.studs(banner, 18)
	local view = ShopUI.drawScene(banner, it.id)
	view.Position = UDim2.fromOffset(14, 14)
	view.Size = UDim2.new(0.36, 0, 1, -28)
	UITheme.stroke(view, C.ink).Thickness = 3
	local tag = label(banner, {
		Name = "Tag",
		Position = UDim2.fromOffset(4, -2),
		Size = UDim2.fromOffset(98, 28),
		Rotation = -6,
		Text = "À LA UNE",
		Font = UITheme.Font,
		TextSize = 17,
		TextXAlignment = Enum.TextXAlignment.Center,
		BackgroundTransparency = 0,
		BackgroundColor3 = C.stop,
		ZIndex = 5,
	})
	UITheme.corner(tag, 8)
	UITheme.stroke(tag, C.ink).Thickness = 3
	UITheme.outline(tag, 2)
	UITheme.outline(
		label(banner, {
			Position = UDim2.new(0.36, 32, 0, 14),
			Size = UDim2.new(0.64, -46, 0, 38),
			Text = "Décor " .. it.name,
			Font = UITheme.Font,
			TextSize = 30,
		}),
		3
	)
	ShopUI.buyControl(state, banner, it.price, "buy", "", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0.36, 32, 1, -14),
		Size = UDim2.fromOffset(150, 46),
	}, onBuy)
	banner.Parent = parent
end

function boutique.render()
	local ui = boutique.mounted
	if not ui then
		return
	end
	if state then
		UITheme.countTo(ui.balance, state.devbux, UITheme.short)
		if ui.message.Text == "" then
			ui.message.TextColor3 = C.muted
			ui.message.Text = ("Ton studio est au niveau %d."):format(state.level)
		end
	else
		ui.balance.Text = "—"
	end
	for name, tab in pairs(ui.tabs) do
		tab.button.BackgroundColor3 = name == boutique.tab and tab.color or C.row
	end
	clear(ui.list)
	local shop = state and state.shop
	if not shop then
		label(ui.list, { Size = UDim2.new(1, -8, 0, 24), Text = "Chargement…", TextColor3 = C.muted })
		return
	end
	local order = 0
	local function heading(text)
		order += 1
		UITheme.sectionTitle(ui.list, order, text)
	end
	local function note(text)
		order += 1
		label(ui.list, {
			Size = UDim2.new(1, -8, 0, 44),
			LayoutOrder = order,
			Text = text,
			TextSize = 17,
			TextWrapped = true,
			TextColor3 = C.muted,
			TextXAlignment = Enum.TextXAlignment.Center,
		})
	end
	local function buy(it)
		return function()
			ui.message.TextColor3 = C.muted
			ui.message.Text = "Un instant…"
			send(ShopUI.purchase(it, ShopUI.cardStatus(state, it)))
		end
	end
	local function grid(height)
		order += 1
		local f = Instance.new("Frame")
		f.Name = "Grid"
		f.BackgroundTransparency = 1
		f.Size = UDim2.new(1, -4, 0, 0)
		f.AutomaticSize = Enum.AutomaticSize.Y
		f.LayoutOrder = order
		f.Parent = ui.list
		local layout = Instance.new("UIGridLayout")
		layout.CellSize = UDim2.new(1 / 3, -10, 0, height)
		layout.CellPadding = UDim2.fromOffset(15, 18)
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.Parent = f
		return f
	end
	local function items(kind, icon, colors)
		local hardware, member = kind == "hardware", state.role == "member"
		local g, n = grid(hardware and (member and 268 or 236) or 214), 0
		for i, it in ipairs(shop.items) do
			if it.kind == kind then
				n += 1
				ShopUI.itemCard(state, g, i, {
					name = it.name,
					detail = ShopUI.bonusNote(state, it) or hardware and ShopUI.effectOf(it.id) or it.description or "",
					detailLines = hardware and (member and 3 or 1) or nil,
					preview = hardware and it.id or nil,
					price = it.price,
					status = ShopUI.cardStatus(state, it),
					lockText = ("Niveau %d"):format(it.level),
					tint = colors[(n - 1) % #colors + 1],
					icon = AIPets.icon(it.id) or icon,
				}, buy(it))
			end
		end
	end

	if boutique.tab == "themes" then
		for _, it in ipairs(shop.items) do
			if it.kind == "theme" and ShopUI.statusOf(state, it) == "buy" then
				order += 1
				featured(ui.list, order, it, buy(it))
				break
			end
		end
		heading("Tous les décors")
		local g = grid(204)
		for i, it in ipairs(shop.items) do
			if it.kind == "theme" then
				ShopUI.themeCard(state, g, i, it, ShopUI.statusOf(state, it), buy(it))
			end
		end
	elseif boutique.tab == "studio" then
		heading(
			state.role == "owner" and "Matériel du studio"
				or state.role and "Matériel de ton bureau"
				or "Matériel (fonde ou rejoins un studio)"
		)
		items("hardware", "materiel", HARDWARE_COLORS)
		heading("Modèles IA")
		items("model", "cerveau", { UITheme.Tints.model })
	else
		-- publicité : choisir un de ses jeux, puis une campagne
		if #state.games == 0 then
			heading("Publicité")
			note("Publie d'abord un jeu sur BloxHub pour lui faire de la pub.")
			return
		end
		local known = false
		for _, g in ipairs(state.games) do
			known = known or g.id == boutique.gameId
		end
		if not known then
			boutique.gameId = state.games[1].id
		end
		heading("Quel jeu ?")
		local now = workspace:GetServerTimeNow()
		local selected
		for _, g in ipairs(state.games) do
			order += 1
			local chosen = g.id == boutique.gameId
			if chosen then
				selected = g
			end
			local b = UITheme.depthButton(ui.list, g.page.name or g.title, chosen and UITheme.Tints.bloxhub or C.row, {
				Size = UDim2.new(1, -4, 0, 42),
				LayoutOrder = order,
				TextSize = 17,
			})
			b.Activated:Connect(function()
				boutique.gameId = g.id
				boutique.render()
			end)
		end
		local active = selected and selected.ad and selected.ad.endsAt and selected.ad.endsAt > now
		heading(
			active
					and ("Campagne ×%d : encore %d min"):format(
						selected.ad.mult,
						math.ceil((selected.ad.endsAt - now) / 60)
					)
				or "Campagnes"
		)
		local g = grid(214)
		for i, ad in ipairs(shop.ads) do
			ShopUI.itemCard(state, g, i, {
				name = ad.name,
				detail = ("Visites ×%d pendant %d min"):format(ad.mult, ad.minutes),
				price = ad.price,
				status = active and "running" or "buy",
				tint = AD_COLORS[(i - 1) % #AD_COLORS + 1],
				icon = "pub",
			}, function()
				ui.message.TextColor3 = C.muted
				ui.message.Text = "Achat…"
				send("BuyAd", { gameId = boutique.gameId, adId = ad.id })
			end)
		end
	end
end

AppRegistry.register({
	id = "boutique",
	title = "Boutique",
	icon = "boutique",
	order = 5,
	size = UDim2.fromScale(0.66, 0.88),
	mount = mountBoutique,
	unmount = function()
		boutique.mounted = nil
	end,
})
table.insert(listeners, boutique.render)

-- ------------------------------------------------------------------ réseau

local function onState(snapshot)
	if type(snapshot) ~= "table" then
		return
	end
	for _, g in ipairs(snapshot.games or {}) do
		local before = lastVisits[g.id]
		if before then
			local h = history[g.id] or {}
			table.insert(h, math.max(0, g.stats.visits - before))
			while #h > HISTORY do
				table.remove(h, 1)
			end
			history[g.id] = h
		end
		lastVisits[g.id] = g.stats.visits
	end
	state = snapshot
	for _, fn in ipairs(listeners) do
		fn()
	end
end

task.spawn(function()
	remote = ReplicatedStorage:WaitForChild("AI_CORE_Economy", 30)
	if not remote then
		return
	end
	remote.OnClientEvent:Connect(function(kind, a, b, c)
		if kind == "State" then
			onState(a)
		elseif kind == "Result" then
			local action, ok, message = a, b, c
			local ui = bloxhub.mounted
			if ok then
				UITheme.play("Success")
			else
				UITheme.play("Fail")
			end
			local shopUi = boutique.mounted
			if shopUi and ShopUI.Done[action] then
				if ok then
					UITheme.burst(shopUi.list.Parent)
					Backdrop.celebrate()
				end
				shopUi.message.TextColor3 = ok and C.ok or C.danger
				shopUi.message.Text = ok and ShopUI.Done[action] or tostring(message or "Refusé.")
			elseif ui and (action == "Publish" or action == "Update") then
				ui.message.TextColor3 = ok and C.ok or C.danger
				ui.message.Text = ok and (action == "Publish" and "Jeu publié sur BloxHub !" or "Jeu mis à jour.")
					or tostring(message or "Refusé.")
				if ok then
					UITheme.burst(ui.games.Parent)
					ui.updateList.Visible = false
					bloxhub.tab = "games"
					bloxhub.render()
				end
			elseif not ok and type(message) == "string" then
				player:SetAttribute("AIC_Toast", message .. "|" .. tostring(os.clock()))
			end
		end
	end)
	send("GetState")
end)
