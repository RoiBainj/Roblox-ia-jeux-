--!nonstrict
--[[
	PetTests — compagnons IA : une fiche et un modèle 3D par IA, des effets qui montent avec le
	rang, l'IA équipée publiée sur le joueur.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TestHarness = require(script.Parent.TestHarness)
local AI_CORE = script.Parent.Parent
local PetModels = require(AI_CORE.World.PetModels)
local BloxHubService = require(AI_CORE.Economy.BloxHubService)
local Shared = ReplicatedStorage:WaitForChild("AI_CORE_Shared")
local AIPets = require(Shared:WaitForChild("AIPets"))
local Parts = require(Shared:WaitForChild("AIPetParts"))
local Catalog = require(Shared:WaitForChild("CityCatalog"))
local UITheme = require(Shared:WaitForChild("UITheme"))

return function()
	local T = TestHarness.new("PetTests")
	local eq, ok, no = T.eq, T.ok, T.no

	T:test("Chaque IA du catalogue a son compagnon, son modèle 3D et son icône", function()
		for _, m in ipairs(Catalog.Models) do
			local pet = AIPets.of(m.id)
			ok(pet, "fiche : " .. m.id)
			ok(#Parts[pet.key] >= 5, "pièces : " .. pet.key)
			ok(PetModels.MODEL_IDS[pet.key], "identifiant déclaré : " .. pet.key)
			ok(UITheme.Logos[AIPets.icon(m.id)], "icône : " .. m.id)
			ok(#pet.code >= 3 and #pet.tokens >= 3, "textes : " .. m.id)
		end
		no(AIPets.of("Inconnu"), "IA inconnue")
		no(AIPets.of(nil), "aucune IA")
	end)

	T:test("Plus l'IA est forte, plus elle a d'effets", function()
		for i = 2, #Catalog.Models do
			local a, b = AIPets.of(Catalog.Models[i - 1].id).fx, AIPets.of(Catalog.Models[i].id).fx
			for _, k in ipairs({ "glow", "light", "sparkles", "tokens" }) do
				ok(b[k] > a[k], k .. " au rang " .. i)
			end
			for _, k in ipairs({ "orbit", "rings" }) do
				ok(b[k] >= a[k], k .. " au rang " .. i)
			end
			ok(b.codeEvery < a.codeEvery and b.tokenEvery < a.tokenEvery, "cadence au rang " .. i)
		end
	end)

	T:test("Modèle importé : complet il est publié, incomplet il est refusé", function()
		local imported = Instance.new("Model")
		for _, spec in ipairs(Parts.pixie) do
			local p = Instance.new("MeshPart")
			p.Name = "pixie_" .. spec.part
			p.Parent = imported
		end
		local folder = PetModels.collect("pixie", imported)
		ok(folder, "complet")
		eq(#folder:GetChildren(), #Parts.pixie, "pièces")
		imported:FindFirstChild("pixie_glow"):Destroy()
		local missing, name = PetModels.collect("pixie", imported)
		no(missing, "incomplet")
		eq(name, "glow", "pièce absente")
	end)

	T:test("L'IA équipée est publiée sur le joueur ; sans achat, c'est Pixie", function()
		local attributes = {}
		local player = {
			SetAttribute = function(_, k, v)
				attributes[k] = v
			end,
		}
		local service = BloxHubService.new({ profiles = {}, core = {}, studios = {} })
		local profile = { devbux = 0, totalVisits = 0, purchases = {}, games = {}, model = "ModelZenith" }
		service._players[1], service._loaded[1] = player, profile
		service:_refreshAttributes(1)
		eq(attributes[AIPets.ATTRIBUTE], "ModelPixie", "Zénith pas acheté")
		profile.purchases.ModelZenith = true
		service:_refreshAttributes(1)
		eq(attributes[AIPets.ATTRIBUTE], "ModelZenith", "Zénith acheté et équipé")
	end)

	return T
end
