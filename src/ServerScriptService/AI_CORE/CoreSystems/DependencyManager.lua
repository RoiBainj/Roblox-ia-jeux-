--!nonstrict
--[[
	DependencyManager — graphe de dépendances (modules du noyau ET mécaniques de jeu).

	Fonction pure (sans état) :
		DependencyManager.Resolve(graph, roots?) -> { order: {string}, missing: { {node, requires} }, cycle: {string}? }
			graph = { [nodeName] = { requiredNodeName, ... } }
			order = ordre topologique (dépendances d'abord), déterministe (tri alphabétique à égalité).
			roots = si fourni, seuls ces nœuds et leurs dépendances transitives sont résolus.

	Instance :
		DependencyManager.new(errorManager)
		:Add(name, requires)
		:Validate()  -> (true) | (false, { ErrorRecord })
		:GetOrder()  -> ({string}) | (nil, { ErrorRecord })
]]

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))

local DependencyManager = {}
DependencyManager.__index = DependencyManager

function DependencyManager.Resolve(graph, roots)
	local order, missing = {}, {}
	local state = {} -- nil = non visité, 1 = en cours, 2 = terminé
	local cycle = nil
	local stack = {}

	local function visit(name)
		if cycle then
			return
		end
		if state[name] == 2 then
			return
		end
		if state[name] == 1 then
			-- reconstruit le cycle à partir de la pile
			local c = {}
			local started = false
			for _, n in ipairs(stack) do
				if n == name then
					started = true
				end
				if started then
					table.insert(c, n)
				end
			end
			table.insert(c, name)
			cycle = c
			return
		end
		state[name] = 1
		table.insert(stack, name)
		local requires = graph[name] or {}
		local sorted = table.clone(requires)
		table.sort(sorted)
		for _, dep in ipairs(sorted) do
			if graph[dep] == nil then
				table.insert(missing, { node = name, requires = dep })
			else
				visit(dep)
			end
		end
		table.remove(stack)
		state[name] = 2
		table.insert(order, name)
	end

	local starts = {}
	if roots then
		for _, r in ipairs(roots) do
			if graph[r] == nil then
				table.insert(missing, { node = "<root>", requires = r })
			else
				table.insert(starts, r)
			end
		end
	else
		for name in pairs(graph) do
			table.insert(starts, name)
		end
		table.sort(starts)
	end
	for _, name in ipairs(starts) do
		visit(name)
	end
	return { order = order, missing = missing, cycle = cycle }
end

function DependencyManager.new(errorManager)
	return setmetatable({ _errors = errorManager, _graph = {} }, DependencyManager)
end

function DependencyManager:Add(name, requires)
	self._graph[name] = requires or {}
end

function DependencyManager:_analyse()
	local result = DependencyManager.Resolve(self._graph)
	local errs = {}
	for _, m in ipairs(result.missing) do
		table.insert(
			errs,
			self._errors:Create(
				Constants.ErrorCode.DependencyMissing,
				("%s requiert %s, qui est absent."):format(m.node, m.requires),
				"DependencyManager",
				{ node = m.node, requires = m.requires }
			)
		)
	end
	if result.cycle then
		table.insert(
			errs,
			self._errors:Create(
				Constants.ErrorCode.DependencyCycle,
				"Cycle de dépendances : " .. table.concat(result.cycle, " -> "),
				"DependencyManager",
				{ cycle = result.cycle }
			)
		)
	end
	return result, errs
end

function DependencyManager:Validate()
	local _, errs = self:_analyse()
	if #errs > 0 then
		return false, errs
	end
	return true
end

function DependencyManager:GetOrder()
	local result, errs = self:_analyse()
	if #errs > 0 then
		return nil, errs
	end
	return result.order
end

return DependencyManager
