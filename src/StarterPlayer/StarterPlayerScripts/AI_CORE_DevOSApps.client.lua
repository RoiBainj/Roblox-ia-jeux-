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

	Boutique : Décors, Publicité (choix du jeu puis de la campagne), Studio (matériel et outils) ;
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

local function label(parent, props)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = UITheme.BodyFont
	l.TextSize = 14
	l.TextColor3 = C.text
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextYAlignment = Enum.TextYAlignment.Center
	l.TextTruncate = Enum.TextTruncate.AtEnd
	l.Text = "" -- jamais « Label » par défaut
	for k, v in pairs(props) do
		l[k] = v
	end
	l.Parent = parent
	return l
end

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
	pad.PaddingLeft, pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 3), UDim.new(0, 3), UDim.new(0, 3)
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
	UITheme.Tints.assistant,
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
	bar.Size = UDim2.new(1, 0, 0, 44)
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
			Size = UDim2.fromOffset(112, 28),
			TextSize = 13,
		})
		b.Activated:Connect(function()
			bloxhub.select(t[1])
		end)
		ui.tabs[t[1]] = b
	end

	local body = Instance.new("Frame")
	body.BackgroundTransparency = 1
	body.Position = UDim2.fromOffset(16, 56)
	body.Size = UDim2.new(1, -32, 1, -64)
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
		local icon = gameIcon(b, id, Rules.ICON_NAMES[i], 64)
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
	actions.Size = UDim2.new(1, -8, 0, 34)
	actions.LayoutOrder = 9
	actions.Parent = publish
	local actionsLayout = Instance.new("UIListLayout")
	actionsLayout.FillDirection = Enum.FillDirection.Horizontal
	actionsLayout.Padding = UDim.new(0, 8)
	actionsLayout.Parent = actions
	ui.publishButton = UITheme.depthButton(actions, "Publier", C.accent, {
		Size = UDim2.fromOffset(130, 34),
		TextSize = 14,
		Font = UITheme.Font,
	}, { icon = "fusee" })
	ui.updateButton = UITheme.depthButton(actions, "Mettre à jour…", C.steel, {
		Size = UDim2.fromOffset(150, 34),
		TextSize = 14,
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
		ui.message.TextColor3 = C.muted
		ui.message.Text = "Publication…"
		send("Publish", { name = ui.name.Text, icon = ui.icon, description = ui.description.Text })
	end)
	ui.updateButton.Activated:Connect(function()
		ui.updateList.Visible = not ui.updateList.Visible
		bloxhub.render()
	end)

	-- ---------- onglet Mes jeux
	ui.games = list(body, UDim2.new(), UDim2.fromScale(1, 1), 10)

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
		Font = UITheme.MediumFont,
		TextSize = 16,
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
		TextSize = 12,
		TextColor3 = C.faint,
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
			Size = UDim2.fromOffset(180, 32),
			TextSize = 13,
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
	for id, stroke in pairs(ui.iconButtons) do
		stroke.Transparency = id == ui.icon and 0 or 1
	end
	local draft = state and state.draft
	ui.draft.Text = draft and ("Jeu à publier : « %s »"):format(draft.title)
		or "Aucun jeu généré : crée-en un dans l'Assistant IA, puis reviens ici."
	ui.draft.TextColor3 = draft and C.text or C.warn
	ui.publishButton:SetAttribute("Disabled", draft == nil)
	ui.updateButton.Visible = draft ~= nil and state ~= nil and #state.games > 0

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
	ui.balance = label(container, {
		Position = UDim2.fromOffset(18, 14),
		Size = UDim2.new(1, -36, 0, 34),
		Font = UITheme.Font,
		TextSize = 28,
		TextColor3 = C.accent2,
	})
	UITheme.money(ui.balance, 34)
	ui.level = label(container, {
		Position = UDim2.fromOffset(18, 52),
		Size = UDim2.new(1, -36, 0, 18),
		TextColor3 = C.muted,
	})
	local track, setProgress = UITheme.progress(container, UITheme.Tints.stats, 10)
	track.Position = UDim2.fromOffset(18, 76)
	track.Size = UDim2.new(1, -36, 0, 10)
	ui.setProgress = setProgress
	ui.games = list(container, UDim2.fromOffset(18, 102), UDim2.new(1, -36, 1, -114), 8)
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
		row.Size = UDim2.new(1, -8, 0, 70)
		row.LayoutOrder = i
		row.Parent = ui.games
		UITheme.styleCard(row, 12)
		label(row, {
			Position = UDim2.fromOffset(14, 8),
			Size = UDim2.new(1, -200, 0, 22),
			Text = g.page.name or g.title,
			Font = UITheme.Font,
			TextSize = 17,
		})
		local numbers = Instance.new("Frame")
		numbers.Name = "Numbers"
		numbers.BackgroundTransparency = 1
		numbers.Position = UDim2.fromOffset(14, 34)
		numbers.Size = UDim2.new(1, -190, 0, 28)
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
		label(ui.games, {
			Size = UDim2.new(1, -8, 0, 24),
			Text = "Publie un jeu sur BloxHub pour voir ses statistiques ici.",
			TextColor3 = C.muted,
		})
	end
end

AppRegistry.register({
	id = "stats",
	title = "Mes jeux",
	icon = "stats",
	order = 4,
	size = UDim2.fromScale(0.5, 0.7),
	mount = mountStats,
	unmount = function()
		stats.mounted = nil
	end,
})
table.insert(listeners, stats.render)

-- ------------------------------------------------------------------ app Boutique

local boutique = { tab = "themes", mounted = nil, gameId = nil }

local KIND_LABEL = { theme = "Décor", tool = "Outil IA", hardware = "Matériel" }

local function priceText(price)
	return price == 0 and "Gratuit" or fmt(price)
end

local STATUS_TEXT =
	{ owned = "✓ Acheté", included = "✓ Inclus", director = "Directeur", running = "Déjà en cours" }

-- état d'un article déjà possédé ou indisponible, sinon bouton « Acheter »
local function buyControl(card, price, status, lockText, props, onBuy)
	local control
	if status == "buy" then
		-- solde insuffisant : bouton discret (le clic reste possible, le serveur explique le refus)
		local affordable = state ~= nil and state.devbux >= price
		control = UITheme.depthButton(
			card,
			"Acheter",
			affordable and C.accent or C.steel,
			{ TextSize = 17, Font = UITheme.Font }
		)
		control.Activated:Connect(onBuy)
	else
		local good = status == "owned" or status == "included"
		control = label(card, {
			Text = STATUS_TEXT[status] or lockText,
			Font = UITheme.MediumFont,
			TextSize = 13,
			TextColor3 = good and C.ok or C.muted,
			TextXAlignment = Enum.TextXAlignment.Center,
		})
	end
	for k, v in pairs(props) do
		control[k] = v
	end
	return control
end

-- prix en or ; gris si l'article n'est pas (ou plus) à acheter, rouge si le solde ne suffit pas
local function priceColor(price, status)
	if status ~= "buy" then
		return C.faint
	end
	return state and state.devbux < price and C.danger or C.accent2
end

-- prix aligné à droite, avec la pièce DevBux (sauf « Gratuit »)
local function priceLabel(card, price, status, props)
	local l = label(card, props)
	l.Font = UITheme.Font
	l.TextSize = 17
	l.TextColor3 = priceColor(price, status)
	l.TextXAlignment = Enum.TextXAlignment.Right
	l.Text = priceText(price)
	if price > 0 then
		UITheme.money(l, 24)
	end
	return l
end

-- ligne d'article : tuile colorée, nom, détail, prix, puis état ou bouton
local function shopCard(parent, order, item, onBuy)
	local status = item.status
	local card = Instance.new("Frame")
	card.Size = UDim2.new(1, -10, 0, 68)
	card.LayoutOrder = order
	card.Parent = parent
	UITheme.styleCard(card, 12)
	local tile = UITheme.tile(card, {
		color = item.tint,
		size = 46,
		icon = item.icon,
		letter = item.name:sub(1, 1),
	})
	tile.Position = UDim2.fromOffset(11, 11)
	label(card, {
		Position = UDim2.fromOffset(70, 11),
		Size = UDim2.new(1, -310, 0, 22),
		Text = item.name,
		Font = UITheme.Font,
		TextSize = 17,
	})
	label(card, {
		Position = UDim2.fromOffset(70, 35),
		Size = UDim2.new(1, -310, 0, 20),
		Text = item.detail,
		TextSize = 13,
		TextColor3 = C.muted,
	})
	priceLabel(card, item.price, status, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -154, 0.5, 0),
		Size = UDim2.fromOffset(84, 22),
	})
	buyControl(card, item.price, status, item.lockText, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -14, 0.5, 0),
		Size = UDim2.fromOffset(126, 36),
	}, onBuy)
	return card
