--!nonstrict
--[[
	ShopService — la Boutique : décors, modèles IA et matériel (CityCatalog), campagnes de pub BloxHub.

	ShopService.new({ bloxhub, studios, clock?, onHardware? })
		onHardware(studioIndex, pcTier) : appelé quand le PC d'un studio change (init.server met
		l'attribut AIC_PCTier sur le modèle du studio ; le PC 3D évolue à la tâche 10)

		:Buy(player, itemId)          -> (true) | (false, raison)
		:Equip(player, modelId)       -> (true) | (false, raison)
		:BuyAd(player, gameId, adId)  -> (true) | (false, raison)
		:Catalog(userId)              -> { level, devbux, items = {...}, ads = {...} } (pour l'app)
		:PCTierOf(studioIndex)        -> 1 à 5 (PC le plus puissant acheté par le directeur)
		:BonusOf(studioIndex)         -> bonus de visites des composants du directeur (0,05 = +5 %)
		:ApplyHardware(userId)        réapplique le PC du studio de ce directeur (à son arrivée)

	Règles : prix et niveaux lus dans CityCatalog, jamais envoyés par le client. Refus si article
	inconnu, déjà possédé, niveau insuffisant (« Niveau N requis ») ou solde insuffisant. Le matériel
	est réservé au directeur et s'applique à son studio. Une seule pub active à la fois par jeu.
	Achat = vérification puis débit sans rendre la main (aucun yield) : pas de double dépense.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("AI_CORE_Shared")
local Catalog = require(Shared:WaitForChild("CityCatalog"))
local Rules = require(Shared:WaitForChild("BloxHubRules"))

local ShopService = {}
ShopService.__index = ShopService

-- tous les articles achetables, avec leur genre
local function findItem(itemId)
	for _, t in ipairs(Catalog.Themes) do
		if t.id == itemId then
			return t, "theme"
		end
	end
	local model = Catalog.findModel(itemId)
	if model then
		return model, "model"
	end
	for _, h in ipairs(Catalog.Hardware) do
		if h.id == itemId then
			return h, "hardware"
		end
	end
	return nil
end

local function findAd(adId)
	for _, a in ipairs(Catalog.Ads) do
		if a.id == adId then
			return a
		end
	end
	return nil
end

-- article possédé d'office (décors de départ, PC Starter, articles gratuits)
local function ownedByDefault(item, kind)
	if kind == "theme" then
		return item.starter == true
	end
	return (item.price or 0) == 0
end

function ShopService.new(deps)
	assert(type(deps) == "table" and deps.bloxhub, "ShopService.new : bloxhub requis")
	return setmetatable({
		_hub = deps.bloxhub,
		_studios = deps.studios,
		_clock = deps.clock or os.time,
		_onHardware = deps.onHardware,
		_tiers = {}, -- studioIndex -> pcTier
		_bonus = {}, -- studioIndex -> bonus de visites des composants
	}, ShopService)
end

function ShopService:_owned(profile, item, kind)
	return ownedByDefault(item, kind) or profile.purchases[item.id] == true
end

-- PC le plus puissant possédé par un profil
local function bestPC(profile)
	local tier = 1
	for _, h in ipairs(Catalog.Hardware) do
		if h.kind == "PC" and (profile.purchases[h.id] or (h.price or 0) == 0) then
			tier = math.max(tier, h.tier or 1)
		end
	end
	return tier
end

-- PC moins puissant que celui du studio : l'acheter ne servirait à rien (seul le meilleur compte)
local function surpassed(profile, item)
	return item.kind == "PC" and (item.tier or 1) < bestPC(profile)
end

function ShopService:PCTierOf(studioIndex)
	return self._tiers[studioIndex] or 1
end

function ShopService:BonusOf(studioIndex)
	return self._bonus[studioIndex] or 0
end

function ShopService:ApplyHardware(userId)
	local profile = self._hub:GetProfile(userId)
	if not profile or not self._studios then
		return
	end
	local index, role = self._studios:RoleOf(userId)
	if index and role == "owner" then
		local tier = bestPC(profile)
		self._tiers[index] = tier
		self._bonus[index] = Catalog.componentBonus(profile.purchases)
		if self._onHardware then
			self._onHardware(index, tier)
		end
	end
end

function ShopService:Buy(player, itemId)
	local userId = player.UserId
	local profile = self._hub:GetProfile(userId)
	if not profile then
		return false, "Profil pas encore chargé : réessaie dans un instant."
	end
	local item, kind = findItem(itemId)
	if not item then
		return false, "Article inconnu."
	end
	if self:_owned(profile, item, kind) then
		return false, kind == "theme" and "Ce décor est déjà débloqué." or "Tu as déjà cet article."
	end
	local needed = item.level or 1
	if Rules.levelFor(profile.totalVisits) < needed then
		return false, ("Niveau %d requis."):format(needed)
	end
	if kind == "hardware" then
		local role
		if self._studios then
			role = select(2, self._studios:RoleOf(userId))
		end
		if role ~= "owner" then
			return false, "Le matériel est réservé au directeur du studio."
		end
		if surpassed(profile, item) then
			return false, "Ton studio a déjà un meilleur PC."
		end
	end
	local price = item.price or 0
	if not self._hub:Spend(userId, price) then
		return false, ("Solde insuffisant : %d DevBux requis."):format(price)
	end
	profile.purchases[item.id] = true
	if kind == "hardware" then
		self:ApplyHardware(userId)
	elseif kind == "model" then
		profile.model = item.id -- équipé dès l'achat
	end
	self._hub:Commit(userId)
	return true
end

-- équipe un modèle IA déjà acheté : les prochains jeux créés l'utilisent
function ShopService:Equip(player, itemId)
	local profile = self._hub:GetProfile(player.UserId)
	if not profile then
		return false, "Profil pas encore chargé : réessaie dans un instant."
	end
	local model = Catalog.findModel(itemId)
	if not model then
		return false, "Modèle inconnu."
	end
	if not self:_owned(profile, model, "model") then
		return false, "Achète d'abord ce modèle."
	end
	profile.model = model.id
	self._hub:Commit(player.UserId)
	return true
end

function ShopService:BuyAd(player, gameId, adId)
	local userId = player.UserId
	local profile = self._hub:GetProfile(userId)
	if not profile then
		return false, "Profil pas encore chargé : réessaie dans un instant."
	end
	local game
	for _, g in ipairs(profile.games) do
		if g.id == gameId then
			game = g
		end
	end
	if not game then
		return false, "Tu ne peux faire de la pub que pour tes propres jeux."
	end
	local ad = findAd(adId)
	if not ad then
		return false, "Campagne inconnue."
	end
	local now = self._clock()
	if type(game.ad) == "table" and type(game.ad.endsAt) == "number" and now < game.ad.endsAt then
		return false,
			("Une pub est déjà en cours pour ce jeu (encore %d min)."):format(math.ceil((game.ad.endsAt - now) / 60))
	end
	if not self._hub:Spend(userId, ad.price) then
		return false, ("Solde insuffisant : %d DevBux requis."):format(ad.price)
	end
	game.ad = { mult = ad.mult, endsAt = now + ad.minutes * 60, id = ad.id }
	self._hub:Commit(userId)
	return true
end

function ShopService:Catalog(userId)
	local profile = self._hub:GetProfile(userId)
	if not profile then
		return nil
	end
	local level = Rules.levelFor(profile.totalVisits)
	local items = {}
	local function add(list, kind)
		for _, item in ipairs(list) do
			table.insert(items, {
				id = item.id,
				name = item.name,
				kind = kind,
				hardwareKind = item.kind,
				tier = item.tier,
				price = item.price or 0,
				level = item.level or 1,
				owned = self:_owned(profile, item, kind),
				locked = level < (item.level or 1),
				surpassed = kind == "hardware" and surpassed(profile, item),
				description = item.description,
			})
		end
	end
	add(Catalog.Themes, "theme")
	add(Catalog.Models, "model")
	add(Catalog.Hardware, "hardware")
	local ads = {}
	for _, a in ipairs(Catalog.Ads) do
		table.insert(ads, { id = a.id, name = a.name, minutes = a.minutes, mult = a.mult, price = a.price })
	end
	return { level = level, devbux = profile.devbux, model = Catalog.modelOf(profile).id, items = items, ads = ads }
end

return ShopService
