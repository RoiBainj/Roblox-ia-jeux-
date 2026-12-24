--!nonstrict
--[[
	InteriorTests — intérieur des studios : règles du matériel, plan, thèmes, équipe, habillage.
]]

local TestHarness = require(script.Parent.TestHarness)
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local StudioGear = require(Shared:WaitForChild("StudioGear"))
local InteriorLayout = require(Shared:WaitForChild("InteriorLayout"))
local InteriorThemes = require(Shared:WaitForChild("InteriorThemes"))
local Catalog = require(Shared:WaitForChild("CityCatalog"))
local Layout = require(Shared:WaitForChild("CityLayout"))
local Rules = require(Shared:WaitForChild("BloxHubRules"))
local Config = require(Shared:WaitForChild("Config"))
local TestEnv = require(script.Parent.TestEnv)
local Core = script.Parent.Parent
local HubManager = require(Core.World.HubManager)
local StudioService = require(Core.World.City.StudioService)
local ShopService = require(Core.Economy.ShopService)
local BloxHubService = require(Core.Economy.BloxHubService)
local PlayerProfile = require(Core.Economy.PlayerProfile)
local EconomyNet = require(Core.Economy.EconomyNet)
local GearViewer = require(Core.World.City.GearViewer)
local GearModels = require(Shared:WaitForChild("GearModels"))
local InteriorDresser = require(Shared:WaitForChild("InteriorDresser"))
local ShopUI = require(Shared:WaitForChild("ShopUI"))

-- 1 = directeur du studio 2, 5 = son membre au bureau 3, 9 = sans studio
local function viewer()
	local env = { now = 100, log = {} }
	env.view = GearViewer.new({
		count = 12,
		clock = function()
			return env.now
		end,
		stand = function()
			table.insert(env.log, "stand")
		end,
		studios = {
			RoleOf = function(_, id)
				return (id == 1 or id == 5) and 2 or nil
			end,
			Crew = function()
				return { owner = 1, seats = { [1] = { userId = 1 }, [3] = { userId = 5 } } }
			end,
		},
	})
	env.player = function(id, attrs)
		attrs = attrs or {}
		local hum = { Health = 100 }
		return {
			UserId = id,
			hum = hum,
			attrs = attrs,
			RequestStreamAroundAsync = function() end,
			Character = {
				FindFirstChild = function()
					return { Position = Vector3.zero }
				end,
				FindFirstChildOfClass = function()
					return hum
				end,
				PivotTo = function(_, cf)
					table.insert(env.log, "move")
					env.at = cf
				end,
			},
			SetAttribute = function(_, k, v)
				attrs[k] = v
			end,
			GetAttribute = function(_, k)
				return attrs[k]
			end,
		}
	end
	return env
end

-- vrais services sur un hub sans décor (build = true : avec un studio construit)
local function team(build)
	local config = table.clone(Config)
	config.HubBaseCount = build and 1 or 2
	local env = { online = {}, states = {}, drafts = {}, plot = {} }
	env.city = HubManager.new({ config = config })
	env.studios = StudioService.new({
		hub = env.city,
		notify = function() end,
		findPlayer = function(id)
			return env.online[id]
		end,
	})
	env.hub = BloxHubService.new({
		profiles = PlayerProfile.new({ dataStoreService = TestEnv.fakeDataStoreService(), wait = function() end }),
		core = {
			GetLastDraft = function(_, id)
				return env.drafts[id]
			end,
			GetPlotProjectId = function(_, id)
				return env.plot[id]
			end,
		},
		studios = env.studios,
		filter = function(text)
			return text
		end,
		spawn = function(fn)
			fn()
		end,
	})
	env.shop = ShopService.new({
		bloxhub = env.hub,
		studios = env.studios,
		onHardware = function(index, tier, state)
			env.states[index] = state
			if build then
				env.city:ApplyStudioState(index, tier, state)
			end
		end,
	})
	env.studios.changed = function()
		env.shop:Sync()
	end
	env.player = function(id)
		local attrs = {}
		local p = {
			UserId = id,
			DisplayName = "Joueur" .. id,
			SetAttribute = function(_, k, v)
				attrs[k] = v
			end,
			GetAttribute = function(_, k)
				return attrs[k]
			end,
		}
		env.online[id] = p
		return p
	end
	env.join = function(id, purchases)
		local p = env.player(id)
		env.hub:OnJoin(p)
		local profile = env.hub:GetProfile(id)
		profile.devbux, profile.totalVisits = 10 ^ 7, 50000
		for _, item in ipairs(purchases or {}) do
			profile.purchases[item] = true
		end
		return p, profile
	end
	env.hire = function(owner, member)
		assert(env.studios:Invite(owner, member.UserId))
		assert(env.studios:RespondInvite(member, true))
	end
	env.gears = function(index)
		local list = {}
		for i = 1, 7 do
			list[i] = env.states[index].desks[i].gear
		end
		return table.concat(list, " ")
	end
	return env
