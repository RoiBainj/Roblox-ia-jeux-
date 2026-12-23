--!nonstrict
--[[
	AI_CORE_Store — application « Jeux » : découvrir et jouer aux jeux de tous les joueurs.

	Vues : accueil (à la une + rangées), résultats (recherche / décor), créateurs suivis,
	fiche d'un jeu (jouer, pouces, avis), page d'un créateur. S'ouvre au PC (DevOS) et en ville
	(AI_CORE_CityHUD). En quittant un jeu du store, sa fiche se rouvre pour donner son avis.
	Le client demande (RemoteFunction AI_CORE_Store), le serveur décide (StoreNet / StoreService).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("AI_CORE_Shared")
local UITheme = require(Shared:WaitForChild("UITheme"))
local Rules = require(Shared:WaitForChild("StoreRules"))
local HubRules = require(Shared:WaitForChild("BloxHubRules"))
local Posters = require(Shared:WaitForChild("StorePosters"))
local ShopUI = require(Shared:WaitForChild("ShopUI"))
local DevOS = Shared:WaitForChild("DevOS")
local AppRegistry = require(DevOS:WaitForChild("AppRegistry"))
local WindowManager = require(DevOS:WaitForChild("WindowManager"))

local player = Players.LocalPlayer
local C = UITheme.Colors
local CARD_W, CARD_H = 164, 258
local HEADER = 60
UITheme.Tints.store = C.accent -- couleur de l'en-tête et de la tuile

local ui = nil -- fenêtre ouverte : { root, body, url..., token }
local view = { name = "home" }
local back = {} -- vues précédentes
local lastPlayed = nil -- jeu du store en cours

local show -- (view, remember)

local remote
local function ask(action, payload)
	remote = remote or ReplicatedStorage:WaitForChild("AI_CORE_Store", 20)
	if not remote then
		return false, "Le store ne répond pas."
	end
	local ran, ok, result = pcall(remote.InvokeServer, remote, action, payload)
	if not ran then
		return false, "Le store ne répond pas."
	end
	return ok, result
end

-- ------------------------------------------------------------------ composants

local function make(class, parent, props): any
	local x = Instance.new(class) :: any
	for k, v in pairs(props) do
		x[k] = v
	end
	x.Parent = parent
	return x
end

local function frame(parent, props)
	local f = make("Frame", nil, { BackgroundTransparency = 1, BorderSizePixel = 0 })
	for k, v in pairs(props) do
		f[k] = v
	end
	f.Parent = parent
	return f
end

local function label(parent, props)
	local l = make("TextLabel", nil, {
		BackgroundTransparency = 1,
		Font = UITheme.BodyFont,
		TextSize = 15,
		TextColor3 = C.text,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = "",
	})
	for k, v in pairs(props) do
		l[k] = v
	end
	l.Parent = parent
	return l
end

local function row(parent, gap, props)
	local f = frame(parent, props)
	make("UIListLayout", f, {
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, gap),
	})
	return f
end

-- couleur vive d'un décor (cartes, filtres), la même qu'à la Boutique
local function themeColor(id)
	return ShopUI.THEME_COLORS[id] or C.row
end

local function isTouch()
	return UserInputService.PreferredInput == Enum.PreferredInput.Touch
end

local function gameTile(parent, g, size)
	local index = table.find(HubRules.ICONS, g.icon) or 1
	return UITheme.tile(parent, {
		color = themeColor(g.theme):Lerp(C.accent, (index % 3) * 0.18),
		size = size,
		image = g.icon,
		letter = tostring(g.name):sub(1, 1):upper(),
	})
end

local function votesText(g)
	local ratio = Rules.ratio({ u = g.up, d = g.down })
	return ratio and ("👍 %d %%"):format(math.floor(ratio * 100 + 0.5)) or "Pas encore noté"
end

local function visitsText(n)
	return n == 1 and "1 visite" or UITheme.short(n) .. " visites"
end

-- affiche encadrée : le cadre épais recouvre les angles du dessin
local function framedPoster(parent, g, props, radius)
	local holder = frame(parent, props)
	Posters.draw(holder, g.theme, g.id)
	local rim = frame(holder, { Name = "Rim", Size = UDim2.fromScale(1, 1), ZIndex = 60 })
	UITheme.corner(rim, radius)
	UITheme.stroke(rim, C.ink).Thickness = 4
	return holder, rim
end

-- carte : affiche verticale avec le titre dessus, talon avec la note et les visites
local function gameCard(parent, g, order)
	local card = make("TextButton", nil, {
		Name = "Game",
		AutoButtonColor = false,
		Text = "",
		LayoutOrder = order,
		Size = UDim2.fromOffset(CARD_W, CARD_H),
	})
	card.Parent = parent
	UITheme.styleCard(card, 16, themeColor(g.theme))
	local poster, rim = framedPoster(card, g, {
		Position = UDim2.fromOffset(6, 6),
		Size = UDim2.new(1, -12, 0, 190),
	}, 10)
	gameTile(poster, g, 44).Position = UDim2.fromOffset(9, 9)
	poster.Tile.ZIndex = 50
	local title = label(poster, {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 10, 1, -8),
		Size = UDim2.new(1, -20, 0, 44),
		Text = g.name,
		TextSize = 19,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Bottom,
		ZIndex = 55,
	})
	UITheme.gameText(title, 2.5)
	if g.playing > 0 then
		local live = label(poster, {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -9, 0, 9),
			Size = UDim2.fromOffset(62, 22),
			BackgroundTransparency = 0,
			BackgroundColor3 = C.ink,
			Text = ("%d en jeu"):format(g.playing),
			TextSize = 12,
			TextColor3 = C.ok,
			TextXAlignment = Enum.TextXAlignment.Center,
			ZIndex = 55,
		})
		UITheme.corner(live, 11)
	end
	label(card, {
		Position = UDim2.fromOffset(12, 202),
		Size = UDim2.new(1, -24, 0, 20),
		Text = "par " .. g.ownerName,
		Font = UITheme.MediumFont,
	})
	label(card, {
		Position = UDim2.fromOffset(12, 224),
		Size = UDim2.new(1, -24, 0, 22),
		Text = votesText(g) .. "  ·  " .. UITheme.short(g.visits) .. " vis.",
		Font = UITheme.MediumFont,
		TextSize = 14,
	})
	local stroke = rim:FindFirstChildOfClass("UIStroke")
	card.MouseEnter:Connect(function()
		UITheme.play("Hover")
		UITheme.tween(stroke, 0.12, { Color = C.accent })
	end)
	card.MouseLeave:Connect(function()
		UITheme.tween(stroke, 0.18, { Color = C.ink })
	end)
	card.Activated:Connect(function()
		UITheme.play("Press")
		show({ name = "game", id = g.id }, true)
	end)
	return card
