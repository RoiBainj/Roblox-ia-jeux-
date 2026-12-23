--!nonstrict
--[[
	AI_CORE_CityUI — interface joueur de Developer City.

	- Panneau « Studios » : les 12 studios (directeur, équipe), fonder un studio libre, demander à
	  rejoindre, et pour le directeur : inviter, accepter / refuser les demandes, exclure, renommer ;
	  pour tous : quitter son studio. Fenêtre d'invitation (accepter / refuser).
	- Bandeau de zone (« B. PUBLISH CENTER », « Studio Nova Forge — directeur … ») à chaque
	  changement de secteur.
	Le client ne décide de rien : chaque action est une demande à CityNet, qui répond par l'état
	à jour ; les refus s'affichent dans une notification.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local Shared = ReplicatedStorage:WaitForChild("AI_CORE_Shared")
local Layout = require(Shared:WaitForChild("CityLayout"))
local UITheme = require(Shared:WaitForChild("UITheme"))
local remote = ReplicatedStorage:WaitForChild("AI_CORE_City", 30)
if not remote then
	warn("[AI_CORE] CityUI : RemoteEvent AI_CORE_City introuvable (hub désactivé ?)")
	return
end

-- palette commune (UITheme) ; anciens noms gardés pour la lisibilité
local THEME = UITheme.Colors
local COLORS = {
	bg = THEME.field,
	panel = THEME.panel,
	row = THEME.botBubble,
	text = THEME.text,
	dim = THEME.muted,
	faint = THEME.faint,
	border = THEME.border,
	cyan = THEME.go, -- action principale
	magenta = THEME.accent2,
	green = THEME.ok,
	red = THEME.danger,
	steel = THEME.steel,
}

local gui = Instance.new("ScreenGui")
gui.Name = "AI_CORE_CityUI"
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.DisplayOrder = 15
gui.Parent = player:WaitForChild("PlayerGui")

local function corner(inst, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r or 10)
	c.Parent = inst
	return inst
end

-- filet de 1 px ; réutilisé s'il existe déjà (un seul UIStroke par surface)
local function stroke(inst, color)
	local s = inst:FindFirstChildOfClass("UIStroke") or UITheme.stroke(inst)
	s.Color = color or COLORS.border
	return inst
end

local function label(parent, text, size, color, font)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = UDim2.new(1, 0, 0, size or 20)
	l.Font = font or UITheme.BodyFont
	-- la hauteur de ligne ne grossit plus le texte : corps plafonné à 18 (titres réglés à part)
	l.TextSize = math.min((size or 20) - 4, 18)
	l.TextColor3 = color or COLORS.text
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextWrapped = true
	l.Text = text
	l.Parent = parent
	return l
end

-- bouton en relief du thème (sons survol / appui, enfoncement), à la largeur de son texte
local function button(parent, text, color, icon)
	-- marges de 16 de chaque côté ; place de l'icône : 16 + écart 6
	local extra = icon and UITheme.hasIcon(icon) and 22 or 0
	local width = math.max(84, math.ceil(UITheme.textWidth(text, 17, UITheme.Font)) + 32)
	return UITheme.depthButton(parent, text, color or COLORS.cyan, {
		Size = UDim2.fromOffset(width + extra, 40),
		TextSize = 17,
	}, icon and { icon = icon } or nil)
end

-- cale un bouton contre le bord droit de sa ligne ; `after` = largeur déjà prise à sa droite.
-- Renvoie la place occupée (pour le bouton suivant et la largeur du libellé).
local function placeRight(b, y, after)
	after = after or 0
	local w = b.Size.X.Offset
	b.Position = UDim2.new(1, -(after + w + 8), 0, y)
	return after + w + 8
end

-- ------------------------------------------------------------------ notification locale

local note = Instance.new("TextLabel")
note.Name = "CityNote"
note.AnchorPoint = Vector2.new(0.5, 0)
note.Position = UDim2.fromScale(0.5, 0.3)
note.BackgroundColor3 = COLORS.panel
note.TextColor3 = COLORS.text
note.Font = UITheme.MediumFont
note.TextSize = 16
note.Visible = false
note.Parent = gui
UITheme.stylePanel(note, 12)
stroke(note, COLORS.red) -- refus : seul le filet est rouge
UITheme.popOnShow(note, 0.85)
UITheme.fitBubble(
	note,
	{ textSize = 17, maxWidth = 460, padY = 10, logo = "info", logoSize = 18, logoColor = COLORS.red }
)
local noteToken = 0
-- confettis autour du personnage (studio fondé ou rejoint) : effet local uniquement
local function celebrate()
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	local anchor = Instance.new("Attachment")
	anchor.WorldPosition = root.Position + Vector3.new(0, 3, 0)
	anchor.Parent = workspace.Terrain
	local p = Instance.new("ParticleEmitter")
	p.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, UITheme.Colors.accent),
		ColorSequenceKeypoint.new(0.5, UITheme.Colors.accent2),
		ColorSequenceKeypoint.new(1, UITheme.Colors.ok),
	})
	p.LightEmission = 0.6
	p.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 0) })
	p.Lifetime = NumberRange.new(0.8, 1.4)
	p.Speed = NumberRange.new(14, 24)
	p.SpreadAngle = Vector2.new(60, 60)
	p.EmissionDirection = Enum.NormalId.Top
	p.Acceleration = Vector3.new(0, -30, 0)
	p.Drag = 2
	p.Rotation = NumberRange.new(0, 360)
	p.RotSpeed = NumberRange.new(-200, 200)
	p.Rate = 0
	p.Parent = anchor
	p:Emit(45)
	task.delay(2, function()
		anchor:Destroy()
	end)
