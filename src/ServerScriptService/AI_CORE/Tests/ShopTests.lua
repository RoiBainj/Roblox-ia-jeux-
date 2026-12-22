--!nonstrict
--[[
	ShopTests — Boutique : décors à débloquer (ThemeGate, catalogue) et leur effet sur la génération.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TestHarness = require(script.Parent.TestHarness)
local TestEnv = require(script.Parent.TestEnv)
local ThemeGate = require(script.Parent.Parent.Economy.ThemeGate)
local Themes = require(script.Parent.Parent.Engines.Themes)
local Shared = ReplicatedStorage:WaitForChild("AI_CORE_Shared")
local Catalog = require(Shared:WaitForChild("CityCatalog"))
local Constants = require(Shared:WaitForChild("Constants"))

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

	return T
end
