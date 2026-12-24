--!nonstrict
--[[
	AI_CORE_Stands — menus des stands de la ville (esplanade et départements du Market).

	Invite « Ouvrir » (AIC_Action = "Stand") : AIC_Menu désigne Catalog.Stands[menu], AIC_Item
	l'article mis en avant.
	  - models, hardware, themes : cartes à acheter (ou à équiper pour les modèles IA) ;
	  - business : chiffres d'un de ses jeux et campagnes de publicité ;
	  - store, publish, missions : l'application existante s'ouvre en ville (WindowManager.city).
	Le menu se ferme quand on s'éloigne, au PC, en jeu, ou si une autre fenêtre s'ouvre.
	Attribut local du joueur AIC_StandMenu = menu ouvert (AI_CORE_CityHUD le vide pour le fermer).

	Le client n'envoie que des demandes (AI_CORE_Economy) : prix, niveau et solde sont vérifiés par
	le serveur (ShopService), qui renvoie l'état à jour.
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("AI_CORE_Shared")
local UITheme = require(Shared:WaitForChild("UITheme"))
local Catalog = require(Shared:WaitForChild("CityCatalog"))
local ShopUI = require(Shared:WaitForChild("ShopUI"))
local AIPets = require(Shared:WaitForChild("AIPets"))
local WindowManager = require(Shared:WaitForChild("DevOS"):WaitForChild("WindowManager"))

local player = Players.LocalPlayer
local remote = ReplicatedStorage:WaitForChild("AI_CORE_Economy", 30)
if not remote then
	warn("[AI_CORE] Stands : RemoteEvent AI_CORE_Economy introuvable")
	return
end

local C = UITheme.Colors
local label = ShopUI.label
local WIDTH, HEIGHT = 800, 560
local HEADER = 84
local LEAVE_MARGIN = 10 -- studs au-delà de la portée de l'invite avant fermeture

local LOOK = {
	models = { color = UITheme.Tints.model, icon = "cerveau" },
	hardware = { color = UITheme.Tints.hardware, icon = "materiel" },
	themes = { color = UITheme.Tints.boutique, icon = "boutique" },
	business = { color = UITheme.Tints.stats, icon = "stats" },
}

local state = nil -- dernier instantané reçu du serveur
local menu, prompt, focus, gameId = nil, nil, nil, nil

-- ------------------------------------------------------------------ fenêtre

local gui = Instance.new("ScreenGui")
gui.Name = "AI_CORE_Stands"
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.DisplayOrder = 16
gui.Parent = player:WaitForChild("PlayerGui")

local layer = Instance.new("Frame")
layer.BackgroundTransparency = 1
layer.Parent = gui
local scale = Instance.new("UIScale")
scale.Parent = layer

local panel = Instance.new("Frame")
panel.Name = "Panel"
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.Active = true -- un clic dans le menu ne traverse pas vers le monde
panel.Visible = false
panel.Parent = layer
UITheme.stylePanel(panel, 22)
UITheme.popOnShow(panel, 0.6)

local head = UITheme.windowHeader(panel, { color = C.row, height = HEADER, radius = 22, big = true })
local header, title = head.bar, head.title
title.Position = UDim2.fromOffset(104, 6)
title.Size = UDim2.new(1, -360, 0, 38)
title.TextSize = 30
local line = label(header, {
	Name = "Line",
	Position = UDim2.fromOffset(104, 44),
	Size = UDim2.new(1, -360, 0, 34),
	Font = UITheme.MediumFont,
	TextSize = 15,
	ZIndex = 3,
	TextColor3 = Color3.new(1, 1, 1),
	TextWrapped = true,
	TextYAlignment = Enum.TextYAlignment.Top,
})
local balance = label(header, {
	Name = "Balance",
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -74, 0.5, 0),
	Size = UDim2.fromOffset(170, 40),
	Font = UITheme.Font,
	TextSize = 20,
	TextColor3 = C.accent2,
	TextXAlignment = Enum.TextXAlignment.Center,
	BackgroundTransparency = 0,
	BackgroundColor3 = C.bg,
	ZIndex = 3,
})
UITheme.corner(balance, 13)
UITheme.stroke(balance, C.ink).Thickness = 3
UITheme.outline(balance, 2)
UITheme.money(balance, 26)
local closeButton = UITheme.closeButton(header, 46, { Position = UDim2.new(1, -14, 0.5, 0), ZIndex = 3 })

local message = label(panel, {
	Name = "Message",
	Position = UDim2.fromOffset(110, HEADER + 8),
	Size = UDim2.new(1, -130, 0, 24),
	Font = UITheme.Font,
	TextSize = 17,
	ZIndex = 3,
	TextColor3 = C.muted,
})

local body = Instance.new("ScrollingFrame")
body.Name = "Body"
body.BackgroundTransparency = 1
body.Position = UDim2.fromOffset(14, HEADER + 34)
body.Size = UDim2.new(1, -28, 1, -HEADER - 46)
body.CanvasSize = UDim2.new()
body.ZIndex = 3
body.AutomaticCanvasSize = Enum.AutomaticSize.Y
body.Parent = panel
UITheme.styleScroll(body)
-- marge pour les filets des cartes, sinon rognés par la zone défilante
local bodyPad = Instance.new("UIPadding")
bodyPad.PaddingLeft, bodyPad.PaddingRight = UDim.new(0, 4), UDim.new(0, 12)
bodyPad.PaddingTop, bodyPad.PaddingBottom = UDim.new(0, 4), UDim.new(0, 14)
bodyPad.Parent = body

local function fit()
	local camera = Workspace.CurrentCamera
	local view = camera and camera.ViewportSize or Vector2.new(1280, 720)
	scale.Scale = math.clamp(view.Y / 720, 0.6, 1)
	layer.Size = UDim2.fromScale(1 / scale.Scale, 1 / scale.Scale)
	-- le logo dépasse en haut à gauche, la tranche en bas
	panel.Position = UDim2.new(0.5, 6, 0.5, 8)
	panel.Size =
		UDim2.fromOffset(math.min(WIDTH, view.X / scale.Scale - 48), math.min(HEIGHT, view.Y / scale.Scale - 48))
end

local hint = false -- le message affiché est l'astuce par défaut : elle suit l'état du joueur
local function say(text, color)
	hint = false
	message.Text = text
	message.TextColor3 = color or C.muted
end

-- ------------------------------------------------------------------ cartes

local function clearBody()
	for _, c in ipairs(body:GetChildren()) do
		if c:IsA("GuiObject") or c:IsA("UILayout") then
			c:Destroy()
		end
	end
end

local function grid(height)
	local columns = panel.Size.X.Offset >= 620 and 3 or 2
	local g = Instance.new("UIGridLayout")
	g.CellPadding = UDim2.fromOffset(16, 18)
	g.CellSize = UDim2.new(1 / columns, -math.ceil(16 * (columns - 1) / columns), 0, height)
	g.SortOrder = Enum.SortOrder.LayoutOrder
	g.Parent = body
end

local function heading(order, text)
	UITheme.sectionTitle(body, order, text)
end

local function request(it, status)
	return function()
		say("Un instant…")
		remote:FireServer(ShopUI.purchase(it, status))
	end
end

-- carte d'un modèle IA ou d'un matériel : tuile, nom, effets, prix, bouton
local function itemCard(order, it, look, lines)
	local status = ShopUI.statusOf(state, it)
	local card = Instance.new("Frame")
	card.LayoutOrder = order
	card.Parent = body
	UITheme.styleCard(card, 16, look.color)
	local img = UITheme.icon(AIPets.icon(it.id) or look.icon, 54)
	if img then
		img.AnchorPoint = Vector2.new(0.5, 0.5)
		img.Position = UDim2.fromOffset(38, 34)
		img.Parent = card
		UITheme.float(img, 2, 5)
	end
	UITheme.outline(
		label(card, {
			Position = UDim2.fromOffset(72, 12),
			Size = UDim2.new(1, -80, 0, 44),
			Text = it.name,
			Font = UITheme.Font,
			TextSize = 20,
			TextWrapped = true,
		}),
		2
	)
	label(card, {
		Position = UDim2.fromOffset(14, 66),
		Size = UDim2.new(1, -28, 1, -124),
		Font = UITheme.MediumFont,
		Text = table.concat(lines, "\n"),
		TextSize = 17,
		TextColor3 = C.text,
		TextWrapped = true,
		TextTruncate = Enum.TextTruncate.None,
		TextYAlignment = Enum.TextYAlignment.Top,
	})
	ShopUI.buyControl(state, card, it.price, status, ("Niveau %d"):format(it.level), {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 9, 1, -9),
		Size = UDim2.new(1, -18, 0, 42),
	}, request(it, status))
	if status == "equipped" then
		card:FindFirstChildOfClass("UIStroke").Color = C.ok
	end
	return card
