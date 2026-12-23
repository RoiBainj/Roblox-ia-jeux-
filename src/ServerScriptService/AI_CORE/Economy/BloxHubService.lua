--!nonstrict
--[[
	BloxHubService — la plateforme BloxHub côté serveur : publier ses jeux, les mettre à jour,
	choisir celui qui est sur le terrain, simuler les visites et gagner des DevBux.

	BloxHubService.new({ profiles, core, studios, filter?, clock?, rng?, spawn?, pcTierOf?, bonusOf?, strict? })
		strict : refuse de publier si le profil n'a pas pu être lu (jeu en ligne)
		profiles : PlayerProfile ; core : GetLastDraft / GetPlotProjectId / BuildProjectOnPlot ;
		studios : RoleOf ; filter(text, userId) -> texte filtré | nil (TextService par défaut)

		:OnJoin(player)                 charge le profil, rattrapage hors ligne (480 min au plus)
		:OnLeave(player)                lastSeen = maintenant, sauvegarde, oubli du profil
		:SaveAll()                      sauvegarde de tous les profils (fermeture du serveur)
		:Publish(player, page)          -> (true, gameId) | (false, raison)   le brouillon devient un jeu
		:Update(player, gameId)         -> (true) | (false, raison)  le jeu prend le brouillon, garde ses stats
		:SetOnPlot(player, gameId)      -> (true) | (false, raison)  directeur : reconstruit ce jeu sur le terrain
		:RecordRealVisit(ownerUserId, visitor)   vraie visite (dalle « Jouer »), 1 par visiteur / 10 min
		:TickAll(minutes)               visites simulées de chaque jeu des joueurs connectés
		:Snapshot(userId)               -> { devbux, level, totalVisits, games = {...} } (pour le client)
		:Spend(userId, amount)          -> boolean (refus si solde insuffisant ; jamais négatif)
		:NoveltyOf(userId, gameId)      -> number (facteur de nouveauté actuel)
		.changed(userId)                facultatif : appelé quand le solde ou les stats changent
		                                (EconomyNet renvoie alors l'état au joueur)
		.published(player)              facultatif : après Publish ou Update (store de jeux)
		:PlotGame(userId)               -> { name, theme?, visits? } du jeu posé sur son terrain, ou nil
		:PublishedOnPlot(userId)        -> id du jeu publié actuellement sur son terrain, ou nil
		:PublishedName(userId, projectId) -> nom donné à ce projet en le publiant, ou nil
		:SettleStoreVisits(userId, visites)  paie les visites du store pas encore payées

	Toutes les décisions sont prises ici, à partir des formules de BloxHubRules. Données rangées par
	joueur (PlayerProfile), jamais par studio.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")

local Rules = require(ReplicatedStorage:WaitForChild("AI_CORE_Shared"):WaitForChild("BloxHubRules"))
local Catalog = require(ReplicatedStorage:WaitForChild("AI_CORE_Shared"):WaitForChild("CityCatalog"))
local AIPets = require(ReplicatedStorage:WaitForChild("AI_CORE_Shared"):WaitForChild("AIPets"))

local REAL_VISIT_COOLDOWN = 600 -- une vraie visite par visiteur et par jeu toutes les 10 min
local UPDATE_RECHARGE = 0.5 -- « Mettre à jour » recharge la nouveauté de 0,5 (au plus son maximum)

local BloxHubService = {}
BloxHubService.__index = BloxHubService

local function defaultFilter(text, userId)
	local ok, result = pcall(function()
		return TextService:FilterStringAsync(text, userId):GetNonChatStringForBroadcastAsync()
	end)
	return ok and result or nil
end

function BloxHubService.new(deps)
	assert(type(deps) == "table" and deps.profiles and deps.core, "BloxHubService.new : profiles et core requis")
	return setmetatable({
		_profiles = deps.profiles,
		_core = deps.core,
		_studios = deps.studios,
		_filter = deps.filter or defaultFilter,
		_clock = deps.clock or os.time,
		_rng = deps.rng or Random.new(),
		_spawn = deps.spawn or task.spawn,
		_pcTierOf = deps.pcTierOf or function()
			return 1
		end, -- userId -> PC du studio du joueur (1 à 5)
		_bonusOf = deps.bonusOf or function()
			return 0
		end, -- userId -> bonus de visites des composants du studio
		_strict = deps.strict == true,
		_loaded = {}, -- userId -> profile
		_joining = {}, -- userId -> player dont le profil se charge
		_players = {}, -- userId -> player
		_lastVisit = {}, -- "owner:visitor" -> moment de la dernière vraie visite comptée
		_counter = 0,
	}, BloxHubService)
end

-- ------------------------------------------------------------------ outils

-- profil chargé d'un joueur connecté (ou nil) : achats, solde... (Core : décors débloqués)
function BloxHubService:GetProfile(userId)
	return self._loaded[userId]
end

-- après une modification externe du profil (achat en Boutique) : attributs, état, sauvegarde
function BloxHubService:Commit(userId)
	self:_refreshAttributes(userId)
	self:_saveLater(userId)
end

function BloxHubService:_profile(userId)
	return self._loaded[userId]
end

local function findGame(profile, gameId)
	for _, g in ipairs(profile and profile.games or {}) do
		if g.id == gameId then
			return g
		end
	end
	return nil
end

-- le jeu publié de ce projet (le plus récent : d'anciens profils en ont plusieurs), ou nil
local function publishedAs(profile, projectId)
	local found
	for _, g in ipairs(projectId and profile and profile.games or {}) do
		if g.projectId == projectId and (not found or g.publishedAt > found.publishedAt) then
			found = g
		end
	end
	return found
end

function BloxHubService:_refreshAttributes(userId)
	local player, profile = self._players[userId], self._loaded[userId]
	if player and profile then
		player:SetAttribute("AIC_DevBux", profile.devbux)
		player:SetAttribute("AIC_TotalVisits", profile.totalVisits)
		player:SetAttribute("AIC_StudioLevel", Rules.levelFor(profile.totalVisits))
		player:SetAttribute(AIPets.ATTRIBUTE, Catalog.modelOf(profile).id) -- compagnon affiché par les clients
	end
	if self.changed then
		self.changed(userId)
	end
end

function BloxHubService:_saveLater(userId)
	local profile = self._loaded[userId]
	if profile then
		profile.dirty = true
		self._spawn(function()
			self._profiles:Save(userId, profile)
		end)
	end
end

-- applique `minutes` de simulation à tous les jeux d'un profil ; retourne les DevBux gagnés
function BloxHubService:_simulate(profile, minutes, now, userId)
	local earned = 0
	local tier = userId and self._pcTierOf(userId) or 1
	local bonus = userId and self._bonusOf(userId) or 0
	for _, g in ipairs(profile.games) do
		local r = Rules.tick(g, minutes, now, self._rng, tier, bonus)
		g.stats.visits += r.visits
		g.stats.likes += r.likes
		g.stats.devbux += r.devbux
		profile.totalVisits += r.visits
		earned += r.devbux
	end
	profile.devbux += earned
	return earned
end

-- texte de page : type et longueur vérifiés, puis filtrage (nil si le filtre échoue)
function BloxHubService:_cleanText(text, userId, minLen, maxLen, field)
	if text == nil or text == "" then
		if minLen > 0 then
			return nil, ("Le %s est obligatoire."):format(field)
		end
		return ""
	end
	if type(text) ~= "string" then
		return nil, ("Le %s est invalide."):format(field)
	end
	text = text:match("^%s*(.-)%s*$")
	local len = utf8.len(text)
	if not len then
		return nil, ("Le %s est invalide."):format(field)
	end
	if len < minLen or len > maxLen then
		return nil, ("Le %s doit faire de %d à %d caractères."):format(field, minLen, maxLen)
	end
	if len == 0 then
		return ""
	end
	local filtered = self._filter(text, userId)
	if type(filtered) ~= "string" then
		return nil, "Le filtre de texte ne répond pas : réessaie dans un instant."
	end
	return filtered
end

-- ------------------------------------------------------------------ arrivée / départ

function BloxHubService:OnJoin(player)
	local userId = player.UserId
	self._joining[userId] = player
	local profile = self._profiles:Load(userId)
	if self._joining[userId] ~= player then
		return nil -- parti pendant la lecture
	end
	self._joining[userId] = nil
	local now = self._clock()
	local _, extraHours = Catalog.componentBonus(profile.purchases) -- serveur de studio
	local away = math.min((now - (tonumber(profile.lastSeen) or now)) / 60, Rules.MAX_CATCHUP_MIN + extraHours * 60)
	if away >= 1 and #profile.games > 0 then
		self:_simulate(profile, away, now, userId)
		profile.dirty = true
	end
	profile.lastSeen = now
	self._loaded[userId] = profile
	self._players[userId] = player
	self:_refreshAttributes(userId)
	return profile
end

function BloxHubService:OnLeave(player)
	local userId = player.UserId
	local profile = self._loaded[userId]
	if profile then
		profile.lastSeen = self._clock()
		self._profiles:Save(userId, profile)
	end
	self._loaded[userId] = nil
	self._players[userId] = nil
	self._joining[userId] = nil
	for k in pairs(self._lastVisit) do
		if k:match("^%d+:(%d+)$") == tostring(userId) then
			self._lastVisit[k] = nil
		end
	end
end

function BloxHubService:SaveAll()
	local now = self._clock()
	for userId, profile in pairs(self._loaded) do
		profile.lastSeen = now
		self._profiles:Save(userId, profile)
	end
end

-- ------------------------------------------------------------------ publier / mettre à jour

-- jeu posé sur le terrain, seulement si son créateur l'a terminé -> brouillon | (nil, raison)
function BloxHubService:_finishedDraft(userId)
	local profile = self:_profile(userId)
	if self._strict and profile and profile.volatile then
		return nil, "Tes données n'ont pas pu être lues : reviens plus tard."
	end
	local draft = self._core:GetLastDraft(userId)
	if not draft then
		return nil, "Crée d'abord un jeu."
	end
	if not draft.finished then
		return nil, "Finis ton jeu pour le publier."
	end
	return draft
end

-- livre la version du brouillon à un jeu déjà publié
function BloxHubService:_deliver(player, profile, game, draft)
	-- la nouveauté se recharge un peu, seulement pour une vraie nouvelle version : on rajeunit la
	-- date de publication pour que la décroissance remonte de UPDATE_RECHARGE (sans dépasser 2)
	if game.projectId ~= draft.projectId or game.build ~= draft.build then
		local now = self._clock()
		local tau = Rules.NOVELTY_HALF_LIFE_MIN
		local age = math.max(0, (now - game.publishedAt) / 60)
		local decay = math.min(2, 2 * math.exp(-age / tau) + UPDATE_RECHARGE)
		game.publishedAt = now - (-tau * math.log(decay / 2)) * 60
	end
	game.projectId = draft.projectId
	game.title = draft.title
	game.qualityScore = draft.qualityScore
	game.builtCount = draft.builtCount
	game.theme = draft.theme
	game.build = draft.build
	game.version = draft.version
	if self._core:GetPlotProjectId(player.UserId) == draft.projectId then
		profile.onPlotGameId = game.id
	end
	self:_announce(player)
end

-- publié ou mis à jour : sauvegarde, prévient, et renvoie l'état (l'étape suivante en dépend)
function BloxHubService:_announce(player)
	self:_saveLater(player.UserId)
	if self.published then
		self.published(player)
	end
	if self.changed then
		self.changed(player.UserId)
	end
end

-- Publie le jeu du terrain. Déjà publié : la même fiche est mise à jour (jamais de doublon).
function BloxHubService:Publish(player, page)
	local userId = player.UserId
	local profile = self:_profile(userId)
	if not profile then
		return false, "Profil pas encore chargé : réessaie dans un instant."
	end
	if type(page) ~= "table" then
		return false, "Page invalide."
	end
	local draft, why = self:_finishedDraft(userId)
	if not draft then
		return false, why
	end
	if not Rules.isIcon(page.icon) then
		return false, "Choisis une icône dans la liste."
	end
	local name, whyName = self:_cleanText(page.name, userId, Rules.NAME_MIN, Rules.NAME_MAX, "nom")
	if not name then
		return false, whyName
	end
	local description, whyDesc = self:_cleanText(page.description, userId, 0, Rules.DESCRIPTION_MAX, "description")
	if not description then
		return false, whyDesc
	end
	-- le filtre a pu rendre la main : un autre appui a peut-être publié, ou le jeu a changé.
	-- À partir d'ici, rien n'attend.
	draft, why = self:_finishedDraft(userId)
	if not draft then
		return false, why
	end
	if page.projectId ~= nil and page.projectId ~= draft.projectId then
		return false, "Ce n'est plus ce jeu sur ton terrain. Réessaie."
	end
	local known = publishedAs(profile, draft.projectId)
	if known then
		known.page = { name = name, icon = page.icon, description = description }
		self:_deliver(player, profile, known, draft)
		return true, known.id
	end
	if #profile.games >= Rules.MAX_GAMES then
		return false, ("Tu as déjà %d jeux publiés : mets-en un à jour."):format(Rules.MAX_GAMES)
	end
	local now = self._clock()
	self._counter += 1
	local game = {
		id = ("g%x%x"):format(now, self._counter),
		projectId = draft.projectId,
		title = draft.title,
		page = { name = name, icon = page.icon, description = description },
		qualityScore = draft.qualityScore,
		builtCount = draft.builtCount,
		theme = draft.theme,
		build = draft.build,
		version = draft.version,
		publishedAt = now,
		boost = 0,
		stats = { visits = 0, likes = 0, devbux = 0, realVisits = 0 },
		carry = {},
	}
	table.insert(profile.games, game)
	if self._core:GetPlotProjectId(userId) == draft.projectId then
		profile.onPlotGameId = game.id
	end
	self:_announce(player)
	return true, game.id
end

function BloxHubService:Update(player, gameId)
	local userId = player.UserId
	local profile = self:_profile(userId)
	local game = findGame(profile, gameId)
	if not game then
		return false, "Jeu introuvable."
	end
	local draft, why = self:_finishedDraft(userId)
	if not draft then
		return false, why
	end
	self:_deliver(player, profile, game, draft)
	return true
end

function BloxHubService:SetOnPlot(player, gameId)
	local userId = player.UserId
	local _, role = self._studios:RoleOf(userId)
	if role ~= "owner" then
		return false, "Seul le directeur du studio choisit le jeu du terrain."
	end
	local profile = self:_profile(userId)
	local game = findGame(profile, gameId)
	if not game then
		return false, "Jeu introuvable."
	end
	local ok, err = self._core:BuildProjectOnPlot(userId, game.projectId, game.page.name)
	if not ok then
		return false, type(err) == "table" and tostring(err.message) or tostring(err or "Reconstruction impossible.")
	end
	profile.onPlotGameId = game.id
	self:_saveLater(userId)
	if self.changed then
		self.changed(userId)
	end
	return true
end

-- ------------------------------------------------------------------ gains

function BloxHubService:RecordRealVisit(ownerUserId, visitor)
	if type(visitor) ~= "table" and typeof(visitor) ~= "Instance" then
		return false
	end
	if visitor.UserId == ownerUserId then
		return false -- jouer à son propre jeu ne rapporte rien
	end
	local profile = self:_profile(ownerUserId)
	if not profile then
		return false -- propriétaire hors ligne : son jeu n'est plus sur le terrain
	end
	local game = publishedAs(profile, self._core:GetPlotProjectId(ownerUserId))
	if not game then
		return false -- brouillon pas encore publié
	end
	local key = ("%d:%d"):format(ownerUserId, visitor.UserId)
	local now = self._clock()
	if self._lastVisit[key] and now - self._lastVisit[key] < REAL_VISIT_COOLDOWN then
		return false
	end
	self._lastVisit[key] = now
	game.stats.realVisits += 1
	game.stats.visits += 1
	game.stats.devbux += Rules.REAL_VISIT_DEVBUX
	profile.totalVisits += 1
	profile.devbux += Rules.REAL_VISIT_DEVBUX
	profile.onPlotGameId = game.id
	profile.dirty = true
	self:_refreshAttributes(ownerUserId)
	return true
end

-- nom choisi à la publication de ce projet, ou nil
function BloxHubService:PublishedName(userId, projectId)
	local found = publishedAs(self._loaded[userId], projectId)
	return found and found.page.name or nil
end

-- visits : seulement s'il est publié (un brouillon n'en a pas)
function BloxHubService:PlotGame(userId)
	local projectId = self._core:GetPlotProjectId(userId)
	if not projectId then
		return nil
	end
	local published = publishedAs(self._loaded[userId], projectId)
	if published then
		return {
			name = published.page.name or published.title,
			theme = published.theme,
			visits = published.stats.visits,
		}
	end
	local draft = self._core:GetLastDraft(userId)
	if draft and draft.projectId == projectId then
		return { name = draft.title, theme = draft.theme }
	end
	return nil
end

function BloxHubService:PublishedOnPlot(userId)
	local found = publishedAs(self._loaded[userId], self._core:GetPlotProjectId(userId))
	return found and found.id or nil
end

-- visites : { [id du jeu] = total dans le store }. Marche aussi pour les visites reçues hors ligne
-- ou sur un autre serveur : g.storePaid garde ce qui a déjà été payé.
function BloxHubService:SettleStoreVisits(userId, visits)
	local profile = self:_profile(userId)
	if not profile then
		return 0
	end
	local count = 0
	for _, g in ipairs(profile.games) do
		local due = (visits[g.id] or 0) - (g.storePaid or 0)
		if due > 0 then
			g.storePaid = visits[g.id]
			g.stats.realVisits += due
			g.stats.visits += due
			g.stats.devbux += due * Rules.REAL_VISIT_DEVBUX
			count += due
		end
	end
	if count > 0 then
		profile.totalVisits += count
		profile.devbux += count * Rules.REAL_VISIT_DEVBUX
		profile.dirty = true
		self:_refreshAttributes(userId)
	end
	return count
end

function BloxHubService:TickAll(minutes)
	local now = self._clock()
	for userId, profile in pairs(self._loaded) do
		if #profile.games > 0 then
			self:_simulate(profile, minutes, now, userId)
			profile.dirty = true
			self:_refreshAttributes(userId)
		end
	end
end

function BloxHubService:Spend(userId, amount)
	local profile = self:_profile(userId)
	if not profile or type(amount) ~= "number" or amount < 0 or amount % 1 ~= 0 then
		return false
	end
	-- vérification et retrait sans rendre la main (aucun yield) : deux achats ne peuvent pas
	-- passer tous les deux avec un solde juste suffisant
	if profile.devbux < amount then
		return false
	end
	profile.devbux -= amount
	profile.dirty = true
	self:_refreshAttributes(userId)
	return true
end

-- ------------------------------------------------------------------ lecture

function BloxHubService:NoveltyOf(userId, gameId)
	local game = findGame(self:_profile(userId), gameId)
	if not game then
		return nil
	end
	return Rules.noveltyFactor((self._clock() - game.publishedAt) / 60, game.boost)
end

function BloxHubService:Snapshot(userId)
	local profile = self:_profile(userId)
	if not profile then
		return nil
	end
	local now = self._clock()
	local games = {}
	for _, g in ipairs(profile.games) do
		local score = math.clamp(tonumber(g.qualityScore) or 0, 0, 1)
		table.insert(games, {
			id = g.id,
			title = g.title,
			theme = g.theme,
			qualityScore = score,
			returnRate = 0.1 + 0.4 * score,
			page = table.clone(g.page),
			stats = table.clone(g.stats),
			onlineNow = Rules.onlineNow(g, now, self._pcTierOf(userId), self._bonusOf(userId)),
			ad = g.ad and table.clone(g.ad) or nil,
			onPlot = g.id == profile.onPlotGameId,
		})
	end
	local level = Rules.levelFor(profile.totalVisits)
	local draft = self._core:GetLastDraft(userId)
	local onSale = draft and publishedAs(profile, draft.projectId)
	local role
	if self._studios then
		local _, r = self._studios:RoleOf(userId)
		role = r
	end
	return {
		devbux = profile.devbux,
		level = level,
		levelAt = Rules.LEVELS[level],
		nextLevelAt = Rules.LEVELS[level + 1], -- nil au niveau maximal
		totalVisits = profile.totalVisits,
		games = games,
		-- le jeu du terrain ; published : cette version exacte est en ligne ; page prête à publier
		draft = draft and {
			title = draft.title,
			projectId = draft.projectId,
			finished = draft.finished == true,
			published = onSale ~= nil and onSale.build == draft.build,
			gameId = onSale and onSale.id or nil,
			page = onSale and Rules.updatedPage(onSale, draft) or Rules.defaultPage(draft),
		} or nil,
		isOwner = role == "owner",
		role = role, -- "owner", "member" ou nil (sans studio)
		saved = not profile.dirty,
	}
end

return BloxHubService
