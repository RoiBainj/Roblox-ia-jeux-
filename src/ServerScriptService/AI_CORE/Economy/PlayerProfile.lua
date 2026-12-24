--!nonstrict
--[[
	PlayerProfile — profil économique d'un joueur (DevBux, jeux publiés sur BloxHub, achats).
	Rangé PAR JOUEUR (clé « p_<userId> »), jamais par studio.

	type PublishedGame = {
		id, projectId, title, page = { name, icon, description }, qualityScore, builtCount, theme,
		publishedAt, boost, ad = { mult, endsAt }?, stats = { visits, likes, devbux, realVisits }, carry
	}
	type Profile = {
		devbux, games = { PublishedGame }, purchases = { [itemId] = true }, totalVisits, lastSeen,
		onPlotGameId?, model? (modèle IA équipé), progress? (ProgressService), dirty?   -- dirty = true : changements pas encore sauvegardés
	}

	PlayerProfile.new({ dataStoreService?, storeName = "AIC_Profiles_v1", clock?, wait?, retries?, retryDelay? })
		:Load(userId) -> Profile
			profil vide par défaut ; DataStore indisponible (Studio sans accès aux API, panne) :
			profil en mémoire marqué dirty, avec un avertissement — le jeu reste jouable
		:Save(userId, profile) -> boolean
			UpdateAsync avec nouveaux essais (délai croissant), comme SaveManager:_retry
]]

-- progression (ProgressService) : seuls les champs attendus, avec le bon type, sont relus
local function normalizeProgress(data)
	if type(data) ~= "table" then
		return nil
	end
	local function whole(v)
		return math.max(0, math.floor(tonumber(v) or 0))
	end
	local function counts(t)
		local out = {}
		for k, v in pairs(type(t) == "table" and t or {}) do
			out[tostring(k)] = whole(v)
		end
		return out
	end
	local p = {
		xp = whole(data.xp),
		wins = whole(data.wins),
		stars = counts(data.stars),
		streak = whole(data.streak),
		lastDaily = whole(data.lastDaily),
		trail = type(data.trail) == "string" and data.trail or nil,
	}
	if type(data.quests) == "table" and tonumber(data.day) then
		p.day = whole(data.day)
		p.played = counts(data.played)
		p.quests = {}
		for _, q in ipairs(data.quests) do
			if type(q) == "table" and type(q.id) == "string" then
				table.insert(p.quests, { id = q.id, value = whole(q.value), claimed = q.claimed == true })
			end
		end
	end
	return p
end

local PlayerProfile = {}
PlayerProfile.__index = PlayerProfile

local SCHEMA = 1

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

function PlayerProfile.new(deps)
	deps = deps or {}
	return setmetatable({
		_service = deps.dataStoreService or game:GetService("DataStoreService"),
		_storeName = deps.storeName or "AIC_Profiles_v1",
		_clock = deps.clock or os.time,
		_wait = deps.wait or task.wait,
		_retries = deps.retries or 3,
		_retryDelay = deps.retryDelay or 1,
		_store = nil,
	}, PlayerProfile)
end

local function key(userId)
	return "p_" .. tostring(userId)
end

function PlayerProfile:empty()
	return { devbux = 0, games = {}, purchases = {}, totalVisits = 0, lastSeen = self._clock() }
end

-- complète un profil lu (ancienne version, champ manquant) sans jamais lever d'erreur
function PlayerProfile:_normalize(data)
	local p = self:empty()
	if type(data) ~= "table" then
		return p
	end
	p.devbux = math.max(0, math.floor(tonumber(data.devbux) or 0))
	p.totalVisits = math.max(0, math.floor(tonumber(data.totalVisits) or 0))
	p.lastSeen = tonumber(data.lastSeen) or p.lastSeen
	p.onPlotGameId = type(data.onPlotGameId) == "string" and data.onPlotGameId or nil
	p.progress = normalizeProgress(data.progress)
	p.model = type(data.model) == "string" and data.model or nil
	if type(data.purchases) == "table" then
		for id, owned in pairs(data.purchases) do
			if type(id) == "string" and owned == true then
				p.purchases[id] = true
			end
		end
	end
	if type(data.games) == "table" then
		for _, g in ipairs(data.games) do
			if type(g) == "table" and type(g.id) == "string" then
				g.stats = type(g.stats) == "table" and g.stats or {}
				for _, k in ipairs({ "visits", "likes", "devbux", "realVisits" }) do
					g.stats[k] = tonumber(g.stats[k]) or 0
				end
				g.page = type(g.page) == "table" and g.page or {}
				table.insert(p.games, g)
			end
		end
	end
	return p
end

function PlayerProfile:_getStore()
	if self._store then
		return self._store
	end
	local ok, store = pcall(function()
		return self._service:GetDataStore(self._storeName)
	end)
	if ok and store then
		self._store = store
		return store
	end
	return nil, tostring(store)
end

-- même modèle que SaveManager:_retry : budget de requêtes consulté, délai croissant
function PlayerProfile:_retry(fn, requestType)
	local lastErr = "inconnu"
	for attempt = 1, self._retries do
		local okBudget, budget = pcall(function()
			return self._service:GetRequestBudgetForRequestType(requestType)
		end)
		if okBudget and type(budget) == "number" and budget < 1 then
			lastErr = "quota de requêtes épuisé"
		else
			local ok, result = pcall(fn)
			if ok then
				return true, result
			end
			lastErr = tostring(result)
		end
		if attempt < self._retries then
			self._wait(self._retryDelay * attempt)
		end
	end
	return false, lastErr
end

function PlayerProfile:Load(userId)
	local store, why = self:_getStore()
	if not store then
		warn(("[AI_CORE] Profil %s en mémoire seulement (DataStore indisponible : %s)"):format(tostring(userId), why))
		local p = self:empty()
		p.dirty = true
		p.volatile = true -- pas lu : ne jamais écraser la vraie sauvegarde
		return p
	end
	local ok, data = self:_retry(function()
		return store:GetAsync(key(userId))
	end, Enum.DataStoreRequestType.GetAsync)
	if not ok then
		warn(("[AI_CORE] Profil %s en mémoire seulement (lecture impossible : %s)"):format(tostring(userId), data))
		local p = self:empty()
		p.dirty = true
		p.volatile = true -- pas lu : ne jamais écraser la vraie sauvegarde
		return p
	end
	return self:_normalize(data)
end

function PlayerProfile:Save(userId, profile)
	if type(profile) ~= "table" then
		return false
	end
	local store = not profile.volatile and self:_getStore()
	if not store then
		profile.dirty = true
		return false
	end
	local record = deepCopy(profile)
	record.dirty = nil
	record.schema = SCHEMA
	local ok, err = self:_retry(function()
		return store:UpdateAsync(key(userId), function()
			return record
		end)
	end, Enum.DataStoreRequestType.UpdateAsync)
	if not ok then
		warn(("[AI_CORE] Sauvegarde du profil %s impossible : %s"):format(tostring(userId), tostring(err)))
		profile.dirty = true
		return false
	end
	profile.dirty = nil
	return true
end

return PlayerProfile
