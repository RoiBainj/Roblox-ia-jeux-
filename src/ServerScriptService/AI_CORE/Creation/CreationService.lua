--!nonstrict
--[[
	CreationService — le parcours du créateur, en un appui : créer, continuer, ouvrir.

	Créer un jeu donne d'office un studio (le premier libre), lève le joueur de son PC, construit et
	le place au départ. Aucune question, sauf s'il fait partie du studio d'un autre (il le quitterait).
	Toutes les décisions sont prises ici ; le client n'envoie qu'une image, une phrase ou un projet.

	API :
		CreationService.new({ core, studios, hub, runtime, bloxhub, save?, pc?, random?, clock? })
		:OnJoin(player)                     lit ses projets (yields)      :OnLeave(player)
		:Create(player, { id? | text? | surprise?, leave? }) -> (ok, raison?, code?)      (yields)
			code : "member" (redemander avec leave = true) ou "full" (plus de studio libre)
		:Continue(player, leave?)           -> (ok, raison?, code?)   son jeu du terrain, sinon le plus récent
		:Open(player, projectId, leave?)    -> (ok, raison?, code?)
		:Projects(userId)                   -> { { projectId, name, updatedAt, finished } }   récent d'abord
		:State(userId)                      -> { ready, busy, hasGame, latest? } | nil (joueur parti)
		.push(userId, kind, data)           posé par CreationNet : "Building" { origin }, "Built" { ok, text? }
]]

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Ideas = require(Shared:WaitForChild("CreateIdeas"))
local Recipes = require(script.Parent.Parent.Engines.Recipes)

local MAX_IDEA = 200 -- caractères
local SURPRISE = "surprise"

local TEXT = {
	empty = "Écris ton idée en quelques mots (200 caractères au plus).",
	unknown = "Choisis une image ou écris ton idée.",
	busy = "Ton jeu se construit déjà.",
	failed = "Je n'ai pas réussi à construire ce jeu. Réessaie ou choisis une autre image.",
	gone = "Tu n'as plus de studio : ton jeu n'a pas été gardé sur le terrain.",
	noGame = "Tu n'as pas encore de jeu. Crée le premier !",
	unreadable = "Tes jeux n'ont pas pu être lus. Réessaie dans un instant, ou crée un nouveau jeu.",
	notFound = "Ce projet est introuvable.",
	notLoaded = "Ce jeu n'a pas pu être chargé. Réessaie dans un instant.",
}

local THEME_OF = {}
for _, list in ipairs({ Ideas.MAIN, Ideas.MORE }) do
	for _, idea in ipairs(list) do
		THEME_OF[idea.id] = idea.theme
	end
end

local CreationService = {}
CreationService.__index = CreationService

function CreationService.new(deps)
	assert(
		type(deps) == "table" and deps.core and deps.studios and deps.hub and deps.runtime and deps.bloxhub,
		"CreationService.new : core, studios, hub, runtime et bloxhub requis"
	)
	return setmetatable({
		_core = deps.core,
		_studios = deps.studios,
		_hub = deps.hub,
		_runtime = deps.runtime,
		_bloxhub = deps.bloxhub,
		_save = deps.save,
		_pc = deps.pc,
		_random = deps.random or Random.new(),
		_clock = deps.clock or os.time,
		_sessions = {}, -- [userId] = { player, projects, ready, unreadable, busy }
		push = function() end,
	}, CreationService)
end

-- ------------------------------------------------------------------------------ session et projets

function CreationService:_session(player)
	local s = self._sessions[player.UserId]
	if not s or s.player ~= player then
		s = { player = player, projects = {}, ready = false, unreadable = false, busy = false }
		self._sessions[player.UserId] = s
	end
	return s
end

