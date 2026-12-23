--!nonstrict
-- ProgressTests — bonus posés dans les jeux, pouvoirs, combo, étoiles, XP, quêtes, cadeau du jour.

local TestHarness = require(script.Parent.TestHarness)
local TestEnv = require(script.Parent.TestEnv)
local AdventureRuntime = require(script.Parent.Parent.Runtime.AdventureRuntime)
local PlayerProfile = require(script.Parent.Parent.Economy.PlayerProfile)
local ProgressNet = require(script.Parent.Parent.Economy.ProgressNet)
local ProgressService = require(script.Parent.Parent.Economy.ProgressService)
local CollectionService = game:GetService("CollectionService")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local GameFeel = require(Shared:WaitForChild("GameFeel"))
local Rules = require(Shared:WaitForChild("ProgressRules"))

local Attr, Tags = Constants.PlayerAttr, Constants.Tags
local DAY = 86400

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

local function withGame(fn)
	TestEnv.with(nil, function(env)
		local req, err = env.core:Generate(
			env.player(4001),
			"Un obby de lave avec 12 plateformes et 6 pièces, il faut atteindre l'arrivée",
			Constants.Modes.CompleteGame
		)
		assert(req, err and err.message)
		local container = env.parent:FindFirstChild(env.config.GeneratedContainerName):FindFirstChild(req.id)
		local p = fakePlayer(1)
		local ctl = AdventureRuntime.GetController(container)
		ctl.initPlayer(p)
		fn(container, ctl, p, env, req)
	end)
end

local function service()
	local profile = { devbux = 0, games = {} }
	local env = { now = 100 * DAY + 50, commits = 0, profile = profile }
	env.service = ProgressService.new({
		bloxhub = {
			GetProfile = function(_, id)
				return id == 1 and profile or nil
			end,
			Commit = function()
				env.commits += 1
			end,
		},
		clock = function()
			return env.now
		end,
	})
	return env
end

local function run(over)
	local r = {
		gameKey = "a",
		items = 6,
		itemTotal = 6,
		bonus = 3,
		bonusTotal = 3,
		checkpoints = 2,
		deaths = 0,
		score = 100,
		powers = 1,
	}
	for k, v in pairs(over or {}) do
		r[k] = v
	end
	return r
end

