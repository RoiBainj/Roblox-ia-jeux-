--!nonstrict
--[[
	StandTests — stands utilisables : modèles IA (achat, équipement, effet sur les jeux créés),
	bonus du matériel, invites « Ouvrir » de la ville.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TestHarness = require(script.Parent.TestHarness)
local TestEnv = require(script.Parent.TestEnv)
local AI_CORE = script.Parent.Parent
local ShopService = require(AI_CORE.Economy.ShopService)
local EconomyNet = require(AI_CORE.Economy.EconomyNet)
local PlayerProfile = require(AI_CORE.Economy.PlayerProfile)
local ModelBoost = require(AI_CORE.Engines.ModelBoost)
local MarketBuilder = require(AI_CORE.World.City.MarketBuilder)
local Shared = ReplicatedStorage:WaitForChild("AI_CORE_Shared")
local Catalog = require(Shared:WaitForChild("CityCatalog"))
local Constants = require(Shared:WaitForChild("Constants"))
local Rules = require(Shared:WaitForChild("BloxHubRules"))

local PROMPT = "Un obby facile dans la jungle avec 6 pièces et 8 plateformes, il faut atteindre l'arrivée"

local function count(container, tag)
	local n = 0
	for _, d in ipairs(container:GetDescendants()) do
		if CollectionService:HasTag(d, tag) then
			n += 1
		end
	end
	return n
end

-- crée un jeu complet avec le profil donné ; renvoie la demande terminée
local function generate(env, userId, profile, prompt)
	env.core:SetProfileSource(function()
		return profile
	end)
	local p = env.player(userId)
	local first = env.core:Chat(p, prompt, nil, Constants.Modes.CompleteGame)
	local reply = first.action == "build" and first
		or env.core:Chat(p, "go", first.conversationId, Constants.Modes.CompleteGame)
	return env.core:StartRequest(reply.requestId, p)
end

return function()
	local T = TestHarness.new("StandTests")
	local eq, ok, no = T.eq, T.ok, T.no

	local function shopEnv(devbux, visits)
		local profile = { devbux = devbux, totalVisits = visits, purchases = {}, games = {} }
		local hub = {
			GetProfile = function()
				return profile
			end,
			Commit = function() end,
			PlotGame = function() end,
			Spend = function(_, _, amount)
				if profile.devbux < amount then
					return false, "Pas assez de DevBux."
				end
				profile.devbux -= amount
				return true
			end,
		}
		local shop = ShopService.new({
			bloxhub = hub,
			studios = {
				RoleOf = function()
					return 1, "owner"
				end,
				Crew = function()
					return { owner = 1, seats = {} }
				end,
			},
			clock = os.time,
			onHardware = function() end,
		})
		return shop, profile, { UserId = 1, SetAttribute = function() end }
	end

	T:test("Catalogue : modèles de plus en plus chers et riches, un seul gratuit", function()
		for i, m in ipairs(Catalog.Models) do
			eq(m.tier, i, "palier = position")
			local before = Catalog.Models[i - 1]
			if before then
				ok(m.price > before.price and m.level >= before.level, "prix et niveau de " .. m.name)
				ok(m.boost.rich > before.boost.rich, "richesse de " .. m.name)
				ok(m.boost.decor > before.boost.decor, "décor de " .. m.name)
			else
				eq(m.price, 0, "modèle de départ gratuit")
			end
		end
	end)

	T:test("Matériel : chaque article payant a un effet réel", function()
		for _, h in ipairs(Catalog.Hardware) do
			if h.price > 0 then
				ok((h.effects.visits or 0) > 0 or (h.effects.offlineHours or 0) > 0, "effet de " .. h.name)
			end
			if h.kind == "PC" then
				ok(
					math.abs(Rules.hardwareFactor(h.tier) - 1 - h.effects.visits) < 1e-9,
					"effet affiché = réel : " .. h.name
				)
			end
		end
		local visits, hours =
			Catalog.componentBonus({ ProMouse = true, GPUNova = true, ServerRack = true, PCUltimate = true })
		ok(math.abs(visits - 0.07) < 1e-9, "composants additionnés, PC à part")
		eq(hours, 4, "serveur : 4 h de plus")
	end)

	T:test("Matériel : un PC inférieur à celui du studio n'est pas vendu", function()
		local shop, profile, player = shopEnv(50000, 1e6)
		ok(shop:Buy(player, "PCProfessional"), "PC acheté")
		local before = profile.devbux
		no(shop:Buy(player, "PCAdvanced"), "PC inférieur refusé")
		eq(profile.devbux, before, "rien n'est débité")
		for _, it in ipairs(shop:Catalog(1).items) do
			if it.id == "PCAdvanced" then
				eq(it.surpassed, true, "signalé au menu")
			elseif it.id == "PCUltimate" or it.id == "GPUNova" then
				eq(it.surpassed, false, it.id .. " reste en vente")
			end
		end
		ok(shop:Buy(player, "PCUltimate"), "PC supérieur accepté")
	end)

	T:test("Acheter un modèle l'équipe ; on peut revenir à un modèle possédé", function()
		local shop, profile, p = shopEnv(1000, 0)
		eq(Catalog.modelOf(profile).id, "ModelPixie", "Pixie au départ")
		ok(shop:Buy(p, "ModelNova"), "achat")
		eq(profile.devbux, 700, "prix débité")
		eq(profile.model, "ModelNova", "équipé dès l'achat")
		eq(shop:Catalog(1).model, "ModelNova", "modèle envoyé au client")
		no(shop:Buy(p, "ModelNova"), "pas deux fois")
		ok(shop:Equip(p, "ModelPixie"), "retour à Pixie")
		eq(profile.model, "ModelPixie", "Pixie équipé")
		eq(profile.devbux, 700, "équiper est gratuit")
	end)

	T:test("Équiper un modèle non acheté ou inconnu est refusé", function()
		local shop, profile, p = shopEnv(1000, 0)
		no(shop:Equip(p, "ModelZenith"), "non acheté")
		no(shop:Equip(p, "Lava"), "pas un modèle")
		eq(profile.model, nil, "rien de changé")
		no(shop:Buy(p, "ModelAtlas"), "niveau 2 requis")
		eq(profile.devbux, 1000, "solde inchangé")
		-- profil falsifié ou ancien : un modèle non possédé ne compte pas
		eq(Catalog.modelOf({ model = "ModelZenith", purchases = {} }).id, "ModelPixie", "modèle non possédé ignoré")
		eq(Catalog.modelOf(nil).id, "ModelPixie", "sans profil")
	end)

	T:test("Le modèle équipé est gardé dans le profil sauvegardé", function()
		local profiles = PlayerProfile.new({ dataStoreService = TestEnv.fakeDataStoreService() })
		eq(profiles:_normalize({ model = "ModelNova", purchases = { ModelNova = true } }).model, "ModelNova", "gardé")
		eq(profiles:_normalize({ devbux = 5 }).model, nil, "ancien profil")
		eq(profiles:_normalize({ model = 12 }).model, nil, "valeur invalide")
	end)

	T:test("Enrichir : quantités demandées et jeux courts respectés, une seule fois", function()
		TestEnv.with(nil, function(env)
			local registry = env.deps.MechanicRegistry
			local zenith = Catalog.findModel("ModelZenith")
			local function plan()
				return { mechanics = { "Exploration", "Parkour", "Collectibles", "Progression" }, paramOverrides = {} }
			end
			local a = plan()
			ModelBoost.enrich(a, {}, zenith, registry)
			eq(a.paramOverrides.Parkour.platformCount, 25, "10 plateformes ×2,5")
			eq(a.paramOverrides.Collectibles.count, 25, "10 objets ×2,5")
			ok(table.find(a.mechanics, "Checkpoints") and table.find(a.mechanics, "Timer"), "mécaniques ajoutées")
			ModelBoost.enrich(a, {}, zenith, registry)
			eq(a.paramOverrides.Parkour.platformCount, 25, "reprise : pas enrichi deux fois")

			local b = plan()
			b.paramOverrides = { Collectibles = { count = 6 }, Parkour = { platformCount = 20 } }
			ModelBoost.enrich(b, { quantities = { Collectibles = 6 } }, zenith, registry)
			eq(b.paramOverrides.Collectibles.count, 6, "6 demandés = 6")
			eq(b.paramOverrides.Parkour.platformCount, 30, "borné au maximum de la mécanique")

			local c = plan()
			ModelBoost.enrich(c, { constraints = { "Length:Short" } }, zenith, registry)
			eq(next(c.paramOverrides), nil, "jeu court inchangé")
			eq(#c.mechanics, 4, "jeu court : pas de mécanique en plus")

			local d = plan()
			ModelBoost.enrich(d, {}, Catalog.Models[1], registry)
			eq(next(d.paramOverrides), nil, "Pixie n'ajoute rien")
		end)
	end)

	T:test("Pipeline : chaque modèle crée un jeu valide, le meilleur est bien plus riche", function()
		local parts, powers = {}, {}
		for i, model in ipairs(Catalog.Models) do
			TestEnv.with(nil, function(env)
				local profile = { model = model.id, purchases = { [model.id] = true }, games = {} }
				local req = generate(env, 4400 + i, profile, PROMPT)
				ok(req and req.result, "jeu créé avec " .. model.name)
				eq(req.result.aiModel, model.name, "modèle indiqué")
				ok(
					req.result.qualityScore >= 0.99,
					("qualité avec %s : %s"):format(model.name, tostring(req.result.qualityScore))
				)
				local data = env.deps.RequestManager:Get(req.id).data
				eq(data.structure.modelTier, i, "palier gardé avec le jeu")
				local container = data.buildResult.container
				eq(count(container, Constants.Tags.Collectible), 6, "6 pièces demandées")
				parts[i], powers[i] = #container:GetDescendants(), count(container, Constants.Tags.PowerUp)
				-- numéros uniques : sinon deux pouvoirs seraient ramassés d'un coup
				local seen = {}
				for _, d in ipairs(container:GetDescendants()) do
					if CollectionService:HasTag(d, Constants.Tags.PowerUp) then
						local index = d:GetAttribute("AIC_Index")
						no(seen[index], "numéro de pouvoir en double : " .. tostring(index))
						seen[index] = true
					end
				end
			end)
			if i > 1 then
				ok(parts[i] > parts[i - 1], ("%s : %d pièces contre %d"):format(model.name, parts[i], parts[i - 1]))
			end
		end
		ok(powers[5] > powers[1], "plus de pouvoirs avec Zénith")
	end)

	T:test("Zénith : chaque genre de mini-jeu reste valide et reçoit ses 4 surprises", function()
		for i, idea in ipairs({
			"obby",
			"tour",
			"tour avec lave qui monte",
			"zombies",
			"survie",
			"labyrinthe hanté",
			"course",
			"simulateur",
			"chasse au trésor",
			"obby avec des zombies",
			"labyrinthe facile",
		}) do
			TestEnv.with(nil, function(env)
				local profile = { model = "ModelZenith", purchases = { ModelZenith = true }, games = {} }
				local req = generate(env, 4500 + i, profile, idea)
				ok(req and req.state == "Completed", idea .. " : " .. tostring(req and req.state))
				local container = env.deps.RequestManager:Get(req.id).data.buildResult.container
				local n, seen = 0, {}
				for _, d in ipairs(container:GetDescendants()) do
					if CollectionService:HasTag(d, Constants.Tags.PowerUp) then
						local index = d:GetAttribute("AIC_Index")
						no(seen[index], idea .. " : numéro de pouvoir en double")
						seen[index] = true
						n += d:GetAttribute("AIC_Mechanic") == "ModelBoost" and 1 or 0
					end
				end
				eq(n, 4, idea .. " : surprises")
			end)
		end
	end)

	T:test("Décor : jamais solide, remplacé sans doublon, absent des anciens jeux", function()
		TestEnv.with(nil, function(env)
			local builder = env.deps.GameBuilder
			local structure =
				builder:CreateStructure({ mechanics = { "Exploration", "Parkour" }, title = "t" }, "stand-0001")
			structure.modelTier = 5
			local built = builder:Build(structure)
			local function decor()
				local n = 0
				for _, part in ipairs(built.container:GetChildren()) do
					if part:GetAttribute("AIC_Mechanic") == "ModelBoost" then
						n += 1
						no(part.CanCollide, part.Name .. " bloque le joueur")
					end
				end
				return n
			end
			local n = decor()
			ok(n > 40, "décor posé : " .. n)
			ok(builder:RebuildMechanics(structure, built, { "Parkour" }), "reconstruction")
			eq(decor(), n, "pas de doublon après réparation")
			structure.modelTier = nil
			local old = builder:Build(structure)
			for _, part in ipairs(old.container:GetChildren()) do
				ok(part:GetAttribute("AIC_Mechanic") ~= "ModelBoost", "ancien jeu inchangé")
			end
		end)
	end)

	T:test("Ville : les 5 stands et les 6 vendeurs ouvrent un menu connu", function()
		local folder = Instance.new("Folder")
		folder.Parent = workspace
		local built, err = pcall(function()
			local market = MarketBuilder.build(folder, 12)
			eq(#market.leaderboard, 5, "lignes du mur des studios")
			local outside, vendors, menus = 0, 0, {}
			for _, d in ipairs(folder:GetDescendants()) do
				if d:IsA("ProximityPrompt") and d:GetAttribute("AIC_Action") == "Stand" then
					local menu = d:GetAttribute("AIC_Menu")
					ok(Catalog.Stands[menu], "menu inconnu : " .. tostring(menu))
					menus[menu] = true
					if d.Parent.Name == "StandTable" then
						outside += 1
					elseif d.Parent.Parent.Name == "Vendor" then
						vendors += 1
					end
					local item = d:GetAttribute("AIC_Item")
					if item then
						local known = Catalog.findModel(item) or Catalog.findHardware(item)
						for _, t in ipairs(Catalog.Themes) do
							known = known or t.id == item
						end
						ok(known, "article inconnu : " .. tostring(item))
					end
				end
			end
			eq(outside, 5, "stands de l'esplanade")
			eq(vendors, 6, "vendeurs du Market")
			for id in pairs(Catalog.Stands) do
				ok(menus[id], "menu sans stand : " .. id)
			end
		end)
		folder:Destroy()
		if not built then
			error(err, 0)
		end
	end)

	T:test("Réseau : Equip passe par la boutique et refuse une demande mal formée", function()
		local shop, profile, p = shopEnv(1000, 0)
		local net = EconomyNet.new({ bloxhub = {}, shop = shop })
		ok(net:Handle(p, "Buy", { itemId = "ModelNova" }), "achat")
		ok(net:Handle(p, "Equip", { itemId = "ModelPixie" }), "équipement")
		eq(profile.model, "ModelPixie", "modèle changé")
		no(net:Handle(p, "Equip", { itemId = 12 }), "itemId non string")
		no(net:Handle(p, "Equip", nil), "sans données")
		no(net:Handle(p, "Equip", { itemId = "ModelZenith" }), "non acheté")
	end)

	return T
end
