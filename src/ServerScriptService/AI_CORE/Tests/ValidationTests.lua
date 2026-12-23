--!nonstrict
--[[
	ValidationTests — moteurs d'analyse, profils, registre, innovation, stockage, réseau.
]]

local TestHarness = require(script.Parent.TestHarness)
local TestEnv = require(script.Parent.TestEnv)
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Code = Constants.ErrorCode

local function ids(list)
	local out = {}
	for _, m in ipairs(list) do
		table.insert(out, m.id)
	end
	return out
end

local function analyze(env, text)
	local analysis, err = env.deps.PromptEngine:Analyze(text, env.deps.MechanicRegistry:GetKeywordCatalog())
	assert(analysis, err and err.message)
	return analysis
end

return function()
	local h = TestHarness.new("ValidationTests")

	-- ----------------------------------------------------------------------------- PromptEngine
	h:test("4c. PromptEngine : français, accents, mécaniques multiples", function()
		TestEnv.with(nil, function(env)
			local a = analyze(
				env,
				"Crée-moi un jeu de survie avec des zombies, des véhicules, une économie, des missions et un système de construction."
			)
			h.eq(a.language, "fr")
			h.eq(a.method, "rules", "l'analyseur doit se déclarer à règles")
			for _, id in ipairs({ "Survival", "Zombies", "Vehicles", "Economy", "Missions", "Construction" }) do
				h.contains(ids(a.mechanics), id, "mécaniques détectées")
			end
			h.eq(a.complexity, "Complex")
			h.eq(#a.unknownFeatures, 0)
		end)
	end)

	h:test("4d. PromptEngine : anglais + exclusion « without »", function()
		TestEnv.with(nil, function(env)
			local a = analyze(env, "Create an obby game with coins and a final goal")
			h.eq(a.language, "en")
			h.contains(ids(a.mechanics), "Parkour")
			h.contains(ids(a.mechanics), "Collectibles")
			h.contains(ids(a.mechanics), "Progression")
			h.eq(#a.unknownFeatures, 0, "aucun faux « inconnu » : " .. table.concat(a.unknownFeatures, "|"))
			local b = analyze(env, "un jeu de survie sans zombies")
			h.no(table.find(ids(b.mechanics), "Zombies"), "Zombies exclu")
			h.contains(b.constraints, "Exclude:Zombies")
		end)
	end)

	h:test("4e. PromptEngine : fonctionnalité inconnue signalée, pas ignorée", function()
		TestEnv.with(nil, function(env)
			local a = analyze(env, "un jeu d'aventure avec téléportation magique")
			h.eq(#a.unknownFeatures, 1)
			h.ok(a.unknownFeatures[1]:find("teleportation", 1, true), a.unknownFeatures[1])
		end)
	end)

	h:test("4f. PromptEngine : entrées invalides", function()
		TestEnv.with(nil, function(env)
			local pe = env.deps.PromptEngine
			local catalog = env.deps.MechanicRegistry:GetKeywordCatalog()
			local a, e = pe:Analyze("   ", catalog)
			h.no(a)
			h.hasCode(e, Code.InvalidPrompt)
			local _, e2 = pe:Analyze(nil, catalog)
			h.hasCode(e2, Code.InvalidPrompt)
			local _, e3 = pe:Analyze("un jeu", nil)
			h.hasCode(e3, Code.Malformed)
			-- aucun mot reconnu : analyse vide mais valide
			local c = analyze(env, "xyzzy plugh")
			h.eq(#c.mechanics, 0)
			h.eq(c.language, "unknown")
		end)
	end)

	h:test("4g. PromptEngine : règle de genre ajoutée sans modifier le moteur", function()
		TestEnv.with(nil, function(env)
			env.deps.PromptEngine:AddGenreRule("battleroyale", { "battle royale" }, { "Combat" })
			local a = analyze(env, "a battle royale game")
			h.eq(a.genre, "battleroyale")
			h.contains(ids(a.mechanics), "Combat")
		end)
	end)

	-- ----------------------------------------------------------------------------- Planning
	h:test("9. Planification : ordre des dépendances, étapes vérifiables, notes honnêtes", function()
		TestEnv.with(nil, function(env)
			local a = analyze(
				env,
				"Crée-moi un jeu de survie avec des zombies, des véhicules, une économie, des missions et un système de construction."
			)
			local plan, err = env.deps.PlanningEngine:CreatePlan(a, "CompleteGame")
			h.ok(plan, err and err.message)
			local pos = {}
			for i, id in ipairs(plan.mechanics) do
				pos[id] = i
			end
			h.ok(
				pos.Exploration < pos.Combat and pos.Combat < pos.Enemies and pos.Enemies < pos.Zombies,
				"ordre Exploration<Combat<Enemies<Zombies"
			)
			h.ok(pos.Economy and pos.Progression, "dépendances incluses")
			local last = plan.steps[#plan.steps]
			h.eq(last.id, "save")
			h.eq(plan.steps[#plan.steps - 1].id, "tests")
			for _, s in ipairs(plan.steps) do
				h.ok(#s.successCriteria > 0, "critères de réussite pour " .. s.id)
			end
			local unbuildable = false
			for _, s in ipairs(plan.steps) do
				if s.mechanicId == "Vehicles" then
					h.eq(s.buildable, false)
					unbuildable = true
				end
			end
			h.ok(unbuildable)
			h.ok(#plan.notes > 0)
		end)
	end)

	h:test("9b. Planification : mode inconnu / analyse invalide", function()
		TestEnv.with(nil, function(env)
			local a = analyze(env, "un obby")
			local _, e1 = env.deps.PlanningEngine:CreatePlan(a, "Zorglub")
			h.hasCode(e1, Code.InvalidMode)
			local _, e2 = env.deps.PlanningEngine:CreatePlan(nil, "CompleteGame")
			h.hasCode(e2, Code.Malformed)
		end)
	end)

	h:test("9c. Planification : plafond de mécaniques", function()
		TestEnv.with({ config = { MaxMechanicsPerPlan = 3, DuplicateWindowSeconds = 0 } }, function(env)
			local a = analyze(env, "survie zombies véhicules économie missions construction")
			local plan = env.deps.PlanningEngine:CreatePlan(a, "CompleteGame")
			h.ok(#plan.mechanics <= 3)
		end)
	end)

	-- ----------------------------------------------------------------------------- Profils
	h:test("8. Profils : sélection, simulation, progression mesurée", function()
		TestEnv.with(nil, function(env)
			local pm = env.deps.AIProfileManager
			h.eq(#pm:List(), 5)
			for _, p in ipairs(pm:List()) do
				h.eq(p.simulated, true, p.id .. " doit être simulé")
				for _, stat in ipairs({
					"Programming",
					"Creativity",
					"GameDesign",
					"Analysis",
					"Innovation",
					"Randomness",
				}) do
					h.ok(type(p.stats[stat]) == "number", p.id .. "." .. stat)
				end
			end
			local plain = analyze(env, "un obby avec des pièces")
			h.eq((pm:SelectForAnalysis(plain)), "claude")
			local creative = analyze(env, "un jeu d'aventure avec téléportation magique")
			h.eq((pm:SelectForAnalysis(creative)), "grok")
			-- l'expérience ne vient que d'un résultat mesuré
			h.ok(pm:RecordOutcome("claude", { success = true, qualityScore = 1 }))
			h.eq(pm:GetProfile("claude").experience, 10)
			h.ok(pm:RecordOutcome("claude", { success = false, qualityScore = 1 }))
			h.eq(pm:GetProfile("claude").experience, 10, "un échec ne rapporte rien")
			local ok, err = pm:RecordOutcome("claude", { success = true })
			h.no(ok)
			h.hasCode(err, Code.Malformed)
			local ok2 = pm:RecordOutcome("inconnu", { success = true, qualityScore = 1 })
			h.no(ok2)
		end)
	end)

	h:test("8b. Profil réellement connecté seulement si un fournisseur activé existe", function()
		TestEnv.with(nil, function(env)
			local pm, providers = env.deps.AIProfileManager, env.deps.ProviderManager
			h.eq(pm:IsSimulated("gpt"), true)
			h.ok(providers:Register({
				id = "fake",
				profileId = "gpt",
				Complete = function()
					return "x"
				end,
			}))
			h.eq(pm:IsSimulated("gpt"), true, "enregistré mais désactivé")
			providers:SetEnabled("fake", true)
			h.eq(pm:IsSimulated("gpt"), false)
			local bad = providers:Register({ id = "bad" })
			h.no(bad)
		end)
	end)

	-- ----------------------------------------------------------------------------- Registre
	h:test("10. MechanicRegistry : validation, doublons, paramètres, dépendances", function()
		TestEnv.with(nil, function(env)
			local reg = env.deps.MechanicRegistry
			local ok, err = reg:Register({ id = "Mauvaise" })
			h.no(ok)
			h.hasCode(err, Code.MechanicInvalid)
			local dup, derr = reg:Register(table.clone(reg:Get("Parkour")))
			h.no(dup)
			h.hasCode(derr, Code.MechanicDuplicate)
			-- paramètres
			local params = reg:ValidateParams("Parkour", nil)
			h.eq(params.platformCount, 10, "valeurs par défaut")
			local _, e1 = reg:ValidateParams("Parkour", { platformCount = 999 })
			h.hasCode(e1, Code.ParamInvalid)
			local _, e2 = reg:ValidateParams("Parkour", { inconnu = 1 })
			h.hasCode(e2, Code.ParamInvalid)
			local _, e3 = reg:ValidateParams("Parkour", { maxGap = "grand" })
			h.hasCode(e3, Code.ParamInvalid)
			local _, e4 = reg:ValidateParams("Parkour", { maxGap = 0 / 0 })
			h.hasCode(e4, Code.ParamInvalid)
			local _, e5 = reg:ValidateParams("Parkour", { platformCount = 5.5 })
			h.hasCode(e5, Code.ParamInvalid)
			local _, e6 = reg:ValidateParams("Nope", {})
			h.hasCode(e6, Code.MechanicInvalid)
			-- ajout d'une mécanique sans toucher au Core
			local added = reg:Register({
				id = "Teleport",
				name = "Téléportation",
				description = "Test",
				version = "0.1.0",
				params = {},
				dependencies = { "Exploration" },
				builder = "Builders.Teleport",
				events = {},
				tests = {},
				status = "Planned",
				keywords = { "teleport*" },
			})
			h.ok(added)
			h.ok(reg:Validate())
			-- cycle
			reg:Register({
				id = "CycA",
				name = "A",
				description = "",
				version = "1.0.0",
				params = {},
				dependencies = { "CycB" },
				builder = "x",
				events = {},
				tests = {},
				status = "Planned",
			})
			reg:Register({
				id = "CycB",
				name = "B",
				description = "",
				version = "1.0.0",
				params = {},
				dependencies = { "CycA" },
				builder = "x",
				events = {},
				tests = {},
				status = "Planned",
			})
			local valid, errs = reg:Validate()
			h.no(valid)
			h.hasCode(errs[1], Code.DependencyCycle)
		end)
	end)

	h:test("10b. Statuts alignés sur les builders réels (pas de fausse mécanique)", function()
		TestEnv.with(nil, function(env)
			local reg = env.deps.MechanicRegistry
			for _, id in ipairs({ "Exploration", "Parkour", "Collectibles", "Progression" }) do
				h.eq(reg:Get(id).status, "Implemented", id)
				h.ok(env.deps.GameBuilder:HasBuilder(id))
			end
			for _, id in ipairs({
				"Vehicles",
				"Missions",
				"Construction",
			}) do
				h.eq(reg:Get(id).status, "Planned", id)
			end
		end)
	end)

	-- ----------------------------------------------------------------------------- Innovation
	h:test("Innovation : variantes valides, combinaisons expérimentales, rien d'opérationnel", function()
		TestEnv.with(nil, function(env)
			local inn = env.deps.InnovationEngine
			local variants = inn:Variants("Parkour", 2)
			h.eq(#variants, 2)
			for _, v in ipairs(variants) do
				h.ok(env.deps.MechanicRegistry:ValidateParams("Parkour", v.params), "variante dans les bornes")
			end
			local combo = inn:Combine("Parkour", "Collectibles")
			h.eq(combo.status, "Experimental")
			h.eq(combo.implemented, false)
			local bad, err = inn:Combine("Parkour", "Parkour")
			h.no(bad)
			h.hasCode(err, Code.MechanicInvalid)
			local props = inn:Propose({ "grappin à rebonds" }, { "Exploration" })
			h.eq(#props, 1)
			h.eq(props[1].implemented, false)
			h.ok(props[1].feasibility >= 0 and props[1].feasibility <= 1)
		end)
	end)

	-- ----------------------------------------------------------------------------- Stockage
	h:test("SaveManager : versions, chargement, restauration, élagage", function()
		TestEnv.with(
			{ config = { MaxStoredVersions = 2, SaveRetryDelaySeconds = 0, DuplicateWindowSeconds = 0 } },
			function(env)
				local sm = env.deps.SaveManager
				h.eq(sm:SaveProject(1001, "proj1", { a = 1 }, "Mon jeu"), 1)
				h.eq(sm:SaveProject(1001, "proj1", { a = 2 }), 2)
				h.eq(sm:LoadProject(1001, "proj1").data.a, 2)
				h.eq(sm:LoadProject(1001, "proj1", 1).data.a, 1)
				h.eq(sm:SaveProject(1001, "proj1", { a = 3 }), 3)
				local _, gone = sm:LoadProject(1001, "proj1", 1)
				h.hasCode(gone, Code.LoadFailed)
				-- restauration = nouvelle version, historique intact
				h.eq(sm:RestoreVersion(1001, "proj1", 2), 4)
				h.eq(sm:LoadProject(1001, "proj1").data.a, 2)
				local list = sm:ListProjects(1001)
				h.eq(#list, 1)
				h.eq(list[1].name, "Mon jeu")
				h.eq(list[1].latest, 4)
			end
		)
	end)

	h:test("SaveManager : propriété, identifiants, taille, échecs", function()
		TestEnv.with(
			{ config = { MaxSaveBytes = 50, SaveRetryDelaySeconds = 0, DuplicateWindowSeconds = 0 } },
			function(env)
				local sm = env.deps.SaveManager
				h.ok(sm:SaveProject(1001, "p", { a = 1 }))
				-- un autre joueur ne voit pas ce projet
				local _, other = sm:LoadProject(2002, "p")
				h.hasCode(other, Code.LoadFailed)
				local _, badId = sm:SaveProject(1001, "../hack", { a = 1 })
				h.hasCode(badId, Code.Malformed)
				local _, badUser = sm:SaveProject("x", "p", { a = 1 })
				h.hasCode(badUser, Code.Malformed)
				local _, badData = sm:SaveProject(1001, "p", "pas une table")
				h.hasCode(badData, Code.Malformed)
				local _, big = sm:SaveProject(1001, "p", { texte = string.rep("x", 200) })
				h.hasCode(big, Code.SaveTooLarge)
				local _, noJson = sm:SaveProject(1001, "p", { f = function() end })
				h.hasCode(noJson, Code.SaveFailed)
			end
		)
	end)

	h:test("SaveManager : échec d'écriture -> index annulé ; quota épuisé -> erreur", function()
		local failing = TestEnv.fakeDataStoreService({ failSet = true })
		TestEnv.with({ dataStoreService = failing }, function(env)
			local sm = env.deps.SaveManager
			local v, err = sm:SaveProject(1001, "p", { a = 1 })
			h.no(v)
			h.hasCode(err, Code.SaveFailed)
			local idx = failing._data["U_1001"]
			h.ok(idx == nil or idx.projects.p == nil, "l'index ne doit pas pointer vers une version absente")
		end)
		local noBudget = TestEnv.fakeDataStoreService({ budget = 0 })
		TestEnv.with({ dataStoreService = noBudget }, function(env)
			local v, err = env.deps.SaveManager:SaveProject(1001, "p", { a = 1 })
			h.no(v)
			h.hasCode(err, Code.SaveFailed)
		end)
	end)

	-- ----------------------------------------------------------------------------- Réseau
	h:test("12c. Accès : ouvert à tous d'office, et la liste, si on la remet, refuse un inconnu", function()
		local Config = require(Shared:WaitForChild("Config"))
		local RemoteManager = require(script.Parent.Parent.Networking.RemoteManager)
		h.eq(Config.RestrictToAllowList, false)
		TestEnv.with(nil, function(env)
			local config = table.clone(env.config)
			local rm = RemoteManager.new({
				config = config,
				errors = env.errors,
				core = env.core,
				isStudio = false, -- comme dans la place publiée
			})
			h.eq(rm:CanUse(env.player(3003)), true, "ouvert à tous")
			config.RestrictToAllowList = true
			config.AllowedUserIds = { 1001 }
			h.eq(rm:CanUse(env.player(3003)), false, "inconnu refusé")
			h.eq(rm:CanUse(env.player(1001)), true, "sur la liste")
		end)
	end)

	h:test("12b. RemoteManager : validation, permissions, limitation de fréquence", function()
		local RemoteManager = require(script.Parent.Parent.Networking.RemoteManager)
		TestEnv.with(nil, function(env)
			local now = 0
			local rm = RemoteManager.new({
				config = env.config,
				errors = env.errors,
				core = env.core,
				clock = function()
					return now
				end,
			})
			local owner, other = env.player(1001), env.player(2002)
			local ok, e1 = rm:Handle(owner, "Supprimer", {})
			h.no(ok)
			h.hasCode(e1, Code.Malformed)
			local _, e2 = rm:Handle(owner, "Generate", "pas une table")
			h.hasCode(e2, Code.Malformed)
			local _, e3 = rm:Handle(owner, "Generate", { prompt = 42, mode = "CompleteGame" })
			h.hasCode(e3, Code.InvalidPrompt)
			local _, e4 = rm:Handle(owner, "Generate", { prompt = "ok ok", mode = string.rep("m", 100) })
			h.hasCode(e4, Code.InvalidMode)
			local _, e5 = rm:Handle(owner, "Cancel", { requestId = "../../etc" })
			h.hasCode(e5, Code.Malformed)
			local _, e6 = rm:Handle({ UserId = "x" }, "Status", {})
			h.hasCode(e6, Code.InvalidPlayer)
			-- propriété : l'autre joueur ne peut ni annuler ni lire
			local created = env.core:CreateRequest(owner, "Un obby avec des pièces", "CompleteGame")
			local _, e7 = rm:Handle(other, "Cancel", { requestId = created.id })
			h.hasCode(e7, Code.NotAuthorized)
			local _, e8 = rm:Handle(other, "Status", { requestId = created.id })
			h.hasCode(e8, Code.NotAuthorized)
			now += 100 -- recharge les jetons du propriétaire
			h.ok(rm:Handle(owner, "Status", { requestId = created.id }))
			h.ok(rm:Handle(owner, "Cancel", { requestId = created.id }))
		end)
		TestEnv.with(nil, function(env)
			local now = 0
			local rm = RemoteManager.new({
				config = env.config,
				errors = env.errors,
				core = env.core,
				clock = function()
					return now
				end,
				canUse = function(p)
					return p.UserId == 1001
				end,
			})
			local _, denied = rm:Handle(env.player(3003), "Status", { requestId = "abcdefgh1" })
			h.hasCode(denied, Code.NotAuthorized)
			-- limitation : capacité 5, la 6e requête immédiate est refusée, puis rechargement
			local p = env.player(1001)
			local last
			for _ = 1, 6 do
				_, last = rm:Handle(p, "Status", { requestId = "abcdefgh1" })
			end
			h.hasCode(last, Code.RateLimited)
			now += 10
			local _, after = rm:Handle(p, "Status", { requestId = "abcdefgh1" })
			h.no(after and after.code == Code.RateLimited, "les jetons doivent se recharger")
		end)
	end)

	return h
end
