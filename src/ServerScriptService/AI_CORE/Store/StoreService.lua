--!nonstrict
--[[
	StoreService — catalogue commun à tous les serveurs : jeux publiés, visites réelles, votes,
	avis et abonnements.

	StoreService.new({ core, dataStoreService?, storeName?, filter?, clock?, wait?, spawn?, strict?, playing? })
		core : GetProjectStructure(userId, projectId, version?) ; playing(gameKey) -> joueurs en jeu sur ce serveur
		strict : refuse les votes d'un joueur dont les données n'ont pas pu être lues (jeu en ligne)

		:Refresh()                       envoie les changements en attente puis relit le catalogue
		:OnJoin(player) / :OnLeave(player) / :SaveAll()
		:SyncGames(player, games)        ajoute / met à jour les jeux publiés d'un joueur
		:GetEntry(key) ; :GetStructure(key) ; :VisitsOf(userId) -> { [id local] = visites }
		:RecordPlay(player, key)         a joué ; compte une visite (1 par joueur et par jeu / 10 min)
		:MarkPlayed(player, key)         a joué, sans compter de visite
		:Home(player) :Search(player, texte, décor) :Game(player, key) :Creator(player, userId)
		:Following(player)
		:Vote(player, key, -1|0|1) :Review(player, key, texte) :Report(player, key, auteur)
		:Follow(player, userId, on)
		.visited(ownerUserId)            facultatif : après une visite comptée

	Clés DataStore : cat_1..4 (catalogue), game_<jeu> (structure), rev_<jeu> (avis), User_<userId>.
	Les compteurs ne sont jamais écrasés : chaque serveur envoie ses différences (UpdateAsync).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")

local Rules = require(ReplicatedStorage:WaitForChild("AI_CORE_Shared"):WaitForChild("StoreRules"))

local SHARDS = 4
local MAX_PER_SHARD = 4000 -- environ 2 Mo par clé (limite : 4 Mo) ; au-delà, les moins visités sortent
local VISIT_COOLDOWN = 600
local REVIEW_COOLDOWN = 60 -- recommandation Roblox pour les textes de joueurs
local MAX_PLAYED = 200 -- jeux retenus par joueur (vote et « Reprendre »)

local StoreService = {}
StoreService.__index = StoreService

local function defaultFilter(text, userId)
	local ok, result = pcall(function()
		return TextService:FilterStringAsync(text, userId):GetNonChatStringForBroadcastAsync()
	end)
	return ok and result or nil
end

local function emptyPending()
	return { meta = {}, stats = {}, creators = {} }
end

function StoreService.new(deps)
	assert(type(deps) == "table" and deps.core, "StoreService.new : core requis")
	local self = setmetatable({
		_core = deps.core,
		_service = deps.dataStoreService or game:GetService("DataStoreService"),
		_storeName = deps.storeName or "AIC_Store_v1",
		_filter = deps.filter or defaultFilter,
		_clock = deps.clock or os.time,
		_wait = deps.wait or task.wait,
		_spawn = deps.spawn or task.spawn,
		_strict = deps.strict == true,
		_playing = deps.playing or function()
			return 0
		end,
		_shards = {},
		_docs = {}, -- userId -> { votes, follows, played, dirty?, volatile? }
		_structures = {}, -- key -> structure (cache et secours sans DataStore)
		_reviews = {}, -- key -> avis (cache et secours sans DataStore)
		_reviewsAt = {},
		_missing = {}, -- key -> version (projet et construction) dont la sauvegarde est introuvable
		_lastReview = {}, -- userId -> moment du dernier avis
		_refreshing = false,
		visited = nil,
	}, StoreService)
	for i = 1, SHARDS do
		self._shards[i] = { games = {}, creators = {}, pending = emptyPending() }
	end
	return self
end

-- ------------------------------------------------------------------ DataStore

function StoreService:_store()
	if self._ds then
		return self._ds
	end
	local ok, store = pcall(function()
		return self._service:GetDataStore(self._storeName)
	end)
	if ok and store then
		self._ds = store
	end
	return self._ds
end

-- (true, résultat) | (false) après 3 essais
function StoreService:_try(fn)
	local store = self:_store()
	if not store then
		return false
	end
	local err
	for attempt = 1, 3 do
		local ok, result = pcall(fn, store)
		if ok then
			return true, result
		end
		err = result
		if attempt < 3 then
			self._wait(attempt)
		end
	end
	warn("[AI_CORE] Store : " .. tostring(err))
	return false
end

-- ------------------------------------------------------------------ catalogue

function StoreService:_shard(ownerUserId)
	return self._shards[ownerUserId % SHARDS + 1]
end

function StoreService:_shardOfKey(key)
	local owner = type(key) == "string" and tonumber(key:match("^(%-?%d+)_"))
	return owner and self:_shard(owner) or nil
end

-- applique des changements en attente à { games, creators }
local function apply(target, pending)
	for key, meta in pairs(pending.meta) do
		local e = target.games[key] or { v = 0, u = 0, d = 0 }
		for k, v in pairs(meta) do
			e[k] = v
		end
		target.games[key] = e
	end
	for key, delta in pairs(pending.stats) do
		local e = target.games[key]
		if e then
			for k, v in pairs(delta) do
				e[k] = math.max(0, (e[k] or 0) + v)
			end
		end
	end
	for id, c in pairs(pending.creators) do
		local cur = target.creators[id] or { followers = 0 }
		cur.followers = math.max(0, cur.followers + c.followers)
		cur.name = c.name or cur.name
		target.creators[id] = cur
	end
end

-- remet `older` dans les changements en attente (écriture ratée)
local function restore(pending, older)
	for key, meta in pairs(older.meta) do
		pending.meta[key] = pending.meta[key] or meta
	end
	for key, delta in pairs(older.stats) do
		local cur = pending.stats[key] or {}
		for k, v in pairs(delta) do
			cur[k] = (cur[k] or 0) + v
		end
		pending.stats[key] = cur
	end
	for id, c in pairs(older.creators) do
		local cur = pending.creators[id] or { followers = 0 }
		cur.followers += c.followers
		cur.name = cur.name or c.name
		pending.creators[id] = cur
	end
end

local function trim(games)
	local list = {}
	for _, e in pairs(games) do
		table.insert(list, e)
	end
	if #list <= MAX_PER_SHARD then
		return
	end
	list = Rules.sorted(list, function(e)
		return e.v * 1e6 + e.at / 1e4
	end)
	for i = MAX_PER_SHARD + 1, #list do
		games[list[i].id] = nil
	end
end

local function normalize(data)
	data = type(data) == "table" and data or {}
	data.games = type(data.games) == "table" and data.games or {}
	data.creators = type(data.creators) == "table" and data.creators or {}
	return data
end

function StoreService:_refreshShard(index)
	local shard = self._shards[index]
	local key = "cat_" .. index
	local sent = shard.pending
	local ok, data
	if next(sent.meta) or next(sent.stats) or next(sent.creators) then
		shard.pending = emptyPending()
		ok, data = self:_try(function(store)
			return store:UpdateAsync(key, function(old)
				local new = normalize(old)
				apply(new, sent)
				trim(new.games)
				return new
			end)
		end)
		if not ok then
			restore(shard.pending, sent)
		end
	else
		ok, data = self:_try(function(store)
			return store:GetAsync(key)
		end)
	end
	if ok then
		data = normalize(data)
		apply(data, shard.pending) -- changements arrivés pendant l'appel
		shard.games, shard.creators = data.games, data.creators
	end
	return ok
end

function StoreService:Refresh()
	if self._refreshing then
		return false
	end
	self._refreshing = true
	local all = true
	for i = 1, SHARDS do
		all = self:_refreshShard(i) and all
	end
	local dirty = {} -- liste à part : des joueurs peuvent arriver pendant les sauvegardes
	for userId, doc in pairs(self._docs) do
		if doc.dirty then
			table.insert(dirty, userId)
		end
	end
	for _, userId in ipairs(dirty) do
		self:_saveDoc(userId)
	end
	self._refreshing = false
	return all
end

function StoreService:_addStats(key, delta)
	local shard = self:_shardOfKey(key)
	local change = emptyPending()
	change.stats[key] = delta
	apply(shard, change)
	restore(shard.pending, change)
end

function StoreService:_addCreator(userId, followers, name)
	local shard = self:_shard(userId)
	local change = emptyPending()
	change.creators[tostring(userId)] = { followers = followers, name = name }
	apply(shard, change)
	if name then
		local waiting = shard.pending.creators[tostring(userId)]
		if waiting then
			waiting.name = name
		end
	end
	restore(shard.pending, change)
end

function StoreService:GetEntry(key)
	local shard = self:_shardOfKey(key)
	return shard and shard.games[key] or nil
end

function StoreService:_all()
	local list = {}
	for _, shard in ipairs(self._shards) do
		for _, e in pairs(shard.games) do
			table.insert(list, e)
		end
	end
	return list
end

-- ------------------------------------------------------------------ joueurs

function StoreService:OnJoin(player)
	local userId = player.UserId
	local ok, data = self:_try(function(store)
		return store:GetAsync("User_" .. userId)
	end)
	data = type(data) == "table" and data or {}
	local doc = {
		votes = type(data.votes) == "table" and data.votes or {},
		follows = type(data.follows) == "table" and data.follows or {},
		played = type(data.played) == "table" and data.played or {},
		volatile = not ok or nil, -- lecture ratée : ne jamais écraser la vraie sauvegarde
	}
	self._docs[userId] = doc
	return doc
end

function StoreService:_saveDoc(userId)
	local doc = self._docs[userId]
	if not doc or doc.volatile then
		return false
	end
	doc.dirty = nil
	local record = {
		votes = table.clone(doc.votes),
		follows = table.clone(doc.follows),
		played = table.clone(doc.played),
	}
	local ok = self:_try(function(store)
		return store:UpdateAsync("User_" .. userId, function()
			return record, { userId }
		end)
	end)
	if not ok then
		doc.dirty = true
	end
	return ok
end

function StoreService:OnLeave(player)
	local userId = player.UserId
	local doc = self._docs[userId]
	if doc and doc.dirty then
		self:_saveDoc(userId)
	end
	-- revenu sur ce serveur pendant la sauvegarde : ses nouvelles données restent
	if self._docs[userId] == doc then
		self._docs[userId] = nil
		self._lastReview[userId] = nil
	end
end

function StoreService:SaveAll()
	self._refreshing = false -- fermeture : passe devant un rafraîchissement en cours
	return self:Refresh()
end

-- données du joueur, prêtes à être modifiées
function StoreService:_writable(player)
	local doc = self._docs[player.UserId]
	if not doc then
		return nil, "Tes données chargent encore : réessaie dans un instant."
	end
	if doc.volatile and self._strict then
		return nil, "Tes données n'ont pas pu être lues : reviens plus tard."
	end
	return doc
end

-- ------------------------------------------------------------------ publication

function StoreService:SyncGames(player, games)
	local userId = player.UserId
	local name = player.DisplayName or player.Name or ("Joueur " .. userId)
	local count = 0
	for _, g in ipairs(games or {}) do
		local key = Rules.gameKey(userId, g.id)
		local e = self:GetEntry(key)
		local page = g.page or {}
		local newBuild = not e or e.projectId ~= g.projectId or e.build ~= g.build
		local wanted = tostring(g.projectId) .. ":" .. tostring(g.build)
		if newBuild and self._missing[key] == wanted then
			continue -- sauvegarde introuvable : ne pas la redemander à chaque minute
		end
		if
			newBuild
			or e.name ~= page.name
			or e.description ~= (page.description or "")
			or e.icon ~= page.icon
			or e.ownerName ~= name
		then
			local ready = true
			if newBuild then
				local structure = self._core:GetProjectStructure(userId, g.projectId, g.version, g.build)
				ready = type(structure) == "table"
				self._missing[key] = not ready and wanted or nil
				if ready then
					self._structures[key] = structure
					local ok = self:_try(function(store)
						return store:SetAsync("game_" .. key, structure, { userId })
					end)
					ready = ok or not self._strict -- en ligne : pas de jeu injouable dans le store
				end
			end
			if ready then
				local shard = self:_shard(userId)
				local change = emptyPending()
				change.meta[key] = {
					id = key,
					owner = userId,
					ownerName = name,
					name = page.name or g.title or "Jeu",
					description = page.description or "",
					icon = page.icon,
					theme = g.theme,
					projectId = g.projectId,
					build = g.build,
					at = e and e.at or g.publishedAt or self._clock(),
					upd = newBuild and self._clock() or e.upd,
				}
				apply(shard, change)
				shard.pending.meta[key] = change.meta[key]
				count += 1
			end
		end
	end
	if count > 0 then
		self:_addCreator(userId, 0, name)
	end
	return count
end

function StoreService:GetStructure(key)
	local e, known = self:GetEntry(key), self._structures[key]
	-- le créateur a pu publier une autre version depuis un autre serveur : la fiche fait foi
	if known and (not e or not e.build or e.build == tostring(known.seed)) then
		return known
	end
	local ok, data = self:_try(function(store)
		return store:GetAsync("game_" .. key)
	end)
	if ok and type(data) == "table" then
		return data -- pas de cache : une autre version peut être publiée depuis un autre serveur
	end
	return nil
end

-- ------------------------------------------------------------------ jouer

function StoreService:MarkPlayed(player, key)
	local doc = self._docs[player.UserId]
	if not doc or not self:GetEntry(key) then
		return nil
	end
	local before = doc.played[key]
	doc.played[key] = self._clock()
	doc.dirty = true
	-- borne la liste : le plus ancien sort
	local count, oldest = 0, nil
	for k, at in pairs(doc.played) do
		count += 1
		if not oldest or at < doc.played[oldest] then
			oldest = k
		end
	end
	if count > MAX_PLAYED then
		doc.played[oldest] = nil
	end
	return before or 0
end

function StoreService:RecordPlay(player, key)
	local before = self:MarkPlayed(player, key)
	local e = self:GetEntry(key)
	if not before or e.owner == player.UserId or self._clock() - before < VISIT_COOLDOWN then
		return false
	end
	self:_addStats(key, { v = 1 })
	if self.visited then
		self.visited(e.owner)
	end
	return true
end

function StoreService:VisitsOf(userId)
	local out = {}
	for _, e in pairs(self:_shard(userId).games) do
		if e.owner == userId then
			out[e.id:match("_(.+)$")] = e.v
		end
	end
	return out
end

-- ------------------------------------------------------------------ lecture

function StoreService:_card(e)
	return {
		id = e.id,
		name = e.name,
		description = e.description,
		icon = e.icon,
		theme = e.theme,
		owner = e.owner,
		ownerName = e.ownerName,
		visits = e.v,
		up = e.u,
		down = e.d,
		playing = self._playing(e.id),
	}
end

function StoreService:_cards(list, max)
	local out = {}
	for i = 1, math.min(#list, max) do
		out[i] = self:_card(list[i])
	end
	return out
end

local function newest(e)
	return e.at
end

function StoreService:Home(player)
	local all = self:_all()
	local now = self._clock()
	local doc = self._docs[player.UserId] or { follows = {}, played = {} }
	local trending = Rules.sorted(all, function(e)
		return Rules.trend(e, now)
	end)
	local rated, followed, played = {}, {}, {}
	for _, e in ipairs(all) do
		if e.u > 0 then
			table.insert(rated, e)
		end
		if doc.follows[tostring(e.owner)] then
			table.insert(followed, e)
		end
		if doc.played[e.id] then
			table.insert(played, e)
		end
	end
	local rows = {}
	local function row(id, title, list)
		if #list > 0 then
			table.insert(rows, { id = id, title = title, games = self:_cards(list, Rules.ROW) })
		end
	end
	row(
		"resume",
		"Reprendre",
		Rules.sorted(played, function(e)
			return doc.played[e.id]
		end)
	)
	row("trending", "Tendances", trending)
	row(
		"followed",
		"Créateurs suivis",
		Rules.sorted(followed, function(e)
			return e.upd
		end)
	)
	row("new", "Nouveautés", Rules.sorted(all, newest))
	row("rated", "Mieux notés", Rules.sorted(rated, Rules.confidence))
	return { featured = trending[1] and self:_card(trending[1]) or nil, rows = rows }
end

function StoreService:Search(_, query, theme)
	local found = {}
	for _, e in ipairs(self:_all()) do
		if Rules.matches(e, query, theme) then
			table.insert(found, e)
		end
	end
	local now = self._clock()
	found = Rules.sorted(found, function(e)
		return Rules.trend(e, now)
	end)
	return { total = #found, games = self:_cards(found, Rules.MAX_RESULTS) }
end

function StoreService:_creator(userId)
	return self:_shard(userId).creators[tostring(userId)] or { followers = 0 }
end

function StoreService:Creator(player, userId)
	local games, visits, name = {}, 0, nil
	for _, e in pairs(self:_shard(userId).games) do
		if e.owner == userId then
			table.insert(games, e)
			visits += e.v
			name = e.ownerName
		end
	end
	local info = self:_creator(userId)
	if #games == 0 then
		return nil, "Créateur introuvable."
	end
	local doc = self._docs[player.UserId]
	return {
		userId = userId,
		name = name or info.name,
		followers = info.followers,
		visits = visits,
		following = doc ~= nil and doc.follows[tostring(userId)] == true,
		isMe = player.UserId == userId,
		games = self:_cards(Rules.sorted(games, newest), Rules.MAX_RESULTS),
	}
end

function StoreService:Following(player)
	local doc = self._docs[player.UserId]
	local creators = {}
	for id in pairs(doc and doc.follows or {}) do
		local c = self:Creator(player, tonumber(id))
		if c then
			c.games = { c.games[1], c.games[2], c.games[3], c.games[4] }
			table.insert(creators, c)
		end
	end
	table.sort(creators, function(a, b)
		return tostring(a.name) < tostring(b.name)
	end)
	return { creators = creators }
end

-- avis d'un jeu (relus au plus toutes les 30 s)
function StoreService:_loadReviews(key)
	local now = self._clock()
	if self._reviews[key] and now - (self._reviewsAt[key] or 0) < 30 then
		return self._reviews[key]
	end
	local ok, data = self:_try(function(store)
		return store:GetAsync("rev_" .. key)
	end)
	if ok then
		self._reviews[key] = type(data) == "table" and data or {}
	end
	self._reviewsAt[key] = now
	self._reviews[key] = self._reviews[key] or {}
	return self._reviews[key]
end

-- modifie les avis (fn sur la liste) dans le DataStore, ou en mémoire s'il est indisponible
function StoreService:_editReviews(key, fn)
	local ok, data = self:_try(function(store)
		return store:UpdateAsync("rev_" .. key, function(old)
			local list = type(old) == "table" and old or {}
			fn(list)
			return list
		end)
	end)
	if not ok and self._strict then
		return false
	end
	if not ok then
		data = self._reviews[key] or {}
		fn(data)
	end
	self._reviews[key] = data
	self._reviewsAt[key] = self._clock()
	return true
end

function StoreService:Game(player, key)
	local e = self:GetEntry(key)
	if not e then
		return nil, "Ce jeu n'est plus dans le store."
	end
	local doc = self._docs[player.UserId]
	local me = tostring(player.UserId)
	local reviews = {}
	for _, r in ipairs(self:_loadReviews(key)) do
		local reports, mine = 0, false
		for id in pairs(r.reports or {}) do
			reports += 1
			mine = mine or id == me
		end
		if reports < Rules.REPORTS_TO_HIDE and not mine then
			table.insert(reviews, { author = r.author, name = r.name, text = r.text, at = r.at, vote = r.vote })
		end
	end
	local out = self:_card(e)
	out.updated = e.upd
	out.followers = self:_creator(e.owner).followers
	out.following = doc ~= nil and doc.follows[tostring(e.owner)] == true
	out.isMine = e.owner == player.UserId
	out.played = doc ~= nil and doc.played[key] ~= nil
	out.vote = doc and doc.votes[key] or 0
	out.reviews = reviews
	return out
end

-- ------------------------------------------------------------------ votes, avis, abonnements

function StoreService:_canRate(player, key)
	local e = self:GetEntry(key)
	if not e then
		return nil, "Ce jeu n'est plus dans le store."
	end
	if e.owner == player.UserId then
		return nil, "Tu ne peux pas noter ton propre jeu."
	end
	local doc, why = self:_writable(player)
	if not doc then
		return nil, why
	end
	if not doc.played[key] and not doc.votes[key] then
		return nil, "Joue d'abord à ce jeu pour donner ton avis."
	end
	return doc, e
end

function StoreService:Vote(player, key, value)
	if value ~= 1 and value ~= -1 and value ~= 0 then
		return false, "Vote invalide."
	end
	local doc, why = self:_canRate(player, key)
	if not doc then
		return false, why
	end
	local before = doc.votes[key] or 0
	if before ~= value then
		doc.votes[key] = value ~= 0 and value or nil
		doc.dirty = true
		local function one(v, side)
			return v == side and 1 or 0
		end
		self:_addStats(key, { u = one(value, 1) - one(before, 1), d = one(value, -1) - one(before, -1) })
	end
	return true
end

function StoreService:Review(player, key, text)
	local doc, why = self:_canRate(player, key)
	if not doc then
		return false, why
	end
	text = type(text) == "string" and text:gsub("%s+", " "):match("^%s*(.-)%s*$") or ""
	local len = utf8.len(text)
	if not len or len < Rules.REVIEW_MIN or len > Rules.REVIEW_MAX then
		return false, ("Ton avis doit faire de %d à %d caractères."):format(Rules.REVIEW_MIN, Rules.REVIEW_MAX)
	end
	local userId, now = player.UserId, self._clock()
	local last = self._lastReview[userId]
	if last and now - last < REVIEW_COOLDOWN then
		return false, ("Attends %d s avant d'envoyer un autre avis."):format(REVIEW_COOLDOWN - (now - last))
	end
	self._lastReview[userId] = now
	local filtered = self._filter(text, userId)
	if type(filtered) ~= "string" then
		self._lastReview[userId] = nil
		return false, "Le filtre de texte ne répond pas : réessaie dans un instant."
	end
	local review = {
		author = userId,
		name = player.DisplayName or player.Name or ("Joueur " .. userId),
		text = filtered,
		at = now,
		vote = doc.votes[key] or 0,
	}
	local ok = self:_editReviews(key, function(list)
		for i = #list, 1, -1 do
			if list[i].author == userId then
				-- réécrire son avis n'efface pas les signalements
				review.reports = list[i].reports
				table.remove(list, i)
			end
		end
		table.insert(list, 1, review)
		while #list > Rules.MAX_REVIEWS do
			table.remove(list)
		end
	end)
	if not ok then
		self._lastReview[userId] = nil
		return false, "Ton avis n'a pas pu être enregistré : réessaie."
	end
	return true
end

function StoreService:Report(player, key, author)
	if not self:GetEntry(key) or type(author) ~= "number" or author == player.UserId then
		return false, "Signalement invalide."
	end
	local found = false
	local ok = self:_editReviews(key, function(list)
		found = false
		for _, r in ipairs(list) do
			if r.author == author then
				r.reports = r.reports or {}
				r.reports[tostring(player.UserId)] = true
				found = true
			end
		end
	end)
	if not ok or not found then
		return false, "Cet avis n'a pas pu être signalé."
	end
	return true
end

function StoreService:Follow(player, userId, on)
	if type(userId) ~= "number" or userId == player.UserId then
		return false, "Tu ne peux pas t'abonner à toi-même."
	end
	local doc, why = self:_writable(player)
	if not doc then
		return false, why
	end
	local id = tostring(userId)
	if (doc.follows[id] == true) == (on == true) then
		return true
	end
	if on and not self:Creator(player, userId) then
		return false, "Créateur introuvable."
	end
	doc.follows[id] = on and true or nil
	doc.dirty = true
	self:_addCreator(userId, on and 1 or -1)
	return true
end

return StoreService