end

local function notify(text)
	noteToken += 1
	local token = noteToken
	note.Text = text
	note.Visible = true
	task.delay(4, function()
		if token == noteToken then
			note.Visible = false
		end
	end)
end

-- ------------------------------------------------------------------ bandeau de zone

local banner = Instance.new("TextLabel")
banner.Name = "ZoneBanner"
banner.AnchorPoint = Vector2.new(0.5, 0)
banner.Position = UDim2.fromScale(0.5, 0.1)
banner.BackgroundColor3 = COLORS.panel
banner.TextColor3 = COLORS.text
banner.Font = UITheme.Font
banner.TextSize = 22
banner.TextTransparency = 1
banner.BackgroundTransparency = 1
banner.Parent = gui
corner(banner, 12)
-- trait de couleur de la zone à gauche du texte (le texte reste neutre, lisible)
local bannerBar = Instance.new("Frame")
bannerBar.Size = UDim2.fromOffset(4, 22)
bannerBar.AnchorPoint = Vector2.new(0, 0.5)
bannerBar.Position = UDim2.new(0, -12, 0.5, 0) -- dans la marge gauche
bannerBar.BorderSizePixel = 0
bannerBar.BackgroundTransparency = 1
bannerBar.Parent = banner
corner(bannerBar, 2)
-- épingle teintée de la couleur de la zone ; remplace le trait quand l'icône est importée
local bannerIcon = UITheme.fitBubble(banner, { textSize = 22, maxWidth = 640, padY = 10, logo = "zone", logoSize = 28 })
if bannerIcon then
	bannerBar.Visible = false
	bannerIcon.ImageTransparency = 1
end

local function showBanner(text, color)
	UITheme.play("Zone")
	banner.Text = text
	banner.TextTransparency = 0
	banner.BackgroundTransparency = 0.1
	bannerBar.BackgroundColor3 = color or COLORS.cyan
	bannerBar.BackgroundTransparency = 0
	if bannerIcon then
		bannerIcon.ImageTransparency = 0
	end
	UITheme.pop(banner, 0.8, 0.3)
	local info = TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 2.2)
	TweenService:Create(banner, info, { TextTransparency = 1, BackgroundTransparency = 1 }):Play()
	TweenService:Create(bannerBar, info, { BackgroundTransparency = 1 }):Play()
	if bannerIcon then
		TweenService:Create(bannerIcon, info, { ImageTransparency = 1 }):Play()
	end