end

local function heading(parent, text, order, size)
	local l = label(parent, {
		Size = UDim2.new(1, 0, 0, 32),
		LayoutOrder = order,
		Font = UITheme.Font,
		TextSize = size or 25,
		Text = text,
	})
	UITheme.outline(l, 2)
	return l
end

-- grille de cartes qui passe à la ligne
local function gameGrid(parent, games, order)
	local grid = frame(parent, {
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order,
	})
	make("UIGridLayout", grid, {
		CellSize = UDim2.fromOffset(CARD_W, CARD_H),
		CellPadding = UDim2.fromOffset(16, 20),
		SortOrder = Enum.SortOrder.LayoutOrder,
	})
	for i, g in ipairs(games) do
		gameCard(grid, g, i)
	end
	return grid
end

-- rangée : glisser au doigt, flèches à la souris (la molette continue de descendre la page)
local function shelf(parent, title, games, order)
	local holder = frame(parent, { Size = UDim2.new(1, 0, 0, CARD_H + 54), LayoutOrder = order })
	heading(holder, title, 0)
	local strip = make("ScrollingFrame", holder, {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, 38),
		Size = UDim2.new(1, 0, 0, CARD_H + 16),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.X,
		ScrollingDirection = Enum.ScrollingDirection.X,
		ScrollBarThickness = 0,
		ScrollingEnabled = isTouch(),
	})
	make(
		"UIPadding",
		strip,
		{ PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 4), PaddingTop = UDim.new(0, 4) }
	)
	make("UIListLayout", strip, {
		FillDirection = Enum.FillDirection.Horizontal,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 16),
	})
	for i, g in ipairs(games) do
		gameCard(strip, g, i)
	end
	if not isTouch() then
		local arrows = {}
		local function refresh()
			local max = strip.AbsoluteCanvasSize.X - strip.AbsoluteWindowSize.X
			for _, b in ipairs(arrows) do
				b.Visible = max > 4
			end
		end
		for i, dir in ipairs({ -1, 1 }) do
			local b = UITheme.depthButton(holder, dir < 0 and "‹" or "›", C.steel, {
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -4 - (2 - i) * 46, 0, 0),
				Size = UDim2.fromOffset(38, 33),
				TextSize = 24,
			})
			b.Activated:Connect(function()
				local max = math.max(0, strip.AbsoluteCanvasSize.X - strip.AbsoluteWindowSize.X)
				local x = math.clamp(strip.CanvasPosition.X + dir * strip.AbsoluteWindowSize.X * 0.8, 0, max)
				UITheme.tween(strip, 0.35, { CanvasPosition = Vector2.new(x, 0) }, Enum.EasingStyle.Quint)
			end)
			arrows[i] = b
		end
		strip:GetPropertyChangedSignal("AbsoluteCanvasSize"):Connect(refresh)
		strip:GetPropertyChangedSignal("AbsoluteWindowSize"):Connect(refresh)
		refresh()
	end
