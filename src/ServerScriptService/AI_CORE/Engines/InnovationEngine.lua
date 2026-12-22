--!nonstrict
--[[
	InnovationEngine — traitement créatif des demandes inhabituelles.

	Règle d'honnêteté : toute sortie de ce module est EXPÉRIMENTALE (status = "Experimental",
	implemented = false). Une proposition décrit comment approcher une idée avec des mécaniques
	existantes ; elle ne crée aucune mécanique opérationnelle.

	API :
		InnovationEngine.new({ errors, registry })
		:Propose(unknownFeatures, requestedMechanicIds?) -> { Proposal }
		:Combine(idA, idB)                -> (Combination) | (nil, ErrorRecord)
		:Variants(mechanicId, count?)     -> { { label, params } }   (paramètres valides uniquement)
]]

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))

local InnovationEngine = {}
InnovationEngine.__index = InnovationEngine

function InnovationEngine.new(deps)
	assert(type(deps) == "table" and deps.errors and deps.registry, "InnovationEngine.new: dépendances manquantes")
	return setmetatable({ _errors = deps.errors, _registry = deps.registry }, InnovationEngine)
end

local function tokensOf(text)
	local set = {}
	for w in text:lower():gmatch("%a+") do
		if #w > 2 then
			set[w] = true
		end
	end
	return set
end

function InnovationEngine:_overlap(featureTokens, def)
	local score = 0
	local pool = tokensOf(def.name .. " " .. def.description)
	for _, kw in ipairs(def.keywords or {}) do
		for w in kw:gsub("%*", ""):gmatch("%a+") do
			pool[w] = true
		end
	end
	for w in pairs(featureTokens) do
		for p in pairs(pool) do
			if p == w or (#w >= 5 and (p:find(w, 1, true) or w:find(p, 1, true)) and #p >= 5) then
				score += 1
				break
			end
		end
	end
	return score
end

function InnovationEngine:Variants(mechanicId, count)
	local def = self._registry:Get(mechanicId)
	if not def then
		return {}
	end
	count = count or 2
	local out = {}
	local names = {}
	for name in pairs(def.params) do
		table.insert(names, name)
	end
	table.sort(names)
	for i = 1, count do
		local params = {}
		for _, name in ipairs(names) do
			local spec = def.params[name]
			if spec.type == "number" and spec.min and spec.max then
				-- variante "basse" puis "haute" : 25 % / 75 % de la plage, toujours dans les bornes
				local t = (i % 2 == 1) and 0.25 or 0.75
				local v = spec.min + (spec.max - spec.min) * t
				if spec.integer then
					v = math.floor(v + 0.5)
				end
				params[name] = math.clamp(v, spec.min, spec.max)
			end
		end
		local valid = self._registry:ValidateParams(mechanicId, params)
		if valid then
			table.insert(out, { label = (i % 2 == 1) and "low" or "high", params = params })
		end
	end
	return out
end

function InnovationEngine:Combine(idA, idB)
	local a, b = self._registry:Get(idA), self._registry:Get(idB)
	if not a or not b or idA == idB then
		return nil,
			self._errors:Create(
				Constants.ErrorCode.MechanicInvalid,
				"Combinaison impossible (mécaniques inconnues ou identiques).",
				"InnovationEngine"
			)
	end
	local deps = {}
	local seen = {}
	for _, list in ipairs({ a.dependencies, b.dependencies, { idA, idB } }) do
		for _, d in ipairs(list) do
			if not seen[d] then
				seen[d] = true
				table.insert(deps, d)
			end
		end
	end
	table.sort(deps)
	local implemented = a.status == Constants.MechanicStatus.Implemented
		and b.status == Constants.MechanicStatus.Implemented
	return {
		id = idA .. "+" .. idB,
		name = a.name .. " + " .. b.name,
		status = Constants.MechanicStatus.Experimental,
		implemented = false,
		dependencies = deps,
		sources = { idA, idB },
		note = implemented and "Les deux sources sont programmées ; la combinaison elle-même ne l'est pas."
			or "Au moins une source n'est pas programmée : combinaison purement conceptuelle.",
	}
end

function InnovationEngine:Propose(unknownFeatures, requestedMechanicIds)
	local proposals = {}
	requestedMechanicIds = requestedMechanicIds or {}
	for _, feature in ipairs(unknownFeatures or {}) do
		local ft = tokensOf(feature)
		local scored = {}
		for _, def in ipairs(self._registry:List()) do
			local s = self:_overlap(ft, def)
			if s > 0 then
				table.insert(scored, { id = def.id, score = s })
			end
		end
		table.sort(scored, function(x, y)
			if x.score ~= y.score then
				return x.score > y.score
			end
			return x.id < y.id
		end)
		local basedOn = {}
		for i = 1, math.min(2, #scored) do
			table.insert(basedOn, scored[i].id)
		end
		if #basedOn == 0 then
			for i = 1, math.min(2, #requestedMechanicIds) do
				table.insert(basedOn, requestedMechanicIds[i])
			end
		end
		if #basedOn == 0 then
			basedOn = { "Exploration" }
		end

		local implementedCount = 0
		local deps = {}
		for _, id in ipairs(basedOn) do
			local def = self._registry:Get(id)
			if def and def.status == Constants.MechanicStatus.Implemented then
				implementedCount += 1
			end
			if def then
				for _, d in ipairs(def.dependencies) do
					if not table.find(deps, d) then
						table.insert(deps, d)
					end
				end
			end
		end
		table.sort(deps)
		local feasibility = math.floor((implementedCount / #basedOn) * 70 + (#scored > 0 and 30 or 10)) / 100

		table.insert(proposals, {
			feature = feature,
			status = Constants.MechanicStatus.Experimental,
			implemented = false,
			basedOn = basedOn,
			dependencies = deps,
			variants = self:Variants(basedOn[1], 2),
			feasibility = feasibility,
			prototype = ("Prototype simplifié (non programmé) : approcher « %s » avec %s."):format(
				feature,
				table.concat(basedOn, " + ")
			),
		})
	end
	return proposals
end

return InnovationEngine
