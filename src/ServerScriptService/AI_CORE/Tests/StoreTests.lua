--!nonstrict
--[[
	StoreTests — store de jeux : classements, catalogue partagé, votes, avis, abonnements, zones.
	Faux DataStore en mémoire (aucun accès réel).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TestHarness = require(script.Parent.TestHarness)
local TestEnv = require(script.Parent.TestEnv)
local Modes = require(ReplicatedStorage:WaitForChild("AI_CORE_Shared"):WaitForChild("Constants")).Modes
local Rules = require(ReplicatedStorage:WaitForChild("AI_CORE_Shared"):WaitForChild("StoreRules"))
local StoreService = require(script.Parent.Parent.Store.StoreService)
local ArenaService = require(script.Parent.Parent.Store.ArenaService)
local StoreNet = require(script.Parent.Parent.Store.StoreNet)

return function()
	local T = TestHarness.new("StoreTests")
	local eq, ok = T.eq, T.ok

	local function person(id)
		return { UserId = id, DisplayName = "Joueur" .. id }
	end

	local function fakeCore()
		local core = { players = {}, builds = 0, cleaned = 0 }
		function core:GetProjectStructure(_, projectId, version)
			self.asked = version
			return projectId ~= "perdu" and { mechanics = {}, seed = version or 1, project = projectId } or nil
		end
		function core:BuildInZone(zoneUserId, _, _, title)
			self.title = title
			if self.fail then
				return nil, { message = "construction ratée" }
			end
			self.builds += 1
			self.players[zoneUserId] = {}
			return "zone_" .. self.builds
		end
		function core:JoinGame(player, zoneUserId)
			for _, list in pairs(self.players) do
				local i = table.find(list, player)
				if i then
					table.remove(list, i)
				end
			end
			table.insert(self.players[zoneUserId], player)
			return true
		end
		function core:GamePlayers(zoneUserId)
			return self.players[zoneUserId] or {}
		end
		function core:CleanupGame()
			self.cleaned += 1
		end
		return core
	end

	local function setup(service, opts)
		opts = opts or {}
		local env = { now = 1000000, core = fakeCore(), service = service or TestEnv.fakeDataStoreService() }
		env.store = StoreService.new({
			core = env.core,
			dataStoreService = env.service,
			clock = function()
				return env.now
			end,
			wait = function() end,
			filter = opts.filter or function(text)
				return text
			end,
			strict = opts.strict,
		})
		return env
	end

	local function published(id, name, project)
		return {
			id = id,
			projectId = project or "p1",
			theme = "Ice",
			publishedAt = 999000,
			page = { name = name, icon = "rbxassetid://1", description = "Un parcours" },
		}
	end

	-- créateur 10 avec un jeu, joueur 20 qui y a joué
	local function played(service, opts)
		local env = setup(service, opts)
		env.owner, env.fan = person(10), person(20)
		env.store:OnJoin(env.owner)
		env.store:OnJoin(env.fan)
		env.store:SyncGames(env.owner, { published("g1", "Forêt gelée") })
		env.key = Rules.gameKey(10, "g1")
		env.store:RecordPlay(env.fan, env.key)
		return env
	end

	T:test("StoreRules : 90 votes positifs sur 100 passent devant 1 sur 1", function()
		ok(Rules.confidence({ u = 90, d = 10 }) > Rules.confidence({ u = 1, d = 0 }))
		eq(Rules.confidence({ u = 0, d = 0 }), 0)
		eq(Rules.ratio({ u = 0, d = 0 }), nil)
	end)

	T:test("StoreRules : recherche sans accents, par créateur et par décor", function()
		local e = { name = "Forêt Gelée", ownerName = "Zoé", description = "", theme = "Ice" }
		ok(Rules.matches(e, "foret"))
		ok(Rules.matches(e, "ZOE gelee", "Ice"))
		T.no(Rules.matches(e, "foret", "Lava"))
		T.no(Rules.matches(e, "volcan"))
		ok(Rules.matches(e, ""), "recherche vide")
		T.no(Rules.matches(e, "%w+"), "motif Lua pris au pied de la lettre")
	end)

	T:test("Store : un jeu publié est visible depuis un autre serveur, créateur absent", function()
		local a = played()
		ok(a.store:Refresh())
		local b = setup(a.service)
		b.store:Refresh()
		local home = b.store:Home(person(30))
		eq(home.featured.name, "Forêt gelée")
		eq(home.featured.visits, 1)
		eq(b.store:GetStructure(a.key).project, "p1", "structure rejouable")
	end)

	T:test("Store : une nouvelle version du même jeu remplace l'ancienne partout", function()
		local a = played()
		local g = published("g1", "Forêt gelée")
		g.build, g.version = "2", 2
		eq(a.store:SyncGames(a.owner, { g }), 1, "recopié")
		eq(a.core.asked, 2, "la version publiée, pas la dernière en chantier")
		eq(a.store:GetStructure(a.key).seed, 2)
		eq(a.store:SyncGames(a.owner, { g }), 0, "rien de neuf")
		a.store:Refresh()
		-- le créateur met à jour depuis un autre serveur
		local b = setup(a.service)
		b.store:OnJoin(a.owner)
		b.store:Refresh()
		g = table.clone(g)
		g.build, g.version = "3", 3
		eq(b.store:SyncGames(a.owner, { g }), 1)
		b.store:Refresh()
		a.store:Refresh()
		eq(a.store:GetStructure(a.key).seed, 3, "premier serveur à jour")
	end)

	T:test("Store : jeu sans sauvegarde non listé", function()
		local env = setup()
		eq(env.store:SyncGames(person(10), { published("g1", "Perdu", "perdu") }), 0)
		eq(env.store:Home(person(20)).featured, nil)
	end)

	T:test("Store : deux serveurs additionnent leurs votes et visites", function()
		local a = played()
		a.store:Refresh()
		local b = setup(a.service)
		b.store:Refresh()
		local other = person(30)
		b.store:OnJoin(other)
		b.store:RecordPlay(other, a.key)
		ok(b.store:Vote(other, a.key, 1))
		ok(a.store:Vote(a.fan, a.key, 1))
		b.store:Refresh()
		a.store:Refresh()
		local e = a.store:GetEntry(a.key)
		eq(e.u, 2, "votes")
		eq(e.v, 2, "visites")
	end)

	T:test("Store : écriture ratée, rien n'est perdu ni compté deux fois", function()
		local env = played()
		env.service._opts.failUpdate = true
		eq(env.store:Refresh(), false)
		env.store:Vote(env.fan, env.key, 1)
		eq(env.store:Refresh(), false)
		env.service._opts.failUpdate = false
		ok(env.store:Refresh())
		ok(env.store:Refresh())
		local e = env.store:GetEntry(env.key)
		eq(e.name, "Forêt gelée")
		eq(e.v, 1, "visites")
		eq(e.u, 1, "votes")
	end)

	T:test("Store : vote unique, modifiable, réservé à ceux qui ont joué", function()
		local env = played()
		local stranger = person(30)
		env.store:OnJoin(stranger)
		eq((env.store:Vote(stranger, env.key, 1)), false, "pas joué")
		env.store:MarkPlayed(env.owner, env.key)
		eq((env.store:Vote(env.owner, env.key, 1)), false, "son propre jeu")
		ok(env.store:Vote(env.fan, env.key, 1))
		ok(env.store:Vote(env.fan, env.key, 1))
		eq(env.store:GetEntry(env.key).u, 1, "un seul vote")
		ok(env.store:Vote(env.fan, env.key, -1))
		eq(env.store:GetEntry(env.key).u, 0)
		eq(env.store:GetEntry(env.key).d, 1)
		ok(env.store:Vote(env.fan, env.key, 0))
		eq(env.store:GetEntry(env.key).d, 0, "retiré")
		eq((env.store:Vote(env.fan, env.key, 5)), false, "valeur refusée")
	end)

	T:test("Store : vote conservé après reconnexion", function()
		local env = played()
		env.store:Vote(env.fan, env.key, 1)
		env.store:OnLeave(env.fan)
		env.store:OnJoin(env.fan)
		eq(env.store:Game(env.fan, env.key).vote, 1)
		env.store:Vote(env.fan, env.key, 1)
		eq(env.store:GetEntry(env.key).u, 1)
	end)

	T:test("Store : données illisibles, vote refusé et sauvegarde jamais écrasée", function()
		local env = played(nil, { strict = true })
		env.store:Vote(env.fan, env.key, 1)
		env.store:OnLeave(env.fan)
		env.service._opts.failGet = true
		env.store:OnJoin(env.fan)
		env.service._opts.failGet = false
		eq((env.store:Vote(env.fan, env.key, -1)), false)
		env.store:RecordPlay(env.fan, env.key)
		env.store:OnLeave(env.fan)
		env.store:OnJoin(env.fan)
		eq(env.store:Game(env.fan, env.key).vote, 1, "ancien vote intact")
	end)

	T:test("Store : avis filtré, un par joueur, une minute entre deux envois", function()
		local env = played(nil, {
			filter = function(text)
				return (text:gsub("vilain", "######"))
			end,
		})
		ok(env.store:Review(env.fan, env.key, "  Un vilain   jeu "))
		local list = env.store:Game(env.owner, env.key).reviews
		eq(list[1].text, "Un ###### jeu")
		eq((env.store:Review(env.fan, env.key, "Encore")), false, "trop tôt")
		env.now += 61
		ok(env.store:Review(env.fan, env.key, "Finalement bien"))
		list = env.store:Game(env.owner, env.key).reviews
		eq(#list, 1)
		eq(list[1].text, "Finalement bien")
		env.now += 61
		eq((env.store:Review(env.fan, env.key, "ab")), false, "trop court")
		eq((env.store:Review(env.fan, env.key, string.rep("a", 201))), false, "trop long")
	end)

	T:test("Store : filtre en panne, avis non publié", function()
		local env = played(nil, {
			filter = function()
				return nil
			end,
		})
		eq((env.store:Review(env.fan, env.key, "Bonjour")), false)
		eq(#env.store:Game(env.fan, env.key).reviews, 0)
	end)

	T:test("Store : avis signalé caché au signaleur, puis à tous après 3 signalements", function()
		local env = played()
		env.store:Review(env.fan, env.key, "Un avis")
		ok(env.store:Report(person(31), env.key, 20))
		ok(env.store:Report(person(31), env.key, 20))
		eq(#env.store:Game(person(31), env.key).reviews, 0, "signaleur")
		eq(#env.store:Game(person(40), env.key).reviews, 1, "les autres")
		env.store:Report(person(32), env.key, 20)
		env.store:Report(person(33), env.key, 20)
		eq(#env.store:Game(person(40), env.key).reviews, 0, "tous")
		eq((env.store:Report(env.fan, env.key, 20)), false, "son propre avis")
	end)

	T:test("Store : abonnement compté une fois, puis retiré", function()
		local env = played()
		ok(env.store:Follow(env.fan, 10, true))
		ok(env.store:Follow(env.fan, 10, true))
		local c = env.store:Creator(env.fan, 10)
		eq(c.followers, 1)
		eq(c.following, true)
		eq(#env.store:Following(env.fan).creators, 1)
		ok(env.store:Follow(env.fan, 10, false))
		eq(env.store:Creator(env.fan, 10).followers, 0)
		eq((env.store:Follow(env.owner, 10, true)), false, "soi-même")
		eq((env.store:Follow(env.fan, 999, true)), false, "inconnu")
	end)

	T:test("Store : une visite par joueur et par jeu toutes les 10 min, jamais la sienne", function()
		local env = played()
		eq(env.store:RecordPlay(env.fan, env.key), false)
		env.now += 601
		eq(env.store:RecordPlay(env.fan, env.key), true)
		eq(env.store:RecordPlay(env.owner, env.key), false)
		eq(env.store:VisitsOf(10).g1, 2)
	end)

	local function arenas(env, count)
		local parent = Instance.new("Folder")
		return ArenaService.new({ core = env.core, store = env.store, count = count, parent = parent }), parent
	end

	T:test("Zones : le même jeu est partagé, une zone vide est réutilisée", function()
		local env = played()
		env.store:SyncGames(env.owner, { published("g1", "Forêt gelée"), published("g2", "Autre", "p2") })
		local zones, parent = arenas(env, 1)
		local a, b = person(50), person(51)
		ok(zones:Play(a, env.key))
		ok(zones:Play(b, env.key))
		eq(env.core.builds, 1, "une construction")
		eq(zones:Playing(env.key), 2)
		local other = Rules.gameKey(10, "g2")
		eq((zones:Play(person(52), other)), false, "zone occupée")
		zones:Sweep()
		eq(#parent:GetChildren(), 1, "zone occupée gardée")
		for _, list in pairs(env.core.players) do
			table.clear(list)
		end
		ok(zones:Play(person(52), other), "zone libérée réutilisée")
		eq(zones:Playing(env.key), 0)
		for _, list in pairs(env.core.players) do
			table.clear(list)
		end
		zones:Sweep()
		eq(#parent:GetChildren(), 0, "tout est nettoyé")
	end)

	T:test("Zones : une mise à jour ouvre sa propre zone, au nom publié", function()
		local env = played()
		local zones = arenas(env, 2)
		ok(zones:Play(person(50), env.key))
		eq(env.core.title, "Forêt gelée")
		local g = published("g1", "Forêt gelée 2")
		g.build, g.version = "2", 2
		env.store:SyncGames(env.owner, { g })
		ok(zones:Play(person(51), env.key))
		eq(env.core.builds, 2, "la nouvelle version n'est pas celle de la partie en cours")
		eq(env.core.title, "Forêt gelée 2")
		ok(zones:Play(person(52), env.key))
		eq(env.core.builds, 2, "partagée ensuite")
	end)

	T:test("Zones : construction ratée, la zone redevient libre", function()
		local env = played()
		local zones, parent = arenas(env, 1)
		env.core.fail = true
		eq((zones:Play(person(50), env.key)), false)
		eq(#parent:GetChildren(), 0)
		env.core.fail = false
		ok(zones:Play(person(50), env.key))
		eq((zones:Play(person(50), "10_inconnu")), false, "jeu inconnu")
	end)

	T:test("StoreNet : entrées invalides refusées sans erreur", function()
		local env = played()
		local now = 0
		local net = StoreNet.new({
			store = env.store,
			arenas = arenas(env, 1),
			clock = function()
				now += 1
				return now
			end,
		})
		for _, case in ipairs({
			{ "Rien" },
			{ 5 },
			{ "Home", "texte" },
			{ "Game", { id = {} } },
			{ "Game", { id = "10_absent" } },
			{ "Creator", { userId = 0 / 0 } },
			{ "Search", { text = "\255" } },
			{ "Search", { theme = "Pirate" } },
			{ "Vote", { id = env.key, value = "1" } },
			{ "Follow", { userId = 10, on = "oui" } },
			{ "Report", { id = env.key, author = "x" } },
		}) do
			local good, why = net:Handle(env.fan, case[1], case[2])
			eq(good, false, tostring(case[1]))
			ok(type(why) == "string" and why ~= "Erreur interne.", tostring(case[1]) .. " : " .. tostring(why))
		end
		local good, data = net:Handle(env.fan, "Vote", { id = env.key, value = 1 })
		eq(good, true)
		eq(data.up, 1)
	end)

	T:test("Core : un jeu de zone ne touche pas le terrain du créateur", function()
		TestEnv.with(nil, function(env)
			local owner = env.player(1001)
			local req, why =
				env.core:Generate(owner, "Une grande aventure avec des plateformes et des pièces", Modes.CompleteGame)
			ok(req, why and why.message)
			local draft = env.core:GetLastDraft(1001)
			ok(draft, "brouillon généré")
			local structure = env.core:GetProjectStructure(1001, draft.projectId)
			ok(structure, "structure")
			local id = env.core:BuildInZone(-1000001, structure, { x = 1300, y = 0, z = 0 })
			ok(id, "zone construite")
			local root = env.parent:FindFirstChild("AI_CORE_Generated")
			eq(#root:GetChildren(), 2, "terrain et zone")
			eq(#env.core:GamePlayers(-1000001), 0)
			env.core:CleanupGame(id)
			eq(#root:GetChildren(), 1, "terrain intact")
		end)
	end)

	return T
end
