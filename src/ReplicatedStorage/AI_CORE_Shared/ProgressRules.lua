--!nonstrict
--[[
	ProgressRules — règles de progression du joueur (fonctions pures, partagées client / serveur).
	Étoiles et score d'une partie, XP, niveaux, rangs, capacités, traînées, quêtes du jour,
	cadeau quotidien. Valeurs de départ, à équilibrer ensuite.
]]

local Rules = {}

Rules.MAX_LEVEL = 30
Rules.DASH_LEVEL = 2
Rules.DOUBLE_JUMP_LEVEL = 4
Rules.QUESTS_PER_DAY = 3
Rules.MAX_COMBO = 5

-- pouvoirs à ramasser (Engines/Extras les pose, AdventureRuntime les applique)
Rules.POWERS = {
	Speed = { name = "Vitesse", emoji = "⚡", seconds = 8, color = Color3.fromRGB(255, 196, 60) },
	Magnet = { name = "Aimant", emoji = "🧲", seconds = 10, color = Color3.fromRGB(240, 98, 150) },
	Shield = { name = "Bouclier", emoji = "🛡️", color = Color3.fromRGB(80, 190, 255) },
}
Rules.POWER_ORDER = { "Speed", "Magnet", "Shield" }

Rules.RANKS = {
	{ level = 1, name = "Débutant" },
	{ level = 3, name = "Joueur" },
	{ level = 6, name = "Habitué" },
	{ level = 10, name = "Expert" },
	{ level = 15, name = "Maître" },
	{ level = 20, name = "Champion" },
	{ level = 25, name = "Légende" },
}

local rgb = Color3.fromRGB
Rules.TRAILS = {
	{ id = "ciel", name = "Ciel", level = 3, colors = { rgb(120, 210, 255), rgb(255, 255, 255) } },
	{ id = "menthe", name = "Menthe", level = 6, colors = { rgb(92, 214, 150), rgb(210, 255, 225) } },
	{ id = "bonbon", name = "Bonbon", level = 9, colors = { rgb(255, 120, 190), rgb(190, 140, 255) } },
	{ id = "feu", name = "Feu", level = 12, colors = { rgb(255, 210, 80), rgb(240, 70, 40) } },
	{ id = "neon", name = "Néon", level = 16, colors = { rgb(80, 255, 230), rgb(150, 80, 255) } },
	{ id = "or", name = "Or", level = 20, colors = { rgb(255, 235, 150), rgb(255, 180, 30) } },
	{
		id = "arcenciel",
		name = "Arc-en-ciel",
		level = 25,
		colors = {
			rgb(255, 80, 80),
			rgb(255, 220, 80),
			rgb(80, 230, 130),
			rgb(80, 160, 255),
			rgb(190, 100, 255),
		},
	},
}

-- stat : champ du résumé de partie additionné à chaque victoire
Rules.QUESTS = {
	{ id = "items", text = "Rapporte %d objets à l'arrivée", stat = "items", goal = 20, devbux = 40, xp = 50 },
	{ id = "wins", text = "Termine %d jeux", stat = "wins", goal = 2, devbux = 40, xp = 50 },
	{ id = "bonus", text = "Trouve %d étoiles bonus", stat = "bonus", goal = 5, devbux = 60, xp = 60 },
	{ id = "stars", text = "Gagne %d étoiles de résultat", stat = "stars", goal = 5, devbux = 50, xp = 60 },
	{ id = "flawless", text = "Termine %d jeu sans mourir", stat = "flawless", goal = 1, devbux = 60, xp = 60 },
	{ id = "score", text = "Marque %d points", stat = "score", goal = 400, devbux = 50, xp = 50 },
	{ id = "powers", text = "Utilise %d pouvoirs", stat = "powers", goal = 3, devbux = 40, xp = 40 },
}

Rules.DAILY = { 20, 30, 40, 60, 80, 100, 200 }

-- ------------------------------------------------------------------ partie

function Rules.comboMultiplier(streak)
	return math.clamp(1 + math.floor((streak or 0) / 3), 1, Rules.MAX_COMBO)
end

