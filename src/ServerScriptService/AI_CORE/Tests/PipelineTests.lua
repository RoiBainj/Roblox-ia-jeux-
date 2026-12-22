--!nonstrict
--[[
	PipelineTests — pipeline complet : réussite, version simplifiée, innovation, échec, reprise,
	annulation en cours de route, sauvegarde, réparation.
]]

local CollectionService = game:GetService("CollectionService")

local TestHarness = require(script.Parent.TestHarness)
local TestEnv = require(script.Parent.TestEnv)
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Code = Constants.ErrorCode

local HAPPY = "Crée un jeu d'aventure avec des plateformes, des pièces à ramasser et une zone d'arrivée"
local SURVIVAL =
	"Crée-moi un jeu de survie avec des zombies, des véhicules, une économie, des missions et un système de construction."

local function containerOf(env, requestId)
	local root = env.parent:FindFirstChild(env.config.GeneratedContainerName)
	return root and root:FindFirstChild(requestId)
end

local function countTagged(container, tag)
	local n = 0
	for _, inst in ipairs(CollectionService:GetTagged(tag)) do
		if inst:IsDescendantOf(container) then
			n += 1
		end
	end
	return n
end

local function stepStatus(req, id)
	for _, s in ipairs(req.steps) do
		if s.id == id then
			return s.status
		end
	end
	return nil
end