return function()
	local h = TestHarness.new("ProgressTests")

	h:test("Q1. Chaque jeu reçoit 3 bonus, 3 trampolines dégagés et des pouvoirs", function()
		withGame(function(container)
			local pads = tagged(container, Tags.JumpPad)
			h.eq(#tagged(container, Tags.Bonus), 3, "bonus")
			h.eq(#pads, 3, "trampolines")
			local platforms = #tagged(container, Tags.Platform)
			h.eq(platforms, 12, "toutes les plateformes demandées sont posées")
			h.eq(#tagged(container, Tags.PowerUp), 4, "un pouvoir pour trois plateformes")
			for _, pad in ipairs(pads) do
				for _, hazard in ipairs(tagged(container, Tags.Hazard)) do
					local d = pad.Position - hazard.Position
					h.ok(Vector2.new(d.X, d.Z).Magnitude >= 4.5, "danger collé au trampoline")
				end
			end
		end)
	end)

	h:test("Q2. Reconstruire le parcours ne double pas les bonus", function()
		withGame(function(container, _, _, env, req)
			local builder = env.deps.GameBuilder
			local structure = builder:CreateStructure({ mechanics = { "Exploration", "Parkour" }, title = "t" }, req.id)
			local built = builder:Build(structure)
			h.ok(builder:RebuildMechanics(structure, built, { "Parkour" }), "reconstruction")
			h.eq(#tagged(built.container, Tags.Bonus), 3)
			h.eq(built.container:GetAttribute("AIC_GameKey"), tostring(structure.seed))
			h.no(container.Parent, "ancienne version retirée")
		end)
	end)

	h:test("Q3. Bonus : une seule fois, gardé après une mort, remis à zéro par Rejouer", function()
		withGame(function(container, ctl, p)
			local star = tagged(container, Tags.Bonus)[1]
			h.ok(ctl.takeBonus(p, star))
			h.no(ctl.takeBonus(p, star), "deux fois")
			ctl.died(p)
			h.ok(p:GetAttribute(Attr.Bonus) ~= "", "gardé")
			ctl.reset(p)
			h.eq(p:GetAttribute(Attr.Bonus), "")
			h.eq(p:GetAttribute(Attr.Score), 0)
		end)
	end)

	h:test("Q4. Bouclier : absorbe un danger, puis court répit", function()
		withGame(function(container, ctl, p)
			h.ok(ctl.hitHazard(p), "sans bouclier : mort")
			for _, orb in ipairs(tagged(container, Tags.PowerUp)) do
				if orb:GetAttribute("AIC_Kind") == "Shield" then
					h.ok(ctl.takePower(p, orb))
					h.no(ctl.takePower(p, orb), "déjà pris")
				end
			end
			h.ok(p:GetAttribute(Attr.Powers):find("Shield", 1, true), "affiché")
			h.no(ctl.hitHazard(p), "absorbé")
			h.no(ctl.hitHazard(p), "répit")
			h.eq(p:GetAttribute(Attr.Powers), "")
			ctl.stateOf(p).safeUntil = 0
			h.ok(ctl.hitHazard(p), "bouclier usé")
		end)
	end)

	h:test("Q5. Pouvoirs : l'aimant porte plus loin ; fin et retour au bout du temps", function()
		withGame(function(container, ctl, p)
			local s = ctl.stateOf(p)
			local item = tagged(container, Tags.Collectible)[1]
			local far = item.Position + Vector3.new(0, 12, 0)
			h.eq(ctl.magnet(p, far), 0)
			s.powers.Magnet = math.huge
			h.ok(ctl.magnet(p, far) >= 1, "avec l'aimant")
			s.powers.Magnet = 1
			s.powersTaken[2] = 1
			ctl.update(p)
			h.eq(s.powers.Magnet, nil)
			h.eq(s.powersTaken[2], nil)
		end)
	end)

	h:test("Q6. Combo : le multiplicateur monte, plafonne et retombe à la mort", function()
		h.eq(Rules.comboMultiplier(1), 1)
		h.eq(Rules.comboMultiplier(3), 2)
		h.eq(Rules.comboMultiplier(99), Rules.MAX_COMBO)
		withGame(function(container, ctl, p)
			for i, item in ipairs(tagged(container, Tags.Collectible)) do
				if i <= 3 then
					ctl.collect(p, item)
				end
			end
			h.eq(p:GetAttribute(Attr.Score), 40, "10 + 10 + 20")
			ctl.died(p)
			h.eq(p:GetAttribute(Attr.Combo), 1)
		end)
	end)

	h:test("Q7. Victoire : le résumé part une seule fois avec le bon contenu", function()
		withGame(function(container, ctl, p)
			local previous, got = AdventureRuntime.onWin, {}
			AdventureRuntime.onWin = function(_, data)
				table.insert(got, data)
			end
			local ok, err = pcall(function()
				ctl.died(p)
				for _, item in ipairs(tagged(container, Tags.Collectible)) do
					ctl.collect(p, item)
				end
				ctl.reachGoal(p)
				ctl.reachGoal(p)
			end)
			AdventureRuntime.onWin = previous
			assert(ok, err)
			h.eq(#got, 1)
			h.eq(got[1].items, 6)
			h.eq(got[1].deaths, 1)
			h.eq(got[1].bonusTotal, 3)
			h.eq(got[1].requestId, container.Name)
			h.eq(got[1].ownerUserId, 4001)
		end)
	end)

	h:test("Q8. Étoiles : finir, bonus, sans mourir", function()
		h.eq(Rules.stars(run()), 3)
		h.eq(Rules.stars(run({ bonus = 2, deaths = 1 })), 1)
		h.eq(Rules.stars(run({ bonus = 0, bonusTotal = 0 })), 3, "sans bonus : tous les objets")
		local bare = { bonus = 0, bonusTotal = 0, items = 0, itemTotal = 0 }
		h.eq(Rules.stars(run(bare)), 3, "arène : gagner suffit")
		bare.parSeconds, bare.seconds = 60, 61
		h.eq(Rules.stars(run(bare)), 2, "course : hors délai")
		bare.seconds = 60
		h.eq(Rules.stars(run(bare)), 3, "course : dans les temps")
	end)

	h:test("Q9. Niveaux : seuils, maximum, chaque niveau récompense", function()
		h.eq(Rules.levelFor(0), 1)
		h.eq(Rules.levelFor(99), 1)
		h.eq(Rules.levelFor(100), 2)
		local level, _, need = Rules.levelFor(1e9)
		h.eq(level, Rules.MAX_LEVEL)
		h.eq(need, nil)
		h.eq((Rules.nextUnlock(1)), Rules.DASH_LEVEL)
		h.eq(Rules.nextUnlock(Rules.MAX_LEVEL), nil)
	end)

	h:test("Q10. Refaire le même jeu rapporte de moins en moins ; le lendemain, plein tarif", function()
		local env = service()
		local p = fakePlayer(1)
		local first = env.service:Win(p, run())
		local second = env.service:Win(p, run())
		local other = env.service:Win(p, run({ gameKey = "b" }))
		h.ok(second.xp < first.xp, "réduit")
		h.eq(other.xp, first.xp, "autre jeu")
		env.now += DAY
		h.eq(env.service:Win(p, run()).xp, first.xp, "lendemain")
		h.eq(env.profile.progress.stars.a, 3, "étoiles gardées une fois par jeu")
	end)

	h:test("Q11. Niveau gagné : DevBux versés et déblocage annoncé", function()
		local env = service()
		local p = fakePlayer(1)
		local win = env.service:Win(p, run())
		h.eq(win.levelBefore, 1)
		h.eq(win.levelAfter, 2)
		h.eq(env.profile.devbux, Rules.levelReward(2))
		h.contains(win.unlocks, "Ruée", "déblocages")
		h.eq(p:GetAttribute("AIC_Level"), 2)
		h.eq(env.service:Win(fakePlayer(9), run()), nil, "sans profil")
	end)

	h:test("Q12. Cadeau : une fois par jour, série puis remise à 1", function()
		local env = service()
		local p = fakePlayer(1)
		h.ok(env.service:ClaimDaily(p))
		h.no(env.service:ClaimDaily(p), "deux fois")
		h.eq(env.profile.devbux, Rules.DAILY[1])
		env.now += DAY
		h.ok(env.service:ClaimDaily(p))
		h.eq(env.profile.progress.streak, 2)
		env.now += 3 * DAY
		h.eq(env.service:Snapshot(1).dailyStreak, 1, "annonce juste")
		h.ok(env.service:ClaimDaily(p))
		h.eq(env.profile.progress.streak, 1)
	end)

	h:test("Q13. Quêtes : 3 différentes, payées une seule fois et seulement finies", function()
		local env = service()
		local p = fakePlayer(1)
		local list = Rules.questsFor(1, 100)
		h.eq(#list, 3)
		h.ok(list[1] ~= list[2] and list[2] ~= list[3] and list[1] ~= list[3], "différentes")
		local id = env.service:Snapshot(1).quests[1].id
		h.no(env.service:ClaimQuest(p, id), "pas finie")
		h.no(env.service:ClaimQuest(p, "inconnue"))
		for _ = 1, 5 do
			env.service:Win(p, run())
		end
		local before = env.profile.devbux
		h.ok(env.service:ClaimQuest(p, id))
		h.ok(env.profile.devbux >= before + Rules.quest(id).devbux)
		h.no(env.service:ClaimQuest(p, id), "deux fois")
	end)

	h:test("Q14. Traînée : niveau vérifié par le serveur", function()
		local env = service()
		local p = fakePlayer(1)
		h.no(env.service:EquipTrail(p, "ciel"), "trop tôt")
		h.no(env.service:EquipTrail(p, "inconnue"))
		env.service:_progress(1).xp = 100000
		h.ok(env.service:EquipTrail(p, "ciel"))
		h.eq(env.profile.progress.trail, "ciel")
		h.ok(env.service:EquipTrail(p, ""))
		h.eq(env.profile.progress.trail, nil)
	end)

	h:test("Q15. Réseau : demandes invalides refusées, débit limité", function()
		local env = service()
		local net = ProgressNet.new({
			progress = env.service,
			clock = function()
				return 0
			end,
		})
		local p = fakePlayer(1)
		h.no(net:Handle(p, "Hack", {}))
		h.no(net:Handle(p, "ClaimQuest", "x"))
		h.no(net:Handle(p, "EquipTrail", { id = 5 }))
		h.no(net:Handle(p, "ClaimQuest", nil))
		h.ok(net:Handle(p, "GetState"))
		h.ok(net:Handle(p, "GetState"))
		h.no(net:Handle(p, "GetState"), "limité")
	end)

	h:test("Q16. Sauvegarde : progression relue à l'identique, données abîmées ignorées", function()
		local profiles = PlayerProfile.new({ dataStoreService = TestEnv.fakeDataStoreService() })
		local env = service()
		env.service:Win(fakePlayer(1), run())
		h.ok(profiles:Save(1, env.profile), "sauvegarde")
		local back = profiles:Load(1).progress
		h.eq(back.xp, env.profile.progress.xp)
		h.eq(back.stars.a, 3)
		h.eq(back.played.a, 1)
		h.eq(#back.quests, 3)
		h.eq(profiles:_normalize({ progress = { xp = "abc", stars = 4, quests = 2 } }).progress.xp, 0)
		h.eq(profiles:_normalize({ progress = 7 }).progress, nil)
	end)

	h:test("Q17. Double saut : nouvel appui, une fois par passage en l'air, si débloqué", function()
		local air = GameFeel.newAirJump()
		air:step(1, true)
		h.no(air:request(1, true, true), "au sol")
		air:step(1.02, false)
		h.no(air:request(1.05, false, true), "touche maintenue")
		h.no(air:request(1.4, false, false), "pas débloqué")
		h.ok(air:request(1.6, false, true))
		air.used = true
		h.no(air:request(1.9, false, true), "un seul")
		air:step(2, true)
		air:step(2.1, false)
		h.ok(air:request(2.5, false, true), "après l'atterrissage")
	end)

	return h
end
