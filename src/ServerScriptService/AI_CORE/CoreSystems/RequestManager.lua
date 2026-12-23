--!nonstrict
--[[
	RequestManager — cycle de vie des demandes utilisateur.

	Chaque demande appartient à un UserId. Les accès "par joueur" (GetOwned, Cancel) refusent
	tout autre propriétaire.

	API :
		RequestManager.new({ config, errors, states, clock?, idGenerator? })
		:Create(userId, prompt, mode)  -> (Request) | (nil, ErrorRecord)
		:Get(requestId)                -> Request?                 (usage interne serveur)
		:GetOwned(requestId, userId)   -> (Request) | (nil, ErrorRecord)
		:Cancel(requestId, userId)     -> (true) | (false, ErrorRecord)
		:CountActive(userId)           -> number
		:CheckTimeouts()               -> number  (demandes passées en Failed/TIMEOUT)
		:Cleanup()                     -> number  (demandes supprimées de la mémoire)
]]

local HttpService = game:GetService("HttpService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Code = Constants.ErrorCode
local S = Constants.RequestState

local RequestManager = {}
RequestManager.__index = RequestManager

local function defaultIdGenerator()
	return HttpService:GenerateGUID(false)
end

function RequestManager.new(deps)
	assert(
		type(deps) == "table" and deps.config and deps.errors and deps.states,
		"RequestManager.new: dépendances manquantes"
	)
	return setmetatable({
		_config = deps.config,
		_errors = deps.errors,
		_states = deps.states,
		_clock = deps.clock or os.time,
		_newId = deps.idGenerator or defaultIdGenerator,
		_requests = {}, -- [id] = Request
		_order = {}, -- ids dans l'ordre de création
		_recent = {}, -- [userId] = { [clé] = timestamp } pour l'anti-doublon
	}, RequestManager)
end

local function normalize(text)
	return (text:lower():gsub("%s+", " "))
end

function RequestManager:_fail(code, message, context)
	return nil, self._errors:Create(code, message, "RequestManager", context)
end

function RequestManager:_validatePrompt(prompt)
	if type(prompt) ~= "string" then
		return false, Code.InvalidPrompt, "Le prompt doit être une chaîne de caractères."
	end
	local trimmed = prompt:match("^%s*(.-)%s*$")
	if #trimmed == 0 then
		return false, Code.PromptEmpty, "Le prompt est vide."
	end
	if #trimmed < self._config.MinPromptLength then
		return false, Code.PromptEmpty, "Le prompt est trop court."
	end
	if #trimmed > self._config.MaxPromptLength then
		return false, Code.PromptTooLong, ("Le prompt dépasse %d caractères."):format(self._config.MaxPromptLength)
	end
	if not utf8.len(trimmed) then
		return false, Code.InvalidPrompt, "Le prompt contient des caractères invalides."
	end
	return true, trimmed
end

function RequestManager:CountActive(userId)
	local n = 0
	for _, req in pairs(self._requests) do
		if req.userId == userId and self._states.IsActive(req.state) then
			n += 1
		end
	end
	return n
end

function RequestManager:Create(userId, prompt, mode)
	if type(userId) ~= "number" or userId ~= userId or userId == 0 then
		return self:_fail(Code.InvalidPlayer, "UserId invalide.")
	end
	local ok, codeOrPrompt, message = self:_validatePrompt(prompt)
	if not ok then
		return self:_fail(codeOrPrompt, message)
	end
	local cleanPrompt = codeOrPrompt
	local validMode = false
	for _, m in pairs(Constants.Modes) do
		if m == mode then
			validMode = true
		end
	end
	if not validMode then
		return self:_fail(Code.InvalidMode, ("Mode inconnu : %s"):format(tostring(mode)))
	end

	local now = self._clock()

	-- Limite de demandes simultanées
	if self:CountActive(userId) >= self._config.MaxActiveRequestsPerUser then
		return self:_fail(Code.TooManyRequests, "Une génération est déjà en cours pour ce joueur.")
	end

	-- Anti-doublon : même prompt + même mode dans la fenêtre de temps, tant que l'autre n'est pas finie
	-- (redemander le même jeu après un échec, ou en vouloir un deuxième, est normal)
	local key = mode .. "|" .. normalize(cleanPrompt)
	local recent = self._recent[userId]
	if recent == nil then
		recent = {}
		self._recent[userId] = recent
	end
	local last = recent[key]
	local twin = last and self._requests[last.id]
	if twin and self._states.IsActive(twin.state) and now - last.at < self._config.DuplicateWindowSeconds then
		return self:_fail(Code.DuplicateRequest, "Cette demande vient déjà d'être envoyée.")
	end
	-- Purge des clés expirées pour borner la mémoire
	for k, r in pairs(recent) do
		if (now - r.at) >= self._config.DuplicateWindowSeconds then
			recent[k] = nil
		end
	end

	local id = self._newId()
	recent[key] = { at = now, id = id }
	local request = {
		id = id,
		userId = userId,
		prompt = cleanPrompt,
		mode = mode,
		createdAt = now,
		updatedAt = now,
		state = S.Pending,
		currentStep = nil,
		result = nil,
		errors = {},
		engineVersion = Constants.ENGINE_VERSION,
		steps = {},
		history = {},
		data = {},
	}
	self._requests[id] = request
	table.insert(self._order, id)
	self:Cleanup() -- applique aussi MaxStoredRequests
	return request
end

function RequestManager:Get(requestId)
	if type(requestId) ~= "string" then
		return nil
	end
	return self._requests[requestId]
end

function RequestManager:GetOwned(requestId, userId)
	local req = self:Get(requestId)
	if not req then
		return self:_fail(Code.RequestNotFound, "Demande introuvable.")
	end
	if req.userId ~= userId then
		return self:_fail(Code.NotAuthorized, "Cette demande appartient à un autre joueur.", { requestId = requestId })
	end
	return req
end

function RequestManager:Cancel(requestId, userId)
	local req, err = self:GetOwned(requestId, userId)
	if not req then
		return false, err
	end
	if self._states.IsTerminal(req.state) then
		return false,
			self._errors:Create(
				Code.InvalidTransition,
				"La demande est déjà terminée.",
				"RequestManager",
				{ state = req.state }
			)
	end
	local ok, terr = self._states:Transition(req, S.Cancelled, "cancelled by owner")
	if not ok then
		return false, terr
	end
	return true
end

function RequestManager:CheckTimeouts()
	local now = self._clock()
	local count = 0
	for _, req in pairs(self._requests) do
		local startedAt = req.updatedAt
		for i = #req.history, 1, -1 do
			if req.history[i].to == S.Running then
				startedAt = req.history[i].at
				break
			end
		end
		if req.state == S.Running and (now - startedAt) > self._config.MaxRequestDurationSeconds then
			local err =
				self._errors:Create(Code.Timeout, "Demande trop longue.", "RequestManager", { requestId = req.id })
			table.insert(req.errors, err)
			if self._states:Transition(req, S.Failed, "timeout") then
				count += 1
			end
		end
	end
	return count
end

function RequestManager:Cleanup()
	local now = self._clock()
	local removed = 0
	local keep = {}
	for _, id in ipairs(self._order) do
		local req = self._requests[id]
		if req then
			local finished = not self._states.IsActive(req.state)
			if finished and (now - req.updatedAt) > self._config.FinishedRequestTTLSeconds then
				self._requests[id] = nil
				removed += 1
			else
				table.insert(keep, id)
			end
		end
	end
	-- Borne dure : supprime les plus anciennes demandes terminées
	local i = 1
	while #keep > self._config.MaxStoredRequests and i <= #keep do
		local req = self._requests[keep[i]]
		if req and not self._states.IsActive(req.state) then
			self._requests[keep[i]] = nil
			table.remove(keep, i)
			removed += 1
		else
			i += 1
		end
	end
	self._order = keep
	return removed
end

return RequestManager
