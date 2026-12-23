--!nonstrict
--[[
	HubTests — version 0.4.0 : place centrale + bases, jeux construits dans la base de leur créateur,
	rejoindre / quitter un jeu, conversation façon assistant (récap, questions numérotées, plan,
	modifications avant → après, bilan, aide, remerciements).
	Joueurs simulés (UserId + DisplayName + SetAttribute/GetAttribute) : la marche réelle entre les
	bases et les invites de proximité se vérifient en Play.
]]

local TestHarness = require(script.Parent.TestHarness)
local TestEnv = require(script.Parent.TestEnv)
local HubManager = require(script.Parent.Parent.World.HubManager)
local AdventureRuntime = require(script.Parent.Parent.Runtime.AdventureRuntime)
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Config = require(Shared:WaitForChild("Config"))

local Attr = Constants.PlayerAttr
local Modes = Constants.Modes
local GAME = "Un obby facile avec 8 pièces, il faut atteindre l'arrivée"

local function fakePlayer(id, name)
	local attrs = {}
	return {
		UserId = id,
		DisplayName = name or ("Joueur" .. id),
		SetAttribute = function(_, k, v)
			attrs[k] = v
		end,
		GetAttribute = function(_, k)
			return attrs[k]
		end,
	}
end

local function newHub(parent, count)
	local config = table.clone(Config)
	config.HubBaseCount = count or 6
	return HubManager.new({ config = config, parent = parent })
end

-- env avec un hub (bases) branché dans le Core
local function withHub(fn)
	local parent = Instance.new("Folder")
	parent.Name = "AI_CORE_HubTest"
	parent.Parent = workspace
	local hub = newHub(parent)
	hub:Build()
	local ok, err = pcall(function()
		TestEnv.with({ hub = hub }, function(env)
			fn(env, hub)
		end)
	end)
	hub:Destroy()
	parent:Destroy()
	if not ok then
		error(err, 0)
	end
end

local function containerOf(env, requestId)
	local root = env.parent:FindFirstChild(env.config.GeneratedContainerName)
	return root and root:FindFirstChild(requestId)
end

local function lastAssistant(env, player, conversationId)
	local chat = env.core:GetChat(player, conversationId)
	for i = #chat.turns, 1, -1 do
		if chat.turns[i].role == "assistant" then
			return chat.turns[i].text
		end
	end
	return ""
end

