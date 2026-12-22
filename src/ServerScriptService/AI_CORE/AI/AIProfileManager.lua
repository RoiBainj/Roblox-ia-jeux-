--!nonstrict
--[[
	AIProfileManager — profils IA (simulés tant qu'aucun fournisseur réel n'est connecté).

	Un profil est un jeu de statistiques servant à CHOISIR une stratégie ; il n'appelle aucun
	modèle. L'expérience n'augmente que via RecordOutcome, à partir d'un score de qualité mesuré
	par le QualityEngine (jamais de progression arbitraire).

	API :
		AIProfileManager.new({ profiles, errors, providers?, config?, random? })
		:GetProfile(id)             -> Profile? (copie)
		:List()                     -> { Profile }
		:IsSimulated(id)            -> boolean
		:Select(needs)              -> (profileId, score, reason) | (nil, ErrorRecord)
				needs = { [statName] = weight }
		:NeedsFromAnalysis(analysis) -> needs
		:SelectForAnalysis(analysis) -> (profileId, score, reason)
		:RecordOutcome(id, { success = boolean, qualityScore = number 0..1 }) -> (true) | (false, ErrorRecord)
		:Export() / :Import(state)  -- état sérialisable (persistance en PHASE 6)
]]

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))

local STATS = { "Programming", "Creativity", "GameDesign", "Analysis", "Innovation", "Randomness" }

local AIProfileManager = {}
AIProfileManager.__index = AIProfileManager

local function deepCopy(t)
	if type(t) ~= "table" then
		return t
	end
	local out = {}
	for k, v in pairs(t) do
		out[k] = deepCopy(v)
	end
	return out
end

local function levelFor(xp)
	return math.floor(math.sqrt(xp / 50)) + 1
end

function AIProfileManager.new(deps)
	assert(
		type(deps) == "table" and type(deps.profiles) == "table" and deps.errors,
		"AIProfileManager.new: dépendances manquantes"
	)
	local self = setmetatable({
		_errors = deps.errors,
		_providers = deps.providers,
		_config = deps.config or {},
		_random = deps.random or Random.new(),
		_profiles = {},
		_order = {},
	}, AIProfileManager)
	for _, p in ipairs(deps.profiles) do
		assert(type(p.id) == "string" and type(p.stats) == "table", "profil invalide")
		for _, stat in ipairs(STATS) do
			assert(type(p.stats[stat]) == "number", "statistique manquante : " .. p.id .. "." .. stat)
		end
		self._profiles[p.id] = deepCopy(p)
		table.insert(self._order, p.id)
	end
	table.sort(self._order)
	return self
end

function AIProfileManager:GetProfile(id)
	local p = self._profiles[id]
	if not p then
		return nil
	end
	local copy = deepCopy(p)
	copy.simulated = self:IsSimulated(id)
	return copy
end

function AIProfileManager:List()
	local out = {}
	for _, id in ipairs(self._order) do
		table.insert(out, self:GetProfile(id))
	end
	return out
end

function AIProfileManager:IsSimulated(id)
	if self._providers and self._providers:IsConnected(id) then
		return false
	end
	return true
end

function AIProfileManager:Select(needs)
	if type(needs) ~= "table" then
		return nil, self._errors:Create(Constants.ErrorCode.Malformed, "needs invalide", "AIProfileManager")
	end
	local bestId, bestScore = nil, -math.huge
	for _, id in ipairs(self._order) do
		local p = self._profiles[id]
		local score = p.level * 0.1
		for stat, weight in pairs(needs) do
			if type(weight) == "number" and type(p.stats[stat]) == "number" then
				score += weight * p.stats[stat]
			end
		end
		if self._config.ProfileJitter then
			score += self._random:NextNumber() * p.stats.Randomness * 0.1
		end
		if score > bestScore then -- ordre alphabétique des ids : égalité résolue de façon déterministe
			bestId, bestScore = id, score
		end
	end
	if not bestId then
		return nil,
			self._errors:Create(Constants.ErrorCode.ModuleInvalid, "Aucun profil disponible.", "AIProfileManager")
	end
	local reason = ("Meilleur score pondéré (%s) pour les besoins de la tâche."):format(
		string.format("%.1f", bestScore)
	)
	return bestId, bestScore, reason
end

function AIProfileManager:NeedsFromAnalysis(analysis)
	local needs = { Analysis = 1, GameDesign = 1, Programming = 1 }
	if #(analysis.unknownFeatures or {}) > 0 then
		needs.Innovation = 2
		needs.Creativity = 1.5
	end
	if analysis.complexity == Constants.Complexity.Complex then
		needs.Programming = 1.5
		needs.Analysis = 1.5
	end
	return needs
end

function AIProfileManager:SelectForAnalysis(analysis)
	return self:Select(self:NeedsFromAnalysis(analysis))
end

function AIProfileManager:RecordOutcome(id, outcome)
	local p = self._profiles[id]
	if not p then
		return false,
			self._errors:Create(Constants.ErrorCode.Malformed, "Profil inconnu : " .. tostring(id), "AIProfileManager")
	end
	if type(outcome) ~= "table" or type(outcome.success) ~= "boolean" or type(outcome.qualityScore) ~= "number" then
		return false, self._errors:Create(Constants.ErrorCode.Malformed, "Résultat invalide.", "AIProfileManager")
	end
	local q = math.clamp(outcome.qualityScore, 0, 1)
	local gain = outcome.success and math.floor(q * 10) or 0
	p.experience += gain
	local newLevel = levelFor(p.experience)
	if newLevel > p.level then
		p.level = newLevel
		table.insert(p.evolutions, ("Niveau %d atteint (xp mesurée : %d)"):format(newLevel, p.experience))
	end
	return true
end

function AIProfileManager:Export()
	local out = {}
	for id, p in pairs(self._profiles) do
		out[id] = { level = p.level, experience = p.experience, evolutions = deepCopy(p.evolutions) }
	end
	return out
end

function AIProfileManager:Import(state)
	if type(state) ~= "table" then
		return false
	end
	for id, saved in pairs(state) do
		local p = self._profiles[id]
		if p and type(saved) == "table" and type(saved.experience) == "number" and saved.experience >= 0 then
			p.experience = saved.experience
			p.level = levelFor(saved.experience)
			p.evolutions = type(saved.evolutions) == "table" and deepCopy(saved.evolutions) or {}
		end
	end
	return true
end

return AIProfileManager
