--!nonstrict
--[[
	BloxHubRules — formules de la plateforme BloxHub (fonctions pures, partagées client / serveur).

	Chaque minute, chaque jeu publié reçoit des visites simulées :
		visites/min = BASE_VISITS × qualité × page × pub × nouveauté × matériel × aléa(0,85–1,15)
	puis :
		taux de retour = 0,1 + 0,4 × score
		DevBux         = visites × (0,5 + 0,5 × retour)
		j'aime         = visites × (0,05 + 0,15 × score)
	Les résultats sont arrondis à l'entier inférieur ; les fractions sont gardées dans game.carry
	et reportées au tick suivant (rien ne se perd, même avec des ticks d'une minute).

	La nouveauté et la pub sont moyennées sur l'intervalle du tick : 60 ticks d'une minute
	rapportent autant qu'un tick de 60 minutes (rattrapage hors ligne compris).
	Valeurs de départ, à équilibrer ensuite.

	Temps : `now` et `publishedAt` en secondes (os.time), durées en minutes.
]]

local Rules = {}

Rules.BASE_VISITS = 4
Rules.MAX_CATCHUP_MIN = 480 -- rattrapage hors ligne limité à 8 h
Rules.REAL_VISIT_DEVBUX = 10 -- une vraie visite (dalle « Jouer ») rapporte davantage
Rules.NOVELTY_HALF_LIFE_MIN = 120 -- constante de temps de la décroissance de la nouveauté
Rules.LEVELS = { 0, 200, 800, 2500, 6000, 12000, 25000, 50000 }
Rules.MAX_GAMES = 20 -- jeux publiés par joueur
Rules.NAME_MIN, Rules.NAME_MAX, Rules.DESCRIPTION_MAX = 3, 40, 200

-- icônes proposées pour la page BloxHub (assets/uploaded_ui.json) : seules celles-ci sont acceptées
Rules.ICON_NAMES = { "game", "trophy", "gem", "heart", "flag", "target", "timer", "bolt", "studio", "mechanic" }
local ICON_IDS = {
	game = "rbxassetid://113476974235408",
	trophy = "rbxassetid://93716882054892",
	gem = "rbxassetid://88303557059326",
	heart = "rbxassetid://92548845643252",
	flag = "rbxassetid://107128045012240",
	target = "rbxassetid://83419754069036",
	timer = "rbxassetid://140103948124167",
	bolt = "rbxassetid://124068999686244",
	studio = "rbxassetid://135952906404168",
	mechanic = "rbxassetid://123675468414002",
}
Rules.ICONS = {}
for _, name in ipairs(Rules.ICON_NAMES) do
	table.insert(Rules.ICONS, ICON_IDS[name])
end

function Rules.isIcon(id)
	return type(id) == "string" and table.find(Rules.ICONS, id) ~= nil
end

local RECIPE_ICONS = {
	obby = "flag",
	tower = "trophy",
	race = "timer",
	arena = "target",
	survival = "heart",
	treasure = "gem",
}

local function shorten(text, max)
	local stop = (utf8.len(text) or 0) > max and utf8.offset(text, max + 1)
	return stop and text:sub(1, stop - 1) or text
end

-- première lettre en majuscule, accents compris (string.upper ne connaît que l'ASCII)
local ACCENTS = {
	["à"] = "À",
	["â"] = "Â",
	["ç"] = "Ç",
	["é"] = "É",
	["è"] = "È",
	["ê"] = "Ê",
	["î"] = "Î",
	["ô"] = "Ô",
}
local function capitalize(text)
	local first = text:match("^[%z\1-\127\194-\244][\128-\191]*")
	return first and (ACCENTS[first] or first:upper()) .. text:sub(#first + 1) or text
end

-- page prête à publier, à partir du jeu posé sur le terrain
function Rules.defaultPage(draft)
	local name = type(draft.title) == "string" and draft.title or ""
	return {
		name = (utf8.len(name) or 0) >= Rules.NAME_MIN and shorten(name, Rules.NAME_MAX) or "Mon jeu",
		icon = ICON_IDS[RECIPE_ICONS[draft.recipe] or "game"],
		description = shorten(capitalize(type(draft.pitch) == "string" and draft.pitch or ""), Rules.DESCRIPTION_MAX),
	}
end

-- page à proposer pour la version modifiée d'un jeu déjà publié : celle en ligne, mais le nom donné
-- d'office suit le jeu (« Édition Glaciale » devenu « Édition Nocturne ») ; un nom choisi reste
function Rules.updatedPage(game, draft)
	local page = table.clone(game.page)
	if page.name == Rules.defaultPage(game).name then
		page.name = Rules.defaultPage(draft).name
	end
	return page
end

local function filled(v)
	return type(v) == "string" and v:match("%S") ~= nil
end

-- qualité : score du QualityEngine (0–1) et mécaniques réellement construites
function Rules.qualityFactor(score, builtCount)
	score = math.clamp(tonumber(score) or 0, 0, 1)
	builtCount = math.max(0, tonumber(builtCount) or 0)
	return (0.3 + 0.7 * score) * (1 + 0.15 * builtCount)
end

-- page BloxHub : chaque élément manquant (icône, description) pénalise
function Rules.pageFactor(page)
	page = type(page) == "table" and page or {}
	local f = 1
	if not filled(page.icon) then
		f *= 0.6
	end
	if not filled(page.description) then
		f *= 0.6
	end
	return f
end

-- bonus du PC du studio (tier 1 = PC Starter ... 5 = AI Supercomputer) : +5 % par niveau
-- `bonus` : composants du studio (CityCatalog.componentBonus)
function Rules.hardwareFactor(pcTier, bonus)
	pcTier = math.clamp(math.floor(tonumber(pcTier) or 1), 1, 5)
	return 1 + 0.05 * (pcTier - 1) + (tonumber(bonus) or 0)
end

-- nouveauté à un instant donné (ageMin minutes après la publication)
function Rules.noveltyFactor(ageMin, boost)
	return 1 + math.min(3, 2 * math.exp(-math.max(0, ageMin) / Rules.NOVELTY_HALF_LIFE_MIN) + (boost or 0))
end

-- nouveauté moyenne sur [age0, age0 + minutes] (intégrale de la décroissance exponentielle)
local function noveltyOver(age0, minutes, boost)
	local tau = Rules.NOVELTY_HALF_LIFE_MIN
	age0 = math.max(0, age0)
	local avgDecay = 2 * tau / minutes * (math.exp(-age0 / tau) - math.exp(-(age0 + minutes) / tau))
	return 1 + math.min(3, avgDecay + (boost or 0))
end

-- multiplicateur de pub moyen sur l'intervalle [startTime, endTime] (secondes)
local function adOver(ad, startTime, endTime)
	if type(ad) ~= "table" or type(ad.mult) ~= "number" or type(ad.endsAt) ~= "number" then
		return 1
	end
	local covered = math.clamp((ad.endsAt - startTime) / (endTime - startTime), 0, 1)
	return 1 + (ad.mult - 1) * covered
end

local function ageMinutes(g, now)
	return ((now or 0) - (tonumber(g.publishedAt) or 0)) / 60
end

-- Simule `minutes` minutes se terminant à `now` pour le jeu publié `g` (pcTier : PC du studio).
-- Met à jour g.carry ; retourne { visits, likes, devbux } entiers (les stats ne sont pas touchées).
function Rules.tick(g, minutes, now, rng, pcTier, bonus)
	g.carry = type(g.carry) == "table" and g.carry or {}
	local carry = g.carry
	for _, k in ipairs({ "visits", "likes", "devbux" }) do
		carry[k] = tonumber(carry[k]) or 0
	end
	minutes = tonumber(minutes) or 0
	if minutes <= 0 then
		return { visits = 0, likes = 0, devbux = 0 }
	end
	local score = math.clamp(tonumber(g.qualityScore) or 0, 0, 1)
	local endTime = now
	local startTime = now - minutes * 60
	local perMinute = Rules.BASE_VISITS
		* Rules.qualityFactor(score, g.builtCount)
		* Rules.pageFactor(g.page)
		* adOver(g.ad, startTime, endTime)
		* noveltyOver(ageMinutes(g, startTime), minutes, g.boost)
		* Rules.hardwareFactor(pcTier, bonus)
	local jitter = rng and rng:NextNumber(0.85, 1.15) or 1
	local visits = perMinute * minutes * jitter
	local returnRate = 0.1 + 0.4 * score
	local raw = {
		visits = visits,
		devbux = visits * (0.5 + 0.5 * returnRate),
		likes = visits * (0.05 + 0.15 * score),
	}
	local out = {}
	for k, v in pairs(raw) do
		local total = v + carry[k]
		out[k] = math.floor(total)
		carry[k] = total - out[k]
	end
	return out
end

-- joueurs « en ligne » affichés : visites par minute à cet instant × 5
function Rules.onlineNow(g, now, pcTier, bonus)
	local perMinute = Rules.BASE_VISITS
		* Rules.qualityFactor(g.qualityScore, g.builtCount)
		* Rules.pageFactor(g.page)
		* adOver(g.ad, now, now + 1)
		* Rules.noveltyFactor(ageMinutes(g, now), g.boost)
		* Rules.hardwareFactor(pcTier, bonus)
	return math.floor(perMinute * 5)
end

-- niveau du studio (1 à #LEVELS) selon le total de visites cumulées de tous ses jeux
function Rules.levelFor(totalVisits)
	totalVisits = tonumber(totalVisits) or 0
	local level = 1
	for i, threshold in ipairs(Rules.LEVELS) do
		if totalVisits >= threshold then
			level = i
		end
	end
	return level
end

return Rules
