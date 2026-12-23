--!nonstrict
-- CreationTests — carte du but, mode Modifier, création en un appui, prochaine étape.

local TestHarness = require(script.Parent.TestHarness)
local TestEnv = require(script.Parent.TestEnv)
local AdventureRuntime = require(script.Parent.Parent.Runtime.AdventureRuntime)
local StudioRanking = require(script.Parent.Parent.Economy.StudioRanking)
local ThemeGate = require(script.Parent.Parent.Economy.ThemeGate)
local CreationNet = require(script.Parent.Parent.Creation.CreationNet)
local CreationService = require(script.Parent.Parent.Creation.CreationService)
local HubManager = require(script.Parent.Parent.World.HubManager)
local Recipes = require(script.Parent.Parent.Engines.Recipes)
local StudioService = require(script.Parent.Parent.World.City.StudioService)
local CollectionService = game:GetService("CollectionService")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Config = require(Shared:WaitForChild("Config"))
local Constants = require(Shared:WaitForChild("Constants"))
local Ideas = require(Shared:WaitForChild("CreateIdeas"))
local NextStep = require(Shared:WaitForChild("NextStep"))

local Attr, Tags = Constants.PlayerAttr, Constants.Tags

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

local function firstTagged(container, tag)
	for _, inst in ipairs(container:GetDescendants()) do
		if CollectionService:HasTag(inst, tag) then
			return inst
		end
	end
	return nil
end

local function build(env, player, text)
	local req, err = env.core:Generate(player, text, Constants.Modes.CompleteGame)
	assert(req, err and err.message)
	local container = env.parent:FindFirstChild(env.config.GeneratedContainerName):FindFirstChild(req.id)
	return AdventureRuntime.GetController(container), container
end

local OBBY = "Un obby de lave avec 12 plateformes et 6 pièces, il faut atteindre l'arrivée"

local function withGame(fn)
	TestEnv.with(nil, function(env)
		local ctl, container = build(env, env.player(4001), OBBY)
		fn(ctl, container, fakePlayer(4001), env)
	end)
end

-- ville sans décor (aucune Instance), studios et création branchés comme dans init.server
local function withCreation(fn, service)
	local config = table.clone(Config)
	local hub = HubManager.new({ config = config })
	local requests = { DuplicateWindowSeconds = 15, MaxActiveRequestsPerUser = 1, SaveRetryDelaySeconds = 0 }
	TestEnv.with({ hub = hub, dataStoreService = service, config = requests }, function(env)
		local online = {}
		env.hub = hub
		env.studios = StudioService.new({
			hub = hub,
			notify = function() end,
			findPlayer = function(id)
				return online[id]
			end,
		})
		env.stood, env.pushed, env.started, env.published = 0, {}, 0, {}
		env.profiles = {}
		env.core:SetProfileSource(function(userId)
			return env.profiles[userId]
		end)
		env.creation = CreationService.new({
			core = env.core,
			studios = env.studios,
			hub = hub,
			runtime = AdventureRuntime,
			save = env.deps.SaveManager,
			pc = {
				StandForGame = function()
					env.stood += 1
				end,
			},
			bloxhub = {
				GetProfile = function(_, userId)
					return env.profiles[userId]
				end,
				PublishedName = function(_, _, projectId)
					return env.published[projectId]
				end,
				Snapshot = function(_, userId)
					local profile, draft = env.profiles[userId], env.core:GetLastDraft(userId)
					return profile
						and {
							totalVisits = profile.totalVisits,
							level = 1,
							levelAt = 0,
							nextLevelAt = 200,
							games = {},
							draft = draft and { finished = draft.finished, published = false },
						}
				end,
			},
		})
		env.creation.push = function(userId, kind, data)
			table.insert(env.pushed, { userId = userId, kind = kind, data = data })
			if env.onPush then
				env.onPush(kind, data)
			end
		end
		local start = env.core.StartRequest
		env.core.StartRequest = function(...)
			env.started += 1
			return start(...)
		end
		function env.join(id)
			local p = fakePlayer(id)
			p.DisplayName = "Joueur" .. id
			online[id] = p
			env.profiles[id] = { purchases = {}, totalVisits = 0 }
			env.creation:OnJoin(p)
			return p
		end
		function env.leave(p)
			online[p.UserId] = nil
			env.creation:OnLeave(p)
			env.studios:OnPlayerRemoving(p)
		end
		function env.games(p)
			local n = 0
			local root = env.parent:FindFirstChild(env.config.GeneratedContainerName)
			for _, c in ipairs(root and root:GetChildren() or {}) do
				n += c:GetAttribute("AIC_UserId") == p.UserId and 1 or 0
			end
			return n
		end
		function env.last(kind)
			for i = #env.pushed, 1, -1 do
				if env.pushed[i].kind == kind then
					return env.pushed[i].data
				end
			end
			return nil
		end
		fn(env, env.creation)
	end)
end