end

local function message(parent, title, text, order)
	local box = frame(parent, { Size = UDim2.new(1, 0, 0, 120), LayoutOrder = order })
	UITheme.styleCard(box, 16)
	label(box, {
		Position = UDim2.fromOffset(20, 24),
		Size = UDim2.new(1, -40, 0, 28),
		Font = UITheme.Font,
		TextSize = 23,
		Text = title,
	})
	label(box, {
		Position = UDim2.fromOffset(20, 56),
		Size = UDim2.new(1, -40, 0, 44),
		TextColor3 = C.muted,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Text = text,
	})
	return box
end

local function notice(text, bad)
	if not ui then
		return
	end
	ui.notice.Text = text
	ui.notice.TextColor3 = bad and C.danger or C.ok
	ui.notice.Visible = true
	UITheme.play(bad and "Fail" or "Success")
	ui.noticeAt = os.clock()
	local at = ui.noticeAt
	task.delay(4, function()
		if ui and ui.noticeAt == at then
			ui.notice.Visible = false
		end
	end)
end

local function playGame(g, button)
	if button:GetAttribute("Disabled") then
		return
	end
	button:SetAttribute("Disabled", true)
	button.Text = "Préparation…"
	lastPlayed = g.id
	local ok, why = ask("Play", { id = g.id })
	if not ok then
		lastPlayed = nil
		notice(why or "Ce jeu n'a pas pu être lancé.", true)
	end
	if button.Parent then
		button:SetAttribute("Disabled", nil)
		button.Text = "Jouer"
	end
end

-- filtres par décor
local function themeChips(parent, selected, order)
	local chips = make("ScrollingFrame", parent, {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 48),
		LayoutOrder = order,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.X,
		ScrollingDirection = Enum.ScrollingDirection.X,
		ScrollBarThickness = 0,
		ScrollingEnabled = isTouch(),
	})
	make("UIListLayout", chips, {
		FillDirection = Enum.FillDirection.Horizontal,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 12),
	})
	make("UIPadding", chips, { PaddingLeft = UDim.new(0, 3), PaddingTop = UDim.new(0, 3) })
	for i, t in ipairs(Rules.THEMES) do
		local on = t.id == selected
		local b = UITheme.depthButton(chips, t.name, on and C.accent or themeColor(t.id), {
			LayoutOrder = i,
			Size = UDim2.fromOffset(108, 40),
			TextSize = 17,
		})
		b.Activated:Connect(function()
			local text = view.name == "search" and view.text or ""
			if on and text == "" then
				show({ name = "home" }, true)
			else
				show({ name = "search", text = text, theme = not on and t.id or nil }, true)
			end
		end)
	end
end

-- ------------------------------------------------------------------ vues

local render = {}

