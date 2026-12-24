--!nonstrict
--[[
	AI_CORE_Progress — progression du joueur à l'écran :
	  - application « Progrès » (en ville et au PC) : niveau, cadeau du jour, quêtes, capacités, traînées ;
	  - écran de fin de partie : étoiles, score, XP, niveau gagné, Rejouer / Quitter ; pour le créateur
	    qui vient de finir son jeu, « Publier » en un appui (nom et icône déjà remplis) ;
	  - message après chaque récompense récupérée.
	Tout est décidé par le serveur (RemoteEvent AI_CORE_Progress, ProgressService).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Rules = require(Shared:WaitForChild("ProgressRules"))
local UITheme = require(Shared:WaitForChild("UITheme"))
local Backdrop = require(Shared:WaitForChild("Backdrop"))
local BloxHubRules = require(Shared:WaitForChild("BloxHubRules"))
local CreationClient = require(Shared:WaitForChild("CreationClient"))
local AppRegistry = require(Shared:WaitForChild("DevOS"):WaitForChild("AppRegistry"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local C = UITheme.Colors
local Attr = Constants.PlayerAttr

local state = nil -- dernier état reçu
local mounted = nil -- conteneur de l'application ouverte
local remote = nil

local function send(action, payload)
	if remote then
		remote:FireServer(action, payload)
	end
end

local function label(parent, props)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = UITheme.BodyFont
	l.TextSize = 17
	l.TextColor3 = C.text
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Text = ""
	for k, v in pairs(props) do
		l[k] = v
	end
	l.Parent = parent
	return l
end

local function vertical(parent, gap)
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, gap)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = parent
	return layout
end

-- ------------------------------------------------------------------ application « Progrès »

local section = UITheme.sectionTitle
local INSET = 84 -- place du logo à gauche d'une ligne

local function card(parent, order, height, icon, color)
	local f = Instance.new("Frame")
	f.LayoutOrder = order
	f.Size = UDim2.new(1, 0, 0, height)
	f.Parent = parent
	UITheme.styleCard(f, 15, color)
	local img = icon and UITheme.icon(icon, 56)
	if img then
		img.AnchorPoint = Vector2.new(0.5, 0.5)
		img.Position = UDim2.new(0, INSET / 2, 0.5, 0)
		img.Parent = f
		UITheme.float(img, 2, 5)
	end
	return f
end

local function title(parent, props)
	props.Font, props.TextSize = UITheme.Font, props.TextSize or 20
	props.TextTruncate = Enum.TextTruncate.AtEnd
	local l = label(parent, props)
	UITheme.outline(l, 2)
	return l
end

local function claimButton(parent, text, ready, onClick)
	local b = UITheme.depthButton(parent, text, C.go, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -14, 0.5, 0),
		Size = UDim2.fromOffset(134, 46),
		TextSize = 19,
	})
	if ready then
		b.Activated:Connect(onClick)
	else
		b:SetAttribute("Disabled", true)
	end
	return b
end

local function render()
	if not mounted then
		return
	end
	local old = mounted:FindFirstChild("Content")
	local scrollAt = old and old.CanvasPosition or Vector2.zero
	if old then
		old:Destroy()
	end
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "Content"
	scroll.BackgroundTransparency = 1
	scroll.Size = UDim2.fromScale(1, 1)
	scroll.CanvasSize = UDim2.new()
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	UITheme.styleScroll(scroll)
	vertical(scroll, 14)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 16), UDim.new(0, 18)
	pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 14), UDim.new(0, 16)
	pad.Parent = scroll
	scroll.Parent = mounted
	if not state then
		label(scroll, { Size = UDim2.new(1, 0, 0, 40), Text = "Chargement de ta progression…", TextColor3 = C.muted })
		return
	end

	-- niveau
	local head = card(scroll, 1, 122, "victoire", UITheme.Tints.progres)
	title(head, {
		Position = UDim2.fromOffset(INSET, 8),
		Size = UDim2.new(1, -INSET - 16, 0, 36),
		TextSize = 29,
		Text = ("Niveau %d  ·  %s"):format(state.level, Rules.rankFor(state.level)),
	})
	label(head, {
		Position = UDim2.fromOffset(INSET, 44),
		Size = UDim2.new(1, -INSET - 16, 0, 20),
		Font = UITheme.MediumFont,
		Text = ("%s  ·  %d ⭐  ·  %d victoires"):format(
			state.need and ("%d / %d XP"):format(state.xp, state.need) or "Niveau maximum",
			state.stars,
			state.wins
		),
	})
	local track, set = UITheme.progress(head, C.accent2, 16)
	track.Position = UDim2.fromOffset(INSET, 70)
	track.Size = UDim2.new(1, -INSET - 16, 0, 16)
	set(state.need and state.xp / state.need or 1)
	local nextLevel, unlocks = Rules.nextUnlock(state.level)
	label(head, {
		Position = UDim2.fromOffset(INSET, 92),
		Size = UDim2.new(1, -INSET - 16, 0, 20),
		Font = UITheme.MediumFont,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = nextLevel and ("Niveau %d : %s"):format(nextLevel, table.concat(unlocks, ", "))
			or "Tout est débloqué !",
	})

	-- cadeau du jour
	section(scroll, 2, "Cadeau du jour")
	local daily = card(scroll, 3, 76, "devbux", Color3.fromRGB(217, 154, 31))
	title(daily, {
		Position = UDim2.fromOffset(INSET, 11),
		Size = UDim2.new(1, -INSET - 162, 0, 28),
		TextSize = 22,
		Text = state.dailyReady and ("Jour %d de suite"):format(state.dailyStreak) or "Reviens demain",
	})
	label(daily, {
		Position = UDim2.fromOffset(INSET, 41),
		Size = UDim2.new(1, -INSET - 162, 0, 22),
		Font = UITheme.MediumFont,
		TextSize = 17,
		Text = ("+%d DevBux"):format(state.dailyReward),
	})
	claimButton(daily, state.dailyReady and "Récupérer" or "Demain", state.dailyReady, function()
		send("ClaimDaily")
	end)

	-- quêtes
	section(scroll, 4, "Quêtes du jour")
	label(scroll, {
		LayoutOrder = 5,
		Size = UDim2.new(1, 0, 0, 20),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = C.muted,
		Text = "Elles avancent quand tu termines un jeu.",
	})
	for i, q in ipairs(state.quests) do
		local def = Rules.quest(q.id)
		if def then
			local done = q.value >= def.goal
			local f = card(scroll, 5 + i, 84, "objectif")
			title(f, {
				Position = UDim2.fromOffset(INSET, 7),
				Size = UDim2.new(1, -INSET - 162, 0, 26),
				Text = def.text:format(def.goal),
			})
			label(f, {
				Position = UDim2.fromOffset(INSET, 33),
				Size = UDim2.new(1, -INSET - 162, 0, 18),
				Font = UITheme.MediumFont,
				TextSize = 16,
				TextColor3 = C.accent2,
				Text = ("+%d DevBux  ·  +%d XP"):format(def.devbux, def.xp),
			})
			local bar, fill = UITheme.progress(f, done and C.ok or C.accent2, 14)
			bar.Position = UDim2.fromOffset(INSET, 58)
			bar.Size = UDim2.new(1, -INSET - 162, 0, 14)
			fill(q.value / def.goal)
			claimButton(
				f,
				q.claimed and "Fait" or done and "Récupérer" or ("%d / %d"):format(q.value, def.goal),
				done and not q.claimed,
				function()
					send("ClaimQuest", { id = q.id })
				end
			)
		end
	end

	-- capacités
	section(scroll, 20, "Capacités en jeu")
	for i, ability in ipairs({
		{
			"Ruée",
			"Un élan rapide : touche F, R1 à la manette ou le bouton à l'écran.",
			Rules.DASH_LEVEL,
			"fusee",
		},
		{ "Double saut", "Appuie encore sur saut une fois en l'air.", Rules.DOUBLE_JUMP_LEVEL, "etincelles" },
	}) do
		local open = state.level >= ability[3]
		local f = card(scroll, 20 + i, 74, ability[4])
		title(f, {
			Position = UDim2.fromOffset(INSET, 9),
			Size = UDim2.new(1, -INSET - 16, 0, 28),
			TextSize = 21,
			TextColor3 = open and C.ok or C.muted,
			Text = open and ability[1] or ("%s  ·  niveau %d"):format(ability[1], ability[3]),
		})
		label(f, {
			Position = UDim2.fromOffset(INSET, 40),
			Size = UDim2.new(1, -INSET - 16, 0, 20),
			TextColor3 = C.muted,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Text = ability[2],
		})
	end

	-- traînées
	section(scroll, 30, "Traînées")
	local grid = Instance.new("Frame")
	grid.LayoutOrder = 31
	grid.BackgroundTransparency = 1
	grid.Size = UDim2.fromScale(1, 0)
	grid.AutomaticSize = Enum.AutomaticSize.Y
	local cells = Instance.new("UIGridLayout")
	cells.CellSize = UDim2.fromOffset(138, 116)
	cells.CellPadding = UDim2.fromOffset(14, 16)
	cells.SortOrder = Enum.SortOrder.LayoutOrder
	cells.Parent = grid
	grid.Parent = scroll
	for i, trail in ipairs(Rules.TRAILS) do
		local open, worn = state.level >= trail.level, state.trail == trail.id
		local f = card(grid, i, 116, nil, trail.colors[1]:Lerp(C.row, 0.55))
		local swatch = Instance.new("Frame")
		swatch.Position = UDim2.fromOffset(10, 10)
		swatch.Size = UDim2.new(1, -20, 0, 18)
		swatch.BackgroundColor3 = Color3.new(1, 1, 1)
		swatch.BackgroundTransparency = open and 0 or 0.6
		swatch.BorderSizePixel = 0
		UITheme.corner(swatch, 9)
		UITheme.stroke(swatch, C.ink).Thickness = 2
		local keys = {}
		for k, color in ipairs(trail.colors) do
			table.insert(keys, ColorSequenceKeypoint.new((k - 1) / (#trail.colors - 1), color))
		end
		local gradient = Instance.new("UIGradient")
		gradient.Color = ColorSequence.new(keys)
		gradient.Parent = swatch
		swatch.Parent = f
		title(f, {
			Position = UDim2.fromOffset(4, 34),
			Size = UDim2.new(1, -8, 0, 24),
			TextXAlignment = Enum.TextXAlignment.Center,
			TextSize = 18,
			TextColor3 = open and C.text or C.muted,
			Text = trail.name,
		})
		local b = UITheme.depthButton(
			f,
			not open and ("Niveau %d"):format(trail.level) or worn and "Retirer" or "Porter",
			worn and C.steel or C.go,
			{
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(0.5, 0, 1, -8),
				Size = UDim2.new(1, -18, 0, 40),
				TextSize = 17,
			}
		)
		if open then
			b.Activated:Connect(function()
				send("EquipTrail", { id = worn and "" or trail.id })
			end)
		else
			b:SetAttribute("Disabled", true)
		end
	end
	task.defer(function()
		if scroll.Parent then
			scroll.CanvasPosition = scrollAt -- un clic ne remonte pas la liste
		end
	end)
end

AppRegistry.register({
	id = "progres",
	title = "Progrès",
	icon = "victoire",
	order = 4.5,
	size = UDim2.fromScale(0.62, 0.88),
	mount = function(container)
		mounted = container
		render()
		send("GetState")
	end,
	unmount = function()
		mounted = nil
	end,
})

-- ------------------------------------------------------------------ message de récompense

local noticeGui = Instance.new("ScreenGui")
noticeGui.Name = "AI_CORE_ProgressNotice"
noticeGui.ResetOnSpawn = false
noticeGui.DisplayOrder = 40
noticeGui.Parent = playerGui
local notice = Instance.new("TextLabel")
notice.AnchorPoint = Vector2.new(0.5, 0)
notice.Position = UDim2.new(0.5, 0, 0, 14)
notice.Font = UITheme.Font
notice.TextColor3 = C.text
notice.Visible = false
UITheme.stylePanel(notice, 14)
notice.Parent = noticeGui
UITheme.fitBubble(notice, { textSize = 20, maxWidth = 520 })
UITheme.popOnShow(notice, 0.8)
local noticeToken = 0
local function showNotice(text, ok)
	noticeToken += 1
	local token = noticeToken
	notice.Text = text
	notice.TextColor3 = ok and C.accent2 or C.text
	notice.Visible = true
	task.delay(2.8, function()
		if token == noticeToken then
			notice.Visible = false
		end
	end)
end

-- ------------------------------------------------------------------ écran de fin

local winGui = Instance.new("ScreenGui")
winGui.Name = "AI_CORE_Results"
winGui.ResetOnSpawn = false
winGui.DisplayOrder = 25
winGui.Parent = playerGui
local resultToken = 0

local function closeResults()
	resultToken += 1
	winGui:ClearAllChildren()
end

local function request(action)
	local folder = ReplicatedStorage:FindFirstChild(Constants.Remotes.Folder)
	local r = folder and folder:FindFirstChild(Constants.Remotes.Request)
	if r then
		r:FireServer(action, {})
	end
	closeResults()
end

-- Le créateur vient de finir son jeu : nom et icône déjà remplis, un gros bouton.
local onPublished = nil -- réponse attendue par l'écran de fin affiché
CreationClient.on("Published", function(result)
	if onPublished then
		onPublished(result)
	end
end)

local function publishBlock(panel, holder, draft)
	local page = draft.page
	page = { name = page.name, icon = page.icon, description = page.description }
	local tile
	local pick = Instance.new("TextButton")
	pick.Name = "Icon"
	pick.BackgroundTransparency = 1
	pick.Text = ""
	pick.Position = UDim2.fromOffset(28, 258)
	pick.Size = UDim2.fromOffset(58, 58)
	pick.Parent = panel
	local function drawIcon()
		if tile then
			tile:Destroy()
		end
		tile = UITheme.tile(pick, {
			color = UITheme.Tints.bloxhub,
			size = 58,
			image = page.icon,
			letter = page.name:sub(1, 1):upper(),
		})
		tile.Active = false
	end
	drawIcon()
	local name = Instance.new("TextBox")
	name.Name = "GameName"
	name.Position = UDim2.fromOffset(96, 262)
	name.Size = UDim2.new(1, -124, 0, 50)
	name.ClearTextOnFocus = false
	name.Font = UITheme.Font
	name.PlaceholderText = "Nom de ton jeu"
	name.PlaceholderColor3 = C.muted
	name.Text = page.name
	name.TextColor3 = C.text
	name.TextSize = 20
	name.TextTruncate = Enum.TextTruncate.AtEnd
	name.TextXAlignment = Enum.TextXAlignment.Left
	UITheme.styleField(name, 12)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 12), UDim.new(0, 12)
	pad.Parent = name
	name.Parent = panel
	UITheme.raiseOnFocus(name, holder)
	local note = label(panel, {
		Name = "PublishNote",
		Position = UDim2.fromOffset(20, 318),
		Size = UDim2.new(1, -40, 0, 24),
		Font = UITheme.MediumFont,
		TextColor3 = C.muted,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = "Touche l'icône ou le nom pour les changer.",
	})
	local publish = UITheme.depthButton(panel, "Publier", C.accent, {
		Name = "Publish",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 348),
		Size = UDim2.fromOffset(368, 62),
		TextSize = 28,
	}, { icon = "fusee", iconSize = 34, depth = 6, sound = false })

	pick.Activated:Connect(function()
		if publish:GetAttribute("Disabled") then
			return
		end
		local icons = BloxHubRules.ICONS
		page.icon = icons[(table.find(icons, page.icon) or 0) % #icons + 1]
		drawIcon()
		UITheme.pop(pick, 0.85)
		UITheme.play("Press")
	end)
	publish.Activated:Connect(function()
		if publish:GetAttribute("Disabled") then
			return
		end
		UITheme.play("Press")
		page.name = name.Text
		publish:SetAttribute("Disabled", true)
		publish.Text = "Publication…"
		name.TextEditable = false
		CreationClient.publish(page, draft.projectId)
	end)
	onPublished = function(result)
		if not publish.Parent then
			return
		end
		note.Text = result.ok and "Les autres peuvent y jouer maintenant !" or tostring(result.text or "Réessaie.")
		note.TextColor3 = result.ok and C.ok or C.warn
		publish.Text = result.ok and "Publié !" or "Publier"
		if result.ok then
			UITheme.burst(panel, 40)
		else
			publish:SetAttribute("Disabled", false)
			name.TextEditable = true
		end
	end
	UITheme.selectOnGamepad(publish)
end

local function showResults(win)
	closeResults()
	onPublished = nil
	-- sa version du terrain n'est pas encore en ligne : c'est le moment de la publier
	local draft = win.own and CreationClient.state and CreationClient.state.draft
	local toPublish = draft and not draft.published and draft or nil
	local height = toPublish and 484 or 430
	local token = resultToken
	local function alive()
		return token == resultToken
	end
	local camera = workspace.CurrentCamera
	local view = camera and camera.ViewportSize or Vector2.new(1280, 720)

	-- la taille s'adapte à l'écran sur un calque à part : pop() crée son propre UIScale
	local holder = Instance.new("Frame")
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, 0.5)
	holder.Size = UDim2.fromOffset(440, height)
	holder.BackgroundTransparency = 1
	local fit = Instance.new("UIScale")
	fit.Scale = math.clamp(math.min((view.Y - 70) / height, (view.X - 24) / 440), 0.5, 1)
	fit.Parent = holder
	holder.Parent = winGui
	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromScale(1, 1)
	UITheme.stylePanel(panel, 20)
	panel.Parent = holder
	UITheme.pop(panel, 0.7, 0.35)

	label(panel, {
		Position = UDim2.fromOffset(0, 14),
		Size = UDim2.new(1, 0, 0, 34),
		TextXAlignment = Enum.TextXAlignment.Center,
		Font = UITheme.Font,
		TextSize = 30,
		Text = toPublish and "Bravo, ton jeu se termine !" or win.stars == 3 and "Parfait !" or "Jeu terminé !",
	})

	-- trois étoiles, une par objectif, qui tombent l'une après l'autre
	local SECOND = { -- { étoile, conseil } selon ProgressRules.secondGoal
		bonus = { "3 bonus", "trouve les 3 étoiles bonus" },
		items = { "Tous les objets", "ramasse tous les objets" },
		time = { "Dans les temps", "bats l'objectif chrono" },
		win = { "Mission réussie", "gagne la partie" },
	}
	local second = SECOND[win.secondGoal] or SECOND.items
	local GOALS = { "Finir", second[1], "Sans mourir" }
	for i, text in ipairs(GOALS) do
		local done = win.goals[i] == true
		local x = (i - 2) * 124
		local star = label(panel, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, x, 0, 92),
			Size = UDim2.fromOffset(76, 76),
			TextXAlignment = Enum.TextXAlignment.Center,
			TextSize = 58,
			Text = "⭐",
			TextTransparency = 0.8,
		})
		label(panel, {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, x, 0, 132),
			Size = UDim2.fromOffset(122, 20),
			TextXAlignment = Enum.TextXAlignment.Center,
			TextSize = 15,
			TextColor3 = done and C.accent2 or C.faint,
			Text = text,
		})
		if done then
			task.delay(0.25 + i * 0.3, function()
				if alive() then
					star.TextTransparency = 0
					UITheme.pop(star, 1.8, 0.35)
					UITheme.play("Checkpoint", 0.9 + i * 0.15)
				end
			end)
		end
	end

	local line = { ("Score %s"):format(UITheme.number(win.score)) }
	if win.seconds then
		table.insert(line, ((("%.1f s"):format(win.seconds)):gsub("%.", ",")) .. (win.record and " (record)" or ""))
	end
	label(panel, {
		Position = UDim2.fromOffset(0, 164),
		Size = UDim2.new(1, 0, 0, 26),
		TextXAlignment = Enum.TextXAlignment.Center,
		Font = UITheme.Font,
		TextSize = 19,
		Text = table.concat(line, "   ·   "),
	})

	local level = label(panel, {
		Position = UDim2.fromOffset(28, 204),
		Size = UDim2.new(1, -56, 0, 24),
		Font = UITheme.Font,
		TextSize = 18,
		Text = ("Niveau %d"):format(win.levelBefore),
	})
	local xp = label(panel, {
		Position = UDim2.fromOffset(28, 204),
		Size = UDim2.new(1, -56, 0, 24),
		TextXAlignment = Enum.TextXAlignment.Right,
		Font = UITheme.Font,
		TextSize = 18,
		TextColor3 = C.ok,
		Text = "+0 XP",
	})
	UITheme.countTo(xp, 0, function(n)
		return ("+%d XP"):format(n)
	end)
	local track, set = UITheme.progress(panel, C.ok, 16)
	track.Position = UDim2.fromOffset(28, 232)
	track.Size = UDim2.new(1, -56, 0, 16)
	set(win.ratioBefore)

	-- ce que la partie a rapporté en plus
	local news = {}
	if win.levelAfter > win.levelBefore then
		table.insert(news, ("Niveau %d ! +%d DevBux"):format(win.levelAfter, win.devbux))
		for _, text in ipairs(win.unlocks) do
			table.insert(news, "Débloqué : " .. text)
		end
	end
	for _, text in ipairs(win.quests) do
		table.insert(news, "Quête terminée : " .. text)
	end
	if #news == 0 then
		local missing = not win.goals[2] and second[2] or not win.goals[3] and "finis sans mourir"
		table.insert(
			news,
			missing and ("Prochaine étoile : %s."):format(missing) or "Toutes les étoiles sont à toi !"
		)
	end
	local newsLabel = label(panel, {
		Position = UDim2.fromOffset(28, 258),
		Size = UDim2.new(1, -56, 0, 96),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = true,
		TextSize = 17,
		TextColor3 = C.accent2,
		Text = table.concat(news, "\n", 1, math.min(#news, 4)),
		Visible = false,
	})

	task.delay(1.3, function()
		if not alive() then
			return
		end
		UITheme.countTo(xp, win.xp, function(n)
			return ("+%d XP"):format(n)
		end)
		if win.levelAfter > win.levelBefore then
			set(1)
			task.wait(0.55)
			if not alive() then
				return
			end
			level.Text = ("Niveau %d"):format(win.levelAfter)
			UITheme.pop(level, 1.3, 0.35)
			UITheme.play("Success")
			UITheme.burst(panel, 30)
		end
		set(win.ratioAfter)
		newsLabel.Visible = toPublish == nil
	end)

	if toPublish then
		publishBlock(panel, holder, toPublish)
		if win.levelAfter > win.levelBefore then
			showNotice(news[1], true)
		end
	end
	for i, entry in ipairs({
		{ "Rejouer", toPublish and C.steel or C.go, "replay", "Restart" },
		{ "Quitter", C.steel, "exit", "LeaveGame" },
	}) do
		local b = UITheme.depthButton(panel, entry[1], entry[2], {
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, i == 1 and -96 or 96, 1, -18),
			Size = UDim2.fromOffset(176, 48),
			TextSize = 18,
		}, { icon = entry[3] })
		b.Activated:Connect(function()
			request(entry[4])
		end)
	end
end

-- partie relancée ou quittée par un autre bouton : l'écran de fin n'a plus lieu d'être
player:GetAttributeChangedSignal(Attr.Won):Connect(function()
	if player:GetAttribute(Attr.Won) ~= true then
		closeResults()
	end
end)

-- ------------------------------------------------------------------ réseau

remote = ReplicatedStorage:WaitForChild("AI_CORE_Progress", 120)
if not remote then
	return -- ancien mode sans hub : pas de progression
end
remote.OnClientEvent:Connect(function(kind, a, b, c)
	if kind == "State" then
		state = a
		render()
	elseif kind == "Win" then
		task.delay(1.4, function() -- après « Victoire ! »
			if player:GetAttribute(Attr.Won) == true then
				showResults(a)
			end
		end)
	elseif kind == "Result" then
		if type(c) == "string" then
			showNotice(c, b)
		end
		UITheme.play(b and "Success" or "Fail")
		if b and (a == "ClaimDaily" or a == "ClaimQuest") then
			Backdrop.celebrate()
		end
	end
end)
send("GetState")
