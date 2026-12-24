--!nonstrict
--[[
	PromptEngine — analyse d'une demande en français ou en anglais.

	LIMITE ASSUMÉE : c'est un analyseur À RÈGLES ET MOTS-CLÉS (analysis.method == "rules").
	Il ne comprend pas le langage naturel comme un grand modèle de langage : il repère des mots,
	des genres et des structures de phrases simples. Ce qu'il ne reconnaît pas est renvoyé dans
	`unknownFeatures` (jamais ignoré silencieusement, jamais présenté comme compris).

	Extensible sans modifier ce fichier :
		:AddGenreRule(genre, keywords, impliedMechanics?)
		:AddGoalRule(goalId, keywords)
		:AddConstraintRule(constraintId, keywords)

	API :
		PromptEngine.new(errorManager)
		:Analyze(prompt, mechanicCatalog) -> (Analysis) | (nil, ErrorRecord)
			mechanicCatalog = { { id = "Zombies", keywords = { "zombie", "undead" } }, ... }
]]

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Recipes = require(script.Parent.Recipes)

local PromptEngine = {}
PromptEngine.__index = PromptEngine

local ACCENTS = {
	["é"] = "e",
	["è"] = "e",
	["ê"] = "e",
	["ë"] = "e",
	["É"] = "e",
	["È"] = "e",
	["Ê"] = "e",
	["à"] = "a",
	["â"] = "a",
	["ä"] = "a",
	["À"] = "a",
	["Â"] = "a",
	["î"] = "i",
	["ï"] = "i",
	["Î"] = "i",
	["ô"] = "o",
	["ö"] = "o",
	["Ô"] = "o",
	["ù"] = "u",
	["û"] = "u",
	["ü"] = "u",
	["Ù"] = "u",
	["ç"] = "c",
	["Ç"] = "c",
	["œ"] = "oe",
	["æ"] = "ae",
}

local FR_WORDS = {
	"le",
	"la",
	"les",
	"un",
	"une",
	"des",
	"avec",
	"pour",
	"et",
	"dans",
	"jeu",
	"cree",
	"moi",
	"sans",
	"qui",
	"du",
	"veux",
}
local EN_WORDS =
	{ "the", "a", "an", "with", "for", "and", "in", "game", "create", "make", "me", "without", "that", "of", "want" }

local STOPWORDS = {}
for w in
	([[le la les un une des de du d l et ou and or the a an of for with avec pour dans in on sur sans without
	cree creer cr fais faire make create build moi me je veux want i jeu jeux game games qui that plein lot lots
	beaucoup many some type genre style simple petit grand systeme systemes system systems un une ce cet cette
	this that il y a has have there est are is be to au aux en par plus more tres very ainsi aussi also]]):gmatch(
		"%S+"
	)
do
	STOPWORDS[w] = true
end

local function normalize(text)
	local t = text
	for from, to in pairs(ACCENTS) do
		t = t:gsub(from, to)
	end
	t = t:lower()
	t = t:gsub("[^%w]", " ") -- tout ce qui n'est pas lettre/chiffre ASCII (y compris restes non-ASCII)
	t = t:gsub("%s+", " ")
	return (t:match("^%s*(.-)%s*$"))
end