end

-- vignettes des décors : ciel (haut, bas), sol, plateforme, objet, arrivée — mêmes couleurs que
-- les décors construits (Engines/Themes.lua, côté serveur)
local rgb = Color3.fromRGB
local SCENES = {
	Jungle = {
		rgb(120, 204, 220),
		rgb(206, 238, 190),
		rgb(60, 120, 50),
		rgb(120, 85, 55),
		rgb(255, 210, 60),
		rgb(120, 230, 90),
	},
	Ice = {
		rgb(92, 150, 220),
		rgb(206, 232, 250),
		rgb(235, 245, 255),
		rgb(140, 190, 230),
		rgb(120, 230, 255),
		rgb(90, 200, 255),
	},
	Night = {
		rgb(14, 18, 44),
		rgb(52, 58, 104),
		rgb(30, 40, 45),
		rgb(84, 96, 126),
		rgb(255, 230, 90),
		rgb(90, 255, 140),
	},
	Lava = {
		rgb(58, 18, 28),
		rgb(206, 72, 32),
		rgb(45, 35, 35),
		rgb(112, 96, 96),
		rgb(255, 220, 80),
		rgb(255, 170, 40),
	},
	Candy = {
		rgb(255, 150, 200),
		rgb(255, 222, 234),
		rgb(255, 190, 216),
		rgb(150, 218, 255),
		rgb(255, 240, 120),
		rgb(120, 236, 156),
	},
	Space = {
		rgb(12, 8, 34),
		rgb(74, 40, 122),
		rgb(40, 35, 60),
		rgb(130, 135, 160),
		rgb(90, 255, 230),
		rgb(200, 100, 255),
	},
}