end

local function items(kind, build)
	for i, it in ipairs(state.shop.items) do
		if it.kind == kind then
			local card = build(i, it)
			if it.id == focus then
				-- article du présentoir : cadre doré
				card:FindFirstChildOfClass("UIStroke").Color = C.accent2
				card.Name = "Focus" -- open() défile jusqu'à elle
			end
		end
	end
end

local RENDER = {}

function RENDER.models()
	grid(226)
	items("model", function(order, it)
		local perks = {}
		for _, perk in ipairs(Catalog.findModel(it.id).perks) do
			table.insert(perks, "• " .. perk)
		end
		return itemCard(order, it, LOOK.models, perks)
	end)
end

function RENDER.hardware()
	local member = state.role == "member"
	grid(member and 276 or 240)
	items("hardware", function(order, it)
		local status = ShopUI.cardStatus(state, it)
		return ShopUI.itemCard(state, body, order, {
			name = it.name,
			detail = ShopUI.bonusNote(state, it) or ShopUI.effectOf(it.id),
			detailLines = member and 3 or 1,
			price = it.price,
			status = status,
			lockText = ("Niveau %d"):format(it.level),
			tint = LOOK.hardware.color,
			preview = it.id,
			spinning = it.id == focus,
		}, request(it, status))
	end)
