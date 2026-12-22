--!nonstrict
--[[
	CoreTests — noyau : initialisation, modules, demandes, états, annulation, erreurs, permissions.
	Exécution : voir docs/AI_CORE_TESTING.md (Tests.RunAll).
]]

local TestHarness = require(script.Parent.TestHarness)
local TestEnv = require(script.Parent.TestEnv)
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local StateManager = require(script.Parent.Parent.CoreSystems.StateManager)
local DependencyManager = require(script.Parent.Parent.CoreSystems.DependencyManager)

local Code = Constants.ErrorCode
local HAPPY = "Crée un jeu d'aventure avec des plateformes, des pièces à ramasser et une zone d'arrivée"

return function()
	local h = TestHarness.new("CoreTests")

	h:test("1. Initialisation du AI CORE", function()
		TestEnv.with(nil, function(env)
			h.ok(env.initOk, "Initialize doit réussir")
			h.ok(env.core:IsInitialized())
			local ok = env.core:Initialize() -- idempotent
			h.ok(ok)
		end)
	end)

	h:test("2. Enregistrement des modules", function()
		TestEnv.with(nil, function(env)
			local names = {}
			for _, m in ipairs(env.core._registry:List()) do
				table.insert(names, m.name)
			end
			for _, n in ipairs({
				"PromptEngine",
				"PlanningEngine",
				"GameBuilder",
				"QualityEngine",
				"RepairEngine",
				"SaveManager",
				"MechanicRegistry",
				"AIProfileManager",
			}) do
				h.contains(names, n, "modules enregistrés")
			end
		end)
	end)

	h:test("3. Création d'une demande (propriétaire, état, version)", function()
		TestEnv.with(nil, function(env)
			local req, err = env.core:CreateRequest(env.player(1001), HAPPY, Constants.Modes.CompleteGame)
			h.ok(req, err and err.message)
			h.eq(req.state, "Pending")
			h.eq(req.userId, 1001)
			h.eq(req.engineVersion, Constants.ENGINE_VERSION)
			h.ok(type(req.id) == "string" and #req.id > 0)
			h.eq(req.data, nil, "data interne ne doit pas être exposé")
		end)
	end)

	h:test("4. Validation du prompt et du mode", function()
		TestEnv.with(nil, function(env)
			local p = env.player()
			local _, e1 = env.core:CreateRequest(p, "", "CompleteGame")
			h.hasCode(e1, Code.PromptEmpty)
			local _, e2 = env.core:CreateRequest(p, "   \n  ", "CompleteGame")
			h.hasCode(e2, Code.PromptEmpty)
			local _, e3 = env.core:CreateRequest(p, string.rep("a", env.config.MaxPromptLength + 1), "CompleteGame")
			h.hasCode(e3, Code.PromptTooLong)
			local _, e4 = env.core:CreateRequest(p, 42, "CompleteGame")
			h.hasCode(e4, Code.InvalidPrompt)
			local _, e5 = env.core:CreateRequest(p, HAPPY, "NimporteQuoi")
			h.hasCode(e5, Code.InvalidMode)
			local _, e6 = env.core:CreateRequest(p, HAPPY, nil)
			h.hasCode(e6, Code.InvalidMode)
			local _, e7 = env.core:CreateRequest(nil, HAPPY, "CompleteGame")
			h.hasCode(e7, Code.InvalidPlayer)
			local _, e8 = env.core:CreateRequest({ UserId = -5 }, HAPPY, "CompleteGame")
			h.hasCode(e8, Code.InvalidPlayer)
		end)
	end)

	h:test("4b. Anti-doublon et limite de demandes simultanées", function()
		TestEnv.with({ config = { DuplicateWindowSeconds = 60, MaxActiveRequestsPerUser = 2 } }, function(env)
			local p = env.player()
			local r1 = env.core:CreateRequest(p, HAPPY, "CompleteGame")
			h.ok(r1)
			local _, dup = env.core:CreateRequest(p, "  " .. HAPPY:upper() .. " ", "CompleteGame")
			h.hasCode(dup, Code.DuplicateRequest)
			h.ok(env.core:CreateRequest(p, "Un obby avec des obstacles", "CompleteGame"))
			local _, many = env.core:CreateRequest(p, "Un jeu avec des pièces", "CompleteGame")
			h.hasCode(many, Code.TooManyRequests)
			-- un autre joueur n'est pas affecté
			h.ok(env.core:CreateRequest(env.player(2002), HAPPY, "CompleteGame"))
		end)
	end)

	h:test("5. Gestion des états (transitions autorisées/interdites)", function()
		h.ok(StateManager.CanTransition("Pending", "Running"))
		h.ok(StateManager.CanTransition("Running", "Completed"))
		h.ok(StateManager.CanTransition("Failed", "Running"))
		h.no(StateManager.CanTransition("Completed", "Running"))
		h.no(StateManager.CanTransition("Cancelled", "Running"))
		h.no(StateManager.CanTransition("Pending", "Completed"))
		h.no(StateManager.CanTransition("Inconnu", "Running"))
		TestEnv.with(nil, function(env)
			local fake = { id = "x", state = "Completed", history = {}, updatedAt = 0 }
			local ok, err = env.deps.StateManager:Transition(fake, "Running")
			h.no(ok)
			h.hasCode(err, Code.InvalidTransition)
			h.eq(fake.state, "Completed", "l'état ne doit pas changer")
		end)
	end)

	h:test("6. Annulation (propriétaire, double annulation, tiers)", function()
		TestEnv.with(nil, function(env)
			local p = env.player(1001)
			local req = env.core:CreateRequest(p, HAPPY, "CompleteGame")
			local _, notOwner = env.core:CancelRequest(req.id, env.player(2002))
			h.hasCode(notOwner, Code.NotAuthorized)
			h.ok(env.core:CancelRequest(req.id, p))
			h.eq(env.core:GetStatus(req.id, p).state, "Cancelled")
			local ok2, again = env.core:CancelRequest(req.id, p)
			h.no(ok2)
			h.hasCode(again, Code.InvalidTransition)
			-- une demande annulée ne peut pas être démarrée
			local _, startErr = env.core:StartRequest(req.id, p)
			h.hasCode(startErr, Code.InvalidTransition)
		end)
	end)

	h:test("7. Module absent -> Initialize échoue proprement", function()
		TestEnv.with({ omit = { PromptEngine = true }, skipInit = true }, function(env)
			local ok, errs = env.core:Initialize()
			h.no(ok)
			h.hasCode(errs[1], Code.ModuleMissing)
			h.no(env.core:IsInitialized())
			local _, e = env.core:Generate(env.player(), HAPPY, "CompleteGame")
			h.hasCode(e, Code.NotInitialized)
		end)
	end)

	h:test("7b. Module sans méthode requise -> MODULE_INVALID", function()
		TestEnv.with({ skipInit = true }, function(env)
			env.deps.PromptEngine = {} -- n'implémente pas Analyze
			local ok, errs = env.core:Initialize()
			h.no(ok)
			h.hasCode(errs[1], Code.ModuleInvalid)
		end)
	end)

	h:test("7c. Dépendance de mécanique manquante -> Initialize échoue", function()
		TestEnv.with({ skipInit = true }, function(env)
			local registered = env.deps.MechanicRegistry:Register({
				id = "Orpheline",
				name = "Orpheline",
				description = "test",
				version = "1.0.0",
				params = {},
				dependencies = { "NExistePas" },
				builder = "Builders.Orpheline",
				events = {},
				tests = {},
				status = "Planned",
			})
			h.ok(registered)
			local ok, errs = env.core:Initialize()
			h.no(ok)
			h.hasCode(errs[1], Code.DependencyMissing)
		end)
	end)

	h:test("7d. DependencyManager : ordre, manquant, cycle", function()
		local r = DependencyManager.Resolve({ A = { "B" }, B = { "C" }, C = {} })
		h.eq(table.concat(r.order, ","), "C,B,A")
		local m = DependencyManager.Resolve({ A = { "Z" } })
		h.eq(#m.missing, 1)
		local c = DependencyManager.Resolve({ A = { "B" }, B = { "A" } })
		h.ok(c.cycle ~= nil, "cycle attendu")
	end)

	h:test("8. Timeout d'une demande Running", function()
		TestEnv.with(nil, function(env)
			local p = env.player()
			local created = env.core:CreateRequest(p, HAPPY, "CompleteGame")
			local raw = env.deps.RequestManager:Get(created.id)
			env.deps.StateManager:Transition(raw, "Running", "test")
			env.advance(env.config.MaxRequestDurationSeconds + 5)
			h.eq(env.deps.RequestManager:CheckTimeouts(), 1)
			h.eq(raw.state, "Failed")
			h.eq(raw.errors[1].code, Code.Timeout)
		end)
	end)

	h:test("9. Nettoyage des demandes terminées", function()
		TestEnv.with(nil, function(env)
			local p = env.player()
			local created = env.core:CreateRequest(p, HAPPY, "CompleteGame")
			env.core:CancelRequest(created.id, p)
			env.advance(env.config.FinishedRequestTTLSeconds + 1)
			h.eq(env.deps.RequestManager:Cleanup(), 1)
			local _, e = env.core:GetRequest(created.id, p)
			h.hasCode(e, Code.RequestNotFound)
		end)
	end)

	h:test("12. Permissions : un joueur ne lit/annule/démarre pas la demande d'un autre", function()
		TestEnv.with(nil, function(env)
			local owner, other = env.player(1001), env.player(2002)
			local req = env.core:CreateRequest(owner, HAPPY, "CompleteGame")
			local _, e1 = env.core:GetRequest(req.id, other)
			h.hasCode(e1, Code.NotAuthorized)
			local _, e2 = env.core:GetStatus(req.id, other)
			h.hasCode(e2, Code.NotAuthorized)
			local _, e3 = env.core:StartRequest(req.id, other)
			h.hasCode(e3, Code.NotAuthorized)
			local _, e4 = env.core:GetStatus(req.id, nil)
			h.hasCode(e4, Code.InvalidPlayer)
			local _, e5 = env.core:GetStatus("inexistant", owner)
			h.hasCode(e5, Code.RequestNotFound)
			h.eq(env.core:GetStatus(req.id, owner).id, req.id)
		end)
	end)

	return h
end