local function scenePiece(parent, x, y, w, h, color, radius)
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	f.BackgroundColor3 = color
	f.Position = UDim2.fromScale(x, y)
	f.Size = UDim2.fromScale(w, h)
	if radius then
		UITheme.corner(f, radius)
	end
	f.Parent = parent
	return f
end

-- mini-parcours : trois plateformes, deux objets, le drapeau d'arrivée
local function drawScene(parent, themeId)
	local s = SCENES[themeId] or SCENES.Night
	local view = Instance.new("Frame")
	view.Name = "Scene"
	view.BorderSizePixel = 0
	view.BackgroundColor3 = Color3.new(1, 1, 1)
	view.ClipsDescendants = true
	UITheme.corner(view, 10)
	local sky = Instance.new("UIGradient")
	sky.Rotation = 90
	sky.Color = ColorSequence.new(s[1], s[2])
	sky.Parent = view
	view.Parent = parent
	if themeId == "Night" or themeId == "Space" then
		for i = 1, 12 do -- étoiles
			local star = scenePiece(view, (i * 0.37) % 0.96 + 0.02, (i * 0.23) % 0.5 + 0.05, 0, 0, s[5], 2)
			star.Size = UDim2.fromOffset(2 + i % 2, 2 + i % 2)
		end
	end
	local ground = scenePiece(view, 0, 0.84, 1, 0.16, s[3])
	UITheme.corner(ground, 10)
	scenePiece(view, 0.06, 0.66, 0.24, 0.1, s[4], 4)
	scenePiece(view, 0.38, 0.5, 0.22, 0.1, s[4], 4)
	scenePiece(view, 0.68, 0.36, 0.26, 0.1, s[4], 4)
	for _, at in ipairs({ { 0.18, 0.52 }, { 0.49, 0.36 } }) do
		local coin = scenePiece(view, at[1], at[2], 0, 0, s[5], 5)
		coin.AnchorPoint = Vector2.new(0.5, 0.5)
		coin.Size = UDim2.fromOffset(10, 10)
	end
	local pole = scenePiece(view, 0.8, 0.1, 0, 0.26, C.text)
	pole.Size = UDim2.new(0, 2, 0.26, 0)
	local flag = scenePiece(view, 0.8, 0.1, 0, 0, s[6], 2)
	flag.Size = UDim2.fromOffset(16, 10)
	return view
