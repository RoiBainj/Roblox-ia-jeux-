--!nonstrict
--[[
	ConversationManager — suivi de conversation par jeu, avec sauvegarde.

	Une conversation = un jeu. Une idée de quelques mots suffit (« zombies », « tour de lave ») :
	la génération part tout de suite, sans question ; ce qui n'est pas dit est choisi par la recette
	du genre (Engines/Recipes). « go » sans idée ou « surprise » : l'assistant invente l'idée.
	Après une première génération, chaque nouveau message est une modification : la demande est
	reconstruite (messages précédents + nouveau) et enregistrée comme nouvelle VERSION du projet.

	LIMITES ASSUMÉES
	  - Les réponses sont des règles de mots-clés, pas une compréhension du langage.
	  - On peut ajouter, préciser ou retirer (« ajoute des pièces », « sans zombies »), mais le jeu
	    est reconstruit depuis la demande complète (aucune édition fine du jeu déjà construit).
	  - Sauvegarde : DataStore via SaveManager ; en Studio sans accès aux API, la conversation
	    reste en mémoire et l'erreur est exposée (saveError), jamais masquée.

	API :
		ConversationManager.new({ errors, config, promptEngine, registry, save?, clock?, idGenerator?, random? })
		:Message(userId, text, conversationId?, onlyIfChanged?) -> (reply) | (nil, ErrorRecord)
			reply = { conversationId, title, action = "ask" | "build", prompt?, added = { turn... },
			          detected = { ... } }
			onlyIfChanged (robot de « Modifier ») : la phrase est retenue seulement si elle change le jeu.
			reply.changes = { "Décor : Jungle → Glace", ... }, reply.lockedTheme? = décor à débloquer ;
			sinon action = "ask" et reply.unchanged = true, avec understood (déjà le cas) ou refused (texte)
		:Undo(userId, conversationId)          oublie la dernière retouche (sa construction a échoué)
		:Adopt(userId, { projectId, title, prompt, theme }) -> conversationId   reprend un jeu construit
		.themeUnlocked(userId, themeId) -> boolean   posé par le Core ; sans lui, tout est permis
		:RecordResult(userId, conversationId, requestResult)   ajoute le résumé du jeu construit
		:AddAssistant(userId, conversationId, text)
		:GetProjectId(userId, conversationId) / :SetProjectId(userId, conversationId, projectId)
		:Persist(userId, conversationId)       -> (true) | (false, ErrorRecord)
		:List(userId)                          -> ({ {id,title,updatedAt,turns,projectId} }) | (nil, ErrorRecord)
		:Get(userId, conversationId)           -> (public conversation) | (nil, ErrorRecord)
]]

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Code = Constants.ErrorCode
local Recipes = require(script.Parent.Parent.Engines.Recipes)
local Themes = require(script.Parent.Parent.Engines.Themes)

local ConversationManager = {}
ConversationManager.__index = ConversationManager

local ACCENTS = {
	["é"] = "e",
	["è"] = "e",
	["ê"] = "e",
	["ë"] = "e",
	["à"] = "a",
	["â"] = "a",
	["î"] = "i",
	["ï"] = "i",
	["ô"] = "o",
	["ù"] = "u",
	["û"] = "u",
	["ç"] = "c",
	["É"] = "e",
	["È"] = "e",
}

local function normalize(text)
	local t = text
	for from, to in pairs(ACCENTS) do
		t = t:gsub(from, to)
	end
	t = t:lower():gsub("[^%w]", " "):gsub("%s+", " ")
	return (t:match("^%s*(.-)%s*$"))
end

-- Message « go » : uniquement des mots de lancement/remplissage, avec au moins un mot de lancement.
local GO_CORE = {
	go = true,
	genere = true,
	generer = true,
	lance = true,
	lancer = true,
	build = true,
	start = true,
	generate = true,
	vas = true,
	importe = true,
	choix = true,
	defaut = true,
	default = true,
	whatever = true,
	fais = true,
	termine = true,
	finis = true,
}
local GO_FILLER = {
	ok = true,
	okay = true,
	oui = true,
	c = true,
	est = true,
	bon = true,
	y = true,
	maintenant = true,
	jeu = true,
	le = true,
	la = true,
	directement = true,
	now = true,
	pret = true,
	ca = true,
	sera = true,
	suffit = true,
	peu = true,
	au = true,
	du = true,
	par = true,
	tout = true,
	it = true,
	the = true,
	game = true,
	merci = true,
}