function render.home(body, data)
	local g = data.featured
	if not g then
		message(
			body,
			"Le store attend son premier jeu",
			"Crée un jeu avec l'Assistant IA, publie-le dans BloxHub : il apparaîtra ici pour tout le monde.",
			1
		)
		return
	end
	local hero = frame(body, { Size = UDim2.new(1, 0, 0, 216), LayoutOrder = 1 })
	-- texte à gauche sur fond uni, dessin à droite à ses proportions
	UITheme.styleCard(hero, 18, themeColor(g.theme))
	framedPoster(hero, g, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -14, 0, 14),
		Size = UDim2.new(0.42, 0, 1, -28),
	}, 12)
	local info = frame(hero, {
		Position = UDim2.fromOffset(22, 16),
		Size = UDim2.new(0.58, -44, 1, -32),
		ZIndex = 70,
	})
	local tag = label(info, {
		Position = UDim2.fromOffset(-26, -20),
		Size = UDim2.fromOffset(104, 30),
		Rotation = -5,
		Text = "À LA UNE",
		Font = UITheme.Font,
		TextSize = 18,
		TextXAlignment = Enum.TextXAlignment.Center,
		BackgroundTransparency = 0,
		BackgroundColor3 = C.stop,
	})
	UITheme.corner(tag, 9)
	UITheme.stroke(tag, C.ink).Thickness = 3
	UITheme.outline(tag, 2)
	local name = label(info, {
		Position = UDim2.fromOffset(0, 16),
		Size = UDim2.new(1, 0, 0, 44),
		Text = g.name,
		Font = UITheme.Font,
		TextSize = 36,
	})
	UITheme.outline(name, 3)
	label(info, {
		Position = UDim2.fromOffset(0, 66),
		Size = UDim2.new(1, 0, 0, 20),
		Text = ("par %s  ·  %s  ·  %s"):format(g.ownerName, votesText(g), visitsText(g.visits)),
		Font = UITheme.MediumFont,
		TextSize = 18,
	})
	label(info, {
		Position = UDim2.fromOffset(0, 90),
		Size = UDim2.new(1, 0, 0, 40),
		Text = g.description,
		TextSize = 17,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
	})
	local actions = row(info, 10, {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 46),
	})
	local play = UITheme.depthButton(actions, "Jouer", C.go, {
		Size = UDim2.fromOffset(160, 48),
		TextSize = 25,
		LayoutOrder = 1,
	})
	play.Activated:Connect(function()
		playGame(g, play)
	end)
	local more = UITheme.depthButton(actions, "Voir la fiche", C.steel, {
		Size = UDim2.fromOffset(140, 48),
		TextSize = 18,
		LayoutOrder = 2,
	})
	more.Activated:Connect(function()
		show({ name = "game", id = g.id }, true)
	end)
	themeChips(body, nil, 2)
	for i, r in ipairs(data.rows) do
		shelf(body, r.title, r.games, 2 + i)
	end
end

function render.search(body, data)
	themeChips(body, view.theme, 1)
	if data.total == 0 then
		message(body, "Aucun jeu trouvé", "Essaie un autre mot ou un autre décor.", 2)
		return
	end
	heading(body, data.total == 1 and "1 jeu" or data.total .. " jeux", 2)
	gameGrid(body, data.games, 3)
end

local function avatar(parent, userId, size)
	local img = make("ImageLabel", parent, {
		BackgroundColor3 = C.steel,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(size, size),
		Image = ("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150"):format(userId),
	})
	UITheme.corner(img, size)
	return img
end

local function followersText(n)
	return n == 1 and "1 abonné" or UITheme.short(n) .. " abonnés"
end

-- bouton S'abonner / Abonné ; changed(données du créateur) après la réponse du serveur
local function followButton(parent, userId, following, props, changed)
	local b =
		UITheme.depthButton(parent, following and "Abonné" or "S'abonner", following and C.steel or C.accent2, props)
	b.Activated:Connect(function()
		if b:GetAttribute("Disabled") then
			return
		end
		b:SetAttribute("Disabled", true)
		local ok, data = ask("Follow", { userId = userId, on = not following })
		if b.Parent then
			b:SetAttribute("Disabled", nil)
		end
		if not ok then
			notice(data, true)
			return
		end
		following = data.following
		b.Text = following and "Abonné" or "S'abonner"
		b.BackgroundColor3 = following and C.steel or C.accent2
		changed(data)
	end)
	return b