end

-- carte de décor : la vignette d'abord, puis le nom et le prix, puis l'état ou le bouton
local function themeCard(parent, order, it, status, onBuy)
	local card = Instance.new("Frame")
	card.LayoutOrder = order
	card.Parent = parent
	UITheme.styleCard(card, 14)
	local view = drawScene(card, it.id)
	view.Position = UDim2.fromOffset(8, 8)
	view.Size = UDim2.new(1, -16, 0, 96)
	label(card, {
		Position = UDim2.fromOffset(12, 110),
		Size = UDim2.new(1, -110, 0, 24),
		Text = it.name,
		Font = UITheme.Font,
		TextSize = 18,
	})
	priceLabel(card, it.price, status, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 110),
		Size = UDim2.fromOffset(90, 24),
	})
	buyControl(card, it.price, status, ("Niveau %d requis"):format(it.level), {
		Position = UDim2.fromOffset(8, 140),
		Size = UDim2.new(1, -16, 0, 36),
	}, onBuy)
	return card
end

local function itemStatus(it)
	if it.owned then
		return it.price == 0 and "included" or "owned"
	elseif it.locked then
		return "locked"
	elseif it.kind == "hardware" and not (state and state.isOwner) then
		return "director"
	end
	return "buy"
end

local function mountBoutique(container)
	local ui = {}
	boutique.mounted = ui
	local bar = Instance.new("Frame")
	bar.BackgroundColor3 = C.bg
	bar.BorderSizePixel = 0
	bar.Size = UDim2.new(1, 0, 0, 44)
	bar.Parent = container
	ui.balance = label(bar, {
		Position = UDim2.fromOffset(16, 0),
		Size = UDim2.fromOffset(250, 44),
		Font = UITheme.Font,
		TextSize = 18,
		TextColor3 = C.accent2,
	})
	UITheme.money(ui.balance, 28)
	ui.tabs = {}
	for i, t in ipairs({ { "themes", "Décors" }, { "ads", "Publicité" }, { "studio", "Studio" } }) do
		local b = UITheme.depthButton(bar, t[2], C.steel, {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -12 - (3 - i) * 114, 0, 6),
			Size = UDim2.fromOffset(106, 30),
			TextSize = 15,
		})
		b.Activated:Connect(function()
			boutique.tab = t[1]
			ui.message.Text = "" -- le résultat du dernier achat ne suit pas d'un onglet à l'autre
			UITheme.play("Press")
			boutique.render()
		end)
		ui.tabs[t[1]] = b
	end
	ui.message = label(container, {
		Position = UDim2.fromOffset(16, 50),
		Size = UDim2.new(1, -32, 0, 20),
		TextColor3 = C.muted,
	})
	ui.list = list(container, UDim2.fromOffset(16, 76), UDim2.new(1, -32, 1, -86), 8)
	send("GetState")
	boutique.render()
end

