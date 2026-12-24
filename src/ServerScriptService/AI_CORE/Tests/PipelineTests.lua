--!nonstrict
--[[
	PipelineTests — pipeline complet : réussite, version simplifiée, innovation, échec, reprise,
	annulation en cours de route, sauvegarde, réparation.
]]

local CollectionService = game:GetService("CollectionService")

local TestHarness = require(script.Parent.TestHarness)
local TestEnv = require(script.Parent.TestEnv)
local StoreService = require(script.Parent.Parent.Store.StoreService)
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

	-- ---------------------------------------------------------------- « fini » (création simple)

	local OBBY = "Un obby avec 8 pièces, il faut atteindre l'arrivée"

	-- un message du joueur, puis la génération qu'il déclenche -> conversationId, demande
	local function chat(env, player, text, conversationId)
		local reply, err = env.core:Chat(player, text, conversationId, "CompleteGame")
		assert(reply and reply.requestId, err and err.message or "aucune génération")
		local request, rerr = env.core:StartRequest(reply.requestId, player)
		assert(request, rerr and rerr.message)
		return reply.conversationId, request
	end

	h:test("F1. Fini : suit la version, gardé à la reprise, retiré par une modification", function()
		TestEnv.with(nil, function(env)
			local core, p = env.core, env.player()
			local conversation = chat(env, p, OBBY)
			local draft = core:GetLastDraft(1001)
			h.eq(draft.finished, false)
			h.eq(draft.recipe, "obby")
			h.eq(draft.version, 1)
			h.ok(#draft.pitch > 0, "accroche absente")
			h.no(core:MarkFinished(1001, "autre-demande"), "demande inconnue")
			h.no(core:MarkFinished(1002, draft.requestId), "jeu d'un autre")
			h.eq(core:GetLastDraft(1001).finished, false)
			h.ok(core:MarkFinished(1001, draft.requestId))
			h.eq(core:GetLastDraft(1001).finished, true)
			h.eq(env.deps.SaveManager:ListProjects(1001)[1].finished, true, "sauvegardé")

			h.ok(core:BuildProjectOnPlot(1001, draft.projectId))
			local again = core:GetLastDraft(1001)
			h.eq(again.finished, true, "gardé après reprise")
			h.eq(again.build, draft.build)
			h.eq(again.qualityScore, draft.qualityScore)
			h.eq(again.builtCount, draft.builtCount)
			h.eq(again.recipe, "obby")
			h.ok(again.requestId ~= draft.requestId, "nouvelle construction")
			h.no(core:MarkFinished(1001, draft.requestId), "ancienne construction")

			chat(env, p, "plus difficile", conversation)
			local changed = core:GetLastDraft(1001)
			h.eq(changed.projectId, draft.projectId)
			h.eq(changed.version, 2)
			h.ok(changed.build ~= draft.build)
			h.eq(changed.finished, false, "retiré par une modification")
			h.eq(env.deps.SaveManager:ListProjects(1001)[1].finished, false)
			h.eq(env.deps.SaveManager:LoadProject(1001, draft.projectId, 1).finished, true, "version 1 finie")
			h.eq(env.deps.SaveManager:LoadProject(1001, draft.projectId).finished, false)
		end)
	end)

	h:test("F2. Fini : sans sauvegarde, tout marche en mémoire", function()
		local broken = TestEnv.fakeDataStoreService({ failUpdate = true, failGet = true })
		TestEnv.with({ dataStoreService = broken }, function(env)
			local core, p = env.core, env.player()
			chat(env, p, OBBY)
			local draft = core:GetLastDraft(1001)
			h.eq(draft.version, nil)
			h.eq(draft.finished, false)
			h.ok(core:MarkFinished(1001, draft.requestId))
			h.ok(core:BuildProjectOnPlot(1001, draft.projectId))
			h.eq(core:GetLastDraft(1001).finished, true)
			h.eq(core:GetLastDraft(1001).builtCount, draft.builtCount)
		end)
	end)

	h:test("F3. Fini : une victoire avant la fin de la demande n'est pas perdue", function()
		TestEnv.with(nil, function(env)
			local core, won = env.core, 0
			core:OnProgress(function(userId, status)
				if won == 0 and core:MarkFinished(userId, status.id) then
					won += 1
				end
			end)
			chat(env, env.player(), OBBY)
			h.eq(won, 1)
			h.eq(core:GetLastDraft(1001).finished, true)
			h.eq(env.deps.SaveManager:ListProjects(1001)[1].finished, true)
		end)
	end)

	h:test("F4. Anciennes sauvegardes : reprises sans score ni « fini »", function()
		TestEnv.with(nil, function(env)
			local core, p = env.core, env.player()
			chat(env, p, OBBY)
			local draft = core:GetLastDraft(1001)
			for key, record in pairs(env.datastore._data) do
				if key:sub(1, 2) == "P_" then
					record.data.qualityScore, record.data.builtCount = nil, nil
				end
			end
			h.ok(core:BuildProjectOnPlot(1001, draft.projectId))
			local again = core:GetLastDraft(1001)
			h.eq(again.qualityScore, 1, "contrôles réussis")
			h.eq(again.builtCount, draft.builtCount)
			h.eq(again.finished, false)
		end)
	end)

	h:test("F5. Une version précise d'un projet se recharge", function()
		TestEnv.with(nil, function(env)
			local core, p = env.core, env.player()
			local conversation = chat(env, p, OBBY)
			local first = core:GetLastDraft(1001)
			chat(env, p, "plus difficile", conversation)
			local second = core:GetLastDraft(1001)
			h.eq(tostring(core:GetProjectStructure(1001, first.projectId, 1).seed), first.build)
			h.eq(tostring(core:GetProjectStructure(1001, first.projectId).seed), second.build)
			env.datastore._opts.failGet = true
			h.eq(tostring(core:GetProjectStructure(1001, first.projectId, 2).seed), second.build, "en mémoire")
			h.eq(core:GetProjectStructure(1001, first.projectId, 1), nil, "jamais une autre version à la place")
		end)
	end)

	h:test("F6. Version non enregistrée : c'est elle qu'on rouvre et qu'on publie, pas l'ancienne", function()
		TestEnv.with(nil, function(env)
			local core, p = env.core, env.player()
			local conversation = chat(env, p, OBBY)
			local first = core:GetLastDraft(1001)
			env.datastore._opts.failUpdate = true
			chat(env, p, "plus difficile", conversation)
			env.datastore._opts.failUpdate = nil
			local second = core:GetLastDraft(1001)
			h.eq(second.projectId, first.projectId)
			h.eq(second.version, nil, "pas enregistrée")
			h.ok(core:MarkFinished(1001, second.requestId))
			h.ok(core:BuildProjectOnPlot(1001, first.projectId))
			h.eq(core:GetLastDraft(1001).build, second.build, "rouverte")
			h.eq(core:GetLastDraft(1001).finished, true)
			local store = StoreService.new({
				core = core,
				dataStoreService = TestEnv.fakeDataStoreService(),
				wait = function() end,
			})
			local game = { id = "g1", projectId = first.projectId, build = second.build, publishedAt = 1 }
			game.page = { name = "Mon obby" }
			h.eq(store:SyncGames({ UserId = 1001, DisplayName = "Joueur" }, { game }), 1)
			h.eq(tostring(store:GetStructure("1001_g1").seed), second.build, "publiée")
			core:Forget(1001)
			h.eq(core:GetProjectStructure(1001, first.projectId, nil, second.build), nil, "perdue, pas remplacée")
			h.eq(tostring(core:GetProjectStructure(1001, first.projectId).seed), first.build, "après un départ")
		end)
	end)

	return h
end
