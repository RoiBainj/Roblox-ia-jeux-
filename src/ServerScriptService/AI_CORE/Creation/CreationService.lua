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
		:Modify(player, { order = "harder" | "easier" | "add" | "theme" } | { text })  -> (ok, phrase)   le robot
		:State(userId)                      -> { ready, busy, hasGame, latest?, draft?, step, rank? } | nil (parti)
			latest = { projectId, name, theme? }   draft = celui de BloxHubService:Snapshot
			step = NextStep.of(...)                rank = { place, total }, avec un studio et des visites
		:Ranking()                          -> studios occupés, du plus visité au moins visité (StudioRanking)
		:Refresh()                          renvoie l'état à tous, une fois par seconde au plus
		.onRanking(ordered)                 facultatif : le classement vient d'être recalculé (mur du Market)
		.push(userId, kind, data)           posé par CreationNet : "Building" { origin }, "Built" { ok, text? }
]]

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Ideas = require(Shared:WaitForChild("CreateIdeas"))
local Catalog = require(Shared:WaitForChild("CityCatalog"))
local NextStep = require(Shared:WaitForChild("NextStep"))
local Recipes = require(script.Parent.Parent.Engines.Recipes)
local StudioRanking = require(script.Parent.Parent.Economy.StudioRanking)
local ThemeGate = require(script.Parent.Parent.Economy.ThemeGate)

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
	nothingOpen = "Ouvre d'abord un de tes jeux.",
	missed = "Je n'ai pas compris. Essaie « plus dur », « décor glace » ou « ajoute des ennemis ».",
	same = "Ton jeu est déjà comme ça.",
	kept = "Je n'ai pas réussi. Ton jeu n'a pas changé.",
	noPieces = "Ce type de jeu n'a pas de pièces.",
	maxPieces = "Ton jeu a déjà le maximum de pièces.",
	locked = "Le décor %s est à débloquer dans la Boutique : j'ai mis %s.",
	lockedKept = "Le décor %s est à débloquer dans la Boutique.",
}
local MORE_PIECES = 5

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
		_later = task.delay,
		_refreshing = false,
		push = function() end,
		onRanking = nil,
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
			table.insert(s.projects, {
				projectId = p.projectId,
				name = p.name,
				updatedAt = p.updatedAt,
				finished = p.finished,
				theme = p.theme,
			})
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
		self._core:Forget(player.UserId)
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
	table.insert(s.projects, 1, {
		projectId = draft.projectId,
		name = draft.title,
		updatedAt = self._clock(),
		finished = draft.finished,
		theme = draft.theme,
	})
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
	local snapshot = self._bloxhub:Snapshot(userId) or {}
	local published = snapshot.games and #snapshot.games or 0
	local hasGame = latest ~= nil or published > 0
	return {
		ready = s.ready,
		busy = s.busy,
		hasGame = hasGame,
		latest = latest and {
			projectId = latest.projectId,
			name = self._bloxhub:PublishedName(userId, latest.projectId) or latest.name,
			theme = latest.theme,
		},
		draft = snapshot.draft,
		step = NextStep.of({
			hasGame = hasGame,
			current = snapshot.draft,
			publishedCount = published,
			visits = snapshot.totalVisits,
			level = snapshot.level,
			levelAt = snapshot.levelAt,
			nextLevelAt = snapshot.nextLevelAt,
		}),
		rank = self:_rank(userId),
	}
end

-- Visites d'un studio = celles de son directeur ; profil pas encore chargé : studio absent.
function CreationService:Ranking()
	local studios = {}
	for index = 1, self._hub:GetStudioCount() do
		local owner = self._hub:GetOwner(index)
		local profile = owner and self._bloxhub:GetProfile(owner)
		if profile then
			table.insert(
				studios,
				{ index = index, name = self._hub:GetStudioName(index), visits = profile.totalVisits or 0 }
			)
		end
	end
	return StudioRanking.order(studios)
end