end

local function creatorHeader(body, data, order)
	local head = frame(body, { Size = UDim2.new(1, 0, 0, 104), LayoutOrder = order })
	UITheme.styleCard(head, 16)
	avatar(head, data.userId, 72).Position = UDim2.fromOffset(18, 16)
	local name = make("TextButton", head, {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(106, 22),
		Size = UDim2.new(1, -270, 0, 32),
		Font = UITheme.Font,
		TextSize = 26,
		TextColor3 = C.text,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = tostring(data.name),
	})
	name.Activated:Connect(function()
		if view.name ~= "creator" then
			show({ name = "creator", userId = data.userId }, true)
		end
	end)
	local stats = label(head, {
		Position = UDim2.fromOffset(106, 56),
		Size = UDim2.new(1, -270, 0, 22),
		TextColor3 = C.muted,
	})
	local function refresh(d)
		stats.Text = ("%s  ·  %s"):format(followersText(d.followers), visitsText(d.visits))
	end
	refresh(data)
	if not data.isMe then
		followButton(head, data.userId, data.following, {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -18, 0.5, 0),
			Size = UDim2.fromOffset(130, 38),
			TextSize = 16,
		}, refresh)
	end
end

function render.creator(body, data)
	creatorHeader(body, data, 1)
	heading(body, "Ses jeux", 2)
	gameGrid(body, data.games, 3)
end

function render.following(body, data)
	if #data.creators == 0 then
		message(
			body,
			"Tu ne suis encore personne",
			"Ouvre la fiche d'un jeu et abonne-toi à son créateur pour retrouver ses jeux ici.",
			1
		)
		return
	end
	for i, c in ipairs(data.creators) do
		creatorHeader(body, c, i * 2)
		gameGrid(body, c.games, i * 2 + 1)
	end
end

