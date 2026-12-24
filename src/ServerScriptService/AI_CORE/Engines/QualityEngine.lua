--!nonstrict
--[[
	QualityEngine — contrôle réel du résultat construit.

	Chaque contrôle inspecte les Instances effectivement présentes (rien n'est "supposé réussi").
	`report.executed` vaut true seulement si les contrôles ont réellement tourné.
	Ce moteur vérifie la STRUCTURE et les règles de jouabilité statiques. Il ne remplace pas un
	test de jeu réel dans Roblox (mouvement du personnage, collisions fines, réseau).

	Un contrôle a la forme : function(ctx) -> (passed: boolean, details: string?)
		ctx = { structure, buildResult, plan, registry }
	Extensible : :RegisterCheck(id, name, fn).

	API :
		QualityEngine.new({ errors, registry })
		:RegisterCheck(id, name, fn)
		:Validate(structure, buildResult, plan) -> QualityReport
]]

local CollectionService = game:GetService("CollectionService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Tags = Constants.Tags

local MAX_JUMP_GAP = 7 -- studs ; saut standard Roblox ≈ 8 en horizontal
local MAX_RISE = 3 -- studs ; saut standard ≈ 7 en hauteur, marge de sécurité

local QualityEngine = {}
QualityEngine.__index = QualityEngine

local function builtSet(buildResult)
	local set = {}
	for _, id in ipairs(buildResult.built) do
		set[id] = true
	end
	return set
end

local function taggedIn(container, tag)
	local out = {}
	for _, inst in ipairs(CollectionService:GetTagged(tag)) do
		if inst:IsDescendantOf(container) then
			table.insert(out, inst)
		end
	end
	return out
end

local function paramsOf(structure, id)
	for _, m in ipairs(structure.mechanics) do
		if m.id == id then
			return m.params
		end
	end
	return nil
end

local function defaultChecks()
	return {
		{
			id = "container_exists",
			name = "Le jeu existe dans le DataModel",
			fn = function(c)
				local container = c.buildResult.container
				if typeof(container) == "Instance" and container:IsDescendantOf(game) then
					return true
				end
				return false, "container absent ou détruit"
			end,
		},
		{
			id = "params_valid",
			name = "Paramètres conformes au registre",
			fn = function(c)
				for _, m in ipairs(c.structure.mechanics) do
					local ok, err = c.registry:ValidateParams(m.id, m.params)
					if not ok then
						return false, err.message
					end
				end
				return true
			end,
		},
		{
			id = "no_scripts",
			name = "Aucun script dans le jeu généré",
			fn = function(c)
				for _, inst in ipairs(c.buildResult.container:GetDescendants()) do
					if inst:IsA("LuaSourceContainer") then
						return false, "script interdit : " .. inst:GetFullName()
					end
				end
				return true
			end,
		},
		{
			id = "dependencies_built",
			name = "Dépendances des mécaniques construites",
			fn = function(c)
				local built = builtSet(c.buildResult)
				for id in pairs(built) do
					local def = c.registry:Get(id)
					for _, dep in ipairs(def and def.dependencies or {}) do
						if not built[dep] then
							return false, ("%s requiert %s qui n'est pas construit"):format(id, dep)
						end
					end
				end
				return true
			end,
		},
		{
			id = "plan_coverage",
			name = "Chaque mécanique du plan est construite ou déclarée non construite",
			fn = function(c)
				local built = builtSet(c.buildResult)
				local skipped = {}
				for _, s in ipairs(c.buildResult.skipped) do
					skipped[s.id] = true
				end
				for _, id in ipairs(c.plan.mechanics) do
					if not built[id] and not skipped[id] then
						return false, id .. " ni construite ni déclarée non construite"
					end
				end
				return true
			end,
		},
		{
			id = "spawn_present",
			name = "Point d'apparition présent",
			applies = function(c)
				return builtSet(c.buildResult).Exploration
			end,
			fn = function(c)
				local spawn = c.buildResult.container:FindFirstChildOfClass("SpawnLocation")
				return spawn ~= nil, spawn == nil and "SpawnLocation absent" or nil
			end,
		},
		{
			id = "platforms_reachable",
			name = "Plateformes franchissables (écart et dénivelé)",
			applies = function(c)
				return builtSet(c.buildResult).Parkour
			end,
			fn = function(c)
				local platforms = taggedIn(c.buildResult.container, Tags.Platform)
				if #platforms == 0 then
					return false, "aucune plateforme"
				end
				table.sort(platforms, function(a, b)
					return (a:GetAttribute("AIC_Index") or 0) < (b:GetAttribute("AIC_Index") or 0)
				end)
				for i = 2, #platforms do
					local a, b = platforms[i - 1], platforms[i]
					local dx = math.max(math.abs(b.Position.X - a.Position.X) - (a.Size.X + b.Size.X) / 2, 0)
					local dz = math.max(math.abs(b.Position.Z - a.Position.Z) - (a.Size.Z + b.Size.Z) / 2, 0)
					local gap = math.sqrt(dx * dx + dz * dz)
					local rise = (b.Position.Y + b.Size.Y / 2) - (a.Position.Y + a.Size.Y / 2)
					if gap > MAX_JUMP_GAP then
						return false,
							("écart %.1f > %d entre plateformes %d et %d"):format(gap, MAX_JUMP_GAP, i - 1, i)
					end
					if rise > MAX_RISE then
						return false,
							("dénivelé %.1f > %d entre plateformes %d et %d"):format(rise, MAX_RISE, i - 1, i)
					end
				end
				return true
			end,
		},
		{
			id = "collectibles_count",
			name = "Nombre d'objets conforme aux paramètres",
			applies = function(c)
				return builtSet(c.buildResult).Collectibles
			end,
			fn = function(c)
				local expected = paramsOf(c.structure, "Collectibles").count
				local actual = #taggedIn(c.buildResult.container, Tags.Collectible)
				return actual == expected,
					actual ~= expected and ("%d objets au lieu de %d"):format(actual, expected) or nil
			end,
		},
		{
			id = "goal_present",
			name = "Une zone d'arrivée unique",
			applies = function(c)
				return builtSet(c.buildResult).Progression
			end,
			fn = function(c)
				local n = #taggedIn(c.buildResult.container, Tags.Goal)
				-- goalZone = 0 : jeu sans arrivée (arène, survie, simulateur)
				local expected = paramsOf(c.structure, "Progression").goalZone == 0 and 0 or 1
				return n == expected, n ~= expected and (n .. " zones d'arrivée") or nil
			end,
		},
		{
			id = "victory_possible",
			name = "Condition de victoire atteignable",
			applies = function(c)
				return builtSet(c.buildResult).Progression
			end,
			fn = function(c)
				local percent = c.buildResult.container:GetAttribute("AIC_RequiredPercent")
				if type(percent) ~= "number" or percent < 0 or percent > 100 then
					return false, "AIC_RequiredPercent absent ou hors bornes"
				end
				-- sans arrivée, il faut un autre but réellement présent
				local container = c.buildResult.container
				if paramsOf(c.structure, "Progression").goalZone == 0 then
					local monument = container:FindFirstChild("Monument_1") ~= nil
					local fight = container:GetAttribute("AIC_EnemyMustKill") == true
					local own = container:GetAttribute("AIC_HasObjective") == true -- règle dans Runtime/Modes
					if not (monument or fight or own or container:GetAttribute("AIC_SurviveSeconds")) then
						return false, "aucun moyen de gagner"
					end
				end
				-- les objets requis ne peuvent pas dépasser les objets existants
				local total = #taggedIn(c.buildResult.container, Tags.Collectible)
				return math.ceil(total * percent / 100) <= total
			end,
		},
		{
			id = "checkpoints_on_platforms",
			name = "Points de contrôle posés sur des plateformes, numérotés 1..n",
			applies = function(c)
				return builtSet(c.buildResult).Checkpoints
			end,
			fn = function(c)
				local cps = taggedIn(c.buildResult.container, Tags.Checkpoint)
				if #cps == 0 then
					return false, "aucun point de contrôle"
				end
				local platforms = taggedIn(c.buildResult.container, Tags.Platform)
				local seen = {}
				for _, cp in ipairs(cps) do
					local order = cp:GetAttribute("AIC_Order")
					if type(order) ~= "number" or seen[order] then
						return false, "numérotation invalide : " .. cp.Name
					end
					seen[order] = true
					local supported = false
					for _, p in ipairs(platforms) do
						local top = p.Position.Y + p.Size.Y / 2
						if
							math.abs(cp.Position.X - p.Position.X) <= p.Size.X / 2
							and math.abs(cp.Position.Z - p.Position.Z) <= p.Size.Z / 2
							and math.abs((cp.Position.Y - cp.Size.Y / 2) - top) < 0.05
						then
							supported = true
							break
						end
					end
					if not supported then
						return false, cp.Name .. " n'est pas posé sur une plateforme"
					end
				end
				for i = 1, #cps do
					if not seen[i] then
						return false, ("point de contrôle %d manquant"):format(i)
					end
				end
				return true
			end,
		},
		{
			id = "enemies_ready",
			name = "Les ennemis ont où apparaître",
			applies = function(c)
				return builtSet(c.buildResult).Enemies
			end,
			fn = function(c)
				local container = c.buildResult.container
				local spawns = #taggedIn(container, "AIC_EnemySpawn")
				local count = container:GetAttribute("AIC_EnemyCount") or 0
				return spawns > 0 and count > 0, ("%d ennemis, %d points d'apparition"):format(count, spawns)
			end,
		},
		{
			id = "maze_solvable",
			name = "La sortie du labyrinthe est atteignable",
			applies = function(c)
				return builtSet(c.buildResult).Maze
			end,
			fn = function(c)
				-- on repart des murs réellement posés, pas du tirage du builder
				local maze = c.buildResult.state.maze
				local container = c.buildResult.container
				local origin = container:GetAttribute("AIC_Origin") or Vector3.zero
				local walls = {}
				for _, inst in ipairs(container:GetChildren()) do
					if inst:GetAttribute("AIC_Mechanic") == "Maze" then
						table.insert(walls, inst)
					end
				end
				local function blocked(position)
					for _, wall in ipairs(walls) do
						local d = position - wall.Position
						if math.abs(d.X) < wall.Size.X / 2 and math.abs(d.Z) < wall.Size.Z / 2 then
							return true
						end
					end
					return false
				end
				local goal = taggedIn(container, Tags.Goal)[1]
				local queue, seen = { maze.start + origin }, {}
				seen[math.round(queue[1].X) .. "," .. math.round(queue[1].Z)] = true
				local index = 0
				while queue[index + 1] do
					index += 1
					local at = queue[index]
					if goal and Vector2.new(at.X - goal.Position.X, at.Z - goal.Position.Z).Magnitude < 2 then
						return true
					end
					for _, side in ipairs({ Vector3.xAxis, -Vector3.xAxis, Vector3.zAxis, -Vector3.zAxis }) do
						local nextAt = at + side * maze.cell
						local key = math.round(nextAt.X) .. "," .. math.round(nextAt.Z)
						local local_ = nextAt - maze.start - origin
						local inside = local_.X > -1 and local_.X < maze.size * maze.cell - 1
						if not seen[key] and inside and not blocked(at + side * maze.cell / 2) then
							seen[key] = true
							table.insert(queue, nextAt)
						end
					end
				end
				return false, "sortie introuvable"
			end,
		},
		{
			id = "timer_configured",
			name = "Chrono configuré",
			applies = function(c)
				return builtSet(c.buildResult).Timer
			end,
			fn = function(c)
				local container = c.buildResult.container
				local par = container:GetAttribute("AIC_ParSeconds")
				local ok = container:GetAttribute("AIC_TimerEnabled") == true and type(par) == "number" and par >= 0
				return ok, not ok and "AIC_TimerEnabled / AIC_ParSeconds absents ou invalides" or nil
			end,
		},
		{
			id = "lives_configured",
			name = "Nombre de vies valide",
			applies = function(c)
				return builtSet(c.buildResult).Lives
			end,
			fn = function(c)
				local lives = c.buildResult.container:GetAttribute("AIC_Lives")
				local ok = type(lives) == "number" and lives >= 1 and lives % 1 == 0
				return ok, not ok and "AIC_Lives absent ou invalide" or nil
			end,
		},
		{
			id = "theme_applied",
			name = "Décor appliqué",
			applies = function(c)
				return c.structure.theme ~= nil
			end,
			fn = function(c)
				local applied = c.buildResult.container:GetAttribute("AIC_Theme")
				return applied == c.structure.theme,
					applied ~= c.structure.theme and ("décor %s au lieu de %s"):format(
						tostring(applied),
						tostring(c.structure.theme)
					) or nil
			end,
		},
		{
			id = "runtime_started",
			name = "Règles de jeu (runtime) actives",
			fn = function(c)
				local started = c.buildResult.container:GetAttribute("AIC_RuntimeStarted") == true
				return started, not started and "runtime non démarré" or nil
			end,
		},
	}
end

function QualityEngine.new(deps)
	assert(type(deps) == "table" and deps.errors and deps.registry, "QualityEngine.new: dépendances manquantes")
	local self = setmetatable({ _errors = deps.errors, _registry = deps.registry, _checks = {} }, QualityEngine)
	for _, check in ipairs(defaultChecks()) do
		table.insert(self._checks, check)
	end
	return self
end

function QualityEngine:RegisterCheck(id, name, fn, applies)
	table.insert(self._checks, { id = id, name = name, fn = fn, applies = applies })
end

function QualityEngine:Validate(structure, buildResult, plan)
	local report = { executed = false, passed = false, score = 0, checks = {}, failures = {} }
	if type(structure) ~= "table" or type(buildResult) ~= "table" or type(plan) ~= "table" then
		table.insert(report.failures, {
			id = "inputs",
			name = "Entrées valides",
			passed = false,
			details = "structure/buildResult/plan manquants",
		})
		return report
	end
	local ctx = { structure = structure, buildResult = buildResult, plan = plan, registry = self._registry }

	for _, check in ipairs(self._checks) do
		local applicable = true
		if check.applies then
			local okA, resA = pcall(check.applies, ctx)
			applicable = okA and resA == true
		end
		if applicable then
			local ok, passed, details = pcall(check.fn, ctx)
			local result
			if not ok then
				result =
					{ id = check.id, name = check.name, passed = false, details = "exception : " .. tostring(passed) }
			else
				result = { id = check.id, name = check.name, passed = passed == true, details = details }
			end
			table.insert(report.checks, result)
			if not result.passed then
				table.insert(report.failures, result)
			end
		end
	end

	report.executed = #report.checks > 0
	report.passed = report.executed and #report.failures == 0
	report.score = report.executed and ((#report.checks - #report.failures) / #report.checks) or 0
	return report
end

return QualityEngine