local function isGo(text)
	local tokens = {}
	for tok in normalize(text):gmatch("%S+") do
		table.insert(tokens, tok)
	end
	if #tokens == 0 or #tokens > 6 then
		return false
	end
	local core = false
	for _, tok in ipairs(tokens) do
		if GO_CORE[tok] then
			core = true
		elseif not GO_FILLER[tok] then
			return false
		end
	end
	return core
end

-- « surprise », « surprends-moi », « un jeu au hasard » : l'assistant choisit l'idée.
local SURPRISE = {
	surprise = true,
	surprends = true,
	surprend = true,
	hasard = true,
	aleatoire = true,
	random = true,
}

local function isSurprise(text)
	local count, found = 0, false
	for tok in normalize(text):gmatch("%S+") do
		count += 1
		found = found or SURPRISE[tok] == true
	end
	return found and count <= 6
end

function ConversationManager.new(deps)
	assert(
		type(deps) == "table" and deps.errors and deps.config and deps.promptEngine and deps.registry,
		"ConversationManager.new: dépendances manquantes"
	)
	local counter = 0
	return setmetatable({
		_errors = deps.errors,
		_config = deps.config,
		_prompt = deps.promptEngine,
		_registry = deps.registry,
		_save = deps.save,
		_clock = deps.clock or os.time,
		_random = deps.random or Random.new(),
		_newId = deps.idGenerator or function()
			counter += 1
			return ("chat-%d-%04d"):format(os.time(), counter) .. tostring(math.random(1000, 9999))
		end,
		_cache = {}, -- [userId] = { [conversationId] = conversation }
	}, ConversationManager)
end

function ConversationManager:Init()
	return true
end

function ConversationManager:_err(code, message)
	return self._errors:Create(code, message, "ConversationManager")
end

-- ------------------------------------------------------------------------------ stockage mémoire

function ConversationManager:_bucket(userId)
	local b = self._cache[userId]
	if not b then
		b = {}
		self._cache[userId] = b
	end
	return b
end

function ConversationManager:_load(userId, conversationId)
	local conv = self:_bucket(userId)[conversationId]
	if conv then
		return conv
	end
	if not self._save then
		return nil, self:_err(Code.ConversationNotFound, "Conversation introuvable.")
	end
	local data, err = self._save:LoadConversation(userId, conversationId)
	if not data then
		return nil, err
	end
	data.id = conversationId
	data.userId = userId
	self:_bucket(userId)[conversationId] = data
	return data
end

function ConversationManager:_evict(userId)
	local b = self:_bucket(userId)
	local ids = {}
	for id in pairs(b) do
		table.insert(ids, id)
	end
	if #ids <= self._config.MaxConversations then
		return
	end
	table.sort(ids, function(x, y)
		return b[x].updatedAt > b[y].updatedAt
	end)
	for i = self._config.MaxConversations + 1, #ids do
		b[ids[i]] = nil
	end
end

local function public(conv)
	return {
		id = conv.id,
		title = conv.title,
		turns = conv.turns,
		projectId = conv.projectId,
		builds = conv.builds,
		saveError = conv.saveError,
	}
end

function ConversationManager:_addTurn(conv, role, text)
	local turn = { role = role, text = text:sub(1, 2000), at = self._clock() }
	table.insert(conv.turns, turn)
	while #conv.turns > self._config.MaxConversationTurns do
		table.remove(conv.turns, 1)
	end
	conv.updatedAt = turn.at
	return turn
end

-- ------------------------------------------------------------------------------ analyse / questions

-- La première phrase donne au jeu son nom et son décor : les retouches les plus anciennes partent avant elle.
function ConversationManager:_remember(conv, text)
	table.insert(conv.brief, text)
	while #conv.brief > self._config.MaxBriefMessages do
		table.remove(conv.brief, 2)
	end
end