-- Lit la liste des projets enregistrés ; ceux créés depuis l'arrivée restent devant.
function CreationService:_load(s)
	local list
	if self._save then
		local ok, result = pcall(self._save.ListProjects, self._save, s.player.UserId)
		list = ok and result or nil
	end
	s.unreadable = self._save ~= nil and list == nil
	local known = {}
	for _, p in ipairs(s.projects) do
		known[p.projectId] = true
	end
	table.sort(list or {}, function(a, b)
		if a.updatedAt ~= b.updatedAt then
			return (a.updatedAt or 0) > (b.updatedAt or 0)
		end
		return a.projectId > b.projectId
	end)
	for _, p in ipairs(list or {}) do
		if not known[p.projectId] then
			table.insert(
				s.projects,
				{ projectId = p.projectId, name = p.name, updatedAt = p.updatedAt, finished = p.finished }
			)
		end
	end
end

function CreationService:OnJoin(player)
	if typeof(player) == "Instance" and not player.Parent then
		return -- parti pendant le chargement de son profil
	end
	local s = self:_session(player)
	self:_load(s)
	s.ready = true
	self:_pushState(player.UserId)
end

function CreationService:OnLeave(player)
	local s = self._sessions[player.UserId]
	if s and s.player == player then
		self._sessions[player.UserId] = nil
	end
end

function CreationService:_find(s, projectId)
	for i, p in ipairs(s.projects) do
		if p.projectId == projectId then
			return p, i
		end
	end
	return nil
end

-- Le jeu du terrain vient d'être créé ou modifié : il passe en tête de « Mes projets ».
function CreationService:_touch(s, draft)
	local _, at = self:_find(s, draft.projectId)
	if at then
		table.remove(s.projects, at)
	end
	table.insert(
		s.projects,
		1,
		{ projectId = draft.projectId, name = draft.title, updatedAt = self._clock(), finished = draft.finished }
	)
end

function CreationService:Projects(userId)
	local s = self._sessions[userId]
	if not s then
		return {}
	end
	if s.ready and s.unreadable then
		self:_load(s)
	end
	local draft = self._core:GetLastDraft(userId)
	local out = {}
	for _, p in ipairs(s.projects) do
		p = table.clone(p)
		if draft and draft.projectId == p.projectId then
			p.finished = draft.finished
		end
		table.insert(out, p)
	end
	return out
end

function CreationService:State(userId)
	local s = self._sessions[userId]
	if not s then
		return nil
	end
	local latest = s.projects[1]
	return {
		ready = s.ready,
		busy = s.busy,
		hasGame = latest ~= nil,
		latest = latest and { projectId = latest.projectId, name = latest.name },
	}
end

function CreationService:_pushState(userId)
	local state = self:State(userId)
	if state then
		self.push(userId, "State", state)
	end
end

-- ------------------------------------------------------------------------------ construire

-- L'image ou la phrase -> le message envoyé à l'assistant | (nil, raison)
function CreationService:_prompt(wish)
	if wish.surprise == true then
		return SURPRISE
	end
	if wish.id ~= nil then
		if type(wish.id) ~= "string" or not Recipes.Get(wish.id) then
			return nil, TEXT.unknown
		end
		return Recipes.PromptFor(wish.id, self._random, THEME_OF[wish.id])
	end
	if wish.text ~= nil then
		local text = type(wish.text) == "string" and wish.text:gsub("[%c%s]+", " "):match("^ ?(.-) ?$") or ""
		local length = utf8.len(text)
		if not length or length == 0 or length > MAX_IDEA then
			return nil, TEXT.empty
		end
		return text
	end
	return nil, TEXT.unknown
end