end

-- emprise au sol d'un bureau et de son fauteuil : { x0, x1, z0, z1 }
local function footprint(cf)
	local a, b = cf * Vector3.new(-3.5, 0, -4.5), cf * Vector3.new(3.5, 0, 1.6)
	return { math.min(a.X, b.X), math.max(a.X, b.X), math.min(a.Z, b.Z), math.max(a.Z, b.Z) }
end

local function gap(a, b)
	local dx = math.max(0, a[1] - b[2], b[1] - a[2])
	local dz = math.max(0, a[3] - b[4], b[3] - a[4])
	return math.sqrt(dx * dx + dz * dz)
end

return function()
	local T = TestHarness.new("InteriorTests")
	local eq, ok, no = T.eq, T.ok, T.no

	T:test("I1. codage aller-retour, valeurs abîmées ignorées", function()
		local g = StudioGear.of({ PCProfessional = true, PCAdvanced = true, GPUNova = true, Lava = true })
		eq(StudioGear.encode(g), "3|GPUNova")
		eq(StudioGear.encode(StudioGear.decode("3|GPUNova")), "3|GPUNova")
		for _, bad in ipairs({ "", "x|y", "0|", 12, true }) do
			eq(StudioGear.encode(StudioGear.decode(bad)), "1|", "valeur abîmée")
		end
		eq(StudioGear.encode(StudioGear.decode("9|Truc,ProMouse")), "5|ProMouse")
		eq(StudioGear.encode(StudioGear.decode(nil)), "1|")
		eq(StudioGear.encode(StudioGear.of(nil)), "1|")
	end)

	T:test("I2. hologrammes : seulement le PC suivant, rien quand tout est acheté", function()
		local ghosts = StudioGear.ghosts(StudioGear.starter())
		eq(#ghosts, 8)
		ok(table.find(ghosts, "PCAdvanced"), "PC suivant")
		no(table.find(ghosts, "PCUltimate"), "pas les PC d'après")
		local all = {}
		for _, h in ipairs(Catalog.Hardware) do
			all[h.id] = true
		end
		eq(#StudioGear.ghosts(StudioGear.of(all)), 0, "tout possédé")
	end)

	T:test("I3. chaque matériel du catalogue a une place", function()
		local known = {}
		for _, id in ipairs(StudioGear.ITEMS) do
			known[id] = true
		end
		for tier = 1, 5 do
			known[StudioGear.pcId(tier)] = true
		end
		for _, h in ipairs(Catalog.Hardware) do
			ok(known[h.id], h.id .. " sans place")
			known[h.id] = nil
		end
		eq(next(known), nil, "article inconnu du catalogue")
	end)

	T:test("I4. 7 bureaux dans la salle, chemins de 5 studs", function()
		eq(#InteriorLayout.DESKS, 7)
		local fixed = {
			escalier = { -31, -24, -9, 10 },
			porte = { -5, 5, -10, -5 },
			serveur = { -31, -18, 12, 33 },
		}
		local heart = InteriorLayout.HEART.Position
		for i, cf in ipairs(InteriorLayout.DESKS) do
			local f = footprint(cf)
			ok(f[1] > -31 and f[2] < 31 and f[3] > -10 and f[4] < 33, "bureau dans la salle " .. i)
			for name, box in pairs(fixed) do
				ok(gap(f, box) >= 5, ("bureau %d trop près : %s"):format(i, name))
			end
			local point = { heart.X, heart.X, heart.Z, heart.Z }
			ok(gap(f, point) - InteriorLayout.HEART_RADIUS >= 5, "bureau trop près du cœur " .. i)
			for j = 1, i - 1 do
				ok(gap(f, footprint(InteriorLayout.DESKS[j])) >= 5, ("bureaux %d et %d trop proches"):format(j, i))
			end
		end
	end)

	T:test("I5. 12 thèmes complets et tous différents", function()
		eq(#InteriorThemes, 12)
		local seen = {}
		for i, theme in ipairs(InteriorThemes) do
			eq(theme.name, Layout.STUDIO_NAMES[i], "ordre des studios")
			for _, key in ipairs({ theme.core, theme.floor.pattern, theme.wall.pattern, theme.ceiling.kind }) do
				no(seen[key], "répété : " .. key)
				seen[key] = true
			end
		end
	end)

	T:test("I6. points de vue dans la salle et hors des meubles", function()
		for desk = 1, 7 do
			for _, h in ipairs(Catalog.Hardware) do
				local p = InteriorLayout.view(desk, h.id).Position
				local label = ("bureau %d, %s"):format(desk, h.id)
				ok(math.abs(p.X) < 29.5 and p.Z > -8 and p.Z < 31.5, "hors de la salle : " .. label)
				for _, cf in ipairs(InteriorLayout.DESKS) do
					-- meuble et fauteuil réels, plus la largeur d'un personnage
					local l = cf:PointToObjectSpace(p)
					local inDesk = math.abs(l.X) < 4.5 and l.Z > -2.6 and l.Z < 2.6
					local inChair = math.abs(l.X) < 2.5 and l.Z > -5.5 and l.Z < -0.5
					no(inDesk or inChair, "dans un meuble : " .. label)
				end
			end
		end
	end)

	T:test("G1. un membre achète : son bureau change, ni niveau ni bonus du studio", function()
		local e = team()
		local boss, member = e.join(1), nil
		local profile
		member, profile = e.join(2)
		e.studios:Claim(boss, 1)
		e.hire(boss, member)
		ok(e.shop:Buy(member, "PCAdvanced"), "achat du membre")
		ok(e.shop:Buy(member, "ProMouse"), "composant du membre")
		ok(profile.devbux < 10 ^ 7, "débité")
		eq(e.shop:PCTierOf(1), 1, "niveau du studio")
		eq(e.shop:BonusOf(1), 0, "bonus du studio")
		eq(e.states[1].room, "1|", "salle")
		eq(e.gears(1), "1| 2|ProMouse 1| 1| 1| 1| 1|")
		eq(e.states[1].desks[2].userId, 2)
		eq(e.states[1].desks[2].name, "Joueur2")
	end)

	T:test("G2. le directeur achète : salle, bureau 1, niveau et bonus", function()
		local e = team()
		local boss = e.join(1)
		e.studios:Claim(boss, 1)
		ok(e.shop:Buy(boss, "PCAdvanced"), "PC")
		ok(e.shop:Buy(boss, "GPUNova"), "carte")
		eq(e.states[1].room, "2|GPUNova")
		eq(e.states[1].desks[1].gear, "2|GPUNova")
		eq(e.states[1].desks[1].userId, 1)
		eq(e.shop:PCTierOf(1), 2)
		ok(e.shop:BonusOf(1) > 0, "bonus")
	end)

	T:test("G3. le directeur part, un autre fonde : rien ne reste", function()
		local e = team()
		local boss, member, other = e.join(1, { "PCUltimate", "GPUNova" }), e.join(2, { "PCAdvanced" }), e.join(3)
		e.studios:Claim(boss, 1)
		e.hire(boss, member)
		eq(e.shop:PCTierOf(1), 4, "avant le départ")
		e.studios:Leave(boss)
		e.studios:Claim(other, 1)
		eq(e.shop:PCTierOf(1), 1)
		eq(e.shop:BonusOf(1), 0)
		eq(e.gears(1), "1| 1| 1| 1| 1| 1| 1|")
		eq(e.states[1].desks[2].userId, 0, "bureau du membre libéré")
	end)

	T:test("G4. fonder un studio après la connexion applique le matériel déjà acheté", function()
		local e = team()
		local boss = e.join(1, { "PCProfessional", "ServerRack" })
		e.studios:Claim(boss, 2)
		eq(e.shop:PCTierOf(2), 3)
		eq(e.states[2].room, "3|ServerRack")
		eq(e.shop:PCTierOf(1), 1, "l'autre studio ne change pas")
	end)

	T:test("G5. places stables : le second garde la sienne, le nouveau prend la place libre", function()
		local e = team()
		local boss, a, b, c = e.join(1), e.join(2), e.join(3), e.join(4)
		e.studios:Claim(boss, 1)
		e.hire(boss, a)
		e.hire(boss, b)
		e.studios:Leave(a)
		eq(e.states[1].desks[2].userId, 0, "place libérée")
		eq(e.states[1].desks[3].userId, 3, "le second ne bouge pas")
		e.hire(boss, c)
		eq(e.states[1].desks[2].userId, 4, "place reprise")
		e.hire(boss, a)
		eq(e.states[1].desks[4].userId, 2, "le premier revient à la place libre suivante")
		eq(e.studios:Crew(1).owner, 1)
		eq(e.studios:Crew(2).owner, nil)
	end)

	T:test("G6. profil absent à l'adhésion : départ, puis le bon matériel", function()
		local e = team()
		local boss, late = e.join(1), e.player(2)
		e.studios:Claim(boss, 1)
		e.hire(boss, late)
		eq(e.states[1].desks[2].gear, "1|")
		eq(e.states[1].desks[2].userId, 2)
		e.join(2, { "PCAdvanced" })
		e.shop:ApplyHardware(2)
		eq(e.states[1].desks[2].gear, "2|")
	end)

	T:test("G7. sans studio : refus clair, solde inchangé", function()
		local e = team()
		local alone, profile = e.join(1)
		local bought, why = e.shop:Buy(alone, "PCAdvanced")
		eq(bought, false)
		eq(why, "Rejoins ou fonde un studio pour acheter du matériel.")
		eq(profile.devbux, 10 ^ 7)
	end)

	T:test("G8. jeu du terrain : rien, brouillon sans visites, publié avec ses visites", function()
		local e = team()
		local boss, profile = e.join(1)
		e.studios:Claim(boss, 1)
		eq(e.hub:PlotGame(1), nil)
		eq(e.states[1].game, nil)
		e.drafts[1] = { projectId = "p", title = "Brouillon", theme = "Lava", build = "b", finished = true }
		e.plot[1] = "p"
		local game = e.hub:PlotGame(1)
		eq(game.name, "Brouillon")
		eq(game.theme, "Lava")
		eq(game.visits, nil, "aucun faux chiffre")
		ok(e.hub:Publish(boss, { name = "Volcan fou", icon = Rules.ICONS[1] }))
		profile.games[1].stats.visits = 42
		game = e.hub:PlotGame(1)
		eq(game.name, "Volcan fou")
		eq(game.visits, 42)
	end)

	T:test("G9. trophées du directeur sur le studio, effacés à son départ", function()
		local e = team(true)
		local folder = e.city:Build()
		local done, err = pcall(function()
			local base = folder.Base_1
			local boss, profile = e.join(1, { "PCAdvanced", "GPUNova" })
			local member = e.join(2, { "PCProfessional" })
			e.drafts[1] = { projectId = "p", title = "Jeu", theme = "Lava", build = "b", finished = true }
			e.plot[1] = "p"
			ok(e.hub:Publish(boss, { name = "Volcan fou", icon = Rules.ICONS[1] }))
			e.studios:Claim(boss, 1)
			e.hire(boss, member)
			local level = Rules.levelFor(profile.totalVisits)
			eq(base:GetAttribute("AIC_StudioPublished"), 1)
			eq(base:GetAttribute("AIC_StudioVisits"), 50000)
			eq(base:GetAttribute("AIC_StudioLevel"), level)
			eq(base:GetAttribute("AIC_GameName"), "Volcan fou")
			eq(base:GetAttribute("AIC_GameTheme"), "Lava")
			eq(base:GetAttribute("AIC_GameVisits"), 0)
			eq(base:GetAttribute("AIC_PCTier"), 2)
			eq(base:GetAttribute("AIC_RoomGear"), "2|GPUNova")
			local desks = {}
			for _, d in ipairs(base:GetChildren()) do
				local i = d:GetAttribute("AIC_DeskIndex")
				if i then
					no(desks[i], "bureau en double " .. i)
					desks[i] = d
				end
			end
			eq(#desks, 7, "7 bureaux numérotés")
			eq(desks[1].Name, "Desk")
			eq(desks[2]:GetAttribute("AIC_Gear"), "3|")
			eq(desks[2]:GetAttribute("AIC_DeskUser"), 2)
			eq(desks[2]:GetAttribute("AIC_DeskName"), "Joueur2")
			local lines = base.StatsPanel.Board.Frame
			ok(lines.Line3.Text:find(tostring(level), 1, true), "niveau affiché")
			ok(lines.Line5.Text:find("1", 1, true), "jeux publiés affichés")
			e.studios:Leave(boss)
			for _, k in ipairs({ "StudioPublished", "StudioVisits", "StudioLevel", "GameName", "GameVisits" }) do
				eq(base:GetAttribute("AIC_" .. k), nil, k)
			end
			eq(base:GetAttribute("AIC_PCTier"), 1)
			eq(desks[2]:GetAttribute("AIC_DeskUser"), 0)
			eq(desks[2]:GetAttribute("AIC_DeskName"), "")
			ok(lines.Line5.Text:find("0", 1, true), "compteur remis à zéro")
		end)
		e.city:Destroy()
		folder:Destroy()
		if not done then
			error(err, 0)
		end
	end)

	T:test("V1. voir au studio, directeur : bureau 1 ou salle serveur", function()
		local e = viewer()
		local base = Layout.studioCFrame(2, 12)
		for _, id in ipairs({ "Monitor4K", "PCUltimate", "LiquidCooling", "CPUQuantum", "ServerRack" }) do
			e.now += 10
			ok(e.view:View(e.player(1), id), id)
			local wanted = base * InteriorLayout.view(1, id)
			ok((e.at.Position - wanted.Position).Magnitude < 0.01, "place de " .. id)
			ok(e.at.LookVector:Dot(wanted.LookVector) > 0.999, "regard vers " .. id)
		end
	end)

	T:test("V2. voir au studio, membre : toujours devant son bureau", function()
		local e = viewer()
		local p = e.player(5)
		ok(e.view:View(p, "ServerRack"))
		local wanted = Layout.studioCFrame(2, 12) * InteriorLayout.view(3, "ServerRack")
		ok((e.at.Position - wanted.Position).Magnitude < 0.01, "bureau 3")
		ok(p.attrs.AIC_ViewGear:find("^ServerRack|"), "objet signalé au client")
	end)

	T:test("V3. voir au studio : refus sans déplacement", function()
		local e = viewer()
		no(e.view:View(e.player(1), "Truc"), "article inconnu")
		no(e.view:View(e.player(1), "Lava"), "un décor n'est pas du matériel")
		no(e.view:View(e.player(9), "ProMouse"), "sans studio")
		no(e.view:View(e.player(1, { AIC_Objective = "Atteins la fin" }), "ProMouse"), "en jeu")
		local dead = e.player(1)
		dead.hum.Health = 0
		no(e.view:View(dead, "ProMouse"), "mort")
		local gone = e.player(1)
		gone.Character = nil
		no(e.view:View(gone, "ProMouse"), "sans personnage")
		eq(#e.log, 0, "aucun déplacement")
		ok(e.view:View(e.player(1), "ProMouse"), "un refus ne bloque pas la suite")
		e.now += 1
		no(e.view:View(e.player(1), "ProMouse"), "trop rapide")
		e.now += 1
		ok(e.view:View(e.player(1), "ProMouse"), "après 1,5 s")
	end)

	T:test("V4. assis au PC : levé une fois, avant le déplacement", function()
		local e = viewer()
		ok(e.view:View(e.player(1, { AIC_AtPC = 2 }), "ProMouse"))
		eq(table.concat(e.log, ","), "stand,move")
	end)

	T:test("V5. EconomyNet : ViewGear valide l'article demandé", function()
		local seen = {}
		local net = EconomyNet.new({
			bloxhub = {},
			viewer = {
				View = function(_, _, id)
					table.insert(seen, id)
					return true
				end,
			},
		})
		local p = { UserId = 1 }
		eq((net:Handle(p, "ViewGear", nil)), false, "absent")
		eq((net:Handle(p, "ViewGear", { itemId = 12 })), false, "pas un texte")
		eq((net:Handle(p, "ViewGear", { itemId = string.rep("x", 65) })), false, "trop long")
		eq(#seen, 0)
		eq((net:Handle(p, "ViewGear", { itemId = "ProMouse" })), true)
		eq(seen[1], "ProMouse")
	end)

	-- ---------------------------------------------------------------- habillage (en blocs, sans gabarits)

	local RED = Color3.fromRGB(255, 90, 90)

	local function parts(root)
		local list = {}
		for _, d in ipairs(root:GetDescendants()) do
			if d:IsA("BasePart") then
				table.insert(list, d)
			end
		end
		return list
	end

	local function stage(themeIndex, fn)
		local root = Instance.new("Folder")
		local base = Instance.new("Model")
		local plain = Instance.new("Part")
		plain:SetAttribute("AIC_Plain", true)
		plain.Parent = base
		base.Parent = root
		local h = InteriorDresser.mount(base, themeIndex, nil, { calm = true, parent = root })
		local good, err = pcall(fn, h, root, base, plain)
		h:Destroy()
		root:Destroy()
		if not good then
			error(err, 0)
		end
	end

	T:test("D1. chaque article et chaque PC donnent un modèle ancré, sans collision", function()
		for _, h in ipairs(Catalog.Hardware) do
			local model = GearModels.build(h.id, RED, nil)
			local list = parts(model)
			ok(#list > 0, h.id .. " vide")
			eq(model.Name, h.id)
			for _, p in ipairs(list) do
				ok(p.Anchored and not p.CanCollide and not p.CanTouch, h.id)
			end
			model:Destroy()
		end
	end)

	T:test("D2. un meilleur PC élargit le mur d'écrans ; chaque article acheté apparaît sur le poste", function()
		local function width(text)
			local desk = GearModels.desk(StudioGear.decode(text), RED, nil)
			local _, size = desk.Screens:GetBoundingBox()
			desk:Destroy()
			return size.X
		end
		ok(width("1|") < width("5|"), "largeur")
		for _, id in ipairs(StudioGear.ITEMS) do
			local without = GearModels.desk(StudioGear.decode("2|"), RED, nil)
			local with = GearModels.desk(StudioGear.decode("2|" .. id), RED, nil)
			eq(without:FindFirstChild(id), nil, id .. " avant achat")
			ok(with:FindFirstChild(id), id .. " après achat")
			without:Destroy()
			with:Destroy()
		end
	end)

	T:test("D3. démonter rend le studio intact ; deux montages de suite n'en laissent qu'un", function()
		stage(1, function(h, root, base, plain)
			eq(plain.LocalTransparencyModifier, 1, "mobilier simple caché")
			local late = Instance.new("Part")
			late:SetAttribute("AIC_Plain", true)
			late.Parent = base
			task.wait()
			eq(late.LocalTransparencyModifier, 1, "pièce arrivée plus tard")
			local again = InteriorDresser.mount(base, 1, nil, { calm = true, parent = root })
			eq(#root:GetChildren(), 2, "base + un seul habillage")
			h:Destroy() -- l'ancien ne casse pas le nouveau
			eq(plain.LocalTransparencyModifier, 1, "toujours caché")
			again:Destroy()
			eq(#root:GetChildren(), 1, "plus rien")
			eq(plain.LocalTransparencyModifier, 0, "mobilier rendu")
		end)
	end)

	T:test("D4. les 12 thèmes se montent, avec 6 lumières au plus et aucune ombre", function()
		for i = 1, 12 do
			stage(i, function(h, root)
				h:SetRoom(StudioGear.decode("5|" .. table.concat(StudioGear.ITEMS, ",")))
				h:SetHeart(nil)
				h:Step(0.1)
				local lights = 0
				for _, d in ipairs(root:GetDescendants()) do
					if d:IsA("Light") then
						lights += 1
						ok(not d.Shadows, "ombre")
					end
				end
				ok(lights <= 6, i .. " : " .. lights .. " lumières")
				ok(#parts(root) > 60, i .. " : décor pauvre")
			end)
			task.wait()
		end
	end)

	T:test("D5. la salle s'enrichit à chaque niveau de PC et revient en arrière", function()
		stage(3, function(h, root)
			local counts = {}
			for pc = 1, 5 do
				h:SetRoom({ pc = pc, items = {} })
				counts[pc] = #parts(root)
				if pc > 1 then
					ok(counts[pc] > counts[pc - 1], "niveau " .. pc)
				end
			end
			h:SetRoom({ pc = 1, items = { ServerRack = true } })
			ok(#parts(root) > counts[1], "baie en salle serveur")
			h:SetRoom({ pc = 1, items = {} })
			eq(#parts(root), counts[1], "retour au départ")
		end)
	end)

	T:test("D6. hologrammes : tous en champ de force avec leur prix ; liste vide = plus rien", function()
		stage(2, function(h, root)
			local before = #parts(root)
			local ids = StudioGear.ghosts(StudioGear.starter())
			h:SetGhosts(1, ids)
			local ghosts = h.folder:FindFirstChild("Ghosts1")
			eq(#ghosts:GetChildren(), #ids)
			for _, model in ipairs(ghosts:GetChildren()) do
				for _, p in ipairs(parts(model)) do
					eq(p.Material, Enum.Material.ForceField)
				end
				local digits = string.gsub(model.Price.TextLabel.Text, "%D", "")
				eq(tonumber(digits), Catalog.findHardware(model.Name).price, model.Name)
			end
			h:SetGhosts(1, {})
			eq(#parts(root), before)
		end)
	end)

	T:test("D7. cœur et trophées : les vraies valeurs, rien d'inventé", function()
		stage(1, function(h)
			local function texts(name)
				local out = {}
				for _, d in ipairs(h.folder[name]:GetDescendants()) do
					if d:IsA("TextLabel") then
						table.insert(out, d.Text)
					end
				end
				return table.concat(out, "/")
			end
			h:SetHeart(nil)
			eq(texts("Heart"), "Crée ton premier jeu")
			h:SetHeart({ name = "Mon jeu", theme = "Lava", visits = 12345 })
			eq(texts("Heart"), "Mon jeu/Décor : Volcan  ·  12 345 visites")
			h:SetHeart({ name = "Mon jeu" })
			eq(texts("Heart"), "Mon jeu")
			h:SetTrophies({ level = 3 })
			eq(texts("Trophies"), "3/NIVEAU")
		end)
	end)

	T:test("D8. aucun relief de mur ne passe devant le panneau des trophées ni le grand écran", function()
		local boards = { -- { repère du panneau, demi-largeur, bas, haut, face avant }
			{ "trophées", InteriorLayout.TROPHIES, 8.5, 1.4, 11, -0.15 },
			{ "écran", InteriorLayout.DEV_SCREEN, 15, -4, 4, -0.2 },
		}
		for i = 1, 12 do
			stage(i, function(h)
				for _, p in ipairs(parts(h.folder.Scenery)) do
					for _, b in ipairs(boards) do
						local rel = (h.cf * b[2]):ToObjectSpace(p.CFrame)
						local r, u, l = rel.RightVector, rel.UpVector, rel.LookVector
						local half = p.Size / 2
						local function reach(axis)
							return math.abs(r[axis]) * half.X + math.abs(u[axis]) * half.Y + math.abs(l[axis]) * half.Z
						end
						local inX = math.abs(rel.X) - reach("X") < b[3]
						local inY = rel.Y + reach("Y") > b[4] and rel.Y - reach("Y") < b[5]
						local front = rel.Z - reach("Z")
						if inX and inY and p.Name == "Decor" and math.abs(rel.Z) < 2 then
							ok(front > b[6], ("thème %d, %s : dépasse de %.2f"):format(i, b[1], b[6] - front))
						end
					end
				end
			end)
			task.wait()
		end
	end)

	T:test("D9. un achat se matérialise en 1,2 s puis redevient normal ; mouvement réduit : tout de suite", function()
		local root, base = Instance.new("Folder"), Instance.new("Model")
		base.Parent = root
		local gear = StudioGear.decode("2|ServerRack")
		local h = InteriorDresser.mount(base, 1, nil, { parent = root })
		h:SetRoom(gear)
		h:SetDesk(1, gear, "Test")
		local before, count = {}, #parts(root)
		for _, p in ipairs(parts(h.folder.Desk1)) do
			before[p] = p.Transparency
		end
		h:Materialize(1, { "ServerRack" })
		h:Step(0.05)
		local model = h.folder.Desk1.DeskGear.ServerRack
		ok(parts(model)[1].Transparency > 0.5, "encore invisible au début")
		h:Step(1.3)
		h:Step(0.05)
		for p, transparency in pairs(before) do
			eq(p.Transparency, transparency, p.Name)
		end
		eq(#parts(root), count, "effet retiré")
		-- deux apparitions de suite : le modèle finit quand même entier
		h:Materialize(1, { "ServerRack" })
		h:Step(0.4)
		h:Materialize(1, { "ServerRack" })
		h:Step(0.9) -- la première est finie, pas la seconde
		h:Step(0.5)
		for p, transparency in pairs(before) do
			eq(p.Transparency, transparency, p.Name .. " deux fois")
		end
		-- le poste change pendant l'apparition : aucune erreur
		h:Materialize(1, { "ServerRack" })
		h:SetDesk(1, StudioGear.starter(), "Test")
		h:Step(0.1)
		h:Step(1.3)
		h:Destroy()
		root:Destroy()
		stage(1, function(calm)
			calm:SetDesk(1, gear, "Test")
			calm:Materialize(1, { "ServerRack" })
			eq(parts(calm.folder.Desk1.DeskGear.ServerRack)[1].Transparency, 0, "visible d'un coup")
		end)
	end)

	T:test("D10. téléphone : petits objets simplifiés sur le poste des autres, le sien reste détaillé", function()
		local templates = Instance.new("Folder")
		local source = Instance.new("Model")
		source.Name = "GearGPU"
		local piece = Instance.new("Part")
		piece.Name = "Piece_dark"
		piece.Parent = source
		source.Parent = templates
		local root, base = Instance.new("Folder"), Instance.new("Model")
		base.Parent = root
		local gear = StudioGear.decode("2|GPUNova")
		local function detailed(light, simple)
			local h = InteriorDresser.mount(base, 1, templates, { calm = true, light = light, parent = root })
			h:SetDesk(2, gear, "Test", simple)
			local gpu = h.folder.Desk2.DeskGear.GPUNova
			local found = gpu:FindFirstChild("Piece_dark") ~= nil
			ok(#parts(gpu) > 0, "toujours visible")
			h:Destroy()
			return found
		end
		eq(detailed(true, true), false, "téléphone, autre joueur")
		eq(detailed(true, false), true, "téléphone, son poste")
		eq(detailed(false, true), true, "ordinateur")
		root:Destroy()
		templates:Destroy()
	end)

	T:test("S1. statusOf : membre et directeur achètent, sans studio non", function()
		local item = { id = "ProMouse", kind = "hardware", price = 120 }
		eq(ShopUI.statusOf({ role = "member", isOwner = false }, item), "buy")
		eq(ShopUI.statusOf({ role = "owner", isOwner = true }, item), "buy")
		eq(ShopUI.statusOf({ isOwner = false }, item), "nostudio")
	end)

	T:test("S2. bonusNote : texte exact pour un membre, rien pour un directeur ni pour un décor", function()
		local item = { id = "ProMouse", kind = "hardware" }
		eq(ShopUI.bonusNote({ role = "member" }, item), "Pour ton bureau. Le bonus compte quand tu diriges un studio.")
		eq(ShopUI.bonusNote({ role = "owner" }, item), nil)
		eq(ShopUI.bonusNote({ role = "member" }, { id = "Lava", kind = "theme" }), nil)
	end)

	T:test("S3. preview : un modèle et une caméra pour chaque article de matériel", function()
		local holder = Instance.new("Frame")
		for _, item in ipairs(Catalog.Hardware) do
			local view = ShopUI.preview(holder, item.id, false)
			ok(view:IsA("ViewportFrame") and view.CurrentCamera, item.id .. " caméra")
			ok(#parts(view) > 0, item.id .. " modèle")
			view:Destroy()
		end
		holder:Destroy()
	end)

	T:test("S4. added : nouveautés seulement", function()
		local function added(a, b)
			return table.concat(StudioGear.added(StudioGear.decode(a), StudioGear.decode(b)), ",")
		end
		eq(added("1|", "2|ProMouse"), "PCAdvanced,ProMouse")
		eq(added("2|ProMouse", "2|ProMouse"), "")
		eq(added("2|ProMouse", "1|"), "")
	end)

	T:test("S5. « Voir au studio » : sur ce qui est visible au bureau, avec la bonne demande", function()
		local function hardware(id, owned)
			return { id = id, kind = "hardware", price = 10, owned = owned }
		end
		local pc1, pc2, mouse = hardware("PCStarter", true), hardware("PCAdvanced", true), hardware("ProMouse", true)
		local state = { role = "member", shop = { items = { pc1, pc2, mouse } } }
		eq(ShopUI.cardStatus(state, mouse), "view")
		eq(ShopUI.cardStatus(state, pc2), "view", "meilleur PC")
		ok(ShopUI.cardStatus(state, pc1) ~= "view", "PC remplacé")
		eq(ShopUI.cardStatus(state, hardware("GPUNova", false)), "buy")
		eq(ShopUI.cardStatus({ shop = state.shop }, mouse), "owned", "sans studio")
		local action, payload = ShopUI.purchase(mouse, "view")
		eq(action, "ViewGear")
		eq(payload.itemId, "ProMouse")
	end)

	return T
end
