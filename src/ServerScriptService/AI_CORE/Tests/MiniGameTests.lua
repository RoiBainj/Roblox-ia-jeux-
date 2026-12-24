--!nonstrict
--[[
	MiniGameTests — d'une idée en quelques mots à un mini-jeu complet : genre reconnu, terrain
	construit, contrôles qualité réussis, et règles de chaque genre (vagues, survie, lave, argent).
]]

local TestHarness = require(script.Parent.TestHarness)
local TestEnv = require(script.Parent.TestEnv)
local AI = script.Parent.Parent
local AdventureRuntime = require(AI.Runtime.AdventureRuntime)
local Recipes = require(AI.Engines.Recipes)
local CollectionService = game:GetService("CollectionService")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Movers = require(Shared:WaitForChild("Movers"))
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

local function tagged(container, tag)
	local out = {}
	for _, inst in ipairs(container:GetDescendants()) do
		if CollectionService:HasTag(inst, tag) then
			table.insert(out, inst)
		end
	end
	return out
end

local function analyze(env, idea)
	return env.deps.PromptEngine:Analyze(idea, env.deps.MechanicRegistry:GetKeywordCatalog())
end

-- construit le jeu décrit par `idea` puis appelle fn(container, contrôleur, joueur, demande)
local function withGame(idea, fn)
	TestEnv.with(nil, function(env)
		local req, err = env.core:Generate(env.player(5001), idea, Constants.Modes.CompleteGame)
		assert(req, err and err.message)
		assert(
			req.state == "Completed",
			idea .. " → " .. req.state .. " : " .. table.concat(req.result and req.result.reviewReasons or {}, " ; ")
		)
		local root = env.parent:FindFirstChild(env.config.GeneratedContainerName)
		local container = root:FindFirstChild(req.id)
		local ctl = AdventureRuntime.GetController(container)
		local p = fakePlayer(1)
		ctl.initPlayer(p)
		fn(container, ctl, p, req)
	end)
end