function boutique.render()
	local ui = boutique.mounted
	if not ui then
		return
	end
	if state then
		UITheme.countTo(ui.balance, state.devbux, function(n)
			return fmt(n) .. "  ·  niveau " .. state.level
		end)
	else
		ui.balance.Text = "—"
	end
	for name, b in pairs(ui.tabs) do
		b.BackgroundColor3 = name == boutique.tab and C.accent or C.steel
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
		label(ui.list, {
			Size = UDim2.new(1, -8, 0, 22),
			LayoutOrder = order,
			Text = text,
			Font = UITheme.MonoFont,
			TextSize = 12,
			TextColor3 = C.faint,
		})
	end
	local function buy(it)
		return function()
			ui.message.TextColor3 = C.muted
			ui.message.Text = "Achat…"
			send("Buy", { itemId = it.id })
		end
	end
	local function item(it)
		order += 1
		shopCard(ui.list, order, {
			name = it.name,
			detail = KIND_LABEL[it.kind] .. (it.description and (" · " .. it.description) or ""),
			price = it.price,
			status = itemStatus(it),
			lockText = ("Niveau %d requis"):format(it.level),
			tint = UITheme.Tints[it.kind],
			icon = it.kind == "tool" and "reseau" or "materiel",
		}, buy(it))
	end

	if boutique.tab == "themes" then
		heading("DÉCORS DE L'ASSISTANT IA")
		local grid = Instance.new("Frame")
		grid.Name = "Themes"
		grid.BackgroundTransparency = 1
		grid.Size = UDim2.new(1, -10, 0, 0)
		grid.AutomaticSize = Enum.AutomaticSize.Y
		grid.LayoutOrder = order + 1
		grid.Parent = ui.list
		local gridLayout = Instance.new("UIGridLayout")
		gridLayout.CellSize = UDim2.new(1 / 3, -8, 0, 186)
		gridLayout.CellPadding = UDim2.fromOffset(12, 12)
		gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
		gridLayout.Parent = grid
		for i, it in ipairs(shop.items) do
			if it.kind == "theme" then
				themeCard(grid, i, it, itemStatus(it), buy(it))
			end
		end
	elseif boutique.tab == "studio" then
		heading(state.isOwner and "MATÉRIEL DU STUDIO" or "MATÉRIEL DU STUDIO (réservé au directeur)")
		for _, it in ipairs(shop.items) do
			if it.kind == "hardware" then
				item(it)
			end
		end
		heading("OUTILS IA")
		for _, it in ipairs(shop.items) do
			if it.kind == "tool" then
				item(it)
			end
		end
	else
		-- publicité : choisir un de ses jeux, puis une campagne
		if #state.games == 0 then
			heading("Publie d'abord un jeu sur BloxHub pour lui faire de la pub.")
			return
		end
		local known = false
		for _, g in ipairs(state.games) do
			known = known or g.id == boutique.gameId
		end
		if not known then
			boutique.gameId = state.games[1].id
		end
		heading("JEU")
		local now = workspace:GetServerTimeNow()
		local selected
		for _, g in ipairs(state.games) do
			order += 1
			local chosen = g.id == boutique.gameId
			if chosen then
				selected = g
			end
			local b = UITheme.depthButton(ui.list, g.page.name or g.title, chosen and C.accent or C.steel, {
				Size = UDim2.new(1, -8, 0, 32),
				LayoutOrder = order,
				TextSize = 13,
			})
			b.Activated:Connect(function()
				boutique.gameId = g.id
				boutique.render()
			end)
		end
		local active = selected and selected.ad and selected.ad.endsAt and selected.ad.endsAt > now
		heading(
			active
					and ("CAMPAGNE EN COURS : ×%d encore %d min"):format(
						selected.ad.mult,
						math.ceil((selected.ad.endsAt - now) / 60)
					)
				or "CAMPAGNES"
		)
		for _, ad in ipairs(shop.ads) do
			order += 1
			shopCard(ui.list, order, {
				name = ad.name,
				detail = ("Visites ×%d pendant %d min"):format(ad.mult, ad.minutes),
				price = ad.price,
				status = active and "running" or "buy",
				tint = UITheme.Tints.ad,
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
	size = UDim2.fromScale(0.55, 0.86),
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
			if shopUi and (action == "Buy" or action == "BuyAd") then
				if ok then
					UITheme.burst(shopUi.list.Parent)
					Backdrop.celebrate()
				end
				shopUi.message.TextColor3 = ok and C.ok or C.danger
				shopUi.message.Text = ok and (action == "Buy" and "Acheté !" or "Campagne lancée !")
					or tostring(message or "Refusé.")
			elseif ui and (action == "Publish" or action == "Update") then
				ui.message.TextColor3 = ok and C.ok or C.danger
				ui.message.Text = ok and (action == "Publish" and "Jeu publié sur BloxHub !" or "Jeu mis à jour.")
					or tostring(message or "Refusé.")
				if ok then
					UITheme.burst(ui.games.Parent)
					ui.updateList.Visible = false
					if action == "Publish" then
						ui.name.Text, ui.description.Text = "", ""
					end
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
