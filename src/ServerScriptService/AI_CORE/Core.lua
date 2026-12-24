--!nonstrict
--[[
	Core — orchestrateur central du AI CORE.

	Le Core ne contient pas la logique des moteurs : il valide les modules, crée les demandes,
	câble les étapes du pipeline vers les moteurs et décide de l'état final. Les demandes
	utilisateur n'obtiennent JAMAIS de référence vers un module : seules les méthodes publiques
	ci-dessous sont exposées, et chacune vérifie le propriétaire de la demande.

	Convention de retour : (résultat) | (nil/false, ErrorRecord).

	API publique :
		Core.new(dependencies, config?)  -> Core
		Core:Initialize()                -> (true) | (false, { ErrorRecord })
		Core:CreateRequest(player, prompt, mode)  -> (PublicRequest) | (nil, ErrorRecord)
		Core:StartRequest(requestId, player)      -> (PublicRequest) | (nil, ErrorRecord)   (bloquant : exécute le pipeline)
		Core:Generate(player, prompt, mode)       -> (PublicRequest) | (nil, ErrorRecord)   (Create + Start)
		Core:ResumeRequest(requestId, player)     -> (PublicRequest) | (nil, ErrorRecord)
		Core:GetRequest(requestId, player)        -> (PublicRequest) | (nil, ErrorRecord)
		Core:GetStatus(requestId, player)         -> (Status) | (nil, ErrorRecord)
		Core:CancelRequest(requestId, player)     -> (true) | (false, ErrorRecord)
		Core:OnProgress(callback)        -> disconnect()      callback(userId, Status)
		Core:Chat(player, text, conversationId?, mode?) -> (ChatReply) | (nil, ErrorRecord)
		Core:GetChats(player)                           -> ({ chat }) | (nil, ErrorRecord)
		Core:GetChat(player, conversationId)            -> (chat) | (nil, ErrorRecord)
		Core:RestartRun(player) / Core:GetCatalog()
		Core:JoinGame(player, ownerUserId)              -> (true) | (nil, ErrorRecord)   jouer au jeu d'une base
		Core:LeaveGame(player)                          -> (true) | (nil, ErrorRecord)   retour devant son studio

	dependencies = table { [nomDuModule] = instance }. Requis : ErrorManager, StateManager,
	RequestManager, PipelineManager, PromptEngine, PlanningEngine, MechanicRegistry,
	AIProfileManager, GameBuilder, QualityEngine. Optionnels : InnovationEngine, RepairEngine,
	SaveManager, ProviderManager, ConversationManager, HubManager (bases : chaque jeu est construit
	dans la base de son créateur). ModuleRegistry et DependencyManager sont créés par le Core
	s'ils ne sont pas fournis.
]]

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local DefaultConfig = require(Shared:WaitForChild("Config"))
local ModuleRegistryClass = require(script.Parent.CoreSystems.ModuleRegistry)
local DependencyManagerClass = require(script.Parent.CoreSystems.DependencyManager)
local ThemeGate = require(script.Parent.Economy.ThemeGate)
local ModelBoost = require(script.Parent.Engines.ModelBoost)
local Recipes = require(script.Parent.Engines.Recipes)
local Catalog = require(game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared"):WaitForChild("CityCatalog"))

local Code = Constants.ErrorCode
local RS = Constants.RequestState
local SS = Constants.StepStatus

local SPECS = {
	ErrorManager = { methods = { "Create", "FromException" } },
	StateManager = { methods = { "Transition" }, deps = { "ErrorManager" } },
	RequestManager = {
		methods = { "Create", "Get", "GetOwned", "Cancel", "CheckTimeouts", "Cleanup" },
		deps = { "ErrorManager", "StateManager" },
	},
	PipelineManager = { methods = { "Run", "SetHandler" }, deps = { "ErrorManager", "StateManager" } },
	MechanicRegistry = {
		methods = { "Get", "Has", "ResolveDependencies", "GetKeywordCatalog", "ValidateParams" },
		deps = { "ErrorManager" },
	},
	PromptEngine = { methods = { "Analyze" }, deps = { "ErrorManager" } },
	PlanningEngine = { methods = { "CreatePlan" }, deps = { "ErrorManager", "MechanicRegistry" } },
	AIProfileManager = { methods = { "SelectForAnalysis", "RecordOutcome" }, deps = { "ErrorManager" } },
	GameBuilder = { methods = { "CreateStructure", "Build", "Cleanup" }, deps = { "ErrorManager", "MechanicRegistry" } },
	QualityEngine = { methods = { "Validate" }, deps = { "MechanicRegistry" } },
	InnovationEngine = { optional = true, methods = { "Propose" }, deps = { "MechanicRegistry" } },
	RepairEngine = { optional = true, methods = { "Repair" }, deps = { "GameBuilder", "QualityEngine" } },
	SaveManager = { optional = true, methods = { "SaveProject" }, deps = { "ErrorManager" } },
	ProviderManager = { optional = true, methods = { "IsConnected" }, deps = { "ErrorManager" } },
	HubManager = { optional = true, methods = { "GetPlotOrigin", "GetReturnCFrame" } },
	ConversationManager = {
		optional = true,
		methods = {
			"Message",
			"AddAssistant",
			"RecordResult",
			"GetProjectId",
			"SetProjectId",
			"Persist",
			"List",
			"Get",
		},
		deps = { "ErrorManager" },
	},
}

local Core = {}
Core.__index = Core

local function merge(base, override)
	local out = table.clone(base)
	for k, v in pairs(override or {}) do
		out[k] = v
	end
	return out
end

function Core.new(dependencies, config)
	assert(type(dependencies) == "table", "Core.new: dependencies doit être une table")
	local self = setmetatable({}, Core)
	self._deps = dependencies
	self._config = merge(DefaultConfig, config)
	self._initialized = false
	self._listeners = {}
	-- BloxHub : dernier brouillon terminé et projet actuellement sur le terrain, par joueur
	-- userId -> { projectId, requestId, title, recipe?, pitch?, theme?, qualityScore, builtCount, build, version?, finished }
	-- build identifie une version, même sans sauvegarde ; finished : son créateur l'a terminée
	self._lastDraft = {}
	self._drafts = {} -- userId -> { [projectId] = brouillon } (reprise sans DataStore)
	self._finishedRequest = {} -- userId -> demande gagnée avant la fin de sa génération
	self._plotProject = {} -- userId -> projectId construit sur le terrain
	self._structureCache = {} -- userId -> { [projectId] = structure } (reconstruction sans DataStore)
	self._plotBuilds = 0
	self._profileSource = nil -- function(userId) -> Profile? (BloxHub) ; nil = aucun décor verrouillé
	self._errors = dependencies.ErrorManager
	-- Sans ErrorManager, Initialize() échouera proprement avec une erreur de module manquant.
	self._registry = dependencies.ModuleRegistry
		or (dependencies.ErrorManager and ModuleRegistryClass.new(dependencies.ErrorManager))
	self._depManager = dependencies.DependencyManager
		or (dependencies.ErrorManager and DependencyManagerClass.new(dependencies.ErrorManager))
	return self
end

-- ---------------------------------------------------------------------------------------------
-- Initialisation
-- ---------------------------------------------------------------------------------------------

function Core:Initialize()
	if self._initialized then
		return true
	end
	if not self._errors then
		return false,
			{ { code = Code.ModuleMissing, message = "ErrorManager requis.", module = "Core", time = os.time() } }
	end

	local errs = {}
	local names = {}
	for name in pairs(SPECS) do
		table.insert(names, name)
	end
	table.sort(names)

	for _, name in ipairs(names) do
		local spec = SPECS[name]
		local module = self._deps[name]
		if module == nil then
			if not spec.optional then
				table.insert(
					errs,
					self._errors:Create(
						Code.ModuleMissing,
						"Module requis absent : " .. name,
						"Core",
						{ module = name }
					)
				)
			end
		else
			local ok, err = self._registry:Register(
				name,
				module,
				{ requiredMethods = spec.methods, dependencies = spec.deps, optional = spec.optional }
			)
			if not ok then
				table.insert(errs, err)
			end
		end
	end
	if #errs > 0 then
		return false, errs
	end

	for _, name in ipairs(names) do
		if self._registry:Has(name) then
			self._depManager:Add(name, SPECS[name].deps or {})
		end
	end
	local order, derrs = self._depManager:GetOrder()
	if not order then
		return false, derrs
	end

	-- cohérence du registre de mécaniques (dépendances/cycles)
	local registry = self._deps.MechanicRegistry
	if type(registry.Validate) == "function" then
		local okV, verrs = registry:Validate()
		if not okV then
			return false, verrs
		end
	end

	local okI, ierr = self._registry:InitializeAll(order)
	if not okI then
		return false, { ierr }
	end

	self:_installHandlers()
	local hub = self._deps.HubManager
	if hub then
		hub.onRelease = function(userId)
			self:ClearPlot(userId)
		end
	end
	local conversations = self._deps.ConversationManager
	if conversations then
		conversations.themeUnlocked = function(userId, themeId)
			return not self._profileSource or ThemeGate.isUnlocked(themeId, self._profileSource(userId))
		end
	end
	self._initialized = true
	return true
end

function Core:IsInitialized()
	return self._initialized
end

-- ---------------------------------------------------------------------------------------------
-- Aides internes
-- ---------------------------------------------------------------------------------------------

function Core:_mod(name)
	return self._registry:Get(name)
end

function Core:_fail(code, message, context)
	return nil, self._errors:Create(code, message, "Core", context)
end

function Core:_playerId(player)
	local t = typeof(player)
	if (t == "Instance" or t == "table") and type(player.UserId) == "number" and player.UserId > 0 then
		return player.UserId
	end
	return nil
end

local function publicErrors(list)
	local out = {}
	for _, e in ipairs(list) do
		table.insert(out, { code = e.code, message = e.message, step = e.step })
	end
	return out
end

local function publicSteps(steps)
	local out = {}
	for _, s in ipairs(steps) do
		table.insert(out, {
			id = s.id,
			name = s.name,
			status = s.status,
			startedAt = s.startedAt,
			finishedAt = s.finishedAt,
			result = s.result,
			errors = publicErrors(s.errors),
		})
	end
	return out
end

-- Vue publique : jamais request.data (objets internes) ni les contextes d'erreur.
local function publicRequest(request)
	return {
		id = request.id,
		userId = request.userId,
		prompt = request.prompt,
		mode = request.mode,
		createdAt = request.createdAt,
		updatedAt = request.updatedAt,
		state = request.state,
		currentStep = request.currentStep,
		result = request.result,
		errors = publicErrors(request.errors),
		engineVersion = request.engineVersion,
		steps = publicSteps(request.steps),
	}
end

local function publicStatus(request)
	local steps = {}
	for _, s in ipairs(request.steps) do
		table.insert(steps, { id = s.id, name = s.name, status = s.status })
	end
	return {
		id = request.id,
		state = request.state,
		currentStep = request.currentStep,
		steps = steps,
		errors = publicErrors(request.errors),
		result = request.result,
	}
end

function Core:_emit(request)
	local status = publicStatus(request)
	for _, cb in ipairs(self._listeners) do
		pcall(cb, request.userId, status)
	end
end

-- Messages ajoutés à une conversation hors d'une réponse directe (résumé de fin de génération).
function Core:OnConversation(callback)
	assert(type(callback) == "function", "callback requis")
	self._chatListeners = self._chatListeners or {}
	table.insert(self._chatListeners, callback)
	return function()
		local i = table.find(self._chatListeners, callback)
		if i then
			table.remove(self._chatListeners, i)
		end
	end
end

function Core:OnProgress(callback)
	assert(type(callback) == "function", "callback requis")
	table.insert(self._listeners, callback)
	return function()
		local i = table.find(self._listeners, callback)
		if i then
			table.remove(self._listeners, i)
		end
	end
end

function Core:_authorize(requestId, player)
	if not self._initialized then
		return nil, self._errors:Create(Code.NotInitialized, "Le AI CORE n'est pas initialisé.", "Core")
	end
	local userId = self:_playerId(player)
	if not userId then
		return nil, self._errors:Create(Code.InvalidPlayer, "Joueur invalide.", "Core")
	end
	return self:_mod("RequestManager"):GetOwned(requestId, userId)
end

-- ---------------------------------------------------------------------------------------------
-- API publique
-- ---------------------------------------------------------------------------------------------

function Core:CreateRequest(player, prompt, mode)
	if not self._initialized then
		return self:_fail(Code.NotInitialized, "Le AI CORE n'est pas initialisé.")
	end
	local userId = self:_playerId(player)
	if not userId then
		return self:_fail(Code.InvalidPlayer, "Joueur invalide.")
	end
	local requests = self:_mod("RequestManager")
	requests:CheckTimeouts()
	requests:Cleanup()
	local request, err = requests:Create(userId, prompt, mode)
	if not request then
		return nil, err
	end
	self:_emit(request)
	return publicRequest(request)
end

function Core:GetRequest(requestId, player)
	local request, err = self:_authorize(requestId, player)
	if not request then
		return nil, err
	end
	return publicRequest(request)
end

function Core:GetStatus(requestId, player)
	local request, err = self:_authorize(requestId, player)
	if not request then
		return nil, err
	end
	return publicStatus(request)
end

function Core:CancelRequest(requestId, player)
	local request, err = self:_authorize(requestId, player)
	if not request then
		return false, err
	end
	local ok, cerr = self:_mod("RequestManager"):Cancel(requestId, request.userId)
	if not ok then
		return false, cerr
	end
	-- retire ce qui a déjà été construit pour cette demande
	pcall(function()
		self:_mod("GameBuilder"):Cleanup(request.id)
	end)
	request.data.buildResult = nil
	self:_emit(request)
	return true
end

function Core:_run(request)
	local pipeline = self:_mod("PipelineManager")
	local outcome = pipeline:Run(request, function(r)
		self:_emit(r)
	end)

	if outcome == "Cancelled" then
		pcall(function()
			self:_mod("GameBuilder"):Cleanup(request.id)
		end)
		request.data.buildResult = nil
		self:_emit(request)
		self:_noteConversation(request, RS.Cancelled)
		return
	end

	local states = self:_mod("StateManager")
	if outcome == "Failed" then
		states:Transition(request, RS.Failed, "pipeline failed")
		self:_emit(request)
		self:_noteConversation(request, RS.Failed)
		return
	end

	-- Décision honnête de l'état final
	local d = request.data
	local reasons = {}
	if not (d.report and d.report.passed) then
		table.insert(reasons, "tests de qualité non réussis")
	end
	if d.buildResult and #d.buildResult.skipped > 0 then
		table.insert(reasons, "mécaniques planifiées mais non construites")
	end
	if d.proposals and #d.proposals > 0 then
		table.insert(reasons, "fonctionnalités inconnues : propositions expérimentales uniquement")
	end
	if not d.savedVersion then
		table.insert(reasons, "projet non sauvegardé")
	end
	request.result = request.result or {}
	request.result.reviewReasons = reasons
	states:Transition(request, #reasons > 0 and RS.NeedsReview or RS.Completed, table.concat(reasons, "; "))
	self:_emit(request)
	self:_noteConversation(request, request.state)
end

-- Ajoute le résultat à la conversation liée (si elle existe) puis la sauvegarde. Jamais bloquant pour le pipeline.
function Core:_noteConversation(request, state)
	local conversations = self:_mod("ConversationManager")
	local conversationId = request.data.conversationId
	if not conversations or not conversationId then
		return
	end
	local ok, turn = pcall(
		conversations.RecordResult,
		conversations,
		request.userId,
		conversationId,
		state,
		request.result,
		request.errors
	)
	if ok and turn then
		for _, cb in ipairs(self._chatListeners or {}) do
			pcall(cb, request.userId, conversationId, turn)
		end
	end
	pcall(conversations.Persist, conversations, request.userId, conversationId)
end

-- « Rejouer » : relance la partie du joueur dans le jeu généré (n'importe quel joueur, sa partie seulement).
function Core:RestartRun(player)
	if not self._initialized then
		return self:_fail(Code.NotInitialized, "Le AI CORE n'est pas initialisé.")
	end
	if not self:_playerId(player) then
		return self:_fail(Code.InvalidPlayer, "Joueur invalide.")
	end
	return self:_mod("GameBuilder"):ResetPlayer(player)
end

function Core:JoinGame(player, ownerUserId)
	if not self._initialized then
		return self:_fail(Code.NotInitialized, "Le AI CORE n'est pas initialisé.")
	end
	if not self:_playerId(player) or type(ownerUserId) ~= "number" then
		return self:_fail(Code.InvalidPlayer, "Joueur invalide.")
	end
	local ok, why = self:_mod("GameBuilder"):JoinPlayer(player, ownerUserId)
	if not ok then
		return self:_fail(Code.RequestNotFound, tostring(why or "Jeu introuvable."))
	end
	return true
end

-- Boutique : profils des joueurs (achats de décors). Sans source, tous les décors sont permis
-- (tests, Studio sans hub) ; avec une source, un profil absent ne débloque que les décors de départ.
function Core:SetProfileSource(fn)
	self._profileSource = fn
end

-- Jeu posé sur le terrain de ce joueur (brouillon que BloxHub peut publier), ou nil.
function Core:GetLastDraft(userId)
	local d = self._lastDraft[userId]
	return d and table.clone(d) or nil
end

local function piecesOf(structure)
	for _, m in ipairs(structure.mechanics) do
		if m.id == "Collectibles" then
			return m.params.count
		end
	end
	return 0
end

function Core:MaxPieces()
	return self:_mod("MechanicRegistry"):Get("Collectibles").params.count.max
end

-- onPlotChanged (init.server) : un terrain a reçu ou perdu un jeu
function Core:_plotMoved()
	if self.onPlotChanged then
		self.onPlotChanged()
	end
end

function Core:_setDraft(userId, draft)
	self._lastDraft[userId] = draft
	self._drafts[userId] = self._drafts[userId] or {}
	self._drafts[userId][draft.projectId] = draft
	self._plotProject[userId] = draft.projectId
	self:_plotMoved()
end

function Core:_finish(userId, draft)
	if draft.finished then
		return
	end
	draft.finished = true
	local save = draft.version and self:_mod("SaveManager")
	if save then
		task.spawn(save.MarkFinished, save, userId, draft.projectId, draft.version)
	end
end

-- Le créateur a gagné dans son propre jeu : la version posée sur son terrain est « finie ».
-- Refusé si cette demande n'est plus celle du terrain (ancienne version).
function Core:MarkFinished(userId, requestId)
	if not self._initialized or type(requestId) ~= "string" or self:_mod("GameBuilder"):GameOf(userId) ~= requestId then
		return false
	end
	local draft = self._lastDraft[userId]
	if draft and draft.requestId == requestId then
		self:_finish(userId, draft)
	else
		self._finishedRequest[userId] = requestId -- génération pas tout à fait terminée : repris à l'étape finale
	end
	return true
end

-- Le studio n'est plus à ce joueur : son jeu quitte le terrain, ceux qui y jouaient rentrent en ville.
function Core:ClearPlot(userId)
	local builder = self:_mod("GameBuilder")
	for _, player in ipairs(builder:PlayersOf(userId)) do
		self:LeaveGame(player)
	end
	local requestId = builder:GameOf(userId)
	if requestId then
		builder:Cleanup(requestId)
	end
	self._lastDraft[userId] = nil
	self._plotProject[userId] = nil
	self:_plotMoved()
	self._finishedRequest[userId] = nil
end

-- Projet actuellement construit sur le terrain du joueur (dernière génération ou SetOnPlot).
function Core:GetPlotProjectId(userId)
	return self._plotProject[userId]
end

local function deepCopy(v)
	if type(v) ~= "table" then
		return v
	end
	local out = {}
	for k, x in pairs(v) do
		out[k] = deepCopy(x)
	end
	return out
end

-- Le joueur est parti : ses jeux ne restent pas en mémoire (il peut continuer sur un autre serveur).
function Core:Forget(userId)
	self._drafts[userId] = nil
	self._structureCache[userId] = nil
end

-- Copie de la structure d'un projet (dernière version, ou celle demandée) : sauvegarde, sinon mémoire
-- de cette session (Studio sans API). -> structure, enregistrement? | (nil, erreur)
-- build : construction attendue (publication) ; une autre n'est jamais rendue à la place.
function Core:GetProjectStructure(userId, projectId, version, build)
	if not self._initialized then
		return self:_fail(Code.NotInitialized, "Le AI CORE n'est pas initialisé.")
	end
	if type(userId) ~= "number" or type(projectId) ~= "string" then
		return self:_fail(Code.InvalidPlayer, "Joueur ou projet invalide.")
	end
	local known = self._drafts[userId] and self._drafts[userId][projectId]
	local cached = self._structureCache[userId] and self._structureCache[userId][projectId]
	if cached then
		-- la construction demandée, ou une dernière version qui n'a pas pu être enregistrée
		local unsaved = version == nil and known ~= nil and known.version == nil
		if build ~= nil and tostring(cached.seed) == build or build == nil and unsaved then
			return deepCopy(cached)
		end
	end
	local structure, record
	local save = self:_mod("SaveManager")
	if save and type(save.LoadProject) == "function" then
		record = save:LoadProject(userId, projectId, version)
		structure = record and type(record.data) == "table" and record.data.structure or nil
	end
	if not structure then
		-- la mémoire ne garde que la dernière version : jamais une autre que celle demandée
		if version == nil or (known and known.version == version) then
			structure = cached
		end
	end
	if type(structure) ~= "table" or (build ~= nil and tostring(structure.seed) ~= build) then
		return self:_fail(Code.RequestNotFound, "Projet introuvable : sa sauvegarde n'est pas disponible.")
	end
	return deepCopy(structure), record
end

-- Store : construit un jeu dans une zone (créateur fictif zoneUserId) -> requestId | (nil, erreur)
-- title : nom publié, à la place du titre choisi par le générateur
function Core:BuildInZone(zoneUserId, structure, origin, title)
	if not self._initialized then
		return self:_fail(Code.NotInitialized, "Le AI CORE n'est pas initialisé.")
	end
	structure = deepCopy(structure)
	self._plotBuilds += 1
	structure.requestId = ("zone_%d_%d"):format(-zoneUserId, self._plotBuilds)
	structure.userId = zoneUserId
	structure.origin = origin
	structure.title = title or structure.title
	local result, err = self:_mod("GameBuilder"):Build(structure)
	if not result then
		return nil, err
	end
	return structure.requestId
end

function Core:HasGame(ownerUserId)
	return self:_mod("GameBuilder"):GameOf(ownerUserId) ~= nil
end

function Core:GamePlayers(ownerUserId)
	return self:_mod("GameBuilder"):PlayersOf(ownerUserId)
end

function Core:CleanupGame(requestId)
	return self:_mod("GameBuilder"):Cleanup(requestId)
end

-- Reconstruit un projet sauvegardé sur le terrain de son propriétaire, comme une génération
-- (GameBuilder:Build démarre aussi le runtime). Sans sauvegarde disponible (Studio sans accès aux
-- API), utilise la structure gardée en mémoire depuis la génération de cette session.
-- Le brouillon suit : même score, même « fini » que lorsque le jeu a quitté le terrain.
function Core:BuildProjectOnPlot(userId, projectId, title)
	local structure, record = self:GetProjectStructure(userId, projectId)
	if not structure then
		return nil, record
	end
	structure.title = title or structure.title
	self._plotBuilds += 1
	structure.requestId = ("plot_%d_%d"):format(userId, self._plotBuilds)
	structure.userId = userId
	local hub = self:_mod("HubManager")
	if hub then
		local origin, why = hub:GetPlotOrigin(userId)
		if not origin then
			return self:_fail(Code.BuildFailed, tostring(why))
		end
		structure.origin = origin
	end
	local result, err = self:_mod("GameBuilder"):Build(structure)
	if not result then
		return nil, err
	end
	local build = tostring(structure.seed)
	local known = self._drafts[userId] and self._drafts[userId][projectId]
	local data = record and type(record.data) == "table" and record.data
	local draft
	if data and type(data.structure) == "table" then
		local plan = type(data.plan) == "table" and data.plan or {}
		draft = {
			projectId = projectId,
			title = data.title or structure.title,
			recipe = plan.recipe,
			pitch = plan.pitch,
			theme = structure.theme,
			prompt = data.prompt,
			pieces = piecesOf(structure),
			-- absents des jeux enregistrés avant la création simple
			qualityScore = data.qualityScore or (data.qualityPassed and 1 or 0.5),
			builtCount = data.builtCount or #result.built,
			build = build,
			version = record.version,
			finished = record.finished == true or (known ~= nil and known.build == build and known.finished),
		}
	else
		draft = table.clone(known)
	end
	draft.requestId = structure.requestId
	self:_setDraft(userId, draft)
	return true
end

function Core:LeaveGame(player)
	if not self._initialized then
		return self:_fail(Code.NotInitialized, "Le AI CORE n'est pas initialisé.")
	end
	if not self:_playerId(player) then
		return self:_fail(Code.InvalidPlayer, "Joueur invalide.")
	end
	self:_mod("GameBuilder"):LeavePlayer(player)
	local hub = self:_mod("HubManager")
	if hub and typeof(player) == "Instance" and player.Character then
		player.Character:PivotTo(hub:GetReturnCFrame(player.UserId))
	end
	return true
end

-- Catalogue public : mécaniques (avec leur statut réel) et décors disponibles.
function Core:GetCatalog()
	if not self._initialized then
		return self:_fail(Code.NotInitialized, "Le AI CORE n'est pas initialisé.")
	end
	local mechanics = {}
	for _, def in ipairs(self:_mod("MechanicRegistry"):List()) do
		local params = {}
		for name, spec in pairs(def.params) do
			table.insert(params, ("%s %s–%s"):format(name, tostring(spec.min or "?"), tostring(spec.max or "?")))
		end
		table.sort(params)
		local keywords = {}
		for i = 1, math.min(4, #(def.keywords or {})) do
			keywords[i] = (def.keywords[i]:gsub("%*", ""))
		end
		table.insert(mechanics, {
			id = def.id,
			name = def.name,
			description = def.description,
			status = def.status,
			params = params,
			keywords = keywords,
		})
	end
	local Themes = require(script.Parent.Engines.Themes)
	local themes = {}
	for _, id in ipairs(Themes.List()) do
		table.insert(themes, { id = id, name = Themes.Get(id).name })
	end
	return { mechanics = mechanics, themes = themes }
end

function Core:StartRequest(requestId, player)
	local request, err = self:_authorize(requestId, player)
	if not request then
		return nil, err
	end
	local ok, terr = self:_mod("StateManager"):Transition(request, RS.Running, "start")
	if not ok then
		return nil, terr
	end
	self:_emit(request)
	self:_run(request)
	return publicRequest(request)
end

function Core:Generate(player, prompt, mode)
	local created, err = self:CreateRequest(player, prompt, mode)
	if not created then
		return nil, err
	end
	return self:StartRequest(created.id, player)
end

-- Conversation : un message du joueur. Selon le cas, l'assistant répond seulement (action "ask") ou une
-- demande de génération est créée (action "build", reply.requestId) ; l'appelant la démarre
-- avec StartRequest(reply.requestId, player).
-- onlyIfChanged : voir ConversationManager:Message.
function Core:Chat(player, text, conversationId, mode, onlyIfChanged)
	if not self._initialized then
		return self:_fail(Code.NotInitialized, "Le AI CORE n'est pas initialisé.")
	end
	local userId = self:_playerId(player)
	if not userId then
		return self:_fail(Code.InvalidPlayer, "Joueur invalide.")
	end
	local conversations = self:_mod("ConversationManager")
	if not conversations then
		return self:_fail(Code.ModuleMissing, "ConversationManager absent.")
	end
	local reply, err = conversations:Message(userId, text, conversationId, onlyIfChanged)
	if not reply then
		return nil, err
	end
	if reply.unchanged then
		return reply -- rien à construire ni à enregistrer
	end
	if reply.action == "build" then
		local created, cerr = self:CreateRequest(player, reply.prompt, mode)
		if not created then
			reply.action = "ask"
			reply.error = { code = cerr.code, message = cerr.message }
			local turn = conversations:AddAssistant(
				userId,
				reply.conversationId,
				"Impossible de lancer la génération : " .. tostring(cerr.message)
			)
			if turn then
				table.insert(reply.added, turn)
			end
		else
			local request = self:_mod("RequestManager"):Get(created.id)
			if request then
				request.data.conversationId = reply.conversationId
				request.data.projectId = conversations:GetProjectId(userId, reply.conversationId)
			end
			reply.requestId = created.id
		end
	end
	task.spawn(function()
		pcall(conversations.Persist, conversations, userId, reply.conversationId)
	end)
	return reply
end

-- Robot de « Modifier » : une phrase sur le jeu du terrain. -> reply comme Chat | (nil, erreur)
function Core:Retouch(player, text)
	local draft = self._lastDraft[player.UserId]
	local conversations = self:_mod("ConversationManager")
	if not draft or not conversations then
		return self:_fail(Code.RequestNotFound, "Aucun jeu à modifier.")
	end
	local conversationId = conversations:Adopt(player.UserId, draft)
	return self:Chat(player, text, conversationId, Constants.Modes.CompleteGame, true)
end

-- La construction demandée par Retouch a échoué : la phrase est oubliée.
function Core:UndoRetouch(player, conversationId)
	self:_mod("ConversationManager"):Undo(player.UserId, conversationId)
end

function Core:GetChats(player)
	if not self._initialized then
		return self:_fail(Code.NotInitialized, "Le AI CORE n'est pas initialisé.")
	end
	local userId = self:_playerId(player)
	local conversations = self:_mod("ConversationManager")
	if not userId or not conversations then
		return self:_fail(Code.InvalidPlayer, "Joueur invalide ou conversations indisponibles.")
	end
	return conversations:List(userId)
end

function Core:GetChat(player, conversationId)
	if not self._initialized then
		return self:_fail(Code.NotInitialized, "Le AI CORE n'est pas initialisé.")
	end
	local userId = self:_playerId(player)
	local conversations = self:_mod("ConversationManager")
	if not userId or not conversations then
		return self:_fail(Code.InvalidPlayer, "Joueur invalide ou conversations indisponibles.")
	end
	return conversations:Get(userId, conversationId)
end

function Core:ResumeRequest(requestId, player)
	local request, err = self:_authorize(requestId, player)
	if not request then
		return nil, err
	end
	if request.state ~= RS.Failed and request.state ~= RS.NeedsReview then
		return self:_fail(
			Code.ResumeUnsafe,
			"Seule une demande Failed ou NeedsReview peut être reprise.",
			{ state = request.state }
		)
	end
	local count = request.data.resumeCount or 0
	if count >= 2 then
		return self:_fail(Code.ResumeUnsafe, "Nombre maximal de reprises atteint.")
	end
	request.data.resumeCount = count + 1
	local ok, terr = self:_mod("StateManager"):Transition(request, RS.Running, "resume")
	if not ok then
		return nil, terr
	end
	self:_emit(request)
	self:_run(request)
	return publicRequest(request)
end

-- ---------------------------------------------------------------------------------------------
-- Étapes du pipeline (câblage vers les moteurs)
-- ---------------------------------------------------------------------------------------------

function Core:_installHandlers()
	local pipeline = self:_mod("PipelineManager")
	local errors = self._errors
	local Completed, NeedsReview, Failed = SS.Completed, SS.NeedsReview, SS.Failed

	local function isTable(r)
		return type(r) == "table"
	end

	pipeline:SetHandler("analyze", function(request)
		local registry = self:_mod("MechanicRegistry")
		local analysis, err = self:_mod("PromptEngine"):Analyze(request.prompt, registry:GetKeywordCatalog())
		if not analysis then
			return Failed, nil, err
		end
		request.data.analysis = analysis
		local ids = {}
		for _, m in ipairs(analysis.mechanics) do
			table.insert(ids, m.id)
		end
		return Completed,
			{
				method = analysis.method,
				language = analysis.language,
				genre = analysis.genre,
				mechanics = ids,
				complexity = analysis.complexity,
				unknownFeatures = analysis.unknownFeatures,
			}
	end, function(r)
		return isTable(r) and type(r.language) == "string" and isTable(r.mechanics)
	end)

	pipeline:SetHandler("plan", function(request)
		local plan, err = self:_mod("PlanningEngine"):CreatePlan(request.data.analysis, request.mode)
		if not plan then
			return Failed, nil, err
		end
		request.data.plan = plan
		return Completed,
			{ steps = #plan.steps, mechanics = plan.mechanics, complexity = plan.complexity, notes = plan.notes }
	end, function(r)
		return isTable(r) and r.steps > 0
	end)

	pipeline:SetHandler("profile", function(request)
		local profiles = self:_mod("AIProfileManager")
		local id, score = profiles:SelectForAnalysis(request.data.analysis)
		if not id then
			return Failed, nil, score
		end
		request.data.profileId = id
		local simulated = true
		if type(profiles.IsSimulated) == "function" then
			simulated = profiles:IsSimulated(id)
		end
		request.data.profileSimulated = simulated
		return Completed, { profileId = id, simulated = simulated }
	end, function(r)
		return isTable(r) and type(r.profileId) == "string"
	end)

	pipeline:SetHandler("mechanics", function(request)
		local registry = self:_mod("MechanicRegistry")
		local plan = request.data.plan
		local notBuilt = {}
		for _, id in ipairs(plan.mechanics) do
			local def = registry:Get(id)
			if not def or def.status ~= Constants.MechanicStatus.Implemented then
				table.insert(notBuilt, id)
			end
		end
		local proposals = {}
		local innovation = self:_mod("InnovationEngine")
		local unknown = request.data.analysis.unknownFeatures
		if #unknown > 0 and innovation then
			proposals = innovation:Propose(unknown, plan.mechanics)
		end
		request.data.proposals = proposals
		request.data.notBuiltIds = notBuilt
		local summary = {
			found = #plan.mechanics,
			notImplemented = notBuilt,
			experimentalProposals = #proposals,
			unknownFeatures = #unknown,
		}
		if #notBuilt > 0 or #unknown > 0 then
			return NeedsReview, summary
		end
		return Completed, summary
	end, isTable)

	pipeline:SetHandler("dependencies", function(request)
		local registry = self:_mod("MechanicRegistry")
		local plan = request.data.plan
		local resolved = registry:ResolveDependencies(plan.mechanics)
		if #resolved.missing > 0 then
			local m = resolved.missing[1]
			return Failed,
				nil,
				errors:Create(
					Code.DependencyMissing,
					("%s dépend de %s (absent)"):format(m.node, m.requires),
					"Core",
					m,
					"dependencies"
				)
		end
		if resolved.cycle then
			return Failed,
				nil,
				errors:Create(
					Code.DependencyCycle,
					"Cycle : " .. table.concat(resolved.cycle, " -> "),
					"Core",
					nil,
					"dependencies"
				)
		end
		-- le plan doit déjà contenir la fermeture transitive de ses dépendances
		local inPlan = {}
		for _, id in ipairs(plan.mechanics) do
			inPlan[id] = true
		end
		for _, id in ipairs(resolved.order) do
			if not inPlan[id] then
				return Failed,
					nil,
					errors:Create(
						Code.DependencyMissing,
						"Dépendance absente du plan : " .. id,
						"Core",
						nil,
						"dependencies"
					)
			end
		end
		return Completed, { order = resolved.order }
	end, isTable)

	pipeline:SetHandler("structure", function(request)
		-- décor verrouillé (pas acheté en Boutique) : remplacé par le décor de repli, et signalé
		local plan = request.data.plan
		local profile = nil
		if self._profileSource then
			local ok, found = pcall(self._profileSource, request.userId)
			profile = ok and found or nil
		end
		if self._profileSource and plan.theme then
			local theme, locked = ThemeGate.resolve(plan.theme, profile)
			if locked then
				plan.theme = theme
				request.data.lockedTheme = locked
				local recipe = plan.recipe and Recipes.Get(plan.recipe)
				if recipe then -- le nom cite le décor posé, pas celui demandé
					plan.title = Recipes.Title(recipe, theme, request.data.analysis.seedText)
				end
			end
		end
		-- modèle IA équipé (stand AI Tools) : enrichit le plan avant la construction
		local model = Catalog.modelOf(profile)
		ModelBoost.enrich(plan, request.data.analysis, model, self:_mod("MechanicRegistry"))
		local builder = self:_mod("GameBuilder")
		local structure, err = builder:CreateStructure(request.data.plan, request.id, request.data.plan.paramOverrides)
		if not structure then
			return Failed, nil, err
		end
		structure.userId = request.userId
		structure.modelTier = model.tier -- gardé avec le jeu : même décor à chaque reconstruction
		-- hub : le jeu est construit dans la base du créateur, à une taille qui tient dans la base
		local hub = self:_mod("HubManager")
		if hub then
			local origin, why = hub:GetPlotOrigin(request.userId)
			if not origin then
				return Failed, nil, errors:Create(Code.BuildFailed, tostring(why), "Core", nil, "structure")
			end
			structure.origin = origin
			for _, m in ipairs(structure.mechanics) do
				if m.id == "Exploration" and m.params.mapSize > self._config.HubMaxMapSize then
					m.params.mapSize = self._config.HubMaxMapSize
				end
			end
		end
		request.data.structure = structure
		local buildable = 0
		for _, m in ipairs(structure.mechanics) do
			if m.buildable then
				buildable += 1
			end
		end
		return Completed, { mechanics = #structure.mechanics, buildable = buildable }
	end, isTable)

	pipeline:SetHandler("build", function(request)
		local structure = request.data.structure
		local buildResult, err = self:_mod("GameBuilder"):Build(structure)
		if not buildResult then
			return Failed, nil, err
		end
		request.data.buildResult = buildResult
		local summary = { built = buildResult.built, skipped = buildResult.skipped }
		if #buildResult.built == 0 then
			return Failed,
				nil,
				errors:Create(Code.BuildFailed, "Aucune mécanique n'a pu être construite.", "Core", nil, "build")
		end
		if #buildResult.skipped > 0 then
			return NeedsReview, summary
		end
		return Completed, summary
	end, isTable)

	pipeline:SetHandler("tests", function(request)
		local d = request.data
		local report = self:_mod("QualityEngine"):Validate(d.structure, d.buildResult, d.plan)
		d.report = report
		if not report.executed then
			return Failed,
				nil,
				errors:Create(Code.QualityFailed, "Aucun contrôle n'a pu être exécuté.", "Core", nil, "tests")
		end
		-- l'étape est terminée quand les contrôles ont réellement tourné ; le verdict est dans le résultat
		return Completed,
			{
				executed = true,
				passed = report.passed,
				score = report.score,
				checks = #report.checks,
				failures = #report.failures,
			}
	end, function(r)
		return isTable(r) and r.executed == true
	end)

	pipeline:SetHandler("corrections", function(request)
		local d = request.data
		if d.report.passed then
			return Completed, { repaired = false, note = "aucune correction nécessaire" }
		end
		local repair = self:_mod("RepairEngine")
		if not repair then
			return NeedsReview, { repaired = false, note = "RepairEngine absent", failures = #d.report.failures }
		end
		local result = repair:Repair(d.report, d.structure, d.buildResult, d.plan)
		d.report = result.report
		local summary = {
			repaired = result.report.passed,
			attempts = #result.attempts,
			rolledBack = result.rolledBack,
			unrepaired = result.unrepaired,
		}
		return result.report.passed and Completed or NeedsReview, summary
	end, isTable)

	pipeline:SetHandler("save", function(request)
		local save = self:_mod("SaveManager")
		if not save then
			return NeedsReview, { saved = false, reason = "SaveManager absent" }
		end
		local d = request.data
		local projectData = {
			engineVersion = Constants.ENGINE_VERSION,
			prompt = request.prompt,
			mode = request.mode,
			title = d.plan.title,
			plan = d.plan,
			structure = d.structure,
			profileId = d.profileId,
			qualityPassed = d.report.passed,
			qualityScore = d.report.score,
			builtCount = d.buildResult and #d.buildResult.built or 0,
			notBuilt = d.notBuiltIds,
		}
		-- un jeu issu d'une conversation garde le même projet : chaque modification = nouvelle version
		local projectId = d.projectId or request.id
		local version, err = save:SaveProject(request.userId, projectId, projectData, d.plan.title)
		if not version then
			return NeedsReview, { saved = false, reason = err.message }, err
		end
		d.savedVersion = version
		d.projectId = projectId
		local conversations = self:_mod("ConversationManager")
		if conversations and d.conversationId then
			conversations:SetProjectId(request.userId, d.conversationId, projectId)
		end
		return Completed, { saved = true, version = version }
	end, isTable)

	pipeline:SetHandler("final", function(request)
		local d = request.data
		pcall(function()
			self:_mod("AIProfileManager")
				:RecordOutcome(d.profileId, { success = d.report.passed, qualityScore = d.report.score })
		end)
		local skipped = d.buildResult and d.buildResult.skipped or {}
		local experimental = {}
		for _, p in ipairs(d.proposals or {}) do
			table.insert(
				experimental,
				{ feature = p.feature, basedOn = p.basedOn, feasibility = p.feasibility, status = p.status }
			)
		end
		request.result = {
			title = d.plan.title,
			built = d.buildResult and d.buildResult.built or {},
			notBuilt = skipped,
			experimental = experimental,
			qualityPassed = d.report.passed,
			qualityScore = d.report.score,
			profileId = d.profileId,
			profileSimulated = d.profileSimulated ~= false,
			savedVersion = d.savedVersion,
			settings = d.plan.paramOverrides,
			theme = d.structure and d.structure.theme,
			lockedTheme = d.lockedTheme,
			aiModel = Catalog.Models[d.structure and d.structure.modelTier or 1].name,
			note = "Analyse par règles et mots-clés ; mécaniques non construites listées dans notBuilt.",
		}
		-- brouillon BloxHub : le jeu construit sur le terrain peut être publié ou remplacer un jeu publié
		local built = d.buildResult and d.buildResult.built or {}
		if request.userId and #built > 0 then
			local projectId = d.projectId or request.id
			local draft = {
				projectId = projectId,
				requestId = request.id,
				title = d.plan.title,
				recipe = d.plan.recipe,
				pitch = d.plan.pitch,
				theme = d.structure and d.structure.theme,
				prompt = request.prompt,
				pieces = piecesOf(d.structure),
				qualityScore = d.report.score,
				builtCount = #built,
				build = tostring(d.structure.seed),
				version = d.savedVersion,
				finished = false,
			}
			self:_setDraft(request.userId, draft)
			if self._finishedRequest[request.userId] == request.id then
				self:_finish(request.userId, draft)
			end
			self._finishedRequest[request.userId] = nil
			self._structureCache[request.userId] = self._structureCache[request.userId] or {}
			self._structureCache[request.userId][projectId] = d.structure
		end
		return Completed, { done = true }
	end, isTable)
end

return Core
