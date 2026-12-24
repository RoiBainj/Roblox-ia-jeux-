--!nonstrict
--[[
	ShopService — la Boutique : décors, modèles IA et matériel (CityCatalog), campagnes de pub BloxHub.

	ShopService.new({ bloxhub, studios, clock?, onHardware? })
		onHardware(studioIndex, pcTier, state) : état visible du studio (HubManager:ApplyStudioState)
			state = { room = "3|GPUNova", desks = { [1..7] = { userId, name, gear } },
				game = { name, theme?, visits? }?, trophies = { published, visits, level }? }

		:Buy(player, itemId)          -> (true) | (false, raison)
		:Equip(player, modelId)       -> (true) | (false, raison)
		:BuyAd(player, gameId, adId)  -> (true) | (false, raison)
		:Catalog(userId)              -> { level, devbux, items = {...}, ads = {...} } (pour l'app)
		:PCTierOf(studioIndex)        -> 1 à 5 (PC le plus puissant acheté par le directeur)
		:BonusOf(studioIndex)         -> bonus de visites des composants du directeur (0,05 = +5 %)
		:Sync(studioIndex?)           recalcule un studio, ou tous (équipe, profils ou jeux changés)
		:ApplyHardware(userId)        recalcule le studio de ce joueur (à son arrivée, après un achat)

	Règles : prix et niveaux lus dans CityCatalog, jamais envoyés par le client. Refus si article
	inconnu, déjà possédé, niveau insuffisant (« Niveau N requis ») ou solde insuffisant. Le matériel
	d'un membre équipe son bureau ; seul celui du directeur donne niveau et bonus au studio. Une seule pub active à la fois par jeu.
	Achat = vérification puis débit sans rendre la main (aucun yield) : pas de double dépense.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("AI_CORE_Shared")
local Catalog = require(Shared:WaitForChild("CityCatalog"))
local Rules = require(Shared:WaitForChild("BloxHubRules"))
local StudioGear = require(Shared:WaitForChild("StudioGear"))

local DESKS = 7 -- bureaux par studio (InteriorLayout.DESKS)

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

-- état visible d'un studio : bureau 1 et salle = directeur, bureaux 2 à 7 = membres
function ShopService:_syncStudio(index)
	local crew = self._studios:Crew(index)
	local desks = {}
	for i = 1, DESKS do
		local seat = crew.seats[i]
		local profile = seat and self._hub:GetProfile(seat.userId)
		desks[i] = {
			userId = seat and seat.userId or 0,
			name = seat and seat.name or "",
			gear = StudioGear.encode(StudioGear.of(profile and profile.purchases)),
		}
	end
	local boss = crew.owner and self._hub:GetProfile(crew.owner)
	local gear = StudioGear.of(boss and boss.purchases)
	self._tiers[index] = gear.pc
	self._bonus[index] = boss and Catalog.componentBonus(boss.purchases) or 0
	if self._onHardware then
		self._onHardware(index, gear.pc, {
			room = StudioGear.encode(gear),
			desks = desks,
			game = boss and self._hub:PlotGame(crew.owner) or nil,
			trophies = boss and {
				published = #boss.games,
				visits = boss.totalVisits,
				level = Rules.levelFor(boss.totalVisits),
			} or nil,
		})
	end
end

function ShopService:Sync(index)
	if index then
		self:_syncStudio(index)
		return
	end
	for i = 1, self._studios:Count() do
		self:_syncStudio(i)
	end
end

function ShopService:ApplyHardware(userId)
	local index = self._studios and self._studios:RoleOf(userId)
	if index then
		self:Sync(index)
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
		if not (self._studios and self._studios:RoleOf(userId)) then
			return false, "Rejoins ou fonde un studio pour acheter du matériel."
		end
		if surpassed(profile, item) then
			return false, "Tu as déjà un meilleur PC."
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
