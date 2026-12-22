--!nonstrict
--[[
	RepairEngine — corrections CONNUES et contrôlées.

	Chaque correction est associée à l'id d'un contrôle du QualityEngine. Le moteur :
	  1. reçoit le rapport d'échec,
	  2. prend un snapshot (dernière version avant correction),
	  3. applique au plus UNE fois chaque correction connue (pas de boucle, pas de réécriture libre),
	  4. relance le QualityEngine,
	  5. revient au snapshot si le résultat est PIRE qu'avant (plus d'échecs).
	Les échecs sans correction connue sont renvoyés tels quels (non réparés).

	Ajout d'une correction : :RegisterFix(checkId, description, fn)
		fn(ctx) -> (true) | (false, message)    ctx = { structure, buildResult, builder }

	API :
		RepairEngine.new({ errors, builder, quality })
		:Repair(report, structure, buildResult, plan) -> RepairResult
			RepairResult = { attempts = { {check, fix, ok, message} }, unrepaired = {checkId},
			                 rolledBack = boolean, report = QualityReport (après réparation) }
]]

local RepairEngine = {}
RepairEngine.__index = RepairEngine

function RepairEngine.new(deps)
	assert(
		type(deps) == "table" and deps.errors and deps.builder and deps.quality,
		"RepairEngine.new: dépendances manquantes"
	)
	local self = setmetatable(
		{ _errors = deps.errors, _builder = deps.builder, _quality = deps.quality, _fixes = {} },
		RepairEngine
	)

	self:RegisterFix("runtime_started", "Redémarrer le runtime", function(c)
		return c.builder:StartRuntime(c.buildResult)
	end)
	self:RegisterFix("no_scripts", "Supprimer les scripts non autorisés", function(c)
		for _, inst in ipairs(c.buildResult.container:GetDescendants()) do
			if inst:IsA("LuaSourceContainer") then
				inst:Destroy()
			end
		end
		return true
	end)
	self:RegisterFix("spawn_present", "Reconstruire le terrain", function(c)
		-- le départ et l'arrivée dépendent du terrain posé par-dessus la carte
		local ids = {}
		for _, m in ipairs(c.structure.mechanics) do
			table.insert(ids, m.id)
		end
		return c.builder:RebuildMechanics(c.structure, c.buildResult, ids)
	end)
	self:RegisterFix("platforms_reachable", "Reconstruire Parkour avec un écart réduit", function(c)
		-- tout ce qui est posé sur les plateformes est reconstruit avec elles
		return c.builder:RebuildMechanics(
			c.structure,
			c.buildResult,
			{ "Parkour", "Checkpoints", "Collectibles", "Progression" },
			{ Parkour = { maxGap = 3 } }
		)
	end)
	self:RegisterFix("collectibles_count", "Reconstruire Collectibles", function(c)
		return c.builder:RebuildMechanics(c.structure, c.buildResult, { "Collectibles" })
	end)
	self:RegisterFix("goal_present", "Reconstruire Progression", function(c)
		return c.builder:RebuildMechanics(c.structure, c.buildResult, { "Progression" })
	end)
	self:RegisterFix("victory_possible", "Reconstruire Progression", function(c)
		return c.builder:RebuildMechanics(c.structure, c.buildResult, { "Progression" })
	end)
	return self
end

function RepairEngine:RegisterFix(checkId, description, fn)
	self._fixes[checkId] = { description = description, fn = fn }
end

function RepairEngine:Repair(report, structure, buildResult, plan)
	local result = { attempts = {}, unrepaired = {}, rolledBack = false, report = report }
	if type(report) ~= "table" or report.passed or #report.failures == 0 then
		return result
	end

	local snapshot = self._builder:Snapshot(buildResult)
	local savedParams = {}
	for i, m in ipairs(structure.mechanics) do
		savedParams[i] = table.clone(m.params)
	end
	local before = #report.failures
	local applied = {}

	for _, failure in ipairs(report.failures) do
		local fix = self._fixes[failure.id]
		if not fix then
			table.insert(result.unrepaired, failure.id)
		elseif not applied[fix.description] then
			applied[fix.description] = true
			local ok, fixOk, message =
				pcall(fix.fn, { structure = structure, buildResult = buildResult, builder = self._builder })
			local success = ok and fixOk == true
			local text = not ok and tostring(fixOk) or (type(message) == "table" and message.message or message)
			table.insert(result.attempts, { check = failure.id, fix = fix.description, ok = success, message = text })
			if not success then
				table.insert(result.unrepaired, failure.id)
			end
		end
	end

	-- Nouvelle validation RÉELLE après correction
	local after = self._quality:Validate(structure, buildResult, plan)
	if #after.failures > before or not after.executed then
		local restored = self._builder:Restore(buildResult, snapshot)
		for i, m in ipairs(structure.mechanics) do
			m.params = savedParams[i] -- la structure redevient cohérente avec le snapshot
		end
		result.rolledBack = restored == true
		after = self._quality:Validate(structure, buildResult, plan)
	elseif snapshot then
		snapshot:Destroy()
	end
	result.report = after
	-- recalcule la liste des non-réparés d'après le rapport final
	result.unrepaired = {}
	for _, f in ipairs(after.failures) do
		table.insert(result.unrepaired, f.id)
	end
	return result
end

return RepairEngine
