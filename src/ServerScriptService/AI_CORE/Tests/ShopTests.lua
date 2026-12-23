--!nonstrict
--[[
	ShopTests — Boutique : décors à débloquer (ThemeGate, catalogue) et leur effet sur la génération.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TestHarness = require(script.Parent.TestHarness)
local TestEnv = require(script.Parent.TestEnv)
local ThemeGate = require(script.Parent.Parent.Economy.ThemeGate)
local ShopService = require(script.Parent.Parent.Economy.ShopService)
local StudioBuilder = require(script.Parent.Parent.World.City.StudioBuilder)
local BloxHubService = require(script.Parent.Parent.Economy.BloxHubService)
local PlayerProfile = require(script.Parent.Parent.Economy.PlayerProfile)
local Themes = require(script.Parent.Parent.Engines.Themes)
local Shared = ReplicatedStorage:WaitForChild("AI_CORE_Shared")
local Catalog = require(Shared:WaitForChild("CityCatalog"))
local Constants = require(Shared:WaitForChild("Constants"))
local Rules = require(Shared:WaitForChild("BloxHubRules"))

local function emptyProfile()
	return { devbux = 0, games = {}, purchases = {}, totalVisits = 0 }
end

local function lastAssistant(chat)
	for i = #chat.turns, 1, -1 do
		if chat.turns[i].role == "assistant" then
			return chat.turns[i].text
		end
	end
	return ""
end

return function()
	local T = TestHarness.new("ShopTests")
	local eq, ok, no = T.eq, T.ok, T.no

	T:test("ThemeGate : Jungle débloqué au départ", function()
		local p = emptyProfile()
		ok(ThemeGate.isUnlocked("Jungle", p), "Jungle")
		ok(ThemeGate.isUnlocked("Ice", p), "Glace")
		ok(ThemeGate.isUnlocked("Night", p), "Nuit")
		no(ThemeGate.isUnlocked("Space", p), "Espace verrouillé")
		eq(ThemeGate.fallback(), "Jungle", "décor de repli")
	end)

	T:test("ThemeGate : Lava verrouillé → Jungle et lockedId Lava", function()
		local theme, locked = ThemeGate.resolve("Lava", emptyProfile())
		eq(theme, "Jungle", "décor utilisé")
		eq(locked, "Lava", "décor à débloquer")
		local none, noLock = ThemeGate.resolve(nil, emptyProfile())
		eq(none, nil, "pas de décor demandé")
		eq(noLock, nil, "rien à débloquer")
		local inconnu = ThemeGate.resolve("Inexistant", emptyProfile())
		eq(inconnu, nil, "décor inconnu ignoré")
	end)

	T:test("ThemeGate : Lava acheté → Lava", function()
		local p = emptyProfile()
		p.purchases.Lava = true
		local theme, locked = ThemeGate.resolve("Lava", p)
		eq(theme, "Lava", "décor")
		eq(locked, nil, "rien à débloquer")
		ok(ThemeGate.isUnlocked("Lava", p), "débloqué")
	end)

	T:test("CityCatalog : chaque thème existe dans Themes.lua", function()
		ok(#Catalog.Themes == 6, "6 décors au catalogue")
		local seen = {}
		for _, t in ipairs(Catalog.Themes) do
			ok(Themes.Get(t.id), "décor " .. tostring(t.id) .. " absent de Themes.lua")
			ok(type(t.price) == "number" and t.price >= 0, "prix de " .. t.id)
			ok(type(t.level) == "number" and t.level >= 1, "niveau de " .. t.id)
			eq(t.starter == true, t.price == 0, "départ = gratuit pour " .. t.id)
			seen[t.id] = true
		end
		for _, id in ipairs(Themes.List()) do
			ok(seen[id], "décor " .. id .. " absent du catalogue")
		end
		ok(#Catalog.Ads >= 2, "campagnes de pub")
		for _, ad in ipairs(Catalog.Ads) do
			ok(ad.price > 0 and ad.minutes > 0 and ad.mult > 1, "pub " .. tostring(ad.id))
		end
	end)

	T:test(
		"Pipeline : génération « un obby dans un volcan » sans achat → thème Jungle et mention dans le résumé",
		function()
			TestEnv.with(nil, function(env)
				env.core:SetProfileSource(function()
					return emptyProfile()
				end)
				local p = env.player(3301)
				local first = env.core:Chat(
					p,
					"Un obby facile de lave avec 6 pièces et 8 plateformes, il faut atteindre l'arrivée",
					nil,
					Constants.Modes.CompleteGame
				)
				local reply = first.action == "build" and first
					or env.core:Chat(p, "go", first.conversationId, Constants.Modes.CompleteGame)
				eq(reply.action, "build", "génération lancée")
				local req = env.core:StartRequest(reply.requestId, p)
				ok(req, "pipeline exécuté")
				eq(req.result.theme, "Jungle", "décor de repli")
				eq(req.result.lockedTheme, "Lava", "décor verrouillé signalé")
				local text = lastAssistant(env.core:GetChat(p, first.conversationId))
				ok(text:find("Boutique", 1, true), "mention de la Boutique : " .. text)
			end)
		end
	)

	-- ------------------------------------------------------------ ShopService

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

	-- 1 = directeur du studio 1, 2 = membre du studio 1
	local ROLES = { [1] = { 1, "owner" }, [2] = { 1, "member" } }
	local studios = {
		RoleOf = function(_, userId)
			local r = ROLES[userId]
			if r then
				return r[1], r[2]
			end
			return nil
		end,
		Crew = function()
			return { owner = 1, seats = { [2] = { userId = 2, name = "Membre" } } }
		end,
	}

	local function flatRng()
		return {
			NextNumber = function()
				return 1
			end,
		}
	end

	local function shopEnv()
		local now = 2000000
		local env = { tiers = {} }
		env.clock = function()
			return now
		end
		env.advance = function(s)
			now += s
		end
		local core = {
			GetLastDraft = function()
				return {
					projectId = "proj",
					title = "Obby",
					qualityScore = 0.8,
					builtCount = 3,
					theme = "Jungle",
					build = "b1",
					finished = true,
				}
			end,
			GetPlotProjectId = function()
				return nil
			end,
		}
		local profiles = PlayerProfile.new({
			dataStoreService = TestEnv.fakeDataStoreService(),
			clock = env.clock,
			wait = function() end,
		})
		env.hub = BloxHubService.new({
			profiles = profiles,
			core = core,
			studios = studios,
			clock = env.clock,
			rng = flatRng(),
			filter = function(t)
				return t
			end,
			spawn = function(fn)
				fn()
			end,
		})
		env.shop = ShopService.new({
			bloxhub = env.hub,
			studios = studios,
			clock = env.clock,
			onHardware = function(index, tier)
				env.tiers[index] = tier
			end,
		})
		env.join = function(id, devbux, visits)
			local p = fakePlayer(id)
			env.hub:OnJoin(p)
			local profile = env.hub:GetProfile(id)
			profile.devbux = devbux or 0
			profile.totalVisits = visits or 0
			return p, profile
		end
		return env
	end

	T:test("ShopService : achat décor débite et ajoute purchases", function()
		local env = shopEnv()
		local p, profile = env.join(1, 1000, 800) -- niveau 3
		ok(env.shop:Buy(p, "Lava"), "achat du Volcan")
		eq(profile.devbux, 850, "150 DB débités")
		eq(profile.purchases.Lava, true, "acheté")
		eq(p:GetAttribute("AIC_DevBux"), 850, "attribut du solde")
		local item
		for _, it in ipairs(env.shop:Catalog(1).items) do
			if it.id == "Lava" then
				item = it
			end
		end
		eq(item and item.owned, true, "marqué possédé dans le catalogue")
	end)

	T:test("ShopService : niveau insuffisant refusé avec « Niveau 3 requis »", function()
		local env = shopEnv()
		local p, profile = env.join(1, 1000, 200) -- niveau 2
		local okB, why = env.shop:Buy(p, "Candy")
		eq(okB, false, "refusé")
		ok(tostring(why):find("Niveau 3 requis", 1, true), "raison : " .. tostring(why))
		eq(profile.devbux, 1000, "solde inchangé")
		eq(profile.purchases.Candy, nil, "pas acheté")
	end)

	T:test("ShopService : solde insuffisant refusé, solde inchangé", function()
		local env = shopEnv()
		local p, profile = env.join(1, 100, 800)
		eq((env.shop:Buy(p, "Lava")), false, "refusé")
		eq(profile.devbux, 100, "solde inchangé")
		eq(profile.purchases.Lava, nil, "pas acheté")
		eq((env.shop:Buy(p, "Inconnu")), false, "article inconnu")
		eq((env.shop:Buy(p, "Jungle")), false, "décor de départ déjà débloqué")
	end)

	T:test("ShopService : double achat", function()
		local env = shopEnv()
		local p, profile = env.join(1, 150, 800)
		ok(env.shop:Buy(p, "Lava"), "premier achat")
		local again, why = env.shop:Buy(p, "Lava")
		eq(again, false, "second achat refusé")
		ok(tostring(why):lower():find("déjà", 1, true), "raison : " .. tostring(why))
		eq(profile.devbux, 0, "solde 0, jamais négatif")
	end)

	T:test("ShopService : pub sur le jeu d'un autre refusée", function()
		local env = shopEnv()
		local owner = env.join(1, 0, 0)
		local _, gameId = env.hub:Publish(owner, { name = "Jeu du directeur", icon = Rules.ICONS[1] })
		local other, profile = env.join(2, 1000, 0)
		eq((env.shop:BuyAd(other, gameId, "Ad10")), false, "pub refusée")
		eq(profile.devbux, 1000, "solde inchangé")
	end)

	T:test("ShopService : seconde pub active refusée", function()
		local env = shopEnv()
		local p, profile = env.join(1, 1000, 0)
		local _, gameId = env.hub:Publish(p, { name = "Mon obby", icon = Rules.ICONS[1] })
		ok(env.shop:BuyAd(p, gameId, "Ad10"), "première pub")
		eq(profile.devbux, 900, "100 DB débités")
		local game = profile.games[1]
		eq(game.ad.mult, 2, "multiplicateur")
		eq(game.ad.endsAt, env.clock() + 600, "fin dans 10 min")
		eq((env.shop:BuyAd(p, gameId, "Ad30")), false, "seconde pub refusée")
		eq(profile.devbux, 900, "solde inchangé")
		env.advance(601)
		ok(env.shop:BuyAd(p, gameId, "Ad30"), "nouvelle pub après la fin")
	end)

	T:test("BloxHubRules : pub ×2 active double les visites, expirée = ×1", function()
		local now = 10 ^ 6
		local function game(ad)
			return {
				page = { name = "x", icon = Rules.ICONS[1], description = "y" },
				qualityScore = 0.5,
				builtCount = 2,
				publishedAt = now - 10 ^ 5, -- nouveauté épuisée
				boost = 0,
				ad = ad,
			}
		end
		local base = Rules.tick(game(nil), 10, now, flatRng()).visits
		local active = Rules.tick(game({ mult = 2, endsAt = now + 60 }), 10, now, flatRng()).visits
		local expired = Rules.tick(game({ mult = 2, endsAt = now - 3600 }), 10, now, flatRng()).visits
		ok(base > 0, "visites de base")
		ok(math.abs(active - 2 * base) <= 1, ("×2 : %d contre %d"):format(active, base))
		eq(expired, base, "pub expirée = ×1")
	end)

	T:test("BloxHubRules : pcTier 5 donne ×1.2 visites", function()
		eq(Rules.hardwareFactor(1), 1, "PC Starter")
		ok(math.abs(Rules.hardwareFactor(5) - 1.2) < 1e-9, "AI Supercomputer")
		local g = {
			page = { name = "x", icon = Rules.ICONS[1], description = "y" },
			qualityScore = 0.5,
			builtCount = 2,
			publishedAt = 0,
			boost = 0,
		}
		local a = Rules.tick(table.clone(g), 60, 10 ^ 6, flatRng(), 1).visits
		local b = Rules.tick(table.clone(g), 60, 10 ^ 6, flatRng(), 5).visits
		ok(math.abs(b - a * 1.2) <= 1, ("%d contre %d"):format(b, a))
	end)

	T:test("ShopService : matériel d'un membre : achat accepté, sans bonus", function()
		local env = shopEnv()
		local member, profile = env.join(2, 100000, 50000)
		ok(env.shop:Buy(member, "PCAdvanced"), "membre accepté")
		eq(profile.devbux, 100000 - 1500, "débité")
		eq(env.shop:PCTierOf(1), 1, "le studio ne change pas de niveau")
		eq(env.shop:BonusOf(1), 0, "aucun bonus")
		local owner, ownerProfile = env.join(1, 100000, 50000)
		ok(env.shop:Buy(owner, "PCAdvanced"), "directeur accepté")
		eq(ownerProfile.devbux, 100000 - 1500, "prix débité")
		eq(env.tiers[1], 2, "PC du studio 1 au niveau 2")
		eq(env.shop:PCTierOf(1), 2, "tier du studio")
	end)

	T:test("StudioBuilder : applyPCTier agrandit l'écran", function()
		-- poste principal minimal : bureau, siège principal, cible de la caméra
		local model = Instance.new("Model")
		local desk = Instance.new("Part")
		desk.Name = "Desk"
		desk.Parent = model
		local seat = Instance.new("Seat")
		seat.Name = "PCSeat"
		seat:SetAttribute("AIC_Main", true)
		seat.Parent = desk
		local screen = Instance.new("Part")
		screen.Name = "PCScreen"
		screen.Parent = desk
		StudioBuilder.applyPCTier(model, 1)
		local tier1 = desk:FindFirstChild("TierScreen")
		ok(tier1, "écran du PC créé")
		local size1 = tier1.Size
		StudioBuilder.applyPCTier(model, 3)
		local tier3 = desk:FindFirstChild("TierScreen")
		eq(#desk:GetChildren(), 4, "pas de doublon (siège, cible, écran, néon)")
		ok(tier3.Size.X > size1.X and tier3.Size.Y > size1.Y, "écran plus grand au palier 3")
		eq(model:GetAttribute("AIC_PCTierShown"), 3, "palier affiché")
		local size3 = tier3.Size -- même pièce réutilisée : on garde sa taille au palier 3
		-- branché sur l'attribut du studio
		model:SetAttribute("AIC_PCTier", 5)
		StudioBuilder.applyPCTier(model, model:GetAttribute("AIC_PCTier"))
		ok(desk.TierScreen.Size.X > size3.X, "palier 5 encore plus grand")
		model:Destroy()
	end)

	return T
end
