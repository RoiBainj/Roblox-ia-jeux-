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
UITheme.stylePanel(panel, 18)
UITheme.popOnShow(panel, 0.9)

local header = Instance.new("Frame")
header.Name = "Header"
header.BorderSizePixel = 0
header.Size = UDim2.new(1, 0, 0, HEADER)
header.Parent = panel
UITheme.corner(header, 18)
local tileSlot = Instance.new("Frame")
tileSlot.BackgroundTransparency = 1
tileSlot.Position = UDim2.fromOffset(16, 16)
tileSlot.Size = UDim2.fromOffset(52, 52)
tileSlot.Parent = header
local title = label(header, {
	Name = "Title",
	Position = UDim2.fromOffset(82, 12),
	Size = UDim2.new(1, -340, 0, 30),
	Font = UITheme.Font,
	TextSize = 26,
	TextColor3 = Color3.new(1, 1, 1),
})
local line = label(header, {
	Name = "Line",
	Position = UDim2.fromOffset(82, 42),
	Size = UDim2.new(1, -340, 0, 34),
	TextSize = 14,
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
})
UITheme.corner(balance, 12)
UITheme.money(balance, 26)
local closeButton = UITheme.depthButton(header, "X", C.danger, {
	Name = "Close",
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -16, 0.5, 0),
	Size = UDim2.fromOffset(44, 44),
	TextSize = 20,
}, { sound = false })

local message = label(panel, {
	Name = "Message",
	Position = UDim2.fromOffset(18, HEADER + 6),
	Size = UDim2.new(1, -36, 0, 22),
	Font = UITheme.MediumFont,
	TextSize = 15,
	TextColor3 = C.muted,
})

local body = Instance.new("ScrollingFrame")
body.Name = "Body"
body.BackgroundTransparency = 1
body.Position = UDim2.fromOffset(14, HEADER + 32)
body.Size = UDim2.new(1, -28, 1, -HEADER - 44)
body.CanvasSize = UDim2.new()
body.AutomaticCanvasSize = Enum.AutomaticSize.Y
body.Parent = panel
UITheme.styleScroll(body)
-- marge pour les filets des cartes, sinon rognés par la zone défilante
local bodyPad = Instance.new("UIPadding")
bodyPad.PaddingLeft, bodyPad.PaddingRight = UDim.new(0, 4), UDim.new(0, 12)
bodyPad.PaddingTop, bodyPad.PaddingBottom = UDim.new(0, 4), UDim.new(0, 8)
bodyPad.Parent = body

local function fit()
	local camera = Workspace.CurrentCamera
	local view = camera and camera.ViewportSize or Vector2.new(1280, 720)
	scale.Scale = math.clamp(view.Y / 720, 0.6, 1)
	layer.Size = UDim2.fromScale(1 / scale.Scale, 1 / scale.Scale)
	panel.Size =
		UDim2.fromOffset(math.min(WIDTH, view.X / scale.Scale - 24), math.min(HEIGHT, view.Y / scale.Scale - 24))
end

local function say(text, color)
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
	g.CellPadding = UDim2.fromOffset(12, 12)
	g.CellSize = UDim2.new(1 / columns, -math.ceil(12 * (columns - 1) / columns), 0, height)
	g.SortOrder = Enum.SortOrder.LayoutOrder
	g.Parent = body
end

