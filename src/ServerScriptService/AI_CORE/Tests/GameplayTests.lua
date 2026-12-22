--!nonstrict
--[[
	GameplayTests — version 0.3.0 : points de contrôle, chrono, vies, décors, objets par joueur,
	« Rejouer », catalogue, résumé en direct, un seul jeu actif par joueur.

	Les règles du runtime sont appelées directement via son contrôleur, avec des joueurs simulés
	(SetAttribute/GetAttribute) : on teste les RÈGLES, pas la physique. Les collisions réelles
	(Touched, sauts) restent à vérifier en Play.
]]

local TestHarness = require(script.Parent.TestHarness)
local TestEnv = require(script.Parent.TestEnv)
local RemoteManager = require(script.Parent.Parent.Networking.RemoteManager)
local AdventureRuntime = require(script.Parent.Parent.Runtime.AdventureRuntime)
local PromptEngine = require(script.Parent.Parent.Engines.PromptEngine)
local ErrorManager = require(script.Parent.Parent.CoreSystems.ErrorManager)
local CollectionService = game:GetService("CollectionService")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))

local Attr = Constants.PlayerAttr
local Modes = Constants.Modes
local FULL =
	"Un obby de lave avec un chrono, 4 checkpoints, 3 vies, 12 plateformes et 6 pièces, il faut atteindre l'arrivée"

local function containerOf(env, requestId)
	local root = env.parent:FindFirstChild(env.config.GeneratedContainerName)
	return root and root:FindFirstChild(requestId)
end

local function tagged(container, tag)
	local out = {}
	for _, inst in ipairs(CollectionService:GetTagged(tag)) do
		if inst:IsDescendantOf(container) then
			table.insert(out, inst)
		end
	end
	table.sort(out, function(a, b)
		return (a:GetAttribute("AIC_Index") or a:GetAttribute("AIC_Order") or 0)
			< (b:GetAttribute("AIC_Index") or b:GetAttribute("AIC_Order") or 0)
	end)
	return out
end

local function fakePlayer(id)
	local attrs = {}
	return {
		UserId = id,
		SetAttribute = function(_, k, v)
			attrs[k] = v
		end,
		GetAttribute = function(_, k)
			return attrs[k]
		end,
	}
end

local function analyze(text)
	local engine = PromptEngine.new(ErrorManager.new())
	local catalog = {}
	-- catalogue réel (mots-clés des définitions)
	for _, child in ipairs(script.Parent.Parent.Engines.Mechanics:GetChildren()) do
		for _, def in ipairs(require(child)) do
			table.insert(catalog, { id = def.id, keywords = def.keywords })
		end
	end
	return engine:Analyze(text, catalog)
end

local function ids(analysis)
	local out = {}
	for _, m in ipairs(analysis.mechanics) do
		table.insert(out, m.id)
	end
	return out
end

-- génère FULL et renvoie env, req, container, controller
local function generateFull(env)
	local req, err = env.core:Generate(env.player(3001), FULL, Modes.CompleteGame)
	assert(req, err and err.message)
	local c = containerOf(env, req.id)
	return req, c, c and AdventureRuntime.GetController(c)
end