return function()
	local h = TestHarness.new("CreationTests")

	h:test("Carte du but : à l'entrée, le jeu ne peut ni blesser ni compter", function()
		withGame(function(ctl, container, p)
			ctl.enter(p)
			h.ok((p:GetAttribute(Attr.Brief) or 0) > workspace:GetServerTimeNow(), "fin de carte à venir")
			h.ok(#container:GetAttribute("AIC_Title") > 0, "le jeu porte son titre")
			h.eq(p:GetAttribute(Attr.Title), container:GetAttribute("AIC_Title"))
			h.no(ctl.hitHazard(p), "danger")
			h.no(ctl.collect(p, firstTagged(container, Tags.Collectible)), "objet")
			h.no(ctl.takeBonus(p, firstTagged(container, Tags.Bonus)), "étoile")
			h.no(ctl.takePower(p, firstTagged(container, Tags.PowerUp)), "pouvoir")
			h.no(ctl.reachGoal(p), "arrivée")
			h.eq(p:GetAttribute(Attr.Toast), nil, "aucun message par-dessus la carte")
		end)
	end)

	h:test("Carte du but : la fermer lance la partie et le chrono", function()
		withGame(function(ctl, _, p)
			ctl.enter(p)
			ctl.stateOf(p).startedAt -= 50
			h.ok(AdventureRuntime.Ready(p))
			h.eq(p:GetAttribute(Attr.Brief), nil)
			h.ok(math.abs(ctl.stateOf(p).startedAt - workspace:GetServerTimeNow()) < 0.2, "chrono remis à zéro")
			h.ok(ctl.hitHazard(p), "le danger est de retour")
			h.no(AdventureRuntime.Ready(p), "déjà fermée")
		end)
	end)

	h:test("Carte du but : ni chrono ni lave tant qu'elle est ouverte", function()
		TestEnv.with(nil, function(env)
			local ctl = build(
				env,
				env.player(4001),
				"Une tour de 12 plateformes avec de la lave qui monte et un chrono de 90 secondes"
			)
			local p = fakePlayer(9)
			ctl.enter(p)
			h.eq(p:GetAttribute(Attr.RunStart), nil, "chrono")
			h.eq(p:GetAttribute(Attr.Lava), nil, "lave")
			AdventureRuntime.Ready(p)
			h.ok(p:GetAttribute(Attr.RunStart), "chrono lancé")
			h.ok(p:GetAttribute(Attr.Lava), "lave lancée")
		end)
	end)

	h:test("Carte du but : elle se ferme seule, et Rejouer ne la remontre pas", function()
		withGame(function(ctl, _, p)
			ctl.enter(p)
			ctl.update(p)
			h.ok(p:GetAttribute(Attr.Brief), "encore ouverte")
			ctl.stateOf(p).heldUntil = 1
			ctl.update(p)
			h.eq(p:GetAttribute(Attr.Brief), nil)
			h.ok(ctl.hitHazard(p))
			ctl.reset(p)
			h.eq(p:GetAttribute(Attr.Brief), nil)
			h.ok(ctl.hitHazard(p))
		end)
	end)

	h:test("Modifier : le créateur est protégé jusqu'à ce qu'il teste", function()
		withGame(function(ctl, _, p)
			ctl.enter(p)
			h.ok(AdventureRuntime.SetEditing(p, true))
			h.eq(p:GetAttribute(Attr.Editing), true)
			h.eq(p:GetAttribute(Attr.Brief), nil, "la carte se ferme")
			h.no(ctl.hitHazard(p))
			h.no(AdventureRuntime.Ready(p), "Ready ne sort pas du mode Modifier")
			local lives = p:GetAttribute(Attr.Lives)
			ctl.died(p)
			h.eq(p:GetAttribute(Attr.Lives), lives, "une mort ne coûte rien")
			ctl.update(p)
			h.no(ctl.hitHazard(p), "toujours protégé après une mort")
			h.ok(AdventureRuntime.SetEditing(p, false))
			h.eq(p:GetAttribute(Attr.Editing), nil)
			h.ok(ctl.hitHazard(p), "la partie de test commence")
		end)
	end)

	h:test("Son jeu : le créateur est reconnu chez lui, pas un visiteur, plus après son départ", function()
		withGame(function(ctl, _, p, env)
			ctl.enter(p)
			h.eq(p:GetAttribute(Attr.Own), true)
			local visitor = fakePlayer(78)
			ctl.enter(visitor)
			h.eq(visitor:GetAttribute(Attr.Own), nil)
			build(env, env.player(4003), OBBY).enter(p)
			h.eq(p:GetAttribute(Attr.Own), nil, "chez un autre")
			ctl.enter(p)
			h.eq(p:GetAttribute(Attr.Own), true, "de retour")
			AdventureRuntime.LeavePlayer(p)
			h.eq(p:GetAttribute(Attr.Own), nil)
		end)
	end)

	h:test("Modifier : refusé à un visiteur et à qui ne joue pas", function()
		withGame(function(ctl, _, p)
			local visitor = fakePlayer(77)
			ctl.enter(visitor)
			local good, why = AdventureRuntime.SetEditing(visitor, true)
			h.eq(good, false)
			h.ok(type(why) == "string" and #why > 0)
			h.eq(visitor:GetAttribute(Attr.Editing), nil)
			h.ok(visitor:GetAttribute(Attr.Brief), "sa carte reste")
			h.eq((AdventureRuntime.SetEditing(p, true)), false, "hors d'un jeu")
		end)
	end)

	h:test("Modifier : le mode survit à la reconstruction du jeu, pas au départ", function()
		withGame(function(ctl, _, p, env)
			ctl.enter(p)
			h.ok(AdventureRuntime.SetEditing(p, true))
			local again = build(env, env.player(4001), "Une tour de glace de 10 plateformes avec une arrivée")
			h.ok(again ~= ctl, "nouveau jeu")
			again.enter(p)
			h.eq(p:GetAttribute(Attr.Editing), true)
			h.eq(p:GetAttribute(Attr.Brief), nil, "pas de carte")
			h.no(again.hitHazard(p))
			h.ok(AdventureRuntime.LeavePlayer(p))
			again.enter(p)
			h.eq(p:GetAttribute(Attr.Editing), nil, "partir termine la modification")
			h.ok(p:GetAttribute(Attr.Brief))
		end)
	end)

	h:test("Modifier : aller dans le jeu d'un autre termine la modification", function()
		withGame(function(ctl, _, p, env)
			ctl.enter(p)
			AdventureRuntime.SetEditing(p, true)
			local other = build(env, env.player(4002), OBBY)
			other.enter(p)
			h.eq(p:GetAttribute(Attr.Editing), nil)
			ctl.enter(p)
			h.eq(p:GetAttribute(Attr.Editing), nil)
		end)
	end)

	-- ------------------------------------------------------------ créer

	h:test("Images : exactement les genres du générateur, et chacune donne le sien", function()
		h.eq(#Ideas.MAIN, 6)
		h.eq(#Ideas.MAIN + #Ideas.MORE, #Recipes.List())
		local seen = {}
		for _, list in ipairs({ Ideas.MAIN, Ideas.MORE }) do
			for _, idea in ipairs(list) do
				h.ok(Recipes.Get(idea.id), idea.id)
				h.no(seen[idea.id], "en double : " .. idea.id)
				seen[idea.id] = true
				h.ok(#idea.name > 0 and #idea.line > 0 and #idea.theme > 0, "incomplète : " .. idea.id)
			end
		end
		TestEnv.with(nil, function(env)
			local words = env.deps.MechanicRegistry:GetKeywordCatalog()
			for _, recipe in ipairs(Recipes.List()) do
				h.eq(env.deps.PromptEngine:Analyze(Recipes.PromptFor(recipe.id), words).recipe, recipe.id)
				local random = Random.new(1)
				for _ = 1, 4 do
					local prompt = Recipes.PromptFor(recipe.id, random)
					h.eq(env.deps.PromptEngine:Analyze(prompt, words).recipe, recipe.id, prompt)
				end
			end
		end)
	end)

	h:test("Créer : une image suffit, sans studio ni question", function()
		withCreation(function(env, creation)
			local p = env.join(1)
			h.eq(env.studios:RoleOf(1), nil, "pas encore de studio")
			h.ok(creation:Create(p, { id = "tower" }))
			h.eq(select(2, env.studios:RoleOf(1)), "owner", "studio attribué")
			h.eq(env.core:GetLastDraft(1).recipe, "tower")
			h.eq(env.games(p), 1)
			h.eq(env.stood, 1, "se lève du PC")
			h.eq(env.core:GetLastDraft(1).theme, Ideas.MAIN[2].theme, "le décor de l'image")
			h.eq(env.last("Building").origin.x, env.hub:GetPlotOrigin(1).x, "terrain à regarder")
			h.ok(p:GetAttribute(Attr.Game), "dans son jeu")
			h.eq(env.last("Built").ok, true)
			h.ok(creation:Create(p, { id = "race" }), "un autre, tout de suite après")
			h.eq(env.core:GetLastDraft(1).recipe, "race")
			h.eq(env.games(p), 1, "il remplace le premier")
			h.eq(#creation:Projects(1), 2, "le premier reste dans Mes projets")
			h.eq(creation:Projects(1)[1].projectId, env.core:GetLastDraft(1).projectId, "récent d'abord")
		end)
	end)

	h:test("Créer : deux appuis ne lancent qu'une construction", function()
		withCreation(function(env, creation)
			local p = env.join(1)
			local second
			env.onPush = function(kind)
				if kind == "Building" and not second then
					second = { creation:Create(p, { id = "race" }) }
				end
			end
			h.ok(creation:Create(p, { id = "tower" }))
			h.eq(second[1], false)
			h.ok(#second[2] > 0, "raison")
			h.eq(env.started, 1)
			h.eq(env.core:GetLastDraft(1).recipe, "tower")
		end)
	end)

	h:test("Créer : un membre d'un autre studio choisit de le quitter ou non", function()
		withCreation(function(env, creation)
			local boss, p = env.join(1), env.join(2)
			h.ok(creation:Create(boss, { id = "obby" }))
			h.ok(env.studios:Invite(boss, 2))
			h.ok(env.studios:RespondInvite(p, true))
			local good, why, code = creation:Create(p, { id = "obby" })
			h.eq(good, false)
			h.eq(code, "member")
			h.eq(why, "Tu fais partie d'un autre studio. Le quitter pour créer le tien ?")
			h.eq(select(2, env.studios:RoleOf(2)), "member", "rien n'a changé")
			h.ok(creation:Create(p, { id = "obby", leave = true }))
			h.eq(select(2, env.studios:RoleOf(2)), "owner")
		end)
	end)

	h:test("Créer : une idée étrange donne un jeu, une idée vide un message", function()
		withCreation(function(env, creation)
			local p = env.join(1)
			for _, wish in ipairs({
				{ text = "   " },
				{ text = ("a"):rep(201) },
				{ text = 42 },
				{ text = "\255\254" },
				{ id = "inconnu" },
				{ id = {} },
				{},
			}) do
				local good, why = creation:Create(p, wish)
				h.eq(good, false)
				h.ok(type(why) == "string" and #why > 0, "raison")
			end
			h.eq(env.started, 0)
			h.eq(env.studios:RoleOf(1), nil, "aucun studio pris pour rien")
			for _, text in ipairs({ "zzz qsdf", "merci", "aide", ("é"):rep(200) }) do
				h.ok(creation:Create(p, { text = text }), text)
				h.eq(env.games(p), 1)
			end
			h.ok(creation:Create(p, { surprise = true }), "surprise")
		end)
	end)

	h:test("Créer : un échec est dit, et on peut recommencer", function()
		withCreation(function(env, creation)
			local p = env.join(1)
			local builder = env.deps.GameBuilder
			builder.Build = function()
				return nil, env.errors:Create("BUILD_FAILED", "panne", "test")
			end
			local good, why = creation:Create(p, { id = "obby" })
			h.eq(good, false)
			h.eq(why, "Je n'ai pas réussi à construire ce jeu. Réessaie ou choisis une autre image.")
			h.eq(env.last("Built").ok, false)
			h.eq(env.last("Built").text, why)
			builder.Build = nil
			env.core.StartRequest = function()
				error("panne")
			end
			h.eq((creation:Create(p, { id = "obby" })), false, "même une erreur interne")
			env.core.StartRequest = nil
			h.ok(creation:Create(p, { id = "obby" }))
		end)
	end)

	h:test("Créer : partir pendant la construction ne laisse rien sur le terrain", function()
		withCreation(function(env, creation)
			local p = env.join(1)
			env.onPush = function(kind)
				if kind == "Building" then
					env.onPush = nil
					-- le terrain est déjà choisi quand il part : pire moment
					local builder = env.deps.GameBuilder
					builder.Build = function(self, structure)
						builder.Build = nil
						env.leave(p)
						return self:Build(structure)
					end
				end
			end
			h.eq((creation:Create(p, { id = "tower" })), false)
			h.eq(creation:State(1), nil)
			h.eq(env.games(p), 0)
			h.eq(env.core:GetLastDraft(1), nil)
			local q = env.join(2)
			h.ok(creation:Create(q, { id = "obby" }))
			h.eq(env.hub:GetBaseIndex(2), 1, "même terrain")
			h.eq(env.games(q), 1)
		end)
	end)

	-- ------------------------------------------------------------ continuer, ouvrir

	h:test("Continuer : le jeu le plus récent revient sur le terrain, après un départ", function()
		local service = TestEnv.fakeDataStoreService()
		local old, recent
		withCreation(function(env, creation)
			local p = env.join(1)
			h.ok(creation:Create(p, { id = "tower" }))
			old = env.core:GetLastDraft(1).projectId
			env.advance(60)
			h.ok(creation:Create(p, { id = "obby" }))
			recent = env.core:GetLastDraft(1).projectId
			h.ok(env.core:MarkFinished(1, env.core:GetLastDraft(1).requestId))
			env.leave(p)
			h.eq(env.games(p), 0, "le terrain est rendu vide")
		end, service)
		withCreation(function(env, creation)
			local p = env.join(1)
			local list = creation:Projects(1)
			h.eq(#list, 2)
			h.eq(list[1].projectId, recent)
			h.eq(list[1].finished, true)
			h.eq(list[2].finished, false)
			h.ok(creation:Continue(p))
			h.eq(env.core:GetPlotProjectId(1), recent)
			h.eq(env.games(p), 1)
			h.eq(env.last("Built").ok, true)
			env.published[old] = "Ma tour"
			h.ok(creation:Open(p, old))
			h.eq(env.core:GetLastDraft(1).projectId, old)
			local root = env.parent:FindFirstChild(env.config.GeneratedContainerName)
			h.eq(root:GetChildren()[1]:GetAttribute("AIC_Title"), "Ma tour", "son nom publié")
			h.eq(env.core:GetPlotProjectId(1), old)
			h.eq(env.games(p), 1)
		end, service)
	end)

	h:test("Continuer : déjà sur le terrain, on y entre sans reconstruire", function()
		withCreation(function(env, creation)
			local p = env.join(1)
			h.ok(creation:Create(p, { id = "tower" }))
			local before = env.core:GetLastDraft(1).requestId
			h.ok(creation:Continue(p))
			h.eq(env.core:GetLastDraft(1).requestId, before)
			h.ok(p:GetAttribute(Attr.Game), "dans son jeu")
		end)
	end)

	h:test("Continuer : sans jeu, ou sauvegarde illisible, le dire sans rester bloqué", function()
		local service = TestEnv.fakeDataStoreService()
		withCreation(function(env, creation)
			local p = env.join(1)
			h.eq(creation:State(1).ready, true)
			local good, why = creation:Continue(p)
			h.eq(good, false)
			h.ok(#why > 0)
			h.ok(creation:Create(p, { id = "tower" }))
		end, service)
		service._opts.failGet = true
		withCreation(function(env, creation)
			local p = env.join(1)
			h.eq(creation:State(1).ready, true, "liste illisible : prêt quand même")
			h.eq(#creation:Projects(1), 0)
			h.eq((creation:Continue(p)), false)
			h.eq((creation:Open(p, "test-req-0001")), false)
			h.eq((creation:Open(p, 12)), false)
			h.ok(creation:Create(p, { id = "obby" }), "créer marche toujours")
		end, service)
	end)

	h:test("Ouvrir : le projet d'un autre est refusé", function()
		withCreation(function(env, creation)
			local p, other = env.join(1), env.join(2)
			h.ok(creation:Create(p, { id = "tower" }))
			local good, why = creation:Open(other, env.core:GetLastDraft(1).projectId)
			h.eq(good, false)
			h.ok(#why > 0)
			h.eq(env.games(other), 0)
		end)
	end)

	-- ------------------------------------------------------------ le robot de « Modifier »

	local MISSED = "Je n'ai pas compris. Essaie « plus dur », « décor glace » ou « ajoute des ennemis »."

	h:test("Robot : quatre ordres sur les six grandes images, une phrase en réponse", function()
		withCreation(function(env, creation)
			local p = env.join(1)
			local function draft()
				return env.core:GetLastDraft(1)
			end
			local function tagged()
				local root, n = env.parent:FindFirstChild(env.config.GeneratedContainerName), 0
				for _, part in ipairs(CollectionService:GetTagged(Constants.Tags.Collectible)) do
					n += part:IsDescendantOf(root) and 1 or 0
				end
				return n
			end
			local max = env.deps.MechanicRegistry:Get("Collectibles").params.count.max
			for _, idea in ipairs(Ideas.MAIN) do
				h.ok(creation:Create(p, { id = idea.id }), idea.id)
				local project = draft().projectId
				h.ok(env.core:MarkFinished(1, draft().requestId))
				local function order(name, expected)
					local good, text = creation:Modify(p, { order = name })
					h.eq(good, true, idea.id .. " " .. name .. " (" .. tostring(text) .. ")")
					h.eq(text, expected, idea.id)
					h.eq(draft().recipe, idea.id, "le genre ne change jamais")
					h.eq(draft().projectId, project, "même projet")
				end
				order("harder", "C'est fait : ton jeu est plus dur.")
				h.eq(draft().finished, false, "à finir de nouveau")
				local version = draft().version
				local good, text = creation:Modify(p, { order = "harder" })
				h.eq(good, false)
				h.eq(text, "Ton jeu est déjà au plus dur.")
				h.eq(draft().version, version, "rien reconstruit")
				order("easier", "C'est fait : ton jeu est plus facile.")
				h.eq(select(2, creation:Modify(p, { order = "easier" })), "Ton jeu est déjà au plus facile.")
				local expected = math.min(draft().pieces + 5, max)
				order("add", ("C'est fait : %d pièces à ramasser."):format(expected))
				h.eq(draft().pieces, expected, idea.id .. " : pièces annoncées")
				h.eq(tagged(), expected, idea.id .. " : pièces posées")
				local seen = { [draft().theme] = true }
				for _ = 1, 2 do
					h.ok(creation:Modify(p, { order = "theme" }))
					h.no(seen[draft().theme], "décor nouveau")
					h.ok(ThemeGate.isUnlocked(draft().theme, env.profiles[1]), "décor débloqué")
					h.eq(draft().recipe, idea.id)
					seen[draft().theme] = true
				end
			end
		end)
	end)

	h:test("Robot : les autres genres gardent leur genre, ou disent qu'ils n'ont pas de pièces", function()
		withCreation(function(env, creation)
			local p = env.join(1)
			for _, idea in ipairs(Ideas.MORE) do
				h.ok(creation:Create(p, { id = idea.id }), idea.id)
				h.ok(creation:Modify(p, { order = "harder" }), idea.id)
				local good, text = creation:Modify(p, { order = "add" })
				h.ok(
					good and text:find("^C'est fait : %d+ pièces") or text == "Ce type de jeu n'a pas de pièces.",
					text
				)
				h.eq(env.core:GetLastDraft(1).recipe, idea.id)
			end
		end)
	end)

	h:test("Robot : pièces au maximum, le dire sans reconstruire", function()
		withCreation(function(env, creation)
			local p = env.join(1)
			h.ok(creation:Create(p, { text = "un parcours avec 500 pièces" }))
			local before = env.core:GetLastDraft(1)
			local good, text = creation:Modify(p, { order = "add" })
			h.eq(good, false)
			h.eq(text, "Ton jeu a déjà le maximum de pièces.")
			h.eq(env.core:GetLastDraft(1).requestId, before.requestId)
		end)
	end)

	h:test("Robot : une phrase libre change le jeu, ou le robot dit ce qu'il n'a pas compris", function()
		withCreation(function(env, creation)
			local p = env.join(1)
			h.eq((creation:Modify(p, { order = "harder" })), false, "pas de jeu")
			h.ok(creation:Create(p, { id = "obby" }))
			local first = env.core:GetLastDraft(1)
			for _, text in ipairs({ "bla bla", "merci", "aide", "go", "surprise" }) do
				local good, why = creation:Modify(p, { text = text })
				h.eq(good, false, text)
				h.eq(why, MISSED, text)
			end
			for _, wish in ipairs({ {}, { order = "explose" }, { order = 3 }, { text = "" }, { text = ("a"):rep(201) } }) do
				h.eq((creation:Modify(p, wish)), false)
			end
			h.eq(env.core:GetLastDraft(1).requestId, first.requestId, "rien reconstruit")
			local good, text = creation:Modify(p, { text = "décor glace" })
			h.ok(good, text)
			h.ok(text:find("^C'est fait%. ") and text:find("Glace", 1, true), text)
			h.eq(env.core:GetLastDraft(1).theme, "Ice")
			h.eq(select(2, creation:Modify(p, { text = "décor glace" })), "Ton jeu est déjà comme ça.")
			good, text = creation:Modify(p, { text = "ajoute des ennemis" })
			h.ok(good, text)
			h.eq(env.core:GetLastDraft(1).recipe, "obby")
			h.eq(env.core:GetLastDraft(1).theme, "Ice", "le reste ne bouge pas")
		end)
	end)

	h:test("Robot : un décor à débloquer est nommé, le jeu garde le sien", function()
		withCreation(function(env, creation)
			local p = env.join(1)
			h.ok(creation:Create(p, { id = "race" }))
			local LOCKED = "Le décor Volcan est à débloquer dans la Boutique."
			local first = env.core:GetLastDraft(1)
			local good, text = creation:Modify(p, { text = "décor volcan" })
			h.eq(good, false)
			h.eq(text, LOCKED)
			h.eq(env.core:GetLastDraft(1).requestId, first.requestId, "rien reconstruit")
			good, text = creation:Modify(p, { text = "décor volcan et ajoute des ennemis" })
			h.ok(good, text)
			h.ok(text:find("^C'est fait%. ") and text:find(LOCKED, 1, true), text)
			h.eq(env.core:GetLastDraft(1).theme, first.theme)
			h.eq(select(2, creation:Modify(p, { order = "harder" })), "C'est fait : ton jeu est plus dur.")
			h.eq(env.core:GetLastDraft(1).theme, first.theme)
			env.profiles[1].purchases.Lava = true
			good, text = creation:Modify(p, { text = "décor volcan" })
			h.ok(good, text)
			h.eq(env.core:GetLastDraft(1).theme, "Lava", "débloqué depuis")
		end)
	end)

	h:test("Créer avec un décor à débloquer : le jeu se fait, la phrase dit lequel est posé", function()
		withCreation(function(env, creation)
			local p = env.join(1)
			h.ok(creation:Create(p, { text = "un parcours dans un volcan" }))
			h.eq(env.last("Built").text, "Le décor Volcan est à débloquer dans la Boutique : j'ai mis Jungle.")
			h.eq(env.core:GetLastDraft(1).theme, "Jungle")
			local title = env.core:GetLastDraft(1).title
			h.ok(title:find("Édition Jungle", 1, true), "le nom suit le décor posé : " .. title)
			h.eq(select(2, creation:Modify(p, { order = "harder" })), "C'est fait : ton jeu est plus dur.")
			h.eq(env.core:GetLastDraft(1).title, title, "même nom après une retouche")
			h.eq(select(2, creation:Modify(p, { order = "harder" })), "Ton jeu est déjà au plus dur.")
		end)
	end)

	h:test("Robot : des pièces même dans un jeu demandé sans pièces", function()
		withCreation(function(env, creation)
			local p = env.join(1)
			h.ok(creation:Create(p, { text = "un parcours sans pièces" }))
			h.eq(env.core:GetLastDraft(1).pieces, 0)
			h.eq(select(2, creation:Modify(p, { order = "add" })), "C'est fait : 5 pièces à ramasser.")
			h.eq(env.core:GetLastDraft(1).pieces, 5)
		end)
	end)

	h:test("Robot : une panne rend le jeu d'avant, et l'ordre peut être redonné", function()
		withCreation(function(env, creation)
			local p = env.join(1)
			h.ok(creation:Create(p, { id = "tower" }))
			local before = env.core:GetLastDraft(1)
			local builder, calls = env.deps.GameBuilder, 0
			builder.Build = function(self, structure)
				calls += 1
				if calls == 1 then
					self:Cleanup(before.requestId)
					return nil, env.errors:Create("BUILD_FAILED", "panne", "test")
				end
				builder.Build = nil
				return self:Build(structure)
			end
			local good, text = creation:Modify(p, { order = "harder" })
			h.eq(good, false)
			h.eq(text, "Je n'ai pas réussi. Ton jeu n'a pas changé.")
			h.eq(env.games(p), 1, "l'ancien jeu est revenu")
			h.eq(env.core:GetLastDraft(1).build, before.build)
			h.ok(creation:Modify(p, { order = "harder" }), "pas « déjà au plus dur »")
		end)
	end)

	h:test("Robot : un jeu rouvert garde son projet et son nom, même sans sa discussion", function()
		for _, forget in ipairs({ false, true }) do
			local service = TestEnv.fakeDataStoreService()
			local before
			withCreation(function(env, creation)
				local p = env.join(1)
				h.ok(creation:Create(p, { id = "tower" }))
				h.ok(creation:Modify(p, { order = "harder" }))
				before = env.core:GetLastDraft(1)
				env.leave(p)
			end, service)
			for key in pairs(forget and table.clone(service._data) or {}) do
				if key:sub(1, 1) == "C" then
					service._data[key] = nil
				end
			end
			withCreation(function(env, creation)
				local p = env.join(1)
				h.eq(creation:State(1).latest.theme, before.theme, "décor gardé dans la liste")
				h.ok(creation:Continue(p))
				h.eq(select(2, creation:Modify(p, { order = "harder" })), "Ton jeu est déjà au plus dur.")
				h.ok(creation:Modify(p, { order = "easier" }))
				local draft = env.core:GetLastDraft(1)
				h.eq(draft.projectId, before.projectId)
				h.eq(draft.version, before.version + 1)
				h.eq(draft.title, before.title)
				h.eq(draft.recipe, "tower")
			end, service)
		end
	end)

	-- ------------------------------------------------------------ prochaine étape, classement

	h:test("Prochaine étape : toujours une, dans l'ordre créer, finir, publier, visites, niveau", function()
		local function onSale(more)
			more.hasGame, more.current = true, { finished = true, published = true }
			return NextStep.of(more)
		end
		h.eq(NextStep.of({ hasGame = false }).text, "Crée ton premier jeu")
		h.eq(NextStep.of({ hasGame = false }).id, "create")
		h.eq(NextStep.of({ hasGame = true, current = { finished = false } }).text, "Finis ton jeu pour le publier")
		h.eq(NextStep.of({ hasGame = true, current = { finished = true, published = false } }).text, "Publie ton jeu")
		local s = onSale({ visits = 3 })
		h.eq(s.text, "Attire 10 visites (3 / 10)")
		h.eq(s.value, 3)
		h.eq(s.goal, 10)
		h.eq(onSale({}).text, "Attire 10 visites (0 / 10)")
		s = onSale({ visits = 10, level = 1, levelAt = 0, nextLevelAt = 200 })
		h.eq(s.text, "Studio niveau 2 : 10 / 200 visites")
		s = onSale({ visits = 250, level = 2, levelAt = 200, nextLevelAt = 800 })
		h.eq(s.text, "Studio niveau 3 : 250 / 800 visites")
		h.eq(s.value, 50, "la barre part du niveau actuel")
		h.eq(s.goal, 600)
		s = onSale({ visits = 60000, level = 8, levelAt = 50000 })
		h.eq(s.text, "Studio au niveau maximum")
		h.eq(s.goal, nil, "pas de barre")
		-- aucun jeu ouvert : ce qu'il a déjà publié compte
		s = NextStep.of({ hasGame = true, visits = 3, publishedCount = 1 })
		h.eq(s.text, "Attire 10 visites (3 / 10)")
		h.eq(NextStep.of({ hasGame = true, visits = 0, publishedCount = 0 }).text, "Finis ton jeu pour le publier")
	end)

	h:test("Classement : par visites, ex æquo au même rang, cinq lignes sur le mur", function()
		local studios = {}
		for i, visits in ipairs({ 5, 90, 90, 1 }) do
			studios[i] = { index = i, name = ({ "Delta", "Alpha", "Beta", "Omega" })[i], visits = visits }
		end
		local ordered = StudioRanking.order(studios)
		local places = {}
		for _, s in ipairs(ordered) do
			table.insert(places, ("%d:%d"):format(s.visits, s.place))
		end
		h.eq(table.concat(places, " "), "90:1 90:1 5:3 1:4")
		h.eq(studios[1].visits, 5, "la liste reçue ne change pas")
		local lines = StudioRanking.lines(ordered, 5)
		h.eq(#lines, 5)
		h.eq(lines[1], "1.   Alpha — 90 visites")
		h.eq(lines[2], "1.   Beta — 90 visites")
		h.eq(lines[4], "4.   Omega — 1 visite")
		h.eq(lines[5], "5.   —")
		h.eq(#StudioRanking.lines({}, 5), 5)
	end)

	h:test("État du joueur : prochaine étape, dernier jeu, rang seulement avec un studio et des visites", function()
		withCreation(function(env, creation)
			local p, other = env.join(1), env.join(2)
			local state = creation:State(1)
			h.eq(state.step.text, "Crée ton premier jeu")
			h.eq(state.rank, nil)
			h.eq(state.latest, nil)
			h.eq(#creation:Ranking(), 0)
			h.ok(creation:Create(p, { id = "tower" }))
			h.ok(creation:Create(other, { id = "race" }))
			state = creation:State(1)
			h.eq(state.step.text, "Finis ton jeu pour le publier")
			h.eq(state.draft.finished, false)
			h.eq(state.latest.theme, "Night")
			h.eq(state.rank, nil, "aucune visite : pas de rang")
			env.profiles[1].totalVisits = 40
			env.profiles[2].totalVisits = 70
			h.eq(creation:State(1).rank.place, 2)
			h.eq(creation:State(1).rank.total, 2)
			h.eq(creation:State(2).rank.place, 1)
			env.profiles[2] = nil
			h.eq(creation:State(1).rank.place, 1, "profil pas chargé : absent du classement")
			h.eq(creation:State(1).rank.total, 1)
			env.published[env.core:GetLastDraft(1).projectId] = "Ma tour"
			h.eq(creation:State(1).latest.name, "Ma tour", "nom publié")
			env.leave(p)
			h.eq(#creation:Ranking(), 0)
		end)
	end)

	h:test("État renvoyé : regroupé, une fois par seconde au plus", function()
		withCreation(function(env, creation)
			env.join(1)
			env.join(2)
			table.clear(env.pushed)
			local walls, waiting = 0, {}
			creation.onRanking = function()
				walls += 1
			end
			creation._later = function(_, fn)
				table.insert(waiting, fn)
			end
			for _ = 1, 10 do
				creation:Refresh()
			end
			h.eq(#waiting, 1, "un seul envoi prévu")
			waiting[1]()
			h.eq(#env.pushed, 2, "un état par joueur")
			h.eq(walls, 1)
			creation:Refresh()
			h.eq(#waiting, 2, "le suivant est de nouveau possible")
		end)
	end)

	h:test("Réseau : demandes invalides ou trop nombreuses refusées", function()
		withCreation(function(env, creation)
			local p = env.join(1)
			local now, allowed = 0, true
			local net = CreationNet.new({
				creation = creation,
				runtime = AdventureRuntime,
				clock = function()
					return now
				end,
				canUse = function()
					return allowed
				end,
			})
			for _, case in ipairs({
				{ "Rien" },
				{ 12 },
				{ "Create", "tour" },
				{ "Open", {} },
				{ "Edit", { on = "oui" } },
			}) do
				now += 10
				h.eq((net:Handle(p, case[1], case[2])), false, tostring(case[1]))
			end
			now += 10
			allowed = false
			h.eq((net:Handle(p, "Create", { id = "tower" })), false, "pas autorisé")
			h.eq(env.started, 0)
			allowed = true
			h.ok(net:Handle(p, "Create", { id = "tower" }))
			local good, text = net:Handle(p, "Modify", { order = "harder" })
			h.eq(good, true)
			h.eq(text, "C'est fait : ton jeu est plus dur.")
			now += 100
			for i = 1, 6 do
				h.ok(net:Handle(p, "GetState"), "demande " .. i)
			end
			h.eq((net:Handle(p, "GetState")), false, "la septième d'affilée")
			now += 1
			h.ok(net:Handle(p, "GetState"), "une par seconde ensuite")
		end)
	end)

	return h
end
