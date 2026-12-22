--!nonstrict
--[[
	MechanicRegistry — registre central des mécaniques de jeu.

	Ajouter une mécanique = ajouter une définition (voir Engines/Mechanics/*.lua) ; aucun code du
	noyau n'est modifié. Le statut décrit la réalité :
		Implemented  : un builder existe ET est enregistré auprès de GameBuilder
		Planned      : définie mais pas encore programmée (jamais construite)
		Experimental : issue de l'InnovationEngine, non validée
	Le registre ne vérifie pas lui-même l'existence du builder : GameBuilder:SyncStatuses() aligne
	les statuts sur les builders réellement enregistrés.

	API :
		MechanicRegistry.new(errorManager)
		:Register(def)                     -> (true) | (false, ErrorRecord)
		:RegisterMany(defs)                -> (true) | (false, { ErrorRecord })
		:Get(id) -> MechanicDef?   :Has(id)   :List(statusFilter?) -> { MechanicDef } (triées par id)
		:SetStatus(id, status)
		:Validate()                        -> (true) | (false, { ErrorRecord })   (dépendances/cycles)
		:ResolveDependencies(ids)          -> { order, missing, cycle }
		:GetKeywordCatalog()               -> { { id, keywords } }
		:ValidateParams(id, params?)       -> (sanitizedParams) | (nil, ErrorRecord)
]]

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local DependencyManager = require(script.Parent.Parent.CoreSystems.DependencyManager)
local Code = Constants.ErrorCode

local MechanicRegistry = {}
MechanicRegistry.__index = MechanicRegistry

local VALID_STATUS = {}
for _, s in pairs(Constants.MechanicStatus) do
	VALID_STATUS[s] = true
end

function MechanicRegistry.new(errorManager)
	return setmetatable({ _errors = errorManager, _defs = {} }, MechanicRegistry)
end

function MechanicRegistry:_err(code, message, context)
	return self._errors:Create(code, message, "MechanicRegistry", context)
end

local function checkDef(def)
	if type(def) ~= "table" then
		return "définition non table"
	end
	if type(def.id) ~= "string" or not def.id:match("^[A-Za-z][A-Za-z0-9_]*$") then
		return "id invalide"
	end
	if type(def.name) ~= "string" or def.name == "" then
		return "name manquant"
	end
	if type(def.description) ~= "string" then
		return "description manquante"
	end
	if type(def.version) ~= "string" or not def.version:match("^%d+%.%d+%.%d+$") then
		return "version invalide (attendu x.y.z)"
	end
	if type(def.params) ~= "table" then
		return "params manquant"
	end
	for pname, spec in pairs(def.params) do
		if type(spec) ~= "table" or type(spec.type) ~= "string" or spec.default == nil then
			return "param " .. tostring(pname) .. " : spec invalide"
		end
		if spec.type == "number" and spec.min and spec.max and (spec.default < spec.min or spec.default > spec.max) then
			return "param " .. tostring(pname) .. " : défaut hors bornes"
		end
	end
	if type(def.dependencies) ~= "table" or type(def.events) ~= "table" or type(def.tests) ~= "table" then
		return "dependencies/events/tests doivent être des tables"
	end
	if type(def.builder) ~= "string" or def.builder == "" then
		return "module responsable (builder) manquant"
	end
	if not VALID_STATUS[def.status] then
		return "statut invalide"
	end
	return nil
end

function MechanicRegistry:Register(def)
	local problem = checkDef(def)
	if problem then
		return false,
			self._errors:Create(
				Code.MechanicInvalid,
				"Mécanique invalide : " .. problem,
				"MechanicRegistry",
				{ id = type(def) == "table" and def.id or nil }
			)
	end
	if self._defs[def.id] then
		return false, self:_err(Code.MechanicDuplicate, "Mécanique déjà enregistrée : " .. def.id, { id = def.id })
	end
	-- copie défensive : le registre possède ses données
	local copy = table.clone(def)
	copy.keywords = def.keywords and table.clone(def.keywords) or {}
	self._defs[def.id] = copy
	return true
end

function MechanicRegistry:RegisterMany(defs)
	local errs = {}
	for _, def in ipairs(defs) do
		local ok, err = self:Register(def)
		if not ok then
			table.insert(errs, err)
		end
	end
	if #errs > 0 then
		return false, errs
	end
	return true
end

function MechanicRegistry:Get(id)
	return self._defs[id]
end

function MechanicRegistry:Has(id)
	return self._defs[id] ~= nil
end

function MechanicRegistry:List(statusFilter)
	local out = {}
	for _, def in pairs(self._defs) do
		if statusFilter == nil or def.status == statusFilter then
			table.insert(out, def)
		end
	end
	table.sort(out, function(a, b)
		return a.id < b.id
	end)
	return out
end

function MechanicRegistry:SetStatus(id, status)
	local def = self._defs[id]
	if def and VALID_STATUS[status] then
		def.status = status
		return true
	end
	return false
end

function MechanicRegistry:_graph()
	local graph = {}
	for id, def in pairs(self._defs) do
		graph[id] = def.dependencies
	end
	return graph
end

function MechanicRegistry:Validate()
	local result = DependencyManager.Resolve(self:_graph())
	local errs = {}
	for _, m in ipairs(result.missing) do
		table.insert(
			errs,
			self:_err(Code.DependencyMissing, ("%s dépend de %s (non enregistrée)"):format(m.node, m.requires), m)
		)
	end
	if result.cycle then
		table.insert(
			errs,
			self:_err(Code.DependencyCycle, "Cycle : " .. table.concat(result.cycle, " -> "), { cycle = result.cycle })
		)
	end
	if #errs > 0 then
		return false, errs
	end
	return true
end

function MechanicRegistry:ResolveDependencies(ids)
	return DependencyManager.Resolve(self:_graph(), ids)
end

function MechanicRegistry:GetKeywordCatalog()
	local out = {}
	for _, def in ipairs(self:List()) do
		table.insert(out, { id = def.id, keywords = def.keywords })
	end
	return out
end

function MechanicRegistry:ValidateParams(id, params)
	local def = self._defs[id]
	if not def then
		return nil, self:_err(Code.MechanicInvalid, "Mécanique inconnue : " .. tostring(id))
	end
	params = params or {}
	if type(params) ~= "table" then
		return nil, self:_err(Code.ParamInvalid, "params doit être une table", { id = id })
	end
	for name in pairs(params) do
		if def.params[name] == nil then
			return nil,
				self:_err(
					Code.ParamInvalid,
					("Paramètre non autorisé pour %s : %s"):format(id, tostring(name)),
					{ id = id, param = name }
				)
		end
	end
	local out = {}
	for name, spec in pairs(def.params) do
		local value = params[name]
		if value == nil then
			value = spec.default
		end
		if type(value) ~= spec.type then
			return nil,
				self:_err(
					Code.ParamInvalid,
					("%s.%s : type %s attendu"):format(id, name, spec.type),
					{ id = id, param = name }
				)
		end
		if spec.type == "number" then
			if value ~= value or value == math.huge or value == -math.huge then
				return nil,
					self:_err(
						Code.ParamInvalid,
						("%s.%s : nombre invalide"):format(id, name),
						{ id = id, param = name }
					)
			end
			if (spec.min and value < spec.min) or (spec.max and value > spec.max) then
				return nil,
					self:_err(
						Code.ParamInvalid,
						("%s.%s hors bornes [%s, %s]"):format(id, name, tostring(spec.min), tostring(spec.max)),
						{ id = id, param = name }
					)
			end
			if spec.integer and value % 1 ~= 0 then
				return nil,
					self:_err(
						Code.ParamInvalid,
						("%s.%s doit être entier"):format(id, name),
						{ id = id, param = name }
					)
			end
		elseif spec.type == "string" and spec.allowed then
			if not table.find(spec.allowed, value) then
				return nil,
					self:_err(
						Code.ParamInvalid,
						("%s.%s : valeur non autorisée"):format(id, name),
						{ id = id, param = name }
					)
			end
		end
		out[name] = value
	end
	return out
end

return MechanicRegistry
