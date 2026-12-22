--!nonstrict
--[[
	ConversationManager — suivi de conversation par jeu, avec sauvegarde.

	Une conversation = un jeu. Le joueur décrit son jeu en plusieurs messages ; l'assistant
	(règles déterministes, aucun modèle externe) pose au plus MaxClarifyRounds tours de questions
	sur ce qui manque (type de jeu, but, difficulté/durée), puis lance la génération avec la
	demande reconstruite à partir de TOUS les messages du joueur. Après une première génération,
	chaque nouveau message est une modification : la demande est reconstruite (messages
	précédents + nouveau) et enregistrée comme nouvelle VERSION du même projet.

	LIMITES ASSUMÉES
	  - Les questions et réponses sont des règles de mots-clés, pas une compréhension du langage.
	  - On peut AJOUTER ou préciser (« ajoute des pièces », « sans zombies », « plus difficile »),
	    pas retirer un élément déjà demandé (aucune édition fine du jeu déjà construit : il est
	    reconstruit depuis la demande complète).
	  - Sauvegarde : DataStore via SaveManager ; en Studio sans accès aux API, la conversation
	    reste en mémoire et l'erreur est exposée (saveError), jamais masquée.

	API :
		ConversationManager.new({ errors, config, promptEngine, registry, save?, clock?, idGenerator? })
		:Message(userId, text, conversationId?) -> (reply) | (nil, ErrorRecord)
			reply = { conversationId, title, action = "ask" | "build", prompt?, added = { turn... },
			          questions = { string }, detected = { ... } }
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

function ConversationManager:_effectivePrompt(conv)
	local parts = {}
	for _, m in ipairs(conv.brief) do
		table.insert(parts, (m:gsub("[%.%s]+$", "")))
	end
	-- garde les messages les plus récents si la demande dépasse la limite
	while #parts > 1 and #table.concat(parts, ". ") > self._config.MaxPromptLength do
		table.remove(parts, 1)
	end
	local prompt = table.concat(parts, ". ")
	return prompt:sub(-self._config.MaxPromptLength)
end

-- ------------------------------------------------------------------------------ style des réponses
--[[
	Les réponses suivent le déroulé d'un assistant comme Claude (gabarits fixes, aucun modèle) :
	  1. récapituler ce qui a été compris (liste à puces) ;
	  2. poser quelques questions numérotées, chacune avec des exemples, et laisser « go » pour
	     choisir à la place du joueur ;
	  3. annoncer le plan avant de construire ;
	  4. pour une modification : lister précisément ce qui change (avant → après) ;
	  5. faire un bilan honnête (fait / pas fait / à savoir) et proposer la suite.
]]

local GOAL_LABEL = {
	ReachGoal = "atteindre l'arrivée",
	CollectItems = "ramasser des objets",
	Survive = "survivre",
	Escape = "s'échapper",
	Win = "gagner",
	Explore = "explorer",
	Build = "construire",
	Defeat = "battre des ennemis",
}
local QUANTITY_LABEL = {
	platforms = "plateformes",
	collectibles = "objets à ramasser",
	hazards = "dangers",
	checkpoints = "points de contrôle",
	lives = "vies",
	seconds = "secondes (objectif chrono)",
}
local QUANTITY_ORDER = { "platforms", "collectibles", "hazards", "checkpoints", "lives", "seconds" }
local PARAM_LABEL = {
	["Parkour.platformCount"] = "plateformes",
	["Parkour.maxGap"] = "studs d'écart max",
	["Parkour.hazardCount"] = "dangers",
	["Collectibles.count"] = "objets",
	["Checkpoints.count"] = "points de contrôle",
	["Lives.lives"] = "vies",
	["Timer.parSeconds"] = "s d'objectif chrono",
	["Progression.requiredPercent"] = "% des objets requis",
	["Exploration.mapSize"] = "studs de carte",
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
	local d = { genre = analysis.genre, mechanics = {}, goals = {}, quantities = {} }
	for _, m in ipairs(analysis.mechanics) do
		table.insert(d.mechanics, m.id)
	end
	for _, g in ipairs(analysis.goals or {}) do
		table.insert(d.goals, g)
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
		end
	end
	for k, v in pairs(analysis.quantities or {}) do
		d.quantities[k] = v
	end
	d.unknown = analysis.unknownFeatures or {}
	return d
end

function ConversationManager:_bullets(d)
	local lines = {}
	table.insert(lines, "• Type de jeu : " .. (d.genre or "pas encore précisé"))
	if #d.goals > 0 then
		local goals = {}
		for _, g in ipairs(d.goals) do
			table.insert(goals, GOAL_LABEL[g] or g)
		end
		table.insert(lines, "• But : " .. table.concat(goals, ", "))
	end
	if #d.mechanics > 0 then
		local names = {}
		for _, id in ipairs(d.mechanics) do
			table.insert(names, self:_mechanicName(id))
		end
		table.insert(lines, "• Éléments : " .. table.concat(names, ", "))
	end
	local settings = {}
	if d.difficulty then
		table.insert(settings, d.difficulty)
	end
	if d.length then
		table.insert(settings, d.length)
	end
	for _, k in ipairs(QUANTITY_ORDER) do
		if d.quantities[k] then
			table.insert(settings, ("%d %s"):format(d.quantities[k], QUANTITY_LABEL[k]))
		end
	end
	if #settings > 0 then
		table.insert(lines, "• Réglages : " .. table.concat(settings, ", "))
	end
	if d.theme then
		table.insert(lines, "• Décor : " .. themeName(d.theme))
	end
	return lines
end

function ConversationManager:_missing(analysis)
	local questions = {}
	if #analysis.mechanics == 0 then
		table.insert(
			questions,
			"Quel type de jeu veux-tu ? Par exemple : un obby (parcours d'obstacles), une aventure à explorer, un jeu de collecte de pièces."
		)
	end
	if #analysis.goals == 0 then
		table.insert(
			questions,
			"Quel est le but du joueur ? Par exemple : atteindre l'arrivée, ramasser tous les objets, survivre."
		)
	end
	local hasDifficulty, hasLength, hasTheme = false, false, false
	for _, c in ipairs(analysis.constraints) do
		if c:sub(1, 11) == "Difficulty:" then
			hasDifficulty = true
		elseif c:sub(1, 7) == "Length:" then
			hasLength = true
		elseif c:sub(1, 6) == "Theme:" then
			hasTheme = true
		end
	end
	if not hasDifficulty and not hasLength then
		table.insert(
			questions,
			"Plutôt facile ou difficile, court ou long ? Tu peux aussi donner des nombres : « 15 plateformes », « 20 pièces », « 3 vies »."
		)
	end
	-- le décor n'est demandé que s'il y a déjà d'autres questions (il ne bloque jamais la génération)
	if #questions > 0 and not hasTheme then
		table.insert(questions, "Un décor ? Volcan (lave), glace, jungle, espace, bonbons ou nuit.")
	end
	return questions
end

-- Plan annoncé avant la première construction.
function ConversationManager:_planText(d)
	local implemented, planned = {}, {}
	for _, id in ipairs(d.mechanics) do
		local def = self._registry:Get(id)
		if def and def.status == Constants.MechanicStatus.Implemented then
			if id ~= "Exploration" then
				table.insert(implemented, def.name)
			end
		else
			table.insert(planned, self:_mechanicName(id))
		end
	end
	local lines = { "Parfait, j'ai ce qu'il me faut. Voici le plan :" }
	local n = 0
	local function step(text)
		n += 1
		table.insert(lines, ("%d. %s"):format(n, text))
	end
	step("Créer la carte et le point de départ dans ta base")
	if #implemented > 0 then
		step("Installer : " .. table.concat(implemented, ", "))
	end
	if d.theme then
		step("Appliquer le décor " .. themeName(d.theme))
	end
	step("Vérifier que tout est jouable (écarts de saut, arrivée atteignable...)")
	step("Sauvegarder le projet")
	if #planned > 0 then
		table.insert(
			lines,
			"À savoir : je ne sais pas encore construire "
				.. table.concat(planned, ", ")
				.. " (c'est prévu, je le note)."
		)
	end
	if #d.unknown > 0 then
		table.insert(
			lines,
			"Je n'ai pas reconnu : « "
				.. table.concat(d.unknown, " » ; « ")
				.. " ». Je le garde comme idée pour plus tard."
		)
	end
	table.insert(lines, "Je m'y mets, je te fais un bilan dès que c'est prêt.")
	return table.concat(lines, "\n")
end

-- Ce qui change entre deux versions du jeu (avant → après).
function ConversationManager:_diffText(before, after)
	local changes = {}
	local had = {}
	for _, id in ipairs(before.mechanics or {}) do
		had[id] = true
	end
	for _, id in ipairs(after.mechanics) do
		if not had[id] then
			table.insert(changes, "• Ajout : " .. self:_mechanicName(id))
		end
	end
	if after.theme ~= before.theme and after.theme then
		table.insert(
			changes,
			("• Décor : %s → %s"):format(
				before.theme and themeName(before.theme) or "aucun",
				themeName(after.theme)
			)
		)
	end
	if after.difficulty ~= before.difficulty and after.difficulty then
		table.insert(changes, ("• Difficulté : %s → %s"):format(before.difficulty or "normale", after.difficulty))
	end
	for _, k in ipairs(QUANTITY_ORDER) do
		local a, b = (before.quantities or {})[k], after.quantities[k]
		if b and a ~= b then
			table.insert(
				changes,
				("• %s : %s → %d"):format(QUANTITY_LABEL[k], a and tostring(a) or "par défaut", b)
			)
		end
	end
	if #changes == 0 then
		return "Je reconstruis le jeu avec ta demande, mais je n'y ai pas repéré de changement précis. "
			.. "Pour être sûr que je comprenne, essaie par exemple « ajoute un chrono », « décor glace », « 20 pièces » ou « plus difficile »."
	end
	return "D'accord, je modifie ton jeu :\n"
		.. table.concat(changes, "\n")
		.. "\nJe reconstruis une nouvelle version et je te fais le bilan."
end

function ConversationManager:_helpText()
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
		"• Construire : " .. table.concat(names, ", "),
		"• Décors : " .. table.concat(themes, ", "),
		"• Régler la difficulté, la durée et les quantités (« 15 plateformes », « 3 vies », « en 60 secondes »)",
		"• Modifier le jeu au fil de la conversation : chaque modification est une nouvelle version sauvegardée",
		"Décris-moi ton jeu en une phrase, par exemple : « un obby de lave difficile avec un chrono et 3 vies ».",
	}, "\n")
end

-- ------------------------------------------------------------------------------ API

function ConversationManager:Message(userId, text, conversationId)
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
			rounds = 0,
			builds = 0,
			createdAt = self._clock(),
			updatedAt = self._clock(),
		}
		self:_bucket(userId)[id] = conv
		self:_evict(userId)
	end

	local added = {}
	table.insert(added, self:_addTurn(conv, "user", text))
	local reply = { conversationId = conv.id, title = conv.title, added = added, questions = {} }

	-- petites phrases (remerciements) et demandes d'aide : réponse directe, rien n'est construit
	local go = isGo(text)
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
		table.insert(conv.brief, text)
		while #conv.brief > self._config.MaxBriefMessages do
			table.remove(conv.brief, 1)
		end
	end

	if #conv.brief == 0 then
		table.insert(
			added,
			self:_addTurn(
				conv,
				"assistant",
				"Avec plaisir, mais décris-moi d'abord le jeu que tu veux (type de jeu, but, éléments), puis dis « go »."
			)
		)
		reply.action = "ask"
		return reply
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
	local questions = (not go and not followUp and conv.rounds < self._config.MaxClarifyRounds)
			and self:_missing(analysis)
		or {}
	if #questions > 0 then
		local intro = conv.rounds == 0 and "Bonne idée ! Voici ce que j'ai compris :"
			or "Merci, c'est plus clair. Voici où on en est :"
		conv.rounds += 1
		reply.action = "ask"
		reply.questions = questions
		local lines = { intro }
		for _, line in ipairs(self:_bullets(detected)) do
			table.insert(lines, line)
		end
		table.insert(
			lines,
			(
				#questions == 1 and "Avant de construire, une question :"
				or ("Avant de construire, %d questions :"):format(#questions)
			)
		)
		for i, q in ipairs(questions) do
			table.insert(lines, ("%d. %s"):format(i, q))
		end
		table.insert(lines, "Réponds comme tu veux, ou dis « go » et je choisis pour toi.")
		table.insert(added, self:_addTurn(conv, "assistant", table.concat(lines, "\n")))
		return reply
	end

	reply.action = "build"
	reply.prompt = prompt
	local message = followUp and self:_diffText(conv.lastDetected or {}, detected) or self:_planText(detected)
	conv.lastDetected = detected
	table.insert(added, self:_addTurn(conv, "assistant", message))
	return reply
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
						table.insert(
							parts,
							label and ("%s %s"):format(tostring(value), label)
								or ("%s.%s = %s"):format(mech, name, tostring(value))
						)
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
			"Tu es placé au départ du jeu, dans ta base. Les autres joueurs peuvent y jouer avec la dalle « Jouer »."
		)
		-- idées de suite : seulement ce qui n'est pas déjà dans le jeu
		local built = {}
		for _, id in ipairs(type(result) == "table" and result.built or {}) do
			built[type(id) == "table" and id.id or id] = true
		end
		local ideas = {}
		for _, idea in ipairs({
			{ "Timer", "« ajoute un chrono »" },
			{ "Checkpoints", "« ajoute des points de contrôle »" },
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
		rounds = conv.rounds,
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
