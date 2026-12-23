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
local Recipes = require(script.Parent.Recipes)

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
		Enemies = { power = 1 },
		RisingLava = { speed = 5 },
		Race = { obstacleCount = 8 },
		Survival = { seconds = 45 },
		ColorParty = { rounds = 4 },
		Crumble = { layers = 3, back = 8 },
		GlassBridge = { rows = 5 },
		RedLight = { pace = 1 },
		Sweeper = { speed = 7 },
		Disasters = { power = 1 },
		Defense = { health = 15 },
		Farming = { goalPrice = 150 },
		Quiz = { answers = 4 },
		Delivery = { cars = 3 },
		Stealth = { guards = 3, speed = 32 },
		Football = { defenders = 1, keeper = 7 },
	},
	["Difficulty:Hard"] = {
		Parkour = { maxGap = 6, hazardCount = 8 },
		Progression = { requiredPercent = 100 },
		Checkpoints = { count = 1 },
		Lives = { lives = 2 },
		Enemies = { power = 3 },
		RisingLava = { speed = 12 },
		Race = { obstacleCount = 22 },
		Survival = { seconds = 120 },
		ColorParty = { rounds = 8 },
		Crumble = { layers = 1, back = 14 },
		GlassBridge = { rows = 10 },
		RedLight = { pace = 3 },
		Sweeper = { bars = 3, speed = 15 },
		Disasters = { power = 3 },
		Defense = { health = 6 },
		Farming = { goalPrice = 400 },
		Quiz = { answers = 8 },
		Delivery = { cars = 8, speed = 14 },
		Stealth = { guards = 8, speed = 52 },
		Football = { defenders = 3, keeper = 15 },
	},
	["Length:Short"] = {
		Exploration = { mapSize = 96 },
		Parkour = { platformCount = 8 },
		Collectibles = { count = 5 },
		Enemies = { waves = 1 },
		Maze = { size = 6 },
		Race = { lanes = 2 },
		Survival = { seconds = 40 },
		ColorParty = { rounds = 3 },
		GlassBridge = { rows = 5 },
		Farming = { goalPrice = 120 },
		Quiz = { answers = 3 },
		Delivery = { parcels = 3 },
		Football = { goals = 2 },
		Rooms = { rooms = 3 },
	},
	["Length:Long"] = {
		Exploration = { mapSize = 150 },
		Parkour = { platformCount = 30 },
		Checkpoints = { count = 7 },
		Collectibles = { count = 20 },
		Enemies = { count = 24, waves = 5 },
		Zombies = { count = 24 },
		Maze = { size = 11 },
		Race = { lanes = 5 },
		Survival = { seconds = 150 },
		ColorParty = { rounds = 9 },
		GlassBridge = { rows = 10 },
		Farming = { goalPrice = 500 },
		Quiz = { answers = 9 },
		Delivery = { parcels = 9 },
		Football = { goals = 6 },
		Rooms = { rooms = 5 },
	},
	["Twist:Boss"] = { Enemies = { boss = 1 } },
}
local QUANTITY_TARGETS = {
	platforms = { "Parkour", "platformCount" },
	collectibles = { "Collectibles", "count" },
	hazards = { "Parkour", "hazardCount" },
	enemies = { "Enemies", "count" },
	waves = { "Enemies", "waves" },
	checkpoints = { "Checkpoints", "count" },
	lives = { "Lives", "lives" },
	seconds = { "Timer", "parSeconds" },
	rounds = { "ColorParty", "rounds" },
	questions = { "Quiz", "answers" },
	goals = { "Football", "goals" },
	parcels = { "Delivery", "parcels" },
	guards = { "Stealth", "guards" },
	rooms = { "Rooms", "rooms" },
	plots = { "Farming", "plots" },
}

function PlanningEngine:_paramOverrides(analysis, order, notes, recipe)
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
		if why then
			table.insert(notes, ("Réglage %s.%s = %d (%s)."):format(mechId, param, clamped, why))
		end
	end
	for mechId, params in pairs(recipe and recipe.params or {}) do
		for param, value in pairs(params) do
			set(mechId, param, value)
		end
	end
	if recipe then
		self:_balance(analysis, inPlan, set, recipe)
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
		if key == "seconds" and inPlan.Survival then
			target = { "Survival", "seconds" }
		end
		if target then
			set(target[1], target[2], value, "quantité demandée")
		end
		if key == "enemies" then
			set("Zombies", "count", value, "quantité demandée")
		end
	end
	-- terrain de taille fixe : « court » joue sur la durée, pas sur la carte
	if recipe and (recipe.board or recipe.fixed or inPlan.Pets) then
		set("Exploration", "mapSize", math.max(recipe.params.Exploration.mapSize, inPlan.Pets and 120 or 0))
	end
	return out