function ConversationManager:_effectivePrompt(conv)
	local parts = {}
	for _, m in ipairs(conv.brief) do
		table.insert(parts, (m:gsub("[%.%s]+$", "")))
	end
	while #parts > 1 and #table.concat(parts, ". ") > self._config.MaxPromptLength do
		table.remove(parts, #parts > 2 and 2 or 1)
	end
	local prompt = table.concat(parts, ". ")
	return prompt:sub(-self._config.MaxPromptLength)
end

-- ------------------------------------------------------------------------------ style des réponses
--[[
	Gabarits fixes, aucun modèle. Première demande : dire en deux phrases le jeu qui se construit.
	Modification : lister ce qui change (avant → après). Fin : bilan honnête (fait / pas fait / à
	savoir) et idées de suite.
]]

local QUANTITY_LABEL = {
	platforms = "plateformes",
	collectibles = "objets à ramasser",
	hazards = "dangers",
	checkpoints = "points de contrôle",
	lives = "vies",
	seconds = "secondes",
	enemies = "ennemis",
	waves = "vagues",
	rounds = "manches",
	questions = "bonnes réponses",
	goals = "buts",
	parcels = "colis",
	guards = "gardiens",
	rooms = "portes",
	plots = "parcelles",
}
-- quantités propres à un genre : dites seulement si le jeu contient cette mécanique
local QUANTITY_ONLY = {
	rounds = "ColorParty",
	questions = "Quiz",
	goals = "Football",
	parcels = "Delivery",
	guards = "Stealth",
	rooms = "Rooms",
	plots = "Farming",
}
local QUANTITY_ORDER = {
	"platforms",
	"collectibles",
	"hazards",
	"checkpoints",
	"lives",
	"seconds",
	"enemies",
	"waves",
	"rounds",
	"questions",
	"goals",
	"parcels",
	"guards",
	"rooms",
	"plots",
}
local PARAM_LABEL = {
	["Parkour.platformCount"] = "plateformes",
	["Parkour.hazardCount"] = "dangers",
	["Collectibles.count"] = "objets",
	["Checkpoints.count"] = "points de contrôle",
	["Lives.lives"] = "vies",
	["Timer.parSeconds"] = "s d'objectif chrono",
	["Progression.requiredPercent"] = "% des objets requis",
	["Enemies.count"] = "ennemis",
	["Enemies.waves"] = "vagues",
	["Survival.seconds"] = "s à survivre",
	["Race.lanes"] = "lignes droites",
	["Economy.goalPrice"] = "pièces pour le monument",
}
local SMALLTALK = {
	merci = true,
	thanks = true,
	thx = true,
	cool = true,
	super = true,
	top = true,
	genial = true,
	parfait = true,
	nickel = true,
	bravo = true,
	trop = true,
	bien = true,
	beau = true,
	wow = true,
	j = true,
	adore = true,
	aime = true,
	c = true,
	est = true,
	ca = true,
	rend = true,
	tres = true,
	beaucoup = true,
	vraiment = true,
	le = true,
	jeu = true,
	ton = true,
	a = true,
	toi = true,
}
local HELP_PATTERNS = {
	"^aide",
	" aide ",
	"^help",
	"que sais tu faire",
	"tu sais faire quoi",
	"comment ca marche",
	"quoi faire",
	"que peux tu faire",
}

local function tokensOf(text)
	local out = {}
	for tok in normalize(text):gmatch("%S+") do
		table.insert(out, tok)
	end
	return out
end

local function isSmallTalk(text)
	local tokens = tokensOf(text)
	if #tokens == 0 or #tokens > 6 then
		return false
	end
	local strong = false
	for _, tok in ipairs(tokens) do
		if not SMALLTALK[tok] then
			return false
		end
		if
			tok == "merci"
			or tok == "thanks"
			or tok == "thx"
			or tok == "cool"
			or tok == "super"
			or tok == "genial"
			or tok == "bravo"
			or tok == "parfait"
			or tok == "nickel"
			or tok == "top"
			or tok == "wow"
		then
			strong = true
		end
	end
	return strong
end

local function isHelp(text)
	local padded = " " .. normalize(text) .. " "
	if #tokensOf(text) > 8 then
		return false
	end
	for _, pattern in ipairs(HELP_PATTERNS) do
		if padded:find(pattern) or normalize(text):find(pattern) then
			return true
		end
	end
	return false
end

function ConversationManager:_mechanicName(id)
	local def = self._registry:Get(id)
	return def and def.name or id
end

local function themeName(id)
	local theme = id and Themes.Get(id)
	return theme and theme.name or id
end

-- Ce qui a été compris, sous une forme comparable d'un message à l'autre (sauvegardable).
function ConversationManager:_detect(analysis)
	local recipe = Recipes.Get(analysis.recipe) or Recipes.Fallback(analysis.seedText)
	local d = { recipe = recipe.id, genre = analysis.genre, mechanics = {}, excluded = {}, quantities = {} }
	for _, m in ipairs(analysis.mechanics) do
		table.insert(d.mechanics, m.id)
	end
	for _, c in ipairs(analysis.constraints or {}) do
		local theme = c:match("^Theme:(%w+)$")
		if theme then
			d.theme = theme
		elseif c == "Difficulty:Easy" then
			d.difficulty = "facile"
		elseif c == "Difficulty:Hard" then
			d.difficulty = "difficile"
		elseif c == "Length:Short" then
			d.length = "court"
		elseif c == "Length:Long" then
			d.length = "long"
		elseif c == "Twist:Boss" then
			d.boss = true
		elseif c:sub(1, 8) == "Exclude:" then
			table.insert(d.excluded, c:sub(9))
		end
	end
	for k, v in pairs(analysis.quantities or {}) do
		if not QUANTITY_ONLY[k] or table.find(recipe.mechanics, QUANTITY_ONLY[k]) then
			d.quantities[k] = v
		end
	end
	-- ce que ce type de jeu ne peut pas accueillir : dit au joueur, jamais annoncé comme ajouté
	d.refused = {}
	for i = #d.mechanics, 1, -1 do
		local id = d.mechanics[i]
		local def = self._registry:Get(id)
		if def and def.status == Constants.MechanicStatus.Implemented and Recipes.Refuses(recipe, id) then
			table.remove(d.mechanics, i)
			if id ~= "Survival" and id ~= "Combat" then -- « survis aux météores » : c'est déjà le jeu
				table.insert(d.refused, 1, id)
			end
		end
	end
	for i = #d.excluded, 1, -1 do
		if Recipes.Requires(recipe, d.excluded[i]) then
			table.remove(d.excluded, i)
		end
	end
	d.unknown = analysis.unknownFeatures or {}
	return d
end

function ConversationManager:_refusedText(d)
	local names = {}
	for _, id in ipairs(d.refused) do
		table.insert(names, self:_mechanicName(id))
	end
	return "Je laisse de côté, car ça ne tient pas dans ce type de jeu : " .. table.concat(names, ", ") .. "."
end

-- Annonce de la première construction : le jeu imaginé, en clair.
function ConversationManager:_planText(d)
	local recipe = Recipes.Get(d.recipe)
	local lines = { ("C'est parti ! Je te construis un jeu de type « %s » : %s."):format(recipe.label, recipe.pitch) }
	local extras, planned = {}, {}
	for _, id in ipairs(d.mechanics) do
		local def = self._registry:Get(id)
		if def and def.status ~= Constants.MechanicStatus.Implemented then
			table.insert(planned, self:_mechanicName(id))
		elseif id ~= "Exploration" and not table.find(recipe.mechanics, id) then
			table.insert(extras, self:_mechanicName(id))
		end
	end
	for _, k in ipairs(QUANTITY_ORDER) do
		if d.quantities[k] then
			table.insert(extras, ("%d %s"):format(d.quantities[k], QUANTITY_LABEL[k]))
		end
	end
	for _, setting in ipairs({ d.difficulty or false, d.length or false }) do
		if setting then
			table.insert(extras, setting)
		end
	end
	if #extras > 0 then
		table.insert(lines, "Avec aussi : " .. table.concat(extras, ", ") .. ".")
	end
	if d.theme then
		table.insert(lines, "Décor : " .. themeName(d.theme) .. ".")
	end
	if #planned > 0 then
		table.insert(lines, "Je ne sais pas encore construire : " .. table.concat(planned, ", ") .. ".")
	end
	if #d.refused > 0 then
		table.insert(lines, self:_refusedText(d))
	end
	if #d.unknown > 0 then
		table.insert(lines, "Je n'ai pas reconnu : « " .. table.concat(d.unknown, " » ; « ") .. " ».")
	end
	return table.concat(lines, "\n")
end

-- Ce qui change entre deux versions du jeu (avant → après) -> { phrases }, { mécaniques refusées }
function ConversationManager:_diff(before, after)
	local changes = {}
	local had = {}
	for _, id in ipairs(before.mechanics or {}) do
		had[id] = true
	end
	for _, id in ipairs(after.mechanics) do
		if not had[id] then
			table.insert(changes, "Ajout : " .. self:_mechanicName(id))
		end
	end
	local has, removed = {}, {}
	for _, id in ipairs(after.mechanics) do
		has[id] = true
	end
	for _, id in ipairs(before.mechanics or {}) do
		if not has[id] then
			removed[id] = true
		end
	end
	for _, id in ipairs(after.excluded or {}) do
		if not table.find(before.excluded or {}, id) then
			removed[id] = true
		end
	end
	for id in pairs(removed) do
		table.insert(changes, "Retrait : " .. self:_mechanicName(id))
	end
	-- anciennes conversations : genre de mini-jeu non mémorisé
	if before.recipe and after.recipe ~= before.recipe then
		table.insert(
			changes,
			("Type de jeu : %s → %s"):format(Recipes.Get(before.recipe).label, Recipes.Get(after.recipe).label)
		)
	end
	if after.boss and not before.boss then
		table.insert(changes, "Ajout : un boss")
	end
	if after.length ~= before.length and after.length then
		table.insert(changes, ("Durée : %s → %s"):format(before.length or "normale", after.length))
	end
	if after.theme ~= before.theme and after.theme then
		table.insert(
			changes,
			("Décor : %s → %s"):format(before.theme and themeName(before.theme) or "aucun", themeName(after.theme))
		)
	end
	if after.difficulty ~= before.difficulty and after.difficulty then
		table.insert(changes, ("Difficulté : %s → %s"):format(before.difficulty or "normale", after.difficulty))
	end
	for _, k in ipairs(QUANTITY_ORDER) do
		local a, b = (before.quantities or {})[k], after.quantities[k]
		if b and a ~= b then
			table.insert(changes, ("%s : %s → %d"):format(QUANTITY_LABEL[k], a and tostring(a) or "par défaut", b))
		end
	end
	local refused = {}
	for _, id in ipairs(after.refused or {}) do
		if not table.find(before.refused or {}, id) then
			table.insert(refused, id)
		end
	end
	return changes, refused
end

function ConversationManager:_diffText(before, after)
	local changes, refused = self:_diff(before, after)
	for i, change in ipairs(changes) do
		changes[i] = "• " .. change
	end
	if #refused > 0 then
		local text = self:_refusedText({ refused = refused })
		return #changes == 0 and text
			or "D'accord, je modifie ton jeu :\n" .. table.concat(changes, "\n") .. "\n" .. text
	end
	if #changes == 0 then
		return "Je te prépare une autre version du même jeu. "
			.. "Pour changer quelque chose de précis : « ajoute un boss », « sans pièces », « décor glace », « plus difficile »."
	end
	return "D'accord, je modifie ton jeu :\n" .. table.concat(changes, "\n")
end

function ConversationManager:_helpText()
	local kinds = {}
	for _, recipe in ipairs(Recipes.List()) do
		table.insert(kinds, recipe.label)
	end
	local names = {}
	for _, def in ipairs(self._registry:List(Constants.MechanicStatus.Implemented)) do
		table.insert(names, def.name)
	end
	local themes = {}
	for _, id in ipairs(Themes.List()) do
		table.insert(themes, themeName(id))
	end
	return table.concat({
		"Voici ce que je sais faire pour l'instant :",
		"• Types de jeux : " .. table.concat(kinds, ", "),
		"• Construire : " .. table.concat(names, ", "),
		"• Décors : " .. table.concat(themes, ", "),
		"• Régler la difficulté, la durée et les quantités (« 15 plateformes », « 3 vies », « 20 zombies »)",
		"• Modifier le jeu au fil de la conversation : chaque modification est une nouvelle version sauvegardée",
		"Quelques mots suffisent : « zombies », « tour de lave », « labyrinthe hanté »... ou « surprise ».",
	}, "\n")
end

-- ------------------------------------------------------------------------------ API

function ConversationManager:Message(userId, text, conversationId, onlyIfChanged)
	if type(userId) ~= "number" or userId <= 0 then
		return nil, self:_err(Code.InvalidPlayer, "Joueur invalide.")
	end
	if type(text) ~= "string" or text:match("^%s*$") then
		return nil, self:_err(Code.PromptEmpty, "Message vide.")
	end
	if #text > self._config.MaxPromptLength then
		return nil, self:_err(Code.PromptTooLong, "Message trop long.")
	end

	local conv
	if conversationId ~= nil then
		local loaded, err = self:_load(userId, conversationId)
		if not loaded then
			return nil, err
		end
		conv = loaded
	else
		local id = self._newId()
		conv = {
			id = id,
			userId = userId,
			title = text:gsub("%s+", " "):sub(1, 40),
			turns = {},
			brief = {},
			builds = 0,
			createdAt = self._clock(),
			updatedAt = self._clock(),
		}
		self:_bucket(userId)[id] = conv
		self:_evict(userId)
	end
	if onlyIfChanged then
		return self:_retouch(conv, text)
	end

	local added = {}
	table.insert(added, self:_addTurn(conv, "user", text))
	local reply = { conversationId = conv.id, title = conv.title, added = added }

	-- petites phrases (remerciements) et demandes d'aide : réponse directe, rien n'est construit
	local surprise = isSurprise(text)
	local go = surprise or isGo(text)
	if not go and isHelp(text) then
		table.insert(added, self:_addTurn(conv, "assistant", self:_helpText()))
		reply.action = "ask"
		return reply
	end
	if not go and isSmallTalk(text) then
		local answer = conv.builds > 0
				and "Avec plaisir ! Si tu veux, on peut encore l'améliorer : un décor, des points de contrôle, un chrono, plus de difficulté... Dis-moi."
			or "Avec plaisir ! Décris-moi le jeu que tu veux et je m'en occupe."
		table.insert(added, self:_addTurn(conv, "assistant", answer))
		reply.action = "ask"
		return reply
	end

	if not go then
		self:_remember(conv, text)
	end

	local invented = nil
	if surprise or #conv.brief == 0 then
		invented = Recipes.Surprise(self._random)
		conv.brief = { invented }
		if conv.builds == 0 then
			conv.title = invented:sub(1, 40)
			reply.title = conv.title
		end
	end

	local prompt = self:_effectivePrompt(conv)
	local analysis = self._prompt:Analyze(prompt, self._registry:GetKeywordCatalog())
	if not analysis then
		table.insert(
			added,
			self:_addTurn(
				conv,
				"assistant",
				"Je n'ai pas réussi à analyser ta demande. Peux-tu la reformuler en une phrase ?"
			)
		)
		reply.action = "ask"
		return reply
	end
	local detected = self:_detect(analysis)
	reply.detected = {
		genre = detected.genre,
		mechanics = detected.mechanics,
		constraints = analysis.constraints,
		quantities = analysis.quantities,
	}

	local followUp = conv.builds > 0
	reply.action = "build"
	reply.prompt = prompt
	local message = followUp and self:_diffText(conv.lastDetected or {}, detected) or self:_planText(detected)
	if invented then
		message = ("Mon idée : %s.\n%s"):format(invented, message)
	end
	conv.lastDetected = detected
	table.insert(added, self:_addTurn(conv, "assistant", message))
	return reply
end

function ConversationManager:_analyze(conv)
	local prompt = self:_effectivePrompt(conv)
	local analysis = self._prompt:Analyze(prompt, self._registry:GetKeywordCatalog())
	return analysis and self:_detect(analysis), prompt
end

local function decor(themeId)
	return "décor " .. (Recipes.ThemeWord(themeId) or "")
end

function ConversationManager:_retouch(conv, text)
	local before = { brief = table.clone(conv.brief), lastDetected = conv.lastDetected or {} }
	local reply = { conversationId = conv.id, title = conv.title, action = "ask", added = {} }
	self:_remember(conv, text)
	local detected, prompt = self:_analyze(conv)
	-- décor à débloquer : le jeu garde le sien
	local wanted, current = detected and detected.theme, before.lastDetected.theme
	if wanted and wanted ~= current and self.themeUnlocked and not self.themeUnlocked(conv.userId, wanted) then
		reply.lockedTheme = wanted
		if current then
			self:_remember(conv, decor(current))
			detected, prompt = self:_analyze(conv)
		end
	end
	local changes, refused = {}, {}
	if detected then
		changes, refused = self:_diff(before.lastDetected, detected)
	end
	reply.changes = changes
	reply.refused = #refused > 0 and self:_refusedText({ refused = refused }) or nil
	if #changes == 0 then
		conv.brief = before.brief
		local alone = self._prompt:Analyze(text, self._registry:GetKeywordCatalog())
		reply.unchanged = true
		reply.understood = alone ~= nil
			and (#alone.mechanics + #alone.constraints > 0 or alone.recipe ~= nil or next(alone.quantities) ~= nil)
		return reply
	end
	table.insert(reply.added, self:_addTurn(conv, "user", text))
	table.insert(reply.added, self:_addTurn(conv, "assistant", table.concat(changes, "\n")))
	conv.undo = before
	conv.lastDetected = detected
	reply.action = "build"
	reply.prompt = prompt
	return reply
end

function ConversationManager:Undo(userId, conversationId)
	local conv = self:_bucket(userId)[conversationId]
	if conv and conv.undo then
		conv.brief, conv.lastDetected, conv.undo = conv.undo.brief, conv.undo.lastDetected, nil
	end
end

-- Le jeu construit fait foi (sa demande enregistrée, son vrai décor), pas une ancienne discussion :
-- elle peut avoir été effacée, ou être en avance sur un jeu dont la construction a échoué.
function ConversationManager:Adopt(userId, project)
	local conv
	for _, c in pairs(self:_bucket(userId)) do
		if
			c.projectId == project.projectId
			and (c.adopted == project.prompt or self:_effectivePrompt(c) == project.prompt)
		then
			conv = c
			break
		end
	end
	if not conv then
		local now = self._clock()
		conv = {
			id = self._newId(),
			userId = userId,
			title = tostring(project.title):sub(1, 40),
			turns = {},
			brief = { project.prompt },
			projectId = project.projectId,
			createdAt = now,
			updatedAt = now,
		}
		self:_bucket(userId)[conv.id] = conv
		self:_evict(userId)
	end
	conv.builds = math.max(1, conv.builds or 0)
	conv.adopted = project.prompt
	conv.lastDetected = self:_analyze(conv) or {}
	if conv.lastDetected.theme and project.theme and conv.lastDetected.theme ~= project.theme then
		self:_remember(conv, decor(project.theme)) -- demandé mais pas débloqué quand le jeu a été construit
	end
	conv.lastDetected.theme = project.theme or conv.lastDetected.theme
	return conv.id
end

function ConversationManager:AddAssistant(userId, conversationId, text)
	local conv = self:_bucket(userId)[conversationId]
	if not conv then
		return nil, self:_err(Code.ConversationNotFound, "Conversation introuvable.")
	end
	return self:_addTurn(conv, "assistant", text)
end

-- Bilan honnête du résultat de génération, ajouté à la conversation.
function ConversationManager:RecordResult(userId, conversationId, state, result, errors)
	local conv = self:_bucket(userId)[conversationId]
	if not conv then
		return nil, self:_err(Code.ConversationNotFound, "Conversation introuvable.")
	end
	local lines = {}
	if state == "Failed" then
		local first = errors and errors[1]
		table.insert(
			lines,
			"Désolé, la génération n'a pas abouti" .. (first and (" : " .. tostring(first.message)) or ".")
		)
		table.insert(lines, "Tu peux cliquer sur « Reprendre », ou reformuler ta demande.")
	elseif state == "Cancelled" then
		table.insert(lines, "C'est annulé. Dis-moi quand tu veux relancer (« go »).")
	else
		conv.builds += 1
		table.insert(
			lines,
			state == "Completed" and "C'est prêt ! Voici le bilan :"
				or "C'est construit, avec quelques réserves. Voici le bilan :"
		)
		if type(result) == "table" then
			if result.built and #result.built > 0 then
				local names = {}
				for _, id in ipairs(result.built) do
					table.insert(names, self:_mechanicName(type(id) == "table" and id.id or id))
				end
				table.insert(lines, "• Construit : " .. table.concat(names, ", "))
			end
			if result.settings then
				local parts = {}
				for mech, params in pairs(result.settings) do
					for name, value in pairs(params) do
						local label = PARAM_LABEL[mech .. "." .. name]
						if label and value == 1 then
							label = label:gsub("^(%a%a+)s", "%1") -- « 1 vie », « 1 point de contrôle »
						end
						if label then -- les réglages internes n'aident pas le joueur
							table.insert(parts, ("%s %s"):format(tostring(value), label))
						end
					end
				end
				table.sort(parts)
				if #parts > 0 then
					table.insert(lines, "• Réglages : " .. table.concat(parts, ", "))
				end
			end
			if result.theme then
				table.insert(lines, "• Décor : " .. themeName(result.theme))
			end
			if result.lockedTheme then
				table.insert(
					lines,
					("Le décor %s est à débloquer dans la Boutique, j'ai utilisé %s."):format(
						themeName(result.lockedTheme),
						themeName(result.theme)
					)
				)
			end
			if result.qualityScore then
				table.insert(
					lines,
					("• Contrôles qualité : %d %% réussis"):format(math.floor(result.qualityScore * 100 + 0.5))
				)
			end
			if result.savedVersion then
				table.insert(lines, ("• Sauvegarde : version %d"):format(result.savedVersion))
			elseif result.reviewReasons and table.find(result.reviewReasons, "projet non sauvegardé") then
				table.insert(lines, "• Sauvegarde : pas faite (le stockage n'est pas disponible ici)")
			end
			if result.notBuilt and #result.notBuilt > 0 then
				local names = {}
				for _, m in ipairs(result.notBuilt) do
					table.insert(names, self:_mechanicName(type(m) == "table" and m.id or m))
				end
				table.insert(
					lines,
					"À savoir : pas encore construit — " .. table.concat(names, ", ") .. " (prévu, pas programmé)."
				)
			end
		end
		table.insert(
			lines,
			"Clique sur « Jouer » pour l'essayer. Les autres joueurs peuvent y jouer avec la dalle « Jouer »."
		)
		-- idées de suite : seulement ce qui n'est pas déjà dans le jeu
		local built = {}
		for _, id in ipairs(type(result) == "table" and result.built or {}) do
			built[type(id) == "table" and id.id or id] = true
		end
		local ideas = {}
		for _, idea in ipairs({
			{ "Enemies", "« ajoute des zombies »" },
			{ "Timer", "« ajoute un chrono »" },
			{ "Lives", "« mets 3 vies »" },
		}) do
			if not built[idea[1]] then
				table.insert(ideas, idea[2])
			end
		end
		local theme = type(result) == "table" and result.theme
		table.insert(ideas, theme == "Ice" and "« décor espace »" or "« décor glace »")
		table.insert(ideas, "« plus difficile »")
		table.insert(lines, "Et ensuite ? Par exemple : " .. table.concat(ideas, ", ") .. ".")
	end
	return self:_addTurn(conv, "assistant", table.concat(lines, "\n"))
end

function ConversationManager:GetProjectId(userId, conversationId)
	local conv = self:_bucket(userId)[conversationId]
	return conv and conv.projectId or nil
end

function ConversationManager:SetProjectId(userId, conversationId, projectId)
	local conv = self:_bucket(userId)[conversationId]
	if conv and not conv.projectId then
		conv.projectId = projectId
	end
end

function ConversationManager:Persist(userId, conversationId)
	local conv = self:_bucket(userId)[conversationId]
	if not conv then
		return false, self:_err(Code.ConversationNotFound, "Conversation introuvable.")
	end
	if not self._save then
		conv.saveError = "Sauvegarde indisponible."
		return false, self:_err(Code.SaveFailed, "SaveManager absent.")
	end
	local data = {
		title = conv.title,
		turns = conv.turns,
		brief = conv.brief,
		builds = conv.builds,
		projectId = conv.projectId,
		lastDetected = conv.lastDetected, -- pour décrire les modifications suivantes (avant → après)
		createdAt = conv.createdAt,
		updatedAt = conv.updatedAt,
	}
	local ok, err = self._save:SaveConversation(userId, conversationId, data)
	if not ok then
		conv.saveError = err.message
		return false, err
	end
	conv.saveError = nil
	return true
end

function ConversationManager:List(userId)
	if type(userId) ~= "number" or userId <= 0 then
		return nil, self:_err(Code.InvalidPlayer, "Joueur invalide.")
	end
	local out, seen = {}, {}
	local fromStore, err
	if self._save then
		fromStore, err = self._save:ListConversations(userId)
		for _, entry in ipairs(fromStore or {}) do
			seen[entry.id] = true
			table.insert(out, entry)
		end
	end
	-- conversations en mémoire pas (encore) sauvegardées
	for id, conv in pairs(self:_bucket(userId)) do
		if not seen[id] then
			table.insert(out, {
				id = id,
				title = conv.title,
				updatedAt = conv.updatedAt,
				turns = #conv.turns,
				projectId = conv.projectId,
			})
		end
	end
	table.sort(out, function(a, b)
		return (a.updatedAt or 0) > (b.updatedAt or 0)
	end)
	return out, (not fromStore) and err or nil
end

function ConversationManager:Get(userId, conversationId)
	if type(userId) ~= "number" or userId <= 0 then
		return nil, self:_err(Code.InvalidPlayer, "Joueur invalide.")
	end
	local conv, err = self:_load(userId, conversationId)
	if not conv then
		return nil, err
	end
	return public(conv)
end

return ConversationManager
