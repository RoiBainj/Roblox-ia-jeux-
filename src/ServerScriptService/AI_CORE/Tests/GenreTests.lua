--!nonstrict
--[[
	GenreTests — grands genres de Roblox (Runtime/Modes) : reconnus en quelques mots, construits,
	et surtout gagnables — et perdables — d'après leurs règles, avec un joueur simulé.
]]

local CollectionService = game:GetService("CollectionService")
local TestHarness = require(script.Parent.TestHarness)
local TestEnv = require(script.Parent.TestEnv)
local AI = script.Parent.Parent
local AdventureRuntime = require(AI.Runtime.AdventureRuntime)
local Recipes = require(AI.Engines.Recipes)
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Movers = require(Shared:WaitForChild("Movers"))
local PetRules = require(Shared:WaitForChild("PetRules"))
local Attr, Tags = Constants.PlayerAttr, Constants.Tags

local IDEAS = {
	colors = "jeu des couleurs",
	falling = "sol qui s'effondre",
	glass = "pont de verre",
	redlight = "1, 2, 3 soleil",
	sweeper = "balai tournant",
	disasters = "catastrophes",
	defense = "défense de base",
	shooter = "jeu de tir",
	farm = "ma ferme",
	pets = "simulateur d'animaux",
	quiz = "quiz",
	delivery = "livraison de pizzas",
	stealth = "évasion de prison",
	football = "football",
	rooms = "hôtel hanté",
}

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

local function analyze(env, idea)
	return env.deps.PromptEngine:Analyze(idea, env.deps.MechanicRegistry:GetKeywordCatalog())
end

-- fn(partie) : partie = { container, ctl, mode, rules, player, at(position), step(secondes), kills }
local function play(idea, fn)
	TestEnv.with(nil, function(env)
		local req, err = env.core:Generate(env.player(5001), idea, Constants.Modes.CompleteGame)
		assert(req, err and err.message)
		assert(
			req.state == "Completed",
			idea .. " → " .. req.state .. " : " .. table.concat(req.result and req.result.reviewReasons or {}, " ; ")
		)
		local container = env.parent:FindFirstChild(env.config.GeneratedContainerName):FindFirstChild(req.id)
		local ctl = AdventureRuntime.GetController(container)
		local p = fakePlayer(1)
		ctl.initPlayer(p)
		local g = { container = container, ctl = ctl, mode = ctl.mode, player = p, kills = 0, damage = 0 }
		g.rules = ctl.mode.modules[1]
		g.origin = container:GetAttribute("AIC_Origin")
		ctl.mode.api.kill = function()
			g.kills += 1
		end
		ctl.mode.api.hurt = function(_, amount)
			g.damage += amount
		end
		local actor = { player = p, position = g.origin + Vector3.new(0, 200, 0) }
		function g.at(position)
			actor.position = position
		end
		function g.on(part) -- debout sur la pièce
			actor.position = part.Position + Vector3.new(0, part.Size.Y / 2 + 3, 0)
		end
		function g.step(seconds, each)
			for _ = 1, math.ceil(seconds * 10) do
				if each then
					each()
				end
				ctl.mode.step(0.1, p:GetAttribute(Attr.Won) and {} or { actor })
			end
		end
		function g.named(name)
			return container:FindFirstChild(name)
		end
		fn(g)
	end)
end

local function won(g)
	return g.player:GetAttribute(Attr.Won) == true
end