end

-- Ajustements quand des idées se combinent : le jeu doit rester gagnable et cohérent.
function PlanningEngine:_balance(analysis, inPlan, set, recipe)
	if inPlan.Enemies and inPlan.Parkour then
		set("Parkour", "deadly", 0) -- les ennemis rôdent au sol : il doit être praticable
	end
	if inPlan.RisingLava then
		set("Enemies", "mustKill", 0) -- la lave recouvre les ennemis
	end
	if inPlan.Survival then
		set("Enemies", "mustKill", 0)
	end
	if inPlan.Race or inPlan.Shops then
		set("Enemies", "mustKill", 0) -- là, les ennemis gênent mais ne sont pas le but
	end
	for _, m in ipairs(analysis.mechanics) do
		if m.id == "Combat" then
			set("Combat", "armed", 1) -- « labyrinthe avec une épée »
		end
	end
	if recipe.board then
		return -- ces terrains ont leur propre but, toujours présent (Recipes.Requires)
	end
	if table.find(analysis.goals or {}, "ReachGoal") then
		set("Progression", "goalZone", 1)
	end
	-- sans arrivée, il faut un autre moyen de gagner
	if not (inPlan.Enemies or inPlan.Survival or inPlan.Shops) then
		set("Progression", "goalZone", 1)
	end
end

-- Recette + demandes du joueur - retraits. Renvoie la liste des mécaniques voulues.
function PlanningEngine:_fromRecipe(recipe, requested, analysis, notes)
	local excluded = {}
	for _, c in ipairs(analysis.constraints or {}) do
		local id = c:match("^Exclude:(%w+)$")
		if id then
			excluded[id] = true
		end
	end
	local function blocked(id)
		if excluded[id] then
			return true
		end
		local def = self._registry:Get(id)
		for _, dep in ipairs(def and def.dependencies or {}) do
			if blocked(dep) then
				return true
			end
		end
		return false
	end
	local out = {}
	local function add(id)
		if table.find(out, id) or not self._registry:Has(id) then
			return
		end
		if blocked(id) and not Recipes.Requires(recipe, id) then
			return
		end
		if id == "Survival" and not table.find(recipe.mechanics, id) and recipe.id ~= "arena" then
			return -- « obby de survie » : un parcours, sans compte à rebours à tenir
		end
		if Recipes.Refuses(recipe, id) then
			table.insert(notes, ("%s ne va pas avec ce genre de jeu (%s)."):format(id, recipe.label))
			return
		end
		table.insert(out, id)
	end
	for _, id in ipairs(recipe.mechanics) do
		add(id)
	end
	for _, id in ipairs(requested) do
		add(id)
	end
	local quantities = analysis.quantities or {}
	if quantities.seconds and not table.find(out, "Survival") then
		add("Timer")
	end
	if quantities.collectibles then
		add("Collectibles")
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

	-- Genre de mini-jeu : cité, sinon choisi d'après l'idée (jamais de question)
	local recipe = nil
	if isComplete and (analysis.recipe or analysis.seedText) then
		recipe = Recipes.Get(analysis.recipe) or Recipes.Fallback(analysis.seedText)
		requested = self:_fromRecipe(recipe, requested, analysis, notes)
		table.insert(notes, ("Genre : %s — %s."):format(recipe.label, recipe.pitch))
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
	local overrides = self:_paramOverrides(analysis, order, notes, recipe)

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

	if recipe and not theme then
		theme = Recipes.Theme(recipe, analysis.seedText)
	end

	local score = #order + 2 * #(analysis.unknownFeatures or {}) + unbuildable
	return {
		mode = mode,
		title = recipe and Recipes.Title(recipe, theme, analysis.seedText)
			or analysis.genre and ("Jeu " .. analysis.genre)
			or "Jeu généré",
		recipe = recipe and recipe.id,
		pitch = recipe and recipe.pitch,
		scenery = recipe ~= nil,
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