return function()
	local h = TestHarness.new("GameplayTests")

	h:test("G1. Analyse : chrono, checkpoints, vies, décor lave et quantités", function()
		local a = analyze(FULL)
		local list = ids(a)
		for _, id in ipairs({ "Timer", "Checkpoints", "Lives", "Parkour" }) do
			h.contains(list, id, "mécaniques")
		end
		h.contains(a.constraints, "Theme:Lava", "contraintes")
		h.eq(a.quantities.checkpoints, 4, "checkpoints")
		h.eq(a.quantities.lives, 3, "vies")
		h.eq(a.quantities.platforms, 12, "plateformes")
	end)

	h:test("G2. Quantités : la dernière citée l'emporte ; minutes converties", function()
		local a = analyze("un obby avec 8 pièces. Mets 20 pièces")
		h.eq(a.quantities.collectibles, 20)
		local b = analyze("un obby contre la montre en 2 minutes")
		h.eq(b.quantities.seconds, 120)
		h.contains(ids(b), "Timer", "mécaniques")
	end)

	h:test("G3. Génération complète : tout est construit, contrôlé et décoré", function()
		TestEnv.with(nil, function(env)
			local req, c = generateFull(env)
			h.eq(
				req.state,
				"Completed",
				"état : "
					.. tostring(req.state)
					.. " "
					.. table.concat(req.result and req.result.reviewReasons or {}, ",")
			)
			h.ok(req.result.qualityPassed, "contrôles qualité")
			for _, id in ipairs({ "Checkpoints", "Timer", "Lives" }) do
				h.contains(req.result.built, id, "construit")
			end
			h.eq(#tagged(c, Constants.Tags.Checkpoint), 4, "points de contrôle")
			h.eq(c:GetAttribute("AIC_TimerEnabled"), true)
			h.eq(c:GetAttribute("AIC_Lives"), 3)
			h.eq(c:GetAttribute("AIC_Theme"), "Lava")
			h.eq(req.result.theme, "Lava")
			h.eq(c:FindFirstChild("Ground").Material, Enum.Material.Basalt, "matériau du sol")
			for _, hz in ipairs(tagged(c, Constants.Tags.Hazard)) do
				h.eq(hz.Material, Enum.Material.Neon, "danger lisible")
			end
		end)
	end)

	h:test("G4. Objets par joueur : chacun ramasse les siens, une seule fois", function()
		TestEnv.with(nil, function(env)
			local _, c, ctl = generateFull(env)
			h.ok(ctl, "contrôleur du runtime")
			local a, b = fakePlayer(1), fakePlayer(2)
			ctl.initPlayer(a)
			ctl.initPlayer(b)
			local first = tagged(c, Constants.Tags.Collectible)[1]
			h.ok(ctl.collect(a, first), "A ramasse")
			h.no(ctl.collect(a, first), "A ne ramasse pas deux fois")
			h.ok(ctl.collect(b, first), "B ramasse le même objet dans SA partie")
			h.eq(a:GetAttribute(Attr.Collected), 1)
			h.eq(a:GetAttribute(Attr.Taken), tostring(first:GetAttribute("AIC_Index")))
			h.eq(first.Transparency, 0, "l'objet reste visible côté serveur")
		end)
	end)

	h:test("G5. Arrivée : refus s'il manque des objets, puis victoire chronométrée", function()
		TestEnv.with(nil, function(env)
			local _, c, ctl = generateFull(env)
			local p = fakePlayer(1)
			ctl.initPlayer(p)
			h.no(ctl.reachGoal(p), "objets manquants")
			h.ok(type(p:GetAttribute(Attr.Toast)) == "string", "message au joueur")
			local required = c:GetAttribute("AIC_Required")
			for i, part in ipairs(tagged(c, Constants.Tags.Collectible)) do
				if i > required then
					break
				end
				ctl.collect(p, part)
			end
			h.ok(ctl.reachGoal(p), "victoire")
			h.eq(p:GetAttribute(Attr.Won), true)
			h.eq(type(p:GetAttribute(Attr.FinishTime)), "number", "temps final")
			h.eq(p:GetAttribute(Attr.BestTime), p:GetAttribute(Attr.FinishTime), "record")
			h.no(ctl.reachGoal(p), "une seule victoire")
		end)
	end)

	h:test("G6. Points de contrôle : seul un point plus avancé est retenu", function()
		TestEnv.with(nil, function(env)
			local _, c, ctl = generateFull(env)
			local p = fakePlayer(1)
			ctl.initPlayer(p)
			local cps = tagged(c, Constants.Tags.Checkpoint)
			h.eq(p:GetAttribute(Attr.CheckpointTotal), #cps)
			h.ok(ctl.reachCheckpoint(p, cps[2]))
			h.no(ctl.reachCheckpoint(p, cps[1]), "retour en arrière ignoré")
			h.eq(p:GetAttribute(Attr.Checkpoint), 2)
		end)
	end)

	h:test("G7. Vies : chaque mort en coûte une ; à zéro, la partie recommence", function()
		TestEnv.with(nil, function(env)
			local _, c, ctl = generateFull(env)
			local p = fakePlayer(1)
			ctl.initPlayer(p)
			ctl.collect(p, tagged(c, Constants.Tags.Collectible)[1])
			ctl.reachCheckpoint(p, tagged(c, Constants.Tags.Checkpoint)[1])
			ctl.died(p)
			ctl.died(p)
			h.eq(p:GetAttribute(Attr.Lives), 1, "après 2 morts")
			h.eq(p:GetAttribute(Attr.Collected), 1, "objets conservés tant qu'il reste des vies")
			ctl.died(p)
			h.eq(p:GetAttribute(Attr.Lives), 3, "vies rendues")
			h.eq(p:GetAttribute(Attr.Collected), 1, "objets conservés")
			h.eq(p:GetAttribute(Attr.Checkpoint), 0, "retour au départ")
			h.ok(p:GetAttribute(Attr.Taken) ~= "", "objet toujours marqué pris")
			ctl.reset(p)
			h.eq(p:GetAttribute(Attr.Collected), 0, "Rejouer remet les objets à zéro")
		end)
	end)

	h:test("G15. Aimant : objet tout proche ramassé, une seule fois", function()
		TestEnv.with(nil, function(env)
			local _, c, ctl = generateFull(env)
			local p = fakePlayer(1)
			ctl.initPlayer(p)
			local item = tagged(c, Constants.Tags.Collectible)[1]
			h.eq(ctl.magnet(p, item.Position + Vector3.new(0, 500, 0)), 0, "trop loin")
			h.eq(ctl.magnet(p, item.Position + Vector3.new(0, 4, 0)), 1, "à 4 studs")
			h.eq(ctl.magnet(p, item.Position), 0, "déjà pris")
			h.eq(p:GetAttribute(Attr.Collected), 1)
		end)
	end)

	h:test("G8. Rejouer : nouvelle partie, record conservé", function()
		TestEnv.with(nil, function(env)
			local _, c, ctl = generateFull(env)
			local p = fakePlayer(1)
			ctl.initPlayer(p)
			for _, part in ipairs(tagged(c, Constants.Tags.Collectible)) do
				ctl.collect(p, part)
			end
			ctl.reachGoal(p)
			local best = p:GetAttribute(Attr.BestTime)
			h.eq(AdventureRuntime.ResetPlayer(p), 1, "partie relancée")
			h.eq(p:GetAttribute(Attr.Won), false)
			h.eq(p:GetAttribute(Attr.Collected), 0)
			h.eq(p:GetAttribute(Attr.FinishTime), nil)
			h.eq(p:GetAttribute(Attr.BestTime), best, "record conservé")
			h.eq(AdventureRuntime.ResetPlayer(fakePlayer(99)), 0, "joueur sans partie")
		end)
	end)

	h:test("G9. Un seul jeu actif par joueur : la version précédente est retirée", function()
		TestEnv.with(nil, function(env)
			local p = env.player(3002)
			local first = env.core:Generate(p, "un obby avec 5 plateformes", Modes.CompleteGame)
			env.advance(60)
			local second = env.core:Generate(p, "un obby avec 6 plateformes", Modes.CompleteGame)
			h.ok(first and second, "deux générations")
			h.eq(containerOf(env, first.id), nil, "ancienne version retirée")
			h.ok(containerOf(env, second.id), "nouvelle version présente")
			local other = env.core:Generate(env.player(3003), "un obby avec 5 plateformes", Modes.CompleteGame)
			h.ok(
				containerOf(env, other.id) and containerOf(env, second.id),
				"le jeu d'un autre joueur n'est pas touché"
			)
		end)
	end)

	h:test("G10. Décor inconnu ignoré ; Bonbons appliqué sans changer la géométrie", function()
		TestEnv.with(nil, function(env)
			local builder = env.deps.GameBuilder
			local structure = builder:CreateStructure(
				{ mechanics = { "Exploration" }, title = "t", theme = "Inexistant" },
				"test-theme-0001"
			)
			h.eq(structure.theme, nil, "thème inconnu")
			local candy = builder:CreateStructure(
				{ mechanics = { "Exploration", "Parkour" }, title = "t", theme = "Candy" },
				"test-theme-0002"
			)
			local plain =
				builder:CreateStructure({ mechanics = { "Exploration", "Parkour" }, title = "t" }, "test-theme-0002")
			local built = builder:Build(plain)
			local positions = {}
			for _, pl in ipairs(tagged(built.container, Constants.Tags.Platform)) do
				table.insert(positions, pl.Position)
			end
			local themed = builder:Build(candy)
			local after = tagged(themed.container, Constants.Tags.Platform)
			h.eq(#after, #positions, "même nombre de plateformes")
			for i, pl in ipairs(after) do
				h.eq(pl.Position, positions[i], "même position")
			end
			h.eq(themed.container:GetAttribute("AIC_Theme"), "Candy")
		end)
	end)

	h:test("G11. Catalogue : mécaniques avec statut réel et décors", function()
		TestEnv.with(nil, function(env)
			local catalog = env.core:GetCatalog()
			h.ok(catalog, "catalogue")
			local status = {}
			for _, m in ipairs(catalog.mechanics) do
				status[m.id] = m.status
			end
			for _, id in ipairs({ "Checkpoints", "Timer", "Lives", "Parkour" }) do
				h.eq(status[id], "Implemented", id)
			end
			h.eq(status.Zombies, "Planned", "Zombies non programmé")
			h.eq(#catalog.themes, 6, "décors")
		end)
	end)

	h:test("G12. Réseau : Rejouer ouvert à tous, Catalogue réservé", function()
		TestEnv.with(nil, function(env)
			local remotes = RemoteManager.new({
				config = env.config,
				errors = env.errors,
				core = env.core,
				canUse = function()
					return false
				end,
				clock = function()
					return 0
				end,
			})
			local p = env.player(3004)
			h.ok(remotes:Handle(p, "Restart", {}), "Rejouer accepté sans accès au AI CORE")
			local ok, err = remotes:Handle(p, "Catalog", {})
			h.no(ok, "catalogue refusé")
			h.hasCode(err, Constants.ErrorCode.NotAuthorized)
		end)
	end)

	h:test("G13. Résumé de fin de génération poussé en direct à la conversation", function()
		TestEnv.with(nil, function(env)
			local received = {}
			env.core:OnConversation(function(userId, conversationId, turn)
				table.insert(received, { userId = userId, conversationId = conversationId, turn = turn })
			end)
			local p = env.player(3005)
			local reply = env.core:Chat(p, FULL, nil, Modes.CompleteGame)
			if reply.action == "ask" then
				reply = env.core:Chat(p, "go", reply.conversationId, Modes.CompleteGame)
			end
			h.ok(reply.requestId, "génération lancée")
			env.core:StartRequest(reply.requestId, p)
			h.eq(#received, 1, "un résumé reçu")
			h.eq(received[1].userId, 3005)
			h.eq(received[1].conversationId, reply.conversationId)
			h.ok(
				received[1].turn.text:find("Décor : Volcan", 1, true),
				"le résumé mentionne le décor : " .. received[1].turn.text
			)
		end)
	end)

	h:test("G14. Conversation : le dernier décor et la dernière difficulté cités l'emportent", function()
		local a = analyze("un obby facile de lave. Décor espace. Plus difficile")
		h.contains(a.constraints, "Theme:Space", "contraintes")
		h.contains(a.constraints, "Difficulty:Hard", "contraintes")
		h.no(table.find(a.constraints, "Theme:Lava"), "lave remplacée")
		h.no(table.find(a.constraints, "Difficulty:Easy"), "facile remplacé")
		local b = analyze("un obby difficile. finalement plus facile")
		h.contains(b.constraints, "Difficulty:Easy", "contraintes")
	end)

	return h
end
