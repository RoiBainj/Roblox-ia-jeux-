--!nonstrict
--[[
	SaveManager — persistance des projets via DataStoreService (jamais MemoryStore).

	On sauvegarde la STRUCTURE du projet (prompt, plan, paramètres validés, rapport), pas les
	Instances : le jeu se reconstruit à partir de la structure.

	Clés (par propriétaire, donc un joueur ne peut pas lire le projet d'un autre) :
		U_<userId>                  index : { schema, projects = { [projectId] = { latest, versions, name, updatedAt, finished?, theme? } } }
		                            finished = version que son créateur a terminée : une nouvelle version n'est donc pas finie
		P_<userId>_<projectId>_<n>  enregistrement de la version n

	Versionnement : à chaque sauvegarde, n = latest + 1 (alloué atomiquement par UpdateAsync sur l'index).
	Seules les MaxStoredVersions dernières versions sont conservées (les plus anciennes sont supprimées).
	Quotas : le budget de requêtes est consulté ; réessais avec délai croissant (SaveRetries).

	LIMITES : DataStore exige l'accès aux API en Studio ; les écritures concurrentes d'un même
	joueur sur le même projet sont sérialisées par UpdateAsync mais le chargement n'est pas verrouillé.

	API :
		SaveManager.new({ errors, config, dataStoreService?, clock?, wait? })
		:SaveProject(userId, projectId, data, name?) -> (version) | (nil, ErrorRecord)
		:LoadProject(userId, projectId, version?)     -> (record) | (nil, ErrorRecord)
		                                                 record.finished : cette version a été terminée par son créateur
		:ListProjects(userId)                         -> ({ {projectId, name, latest, updatedAt, finished, theme?} }) | (nil, ErrorRecord)
		:MarkFinished(userId, projectId, version)     -> (true) | (nil, ErrorRecord)
		:RestoreVersion(userId, projectId, version)   -> (newVersion) | (nil, ErrorRecord)
]]

local HttpService = game:GetService("HttpService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Code = Constants.ErrorCode

local SCHEMA = 1

local SaveManager = {}
SaveManager.__index = SaveManager

function SaveManager.new(deps)
	assert(type(deps) == "table" and deps.errors and deps.config, "SaveManager.new: dépendances manquantes")
	local service = deps.dataStoreService or game:GetService("DataStoreService")
	return setmetatable({
		_errors = deps.errors,
		_config = deps.config,
		_service = service,
		_clock = deps.clock or os.time,
		_wait = deps.wait or task.wait,
		_store = nil,
	}, SaveManager)
end

function SaveManager:_err(code, message, context)
	return self._errors:Create(code, message, "SaveManager", context)
end

function SaveManager:_getStore()
	if not self._store then
		local ok, store = pcall(function()
			return self._service:GetDataStore(self._config.DataStoreName)
		end)
		if not ok then
			return nil, self:_err(Code.SaveFailed, "DataStore indisponible : " .. tostring(store))
		end
		self._store = store
	end
	return self._store
end

-- Exécute fn avec réessais ; vérifie le budget de requêtes avant chaque tentative.
function SaveManager:_retry(fn, requestType)
	local lastErr = "inconnu"
	for attempt = 1, self._config.SaveRetries do
		local okBudget, budget = pcall(function()
			return self._service:GetRequestBudgetForRequestType(requestType or Enum.DataStoreRequestType.UpdateAsync)
		end)
		if okBudget and type(budget) == "number" and budget < 1 then
			lastErr = "quota de requêtes épuisé"
			self._wait(self._config.SaveRetryDelaySeconds * attempt)
		else
			local ok, result = pcall(fn)
			if ok then
				return true, result
			end
			lastErr = tostring(result)
			if attempt < self._config.SaveRetries then
				self._wait(self._config.SaveRetryDelaySeconds * attempt)
			end
		end
	end
	return false, lastErr
end

local function validIds(userId, projectId)
	return type(userId) == "number"
		and userId > 0
		and userId % 1 == 0
		and type(projectId) == "string"
		and projectId:match("^[%w%-_]+$") ~= nil
		and #projectId <= 64
end

-- Les clés DataStore sont limitées à 50 caractères. Un identifiant long (GUID de 36 caractères) est
-- remplacé par un condensé déterministe de 17 caractères (deux hachages FNV-1a de 32 bits) : même
-- identifiant => même clé. Les identifiants courts restent lisibles tels quels.
local function compactId(id)
	if #id <= 20 then
		return id
	end
	local h1, h2 = 2166136261, 5381
	for i = 1, #id do
		local b = string.byte(id, i)
		h1 = bit32.bxor(h1, b)
		h1 = (h1 * 16777619) % 4294967296
		h2 = (h2 * 33 + b) % 4294967296
	end
	return ("h%08x%08x"):format(h1, h2)
end

local function indexKey(userId)
	return "U_" .. userId
end

local function versionKey(userId, projectId, n)
	return ("P_%d_%s_%d"):format(userId, compactId(projectId), n)
end

-- Vérifie que la valeur ne contient que des types sérialisables (JSONEncode ignore ou tolère
-- certains types invalides, on ne s'y fie donc pas). Retourne true ou false, chemin fautif.
local function checkSerializable(value, path, depth)
	local t = type(value)
	if t == "string" or t == "boolean" then
		return true
	elseif t == "number" then
		if value ~= value or value == math.huge or value == -math.huge then
			return false, path
		end
		return true
	elseif t == "table" then
		if depth > 32 then
			return false, path .. " (trop profond)"
		end
		for k, v in pairs(value) do
			if type(k) ~= "string" and type(k) ~= "number" then
				return false, path .. "[clé invalide]"
			end
			local ok, where = checkSerializable(v, path .. "." .. tostring(k), depth + 1)
			if not ok then
				return false, where
			end
		end
		return true
	end
	return false, path .. " (" .. t .. ")"
end

function SaveManager:SaveProject(userId, projectId, data, name)
	if not validIds(userId, projectId) or type(data) ~= "table" then
		return nil, self:_err(Code.Malformed, "Identifiants ou données invalides.")
	end
	local okSer, badPath = checkSerializable(data, "data", 0)
	if not okSer then
		return nil, self:_err(Code.SaveFailed, "Données non sérialisables : " .. tostring(badPath))
	end
	local okEnc, encoded = pcall(HttpService.JSONEncode, HttpService, data)
	if not okEnc then
		return nil, self:_err(Code.SaveFailed, "Données non sérialisables : " .. tostring(encoded))
	end
	if #encoded > self._config.MaxSaveBytes then
		return nil, self:_err(Code.SaveTooLarge, ("Projet trop volumineux (%d octets)."):format(#encoded))
	end
	local store, serr = self:_getStore()
	if not store then
		return nil, serr
	end

	local newVersion, dropped, previousEntry
	local ok, res = self:_retry(function()
		return store:UpdateAsync(indexKey(userId), function(index)
			index = type(index) == "table" and index or { schema = SCHEMA, projects = {} }
			index.projects = index.projects or {}
			local entry = index.projects[projectId] or { latest = 0, versions = {} }
			previousEntry = { latest = entry.latest, versions = table.clone(entry.versions) }
			entry.latest += 1
			table.insert(entry.versions, entry.latest)
			dropped = {}
			while #entry.versions > self._config.MaxStoredVersions do
				table.insert(dropped, table.remove(entry.versions, 1))
			end
			entry.name = type(name) == "string" and name:sub(1, 80) or entry.name or projectId
			entry.updatedAt = self._clock()
			entry.theme = type(data.structure) == "table" and data.structure.theme or entry.theme
			index.projects[projectId] = entry
			newVersion = entry.latest
			return index
		end)
	end)
	if not ok then
		return nil, self:_err(Code.SaveFailed, "Échec de mise à jour de l'index : " .. tostring(res))
	end

	local record = {
		schema = SCHEMA,
		ownerUserId = userId,
		projectId = projectId,
		version = newVersion,
		savedAt = self._clock(),
		data = data,
	}
	local okW, werr = self:_retry(function()
		return store:SetAsync(versionKey(userId, projectId, newVersion), record)
	end)
	if not okW then
		-- annule l'allocation de version pour ne pas pointer vers un enregistrement absent
		self:_retry(function()
			return store:UpdateAsync(indexKey(userId), function(index)
				if type(index) == "table" and index.projects and index.projects[projectId] and previousEntry then
					if previousEntry.latest == 0 then
						index.projects[projectId] = nil
					else
						index.projects[projectId].latest = previousEntry.latest
						index.projects[projectId].versions = previousEntry.versions
					end
				end
				return index
			end)
		end)
		return nil, self:_err(Code.SaveFailed, "Échec d'écriture de la version : " .. tostring(werr))
	end

	-- suppression des versions anciennes (au mieux : un échec n'invalide pas la sauvegarde)
	for _, old in ipairs(dropped or {}) do
		self:_retry(function()
			return store:RemoveAsync(versionKey(userId, projectId, old))
		end, Enum.DataStoreRequestType.SetIncrementAsync)
	end
	return newVersion
end

function SaveManager:LoadProject(userId, projectId, version)
	if
		not validIds(userId, projectId)
		or (version ~= nil and (type(version) ~= "number" or version < 1 or version % 1 ~= 0))
	then
		return nil, self:_err(Code.Malformed, "Identifiants invalides.")
	end
	local store, serr = self:_getStore()
	if not store then
		return nil, serr
	end
	local okI, index = self:_retry(function()
		return store:GetAsync(indexKey(userId))
	end, Enum.DataStoreRequestType.GetAsync)
	if not okI then
		return nil, self:_err(Code.LoadFailed, "Lecture de l'index impossible : " .. tostring(index))
	end
	local entry = type(index) == "table" and index.projects and index.projects[projectId]
	if not entry then
		return nil, self:_err(Code.LoadFailed, "Projet introuvable.")
	end
	local target = version or entry.latest
	if not table.find(entry.versions, target) then
		return nil, self:_err(Code.LoadFailed, "Version indisponible : " .. tostring(target))
	end
	local okR, record = self:_retry(function()
		return store:GetAsync(versionKey(userId, projectId, target))
	end, Enum.DataStoreRequestType.GetAsync)
	if not okR or type(record) ~= "table" then
		return nil, self:_err(Code.LoadFailed, "Lecture de la version impossible.")
	end
	if record.ownerUserId ~= userId then
		return nil, self:_err(Code.NotAuthorized, "Ce projet appartient à un autre joueur.")
	end
	record.finished = entry.finished == target
	return record
end

function SaveManager:MarkFinished(userId, projectId, version)
	if not validIds(userId, projectId) or type(version) ~= "number" then
		return nil, self:_err(Code.Malformed, "Identifiants invalides.")
	end
	local store, serr = self:_getStore()
	if not store then
		return nil, serr
	end
	local ok, res = self:_retry(function()
		return store:UpdateAsync(indexKey(userId), function(index)
			local entry = type(index) == "table" and index.projects and index.projects[projectId]
			if not entry or not table.find(entry.versions, version) or (entry.finished or 0) >= version then
				return nil -- rien à écrire
			end
			entry.finished = version
			return index
		end)
	end)
	if not ok then
		return nil, self:_err(Code.SaveFailed, "Échec de mise à jour de l'index : " .. tostring(res))
	end
	return true
end

function SaveManager:ListProjects(userId)
	if type(userId) ~= "number" or userId <= 0 then
		return nil, self:_err(Code.Malformed, "UserId invalide.")
	end
	local store, serr = self:_getStore()
	if not store then
		return nil, serr
	end
	local ok, index = self:_retry(function()
		return store:GetAsync(indexKey(userId))
	end, Enum.DataStoreRequestType.GetAsync)
	if not ok then
		return nil, self:_err(Code.LoadFailed, "Lecture de l'index impossible : " .. tostring(index))
	end
	local out = {}
	if type(index) == "table" and index.projects then
		for projectId, entry in pairs(index.projects) do
			table.insert(out, {
				projectId = projectId,
				name = entry.name,
				latest = entry.latest,
				updatedAt = entry.updatedAt,
				finished = entry.finished == entry.latest,
				theme = entry.theme,
			})
		end
	end
	table.sort(out, function(a, b)
		return a.projectId < b.projectId
	end)
	return out
end

-- ---------------------------------------------------------------------------------------------
-- Conversations (une conversation par jeu) — clés distinctes des projets :
--   CI_<userId>            index : { schema, chats = { [id] = { title, updatedAt, turns, projectId } } }
--   C_<userId>_<id>        enregistrement complet de la conversation (écrasé à chaque sauvegarde)
-- Seules les MaxConversations plus récentes sont conservées.
-- ---------------------------------------------------------------------------------------------

local function chatIndexKey(userId)
	return "CI_" .. userId
end

local function chatKey(userId, chatId)
	return ("C_%d_%s"):format(userId, compactId(chatId))
end

function SaveManager:SaveConversation(userId, chatId, data)
	if not validIds(userId, chatId) or type(data) ~= "table" then
		return nil, self:_err(Code.Malformed, "Identifiants ou données invalides.")
	end
	local okSer, badPath = checkSerializable(data, "data", 0)
	if not okSer then
		return nil, self:_err(Code.SaveFailed, "Conversation non sérialisable : " .. tostring(badPath))
	end
	local okEnc, encoded = pcall(HttpService.JSONEncode, HttpService, data)
	if not okEnc or #encoded > self._config.MaxSaveBytes then
		return nil, self:_err(Code.SaveTooLarge, "Conversation trop volumineuse ou illisible.")
	end
	local store, serr = self:_getStore()
	if not store then
		return nil, serr
	end

	local dropped = {}
	local ok, res = self:_retry(function()
		return store:UpdateAsync(chatIndexKey(userId), function(index)
			index = type(index) == "table" and index or { schema = SCHEMA, chats = {} }
			index.chats = index.chats or {}
			index.chats[chatId] = {
				title = type(data.title) == "string" and data.title:sub(1, 80) or chatId,
				updatedAt = self._clock(),
				turns = type(data.turns) == "table" and #data.turns or 0,
				projectId = type(data.projectId) == "string" and data.projectId or nil,
			}
			-- au-delà du maximum, retire les plus anciennes
			local ids = {}
			for id in pairs(index.chats) do
				table.insert(ids, id)
			end
			if #ids > self._config.MaxConversations then
				table.sort(ids, function(a, b)
					return index.chats[a].updatedAt > index.chats[b].updatedAt
				end)
				dropped = {}
				for i = self._config.MaxConversations + 1, #ids do
					table.insert(dropped, ids[i])
					index.chats[ids[i]] = nil
				end
			end
			return index
		end)
	end)
	if not ok then
		return nil,
			self:_err(Code.SaveFailed, "Échec de mise à jour de l'index des conversations : " .. tostring(res))
	end
	local record = { schema = SCHEMA, ownerUserId = userId, chatId = chatId, savedAt = self._clock(), data = data }
	local okW, werr = self:_retry(function()
		return store:SetAsync(chatKey(userId, chatId), record)
	end)
	if not okW then
		return nil, self:_err(Code.SaveFailed, "Échec d'écriture de la conversation : " .. tostring(werr))
	end
	for _, old in ipairs(dropped) do
		self:_retry(function()
			return store:RemoveAsync(chatKey(userId, old))
		end, Enum.DataStoreRequestType.SetIncrementAsync)
	end
	return true
end

function SaveManager:LoadConversation(userId, chatId)
	if not validIds(userId, chatId) then
		return nil, self:_err(Code.Malformed, "Identifiants invalides.")
	end
	local store, serr = self:_getStore()
	if not store then
		return nil, serr
	end
	local ok, record = self:_retry(function()
		return store:GetAsync(chatKey(userId, chatId))
	end, Enum.DataStoreRequestType.GetAsync)
	if not ok then
		return nil, self:_err(Code.LoadFailed, "Lecture de la conversation impossible : " .. tostring(record))
	end
	if type(record) ~= "table" or type(record.data) ~= "table" then
		return nil, self:_err(Code.ConversationNotFound, "Conversation introuvable.")
	end
	if record.ownerUserId ~= userId then
		return nil, self:_err(Code.NotAuthorized, "Cette conversation appartient à un autre joueur.")
	end
	return record.data
end

function SaveManager:ListConversations(userId)
	if type(userId) ~= "number" or userId <= 0 then
		return nil, self:_err(Code.Malformed, "UserId invalide.")
	end
	local store, serr = self:_getStore()
	if not store then
		return nil, serr
	end
	local ok, index = self:_retry(function()
		return store:GetAsync(chatIndexKey(userId))
	end, Enum.DataStoreRequestType.GetAsync)
	if not ok then
		return nil, self:_err(Code.LoadFailed, "Lecture de l'index des conversations impossible : " .. tostring(index))
	end
	local out = {}
	if type(index) == "table" and index.chats then
		for id, entry in pairs(index.chats) do
			table.insert(out, {
				id = id,
				title = entry.title,
				updatedAt = entry.updatedAt,
				turns = entry.turns,
				projectId = entry.projectId,
			})
		end
	end
	table.sort(out, function(a, b)
		return (a.updatedAt or 0) > (b.updatedAt or 0)
	end)
	return out
end

function SaveManager:RestoreVersion(userId, projectId, version)
	local record, err = self:LoadProject(userId, projectId, version)
	if not record then
		return nil, err
	end
	-- la restauration crée une NOUVELLE version : l'historique n'est jamais réécrit
	return self:SaveProject(userId, projectId, record.data)
end

return SaveManager