end

function RENDER.themes()
	grid(204)
	items("theme", function(order, it)
		local status = ShopUI.statusOf(state, it)
		return ShopUI.themeCard(state, body, order, it, status, request(it, status))
	end)
end

function RENDER.business()
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 14)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = body
	if #state.games == 0 then
		heading(1, "Aucun jeu publié pour l'instant.")
		label(body, {
			Size = UDim2.new(1, 0, 0, 24),
			LayoutOrder = 2,
			Text = "Crée un jeu au PC de ton studio, publie-le sur BloxHub, puis reviens lui faire de la pub.",
			TextSize = 15,
		})
		return
	end
	local selected = state.games[1]
	for _, g in ipairs(state.games) do
		if g.id == gameId then
			selected = g
		end
	end
	gameId = selected.id
	heading(1, "Tes jeux")
	for i, g in ipairs(state.games) do
		local b = UITheme.depthButton(body, g.page.name or g.title, g == selected and UITheme.Tints.stats or C.row, {
			Size = UDim2.new(1, 0, 0, 42),
			LayoutOrder = 1 + i,
			TextSize = 16,
		})
		b.Activated:Connect(function()
			gameId = g.id
			say("")
			RENDER.refresh()
		end)
	end
	local order = 100
	heading(order, "Chiffres")
	local stats = Instance.new("Frame")
	stats.Size = UDim2.new(1, 0, 0, 72)
	stats.LayoutOrder = order + 1
	stats.Parent = body
	UITheme.styleCard(stats, 15)
	for i, s in ipairs({
		{ "Visites", selected.stats.visits },
		{ "J'aime", selected.stats.likes },
		{ "En ligne", selected.onlineNow },
		{ "DevBux gagnés", selected.stats.devbux },
	}) do
		local x = UDim2.fromScale((i - 1) / 4, 0)
		label(stats, {
			Position = x + UDim2.fromOffset(0, 10),
			Size = UDim2.new(1 / 4, 0, 0, 28),
			Text = UITheme.short(s[2] or 0),
			Font = UITheme.Font,
			TextSize = 24,
			TextXAlignment = Enum.TextXAlignment.Center,
		})
		label(stats, {
			Position = x + UDim2.fromOffset(0, 40),
			Size = UDim2.new(1 / 4, 0, 0, 20),
			Text = s[1],
			TextColor3 = C.muted,
			TextXAlignment = Enum.TextXAlignment.Center,
		})
	end
	local now = Workspace:GetServerTimeNow()
	local ad = selected.ad
	local active = ad and ad.endsAt and ad.endsAt > now
	heading(
		order + 2,
		active and ("Campagne ×%d : encore %d min"):format(ad.mult, math.ceil((ad.endsAt - now) / 60)) or "Publicité"
	)
	local ads = Instance.new("Frame")
	ads.Name = "Ads"
	ads.BackgroundTransparency = 1
	ads.Size = UDim2.new(1, 0, 0, 214)
	ads.LayoutOrder = order + 3
	ads.Parent = body
	local columns = Instance.new("UIGridLayout")
	columns.CellSize = UDim2.new(1 / 3, -11, 1, 0)
	columns.CellPadding = UDim2.fromOffset(16, 16)
	columns.SortOrder = Enum.SortOrder.LayoutOrder
	columns.Parent = ads
	for i, campaign in ipairs(state.shop.ads) do
		ShopUI.itemCard(state, ads, i, {
			name = campaign.name,
			detail = ("Visites ×%d pendant %d min"):format(campaign.mult, campaign.minutes),
			price = campaign.price,
			status = active and "running" or "buy",
			tint = UITheme.Tints.ad,
			icon = "pub",
		}, function()
			say("Un instant…")
			remote:FireServer("BuyAd", { gameId = selected.id, adId = campaign.id })
		end)
	end