-- Retourne le mot-clé correspondant dans `padded` (texte entouré d'espaces) ou nil.
local function matchKeyword(padded, kw)
	if kw:sub(-1) == "*" then
		local stem = kw:sub(1, -2)
		return padded:find(" " .. stem, 1, true) ~= nil
	end
	for _, suffix in ipairs({ "", "s", "x", "es" }) do
		if padded:find(" " .. kw .. suffix .. " ", 1, true) then
			return true
		end
	end
	return false
end

-- Position de la DERNIÈRE occurrence d'un des mots-clés (0 si absent).
local function lastPosition(padded, keywords)
	local best = 0
	for _, kw in ipairs(keywords) do
		local needles = {}
		if kw:sub(-1) == "*" then
			needles = { " " .. kw:sub(1, -2) }
		else
			for _, suffix in ipairs({ "", "s", "x", "es" }) do
				table.insert(needles, " " .. kw .. suffix .. " ")
			end
		end
		for _, needle in ipairs(needles) do
			local from = 1
			while true do
				local i = padded:find(needle, from, true)
				if not i then
					break
				end
				best = math.max(best, i)
				from = i + 1
			end
		end
	end
	return best
end

-- Familles de contraintes exclusives : si plusieurs sont citées (conversation cumulée :
-- « facile » puis « plus difficile », « décor lave » puis « décor espace »), la DERNIÈRE citée gagne.
local EXCLUSIVE_FAMILIES = { "Difficulty:", "Theme:", "Length:" }

local function matchedKeywords(padded, keywords)
	local found = {}
	for _, kw in ipairs(keywords) do
		if matchKeyword(padded, kw) then
			table.insert(found, kw)
		end
	end
	return found
end

function PromptEngine.new(errorManager)
	local self = setmetatable({ _errors = errorManager }, PromptEngine)
	self._genres = {}
	self._goals = {}
	self._constraints = {}

	self:AddGenreRule("obby", { "obby", "parkour", "obstacle*" }, { "Parkour" })
	self:AddGenreRule("survival", { "survie", "survival", "survi*" }, { "Survival" })
	self:AddGenreRule("horror", { "horreur", "horror", "effrayant", "scary", "peur" }, {})
	self:AddGenreRule("adventure", { "aventure", "adventure", "quete", "quest" }, { "Exploration" })
	self:AddGenreRule("tycoon", { "tycoon", "usine", "factory" }, { "Economy" })
	self:AddGenreRule("simulator", { "simulator", "simulateur", "simulation" }, { "Progression" })
	self:AddGenreRule("racing", { "course", "racing", "race", "circuit" }, {})
	self:AddGenreRule("fighting", { "combat*", "fighting", "arene", "arena", "pvp" }, { "Combat" })
	self:AddGenreRule("farming", { "ferme", "farm*", "agricul*" }, { "Farming" })

	self:AddGoalRule("Survive", { "survi*" })
	self:AddGoalRule("Escape", { "echap*", "escape", "evader" })
	self:AddGoalRule("ReachGoal", { "atteindre", "reach", "arriver", "arrivee", "fin du niveau", "finish line" })
	self:AddGoalRule("Win", { "gagner", "win", "victoire", "victory" })
	self:AddGoalRule("CollectItems", { "collect*", "ramass*", "recuper*" })
	self:AddGoalRule("Explore", { "explor*", "decouv*", "discover*" })
	self:AddGoalRule("Build", { "construire", "construction", "building" })
	self:AddGoalRule("Defeat", { "battre", "defeat", "tuer", "kill", "eliminer" })

	self:AddConstraintRule("Platform:Mobile", { "mobile", "telephone", "phone" })
	self:AddConstraintRule("Players:Solo", { "solo", "seul", "single player" })
	self:AddConstraintRule("Players:Multiplayer", { "multijoueur", "multiplayer", "coop*" })
	self:AddConstraintRule("Length:Short", { "court", "courte", "short", "rapide", "quick" })
	self:AddConstraintRule("Length:Long", { "long", "longue", "immense", "geant", "huge" })
	self:AddConstraintRule("Twist:Boss", { "boss", "dragon" })
	self:AddConstraintRule("Difficulty:Hard", { "difficile", "hard", "dur", "impossible", "extreme", "hardcore" })
	self:AddConstraintRule("Difficulty:Easy", { "facile", "easy", "simple", "tranquille" })
	-- Décors (appliqués après construction : couleurs et matériaux uniquement)
	self:AddConstraintRule("Theme:Lava", { "lave", "lava", "volcan*", "feu", "fire", "magma" })
	self:AddConstraintRule(
		"Theme:Ice",
		{ "glace", "ice", "neige", "snow", "givre", "hiver", "winter", "banquise", "glacier" }
	)
	self:AddConstraintRule("Theme:Jungle", { "jungle", "foret", "forest", "nature", "tropical", "tropicale" })
	self:AddConstraintRule("Theme:Space", {
		"espace",
		"space",
		"galax*",
		"cosmos",
		"cosmique",
		"lune",
		"moon",
		"planete",
		"planet",
		"spatial",
		"spatiale",
	})
	self:AddConstraintRule("Theme:Candy", { "bonbon*", "candy", "sucre*", "gateau*", "cake", "pastel", "friandise*" })
	self:AddConstraintRule(
		"Theme:Night",
		{ "nuit", "night", "nocturne", "sombre", "dark", "hante", "hantee", "horreur", "horror" }
	)

	return self
end

function PromptEngine:AddGenreRule(genre, keywords, impliedMechanics)
	table.insert(self._genres, { genre = genre, keywords = keywords, implied = impliedMechanics or {} })
end

function PromptEngine:AddGoalRule(goalId, keywords)
	table.insert(self._goals, { id = goalId, keywords = keywords })
end

function PromptEngine:AddConstraintRule(constraintId, keywords)
	table.insert(self._constraints, { id = constraintId, keywords = keywords })
end

local function detectLanguage(tokens)
	local fr, en = 0, 0
	local frSet, enSet = {}, {}
	for _, w in ipairs(FR_WORDS) do
		frSet[w] = true
	end
	for _, w in ipairs(EN_WORDS) do
		enSet[w] = true
	end
	for _, tok in ipairs(tokens) do
		if frSet[tok] then
			fr += 1
		end
		if enSet[tok] then
			en += 1
		end
	end
	if fr == 0 and en == 0 then
		return "unknown"
	end
	return fr >= en and "fr" or "en"
end

local function splitTokens(text)
	local tokens = {}
	for tok in text:gmatch("%S+") do
		table.insert(tokens, tok)
	end
	return tokens
end

-- Découpe en segments (virgules, "et", "avec"...) pour repérer les fonctionnalités non reconnues.
local function splitClauses(original)
	local clauses = {}
	-- on découpe l'original sur ponctuation forte, puis on normalise chaque morceau
	local pieces = {}
	local cur = ""
	for ch in original:gmatch(utf8.charpattern) do
		if ch == "," or ch == ";" or ch == "." or ch == "+" or ch == "&" then
			table.insert(pieces, cur)
			cur = ""
		else
			cur ..= ch
		end
	end
	table.insert(pieces, cur)
	for _, piece in ipairs(pieces) do
		local n = normalize(piece)
		-- coupe aussi sur les conjonctions
		local padded = " " .. n .. " "
		for _, sep in ipairs({ " et ", " and ", " avec ", " with ", " plus " }) do
			padded = padded:gsub(sep, " | ")
		end
		for part in padded:gmatch("[^|]+") do
			local c = part:match("^%s*(.-)%s*$")
			if c ~= "" then
				table.insert(clauses, c)
			end
		end
	end
	return clauses
end

-- Quantités explicites : « 20 pièces », « dix plateformes »... -> { Collectibles.count = 20, ... }
local NUMBER_WORDS = {
	un = 1,
	deux = 2,
	trois = 3,
	quatre = 4,
	cinq = 5,
	six = 6,
	sept = 7,
	huit = 8,
	neuf = 9,
	dix = 10,
	quinze = 15,
	vingt = 20,
	trente = 30,
	cinquante = 50,
	two = 2,
	three = 3,
	four = 4,
	five = 5,
	seven = 7,
	eight = 8,
	nine = 9,
	ten = 10,
	fifteen = 15,
	twenty = 20,
	thirty = 30,
	fifty = 50,
}
local QUANTITY_NOUNS = {
	{ stems = { "plateforme", "platform" }, key = "platforms" },
	{
		stems = { "piece", "coin", "objet", "item", "gemme", "gem", "tresor", "treasure", "etoile", "star" },
		key = "collectibles",
	},
	{ stems = { "danger", "piege", "trap", "hazard", "obstacle" }, key = "hazards" },
	{ stems = { "checkpoint", "drapeau", "flag" }, key = "checkpoints" },
	{
		stems = { "zombie", "monstre", "monster", "ennemi", "enem", "fantome", "ghost", "robot", "alien" },
		key = "enemies",
	},
	{ stems = { "vague", "wave" }, key = "waves" },
	{ stems = { "vie", "coeur", "heart", "live", "life" }, key = "lives" },
	{ stems = { "seconde", "second", "sec" }, key = "seconds" },
	{ stems = { "minute", "min" }, key = "seconds", factor = 60 },
	{ stems = { "manche", "round" }, key = "rounds" },
	{ stems = { "question", "reponse" }, key = "questions" },
	{ stems = { "but", "goal" }, key = "goals" },
	{ stems = { "colis", "livraison", "pizza", "paquet" }, key = "parcels" },
	{ stems = { "garde", "gardien", "guard" }, key = "guards" },
	{ stems = { "chambre", "porte", "salle", "room", "door" }, key = "rooms" },
	{ stems = { "parcelle", "plot" }, key = "plots" },
}

local function detectQuantities(tokens)
	local out = {}
	for i = 1, #tokens - 1 do
		local value = tonumber(tokens[i]) or NUMBER_WORDS[tokens[i]]
		if value and value >= 1 and value <= 999 then
			local noun = tokens[i + 1]
			for _, group in ipairs(QUANTITY_NOUNS) do
				for _, stem in ipairs(group.stems) do
					-- la DERNIÈRE quantité citée l'emporte : dans une conversation, « mets 20 pièces »
					-- doit remplacer les « 8 pièces » d'un message précédent
					if noun:sub(1, #stem) == stem then
						out[group.key] = math.floor(value * (group.factor or 1))
					end
				end
			end
		end
	end
	return out
end

-- Retraits : « sans zombies », « enlève les zombies ». Le mot nié et ses mentions PRÉCÉDENTES
-- disparaissent du texte ; une mention plus tardive (« ajoute des zombies ») le remet.
-- Renvoie le texte restant (entouré d'espaces) et les mécaniques retirées.
local NEGATIONS = {}
for w in ("sans without no enleve enlever retire retirer supprime supprimer vire virer remove delete"):gmatch("%S+") do
	NEGATIONS[w] = true
end
local ARTICLES = { les = true, le = true, la = true, l = true, des = true, de = true, d = true, un = true, une = true }
ARTICLES.the, ARTICLES.a, ARTICLES.any, ARTICLES.du, ARTICLES.aucun = true, true, true, true, true

local function sameWord(a, b)
	return a == b or a:gsub("[sx]$", "") == b:gsub("[sx]$", "")
end

local function applyNegations(tokens, catalog)
	local kept = table.clone(tokens)
	local removed = {}
	for i, tok in ipairs(tokens) do
		if NEGATIONS[tok] or (tok == "pas" and (tokens[i + 1] == "de" or tokens[i + 1] == "d")) then
			local j = i + 1
			while tokens[j] and ARTICLES[tokens[j]] and j <= i + 3 do
				j += 1
			end
			local word = tokens[j]
			if word then
				local entries = {}
				for _, entry in ipairs(catalog) do
					if #matchedKeywords(" " .. word .. " ", entry.keywords or {}) > 0 then
						table.insert(entries, entry)
						removed[entry.id] = entry
					end
				end
				for k = 1, j do
					local same = sameWord(tokens[k], word)
					for _, entry in ipairs(entries) do
						same = same or #matchedKeywords(" " .. tokens[k] .. " ", entry.keywords) > 0
					end
					if same then
						kept[k] = ""
					end
				end
			end
		end
	end
	local text = (" " .. table.concat(kept, " ") .. " "):gsub("%s+", " ")
	local excluded = {}
	for id, entry in pairs(removed) do
		if #matchedKeywords(text, entry.keywords) == 0 then
			excluded[id] = true
		end
	end
	return text, excluded, kept
end

-- Fin de la dernière expression reconnue, et longueur de celle-ci (0, 0 si absente).
local function lastEnd(padded, keywords)
	local bestEnd, bestLength = 0, 0
	for _, kw in ipairs(keywords) do
		local position = lastPosition(padded, { kw })
		if position > 0 then
			local length = #kw:gsub("%*$", "")
			local ending = padded:find(" ", position + 1 + length, true) or #padded
			if ending > bestEnd or (ending == bestEnd and length > bestLength) then
				bestEnd, bestLength = ending, length
			end
		end
	end
	return bestEnd, bestLength
end

-- Recette citée : le dernier mot fort gagne, sinon le dernier mot faible. Au même endroit,
-- l'expression la plus longue gagne (« pont de verre », « défends la tour »).
local function findRecipe(padded)
	for _, strength in ipairs({ "strong", "weak" }) do
		local best, bestEnd, bestLength = nil, 0, 0
		for _, recipe in ipairs(Recipes.List()) do
			local ending, length = lastEnd(padded, recipe[strength])
			if ending > bestEnd or (ending == bestEnd and length > bestLength) then
				best, bestEnd, bestLength = recipe.id, ending, length
			end
		end
		if best then
			return best
		end
	end
	return nil
end

-- trop vagues pour fixer le genre : « une aventure avec un parcours » reste un parcours
local VAGUE = { aventure = true, adventure = true, ["explor*"] = true }

-- « une défense avec un parcours » : le genre est celui d'avant « avec », la suite est un ajout.
-- Renvoie le texte sans ces ajouts (phrase par phrase, seulement si un genre est cité avant).
-- `kept` : mots de toute la demande, retraits effacés, dans le même ordre que `prompt`.
local function withoutExtras(prompt, kept)
	local out, index = {}, 0
	for sentence in prompt:gmatch("[^%.!%?\n]+") do
		local head, extras = {}, {}
		local seen = false
		for word in normalize(sentence):gmatch("%S+") do
			index += 1
			seen = seen or word == "avec" or word == "with"
			table.insert(seen and extras or head, kept[index] or "")
		end
		local text = " " .. table.concat(head, " ") .. " "
		table.insert(out, text)
		local named = false
		for _, recipe in ipairs(Recipes.List()) do
			for _, kw in ipairs(recipe.strong) do
				named = named or (not VAGUE[kw] and lastPosition(text, { kw }) > 0)
			end
		end
		if not named then
			table.insert(out, table.concat(extras, " "))
		end
	end
	return ((" " .. table.concat(out, " ") .. " "):gsub("%s+", " "))
end

function PromptEngine:Analyze(prompt, mechanicCatalog)
	if type(prompt) ~= "string" or prompt:match("^%s*$") then
		return nil, self._errors:Create(Constants.ErrorCode.InvalidPrompt, "Prompt vide ou invalide.", "PromptEngine")
	end
	if type(mechanicCatalog) ~= "table" then
		return nil,
			self._errors:Create(Constants.ErrorCode.Malformed, "Catalogue de mécaniques manquant.", "PromptEngine")
	end

	local normalized = normalize(prompt)
	local tokens = splitTokens(normalized)

	-- Mécaniques demandées
	local padded, excluded, kept = applyNegations(tokens, mechanicCatalog)

	local mechanics, byId = {}, {}
	local function addMechanic(id, matched, confidence)
		if excluded[id] then
			return
		end
		local existing = byId[id]
		if existing then
			existing.confidence = math.max(existing.confidence, confidence)
			for _, m in ipairs(matched) do
				table.insert(existing.matched, m)
			end
			return
		end
		local entry = { id = id, matched = matched, confidence = confidence }
		byId[id] = entry
		table.insert(mechanics, entry)
	end
	for _, entry in ipairs(mechanicCatalog) do
		local found = matchedKeywords(padded, entry.keywords or {})
		if #found > 0 then
			addMechanic(entry.id, found, 0.9)
		end
	end

	-- Genre (premier genre reconnu) + mécaniques impliquées, confiance plus faible
	local genre = nil
	for _, rule in ipairs(self._genres) do
		if #matchedKeywords(padded, rule.keywords) > 0 then
			genre = genre or rule.genre
			for _, id in ipairs(rule.implied) do
				-- n'ajoute que si la mécanique existe dans le catalogue
				for _, entry in ipairs(mechanicCatalog) do
					if entry.id == id then
						addMechanic(id, { "genre:" .. rule.genre }, 0.6)
					end
				end
			end
		end
	end

	-- Objectifs et contraintes
	local goals, constraints = {}, {}
	for _, rule in ipairs(self._goals) do
		if #matchedKeywords(padded, rule.keywords) > 0 then
			table.insert(goals, rule.id)
		end
	end
	local familyWinner = {} -- [préfixe] = { id, position }
	-- « tour avec lave qui monte », « le sol est de la lave » : des règles du jeu, pas un décor volcan
	local themeText = padded
	for _, phrase in ipairs({
		" lave qui monte ",
		" sol est de la lave ",
		" floor is lava ",
		" rising lava ",
		" feu rouge ",
		" feu vert ",
	}) do
		themeText = themeText:gsub(phrase, " ")
	end
	for _, rule in ipairs(self._constraints) do
		local text = rule.id:sub(1, 6) == "Theme:" and themeText or padded
		if #matchedKeywords(text, rule.keywords) > 0 then
			local family = nil
			for _, prefix in ipairs(EXCLUSIVE_FAMILIES) do
				if rule.id:sub(1, #prefix) == prefix then
					family = prefix
				end
			end
			if family then
				local pos = lastPosition(text, rule.keywords)
				local current = familyWinner[family]
				if not current or pos > current.position then
					familyWinner[family] = { id = rule.id, position = pos }
				end
			else
				table.insert(constraints, rule.id)
			end
		end
	end
	for _, winner in pairs(familyWinner) do
		table.insert(constraints, winner.id)
	end
	for id in pairs(excluded) do
		table.insert(constraints, "Exclude:" .. id)
	end
	table.sort(constraints)

	-- Fonctionnalités non reconnues : segments sans aucun mot-clé connu et avec du contenu
	local unknown = {}
	local allGenreKeywords = {}
	for _, rule in ipairs(self._genres) do
		for _, kw in ipairs(rule.keywords) do
			table.insert(allGenreKeywords, kw)
		end
	end
	for _, goalRule in ipairs(self._goals) do
		for _, kw in ipairs(goalRule.keywords) do
			table.insert(allGenreKeywords, kw)
		end
	end
	for _, c in ipairs(self._constraints) do
		for _, kw in ipairs(c.keywords) do
			table.insert(allGenreKeywords, kw)
		end
	end
	for _, recipe in ipairs(Recipes.List()) do
		table.move(recipe.strong, 1, #recipe.strong, #allGenreKeywords + 1, allGenreKeywords)
		table.move(recipe.weak, 1, #recipe.weak, #allGenreKeywords + 1, allGenreKeywords)
	end
	for _, clause in ipairs(splitClauses(prompt)) do
		local cp = " " .. clause .. " "
		local known = false
		for _, entry in ipairs(mechanicCatalog) do
			if #matchedKeywords(cp, entry.keywords or {}) > 0 then
				known = true
				break
			end
		end
		if not known and #matchedKeywords(cp, allGenreKeywords) > 0 then
			known = true
		end
		if not known and next(detectQuantities(splitTokens(clause))) then
			known = true -- « avec 3 manches » : une quantité comprise
		end
		if not known then
			local content = {}
			for tok in clause:gmatch("%S+") do
				if not STOPWORDS[tok] and #tok > 2 then
					table.insert(content, tok)
				end
			end
			if #content > 0 then
				local feature = table.concat(content, " ")
				if not table.find(unknown, feature) then
					table.insert(unknown, feature)
				end
			end
		end
	end

	-- Complexité
	local n = #mechanics
	local complexity = Constants.Complexity.Simple
	if n > 5 then
		complexity = Constants.Complexity.Complex
	elseif n > 2 then
		complexity = Constants.Complexity.Medium
	end
	if #unknown > 0 then
		if complexity == Constants.Complexity.Simple then
			complexity = Constants.Complexity.Medium
		else
			complexity = Constants.Complexity.Complex
		end
	end

	return {
		language = detectLanguage(tokens),
		method = "rules",
		genre = genre,
		mechanics = mechanics,
		goals = goals,
		constraints = constraints,
		complexity = complexity,
		unknownFeatures = unknown,
		quantities = detectQuantities(tokens),
		normalizedPrompt = normalized,
		recipe = findRecipe(withoutExtras(prompt, kept)),
		seedText = normalize(prompt:match("^[^%.\n]*") or prompt), -- premier message : stable d'une version à l'autre
	}
end

return PromptEngine