local function heading(order, text)
	label(body, {
		Size = UDim2.new(1, 0, 0, 24),
		LayoutOrder = order,
		Text = text,
		Font = UITheme.MonoFont,
		TextSize = 13,
		TextColor3 = C.faint,
	})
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
	UITheme.styleCard(card, 14)
	local tile = UITheme.tile(
		card,
		{ color = look.color, size = 44, icon = AIPets.icon(it.id) or look.icon, letter = it.name:sub(1, 1) }
	)
	tile.Position = UDim2.fromOffset(12, 12)
	label(card, {
		Position = UDim2.fromOffset(66, 10),
		Size = UDim2.new(1, -76, 0, 24),
		Text = it.name,
		Font = UITheme.Font,
		TextSize = 18,
	})
	ShopUI.priceLabel(state, card, it.price, status, {
		Position = UDim2.fromOffset(66, 34),
		Size = UDim2.new(1, -78, 0, 24),
	}).TextXAlignment =
		Enum.TextXAlignment.Left
	label(card, {
		Position = UDim2.fromOffset(14, 66),
		Size = UDim2.new(1, -28, 1, -118),
		Text = table.concat(lines, "\n"),
		TextSize = 17,
		TextColor3 = C.text,
		TextWrapped = true,
		TextTruncate = Enum.TextTruncate.None,
		TextYAlignment = Enum.TextYAlignment.Top,
	})
	ShopUI.buyControl(state, card, it.price, status, ("Studio niveau %d requis"):format(it.level), {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 10, 1, -10),
		Size = UDim2.new(1, -20, 0, 36),
	}, request(it, status))
	if status == "equipped" then
		UITheme.stroke(card, C.ok).Thickness = 2
	end
	return card
end

local function items(kind, build)
	for i, it in ipairs(state.shop.items) do
		if it.kind == kind then
			local card = build(i, it)
			if it.id == focus then
				-- article du présentoir : cadre à la couleur du stand, et on défile jusqu'à lui
				focus = nil
				UITheme.stroke(card, LOOK[menu].color).Thickness = 3
				task.defer(function()
					if card.Parent then
						body.CanvasPosition =
							Vector2.new(0, (card.AbsolutePosition.Y - body.AbsolutePosition.Y) / scale.Scale - 8)
					end
				end)
			end
		end
	end
end

local RENDER = {}

function RENDER.models()
	grid(204)
	items("model", function(order, it)
		local perks = {}
		for _, perk in ipairs(Catalog.findModel(it.id).perks) do
			table.insert(perks, "• " .. perk)
		end
		return itemCard(order, it, LOOK.models, perks)
	end)
end

function RENDER.hardware()
	grid(174)
	items("hardware", function(order, it)
		return itemCard(order, it, LOOK.hardware, { ShopUI.effectOf(it.id), it.description })
	end)
end

function RENDER.themes()
	grid(186)
	items("theme", function(order, it)
		local status = ShopUI.statusOf(state, it)
		return ShopUI.themeCard(state, body, order, it, status, request(it, status))
	end)
end

function RENDER.business()
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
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
	heading(1, "TES JEUX")
	for i, g in ipairs(state.games) do
		local b = UITheme.depthButton(body, g.page.name or g.title, g == selected and C.accent or C.steel, {
			Size = UDim2.new(1, 0, 0, 36),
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
	heading(order, "CHIFFRES")
	local stats = Instance.new("Frame")
	stats.Size = UDim2.new(1, 0, 0, 72)
	stats.LayoutOrder = order + 1
	stats.Parent = body
	UITheme.styleCard(stats, 12)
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
		active and ("CAMPAGNE EN COURS : ×%d encore %d min"):format(ad.mult, math.ceil((ad.endsAt - now) / 60))
			or "PUBLICITÉ"
	)
	for i, campaign in ipairs(state.shop.ads) do
		ShopUI.shopCard(state, body, order + 2 + i, {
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
	if message.Text == "" then
		say(
			menu == "hardware" and not state.isOwner and "Fonde ton studio (bouton Studios) pour acheter du matériel."
				or ("Ton studio est au niveau %d."):format(state.level)
		)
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
	header.BackgroundColor3 = look.color:Lerp(Color3.new(0, 0, 0), 0.35)
	tileSlot:ClearAllChildren()
	UITheme.tile(tileSlot, { color = look.color, size = 52, icon = look.icon, letter = stand.title:sub(1, 1) })
	title.Text = stand.title
	line.Text = stand.vendor .. " : « " .. stand.line .. " »"
	say("")
	fit()
	body.CanvasPosition = Vector2.zero
	RENDER.refresh()
	panel.Visible = true
	UITheme.play("Open")
	remote:FireServer("GetState")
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
		if b then
			say(ShopUI.Done[a], C.ok)
			UITheme.burst(panel)
		else
			say(type(c) == "string" and c or "Refusé.", C.danger)
		end
	end
end)