local function ago(at)
	local s = math.max(0, workspace:GetServerTimeNow() - at)
	if s < 3600 then
		return ("il y a %d min"):format(math.max(1, s // 60))
	elseif s < 86400 then
		return ("il y a %d h"):format(s // 3600)
	end
	return ("il y a %d j"):format(s // 86400)
end

local function drawReviews(holder, g, redraw)
	for _, c in ipairs(holder:GetChildren()) do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	heading(holder, ("Avis (%d)"):format(#g.reviews), 1)
	if g.isMine then
		label(holder, {
			LayoutOrder = 2,
			Size = UDim2.new(1, 0, 0, 22),
			TextColor3 = C.muted,
			Text = "C'est ton jeu : les avis des joueurs s'affichent ici.",
		})
	elseif not g.played then
		label(holder, {
			LayoutOrder = 2,
			Size = UDim2.new(1, 0, 0, 22),
			TextColor3 = C.muted,
			Text = "Joue à ce jeu pour voter et écrire un avis.",
		})
	else
		local form = frame(holder, { Size = UDim2.new(1, 0, 0, 42), LayoutOrder = 2 })
		local box = make("TextBox", form, {
			Size = UDim2.new(1, -122, 1, 0),
			ClearTextOnFocus = false,
			Font = UITheme.BodyFont,
			TextSize = 15,
			TextColor3 = C.text,
			PlaceholderColor3 = C.faint,
			PlaceholderText = "Ton avis sur ce jeu",
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Text = "",
		})
		UITheme.styleField(box, 10)
		make("UIPadding", box, { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) })
		local sendButton = UITheme.depthButton(form, "Publier", C.accent, {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.fromScale(1, 0),
			Size = UDim2.fromOffset(110, 38),
			TextSize = 16,
		})
		sendButton.Activated:Connect(function()
			if sendButton:GetAttribute("Disabled") then
				return
			end
			sendButton:SetAttribute("Disabled", true)
			local ok, data = ask("Review", { id = g.id, text = box.Text })
			if sendButton.Parent then
				sendButton:SetAttribute("Disabled", nil)
			end
			if ok then
				redraw(data)
				notice("Avis publié.")
			else
				notice(data, true)
			end
		end)
	end
	for i, r in ipairs(g.reviews) do
		local item = frame(holder, {
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 2 + i,
		})
		UITheme.styleField(item, 12)
		make("UIPadding", item, {
			PaddingLeft = UDim.new(0, 12),
			PaddingRight = UDim.new(0, 12),
			PaddingTop = UDim.new(0, 10),
			PaddingBottom = UDim.new(0, 10),
		})
		avatar(item, r.author, 36)
		local mark = r.vote == 1 and "👍  " or r.vote == -1 and "👎  " or ""
		label(item, {
			Position = UDim2.fromOffset(48, 0),
			Size = UDim2.new(1, -140, 0, 20),
			Font = UITheme.MediumFont,
			Text = ("%s%s  ·  %s"):format(mark, r.name, ago(r.at)),
		})
		label(item, {
			Position = UDim2.fromOffset(48, 22),
			Size = UDim2.new(1, -48, 0, 18),
			AutomaticSize = Enum.AutomaticSize.Y,
			TextWrapped = true,
			TextTruncate = Enum.TextTruncate.None,
			TextColor3 = C.muted,
			TextYAlignment = Enum.TextYAlignment.Top,
			Text = r.text,
		})
		if r.author ~= player.UserId then
			local report = make("TextButton", item, {
				BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.fromScale(1, 0),
				Size = UDim2.fromOffset(84, 22),
				Font = UITheme.BodyFont,
				TextSize = 13,
				TextColor3 = C.faint,
				TextXAlignment = Enum.TextXAlignment.Right,
				Text = "Signaler",
			})
			report.Activated:Connect(function()
				report.Active = false
				local ok, data = ask("Report", { id = g.id, author = r.author })
				if ok then
					redraw(data)
					notice("Avis signalé : tu ne le verras plus.")
				else
					notice(data, true)
				end
			end)
		end
	end
end

function render.game(body, g)
	local compact = ui.root.AbsoluteSize.Y < 420
	local posterW = compact and 180 or 250
	local top = frame(body, { Size = UDim2.new(1, 0, 0, posterW * 1.3), LayoutOrder = 1 })
	local poster = framedPoster(top, g, { Size = UDim2.new(0, posterW, 1, 0) }, 16)
	local tile = gameTile(poster, g, compact and 60 or 80)
	tile.Position = UDim2.fromOffset(14, 14)
	tile.ZIndex = 50

	local info = frame(top, { Position = UDim2.fromOffset(posterW + 24, 0), Size = UDim2.new(1, -posterW - 24, 1, 0) })
	local y = 0
	local function place(height, gap)
		local at = y
		y += height + (gap or 6)
		return UDim2.fromOffset(0, at)
	end
	UITheme.outline(
		label(info, {
			Position = place(40),
			Size = UDim2.new(1, 0, 0, 40),
			Font = UITheme.Font,
			TextSize = compact and 26 or 34,
			Text = g.name,
		}),
		compact and 2 or 3
	)
	local creator = row(info, 10, { Position = place(40, 8), Size = UDim2.new(1, 0, 0, 40) })
	avatar(creator, g.owner, 36).LayoutOrder = 1
	local who = make("TextButton", creator, {
		BackgroundTransparency = 1,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 36),
		Font = UITheme.MediumFont,
		TextSize = 16,
		TextColor3 = C.text,
		LayoutOrder = 2,
		Text = g.ownerName,
	})
	who.Activated:Connect(function()
		show({ name = "creator", userId = g.owner }, true)
	end)
	local followers = label(creator, {
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 36),
		TextColor3 = C.muted,
		LayoutOrder = 3,
		Text = followersText(g.followers),
	})
	if not g.isMine then
		followButton(creator, g.owner, g.following, {
			Size = UDim2.fromOffset(110, 32),
			TextSize = 15,
			LayoutOrder = 4,
		}, function(d)
			followers.Text = followersText(d.followers)
		end)
	end
	label(info, {
		Position = place(22),
		Size = UDim2.new(1, 0, 0, 22),
		TextColor3 = C.muted,
		Text = ("%s  ·  %d en jeu ici  ·  mis à jour %s"):format(visitsText(g.visits), g.playing, ago(g.updated)),
	})
	label(info, {
		Position = place(compact and 38 or 62, 8),
		Size = UDim2.new(1, 0, 0, compact and 38 or 62),
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Text = g.description ~= "" and g.description or "Le créateur n'a pas écrit de description.",
	})
	local actions = row(info, 10, { Position = place(52, 8), Size = UDim2.new(1, 0, 0, 52) })
	local play = UITheme.depthButton(actions, "Jouer", C.go, {
		Size = UDim2.fromOffset(compact and 140 or 190, 50),
		TextSize = 25,
		LayoutOrder = 1,
	})
	play.Activated:Connect(function()
		playGame(g, play)
	end)

	local reviews = frame(body, {
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 2,
	})
	make("UIListLayout", reviews, { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8) })

	-- pouces, puis barre : part d'avis positifs
	local thumbs = {}
	local track, setRatio = UITheme.progress(info, C.ok, 12)
	track.Position = place(12, 4) + UDim2.fromOffset(2, 0)
	track.Size = UDim2.new(1, -4, 0, 12)
	local ratioText = label(info, { Position = place(20), Size = UDim2.new(1, 0, 0, 20), TextColor3 = C.muted })
	local function refresh(new)
		g = new
		for value, b in pairs(thumbs) do
			b.Text = (value == 1 and "👍 " or "👎 ") .. UITheme.short(value == 1 and g.up or g.down)
			b.BackgroundColor3 = g.vote == value and (value == 1 and C.ok or C.danger) or C.steel
		end
		setRatio(Rules.ratio({ u = g.up, d = g.down }) or 0)
		ratioText.Text = g.up + g.down > 0 and votesText(g) .. " d'avis positifs" or "Pas encore noté"
	end
	for i, value in ipairs({ 1, -1 }) do
		local b = UITheme.depthButton(actions, "", C.steel, {
			Size = UDim2.fromOffset(84, 42),
			TextSize = 17,
			LayoutOrder = 1 + i,
		})
		thumbs[value] = b
		b.Activated:Connect(function()
			local ok, data = ask("Vote", { id = g.id, value = g.vote == value and 0 or value })
			if ok then
				if data.vote == value then
					UITheme.burst(b, 10)
				end
				refresh(data)
			else
				notice(data, true)
			end
		end)
	end
	refresh(g)
	local function redraw(data)
		refresh(data)
		drawReviews(reviews, data, redraw)
	end
	drawReviews(reviews, g, redraw)
end

-- ------------------------------------------------------------------ navigation

local REQUESTS = {
	home = { "Home" },
	following = { "Following" },
	search = { "Search" },
	game = { "Game" },
	creator = { "Creator" },
}

function show(next, remember)
	if remember then
		table.insert(back, view)
		if #back > 20 then
			table.remove(back, 1)
		end
	end
	view = next
	if not ui then
		return
	end
	local mine = ui
	mine.token += 1
	local token = mine.token
	mine.backButton:SetAttribute("Disabled", #back == 0)
	mine.tabs.home.BackgroundColor3 = view.name == "home" and C.accent or C.steel
	mine.tabs.following.BackgroundColor3 = view.name == "following" and C.accent or C.steel
	if view.name ~= "search" then
		mine.search.Text = ""
	end
	mine.loading.Visible = true
	local payload = { id = view.id, userId = view.userId, text = view.text, theme = view.theme }
	local ok, data = ask(REQUESTS[view.name][1], payload)
	if ui ~= mine or mine.token ~= token then
		return -- fenêtre fermée ou autre page demandée entre-temps
	end
	mine.loading.Visible = false
	for _, c in ipairs(mine.body:GetChildren()) do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	mine.body.CanvasPosition = Vector2.zero
	if ok and data then
		render[view.name](mine.body, data)
	else
		message(mine.body, "Cette page ne s'ouvre pas", tostring(data or "Réessaie dans un instant."), 1)
	end
end

local function mount(container)
	local root = frame(container, { Size = UDim2.fromScale(1, 1) })
	local header = frame(root, {
		Size = UDim2.new(1, 0, 0, HEADER),
		BackgroundTransparency = 0,
		BackgroundColor3 = C.bg,
	})
	local new = { root = root, token = 0, tabs = {} }
	local left = row(header, 10, { Position = UDim2.fromOffset(16, 1), Size = UDim2.new(0, 300, 1, 0) })
	new.backButton = UITheme.depthButton(left, "‹", C.steel, {
		Size = UDim2.fromOffset(42, 40),
		TextSize = 27,
		LayoutOrder = 1,
	})
	new.backButton.Activated:Connect(function()
		if #back > 0 then
			show(table.remove(back), false)
		end
	end)
	for i, t in ipairs({ { "home", "Découvrir", 122 }, { "following", "Suivis", 92 } }) do
		local b = UITheme.depthButton(left, t[2], C.steel, {
			Size = UDim2.fromOffset(t[3], 40),
			TextSize = 18,
			LayoutOrder = 1 + i,
		})
		b.Activated:Connect(function()
			show({ name = t[1] }, view.name ~= t[1])
		end)
		new.tabs[t[1]] = b
	end
	new.search = make("TextBox", header, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -14, 0.5, 0),
		Size = UDim2.new(1, -330, 0, 36),
		ClearTextOnFocus = false,
		Font = UITheme.BodyFont,
		TextSize = 15,
		TextColor3 = C.text,
		PlaceholderColor3 = C.faint,
		PlaceholderText = "Chercher un jeu ou un créateur",
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = view.text or "",
	})
	make("UISizeConstraint", new.search, { MaxSize = Vector2.new(340, 36) })
	UITheme.styleField(new.search, 18)
	make("UIPadding", new.search, { PaddingLeft = UDim.new(0, 16), PaddingRight = UDim.new(0, 16) })
	new.search.FocusLost:Connect(function(enter)
		local text = new.search.Text:match("^%s*(.-)%s*$")
		if (enter or isTouch()) and text ~= (view.text or "") then
			if text == "" and not view.theme then
				show({ name = "home" }, true)
			else
				show({ name = "search", text = text:sub(1, 100), theme = view.theme }, true)
			end
		end
	end)

	new.body = make("ScrollingFrame", root, {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, HEADER),
		Size = UDim2.new(1, 0, 1, -HEADER),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
	})
	UITheme.styleScroll(new.body)
	make("UIPadding", new.body, {
		PaddingLeft = UDim.new(0, 18),
		PaddingRight = UDim.new(0, 18),
		PaddingTop = UDim.new(0, 16),
		PaddingBottom = UDim.new(0, 20),
	})
	make("UIListLayout", new.body, { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 18) })
	new.loading = label(root, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, HEADER + 6),
		Size = UDim2.fromOffset(130, 28),
		BackgroundTransparency = 0,
		BackgroundColor3 = C.steel,
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = "Chargement…",
		ZIndex = 90,
	})
	UITheme.corner(new.loading, 14)
	new.notice = label(root, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -14),
		Size = UDim2.new(1, -60, 0, 38),
		BackgroundTransparency = 0,
		BackgroundColor3 = C.bg,
		TextXAlignment = Enum.TextXAlignment.Center,
		Visible = false,
		ZIndex = 95,
	})
	make("UISizeConstraint", new.notice, { MaxSize = Vector2.new(560, 38) })
	UITheme.corner(new.notice, 19)
	UITheme.stroke(new.notice, C.ink).Thickness = 3
	ui = new
	task.spawn(show, view, false)
end

AppRegistry.register({
	id = "store",
	title = "Jeux",
	icon = "bloxhub",
	order = 2.5,
	size = UDim2.fromScale(0.94, 0.95),
	mount = mount,
	unmount = function()
		ui = nil
	end,
})

-- fin d'un jeu du store : sa fiche s'ouvre, pour voter ou écrire un avis
player:GetAttributeChangedSignal("AIC_Objective"):Connect(function()
	if player:GetAttribute("AIC_Objective") ~= nil or not lastPlayed then
		return
	end
	task.wait(0.8) -- retour en ville, ou passage direct à un autre jeu
	if player:GetAttribute("AIC_Objective") ~= nil or not lastPlayed then
		return
	end
	local id = lastPlayed
	lastPlayed = nil
	view, back = { name = "game", id = id }, { { name = "home" } }
	if ui then
		show(view, false)
	elseif WindowManager.city then
		WindowManager.city("store")
	end
end)