return function()
	local h = TestHarness.new("GenreTests")

	h:test("G1. Chaque genre se reconnaît en quelques mots, sans gêner les anciens", function()
		TestEnv.with(nil, function(env)
			for id, idea in pairs(IDEAS) do
				h.eq(analyze(env, idea).recipe, id, idea)
			end
			for idea, id in pairs({
				["tower defense"] = "defense",
				["défends la tour"] = "defense",
				["une tour"] = "tower",
				["red light green light"] = "redlight",
				["squid game"] = "redlight",
				["spleef"] = "falling",
				["adopt me"] = "pets",
				["grow a garden"] = "farm",
				["doors"] = "rooms",
				["jailbreak"] = "stealth",
				["labyrinthe hanté"] = "maze",
				["natural disaster survival"] = "survival",
				["survis aux météorites"] = "disasters",
				["fps contre des robots"] = "shooter",
				["obby avec des animaux"] = "obby",
				["change les couleurs du parcours"] = "obby",
				["course de voitures"] = "race",
				["une défense avec un parcours et des pets"] = "defense",
				["un quiz avec une course"] = "quiz",
				["un jeu d'aventure avec un parcours"] = "obby",
				["un jeu avec un labyrinthe"] = "maze",
				["un quiz avec des pièces. une course avec un labyrinthe"] = "race",
				["un quiz avec des pièces. fais plutôt un jeu avec un labyrinthe"] = "maze",
			}) do
				h.eq(analyze(env, idea).recipe, id, idea)
			end
			h.no(table.find(analyze(env, "feu rouge feu vert").constraints, "Theme:Lava"), "pas un décor volcan")
		end)
	end)

	h:test("G2. Chaque genre se construit dans tous les réglages et reste sur sa carte", function()
		for id, idea in pairs(IDEAS) do
			for _, setting in ipairs({ "", " facile et court", " difficile et long" }) do
				play(idea .. setting, function(g)
					h.ok(#g.container:GetChildren() > 25, idea .. " : terrain trop vide")
					h.no(won(g), idea .. " : gagné d'avance")
					local ground = g.named("Ground")
					for _, part in ipairs(g.container:GetChildren()) do
						if part:IsA("BasePart") and part:GetAttribute("AIC_Mechanic") ~= "Scenery" then
							local d = part.Position - ground.Position
							local limit = ground.Size.X / 2 + 1
							h.ok(
								math.abs(d.X) < limit and math.abs(d.Z) < limit,
								("%s%s : %s hors de la carte"):format(idea, setting, part.Name)
							)
						end
					end
				end)
			end
			h.ok(#Recipes.Get(id).themes > 0, id)
		end
	end)

	h:test("G3. Un ajout impossible est refusé et dit ; un ajout possible est gardé", function()
		TestEnv.with(nil, function(env)
			local reply = env.deps.ConversationManager:Message(77, "un quiz avec des zombies et 3 vies")
			local text = ""
			for _, turn in ipairs(reply.added) do
				text ..= tostring(turn.text) .. "\n"
			end
			h.ok(text:find("Je laisse de côté", 1, true), text)
			h.ok(text:find("3 vies", 1, true), text)
		end)
		for _, idea in ipairs({
			"quiz avec des zombies",
			"football avec un parcours et une boutique",
			"défense contre des zombies avec un chrono",
			"défense sans ennemis",
			"hôtel hanté avec des pièces",
			"simulateur avec des animaux",
			"jeu de tir contre des zombies avec 3 vies",
			"ferme avec des monstres",
			"catastrophes avec un boss",
			"jeu des couleurs, atteindre l'arrivée",
		}) do
			play(idea, function(g)
				h.no(idea:find("quiz") and g.mode.enemies, "pas de zombies dans un quiz")
			end)
		end
	end)

	h:test("G4. Couleurs : la bonne dalle sauve et fait gagner, le balcon ne compte pas", function()
		play("jeu des couleurs avec 3 manches", function(g)
			g.on(g.named("Balcony"))
			g.step(40)
			h.no(won(g), "rester au balcon ne gagne pas")
			local dropped = 0
			g.step(60, function()
				local phase, wanted, colorOf = g.rules.phase()
				for tile, color in pairs(colorOf) do
					if color == wanted and phase ~= "rest" then
						g.on(tile)
					elseif phase == "drop" and not tile.CanCollide then
						dropped += 1
					end
				end
			end)
			h.ok(dropped > 0, "les autres dalles tombent")
			h.ok(won(g), "trois manches réussies")
		end)
	end)

	h:test("G5. Sol qui s'effondre : la dalle touchée tombe puis revient", function()
		play("sol qui s'effondre", function(g)
			local tile = g.named("Tile_1")
			g.on(tile)
			g.step(2)
			h.ok(tile.CanCollide and tile.Transparency == 0, "répit à l'apparition")
			g.step(0.8)
			h.ok(tile.CanCollide, "le temps de repartir")
			g.step(1)
			h.no(tile.CanCollide, "tombée")
			h.ok(g.named("Tile_20").CanCollide, "les autres tiennent")
			g.at(g.origin + Vector3.new(0, 200, 0))
			g.step(14)
			h.ok(tile.CanCollide, "revenue")
			g.mode.state(g.player).since -= 400
			g.step(0.2)
			h.ok(won(g), "temps tenu")
		end)
	end)

	h:test("G6. Pont de verre : une vitre sur deux casse, les bonnes restent, l'arrivée gagne", function()
		play("pont de verre", function(g)
			for row = 1, g.container:GetAttribute("AIC_GlassRows") do
				local left, right = g.rules.isSafe(row * 2 - 1), g.rules.isSafe(row * 2)
				h.no(left == right, "exactement une bonne vitre par rangée")
				for index = row * 2 - 1, row * 2 do
					local pane = g.named("Pane_" .. index)
					h.no(pane:GetAttribute("AIC_Safe"), "la réponse n'est pas visible du client")
					g.on(pane)
					g.step(0.1)
					h.eq(pane.CanCollide, g.rules.isSafe(index), pane.Name)
				end
			end
			h.ok(g.ctl.reachGoal(g.player), "victoire")
		end)
	end)

	h:test("G7. 1, 2, 3 soleil : bouger au rouge élimine, s'arrêter non", function()
		play("1, 2, 3 soleil", function(g)
			local x = 0
			local function walk()
				x += 1.6
				g.at(g.origin + Vector3.new(x - 40, 3.5, 0))
			end
			g.rules.setPhase("green")
			g.step(2.5, walk)
			h.eq(g.kills, 0, "au vert, on avance")
			g.rules.setPhase("red")
			g.step(2.5)
			h.eq(g.kills, 0, "immobile au rouge")
			g.rules.setPhase("red")
			g.step(2, walk)
			h.ok(g.kills >= 1, "bouge au rouge")
		end)
	end)

	h:test("G8. Balai : les barres basses se sautent, l'immobile est touché, le répit protège", function()
		play("balai tournant", function(g)
			local disc = g.named("Disc")
			local bar = g.named("Bar_1")
			local top = disc.Position.Y + 1
			local cf = bar:GetAttribute("AIC_Base") * CFrame.new(14, 0, 0)
			local size = bar.Size
			h.ok(
				Movers.touches(bar:GetAttribute("AIC_Base"), size, Vector3.new(cf.X, top + 3, cf.Z)),
				"debout : touché"
			)
			h.no(
				Movers.touches(bar:GetAttribute("AIC_Base"), size, Vector3.new(cf.X, top + 7, cf.Z)),
				"en sautant : non"
			)
			local t = workspace:GetServerTimeNow()
			local at = (Movers.of(bar, t) * CFrame.new(14, 0, 0)).Position
			g.at(Vector3.new(at.X, top + 3, at.Z))
			g.step(0.1)
			h.eq(g.kills, 0, "répit à l'apparition")
			g.mode.state(g.player).safeUntil = 0
			at = (Movers.of(bar, workspace:GetServerTimeNow()) * CFrame.new(14, 0, 0)).Position
			g.at(Vector3.new(at.X, top + 3, at.Z))
			g.step(0.1)
			h.ok(g.kills >= 1, "loin du centre, la barre touche bien")
		end)
	end)

	h:test("G9. Catastrophes : la butte sauve de l'eau, le toit de la pluie ; ailleurs on est blessé", function()
		play("catastrophes", function(g)
			local ground = g.origin + Vector3.new(0, 3.5, 0)
			local summit, roof = g.named("Butte_1_4"), g.named("Shelter_1")
			local under = Vector3.new(roof.Position.X, ground.Y, roof.Position.Z)
			local function hurtBy(kind, place)
				g.damage = 0
				g.rules.force(kind)
				if typeof(place) == "Vector3" then
					g.at(place)
				else
					g.on(place)
				end
				g.step(2)
				return g.damage
			end
			h.ok(hurtBy("Flood", ground) > 0, "noyé au sol")
			h.eq(hurtBy("Flood", summit), 0, "au sec sur la butte")
			h.ok(hurtBy("Rain", ground) > 0, "pluie à découvert")
			h.eq(hurtBy("Rain", under), 0, "à l'abri")
			h.ok(hurtBy("Bolt", ground) > 0, "foudre sur place")
			h.eq(hurtBy("Bolt", under), 0, "foudre arrêtée par le toit")
			g.rules.stop()
			h.eq(#CollectionService:GetTagged("AIC_Strike"), 0, "rien ne traîne")
		end)
	end)

	h:test("G10. Défense : sans tourelle le cristal tombe, avec tourelles on gagne", function()
		play("défense de base", function(g)
			local lost = false
			g.step(240, function()
				lost = lost or g.rules.hp() < g.container:GetAttribute("AIC_BaseHP")
			end)
			h.ok(lost, "les ennemis abîment le cristal")
			h.no(won(g), "ne rien faire ne gagne pas")
		end)
		play("défense de base", function(g)
			local pads = {}
			for i = 1, 6 do
				pads[i] = g.named("Pad_" .. i)
			end
			h.ok(g.mode.buy(g.player, pads[1]), "la première tourelle est abordable dès le départ")
			g.step(900, function()
				for _, pad in ipairs(pads) do
					g.mode.buy(g.player, pad)
				end
			end)
			h.ok(won(g), "gagné avec les tourelles : " .. tostring(g.mode.missing(g.player)))
		end)
	end)

	h:test("G11. Tir : touche loin devant, pas derrière, et élimine", function()
		play("jeu de tir", function(g)
			local enemies = g.mode.enemies
			local part = Instance.new("Part")
			part.Position = Vector3.new(50, 0, 0)
			enemies.list = { { part = part, hp = 34, radius = 1.5, height = 2.5, push = Vector3.zero } }
			h.eq((g.mode.attack(g.player, Vector3.zero, -Vector3.xAxis)), 0, "derrière")
			h.eq((g.mode.attack(g.player, Vector3.zero, Vector3.new(1, 0, 1))), 0, "à côté")
			h.eq((g.mode.attack(g.player, Vector3.zero, Vector3.xAxis)), 1, "devant")
			h.eq((g.mode.attack(g.player, Vector3.new(40, 0, 0), Vector3.xAxis)), 1, "tout près")
			enemies.list[1].hp = 6
			local _, kills = g.mode.attack(g.player, Vector3.zero, Vector3.xAxis)
			h.eq(kills, 1, "éliminé")
		end)
	end)

	h:test("G12. Ferme : planter, attendre, récolter, acheter, gagner", function()
		play("ma ferme", function(g)
			local plot = g.named("Plot_1")
			g.on(plot)
			g.step(0.3)
			h.ok(g.player:GetAttribute(Attr.Plots):find("^1:"), "planté")
			h.eq(g.player:GetAttribute(Attr.Money), 0, "pas mûr")
			local clock = workspace:GetServerTimeNow()
			repeat -- la pousse suit l'heure du serveur
				task.wait(0.5)
				g.step(0.1)
			until g.player:GetAttribute(Attr.Money) > 0 or workspace:GetServerTimeNow() - clock > 12
			h.ok(g.player:GetAttribute(Attr.Money) > 0, "récolté")
			g.mode.state(g.player).money = 1e4
			for i = 1, 5 do
				g.mode.buy(g.player, g.named("Pad_" .. i))
			end
			h.ok(won(g), "serre achetée")
		end)
	end)

	h:test("G13. Animaux : chances à 100 %, œufs rachetables, pièces multipliées, équipe limitée", function()
		for egg, entries in ipairs(PetRules.Eggs) do
			local total = 0
			for _, entry in ipairs(entries) do
				total += entry[2]
				h.ok(PetRules.Pets[entry[1]], entry[1])
			end
			h.eq(total, 100, "œuf " .. egg)
			h.eq(PetRules.roll(egg, 1), entries[1][1])
			h.eq(PetRules.roll(egg, 100), entries[#entries][1])
		end
		play("simulateur d'animaux", function(g)
			local egg = g.named("Egg_1")
			h.no(g.mode.buy(g.player, egg), "sans pièces, pas d'œuf")
			g.mode.state(g.player).money = 1e4
			for _ = 1, 8 do
				h.ok(g.mode.buy(g.player, egg), "un œuf de plus")
			end
			local _, commas = g.player:GetAttribute(Attr.Pets):gsub(",", "")
			h.eq(commas + 1, g.container:GetAttribute("AIC_Pets"), "équipe pleine")
			local before = g.mode.state(g.player).money
			local coin
			for _, part in ipairs(g.container:GetChildren()) do
				if CollectionService:HasTag(part, Tags.Collectible) then
					coin = part
				end
			end
			g.ctl.collect(g.player, coin)
			h.ok(g.mode.state(g.player).money - before >= 6, "les animaux rapportent")
			-- rester sur le socle n'achète qu'une fois
			before = g.mode.state(g.player).money
			g.on(egg)
			g.step(1)
			h.eq(before - g.mode.state(g.player).money, egg:GetAttribute("AIC_Price"), "un achat par passage")
			g.ctl.removePlayer(g.player)
			h.eq(g.player:GetAttribute(Attr.Pets), nil)
		end)
	end)

	h:test("G14. Quiz : la bonne réponse compte, la mauvaise non, réponses équilibrées", function()
		play("quiz de 3 questions", function(g)
			local yes = 0
			for _, question in ipairs(g.rules.questions) do
				yes += question[2] and 1 or 0
			end
			h.eq(yes * 2, #g.rules.questions, "autant de vrai que de faux")
			local function answer(right)
				return function()
					local phase, question = g.rules.current()
					if phase == "ask" then
						g.on(g.named(question[2] == right and "Answer_1" or "Answer_2"))
					end
				end
			end
			g.step(60, answer(false))
			h.no(won(g), "que des erreurs")
			g.step(60, answer(true))
			h.ok(won(g), "trois bonnes réponses")
		end)
	end)

	h:test("G15. Livraison : dépôt, bonne maison, recommencer ; mourir perd le colis seulement", function()
		play("livraison de 3 pizzas", function(g)
			local depot = g.named("Depot")
			local job = g.rules.job(g.player)
			g.on(depot)
			g.step(0.1)
			h.ok(job.house, "colis pris")
			h.eq(g.player:GetAttribute(Attr.Target), g.named("DoorMat_" .. job.house).Position, "guide")
			g.on(g.named("DoorMat_" .. job.house % 8 + 1))
			g.step(0.1)
			h.eq(job.done, 0, "mauvaise maison")
			g.mode.died(g.player)
			h.eq(job.house, nil, "colis perdu")
			for _ = 1, 3 do
				g.on(depot)
				g.step(0.1)
				g.on(g.named("DoorMat_" .. job.house))
				g.step(0.1)
			end
			h.ok(won(g), "trois livraisons")
			h.eq(g.player:GetAttribute(Attr.Target), nil, "guide éteint")
		end)
	end)

	h:test("G16. Infiltration : vu devant, pas derrière ; clés et sortie", function()
		play("évasion de prison", function(g)
			local sight = g.named("Sight_1")
			local base = sight:GetAttribute("AIC_Base")
			local speed, amp = sight:GetAttribute("AIC_Speed"), sight:GetAttribute("AIC_Amp")
			local shift = sight:GetAttribute("AIC_Shift")
			local period = 2 * math.pi / speed
			for _, moment in ipairs({ 0.2, 0.7 }) do
				local a = Movers.cframe("Patrol", base, period * moment, speed, 0, amp, Vector3.zero)
				local b = Movers.cframe("Patrol", base, period * (moment + 0.01), speed, 0, amp, Vector3.zero)
				h.ok((b.Position - a.Position):Dot(a.LookVector) > 0, "le garde regarde où il marche")
				local vision = Movers.cframe("Patrol", base, period * moment, speed, 0, amp, shift)
				local feet = Vector3.new(0, 0.9, 0)
				h.ok(Movers.touches(vision, sight.Size, a * Vector3.new(0, 0, -10) + feet), "devant")
				h.no(Movers.touches(vision, sight.Size, a * Vector3.new(0, 0, 6) + feet), "derrière")
				h.no(Movers.touches(vision, sight.Size, a * Vector3.new(7.5, 0, -10) + feet), "le long du mur")
			end
			h.no(g.ctl.reachGoal(g.player), "sans les clés, pas de sortie")
			for _, part in ipairs(g.container:GetChildren()) do
				if CollectionService:HasTag(part, Tags.Collectible) then
					g.ctl.collect(g.player, part)
				end
			end
			h.ok(g.ctl.reachGoal(g.player), "sorti")
		end)
	end)

	h:test("G17. Football : le ballon frappé part devant, trois buts font gagner", function()
		play("football", function(g)
			local ball = g.named("Ball")
			g.at(ball.Position - Vector3.new(3, -1, 0))
			g.step(0.1)
			h.ok(ball.AssemblyLinearVelocity.X > 20, "frappé vers le but")
			for n = 1, 3 do
				h.no(won(g), "but " .. n)
				g.at(g.origin + Vector3.new(-30, 3.5, 0))
				ball.CFrame = CFrame.new(g.origin + Vector3.new(54, 3, 0))
				g.step(2.5)
			end
			h.ok(won(g), "trois buts")
			h.ok(#g.mode.api.players() == 1)
		end)
	end)

	h:test("G18. Chambres : la clé ouvre, l'armoire protège, le couloir tue", function()
		play("hôtel hanté", function(g)
			h.no(g.ctl.reachGoal(g.player), "portes fermées")
			local closet = g.named("Closet_2")
			g.step(4)
			g.on(closet)
			g.rules.rush()
			g.step(5)
			h.eq(g.kills, 0, "caché")
			g.at(g.origin + Vector3.new(0, 3.5, 0))
			g.rules.rush()
			g.step(5)
			h.eq(g.kills, 1, "attrapé une seule fois")
			for i = 1, g.container:GetAttribute("AIC_Rooms") do
				h.ok(g.named("Door_" .. i).CanCollide, "porte " .. i .. " fermée")
				g.at(g.named("Key_" .. i).Position + Vector3.new(0, 1, 0))
				g.step(0.1)
				h.no(g.named("Door_" .. i).CanCollide, "porte " .. i .. " ouverte")
			end
			h.ok(g.ctl.reachGoal(g.player), "sorti")
		end)
	end)

	h:test("G19. Quitter ou relancer efface tout ce que le genre a posé", function()
		for _, id in ipairs({ "quiz", "delivery", "farm", "pets", "colors", "rooms" }) do
			play(IDEAS[id], function(g)
				g.step(3)
				g.ctl.reset(g.player)
				h.no(won(g))
				g.ctl.removePlayer(g.player)
				for _, name in ipairs({ "Banner", "Target", "Plots", "Pets", "Status" }) do
					h.eq(g.player:GetAttribute(Attr[name]), nil, id .. " : " .. name)
				end
				g.mode.step(0.1, {})
			end)
		end
	end)

	return h
end
