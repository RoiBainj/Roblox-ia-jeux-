--!nonstrict
--[[
	Bootstrap — assemble toutes les dépendances du AI CORE (aucune logique métier).

	Bootstrap.build(overrides?) -> { core, deps, errors }
		overrides.config   : table partielle fusionnée avec Config
		overrides.parent   : Instance parente des jeux générés (défaut : workspace)
		overrides.omit     : { NomDeModule = true } pour construire un Core SANS ce module (tests)
		overrides.dataStoreService : service de stockage de remplacement (tests)
		overrides.idGenerator, overrides.clock : remplacements (tests)
		overrides.hub      : HubManager (les jeux sont alors construits dans la base de leur créateur)

	Ajout d'une mécanique : déposer un ModuleScript de définitions dans Engines/Mechanics/ et, si elle
	est programmée, un builder dans Engines/Builders/ portant le même nom que son id. Rien d'autre.
]]

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local DefaultConfig = require(Shared:WaitForChild("Config"))
local AIProfilesData = require(Shared:WaitForChild("AIProfiles"))

local Systems = script.Parent.CoreSystems
local Engines = script.Parent.Engines

local Bootstrap = {}

local function merge(base, override)
	local out = table.clone(base)
	for k, v in pairs(override or {}) do
		out[k] = v
	end
	return out
end

function Bootstrap.build(overrides)
	overrides = overrides or {}
	local omit = overrides.omit or {}
	local config = merge(DefaultConfig, overrides.config)
	local clock = overrides.clock

	local errors = require(Systems.ErrorManager).new(clock)
	local states = require(Systems.StateManager).new(errors, clock)
	local requests = require(Systems.RequestManager).new({
		config = config,
		errors = errors,
		states = states,
		clock = clock,
		idGenerator = overrides.idGenerator,
	})
	local pipeline =
		require(Systems.PipelineManager).new({ errors = errors, states = states, config = config, clock = clock })

	-- Registre de mécaniques : toutes les définitions déposées dans Engines/Mechanics
	local registry = require(Engines.MechanicRegistry).new(errors)
	for _, child in ipairs(Engines.Mechanics:GetChildren()) do
		if child:IsA("ModuleScript") then
			local ok, defs = pcall(require, child)
			if ok and type(defs) == "table" then
				registry:RegisterMany(defs)
			else
				errors:Create(
					"MODULE_INVALID",
					"Définitions illisibles : " .. child.Name .. " : " .. tostring(defs),
					"Bootstrap"
				)
			end
		end
	end

	local runtime = require(script.Parent.Runtime.AdventureRuntime)
	local builder = require(Engines.GameBuilder).new({
		errors = errors,
		registry = registry,
		config = config,
		parent = overrides.parent,
		runtime = runtime,
	})
	for _, child in ipairs(Engines.Builders:GetChildren()) do
		if child:IsA("ModuleScript") and child.Name:sub(1, 1) ~= "_" then
			local ok, mod = pcall(require, child)
			if ok then
				builder:RegisterBuilder(child.Name, mod)
			else
				errors:Create(
					"MODULE_INVALID",
					"Builder illisible : " .. child.Name .. " : " .. tostring(mod),
					"Bootstrap"
				)
			end
		end
	end
	builder:SyncStatuses()

	local promptEngine = require(Engines.PromptEngine).new(errors)
	local saveManager = require(script.Parent.Storage.SaveManager).new({
		errors = errors,
		config = config,
		dataStoreService = overrides.dataStoreService,
		clock = clock,
	})
	local providers = require(script.Parent.AI.ProviderManager).new(errors)
	local quality = require(Engines.QualityEngine).new({ errors = errors, registry = registry })
	local deps = {
		ErrorManager = errors,
		StateManager = states,
		RequestManager = requests,
		PipelineManager = pipeline,
		MechanicRegistry = registry,
		PromptEngine = promptEngine,
		PlanningEngine = require(Engines.PlanningEngine).new({ errors = errors, registry = registry, config = config }),
		AIProfileManager = require(script.Parent.AI.AIProfileManager).new({
			profiles = AIProfilesData,
			errors = errors,
			providers = providers,
			config = config,
		}),
		ProviderManager = providers,
		GameBuilder = builder,
		QualityEngine = quality,
		InnovationEngine = require(Engines.InnovationEngine).new({ errors = errors, registry = registry }),
		RepairEngine = require(Engines.RepairEngine).new({ errors = errors, builder = builder, quality = quality }),
		SaveManager = saveManager,
		ConversationManager = require(Systems.ConversationManager).new({
			errors = errors,
			config = config,
			promptEngine = promptEngine,
			registry = registry,
			save = (not omit.SaveManager) and saveManager or nil,
			clock = clock,
		}),
	}
	if overrides.hub then
		deps.HubManager = overrides.hub -- bases du hub (créé par init.server ; absent dans la plupart des tests)
	end
	for name in pairs(omit) do
		deps[name] = nil
	end

	local core = require(script.Parent.Core).new(deps, config)
	return { core = core, deps = deps, errors = errors, config = config }
end

return Bootstrap