end

-- ------------------------------------------------------------------ état reçu du serveur

local state = nil
local refreshPanel -- défini plus bas

local function studioName(index)
	return state and state.studios[index] and state.studios[index].name or Layout.studioName(index)
end

-- ------------------------------------------------------------------ panneau Studios

-- calque réduit sur petit écran, comme les fenêtres de AI_CORE_CityHUD
local layer = Instance.new("Frame")
layer.Name = "StudiosLayer"
layer.BackgroundTransparency = 1
layer.Parent = gui
local layerScale = Instance.new("UIScale")
layerScale.Parent = layer
local function fitLayer()
	local camera = workspace.CurrentCamera
	layerScale.Scale = math.clamp((camera and camera.ViewportSize.Y or 720) / 720, 0.6, 1)
	layer.Size = UDim2.fromScale(1 / layerScale.Scale, 1 / layerScale.Scale)
end
if workspace.CurrentCamera then
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fitLayer)
end
fitLayer()

local HEADER = 66
local window = Instance.new("Frame")
window.Name = "StudiosPanel"
-- à côté de la colonne de boutons (AI_CORE_CityHUD), jamais plus haut que l'écran
window.AnchorPoint = Vector2.new(0, 0.5)
window.Position = UDim2.new(0, 188, 0.5, 8) -- après les boutons et les compteurs
window.Size = UDim2.new(0, 500, 1, -48)
local windowLimit = Instance.new("UISizeConstraint")
windowLimit.MaxSize = Vector2.new(500, 640)
windowLimit.Parent = window
UITheme.stylePanel(window, 22)
window.Visible = false
window.Parent = layer
local header = UITheme.windowHeader(window, {
	title = "Studios",
	color = UITheme.Tints.studios,
	icon = "studios",
	height = HEADER,
	radius = 22,
	big = true,
})
UITheme.closeButton(header.bar, 46, { Position = UDim2.new(1, -14, 0.5, 0), ZIndex = 3 }).Activated:Connect(function()
	window.Visible = false
	UITheme.play("Close")
end)

local panel = Instance.new("ScrollingFrame")
panel.Name = "List"
panel.BackgroundTransparency = 1
panel.Position = UDim2.fromOffset(0, HEADER + 3)
panel.Size = UDim2.new(1, -4, 1, -HEADER - 9)
panel.ZIndex = 3
UITheme.styleScroll(panel)
panel.AutomaticCanvasSize = Enum.AutomaticSize.Y
panel.CanvasSize = UDim2.new()
panel.Parent = window
UITheme.popOnShow(window, 0.6)
window:GetPropertyChangedSignal("Visible"):Connect(function()
	player:SetAttribute("AIC_StudiosOpen", window.Visible or nil) -- local : fond animé de CityHUD
	if window.Visible then
		UITheme.cascade(panel)
	end
end)
local pad = Instance.new("UIPadding")
pad.PaddingLeft, pad.PaddingRight, pad.PaddingTop, pad.PaddingBottom =
	UDim.new(0, 18), UDim.new(0, 16), UDim.new(0, 20), UDim.new(0, 16)
pad.Parent = panel
local list = Instance.new("UIListLayout")
list.Padding = UDim.new(0, 12)
list.SortOrder = Enum.SortOrder.LayoutOrder
list.Parent = panel

-- ouvert et fermé par le bouton « Studios » de AI_CORE_CityHUD
local panelEvent = Instance.new("BindableEvent")
panelEvent.Name = "StudiosPanelEvent"
panelEvent.Parent = gui
panelEvent.Event:Connect(function(action)
	local open = action == "toggle" and not window.Visible
	if open ~= window.Visible then
		window.Visible = open
		UITheme.play(open and "Open" or "Close")
	end
	if open then
		remote:FireServer("GetState")
	end
end)

local order = 0
local function nextOrder()
	order += 1
	return order
end

local function row(height)
	local f = Instance.new("Frame")
	f.Size = UDim2.new(1, 0, 0, height or 48)
	f.LayoutOrder = nextOrder()
	f.Parent = panel
	UITheme.styleCard(f, 13)
	return f
