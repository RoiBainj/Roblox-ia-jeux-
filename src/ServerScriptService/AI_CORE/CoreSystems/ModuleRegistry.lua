--!nonstrict
--[[
	ModuleRegistry — registre central des modules du AI CORE.

	Un module est enregistré avec un contrat (spec) :
		spec = {
			version = "1.0.0",
			requiredMethods = { "Analyze", ... },   -- vérifiées à l'enregistrement
			dependencies = { "OtherModuleName" },   -- noms d'autres modules du registre
			optional = false,
		}

	Seul le noyau détient le registre : les demandes utilisateur ne reçoivent jamais de module.

	API :
		ModuleRegistry.new(errorManager)
		:Register(name, module, spec?) -> (true) | (false, ErrorRecord)
		:Get(name)       -> module?    (nil si absent ou désactivé)
		:Has(name)       -> boolean
		:SetEnabled(name, enabled)
		:IsEnabled(name) -> boolean
		:List()          -> { { name, version, enabled, optional } }
		:ValidateAll(requiredNames) -> (true) | (false, { ErrorRecord })
		:InitializeAll(orderedNames) -> (true) | (false, ErrorRecord)   (appelle module:Init() si présent)
]]

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Code = Constants.ErrorCode

local ModuleRegistry = {}
ModuleRegistry.__index = ModuleRegistry

function ModuleRegistry.new(errorManager)
	return setmetatable({ _errors = errorManager, _modules = {} }, ModuleRegistry)
end

function ModuleRegistry:Register(name, module, spec)
	spec = spec or {}
	if type(name) ~= "string" or name == "" then
		return false, self._errors:Create(Code.ModuleInvalid, "Nom de module invalide.", "ModuleRegistry")
	end
	if module == nil or (type(module) ~= "table" and type(module) ~= "userdata") then
		return false,
			self._errors:Create(Code.ModuleInvalid, name .. " n'est pas une table de module.", "ModuleRegistry")
	end
	if self._modules[name] then
		return false, self._errors:Create(Code.ModuleInvalid, name .. " est déjà enregistré.", "ModuleRegistry")
	end
	for _, method in ipairs(spec.requiredMethods or {}) do
		if type(module[method]) ~= "function" then
			return false,
				self._errors:Create(
					Code.ModuleInvalid,
					("%s : méthode requise absente : %s"):format(tostring(name), method),
					"ModuleRegistry",
					{ module = name, method = method }
				)
		end
	end
	self._modules[name] = {
		module = module,
		version = spec.version or "0.0.0",
		dependencies = spec.dependencies or {},
		optional = spec.optional == true,
		enabled = true,
	}
	return true
end

function ModuleRegistry:Get(name)
	local entry = self._modules[name]
	if entry and entry.enabled then
		return entry.module
	end
	return nil
end

function ModuleRegistry:Has(name)
	return self._modules[name] ~= nil
end

function ModuleRegistry:SetEnabled(name, enabled)
	local entry = self._modules[name]
	if entry then
		entry.enabled = enabled == true
	end
end

function ModuleRegistry:IsEnabled(name)
	local entry = self._modules[name]
	return entry ~= nil and entry.enabled
end

function ModuleRegistry:GetDependencies(name)
	local entry = self._modules[name]
	return entry and entry.dependencies or {}
end

function ModuleRegistry:List()
	local out = {}
	for name, entry in pairs(self._modules) do
		table.insert(out, { name = name, version = entry.version, enabled = entry.enabled, optional = entry.optional })
	end
	table.sort(out, function(a, b)
		return a.name < b.name
	end)
	return out
end

function ModuleRegistry:ValidateAll(requiredNames)
	local errs = {}
	for _, name in ipairs(requiredNames) do
		if not self:IsEnabled(name) then
			table.insert(
				errs,
				self._errors:Create(
					Code.ModuleMissing,
					"Module requis absent ou désactivé : " .. name,
					"ModuleRegistry",
					{ module = name }
				)
			)
		end
	end
	if #errs > 0 then
		return false, errs
	end
	return true
end

function ModuleRegistry:InitializeAll(orderedNames)
	for _, name in ipairs(orderedNames) do
		local entry = self._modules[name]
		if entry and entry.enabled and type(entry.module.Init) == "function" then
			local ok, err = pcall(entry.module.Init, entry.module)
			if not ok then
				return false,
					self._errors:Create(
						Code.ModuleInvalid,
						("Init de %s a échoué : %s"):format(name, tostring(err)),
						"ModuleRegistry",
						{ module = name }
					)
			end
		end
	end
	return true
end

return ModuleRegistry