-- Prépare le terrain, laisse `build` construire, puis place le joueur au départ.
-- build() -> requestId construit, ou nil
function CreationService:_onPlot(player, leave, failText, build)
	local userId = player.UserId
	local s = self:_session(player)
	if s.busy then
		return false, TEXT.busy
	end
	local index, why, code = self._studios:ClaimFree(player, leave)
	if not index then
		return false, why, code
	end
	s.busy = true
	if self._pc then
		self._pc:StandForGame(player) -- lancé depuis le PC : libère le siège, garde « Retour au PC »
	end
	self._core:LeaveGame(player) -- quitte le jeu où il était, devant son studio
	local origin = self._hub:GetPlotOrigin(userId)
	if typeof(player) == "Instance" then
		task.spawn(pcall, player.RequestStreamAroundAsync, player, Vector3.new(origin.x, 10, origin.z), 3)
	end
	self.push(userId, "Building", { origin = origin })

	local ran, requestId = pcall(build)
	if not ran then
		warn("[AI_CORE] Création : " .. tostring(requestId))
	end
	s.busy = false
	if self._sessions[userId] ~= s or self._hub:GetBaseIndex(userId) ~= index then
		-- parti (ou studio quitté) pendant la construction : le terrain est peut-être déjà à un autre
		self._core:ClearPlot(userId)
		if self._sessions[userId] == s then
			self.push(userId, "Built", { ok = false, text = TEXT.gone })
		end
		return false, TEXT.gone
	end
	local draft = self._core:GetLastDraft(userId)
	if not (ran and requestId and draft and draft.requestId == requestId) then
		self.push(userId, "Built", { ok = false, text = failText })
		self:_pushState(userId)
		return false, failText
	end
	-- au départ maintenant : la carte du but commence quand le jeu est vraiment prêt
	self._core:JoinGame(player, userId)
	return true, nil, nil, s, draft
end

function CreationService:_built(userId)
	self.push(userId, "Built", { ok = true })
	self:_pushState(userId)
	return true
end

function CreationService:Create(player, wish)
	local prompt, reason = self:_prompt(type(wish) == "table" and wish or {})
	if not prompt then
		return false, reason
	end
	local ok, why, code, s, draft = self:_onPlot(player, wish.leave == true, TEXT.failed, function()
		return self:_generate(player, prompt)
	end)
	if not ok then
		return false, why, code
	end
	self:_touch(s, draft)
	return self:_built(player.UserId)
end

-- Nouvelle conversation, donc nouveau projet. -> requestId construit, ou nil
function CreationService:_generate(player, prompt)
	local mode = Constants.Modes.CompleteGame
	local reply = self._core:Chat(player, prompt, nil, mode)
	if reply and reply.action ~= "build" and not reply.error then
		-- « merci », « aide » : une phrase, pas une idée. Un jeu quand même.
		reply = self._core:Chat(player, SURPRISE, reply.conversationId, mode)
	end
	local requestId = reply and reply.requestId
	if not requestId then
		return nil
	end
	local ran, err = pcall(self._core.StartRequest, self._core, requestId, player)
	local draft = self._core:GetLastDraft(player.UserId)
	if ran and draft and draft.requestId == requestId then
		return requestId
	end
	if not ran then
		warn("[AI_CORE] Génération interrompue : " .. tostring(err))
	end
	self._core:CancelRequest(requestId, player) -- sans effet si elle est déjà terminée
	self._core:CleanupGame(requestId)
	return nil
end

function CreationService:Open(player, projectId, leave)
	local s = self:_session(player)
	local project = type(projectId) == "string" and self:_find(s, projectId)
	if not project then
		return false, TEXT.notFound
	end
	local userId = player.UserId
	local ok, why, code = self:_onPlot(player, leave == true, TEXT.notLoaded, function()
		local name = self._bloxhub:PublishedName(userId, projectId)
		local built = self._core:BuildProjectOnPlot(userId, projectId, name)
		return built and self._core:GetLastDraft(userId).requestId or nil
	end)
	if not ok then
		return false, why, code
	end
	return self:_built(userId)
end

function CreationService:Continue(player, leave)
	local s = self:_session(player)
	local userId = player.UserId
	if s.busy then
		return false, TEXT.busy
	end
	local onPlot = self._core:GetPlotProjectId(userId)
	if onPlot then
		if self._pc then
			self._pc:StandForGame(player)
		end
		if self._core:JoinGame(player, userId) then
			return self:_built(userId)
		end
	end
	local latest = self:Projects(userId)[1]
	if not latest then
		return false, s.unreadable and TEXT.unreadable or TEXT.noGame
	end
	return self:Open(player, onPlot or latest.projectId, leave)
end

return CreationService