return function()
	local h = TestHarness.new("HubTests")

	h:test("H1. Le hub contient la place centrale et une base complète par joueur possible", function()
		local parent = Instance.new("Folder")
		parent.Parent = workspace
		local hub = newHub(parent, 6)
		local folder = hub:Build()
		h.eq(hub:Build(), folder, "Build idempotent")
		h.ok(folder:FindFirstChild("HubSpawn"), "point d'apparition central")
		for i = 1, 6 do
			local base = folder:FindFirstChild("Base_" .. i)
			h.ok(base, "base " .. i)
			h.ok(base:FindFirstChild("Desk"):FindFirstChild("StudioPrompt"), "invite du studio " .. i)
			h.ok(base:FindFirstChild("PlayPad"):FindFirstChild("PlayPrompt"), "dalle Jouer " .. i)
		end
		hub:Destroy()
		parent:Destroy()
	end)

	h:test("H2. Attribution : une base par joueur, libérée au départ, refus quand tout est pris", function()
		local hub = newHub(nil, 2)
		local a, b, c = fakePlayer(1), fakePlayer(2), fakePlayer(3)
		h.eq(hub:Assign(a), 1)
		h.eq(hub:Assign(a), 1, "même base si déjà attribuée")
		h.eq(hub:Assign(b), 2)
		h.eq(hub:Assign(c), nil, "plus de base libre")
		local origin, why = hub:GetPlotOrigin(3)
		h.eq(origin, nil)
		h.ok(type(why) == "string", "raison donnée")
		hub:Release(a)
		h.eq(hub:Assign(c), 1, "base libérée réattribuée")
	end)

	h:test("H3. Les zones de jeux ne se chevauchent pas et restent hors de la route et des studios", function()
		local hub = newHub(nil, 6)
		local plot = Config.HubPlotSize
		local origins = {}
		for i = 1, 6 do
			hub:Assign(fakePlayer(i))
			origins[i] = hub:GetPlotOrigin(i)
			-- point de la zone le plus proche du centre : au-delà du parvis des studios (r 342)
			local nx = math.max(math.abs(origins[i].x) - plot / 2, 0)
			local nz = math.max(math.abs(origins[i].z) - plot / 2, 0)
			h.ok(math.sqrt(nx * nx + nz * nz) > 342, "zone hors des studios et de la route " .. i)
		end
		for i = 1, 6 do
			for j = i + 1, 6 do
				local dx = math.abs(origins[i].x - origins[j].x)
				local dz = math.abs(origins[i].z - origins[j].z)
				h.ok(dx >= plot or dz >= plot, ("bases %d et %d séparées"):format(i, j))
			end
		end
	end)

	h:test("H12. Réglage par défaut : 12 bases à 30°, zones séparées, toutes sur l'île, desservies", function()
		h.eq(Config.HubBaseCount, 12, "nombre de bases")
		local hub = newHub(nil, Config.HubBaseCount)
		local plot = Config.HubPlotSize
		local origins = {}
		for i = 1, 12 do
			hub:Assign(fakePlayer(i))
			origins[i] = hub:GetPlotOrigin(i)
			local fx, fz = math.abs(origins[i].x) + plot / 2, math.abs(origins[i].z) + plot / 2
			h.ok(math.sqrt(fx * fx + fz * fz) < 620, "zone " .. i .. " entièrement sur l'île")
		end
		for i = 1, 12 do
			for j = i + 1, 12 do
				local dx = math.abs(origins[i].x - origins[j].x)
				local dz = math.abs(origins[i].z - origins[j].z)
				h.ok(dx >= plot or dz >= plot, ("bases %d et %d séparées"):format(i, j))
			end
			local a = math.deg(math.atan2(origins[i].x, -origins[i].z)) % 360
			h.ok(
				math.abs(a - (i - 1) * 30) < 0.01 or math.abs(a - (i - 1) * 30 - 360) < 0.01,
				("base %d à %d°"):format(i, (i - 1) * 30)
			)
		end
		local parent = Instance.new("Folder")
		parent.Parent = workspace
		local built = newHub(parent, 12)
		local folder = built:Build()
		h.ok(folder:FindFirstChild("Platform"), "plateforme construite")
		h.ok(folder:FindFirstChild("AI_CORE_Market"), "Market construit")
		for i = 1, 12 do
			h.ok(folder.Platform:FindFirstChild("Path_" .. i), "allée Market -> studio " .. i)
			h.ok(folder:FindFirstChild("Base_" .. i):FindFirstChild("Plot"), "zone de jeux " .. i)
		end
		built:Destroy()
		parent:Destroy()
	end)

	h:test("H4. Le jeu est construit dans la base de son créateur, à une taille qui y tient", function()
		withHub(function(env, hub)
			local p = fakePlayer(4001)
			hub:Assign(p)
			local origin = hub:GetPlotOrigin(4001)
			local req, err =
				env.core:Generate(p, "Une grande aventure avec des plateformes et des pièces", Modes.CompleteGame)
			h.ok(req, err and err.message)
			local c = containerOf(env, req.id)
			h.ok(c and c:IsA("Model"), "container déplaçable")
			local ground = c:FindFirstChild("Ground")
			h.ok(
				math.abs(ground.Position.X - origin.x) < 0.01 and math.abs(ground.Position.Z - origin.z) < 0.01,
				"sol centré sur la base"
			)
			h.ok(ground.Size.X <= env.config.HubMaxMapSize, "carte limitée à la base")
			h.ok(req.result.qualityPassed, "contrôles qualité toujours valides après déplacement")
			local spawn = c:FindFirstChildOfClass("SpawnLocation")
			h.eq(spawn.Enabled, false, "le départ du jeu n'est pas un point d'apparition Roblox")
		end)
	end)

	h:test("H5. Deux créateurs : deux jeux dans deux bases, sans se toucher", function()
		withHub(function(env, hub)
			local a, b = fakePlayer(4002), fakePlayer(4003)
			hub:Assign(a)
			hub:Assign(b)
			local ra = env.core:Generate(a, GAME, Modes.CompleteGame)
			local rb = env.core:Generate(b, GAME, Modes.CompleteGame)
			local ca, cb = containerOf(env, ra.id), containerOf(env, rb.id)
			h.ok(ca and cb, "les deux jeux existent")
			local ga, gb = ca:FindFirstChild("Ground"), cb:FindFirstChild("Ground")
			local dx = math.abs(ga.Position.X - gb.Position.X)
			local dz = math.abs(ga.Position.Z - gb.Position.Z)
			h.ok(dx >= ga.Size.X or dz >= ga.Size.Z, "pas de chevauchement")
		end)
	end)

	h:test("H6. Sans base libre : génération refusée avec une raison claire", function()
		withHub(function(env)
			local req = env.core:Generate(fakePlayer(4004), GAME, Modes.CompleteGame)
			h.eq(req.state, "Failed")
			h.ok(tostring(req.errors[1] and req.errors[1].message):find("base", 1, true), "raison : pas de base")
		end)
	end)

	h:test("H7. Rejoindre / quitter : un seul jeu à la fois, le HUD se vide en quittant", function()
		withHub(function(env, hub)
			local a, b, visitor = fakePlayer(4005), fakePlayer(4006), fakePlayer(4007)
			hub:Assign(a)
			hub:Assign(b)
			env.core:Generate(a, GAME, Modes.CompleteGame)
			env.core:Generate(b, "Un obby difficile avec 5 pièces, il faut atteindre l'arrivée", Modes.CompleteGame)
			h.ok(env.core:JoinGame(visitor, 4005), "rejoint le jeu de A")
			h.ok(type(visitor:GetAttribute(Attr.Objective)) == "string", "objectif affiché")
			h.ok(env.core:JoinGame(visitor, 4006), "rejoint le jeu de B")
			local root = env.parent:FindFirstChild(env.config.GeneratedContainerName)
			local inA = 0
			for _, c in ipairs(root:GetChildren()) do
				if c:GetAttribute("AIC_UserId") == 4005 then
					inA = #AdventureRuntime.PlayersIn(c)
				end
			end
			h.eq(inA, 0, "a quitté le jeu de A en rejoignant B")
			local ok, err = env.core:JoinGame(visitor, 9999)
			h.eq(ok, nil, "pas de jeu pour ce joueur")
			h.ok(err and err.message, "raison donnée")
			h.ok(env.core:LeaveGame(visitor))
			h.eq(visitor:GetAttribute(Attr.Objective), nil, "HUD masqué après Quitter")
		end)
	end)

	h:test("H8. Une modification garde les joueurs dans la nouvelle version", function()
		withHub(function(env, hub)
			local a, visitor = fakePlayer(4008), fakePlayer(4009)
			hub:Assign(a)
			env.core:Generate(a, GAME, Modes.CompleteGame)
			env.core:JoinGame(visitor, 4008)
			env.advance(60)
			local second = env.core:Generate(a, GAME .. ", décor glace", Modes.CompleteGame)
			local c = containerOf(env, second.id)
			h.ok(table.find(AdventureRuntime.PlayersIn(c), visitor), "le visiteur joue à la nouvelle version")
		end)
	end)

	h:test("H9. Conversation : une idée vague lance directement un jeu, annoncé en clair", function()
		TestEnv.with(nil, function(env)
			local p = env.player(4010)
			local r = env.core:Chat(p, "un jeu avec des pièces", nil, Modes.CompleteGame)
			h.eq(r.action, "build")
			local text = lastAssistant(env, p, r.conversationId)
			h.ok(text:find("chasse au trésor", 1, true), "type de jeu annoncé : " .. text)
			h.no(text:find("?", 1, true), "aucune question")
			env.core:CancelRequest(r.requestId, p)
		end)
	end)

	h:test("H10. Conversation : plan annoncé, puis modification décrite avant → après", function()
		TestEnv.with(nil, function(env)
			local p = env.player(4011)
			local r = env.core:Chat(p, GAME .. ", décor lave", nil, Modes.CompleteGame)
			h.eq(r.action, "build")
			local plan = lastAssistant(env, p, r.conversationId)
			h.ok(plan:find("C'est parti", 1, true) and plan:find("parcours", 1, true), "jeu annoncé : " .. plan)
			h.ok(plan:find("Volcan", 1, true), "décor dans le plan")
			env.core:StartRequest(r.requestId, p)
			local bilan = lastAssistant(env, p, r.conversationId)
			h.ok(bilan:find("C'est prêt", 1, true) or bilan:find("C'est construit", 1, true), "bilan : " .. bilan)
			h.ok(bilan:find("Et ensuite", 1, true), "suite proposée")
			env.advance(60)
			local m = env.core:Chat(p, "décor espace et mets 20 pièces", r.conversationId, Modes.CompleteGame)
			h.eq(m.action, "build")
			local diff = lastAssistant(env, p, r.conversationId)
			h.ok(diff:find("Décor : Volcan → Espace", 1, true), "décor avant → après : " .. diff)
			h.ok(diff:find("8 → 20", 1, true), "quantité avant → après")
			env.core:CancelRequest(m.requestId, p)
		end)
	end)

	h:test("H11. Conversation : « merci » et « aide » ne reconstruisent rien", function()
		TestEnv.with(nil, function(env)
			local p = env.player(4012)
			local r = env.core:Chat(p, GAME, nil, Modes.CompleteGame)
			env.core:StartRequest(r.requestId, p)
			local thanks = env.core:Chat(p, "merci c'est trop bien", r.conversationId, Modes.CompleteGame)
			h.eq(thanks.action, "ask", "pas de reconstruction")
			h.eq(thanks.requestId, nil)
			local help = env.core:Chat(p, "que sais-tu faire ?", r.conversationId, Modes.CompleteGame)
			h.eq(help.action, "ask")
			h.ok(lastAssistant(env, p, r.conversationId):find("Voici ce que je sais faire", 1, true), "aide affichée")
		end)
	end)

	h:test("H13. Un créateur part : son jeu quitte le terrain, le suivant repart de zéro", function()
		withHub(function(env, hub)
			local a, b, visitor = fakePlayer(4020), fakePlayer(4021), fakePlayer(4022)
			local function games()
				local root = env.parent:FindFirstChild(env.config.GeneratedContainerName)
				local out = {}
				for _, c in ipairs(root and root:GetChildren() or {}) do
					table.insert(out, c:GetAttribute("AIC_UserId"))
				end
				return table.concat(out, " ")
			end
			hub:Assign(a)
			env.core:Generate(a, GAME, Modes.CompleteGame)
			env.core:JoinGame(visitor, 4020)
			hub:Release(a)
			h.eq(games(), "", "terrain vide")
			h.eq(env.core:GetLastDraft(4020), nil, "plus de brouillon à publier")
			h.eq(env.core:GetPlotProjectId(4020), nil)
			h.eq(visitor:GetAttribute(Attr.Objective), nil, "le visiteur n'est plus en partie")
			h.eq(hub:Assign(b), 1, "même studio")
			env.core:Generate(b, GAME, Modes.CompleteGame)
			h.eq(games(), "4021")
		end)
	end)

	return h
end
