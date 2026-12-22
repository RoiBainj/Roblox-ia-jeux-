--!nonstrict
--[[
	PlanningEngine — transforme une Analysis en Plan structuré et vérifiable.

	Chaque étape du plan a un id, un type (build/test/save) et des critères de réussite.
	Les mécaniques non programmées (statut Planned) restent dans le plan mais sont marquées
	`buildable = false` : le plan ne prétend jamais qu'elles seront construites.

	API :
		PlanningEngine.new({ errors, registry, config })
		:CreatePlan(analysis, mode) -> (Plan) | (nil, ErrorRecord)
]]

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Code = Constants.ErrorCode

local PlanningEngine = {}
PlanningEngine.__index = PlanningEngine

function PlanningEngine.new(deps)
	assert(
		type(deps) == "table" and deps.errors and deps.registry and deps.config,
		"PlanningEngine.new: dépendances manquantes"
	)
	return setmetatable({ _errors = deps.errors, _registry = deps.registry, _config = deps.config }, PlanningEngine)
end

-- Valeurs imposées par la difficulté / la durée / les quantités. Toujours bornées par le registre ;
-- une quantité explicite l'emporte sur la difficulté. Ne contient que des paramètres existants.
local DIFFICULTY = {
	["Difficulty:Easy"] = {
		Parkour = { maxGap = 3, hazardCount = 1 },
		Progression = { requiredPercent = 50 },
		Checkpoints = { count = 5 },
		Lives = { lives = 5 },
	},
	["Difficulty:Hard"] = {
		Parkour = { maxGap = 6, hazardCount = 8 },
		Progression = { requiredPercent = 100 },
		Checkpoints = { count = 1 },
		Lives = { lives = 2 },
	},
	["Length:Short"] = { Exploration = { mapSize = 96 }, Parkour = { platformCount = 5 }, Collectibles = { count = 5 } },
}
local QUANTITY_TARGETS = {
	platforms = { "Parkour", "platformCount" },
	collectibles = { "Collectibles", "count" },
	hazards = { "Parkour", "hazardCount" },
	checkpoints = { "Checkpoints", "count" },
	lives = { "Lives", "lives" },
	seconds = { "Timer", "parSeconds" },
}

function PlanningEngine:_paramOverrides(analysis, order, notes)
	local inPlan = {}
	for _, id in ipairs(order) do
		inPlan[id] = true
	end
	local out = {}
	local function set(mechId, param, value, why)
		if not inPlan[mechId] then
			return
		end
		local def = self._registry:Get(mechId)
		local spec = def and def.params[param]
		if not spec or spec.type ~= "number" then
			return
		end
		local clamped = math.floor(value + 0.5)
		if spec.min then
			clamped = math.max(spec.min, clamped)
		end
		if spec.max then
			clamped = math.min(spec.max, clamped)
		end
		out[mechId] = out[mechId] or {}
		out[mechId][param] = clamped
		table.insert(notes, ("Réglage %s.%s = %d (%s)."):format(mechId, param, clamped, why))
	end
	for _, c in ipairs(analysis.constraints or {}) do
		local rules = DIFFICULTY[c]
		if rules then
			for mechId, params in pairs(rules) do
				for param, value in pairs(params) do
					set(mechId, param, value, c)
				end
			end
		end
	end
	for key, value in pairs(analysis.quantities or {}) do
		local target = QUANTITY_TARGETS[key]
		if target then
			set(target[1], target[2], value, "quantité demandée")
		end
	end
	return out
end