return function()
	local h = TestHarness.new("PipelineTests")

	h:test("11. Pipeline complet : jeu d'aventure -> Completed, monde construit, sauvegardé", function()
		TestEnv.with(nil, function(env)
			local p = env.player()
			local req, err = env.core:Generate(p, HAPPY, "CompleteGame")
			h.ok(req, err and err.message)
			h.eq(
				req.state,
				"Completed",
				"état final : "
					.. tostring(req.state)
					.. " "
					.. table.concat(req.result and req.result.reviewReasons or {}, ",")
			)
			h.eq(#req.steps, 11)
			for _, s in ipairs(req.steps) do
				h.eq(s.status, "Completed", "étape " .. s.id)
			end
			local c = containerOf(env, req.id)
			h.ok(c, "le jeu doit exister dans le DataModel")
			h.eq(countTagged(c, "AIC_Goal"), 1, "une seule arrivée")
			h.eq(countTagged(c, "AIC_Collectible"), 8, "objets du genre « parcours »")
			h.ok(c:FindFirstChildOfClass("SpawnLocation"))
			h.eq(c:GetAttribute("AIC_RuntimeStarted"), true)
			h.ok(req.result.qualityPassed)
			h.eq(req.result.savedVersion, 1)
			h.eq(req.result.profileSimulated, true, "profil simulé")
			-- le projet est rechargeable depuis le stockage
			local rec, lerr = env.deps.SaveManager:LoadProject(1001, req.id)
			h.ok(rec, lerr and lerr.message)
			h.eq(rec.data.title, req.result.title)
		end)
	end)

	h:test(
		"11b. Demande trop large : ce qui est programmé est construit, le reste est annoncé (NeedsReview)",
		function()
			TestEnv.with(nil, function(env)
				local req = env.core:Generate(env.player(), SURVIVAL, "CompleteGame")
				h.eq(req.state, "NeedsReview")
				h.ok(#req.result.reviewReasons > 0)
				local notBuilt = {}
				for _, s in ipairs(req.result.notBuilt) do
					table.insert(notBuilt, s.id)
				end
				for _, id in ipairs({ "Vehicles", "Missions", "Construction" }) do
					h.contains(notBuilt, id, "non construites")
					h.no(table.find(req.result.built, id), id .. " ne doit PAS être déclarée construite")
				end
				for _, id in ipairs({ "Exploration", "Progression", "Survival", "Zombies", "Economy" }) do
					h.contains(req.result.built, id)
				end
				h.ok(containerOf(env, req.id), "la version simplifiée est construite")
			end)
		end
	)

	h:test(
		"11c. Fonctionnalité inconnue : proposition expérimentale, jamais présentée comme opérationnelle",
		function()
			TestEnv.with(nil, function(env)
				local req =
					env.core:Generate(env.player(), "Un jeu d'aventure avec téléportation magique", "CompleteGame")
				h.eq(req.state, "NeedsReview")
				h.ok(#req.result.experimental >= 1, "proposition attendue")
				h.eq(req.result.experimental[1].status, "Experimental")
				local raw = env.deps.RequestManager:Get(req.id)
				h.eq(raw.data.proposals[1].implemented, false)
				h.no(table.find(req.result.built, "teleportation"))
			end)
		end
	)

	h:test("11d. Mode CustomMechanic : mécanique + dépendances seulement", function()
		TestEnv.with(nil, function(env)
			local req = env.core:Generate(env.player(), "Ajoute des pièces à ramasser", "CustomMechanic")
			h.eq(req.state, "Completed", table.concat(req.result and req.result.reviewReasons or {}, ","))
			h.contains(req.result.built, "Collectibles")
			h.contains(req.result.built, "Exploration")
			h.no(table.find(req.result.built, "Progression"), "pas de victoire imposée en mode mécanique")
		end)
	end)

	h:test("7e. Erreur de génération -> Failed, puis reprise sûre -> Completed", function()
		TestEnv.with(nil, function(env)
			local builder = env.deps.GameBuilder
			local original = builder._builders.Collectibles
			builder._builders.Collectibles = {
				phase = 3,
				Build = function()
					error("boom simulé")
				end,
			}
			local p = env.player()
			local req = env.core:Generate(p, HAPPY, "CompleteGame")
			h.eq(req.state, "Failed")
			h.eq(stepStatus(req, "build"), "Failed")
			h.eq(req.errors[1].code, Code.BuildFailed)
			h.eq(stepStatus(req, "tests"), "Pending", "les étapes suivantes ne doivent pas être exécutées")
			h.no(containerOf(env, req.id), "un build raté ne laisse pas de monde à moitié construit")
			-- réparation de la cause, puis reprise
			builder._builders.Collectibles = original
			local resumed, err = env.core:ResumeRequest(req.id, p)
			h.ok(resumed, err and err.message)
			h.eq(resumed.state, "Completed")
			h.ok(containerOf(env, req.id))
			-- une demande terminée ne se reprend pas
			local _, e2 = env.core:ResumeRequest(req.id, p)
			h.hasCode(e2, Code.ResumeUnsafe)
		end)
	end)

	h:test("7f. Exception dans un handler -> étape Failed (jamais Completed)", function()
		TestEnv.with(nil, function(env)
			env.deps.PromptEngine.Analyze = function()
				error("exception simulée")
			end
			local req = env.core:Generate(env.player(), HAPPY, "CompleteGame")
			h.eq(req.state, "Failed")
			h.eq(stepStatus(req, "analyze"), "Failed")
			h.eq(req.errors[1].code, Code.StepException)
		end)
	end)

	h:test("6b. Annulation pendant la génération", function()
		TestEnv.with(nil, function(env)
			local p = env.player()
			local cancelled = false
			env.core:OnProgress(function(_, status)
				if status.currentStep == "tests" and not cancelled then
					cancelled = true
					env.core:CancelRequest(status.id, p)
				end
			end)
			local req = env.core:Generate(p, HAPPY, "CompleteGame")
			h.ok(cancelled)
			h.eq(req.state, "Cancelled")
			h.no(containerOf(env, req.id), "le monde construit doit être retiré")
			h.no(stepStatus(req, "tests") == "Completed", "l'étape en cours ne doit pas être déclarée terminée")
			h.eq(stepStatus(req, "save"), "Pending")
		end)
	end)

	h:test("Sauvegarde en échec -> NeedsReview, jeu construit, erreur visible", function()
		TestEnv.with({ dataStoreService = TestEnv.fakeDataStoreService({ failUpdate = true }) }, function(env)
			local req = env.core:Generate(env.player(), HAPPY, "CompleteGame")
			h.eq(req.state, "NeedsReview")
			h.eq(stepStatus(req, "save"), "NeedsReview")
			h.eq(req.result.savedVersion, nil)
			h.ok(containerOf(env, req.id))
		end)
	end)

	h:test("SaveManager absent -> NeedsReview explicite", function()
		TestEnv.with({ omit = { SaveManager = true } }, function(env)
			local req = env.core:Generate(env.player(), HAPPY, "CompleteGame")
			h.eq(req.state, "NeedsReview")
			h.eq(req.steps[10].result.saved, false)
		end)
	end)

	h:test("Fonctionne sans RepairEngine ni InnovationEngine (modules optionnels)", function()
		TestEnv.with({ omit = { RepairEngine = true, InnovationEngine = true } }, function(env)
			h.ok(env.initOk)
			local req = env.core:Generate(env.player(), HAPPY, "CompleteGame")
			h.eq(req.state, "Completed")
		end)
	end)

	h:test("Réparation : arrivée détruite + script injecté + plateforme déplacée", function()
		TestEnv.with(nil, function(env)
			local d = env.deps
			local req = env.core:Generate(env.player(), HAPPY, "CompleteGame")
			h.eq(req.state, "Completed")
			local raw = d.RequestManager:Get(req.id)
			local data = raw.data
			local container = data.buildResult.container

			-- sabotage
			for _, inst in ipairs(container:GetChildren()) do
				if inst.Name == "Goal" then
					inst:Destroy()
				end
			end
			local rogue = Instance.new("Script")
			rogue.Name = "Intrus"
			rogue.Parent = container
			local platform = container:FindFirstChild("Platform_3")
			platform.Position += Vector3.new(30, 0, 0)

			local report = d.QualityEngine:Validate(data.structure, data.buildResult, data.plan)
			h.ok(report.executed)
			h.no(report.passed, "le sabotage doit être détecté")
			local failed = {}
			for _, f in ipairs(report.failures) do
				table.insert(failed, f.id)
			end
			h.contains(failed, "goal_present")
			h.contains(failed, "no_scripts")
			h.contains(failed, "platforms_reachable")

			local result = d.RepairEngine:Repair(report, data.structure, data.buildResult, data.plan)
			h.ok(result.report.passed, "après réparation : " .. table.concat(result.unrepaired, ","))
			h.no(result.rolledBack)
			h.ok(#result.attempts >= 3)
			h.eq(#(function()
				local out = {}
				for _, inst in ipairs(data.buildResult.container:GetDescendants()) do
					if inst:IsA("LuaSourceContainer") then
						table.insert(out, inst)
					end
				end
				return out
			end)(), 0)
		end)
	end)

	h:test("Réparation : échec non réparable -> signalé, pas de faux succès", function()
		TestEnv.with(nil, function(env)
			local d = env.deps
			local req = env.core:Generate(env.player(), HAPPY, "CompleteGame")
			local data = d.RequestManager:Get(req.id).data
			-- un contrôle sans correction connue
			d.QualityEngine:RegisterCheck("toujours_faux", "Contrôle volontairement faux", function()
				return false, "échec simulé"
			end)
			local report = d.QualityEngine:Validate(data.structure, data.buildResult, data.plan)
			h.no(report.passed)
			local result = d.RepairEngine:Repair(report, data.structure, data.buildResult, data.plan)
			h.no(result.report.passed)
			h.contains(result.unrepaired, "toujours_faux")
		end)
	end)

	h:test("QualityEngine : entrées invalides -> executed=false, jamais passed", function()
		TestEnv.with(nil, function(env)
			local report = env.deps.QualityEngine:Validate(nil, nil, nil)
			h.no(report.executed)
			h.no(report.passed)
		end)
	end)

	return h
end
