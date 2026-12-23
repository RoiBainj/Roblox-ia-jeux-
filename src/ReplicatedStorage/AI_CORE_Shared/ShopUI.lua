--!nonstrict
--[[
	ShopUI — pièces communes de la Boutique (AI_CORE_DevOSApps) et des stands (AI_CORE_Stands).

		ShopUI.statusOf(state, item) -> "buy" | "owned" | "included" | "equip" | "equipped" | "locked" | "director" | "surpassed"
		ShopUI.effectOf(itemId)      -> effet d'un matériel, en clair (« +5 % de visites »)
		ShopUI.purchase(item, status) -> action, payload à envoyer au serveur (EconomyNet)
		ShopUI.buyControl / themeCard / itemCard : `state` = dernier instantané reçu du serveur
		ShopUI.THEME_COLORS[id]      -> couleur de la carte d'un décor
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

ShopUI.THEME_COLORS = {
	Jungle = Color3.fromRGB(38, 160, 92),
	Ice = Color3.fromRGB(46, 150, 222),
	Night = Color3.fromRGB(80, 96, 200),
	Lava = Color3.fromRGB(232, 98, 66),
	Candy = Color3.fromRGB(230, 74, 152),
	Space = Color3.fromRGB(122, 76, 216),
}

local STATUS_TEXT = {
	owned = "Acheté",
	included = "Inclus",
	equipped = "Équipé",
	director = "Réservé au directeur",
	running = "Déjà en cours",
	surpassed = "Tu as déjà mieux",
}

-- bouton vert au prix de l'article ; plaque grise s'il est déjà possédé ou indisponible
function ShopUI.buyControl(state, card, price, status, lockText, props, onBuy)
	local control
	if status == "buy" then
		-- solde insuffisant : bouton gris (le clic reste possible, le serveur explique le refus)
		local affordable = state ~= nil and state.devbux >= price
		control = UITheme.depthButton(
			card,
			ShopUI.priceText(price),
			affordable and C.go or C.off,
			{ TextSize = 21 },
			{ icon = price > 0 and "devbux" or nil }
		)
		control.Name = "Buy"
		control.Activated:Connect(onBuy)
	elseif status == "equip" then
		control = UITheme.depthButton(card, "Équiper", C.go, { TextSize = 19 })
		control.Activated:Connect(onBuy)
	else
		local good = status == "owned" or status == "included" or status == "equipped"
		local text = STATUS_TEXT[status] or lockText
		if status == "locked" and price > 0 then
			text ..= " · " .. ShopUI.priceText(price)
		end
		control = label(card, {
			Text = text,
			Font = UITheme.Font,
			TextSize = 18,
			TextColor3 = good and Color3.fromRGB(160, 255, 200) or C.text,
			TextXAlignment = Enum.TextXAlignment.Center,
			BackgroundTransparency = 0,
			BackgroundColor3 = C.off,
		})
		UITheme.corner(control, 11)
		UITheme.stroke(control, C.ink).Thickness = 2
		UITheme.outline(control, 1.5)
	end
	for k, v in pairs(props) do
		control[k] = v
	end
	return control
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

-- nom d'un article, en haut de sa carte
local function cardName(card, text)
	local l = label(card, {
		Name = "ItemName",
		Position = UDim2.fromOffset(8, 7),
		Size = UDim2.new(1, -16, 0, 26),
		Text = text,
		Font = UITheme.Font,
		TextSize = 20,
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	UITheme.outline(l, 2)
	return l
end

local BUY_PLACE = {
	AnchorPoint = Vector2.new(0, 1),
	Position = UDim2.new(0, 9, 1, -9),
	Size = UDim2.new(1, -18, 0, 42),
}

-- carte de décor à sa couleur : nom, vignette, puis le prix ou l'état
function ShopUI.themeCard(state, parent, order, it, status, onBuy)
	local card = Instance.new("Frame")
	card.LayoutOrder = order
	card.Parent = parent
	UITheme.styleCard(card, 16, ShopUI.THEME_COLORS[it.id] or C.row)
	cardName(card, it.name)
	local view = ShopUI.drawScene(card, it.id)
	view.Position = UDim2.fromOffset(12, 38)
	view.Size = UDim2.new(1, -24, 1, -101)
	UITheme.stroke(view, C.ink).Thickness = 3
	ShopUI.buyControl(state, card, it.price, status, ("Niveau %d"):format(it.level), BUY_PLACE, onBuy)
	return card
end

-- carte d'article : nom, grand logo qui flotte, détail, puis le prix ou l'état.
-- item : name, detail, price, status, lockText, tint, icon, detailLines (2 par défaut).
function ShopUI.itemCard(state, parent, order, item, onBuy)
	local card = Instance.new("Frame")
	card.LayoutOrder = order
	card.Parent = parent
	UITheme.styleCard(card, 16, item.tint)
	cardName(card, item.name)
	local lines = item.detailLines or 2
	local textHeight = lines * 18
	local slot = Instance.new("Frame")
	slot.Name = "IconSlot"
	slot.BackgroundTransparency = 1
	slot.Position = UDim2.fromOffset(0, 34)
	slot.Size = UDim2.new(1, 0, 1, -34 - 62 - textHeight)
	slot.Parent = card
	local img = UITheme.icon(item.icon, 78)
	if img then
		img.AnchorPoint = Vector2.new(0.5, 0.5)
		img.Position = UDim2.new(0.5, 0, 0.5, 2)
		img.Parent = slot
		UITheme.float(img, 4, 4)
	end
	local detail = label(card, {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 8, 1, -58),
		Size = UDim2.new(1, -16, 0, textHeight),
		Text = item.detail,
		Font = UITheme.MediumFont,
		TextSize = 16,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	UITheme.outline(detail, 1)
	ShopUI.buyControl(state, card, item.price, item.status, item.lockText, BUY_PLACE, onBuy)
	return card
end

return ShopUI
