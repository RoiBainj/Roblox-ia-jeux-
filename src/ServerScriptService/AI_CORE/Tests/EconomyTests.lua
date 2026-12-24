--!nonstrict
--[[
	EconomyTests — formules BloxHub (visites, DevBux, niveau), profils joueurs sauvegardés et
	service BloxHub (publier, mettre à jour, terrain, simulation, rattrapage, vraies visites).
	Faux DataStore en mémoire (aucun accès réel).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TestHarness = require(script.Parent.TestHarness)
local TestEnv = require(script.Parent.TestEnv)
local Rules = require(ReplicatedStorage:WaitForChild("AI_CORE_Shared"):WaitForChild("BloxHubRules"))
local PlayerProfile = require(script.Parent.Parent.Economy.PlayerProfile)
local BloxHubService = require(script.Parent.Parent.Economy.BloxHubService)
local EconomyNet = require(script.Parent.Parent.Economy.EconomyNet)

local FULL_PAGE = { name = "Mon obby", icon = "rbxassetid://1", description = "Un obby facile." }

local function newGame(overrides)
	local g = {
		id = "g1",
		title = "Mon obby",
		page = FULL_PAGE,
		qualityScore = 0.8,
		builtCount = 3,
		publishedAt = 0,
		boost = 0,
		stats = { visits = 0, likes = 0, devbux = 0, realVisits = 0 },
	}
	for k, v in pairs(overrides or {}) do
		g[k] = v
	end
	return g
end

-- générateur sans aléa : NextNumber(a, b) renvoie toujours 1 (milieu de 0,85–1,15)
local function flatRng()
	return {
		NextNumber = function()
			return 1
		end,
	}
end

return function()
	local T = TestHarness.new("EconomyTests")
	local eq, ok = T.eq, T.ok

	T:test("BloxHubRules : page complète = 1, sans icône ni description = 0.36", function()
		eq(Rules.pageFactor(FULL_PAGE), 1, "page complète")
		local f = Rules.pageFactor({ name = "Mon obby" })
		ok(math.abs(f - 0.36) < 1e-9, "sans icône ni description : " .. f)
		ok(math.abs(Rules.pageFactor({ name = "x", icon = "", description = "  " }) - 0.36) < 1e-9, "vides = absents")
	end)

	T:test(
		"BloxHubRules : 60 min d'un jeu score 0.8, 3 mécaniques, page complète, neuf → entre 300 et 900 visites (rng graine 1)",
		function()
			local g = newGame()
			local r = Rules.tick(g, 60, 60 * 60, Random.new(1))
			ok(r.visits >= 300 and r.visits <= 900, "visites : " .. r.visits)
			ok(r.devbux > 0 and r.devbux < r.visits, "DevBux entre 0 et les visites : " .. r.devbux)
			ok(r.likes > 0 and r.likes < r.visits, "j'aime : " .. r.likes)
			ok(Rules.onlineNow(g, 60 * 60) > 0, "joueurs en ligne")
		end
	)

	T:test("BloxHubRules : levelFor(0)=1, levelFor(800)=3, levelFor(10^9)=8", function()
		eq(Rules.levelFor(0), 1, "0")
		eq(Rules.levelFor(199), 1, "199")
		eq(Rules.levelFor(200), 2, "200")
		eq(Rules.levelFor(800), 3, "800")
		eq(Rules.levelFor(10 ^ 9), 8, "10^9")
	end)

	T:test("BloxHubRules : le nom d'office suit le jeu, un nom choisi reste", function()
		local before =
			{ title = "Tour — Édition Glaciale", page = { name = "Tour — Édition Glaciale", icon = "i" } }
		local now = { title = "Tour — Édition Nocturne", recipe = "tower" }
		eq(Rules.updatedPage(before, now).name, "Tour — Édition Nocturne")
		eq(Rules.updatedPage(before, now).icon, "i", "l'icône ne bouge pas")
		eq(before.page.name, "Tour — Édition Glaciale", "la page en ligne n'est pas touchée")
		before.page.name = "Ma tour à moi"
		eq(Rules.updatedPage(before, now).name, "Ma tour à moi")
	end)

	T:test("BloxHubRules : le carry ne perd jamais de fraction sur 60 ticks de 1 min", function()
		-- 60 ticks d'une minute == un tick de 60 minutes (nouveauté intégrée sur l'intervalle)
		local small = newGame({ qualityScore = 0.37, builtCount = 1 })
		local sum = { visits = 0, likes = 0, devbux = 0 }
		for m = 1, 60 do
			local r = Rules.tick(small, 1, m * 60, flatRng())
			for k in pairs(sum) do
				ok(r[k] == math.floor(r[k]) and r[k] >= 0, k .. " entier positif")
				sum[k] += r[k]
			end
		end
		local big = newGame({ qualityScore = 0.37, builtCount = 1 })
		local r = Rules.tick(big, 60, 60 * 60, flatRng())
		for k in pairs(sum) do
			local a = sum[k] + small.carry[k]
			local b = r[k] + big.carry[k]
			ok(math.abs(a - b) < 1e-6, ("%s : %.6f ~= %.6f"):format(k, a, b))
			ok(small.carry[k] >= 0 and small.carry[k] < 1, k .. " : reste dans [0, 1[")
		end
	end)

	T:test("PlayerProfile : store absent → profil mémoire, dirty", function()
		local broken = {
			GetDataStore = function()
				error("Studio sans accès aux API")
			end,
		}
		local profiles = PlayerProfile.new({ dataStoreService = broken, wait = function() end })
		local p = profiles:Load(77)
		eq(p.devbux, 0, "solde de départ")
		eq(#p.games, 0, "aucun jeu")
		eq(p.dirty, true, "dirty")
		eq(profiles:Save(77, p), false, "sauvegarde impossible signalée")
		eq(p.dirty, true, "toujours dirty")
	end)

	T:test("PlayerProfile : Save puis Load redonne devbux et games", function()
		local service = TestEnv.fakeDataStoreService()
		local profiles = PlayerProfile.new({ dataStoreService = service, wait = function() end })
		local p = profiles:Load(77)
		p.devbux = 1234
		p.purchases.theme_lava = true
		table.insert(p.games, newGame())
		ok(profiles:Save(77, p), "sauvegarde")
		eq(p.dirty, nil, "plus dirty")
		-- « nouvelle session » : autre instance, même DataStore
		local again = PlayerProfile.new({ dataStoreService = service, wait = function() end }):Load(77)
		eq(again.devbux, 1234, "devbux")
		eq(#again.games, 1, "jeux")
		eq(again.games[1].title, "Mon obby", "titre du jeu")
		eq(again.purchases.theme_lava, true, "achat")
		eq(again.dirty, nil, "profil sauvegardé : pas dirty")
	end)

	-- ------------------------------------------------------------ BloxHubService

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

	-- faux Core : un brouillon par joueur et le projet actuellement sur son terrain
	local function fakeCore()
		local core = { drafts = {}, plot = {}, builds = {} }
		function core:GetLastDraft(userId)
			return self.drafts[userId]
		end
		function core:GetPlotProjectId(userId)
			return self.plot[userId]
		end
		function core:BuildProjectOnPlot(userId, projectId)
			table.insert(self.builds, { userId, projectId })
			self.plot[userId] = projectId
			return true
		end
		return core
	end

	local ROLES = { [1] = { 1, "owner" }, [2] = { 1, "member" } }
	local studios = {
		RoleOf = function(_, userId)
			local r = ROLES[userId]
			if r then
				return r[1], r[2]
			end
			return nil
		end,
	}

	local ICON = Rules.ICONS[1]

	local function setup(opts)
		opts = opts or {}
		local now = opts.now or 1000000
		local env = {
			service = opts.service or TestEnv.fakeDataStoreService(),
			core = fakeCore(),
		}
		env.clock = function()
			return now
		end
		env.advance = function(seconds)
			now += seconds
		end
		env.profiles = PlayerProfile.new({ dataStoreService = env.service, clock = env.clock, wait = function() end })
		env.hub = BloxHubService.new({
			profiles = env.profiles,
			core = env.core,
			studios = studios,
			strict = opts.strict,
			clock = env.clock,
			rng = flatRng(),
			filter = opts.filter or function(text)
				return text
			end,
			spawn = function(fn)
				fn()
			end,
		})
		return env
	end

	local function draft(projectId, over)
		local d = {
			projectId = projectId or "proj1",
			title = "Obby",
			qualityScore = 0.8,
			builtCount = 3,
			theme = "Jungle",
			build = "b1",
			version = 1,
			finished = true,
		}
		for k, v in pairs(over or {}) do
			d[k] = v
		end
		return d
	end
	local PAGE = { name = "Mon obby", icon = ICON, description = "Facile" }

	T:test("Publier : un jeu jamais fini est refusé, à la publication comme à la mise à jour", function()
		local env = setup()
		local p = fakePlayer(1)
		env.hub:OnJoin(p)
		env.core.drafts[1] = draft("proj1", { finished = false })
		local okP, why = env.hub:Publish(p, PAGE)
		eq(okP, false)
		eq(why, "Finis ton jeu pour le publier.")
		eq(#env.hub:Snapshot(1).games, 0)
		env.core.drafts[1] = draft("proj1")
		local _, id = env.hub:Publish(p, PAGE)
		env.core.drafts[1] = draft("proj1", { finished = false, build = "b2", version = 2 })
		local okU, whyU = env.hub:Update(p, id)
		eq(okU, false, "mise à jour refusée aussi")
		eq(whyU, "Finis ton jeu pour le publier.")
		eq((env.hub:Publish(p, PAGE)), false, "republier refusé aussi")
	end)

	T:test("Publier : deux appuis publient un seul jeu, même pendant le filtrage du nom", function()
		local env, p, inner
		env = setup({
			filter = function(text)
				if not inner then -- le deuxième appui arrive pendant que le premier attend le filtre
					inner = true
					inner = { env.hub:Publish(p, PAGE) }
				end
				return text
			end,
		})
		p = fakePlayer(1)
		env.hub:OnJoin(p)
		env.core.drafts[1] = draft()
		local okA, a = env.hub:Publish(p, PAGE)
		local okB, b = env.hub:Publish(p, { name = "Autre nom", icon = ICON, description = "Facile" })
		ok(okA and okB and inner[1])
		eq(a, inner[2], "deuxième appui")
		eq(a, b, "même jeu")
		eq(#env.hub:Snapshot(1).games, 1)
		eq(env.hub:Snapshot(1).games[1].page.name, "Autre nom", "la page suit")
	end)

	T:test("Publier : l'étape suivante part aussitôt, à la publication comme à la mise à jour", function()
		local env = setup()
		local p = fakePlayer(1)
		env.hub:OnJoin(p)
		env.core.drafts[1] = draft("proj1")
		local seen = {}
		env.hub.changed = function(userId)
			local d = env.hub:Snapshot(userId).draft
			table.insert(seen, d and d.published)
		end
		local _, id = env.hub:Publish(p, PAGE)
		eq(#seen, 1, "publié")
		eq(seen[1], true, "l'état envoyé dit déjà « publié »")
		env.core.drafts[1] = draft("proj1", { build = "b2", version = 2 })
		env.hub:Update(p, id)
		eq(#seen, 2, "mis à jour")
	end)

	T:test("Profil illisible à l'arrivée : la vraie sauvegarde n'est jamais écrasée", function()
		local service = TestEnv.fakeDataStoreService()
		local p = fakePlayer(1)
		local env = setup({ service = service })
		env.hub:OnJoin(p)
		env.core.drafts[1] = draft()
		ok(env.hub:Publish(p, PAGE))
		env.hub:OnLeave(p)
		service._opts.failGet = true
		env = setup({ service = service, strict = true })
		env.hub:OnJoin(p)
		env.core.drafts[1] = draft("proj2")
		local good, why = env.hub:Publish(p, PAGE)
		eq(good, false, "rien publié qui serait perdu")
		eq(why, "Tes données n'ont pas pu être lues : reviens plus tard.")
		env.hub:SaveAll()
		env.hub:OnLeave(p)
		service._opts.failGet = nil
		eq(#setup({ service = service }).profiles:Load(1).games, 1, "le jeu publié est toujours là")
	end)

	T:test("Parti pendant la lecture de son profil : rien n'est gardé", function()
		local env = setup()
		local p = fakePlayer(1)
		local load = env.profiles.Load
		env.profiles.Load = function(self, userId)
			local profile = load(self, userId)
			env.hub:OnLeave(p)
			return profile
		end
		eq(env.hub:OnJoin(p), nil)
		eq(env.hub:GetProfile(1), nil, "aucune vieille copie à réécrire à la fermeture")
	end)

	T:test("Mettre un autre jeu sur le terrain : l'état suit, Publier ne renomme pas le mauvais jeu", function()
		local env = setup()
		local p = fakePlayer(1)
		env.hub:OnJoin(p)
		env.core.drafts[1] = draft("proj1")
		local _, id = env.hub:Publish(p, PAGE)
		local seen = 0
		env.hub.changed = function()
			seen += 1
		end
		ok(env.hub:SetOnPlot(p, id))
		eq(seen, 1, "état renvoyé")
		local net = EconomyNet.new({ bloxhub = env.hub })
		local good = net:Handle(p, "Publish", { name = "Autre jeu", icon = ICON, projectId = "proj2" })
		eq(good, false, "la page d'un autre projet")
		eq(env.hub:Snapshot(1).games[1].page.name, "Mon obby", "la fiche n'a pas bougé")
		ok(net:Handle(p, "Publish", { name = "Nouveau nom", icon = ICON, projectId = "proj1" }))
	end)

	T:test("Publier : avec 20 jeux, on met encore à jour un jeu déjà publié", function()
		local env = setup()
		local p = fakePlayer(1)
		env.hub:OnJoin(p)
		for i = 1, Rules.MAX_GAMES do
			env.core.drafts[1] = draft("proj" .. i)
			ok(env.hub:Publish(p, PAGE), "jeu " .. i)
		end
		ok(env.hub:Publish(p, PAGE), "le dernier, encore")
		env.core.drafts[1] = draft("un de trop")
		eq((env.hub:Publish(p, PAGE)), false)
	end)

	T:test("Brouillon : publié ou non, avec sa page déjà remplie", function()
		local env = setup()
		local p = fakePlayer(1)
		env.hub:OnJoin(p)
		eq(env.hub:Snapshot(1).draft, nil)
		env.core.drafts[1] = draft("proj1", { title = "La Tour Infinie", recipe = "tower", pitch = "grimpe" })
		local d = env.hub:Snapshot(1).draft
		eq(d.finished, true)
		eq(d.published, false)
		eq(d.gameId, nil)
		eq(d.page.name, "La Tour Infinie")
		local _, id = env.hub:Publish(p, PAGE)
		d = env.hub:Snapshot(1).draft
		eq(d.published, true)
		eq(d.gameId, id)
		eq(d.page.name, "Mon obby", "la page publiée")
		env.core.drafts[1].build = "b2"
		d = env.hub:Snapshot(1).draft
		eq(d.published, false, "modifié depuis")
		eq(d.gameId, id)
	end)

	T:test("Publier : la nouveauté ne se recharge qu'avec une vraie nouvelle version", function()
		local env = setup()
		local p = fakePlayer(1)
		env.hub:OnJoin(p)
		env.core.drafts[1] = draft()
		local _, id = env.hub:Publish(p, PAGE)
		env.advance(6 * 3600)
		local before = env.hub:NoveltyOf(1, id)
		ok(env.hub:Update(p, id))
		eq(env.hub:NoveltyOf(1, id), before, "même version")
		env.core.drafts[1] = draft("proj1", { build = "b2", version = 2 })
		ok(env.hub:Publish(p, PAGE))
		ok(env.hub:NoveltyOf(1, id) > before + 0.4, "nouvelle version")
	end)

	T:test("Page proposée : nom, icône du genre et phrase prêts à publier", function()
		local page =
			Rules.defaultPage({ title = "La Tour Infinie", recipe = "tower", pitch = "évite le vide jusqu'au sommet" })
		eq(page.name, "La Tour Infinie")
		eq(page.icon, Rules.ICONS[table.find(Rules.ICON_NAMES, "trophy")])
		eq(page.description, "Évite le vide jusqu'au sommet")
		eq(Rules.pageFactor(page), 1, "rien ne manque")
		eq(Rules.defaultPage({ title = "" }).name, "Mon jeu")
		eq(Rules.defaultPage({ title = "ab" }).name, "Mon jeu", "trop court")
		local long = Rules.defaultPage({ title = ("é"):rep(60), pitch = ("à"):rep(300), recipe = "inconnu" })
		eq(utf8.len(long.name), Rules.NAME_MAX)
		eq(utf8.len(long.description), Rules.DESCRIPTION_MAX)
		ok(Rules.isIcon(long.icon))
	end)

	T:test("BloxHubService : Publish sans brouillon refusé", function()
		local env = setup()
		local p = fakePlayer(1)
		env.hub:OnJoin(p)
		local okP, why = env.hub:Publish(p, { name = "Mon obby", icon = ICON, description = "" })
		eq(okP, false, "refusé")
		ok(type(why) == "string" and #why > 0, "raison")
	end)

	T:test("BloxHubService : Publish avec nom filtré → texte filtré enregistré", function()
		local env = setup({
			filter = function()
				return "###"
			end,
		})
		local p = fakePlayer(1)
		env.hub:OnJoin(p)
		env.core.drafts[1] = draft()
		local okP, id = env.hub:Publish(p, { name = "Gros mot", icon = ICON, description = "Encore un gros mot" })
		ok(okP, "publié")
		local snap = env.hub:Snapshot(1)
		eq(#snap.games, 1, "un jeu")
		eq(snap.games[1].id, id, "identifiant")
		eq(snap.games[1].page.name, "###", "nom filtré")
		eq(snap.games[1].page.description, "###", "description filtrée")
		-- refus : nom trop court, description trop longue, filtre en panne
		eq((env.hub:Publish(p, { name = "ab", icon = ICON })), false, "nom de 2 caractères")
		eq(
			(env.hub:Publish(p, { name = "Mon obby", icon = ICON, description = string.rep("a", 201) })),
			false,
			"201 caractères"
		)
	end)

	T:test("BloxHubService : icône inconnue refusée", function()
		local env = setup()
		local p = fakePlayer(1)
		env.hub:OnJoin(p)
		env.core.drafts[1] = draft()
		eq((env.hub:Publish(p, { name = "Mon obby", icon = "rbxassetid://999" })), false, "icône hors liste")
		eq((env.hub:Publish(p, { name = "Mon obby", icon = 42 })), false, "icône non texte")
		eq(#env.hub:Snapshot(1).games, 0, "rien publié")
	end)

	T:test("BloxHubService : Update garde les visites et recharge boost", function()
		local env = setup()
		local p = fakePlayer(1)
		env.hub:OnJoin(p)
		env.core.drafts[1] = draft("proj1")
		local _, id = env.hub:Publish(p, { name = "Mon obby", icon = ICON, description = "Facile" })
		env.advance(6 * 3600)
		env.hub:TickAll(60)
		local game = env.hub:Snapshot(1).games[1]
		local visits = game.stats.visits
		ok(visits > 0, "des visites")
		local before = env.hub:NoveltyOf(1, id)
		env.core.drafts[1] =
			draft("proj2", { title = "Obby v2", qualityScore = 0.9, builtCount = 4, theme = "Ice", build = "b2" })
		ok(env.hub:Update(p, id), "mise à jour")
		game = env.hub:Snapshot(1).games[1]
		eq(game.stats.visits, visits, "visites gardées")
		eq(game.title, "Obby v2", "nouveau titre")
		ok(
			env.hub:NoveltyOf(1, id) > before + 0.4,
			("nouveauté rechargée : %.2f -> %.2f"):format(before, env.hub:NoveltyOf(1, id))
		)
		eq((env.hub:Update(p, "inconnu")), false, "jeu inconnu refusé")
	end)

	T:test("BloxHubService : SetOnPlot refusé pour un membre", function()
		local env = setup()
		local owner, member = fakePlayer(1), fakePlayer(2)
		env.hub:OnJoin(owner)
		env.hub:OnJoin(member)
		env.core.drafts[2] = draft("projM")
		local _, id = env.hub:Publish(member, { name = "Jeu du membre", icon = ICON })
		eq((env.hub:SetOnPlot(member, id)), false, "membre refusé")
		eq(#env.core.builds, 0, "rien reconstruit")
		env.core.drafts[1] = draft("projO")
		local _, ownId = env.hub:Publish(owner, { name = "Jeu du directeur", icon = ICON })
		ok(env.hub:SetOnPlot(owner, ownId), "directeur accepté")
		eq(env.core.builds[1][2], "projO", "projet reconstruit")
	end)

	T:test("BloxHubService : TickAll ajoute des DevBux et met AIC_DevBux", function()
		local env = setup()
		local p = fakePlayer(1)
		env.hub:OnJoin(p)
		env.core.drafts[1] = draft()
		env.hub:Publish(p, { name = "Mon obby", icon = ICON, description = "Facile" })
		env.advance(600)
		env.hub:TickAll(10)
		local snap = env.hub:Snapshot(1)
		ok(snap.devbux > 0, "solde > 0")
		eq(p:GetAttribute("AIC_DevBux"), snap.devbux, "attribut")
		eq(p:GetAttribute("AIC_TotalVisits"), snap.totalVisits, "attribut des visites (compteur en ville)")
		ok(snap.games[1].stats.visits > 0, "visites")
		ok(snap.level >= 1, "niveau")
		-- dépenses : refus si solde insuffisant, jamais négatif
		eq(env.hub:Spend(1, snap.devbux + 1), false, "solde insuffisant")
		ok(env.hub:Spend(1, snap.devbux), "tout dépenser")
		eq(env.hub:Snapshot(1).devbux, 0, "solde à 0")
		eq(env.hub:Spend(1, -5), false, "montant négatif refusé")
	end)

	T:test("BloxHubService : rattrapage depuis lastSeen limité à 480 min", function()
		local service = TestEnv.fakeDataStoreService()
		local now = 5000000
		local game = newGame({ publishedAt = now - 48 * 3600 })
		local seed = PlayerProfile.new({ dataStoreService = service, wait = function() end })
		local profile = seed:Load(1)
		profile.lastSeen = now - 24 * 3600
		table.insert(profile.games, game)
		seed:Save(1, profile)

		local env = setup({ service = service, now = now })
		env.hub:OnJoin(fakePlayer(1))
		local got = env.hub:Snapshot(1).games[1].stats.visits
		local expected = Rules.tick(newGame({ publishedAt = now - 48 * 3600 }), Rules.MAX_CATCHUP_MIN, now, flatRng())
		eq(got, expected.visits, "visites = 480 min")
		ok(got > 0, "des visites rattrapées")
	end)

	T:test("BloxHubService : visite réelle comptée une fois par visiteur et par 10 min", function()
		local env = setup()
		local owner, visitor = fakePlayer(1), fakePlayer(3)
		env.hub:OnJoin(owner)
		env.core.drafts[1] = draft("projO")
		env.core.plot[1] = "projO" -- le brouillon publié est sur le terrain
		env.hub:Publish(owner, { name = "Mon obby", icon = ICON })
		env.hub:RecordRealVisit(1, visitor)
		env.hub:RecordRealVisit(1, visitor)
		local snap = env.hub:Snapshot(1)
		eq(snap.games[1].stats.realVisits, 1, "une seule visite")
		eq(snap.devbux, Rules.REAL_VISIT_DEVBUX, "DevBux de la visite")
		env.hub:RecordRealVisit(1, owner)
		eq(env.hub:Snapshot(1).games[1].stats.realVisits, 1, "le propriétaire ne compte pas")
		env.advance(601)
		env.hub:RecordRealVisit(1, visitor)
		eq(env.hub:Snapshot(1).games[1].stats.realVisits, 2, "de nouveau après 10 min")
	end)

	-- ------------------------------------------------------------ EconomyNet

	local function fakeNet()
		local calls = {}
		local hub = {}
		for _, m in ipairs({ "Publish", "Update", "SetOnPlot" }) do
			hub[m] = function(_, _, arg)
				table.insert(calls, { m, arg })
				return true
			end
		end
		local now = 0
		local net = EconomyNet.new({
			bloxhub = hub,
			clock = function()
				return now
			end,
		})
		return net, calls
	end

	T:test("EconomyNet : description de 201 caractères refusée", function()
		local net, calls = fakeNet()
		local p = fakePlayer(1)
		eq(
			(net:Handle(p, "Publish", { name = "Mon obby", icon = ICON, description = string.rep("é", 201) })),
			false,
			"201"
		)
		eq((net:Handle(p, "Publish", { name = string.rep("a", 41), icon = ICON })), false, "nom de 41")
		eq((net:Handle(p, "Publish", { name = "Mon obby", icon = 12 })), false, "icône non texte")
		eq(#calls, 0, "BloxHubService jamais appelé")
		ok(
			net:Handle(p, "Publish", { name = "Mon obby", icon = ICON, description = string.rep("é", 200) }),
			"200 accepté"
		)
		eq(calls[1][2].description, string.rep("é", 200), "description transmise")
	end)

	T:test("EconomyNet : gameId non string refusé", function()
		local net, calls = fakeNet()
		local p = fakePlayer(1)
		eq((net:Handle(p, "Update", { gameId = 42 })), false, "Update nombre")
		eq((net:Handle(p, "SetOnPlot", { gameId = string.rep("x", 65) })), false, "SetOnPlot trop long")
		eq((net:Handle(p, "SetOnPlot", {})), false, "SetOnPlot sans gameId")
		eq((net:Handle(p, "Vendre", {})), false, "action inconnue")
		eq(#calls, 0, "BloxHubService jamais appelé")
		ok(net:Handle(p, "Update", { gameId = "g1" }), "Update valide")
	end)

	T:test("EconomyNet : seau à jetons", function()
		local net = fakeNet()
		local p = fakePlayer(1)
		for i = 1, 6 do
			ok(net:Handle(p, "GetState"), "demande " .. i)
		end
		local accepted, why, limited = net:Handle(p, "GetState")
		eq(accepted, false, "7e demande")
		eq(limited, true, "limitée")
		ok(tostring(why):find("Trop", 1, true), "raison claire")
	end)

	return T
end