function PlanningEngine:CreatePlan(analysis, mode)
	if type(analysis) ~= "table" or type(analysis.mechanics) ~= "table" then
		return nil, self._errors:Create(Code.Malformed, "Analyse invalide.", "PlanningEngine")
	end
	local isComplete = mode == Constants.Modes.CompleteGame
	if not isComplete and mode ~= Constants.Modes.CustomMechanic then
		return nil, self._errors:Create(Code.InvalidMode, "Mode inconnu : " .. tostring(mode), "PlanningEngine")
	end

	local notes = {}
	local requested = {}
	for _, m in ipairs(analysis.mechanics) do
		if self._registry:Has(m.id) then
			table.insert(requested, m.id)
		else
			table.insert(notes, "Mécanique ignorée (absente du registre) : " .. m.id)
		end
	end

	-- Base minimale jouable
	if isComplete then
		if #requested == 0 then
			requested = { "Exploration", "Collectibles" }
			table.insert(notes, "Aucune mécanique reconnue : base d'aventure par défaut (carte + objets).")
		end
		if not table.find(requested, "Progression") then
			table.insert(requested, "Progression")
			table.insert(
				notes,
				"Progression ajoutée par défaut : un jeu complet doit avoir un objectif et une victoire."
			)
		end
	elseif #requested == 0 then
		requested = { "Exploration" }
		table.insert(
			notes,
			"Mécanique non reconnue : seule une arène de test est prévue ; voir les propositions expérimentales."
		)
	end

	local resolved = self._registry:ResolveDependencies(requested)
	if #resolved.missing > 0 then
		local m = resolved.missing[1]
		return nil,
			self._errors:Create(
				Code.DependencyMissing,
				("%s dépend de %s (absent)"):format(m.node, m.requires),
				"PlanningEngine",
				m
			)
	end
	if resolved.cycle then
		return nil,
			self._errors:Create(
				Code.DependencyCycle,
				"Cycle : " .. table.concat(resolved.cycle, " -> "),
				"PlanningEngine"
			)
	end

	local order = resolved.order
	if #order > self._config.MaxMechanicsPerPlan then
		-- un préfixe de l'ordre topologique reste fermé par dépendances
		local kept = {}
		for i = 1, self._config.MaxMechanicsPerPlan do
			kept[i] = order[i]
		end
		table.insert(notes, ("Plan réduit à %d mécaniques (limite)."):format(self._config.MaxMechanicsPerPlan))
		order = kept
	end

	local steps = {}
	local unbuildable = 0
	for i, id in ipairs(order) do
		local def = self._registry:Get(id)
		local buildable = def.status == Constants.MechanicStatus.Implemented
		if not buildable then
			unbuildable += 1
			table.insert(
				notes,
				("%s est planifiée mais pas encore programmée : elle ne sera pas construite."):format(id)
			)
		end
		local name = id == "Exploration" and "Création de la carte" or ("Installation : " .. def.name)
		local criteria = { "Paramètres valides selon le registre" }
		for _, t in ipairs(def.tests) do
			table.insert(criteria, "Test : " .. t)
		end
		table.insert(steps, {
			id = "build_" .. id,
			name = name,
			kind = "build",
			mechanicId = id,
			buildable = buildable,
			order = i,
			successCriteria = criteria,
		})
	end
	table.insert(steps, {
		id = "tests",
		name = "Tests",
		kind = "test",
		successCriteria = { "Contrôles du QualityEngine exécutés", "Aucun contrôle en échec" },
	})
	table.insert(steps, {
		id = "save",
		name = "Sauvegarde",
		kind = "save",
		successCriteria = { "Projet enregistré avec un numéro de version" },
	})

	-- Réglages demandés dans la conversation : difficulté, durée, quantités explicites.
	local overrides = self:_paramOverrides(analysis, order, notes)

	-- Décor : première contrainte "Theme:X" (validée par GameBuilder, qui ignore un thème inconnu)
	local theme = nil
	for _, c in ipairs(analysis.constraints or {}) do
		local id = type(c) == "string" and c:match("^Theme:(%w+)$")
		if id then
			theme = id
			table.insert(notes, "Décor : " .. id .. ".")
			break
		end
	end

	local score = #order + 2 * #(analysis.unknownFeatures or {}) + unbuildable
	return {
		mode = mode,
		title = analysis.genre and ("Jeu " .. analysis.genre) or "Jeu généré",
		mechanics = order,
		steps = steps,
		complexity = analysis.complexity,
		complexityScore = score,
		notes = notes,
		paramOverrides = overrides,
		theme = theme,
	}
end

return PlanningEngine