end

-- titre de section : nom coloré (mon studio) ou intitulé entre deux traits
local function section(text, color)
	if not color then
		return UITheme.sectionTitle(panel, nextOrder(), text)
	end
	local l = label(panel, text, 34, color, UITheme.Font)
	l.TextSize = 27
	UITheme.outline(l, 2.5)
	l.LayoutOrder = nextOrder()
	return l
end

local function send(action, payload)
	remote:FireServer(action, payload)
end

local function inStudio(userId)
	for _, s in ipairs(state.studios) do
		if s.ownerId == userId then
			return true
		end
		for _, m in ipairs(s.members) do
			if m.userId == userId then
				return true
			end
		end
	end
	return false
end

function refreshPanel()
	for _, c in ipairs(panel:GetChildren()) do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	order = 0
	if not state then
		section("Chargement…")
		return
	end
	local mine = state.mine
	local myStudio = mine and state.studios[mine]

	-- mon studio
	if myStudio then
		section(myStudio.name, Layout.studioColor(mine))
		label(
			panel,
			(state.role == "owner" and "Tu es directeur" or "Tu es membre")
				.. (" · équipe %d / %d"):format(myStudio.size, state.max),
			20,
			COLORS.dim
		).LayoutOrder =
			nextOrder()
		local d = row(44)
		label(d, "    Directeur : " .. tostring(myStudio.owner), 44, nil, UITheme.MediumFont)
		for _, m in ipairs(myStudio.members) do
			local r = row(48)
			local l = label(r, "    " .. m.name, 48, nil, UITheme.MediumFont)
			l.Size = UDim2.new(1, -120, 1, 0)
			if state.role == "owner" then
				local kick = button(r, "Exclure", COLORS.steel, "user-minus")
				l.Size = UDim2.new(1, -(placeRight(kick, 4) + 24), 1, 0)
				kick.Activated:Connect(function()
					send("Kick", { userId = m.userId })
				end)
			end
		end
		if state.role == "owner" then
			for _, req in ipairs(state.requests) do
				local r = row(48)
				local l = label(r, "    Demande : " .. req.name, 48, nil, UITheme.MediumFont)
				local yes = button(r, "Accepter", COLORS.cyan, "check")
				local no = button(r, "Refuser", COLORS.steel, "close")
				l.Size = UDim2.new(1, -(placeRight(yes, 4, placeRight(no, 4)) + 10), 1, 0)
				yes.Activated:Connect(function()
					send("AnswerRequest", { userId = req.userId, accept = true })
				end)
				no.Activated:Connect(function()
					send("AnswerRequest", { userId = req.userId, accept = false })
				end)
			end
			-- inviter les joueurs sans studio
			local candidates = {}
			for _, p in ipairs(Players:GetPlayers()) do
				if p ~= player and not inStudio(p.UserId) then
					candidates[#candidates + 1] = p
				end
			end
			if #candidates > 0 and myStudio.size < state.max then
				label(panel, "Inviter un développeur :", 20, COLORS.dim).LayoutOrder = nextOrder()
				for _, p in ipairs(candidates) do
					local r = row(48)
					local l = label(r, "    " .. p.DisplayName, 48, nil, UITheme.MediumFont)
					local inv = button(r, "Inviter", COLORS.steel, "user-plus")
					l.Size = UDim2.new(1, -(placeRight(inv, 4) + 24), 1, 0)
					inv.Activated:Connect(function()
						send("Invite", { userId = p.UserId })
					end)
				end
			end
			-- renommer
			local r = row(52)
			local box = Instance.new("TextBox")
			box.Size = UDim2.new(1, -120, 0, 38)
			box.Position = UDim2.fromOffset(9, 7)
			box.BackgroundColor3 = COLORS.bg
			box.TextColor3 = COLORS.text
			box.PlaceholderColor3 = COLORS.faint
			box.PlaceholderText = "Nouveau nom (3 à 24 caractères)"
			box.Font = UITheme.BodyFont
			box.TextSize = 14
			box.ClearTextOnFocus = false
			box.TextXAlignment = Enum.TextXAlignment.Left
			local boxPad = Instance.new("UIPadding")
			boxPad.PaddingLeft = UDim.new(0, 10)
			boxPad.Parent = box
			box.Text = ""
			box.Parent = r
			corner(box, 6)
			stroke(box)
			local ren = button(r, "Renommer", COLORS.steel, "edit")
			box.Size = UDim2.new(1, -(placeRight(ren, 6) + 18), 0, 38)
			ren.Activated:Connect(function()
				send("Rename", { name = box.Text })
			end)
		end
		local leave =
			button(panel, state.role == "owner" and "Fermer mon studio" or "Quitter le studio", COLORS.steel, "exit")
		leave.LayoutOrder = nextOrder()
		leave.Activated:Connect(function()
			send("Leave")
		end)
	else
		section("Aucun studio", COLORS.text)
		label(panel, "Fonde un studio libre ou demande à rejoindre une équipe.", 22, COLORS.dim).LayoutOrder =
			nextOrder()
	end

	-- tous les studios
	section("Les 12 studios")
	for index, s in ipairs(state.studios) do
		local r = row(64)
		-- immeuble sur la couleur du studio
		UITheme.tile(r, { color = Layout.studioColor(index), size = 48, icon = "studios", letter = tostring(index) }).Position =
			UDim2.fromOffset(9, 8)
		local name = label(r, s.name, 26, COLORS.text, UITheme.Font)
		name.TextSize = 20
		name.TextWrapped = false
		name.TextTruncate = Enum.TextTruncate.AtEnd
		name.Position = UDim2.fromOffset(70, 7)
		name.Size = UDim2.new(1, -224, 0, 26)
		UITheme.outline(name, 2)
		local sub =
			label(r, s.owner and ("Directeur %s · %d/%d"):format(s.owner, s.size, s.max) or "Libre", 20, COLORS.dim)
		sub.TextSize = 17
		sub.Position = UDim2.fromOffset(70, 34)
		sub.Size = UDim2.new(1, -224, 0, 20)
		if not mine then
			if not s.owner then
				local b = button(r, "Fonder", COLORS.cyan, "flag")
				placeRight(b, 11)
				b.Activated:Connect(function()
					send("Claim", { index = index })
				end)
			elseif s.size < s.max then
				local b = button(r, "Demander", COLORS.steel, "knock")
				placeRight(b, 11)
				b.Activated:Connect(function()
					send("RequestJoin", { index = index })
				end)
			end
		elseif mine == index then
			local l = label(r, "Mon studio", 24, COLORS.green, UITheme.Font)
			l.TextSize = 18
			l.TextXAlignment = Enum.TextXAlignment.Right
			l.Position = UDim2.new(1, -134, 0, 20)
			l.Size = UDim2.fromOffset(120, 24)
			UITheme.outline(l, 2)
		end
	end
end

-- invitation reçue
local invitePanel = Instance.new("Frame")
invitePanel.Name = "InvitePanel"
invitePanel.AnchorPoint = Vector2.new(0.5, 0)
invitePanel.Position = UDim2.fromScale(0.5, 0.16)
invitePanel.Size = UDim2.fromOffset(440, 112)
invitePanel.Visible = false
invitePanel.Parent = gui
UITheme.stylePanel(invitePanel, 16)
UITheme.popOnShow(invitePanel, 0.8)
local inviteText = label(invitePanel, "", 44, COLORS.text, UITheme.MediumFont)
inviteText.Position = UDim2.fromOffset(16, 10)
inviteText.Size = UDim2.new(1, -32, 0, 40)
inviteText.TextXAlignment = Enum.TextXAlignment.Center
UITheme.labelIcon(inviteText, "bell", { size = 20, color = COLORS.cyan })
local accept = button(invitePanel, "Accepter", COLORS.cyan, "check")
local decline = button(invitePanel, "Refuser", COLORS.steel, "close")
-- groupe des deux boutons centré, même si leurs largeurs diffèrent
local pair = accept.Size.X.Offset + 12 + decline.Size.X.Offset
accept.Position = UDim2.new(0.5, -pair / 2, 0, 58)
decline.Position = UDim2.new(0.5, pair / 2 - decline.Size.X.Offset, 0, 58)
accept.Activated:Connect(function()
	send("RespondInvite", { accept = true })
end)
decline.Activated:Connect(function()
	send("RespondInvite", { accept = false })
end)

remote.OnClientEvent:Connect(function(kind, a, b, c)
	if kind == "State" and type(a) == "table" then
		-- studio fondé ou rejoint : confirmé par l'état envoyé par le serveur
		if state and not state.mine and a.mine then
			UITheme.play("Success")
			celebrate()
		end
		state = a
		if a.invite then
			if not invitePanel.Visible then
				UITheme.play("Notify")
			end
			inviteText.Text = ("%s t'invite à rejoindre %s"):format(tostring(a.invite.from), tostring(a.invite.name))
			-- la fenêtre suit la longueur du message (deux boutons au minimum, deux lignes au plus)
			local width = UITheme.textWidth(inviteText.Text, inviteText.TextSize, inviteText.Font)
			invitePanel.Size = UDim2.fromOffset(math.clamp(width + 80, 330, 460), 112)
			invitePanel.Visible = true
		else
			invitePanel.Visible = false
		end
		local mine = a.mine
		player:SetAttribute("AIC_HasStudio", mine ~= nil) -- local : conseil affiché par CityHUD
		if window.Visible then
			refreshPanel()
		end
	elseif kind == "Result" and b == false and type(c) == "string" then
		UITheme.play("Fail")
		notify(c)
	end
end)
remote:FireServer("GetState")

-- ------------------------------------------------------------------ zones (bandeau)

local lastZone = nil
local function zoneAt(pos)
	local flat = Vector3.new(pos.X, 0, pos.Z)
	local r = flat.Magnitude
	local angle = math.atan2(pos.X, -pos.Z) % (2 * math.pi)
	if r < Layout.MARKET_RADIUS then
		if r > 34 then
			local d = math.floor(angle / math.rad(60)) + 1
			local dept = Layout.DEPARTMENTS[d]
			return "dept" .. d, dept.letter .. ". " .. dept.title, dept.color
		end
		return "core", "AI CORE MARKET", COLORS.cyan
	end
	if r < Layout.PLAZA_RADIUS then
		return "plaza", "Esplanade du AI CORE MARKET", COLORS.cyan
	end
	local count = state and #state.studios or Layout.MAX_STUDIOS
	local step = 2 * math.pi / count
	local index = math.floor((angle + step / 2) / step) % count + 1
	local local_ = Layout.studioCFrame(index, count):PointToObjectSpace(Vector3.new(pos.X, 0, pos.Z))
	if math.abs(local_.X) < Layout.LOT_WIDTH / 2 and math.abs(local_.Z) < Layout.LOT_DEPTH / 2 then
		local s = state and state.studios[index]
		local who = s and s.owner and ("directeur " .. s.owner) or "place libre"
		return "studio" .. index, ("%s — %s"):format(studioName(index), who), Layout.studioColor(index)
	end
	local plot = Layout.plotCenter(index, count)
	local half = 80
	if math.abs(pos.X - plot.X) < half and math.abs(pos.Z - plot.Z) < half then
		return "plot" .. index, "Zone de jeux · " .. studioName(index), Layout.studioColor(index)
	end
	return "city", nil
end

task.spawn(function()
	while true do
		task.wait(0.5)
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root then
			local id, text, color = zoneAt(root.Position)
			if id ~= lastZone then
				lastZone = id
				-- ni sur l'écran d'arrivée, ni dans un jeu : le haut appartient au but et aux compteurs
				local quiet = player:GetAttribute("AIC_StartOpen") ~= nil
					or type(player:GetAttribute("AIC_Objective")) == "string"
				if text and not quiet then
					showBanner(text, color)
				end
			end
		end
	end
end)