end

function RENDER.refresh()
	if not menu then
		return
	end
	clearBody()
	if not state or not state.shop then
		balance.Text = "…"
		heading(1, "Chargement…")
		return
	end
	UITheme.countTo(balance, state.devbux, UITheme.number)
	if hint or message.Text == "" then
		say(
			menu == "hardware"
					and not state.role
					and "Fonde ou rejoins un studio (bouton Studios) pour acheter du matériel."
				or ("Ton studio est au niveau %d."):format(state.level)
		)
		hint = true
	end
	RENDER[menu]()
end

-- ------------------------------------------------------------------ ouverture et fermeture

local function close()
	if not menu then
		return
	end
	menu, prompt, focus = nil, nil, nil
	panel.Visible = false
	player:SetAttribute("AIC_StandMenu", nil)
	UITheme.play("Close")
end

local function open(id, from, item)
	local stand, look = Catalog.Stands[id], LOOK[id]
	menu, prompt, focus = id, from, item
	player:SetAttribute("AIC_StandMenu", id)
	head.setLook(look.color, look.icon)
	title.Text = stand.title
	line.Text = stand.vendor .. " : « " .. stand.line .. " »"
	say("")
	fit()
	body.CanvasPosition = Vector2.zero
	RENDER.refresh()
	panel.Visible = true
	UITheme.play("Open")
	remote:FireServer("GetState")
	if item then
		-- après l'animation d'ouverture et l'arrivée de l'état, qui reconstruit la liste
		task.delay(0.5, function()
			local card = menu == id and focus == item and body:FindFirstChild("Focus", true)
			if card then
				local y = body.CanvasPosition.Y + (card.AbsolutePosition.Y - body.AbsolutePosition.Y) / scale.Scale - 8
				TweenService:Create(body, TweenInfo.new(0.3), { CanvasPosition = Vector2.new(0, y) }):Play()
			end
		end)
	end
end

closeButton.Activated:Connect(close)
player:GetAttributeChangedSignal("AIC_StandMenu"):Connect(function()
	if player:GetAttribute("AIC_StandMenu") == nil then
		close()
	end
end)

ProximityPromptService.PromptTriggered:Connect(function(triggered)
	if triggered:GetAttribute("AIC_Action") ~= "Stand" then
		return
	end
	local id = triggered:GetAttribute("AIC_Menu")
	local stand = Catalog.Stands[id]
	if not stand then
		return
	end
	if stand.app then
		close()
		if WindowManager.city then
			WindowManager.city(stand.app)
		end
	else
		open(id, triggered, triggered:GetAttribute("AIC_Item"))
	end
end)

-- hologramme touché au studio (AI_CORE_StudioInterior) : AIC_OpenStand = "menu|article|horodatage"
player:GetAttributeChangedSignal("AIC_OpenStand"):Connect(function()
	local id, item = string.match(player:GetAttribute("AIC_OpenStand") or "", "^(%w+)|(%w+)|")
	local interior = Workspace:FindFirstChild("AI_CORE_Interior")
	local anchor = interior and interior:FindFirstChild("StandAnchor")
	if RENDER[id] and Catalog.Stands[id] and anchor and not player:GetAttribute("AIC_AtPC") then
		open(id, anchor.StandPrompt, item)
	end
end)

for _, attribute in ipairs({ "AIC_AtPC", "AIC_Objective" }) do
	player:GetAttributeChangedSignal(attribute):Connect(function()
		if player:GetAttribute(attribute) ~= nil then
			close()
		end
	end)
end

-- le joueur s'éloigne du stand (ou réapparaît ailleurs)
task.spawn(function()
	while true do
		task.wait(0.3)
		if menu then
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			local part = prompt and prompt.Parent
			if
				not root
				or not part
				or not part:IsA("BasePart")
				or (root.Position - part.Position).Magnitude > prompt.MaxActivationDistance + LEAVE_MARGIN
			then
				close()
			end
		end
	end
end)

if Workspace.CurrentCamera then
	Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
end
fit()

-- ------------------------------------------------------------------ réseau
-- (les sons de réussite et de refus sont joués par AI_CORE_DevOSApps, pour toutes les demandes)

remote.OnClientEvent:Connect(function(kind, a, b, c)
	if kind == "State" and type(a) == "table" then
		state = a
		RENDER.refresh()
	elseif kind == "Result" and menu and ShopUI.Done[a] then
		if b and a == "ViewGear" then
			close() -- le joueur vient d'arriver devant l'article
		elseif b then
			say(ShopUI.Done[a], C.ok)
			UITheme.burst(panel)
		else
			say(type(c) == "string" and c or "Refusé.", C.danger)
		end
	end
end)
