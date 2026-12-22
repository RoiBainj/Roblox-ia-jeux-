--!nonstrict
--[[
	ShopUI — pièces communes de la Boutique (AI_CORE_DevOSApps) et des stands (AI_CORE_Stands).

		ShopUI.statusOf(state, item) -> "buy" | "owned" | "included" | "equip" | "equipped" | "locked" | "director" | "surpassed"
		ShopUI.effectOf(itemId)      -> effet d'un matériel, en clair (« +5 % de visites »)
		ShopUI.purchase(item, status) -> action, payload à envoyer au serveur (EconomyNet)
		ShopUI.buyControl / priceLabel / themeCard / shopCard : `state` = dernier instantané reçu du serveur
	`status` des contrôles accepte aussi "running" (campagne de pub en cours).
]]

local Shared = script.Parent
local UITheme = require(Shared:WaitForChild("UITheme"))
local Catalog = require(Shared:WaitForChild("CityCatalog"))
local ThemeScenes = require(Shared:WaitForChild("ThemeScenes"))

local C = UITheme.Colors
UITheme.Tints.model = UITheme.Tints.tool -- les modèles IA remplacent les anciens outils

local ShopUI = {}

-- message affiché quand le serveur accepte l'action
ShopUI.Done = { Buy = "Acheté !", Equip = "Modèle équipé !", BuyAd = "Campagne lancée !" }

function ShopUI.statusOf(state, it)
	if it.kind == "model" and it.owned then
		return state.shop.model == it.id and "equipped" or "equip"
	elseif it.owned then
		return it.price == 0 and "included" or "owned"
	elseif it.locked then
		return "locked"
	elseif it.kind == "hardware" and not state.isOwner then
		return "director"
	elseif it.surpassed then
		return "surpassed"
	end
	return "buy"
end

function ShopUI.purchase(it, status)
	return status == "equip" and "Equip" or "Buy", { itemId = it.id }
end

function ShopUI.effectOf(itemId)
	local h = Catalog.findHardware(itemId)
	local effects = h and h.effects or {}
	if (effects.visits or 0) > 0 then
		return ("+%d %% de visites"):format(math.floor(effects.visits * 100 + 0.5))
	elseif effects.offlineHours then
		return ("+%d h de gains en ton absence"):format(effects.offlineHours)
	end
	return "Équipement de base"
end

function ShopUI.label(parent, props)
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

local label = ShopUI.label

function ShopUI.priceText(price)
	return price == 0 and "Gratuit" or UITheme.number(price)
end

local STATUS_TEXT = {
	owned = "✓ Acheté",
	included = "✓ Inclus",
	equipped = "✓ Équipé",
	director = "Réservé au directeur",
	running = "Déjà en cours",
	surpassed = "Tu as déjà mieux",
}

-- état d'un article déjà possédé ou indisponible, sinon bouton « Acheter »
function ShopUI.buyControl(state, card, price, status, lockText, props, onBuy)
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
	elseif status == "equip" then
		control = UITheme.depthButton(card, "Équiper", C.ok, { TextSize = 17, Font = UITheme.Font })
		control.Activated:Connect(onBuy)
	else
		local good = status == "owned" or status == "included" or status == "equipped"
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
local function priceColor(state, price, status)
	if status ~= "buy" then
		return C.faint
	end
	return state and state.devbux < price and C.danger or C.accent2
end

-- prix aligné à droite, avec la pièce DevBux (sauf « Gratuit »)
function ShopUI.priceLabel(state, card, price, status, props)
	local l = label(card, props)
	l.Font = UITheme.Font
	l.TextSize = 17
	l.TextColor3 = priceColor(state, price, status)
	l.TextXAlignment = Enum.TextXAlignment.Right
	l.Text = ShopUI.priceText(price)
	if price > 0 then
		UITheme.money(l, 24)
	end
	return l
end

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
function ShopUI.drawScene(parent, themeId)
	local s = ThemeScenes[themeId] or ThemeScenes.Night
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
function ShopUI.themeCard(state, parent, order, it, status, onBuy)
	local card = Instance.new("Frame")
	card.LayoutOrder = order
	card.Parent = parent
	UITheme.styleCard(card, 14)
	local view = ShopUI.drawScene(card, it.id)
	view.Position = UDim2.fromOffset(8, 8)
	view.Size = UDim2.new(1, -16, 0, 96)
	label(card, {
		Position = UDim2.fromOffset(12, 110),
		Size = UDim2.new(1, -110, 0, 24),
		Text = it.name,
		Font = UITheme.Font,
		TextSize = 18,
	})
	ShopUI.priceLabel(state, card, it.price, status, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 110),
		Size = UDim2.fromOffset(90, 24),
	})
	ShopUI.buyControl(state, card, it.price, status, ("Niveau %d requis"):format(it.level), {
		Position = UDim2.fromOffset(8, 140),
		Size = UDim2.new(1, -16, 0, 36),
	}, onBuy)
	return card
end

-- ligne d'article : tuile colorée, nom, détail, prix, puis état ou bouton
function ShopUI.shopCard(state, parent, order, item, onBuy)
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
	ShopUI.priceLabel(state, card, item.price, status, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -154, 0.5, 0),
		Size = UDim2.fromOffset(84, 22),
	})
	ShopUI.buyControl(state, card, item.price, status, item.lockText, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -14, 0.5, 0),
		Size = UDim2.fromOffset(126, 36),
	}, onBuy)
	return card
end

return ShopUI