return function()
	local h = TestHarness.new("MiniGameTests")

	h:test("M1. Quelques mots suffisent à reconnaître le genre", function()
		TestEnv.with(nil, function(env)
			for idea, expected in pairs({
				["zombies"] = "arena",
				["un jeu de survie"] = "survival",
				["tour"] = "tower",
				["labyrinthe hanté"] = "maze",
				["course de voitures"] = "race",
				["tycoon"] = "simulator",
				["chasse au trésor"] = "treasure",
				["obby"] = "obby",
				["une tour avec des zombies"] = "tower",
			}) do
				h.eq(analyze(env, idea).recipe, expected, idea)
			end
			h.eq(analyze(env, "un jeu de dauphins").recipe, nil, "pas de genre inventé par l'analyse")
			h.eq(Recipes.Fallback("dauphins"), Recipes.Fallback("dauphins"), "choix stable")
		end)
	end)

	h:test("M2. Chaque genre se construit et passe tous les contrôles qualité", function()
		for _, idea in ipairs({
			"obby",
			"tour",
			"tour avec lave qui monte",
			"zombies",
			"arène avec un boss",
			"survie",
			"labyrinthe hanté",
			"course",
			"simulateur",
			"chasse au trésor",
			"un jeu",
		}) do
			for _, setting in ipairs({ "", " facile et court", " difficile et long" }) do
				withGame(idea .. setting, function(container, _, p)
					h.ok(#container:GetDescendants() > 30, idea .. " : terrain trop vide")
					h.ok(type(p:GetAttribute(Attr.Objective)) == "string", "objectif affiché")
				end)
			end
		end
	end)

	h:test("M3. Les combinaisons de genres restent gagnables", function()
		for _, idea in ipairs({
			"obby avec des zombies",
			"course avec des monstres et 3 vies",
			"tour avec des ennemis et un chrono",
			"chasse au trésor avec un boss",
			"labyrinthe avec une épée et des pièces",
			"simulateur avec des zombies",
			"zombies avec une boutique",
			"survie avec un parcours",
			"labyrinthe avec un parcours",
		}) do
			withGame(idea, function() end)
		end
	end)

	h:test("M4. « sans … » retire, une mention plus récente remet", function()
		TestEnv.with(nil, function(env)
			local a = analyze(env, "labyrinthe. sans pièces")
			h.contains(a.constraints, "Exclude:Collectibles")
			local b = analyze(env, "labyrinthe. sans pièces. ajoute des pièces")
			h.no(table.find(b.constraints, "Exclude:Collectibles"), "remis")
		end)
		withGame("labyrinthe sans ennemis", function(container)
			h.eq(#tagged(container, "AIC_EnemySpawn"), 0, "points d'apparition")
		end)
	end)

	h:test("M5. Arène : les vagues se suivent, le boss vient après, puis victoire", function()
		withGame("arène avec 6 ennemis et 2 vagues et un boss", function(container, ctl, p)
			local enemies = ctl.mode.enemies
			h.eq(enemies.total, 7, "6 ennemis + boss")
			local origin = container:GetAttribute("AIC_Origin")
			local actors = { { player = p, position = origin + Vector3.new(0, 300, 0) } } -- hors d'atteinte
			local bossSeen, waves = false, 0
			for _ = 1, 4000 do
				enemies:step(0.1, actors)
				waves = math.max(waves, enemies.wave)
				for _, enemy in ipairs(table.clone(enemies.list)) do
					if enemy.boss then
						h.eq(enemies.killed, 6, "le boss arrive en dernier")
						bossSeen = true
					end
					enemies:attack(enemy.part.Position, Vector3.xAxis, 1e6)
				end
				if enemies.done then
					break
				end
			end
			h.eq(waves, 2, "vagues")
			h.ok(bossSeen, "boss apparu")
			h.ok(enemies.done, "toutes les vagues finies")
			h.eq(p:GetAttribute(Attr.Won), true, "victoire sans arrivée")
		end)
	end)

	h:test("M6. Un ennemi rejoint le joueur et le frappe avec un délai entre deux coups", function()
		withGame("arène", function(container, ctl, p)
			local enemies = ctl.mode.enemies
			local hits = 0
			enemies.hooks.hit = function(_, damage)
				h.ok(damage > 0 and damage < 60, "un coup ne tue pas à lui seul")
				hits += 1
			end
			local target = container:GetAttribute("AIC_Origin") + Vector3.new(0, 3.5, 0)
			for _ = 1, 300 do
				enemies:step(0.1, { { player = p, position = target } })
				if #enemies.list > 1 then -- un seul adversaire
					enemies.queue = 0
					for i = #enemies.list, 2, -1 do
						enemies.list[i].part:Destroy()
						table.remove(enemies.list, i)
					end
				end
			end
			h.ok(hits > 3, "le joueur est touché (" .. hits .. ")")
			h.ok(hits < 30, "délai entre les coups (" .. hits .. ")")
		end)
	end)

	h:test("M7. L'épée ne touche que devant soi et à portée", function()
		withGame("arène", function(_, ctl, p)
			local enemies = ctl.mode.enemies
			local part = Instance.new("Part")
			part.Position = Vector3.new(8, 0, 0)
			enemies.list = { { part = part, hp = 100, radius = 1.5, height = 2.5, push = Vector3.zero } }
			h.eq((enemies:attack(Vector3.zero, -Vector3.xAxis, 20)), 0, "dans le dos")
			h.eq((enemies:attack(Vector3.new(-20, 0, 0), Vector3.xAxis, 20)), 0, "trop loin")
			h.eq((enemies:attack(Vector3.zero, Vector3.xAxis, 20)), 1, "devant")
			h.eq(enemies.list[1].hp, 80)
			ctl.mode.attack(p, Vector3.zero, Vector3.xAxis)
			h.ok(enemies.list[1].hp < 80, "l'attaque du joueur fait des dégâts")
		end)
	end)

	h:test("M8. Survie : pas de victoire avant la fin, victoire après", function()
		withGame("survie de 20 secondes", function(container, ctl, p)
			h.eq(container:GetAttribute("AIC_SurviveSeconds"), 20)
			h.no(ctl.check(p), "trop tôt")
			h.ok(ctl.mode.missing(p):find("Temps restant", 1, true), "le joueur sait ce qu'il manque")
			container:SetAttribute("AIC_SurviveSeconds", 20)
			ctl.mode.state(p).since -= 21
			ctl.mode.step(0.1, { { player = p, position = Vector3.new(0, 500, 0) } })
			h.eq(p:GetAttribute(Attr.Won), true)
		end)
	end)

	h:test("M9. Lave : monte après un délai, tue en dessous, s'arrête sous l'arrivée", function()
		withGame("tour avec lave qui monte", function(container, ctl, p)
			local goal = tagged(container, Tags.Goal)[1]
			local origin = container:GetAttribute("AIC_Origin")
			local top = origin.Y + 0.5 + container:GetAttribute("AIC_LavaRise")
			h.ok(top < goal.Position.Y - 1, "l'arrivée reste au sec")
			local killed = 0
			local died = ctl.mode.api
			local original = died.kill
			died.kill = function()
				killed += 1
			end
			local actor = { { player = p, position = origin + Vector3.new(0, 4, 0) } }
			ctl.mode.step(0.1, actor)
			h.eq(killed, 0, "délai de départ")
			ctl.mode.state(p).lavaAt -= 60
			ctl.mode.step(0.1, actor)
			h.eq(killed, 1, "rattrapé")
			died.kill = original
		end)
	end)

	h:test("M10. Simulateur : pièces → argent → améliorations → monument → victoire", function()
		withGame("simulateur", function(container, ctl, p)
			local pads = tagged(container, "AIC_Pad")
			table.sort(pads, function(a, b)
				return a:GetAttribute("AIC_Price") < b:GetAttribute("AIC_Price")
			end)
			h.eq(ctl.mode.buy(p, pads[1]), false, "sans argent, rien ne s'achète")
			local coins = tagged(container, Tags.Collectible)
			for _, coin in ipairs(coins) do
				ctl.collect(p, coin)
			end
			h.eq(p:GetAttribute(Attr.Money), #coins)
			h.no(p:GetAttribute(Attr.Won), "ramasser ne suffit pas à gagner")
			h.eq(ctl.mode.buy(p, pads[1]), true)
			h.eq(ctl.mode.buy(p, pads[1]), false, "une seule fois")
			h.eq(p:GetAttribute(Attr.Money), #coins - pads[1]:GetAttribute("AIC_Price"))
			ctl.mode.state(p).money = 1e5
			for _, pad in ipairs(pads) do
				ctl.mode.buy(p, pad)
			end
			h.eq(p:GetAttribute(Attr.Won), true, "monument acheté")
		end)
	end)

	h:test("M11. Parcours et tour : tous les sauts sont faisables, les pièges jamais côte à côte", function()
		for _, idea in ipairs({ "obby", "obby difficile et long", "tour", "tour difficile et long" }) do
			withGame(idea, function(container)
				local platforms = tagged(container, Tags.Platform)
				table.sort(platforms, function(a, b)
					return a:GetAttribute("AIC_Index") < b:GetAttribute("AIC_Index")
				end)
				h.ok(#platforms >= 10, idea .. " : trop court")
				for i = 2, #platforms do
					local a, b = platforms[i - 1], platforms[i]
					local dx = math.abs(a.Position.X - b.Position.X) - (a.Size.X + b.Size.X) / 2
					local dz = math.abs(a.Position.Z - b.Position.Z) - (a.Size.Z + b.Size.Z) / 2
					local gap = Vector2.new(math.max(dx, 0), math.max(dz, 0)).Magnitude
					h.ok(gap <= 7, ("%s : écart %.1f avant %d"):format(idea, gap, i))
					h.ok(b.Position.Y - a.Position.Y <= 3, idea .. " : trop haut avant " .. i)
					h.no(a:GetAttribute("AIC_Mover") and b:GetAttribute("AIC_Mover"), "deux pièges de suite")
				end
			end)
		end
	end)

	h:test("M12. Obstacles mobiles : même position au même instant, contact calculé", function()
		local base = CFrame.new(10, 5, 0)
		h.eq(Movers.cframe("Slide", base, 2, 1, 0, 6), Movers.cframe("Slide", base, 2, 1, 0, 6))
		h.eq(Movers.blink(0, 0), "solid")
		h.eq(Movers.blink(3.5, 0), "gone")
		local size = Vector3.new(9, 0.8, 0.8)
		h.ok(Movers.touches(base, size, Vector3.new(12, 7, 0)), "sur la barre")
		h.no(Movers.touches(base, size, Vector3.new(12, 7, 5)), "à côté")
		h.no(Movers.touches(base, size, Vector3.new(12, 14, 0)), "au-dessus")
	end)

	h:test("M13. Décor : visuel seulement, hors du chemin", function()
		withGame("chasse au trésor", function(container)
			local count = 0
			for _, inst in ipairs(container:GetChildren()) do
				if inst.Name == "Scenery" then
					count += 1
					h.no(inst.CanCollide or inst.CanTouch or inst.CanQuery, "décor sans contact")
				end
			end
			h.ok(count > 20 and count < 200, "décor posé (" .. count .. ")")
		end)
	end)

	h:test("M15. Course : les portes se franchissent toutes, dans l'ordre", function()
		withGame("course", function(container, ctl, p)
			local gates = tagged(container, Tags.Checkpoint)
			table.sort(gates, function(a, b)
				return a:GetAttribute("AIC_Order") < b:GetAttribute("AIC_Order")
			end)
			h.ok(#gates >= 2, "portes")
			h.no(ctl.reachGoal(p), "pas de victoire sans les portes")
			h.no(ctl.reachCheckpoint(p, gates[#gates]), "porte sautée")
			for _, gate in ipairs(gates) do
				h.ok(ctl.reachCheckpoint(p, gate))
			end
			h.ok(ctl.reachGoal(p), "victoire")
		end)
	end)

	h:test("M14. Quitter ou relancer remet tout à zéro", function()
		withGame("simulateur", function(_, ctl, p)
			ctl.mode.state(p).money = 50
			ctl.reset(p)
			h.eq(p:GetAttribute(Attr.Money), 0, "nouvelle partie")
			ctl.removePlayer(p)
			h.eq(p:GetAttribute(Attr.Status), nil)
			h.eq(p:GetAttribute(Attr.Money), nil)
			h.eq(ctl.mode.state(p), nil)
		end)
	end)

	return h
end
