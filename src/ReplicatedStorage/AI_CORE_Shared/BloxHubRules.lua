--!nonstrict
--[[
	BloxHubRules — formules de la plateforme BloxHub (fonctions pures, partagées client / serveur).

	Chaque minute, chaque jeu publié reçoit des visites simulées :
		visites/min = BASE_VISITS × qualité × page × pub × nouveauté × aléa(0,85–1,15)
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

-- Simule `minutes` minutes se terminant à `now` pour le jeu publié `g`.
-- Met à jour g.carry ; retourne { visits, likes, devbux } entiers (les stats ne sont pas touchées).
function Rules.tick(g, minutes, now, rng)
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
function Rules.onlineNow(g, now)
	local perMinute = Rules.BASE_VISITS
		* Rules.qualityFactor(g.qualityScore, g.builtCount)
		* Rules.pageFactor(g.page)
		* adOver(g.ad, now, now + 1)
		* Rules.noveltyFactor(ageMinutes(g, now), g.boost)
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