-- étoiles : { finir, tous les bonus (ou tous les objets d'un jeu sans bonus), sans mourir }
-- ce que récompense la deuxième étoile, selon ce que le jeu contient :
-- "bonus", "items", "time" (objectif chrono) ou "win" (arène, survie : avoir gagné suffit)
function Rules.secondGoal(run)
	if (run.bonusTotal or 0) > 0 then
		return "bonus"
	elseif (run.itemTotal or 0) > 0 then
		return "items"
	elseif (run.parSeconds or 0) > 0 then
		return "time"
	end
	return "win"
end

function Rules.stars(run)
	local kind = Rules.secondGoal(run)
	local second = kind == "win"
		or kind == "bonus" and run.bonus >= run.bonusTotal
		or kind == "items" and run.items >= run.itemTotal
		or kind == "time" and (run.seconds or math.huge) <= run.parSeconds
	local goals = { true, second, run.deaths == 0 }
	local count = 0
	for _, done in ipairs(goals) do
		count += done and 1 or 0
	end
	return count, goals
end

-- XP d'une victoire ; repeats = victoires déjà comptées aujourd'hui sur ce même jeu
function Rules.winXP(run, stars, repeats)
	local base = 40 + 2 * math.min(run.items or 0, 30) + 5 * math.min(run.checkpoints or 0, 10) + 15 * stars
	local factor = ({ 1, 0.6, 0.4 })[(repeats or 0) + 1] or 0.25
	return math.floor(base * factor + 0.5)
end

-- ------------------------------------------------------------------ niveaux

function Rules.xpToNext(level)
	return 60 + 40 * level
end

-- -> niveau, XP dans ce niveau, XP nécessaire pour le suivant (nil au maximum)
function Rules.levelFor(xp)
	local level, left = 1, math.max(0, math.floor(tonumber(xp) or 0))
	while level < Rules.MAX_LEVEL and left >= Rules.xpToNext(level) do
		left -= Rules.xpToNext(level)
		level += 1
	end
	return level, left, level < Rules.MAX_LEVEL and Rules.xpToNext(level) or nil
end

function Rules.levelReward(level)
	return 20 + 10 * level
end

function Rules.rankFor(level)
	local rank = Rules.RANKS[1].name
	for _, r in ipairs(Rules.RANKS) do
		if level >= r.level then
			rank = r.name
		end
	end
	return rank
end

function Rules.trail(id)
	for _, t in ipairs(Rules.TRAILS) do
		if t.id == id then
			return t
		end
	end
	return nil
end

-- ce que débloque exactement ce niveau (textes affichés)
function Rules.unlocksAt(level)
	local list = {}
	if level == Rules.DASH_LEVEL then
		table.insert(list, "Ruée")
	end
	if level == Rules.DOUBLE_JUMP_LEVEL then
		table.insert(list, "Double saut")
	end
	for _, t in ipairs(Rules.TRAILS) do
		if t.level == level then
			table.insert(list, "Traînée " .. t.name)
		end
	end
	return list
end

-- -> niveau, { textes } du prochain déblocage, ou nil
function Rules.nextUnlock(level)
	for l = level + 1, Rules.MAX_LEVEL do
		local list = Rules.unlocksAt(l)
		if #list > 0 then
			return l, list
		end
	end
	return nil
end

-- ------------------------------------------------------------------ jour

function Rules.day(now)
	return math.floor(now / 86400)
end

function Rules.quest(id)
	for _, q in ipairs(Rules.QUESTS) do
		if q.id == id then
			return q
		end
	end
	return nil
end

-- 3 quêtes différentes, les mêmes toute la journée pour un joueur donné
function Rules.questsFor(userId, day)
	local rng = Random.new((math.abs(userId) % 1000003) * 31 + day)
	local pool = {}
	for _, q in ipairs(Rules.QUESTS) do
		table.insert(pool, q.id)
	end
	local out = {}
	for _ = 1, Rules.QUESTS_PER_DAY do
		table.insert(out, table.remove(pool, rng:NextInteger(1, #pool)))
	end
	return out
end

function Rules.dailyReward(streak)
	return Rules.DAILY[(math.max(streak, 1) - 1) % #Rules.DAILY + 1]
end

return Rules