function CreationService:_rank(userId)
	local mine = self._studios:RoleOf(userId)
	local ordered = mine and self:Ranking() or {}
	for _, s in ipairs(ordered) do
		if s.index == mine and s.visits > 0 then
			return { place = s.place, total = #ordered }
		end
	end
	return nil
end

function CreationService:Refresh()
	if self._refreshing then
		return
	end
	self._refreshing = true
	self._later(1, function()
		self._refreshing = false
		for userId in pairs(self._sessions) do
			self:_pushState(userId)
		end
		if self.onRanking then
			self.onRanking(self:Ranking())
		end
	end)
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

function CreationService:_built(userId, text)
	self.push(userId, "Built", { ok = true, text = text })
	self:_pushState(userId)
	return true, text
end

function CreationService:Create(player, wish)
	local prompt, reason = self:_prompt(type(wish) == "table" and wish or {})
	if not prompt then
		return false, reason
	end
	local result
	local ok, why, code, s, draft = self:_onPlot(player, wish.leave == true, TEXT.failed, function()
		local requestId
		requestId, result = self:_generate(player, prompt)
		return requestId
	end)
	if not ok then
		return false, why, code
	end
	self:_touch(s, draft)
	local locked = result.lockedTheme
	return self:_built(
		player.UserId,
		locked and TEXT.locked:format(ThemeGate.get(locked).name, ThemeGate.get(draft.theme).name) or nil
	)
end

-- Nouvelle conversation, donc nouveau projet. -> (requestId, résultat) construit, ou nil
function CreationService:_generate(player, prompt)
	local mode = Constants.Modes.CompleteGame
	local reply = self._core:Chat(player, prompt, nil, mode)
	if reply and reply.action ~= "build" and not reply.error then
		-- « merci », « aide » : une phrase, pas une idée. Un jeu quand même.
		reply = self._core:Chat(player, SURPRISE, reply.conversationId, mode)
	end
	return self:_run(player, reply and reply.requestId)
end

-- Lance une demande acceptée. -> (requestId, résultat) si le jeu est sur le terrain, sinon nil
function CreationService:_run(player, requestId)
	if not requestId then
		return nil
	end
	local ran, request = pcall(self._core.StartRequest, self._core, requestId, player)
	local draft = self._core:GetLastDraft(player.UserId)
	if ran and draft and draft.requestId == requestId then
		return requestId, request.result
	end
	if not ran then
		warn("[AI_CORE] Génération interrompue : " .. tostring(request))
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

-- ------------------------------------------------------------------------------ robot de « Modifier »

-- Ordre ou phrase -> { text (à l'assistant), done(draft) (réponse), already? } | (nil, raison)
function CreationService:_order(userId, draft, wish)
	if wish.text ~= nil then
		local text, reason = self:_prompt({ text = wish.text })
		return text and { text = text }, reason
	end
	local recipe = Recipes.Get(draft.recipe)
	-- le dernier genre cité gagne : le redire garde celui du jeu, quelle que soit la suite
	local genre = recipe and Recipes.PromptFor(recipe.id) .. ", " or ""
	if wish.order == "harder" or wish.order == "easier" then
		local hard = wish.order == "harder"
		return {
			text = genre .. (hard and "plus difficile" or "plus facile"),
			already = hard and "Ton jeu est déjà au plus dur." or "Ton jeu est déjà au plus facile.",
			done = function()
				return hard and "C'est fait : ton jeu est plus dur." or "C'est fait : ton jeu est plus facile."
			end,
		}
	elseif wish.order == "add" then
		if recipe and Recipes.Refuses(recipe, "Collectibles") then
			return nil, TEXT.noPieces
		end
		local max = self._core:MaxPieces()
		if draft.pieces >= max then
			return nil, TEXT.maxPieces
		end
		return {
			text = ("%s%d pièces à ramasser"):format(genre, math.min(draft.pieces + MORE_PIECES, max)),
			done = function(new)
				return ("C'est fait : %d pièces à ramasser."):format(new.pieces)
			end,
		}
	elseif wish.order == "theme" then
		local profile, unlocked = self._bloxhub:GetProfile(userId), {}
		for _, theme in ipairs(Catalog.Themes) do
			if ThemeGate.isUnlocked(theme.id, profile) then
				table.insert(unlocked, theme.id)
			end
		end
		local at = table.find(unlocked, draft.theme) or 0
		return {
			text = genre .. "décor " .. Recipes.ThemeWord(unlocked[at % #unlocked + 1]),
			done = function(new)
				return ("C'est fait : nouveau décor, %s."):format(ThemeGate.get(new.theme).name)
			end,
		}
	end
	return nil, TEXT.missed
end

function CreationService:Modify(player, wish)
	local userId = player.UserId
	local s = self:_session(player)
	local draft = self._core:GetLastDraft(userId)
	local index = self._hub:GetBaseIndex(userId)
	if s.busy then
		return false, TEXT.busy
	elseif not (draft and index) then
		return false, TEXT.nothingOpen
	end
	local order, reason = self:_order(userId, draft, type(wish) == "table" and wish or {})
	if not order then
		return false, reason
	end
	s.busy = true
	local ran, ok, text = pcall(self._modify, self, player, draft, order)
	s.busy = false
	if not ran then
		warn("[AI_CORE] Robot : " .. tostring(ok))
		ok, text = false, TEXT.kept
	end
	if self._sessions[userId] ~= s or self._hub:GetBaseIndex(userId) ~= index then
		self._core:ClearPlot(userId) -- parti, ou studio quitté, pendant la construction
		return false, TEXT.gone
	end
	if ok then
		self:_touch(s, self._core:GetLastDraft(userId))
	end
	self:_pushState(userId)
	return ok, text
end

function CreationService:_modify(player, draft, order)
	local reply = self._core:Retouch(player, order.text)
	if not reply then
		return false, TEXT.kept
	end
	local locked = reply.lockedTheme and TEXT.lockedKept:format(ThemeGate.get(reply.lockedTheme).name)
	if reply.unchanged then
		return false, locked or reply.refused or order.already or (reply.understood and TEXT.same or TEXT.missed)
	end
	if not self:_run(player, reply.requestId) then
		self._core:UndoRetouch(player, reply.conversationId)
		return false, self:_restore(player.UserId, draft)
	end
	if order.done then
		return true, order.done(self._core:GetLastDraft(player.UserId))
	end
	return true, "C'est fait. " .. table.concat(reply.changes, " ; ") .. "." .. (locked and (" " .. locked) or "")
end

-- La nouvelle version n'a pas tenu : l'ancienne revient si elle avait déjà quitté le terrain.
function CreationService:_restore(userId, draft)
	if self._core:HasGame(userId) then
		return TEXT.kept
	end
	local name = self._bloxhub:PublishedName(userId, draft.projectId)
	return self._core:BuildProjectOnPlot(userId, draft.projectId, name) and TEXT.kept or TEXT.notLoaded
end

return CreationService
