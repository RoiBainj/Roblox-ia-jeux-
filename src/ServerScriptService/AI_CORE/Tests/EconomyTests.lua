--!nonstrict
--[[
	EconomyTests — formules BloxHub (visites, DevBux, niveau) et profils joueurs sauvegardés.
	Faux DataStore en mémoire (aucun accès réel).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TestHarness = require(script.Parent.TestHarness)
local TestEnv = require(script.Parent.TestEnv)
local Rules = require(ReplicatedStorage:WaitForChild("AI_CORE_Shared"):WaitForChild("BloxHubRules"))
local PlayerProfile = require(script.Parent.Parent.Economy.PlayerProfile)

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

	return T
end
