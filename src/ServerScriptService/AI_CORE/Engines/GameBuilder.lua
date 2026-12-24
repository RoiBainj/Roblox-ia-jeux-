--!nonstrict
--[[
	GameBuilder — construit un jeu à partir d'un plan, via des CONSTRUCTEURS CONTRÔLÉS.

	Sécurité : aucun code n'est généré ni exécuté à partir du texte utilisateur. Les builders sont
	des modules écrits à l'avance (Engines/Builders/*), enregistrés par id de mécanique, qui
	reçoivent uniquement des paramètres validés par MechanicRegistry. Le comportement en jeu est
	fourni par le module Runtime pré-écrit (pas de Script créé à l'exécution).

	Builder = {
		phase = number?,   -- ordre de construction (1 = d'abord). Défaut 5.
		Build = function(ctx, params) -> (true) | (false, message)
	}
	ctx = { container, state, random, requestId, registry }   (state partagé entre builders)

	API :
		GameBuilder.new({ errors, registry, config, parent?, runtime? })
		:RegisterBuilder(mechanicId, builder) -> (true) | (false, ErrorRecord)
		:HasBuilder(id) / :SyncStatuses()
		:CreateStructure(plan, requestId, overrides?) -> (Structure) | (nil, ErrorRecord)
		:Build(structure)                -> (BuildResult) | (nil, ErrorRecord)
		:RebuildMechanics(structure, buildResult, ids, paramOverrides?) -> (true) | (false, ErrorRecord)
		:StartRuntime(buildResult)       -> (true) | (false, ErrorRecord)
		:Snapshot(buildResult) / :Restore(buildResult, snapshot)
		:Cleanup(requestId)
		:ResetPlayer(player)             -> nombre de parties relancées pour ce joueur (bouton « Rejouer »)
		:JoinPlayer(player, ownerUserId) -> (true) | (false, message)   rejoindre le jeu d'une base
		:LeavePlayer(player)             -> boolean

	Position : le jeu est construit autour de l'origine puis déplacé d'un bloc vers structure.origin
	({ x, y, z }, la base de son créateur dans le hub). Le container est un Model pour pouvoir
	être déplacé ; ses pièces gardent leurs positions relatives (les contrôles qualité aussi).

	Décor : si le plan a un thème (plan.theme), il est appliqué après les builders (Themes.Apply) ;
	il ne change que couleurs et matériaux.
]]

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Code = Constants.ErrorCode
local Extras = require(script.Parent.Extras)
local ModelBoost = require(script.Parent.ModelBoost)
local Scenery = require(script.Parent.Scenery)
local Themes = require(script.Parent.Themes)

local GameBuilder = {}
GameBuilder.__index = GameBuilder

local function originCFrame(origin)
	if
		type(origin) == "table"
		and type(origin.x) == "number"
		and type(origin.y) == "number"
		and type(origin.z) == "number"
	then
		return CFrame.new(origin.x, origin.y, origin.z)
	end
	return nil
end

local function hashString(s: string): number
	local h = 5381
	for i = 1, #s do
		h = (h * 33 + s:byte(i)) % 2147483647
	end
	return h
end

function GameBuilder.new(deps)
	assert(
		type(deps) == "table" and deps.errors and deps.registry and deps.config,
		"GameBuilder.new: dépendances manquantes"
	)
	return setmetatable({
		_errors = deps.errors,
		_registry = deps.registry,
		_config = deps.config,
		_parent = deps.parent or workspace,
		_runtime = deps.runtime,
		_builders = {},
		_stops = {}, -- [requestId] = fonction d'arrêt du runtime
	}, GameBuilder)
end

function GameBuilder:RegisterBuilder(mechanicId, builder)
	if type(mechanicId) ~= "string" or type(builder) ~= "table" or type(builder.Build) ~= "function" then
		return false,
			self._errors:Create(Code.ModuleInvalid, "Builder invalide pour " .. tostring(mechanicId), "GameBuilder")
	end
	if self._builders[mechanicId] then
		return false,
			self._errors:Create(Code.ModuleInvalid, "Builder déjà enregistré : " .. mechanicId, "GameBuilder")
	end
	self._builders[mechanicId] = builder
	return true
end

function GameBuilder:HasBuilder(id)
	return self._builders[id] ~= nil
end

function GameBuilder:SyncStatuses()
	for _, def in ipairs(self._registry:List()) do
		if def.status == Constants.MechanicStatus.Implemented and not self._builders[def.id] then
			self._registry:SetStatus(def.id, Constants.MechanicStatus.Planned)
		elseif def.status == Constants.MechanicStatus.Planned and self._builders[def.id] then
			self._registry:SetStatus(def.id, Constants.MechanicStatus.Implemented)
		end
	end
end

function GameBuilder:CreateStructure(plan, requestId, overrides)
	if type(plan) ~= "table" or type(plan.mechanics) ~= "table" or type(requestId) ~= "string" then
		return nil, self._errors:Create(Code.Malformed, "Plan ou requestId invalide.", "GameBuilder")
	end
	overrides = overrides or {}
	local mechanics = {}
	for _, id in ipairs(plan.mechanics) do
		local def = self._registry:Get(id)
		if not def then
			return nil, self._errors:Create(Code.MechanicInvalid, "Mécanique inconnue : " .. id, "GameBuilder")
		end
		local params, err = self._registry:ValidateParams(id, overrides[id])
		if not params then
			return nil, err
		end
		table.insert(mechanics, {
			id = id,
			params = params,
			status = def.status,
			buildable = def.status == Constants.MechanicStatus.Implemented and self._builders[id] ~= nil,
		})
	end
	local theme = (type(plan.theme) == "string" and Themes.Get(plan.theme)) and plan.theme or nil
	return {
		requestId = requestId,
		title = plan.title,
		mechanics = mechanics,
		seed = hashString(requestId),
		theme = theme,
		scenery = plan.scenery == true, -- végétation et rochers autour (absent des anciens jeux)
		origin = nil,
	}
end

function GameBuilder:_root()
	local name = self._config.GeneratedContainerName
	local root = self._parent:FindFirstChild(name)
	if not root then
		root = Instance.new("Folder")
		root.Name = name
		root.Parent = self._parent
	end
	return root
end

function GameBuilder:_sortedBuildable(structure, onlyIds)
	local list = {}
	for index, m in ipairs(structure.mechanics) do
		if m.buildable and (onlyIds == nil or table.find(onlyIds, m.id)) then
			table.insert(list, { m = m, index = index, phase = self._builders[m.id].phase or 5 })
		end
	end
	table.sort(list, function(a, b)
		if a.phase ~= b.phase then
			return a.phase < b.phase
		end
		return a.index < b.index
	end)
	return list
end

function GameBuilder:_runBuilder(ctx, m)
	local ok, result, message = pcall(self._builders[m.id].Build, ctx, m.params)
	if not ok then
		return false, tostring(result)
	end
	if result ~= true then
		return false, tostring(message or "le builder a refusé la construction")
	end
	return true
end

-- étoiles bonus, trampolines et pouvoirs, posés dans tous les jeux (jeu à l'origine)
function GameBuilder:_applyExtras(container, state, structure)
	local ok, err = pcall(Extras.Apply, {
		container = container,
		state = state,
		random = Random.new(structure.seed + hashString("Extras")),
	})
	if not ok then
		warn("[AI_CORE] Bonus non posés : " .. tostring(err)) -- le jeu reste jouable sans eux
	end
	ok, err = pcall(ModelBoost.decorate, {
		container = container,
		state = state,
		random = Random.new(structure.seed + hashString("ModelBoost")),
		tier = structure.modelTier,
		theme = structure.theme,
	})
	if not ok then
		warn("[AI_CORE] Décor du modèle IA non posé : " .. tostring(err))
	end
end

function GameBuilder:Build(structure)
	if type(structure) ~= "table" or type(structure.mechanics) ~= "table" then
		return nil, self._errors:Create(Code.Malformed, "Structure invalide.", "GameBuilder")
	end
	self:Cleanup(structure.requestId) -- idempotent : permet la reprise
	-- un joueur n'a qu'un jeu actif : la version précédente (modification par la conversation)
	-- est retirée, sinon les deux jeux se superposent au même endroit. Ceux qui y jouaient
	-- rejoignent automatiquement la nouvelle version.
	local carried = {}
	if structure.userId then
		local root = self._parent:FindFirstChild(self._config.GeneratedContainerName)
		for _, old in ipairs(root and root:GetChildren() or {}) do
			if old:GetAttribute("AIC_UserId") == structure.userId and old.Name ~= structure.requestId then
				if self._runtime and type(self._runtime.PlayersIn) == "function" then
					for _, p in ipairs(self._runtime.PlayersIn(old)) do
						table.insert(carried, p)
					end
				end
				self:Cleanup(old.Name)
			end
		end
	end

	local container = Instance.new("Model")
	container.Name = structure.requestId
	container:SetAttribute("AIC_RequestId", structure.requestId)
	container:SetAttribute("AIC_UserId", structure.userId)
	container:SetAttribute("AIC_Title", structure.title)
	container:SetAttribute("AIC_GameKey", tostring(structure.seed)) -- le même à chaque reconstruction
	container.Parent = self:_root()

	local state = {}
	local built, skipped = {}, {}
	for _, m in ipairs(structure.mechanics) do
		if not m.buildable then
			table.insert(skipped, { id = m.id, reason = ("statut %s : aucun builder programmé"):format(m.status) })
		end
	end

	for _, entry in ipairs(self:_sortedBuildable(structure)) do
		local ctx = {
			container = container,
			state = state,
			random = Random.new(structure.seed + hashString(entry.m.id)),
			requestId = structure.requestId,
			registry = self._registry,
		}
		local ok, message = self:_runBuilder(ctx, entry.m)
		if not ok then
			container:Destroy()
			return nil,
				self._errors:Create(
					Code.BuildFailed,
					("Construction de %s échouée : %s"):format(entry.m.id, message),
					"GameBuilder",
					{ mechanic = entry.m.id }
				)
		end
		table.insert(built, entry.m.id)
	end

	self:_applyExtras(container, state, structure)
	if structure.scenery then
		local decorated, why =
			pcall(Scenery.Apply, container, state, structure.theme, Random.new(structure.seed + hashString("Scenery")))
		if not decorated then
			warn("[AI_CORE] Décor non posé : " .. tostring(why)) -- le jeu reste jouable sans lui
		end
	end
	if structure.theme then
		Themes.Apply(container, structure.theme)
	end
	self:_place(container, structure)

	local result = { container = container, built = built, skipped = skipped, state = state, runtimeStarted = false }
	local started, err = self:StartRuntime(result)
	if not started and err and self._runtime then
		-- l'absence de runtime n'annule pas la construction ; le QualityEngine le signalera
		result.runtimeError = err.message
	end
	if started and #carried > 0 and type(self._runtime.JoinPlayer) == "function" then
		for _, p in ipairs(carried) do
			pcall(self._runtime.JoinPlayer, container, p)
		end
	end
	return result
end

-- Déplace le jeu construit autour de l'origine vers sa base (structure.origin).
function GameBuilder:_place(container, structure)
	local target = originCFrame(structure.origin)
	container.WorldPivot = CFrame.new()
	if target then
		container:PivotTo(target)
	end
	container:SetAttribute("AIC_Origin", target and target.Position or Vector3.zero)
end

function GameBuilder:StartRuntime(buildResult)
	if not self._runtime then
		return false, self._errors:Create(Code.ModuleMissing, "Aucun runtime configuré.", "GameBuilder")
	end
	local requestId = buildResult.container:GetAttribute("AIC_RequestId")
	if self._stops[requestId] then
		pcall(self._stops[requestId])
		self._stops[requestId] = nil
	end
	local ok, stop, message = pcall(self._runtime.Start, buildResult.container)
	if not ok or type(stop) ~= "function" then
		return false,
			self._errors:Create(
				Code.BuildFailed,
				"Runtime non démarré : " .. tostring(ok and message or stop),
				"GameBuilder"
			)
	end
	self._stops[requestId] = stop
	buildResult.runtimeStarted = true
	return true
end

function GameBuilder:RebuildMechanics(structure, buildResult, ids, paramOverrides)
	paramOverrides = paramOverrides or {}
	local list = self:_sortedBuildable(structure, ids)
	for _, entry in ipairs(list) do
		-- retire uniquement ce que cette mécanique avait créé
		for _, inst in ipairs(buildResult.container:GetChildren()) do
			if inst:GetAttribute("AIC_Mechanic") == entry.m.id then
				inst:Destroy()
			end
		end
		-- les builders travaillent autour de l'origine : on ramène le jeu, on reconstruit, on le replace
		buildResult.container:PivotTo(CFrame.new())
		local params = entry.m.params
		if paramOverrides[entry.m.id] then
			local merged = table.clone(params)
			for k, v in pairs(paramOverrides[entry.m.id]) do
				merged[k] = v
			end
			local valid, err = self._registry:ValidateParams(entry.m.id, merged)
			if not valid then
				return false, err
			end
			entry.m.params = valid -- la structure reflète la correction
			params = valid
		end
		local ctx = {
			container = buildResult.container,
			state = buildResult.state,
			random = Random.new(structure.seed + hashString(entry.m.id)),
			requestId = structure.requestId,
			registry = self._registry,
		}
		local ok, message = self:_runBuilder(ctx, entry.m)
		self:_place(buildResult.container, structure)
		if not ok then
			return false,
				self._errors:Create(
					Code.BuildFailed,
					("Reconstruction de %s échouée : %s"):format(entry.m.id, message),
					"GameBuilder"
				)
		end
	end
	-- le parcours a pu changer : les bonus suivent les plateformes
	buildResult.container:PivotTo(CFrame.new())
	self:_applyExtras(buildResult.container, buildResult.state, structure)
	self:_place(buildResult.container, structure)
	if structure.theme then
		Themes.Apply(buildResult.container, structure.theme)
	end
	return self:StartRuntime(buildResult)
end

function GameBuilder:Snapshot(buildResult)
	local ok, clone = pcall(function()
		return buildResult.container:Clone()
	end)
	if not ok or not clone then
		return nil
	end
	return clone
end

function GameBuilder:Restore(buildResult, snapshot)
	if not snapshot then
		return false, self._errors:Create(Code.RepairFailed, "Aucun snapshot à restaurer.", "GameBuilder")
	end
	local requestId = buildResult.container:GetAttribute("AIC_RequestId")
	if self._stops[requestId] then
		pcall(self._stops[requestId])
		self._stops[requestId] = nil
	end
	local parent = buildResult.container.Parent
	buildResult.container:Destroy()
	local restored = snapshot:Clone()
	restored.Parent = parent
	buildResult.container = restored
	return self:StartRuntime(buildResult)
end

function GameBuilder:ResetPlayer(player)
	if not self._runtime or type(self._runtime.ResetPlayer) ~= "function" then
		return 0
	end
	local ok, count = pcall(self._runtime.ResetPlayer, player)
	return ok and count or 0
end

function GameBuilder:_containerOf(ownerUserId)
	local root = self._parent:FindFirstChild(self._config.GeneratedContainerName)
	for _, c in ipairs(root and root:GetChildren() or {}) do
		if c:GetAttribute("AIC_UserId") == ownerUserId and c:GetAttribute("AIC_RuntimeStarted") == true then
			return c
		end
	end
	return nil
end

function GameBuilder:JoinPlayer(player, ownerUserId)
	local container = self:_containerOf(ownerUserId)
	if not container then
		return false, "Ce joueur n'a pas encore créé de jeu."
	end
	if not self._runtime or type(self._runtime.JoinPlayer) ~= "function" then
		return false, "Runtime indisponible."
	end
	return self._runtime.JoinPlayer(container, player)
end

-- demande du jeu en marche de ce créateur, ou nil
function GameBuilder:GameOf(ownerUserId)
	local container = self:_containerOf(ownerUserId)
	return container and container.Name or nil
end

-- joueurs dans le jeu de ce créateur (liste vide sans jeu)
function GameBuilder:PlayersOf(ownerUserId)
	local container = self:_containerOf(ownerUserId)
	if not container or not self._runtime or type(self._runtime.PlayersIn) ~= "function" then
		return {}
	end
	return self._runtime.PlayersIn(container)
end

function GameBuilder:LeavePlayer(player)
	if not self._runtime or type(self._runtime.LeavePlayer) ~= "function" then
		return false
	end
	return self._runtime.LeavePlayer(player)
end

function GameBuilder:Cleanup(requestId)
	if self._stops[requestId] then
		pcall(self._stops[requestId])
		self._stops[requestId] = nil
	end
	local root = self._parent:FindFirstChild(self._config.GeneratedContainerName)
	local old = root and root:FindFirstChild(requestId)
	if old then
		old:Destroy()
		return true
	end
	return false
end

return GameBuilder
