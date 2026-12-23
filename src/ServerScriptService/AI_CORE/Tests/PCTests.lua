--!nonstrict
--[[
	PCTests — PC DevOS : s'asseoir au PC de son studio, se lever, tester son jeu et revenir.
	Joueurs, humanoïdes et sièges simulés : l'animation assise et la caméra se vérifient en Play.
]]

local TestHarness = require(script.Parent.TestHarness)
local PCService = require(script.Parent.Parent.World.PC.PCService)
local PCNet = require(script.Parent.Parent.World.PC.PCNet)

local function fakeHumanoid()
	return { WalkSpeed = 16, JumpHeight = 7.2, Sit = false }
end

local function fakePlayer(id)
	local attrs = {}
	local hum = fakeHumanoid()
	local character = {
		FindFirstChildOfClass = function(_, className)
			return className == "Humanoid" and hum or nil
		end,
	}
	return {
		UserId = id,
		Character = character,
		_hum = hum,
		SetAttribute = function(_, k, v)
			attrs[k] = v
		end,
		GetAttribute = function(_, k)
			return attrs[k]
		end,
	}
end

local function fakeSeat(baseIndex, main)
	local attrs = { AIC_BaseIndex = baseIndex, AIC_Main = main }
	local seat = { Occupant = nil }
	function seat:GetAttribute(k)
		return attrs[k]
	end
	function seat:Sit(hum)
		self.Occupant = hum
		hum.Sit = true
	end
	return seat
end

-- rôles : 1 = directeur du studio 1, 2 = membre du studio 1, 3 = directeur du studio 2
local ROLES = { [1] = { 1, "owner" }, [2] = { 1, "member" }, [3] = { 2, "owner" } }
local function fakeStudios()
	return {
		RoleOf = function(_, userId)
			local r = ROLES[userId]
			if r then
				return r[1], r[2]
			end
			return nil
		end,
	}
end

local function fakeCore()
	local core = { joins = {}, leaves = {} }
	function core:JoinGame(player, ownerUserId)
		table.insert(self.joins, { player.UserId, ownerUserId })
		return true
	end
	function core:LeaveGame(player)
		table.insert(self.leaves, player.UserId)
		return true
	end
	return core
end

local function newPC()
	return PCService.new({ studios = fakeStudios(), core = fakeCore() })
end

return function()
	local T = TestHarness.new("PCTests")
	local eq, ok, no = T.eq, T.ok, T.no

	T:test("PCService : directeur s'assoit au PC principal", function()
		local pc = newPC()
		local p = fakePlayer(1)
		ok(pc:Sit(p, fakeSeat(1, true)), "Sit")
		eq(p:GetAttribute("AIC_AtPC"), 1, "AIC_AtPC")
		eq(p._hum.WalkSpeed, 0, "WalkSpeed")
		eq(p._hum.JumpHeight, 0, "JumpHeight")
	end)

	T:test("PCService : refuse le PC d'un autre studio", function()
		local pc = newPC()
		local p = fakePlayer(3)
		no(pc:Sit(p, fakeSeat(1, true)), "Sit au studio 1")
		eq(p:GetAttribute("AIC_AtPC"), nil, "AIC_AtPC")
		eq(p._hum.WalkSpeed, 16, "WalkSpeed inchangée")
	end)

	T:test("PCService : membre refusé au PC principal, accepté au poste secondaire", function()
		local pc = newPC()
		local p = fakePlayer(2)
		no(pc:Sit(p, fakeSeat(1, true)), "PC principal")
		ok(pc:Sit(p, fakeSeat(1, false)), "poste secondaire")
	end)

	T:test("PCService : siège occupé refusé", function()
		local pc = newPC()
		local seat = fakeSeat(1, false)
		ok(pc:Sit(fakePlayer(1), seat), "premier")
		no(pc:Sit(fakePlayer(2), seat), "second")
	end)

	T:test("PCService : Stand restaure WalkSpeed 16 et JumpHeight 7.2", function()
		local pc = newPC()
		local p = fakePlayer(1)
		pc:Sit(p, fakeSeat(1, true))
		ok(pc:Stand(p), "Stand")
		eq(p._hum.WalkSpeed, 16, "WalkSpeed")
		eq(p._hum.JumpHeight, 7.2, "JumpHeight")
		eq(p._hum.Sit, false, "Sit")
		eq(p:GetAttribute("AIC_AtPC"), nil, "AIC_AtPC")
	end)

	T:test("PCService : réapparition libère le joueur", function()
		local pc = newPC()
		local p = fakePlayer(1)
		local seat = fakeSeat(1, true)
		pc:Sit(p, seat)
		pc:OnCharacterAdded(p)
		eq(p:GetAttribute("AIC_AtPC"), nil, "AIC_AtPC")
		ok(pc:Sit(fakePlayer(1), seat), "siège libéré")
	end)

	T:test("PCService : départ libère le siège", function()
		local pc = newPC()
		local p = fakePlayer(1)
		local seat = fakeSeat(1, false)
		pc:Sit(p, seat)
		pc:OnPlayerRemoving(p)
		ok(pc:Sit(fakePlayer(2), seat), "un autre s'assoit")
	end)

	T:test("PCService : StartTest puis ReturnToPC rassoit au même siège", function()
		local core = fakeCore()
		local pc = PCService.new({ studios = fakeStudios(), core = core })
		local p = fakePlayer(1)
		local seat = fakeSeat(1, true)
		pc:Sit(p, seat)
		ok(pc:StartTest(p), "StartTest")
		eq(core.joins[1][2], 1, "rejoint son propre jeu")
		eq(p:GetAttribute("AIC_AtPC"), nil, "debout pendant le test")
		eq(p:GetAttribute("AIC_ReturnToPC"), true, "retour proposé")
		p._hum.Health = 0
		no(pc:ReturnToPC(p), "refusé pendant une mort")
		eq(p:GetAttribute("AIC_ReturnToPC"), true, "le bouton reste")
		p._hum.Health = 100
		ok(pc:ReturnToPC(p), "ReturnToPC")
		eq(core.leaves[1], 1, "a quitté le jeu")
		eq(p:GetAttribute("AIC_AtPC"), 1, "rassis")
		eq(seat.Occupant, p._hum, "même siège")
		eq(p:GetAttribute("AIC_ReturnToPC"), nil, "retour effacé")
	end)

	T:test("PCService : créer depuis le PC garde le retour au PC, sans jeu à rejoindre", function()
		local core = fakeCore()
		local pc = PCService.new({ studios = fakeStudios(), core = core })
		local p = fakePlayer(1)
		local seat = fakeSeat(1, true)
		pc:StandForGame(p)
		eq(p:GetAttribute("AIC_ReturnToPC"), nil, "pas assis : rien à retrouver")
		pc:Sit(p, seat)
		pc:StandForGame(p)
		eq(p:GetAttribute("AIC_AtPC"), nil, "debout")
		eq(#core.joins, 0)
		eq(p:GetAttribute("AIC_ReturnToPC"), true)
		ok(pc:ReturnToPC(p))
		eq(p:GetAttribute("AIC_AtPC"), 1, "rassis")
		eq(seat.Occupant, p._hum)
	end)

	T:test("PCService : StartTest refusé si pas assis", function()
		local pc = newPC()
		no(pc:StartTest(fakePlayer(1)), "StartTest debout")
	end)

	-- PCNet : réseau testé sans RemoteEvent, avec un faux PCService qui note les appels
	local function fakeNet()
		local calls = {}
		local pc = {}
		for _, m in ipairs({ "Sit", "Stand", "StartTest", "ReturnToPC" }) do
			pc[m] = function()
				table.insert(calls, m)
				return true
			end
		end
		local now = 0
		local net = PCNet.new({
			pc = pc,
			clock = function()
				return now
			end,
		})
		return net, calls
	end

	T:test("PCNet : action inconnue refusée", function()
		local net, calls = fakeNet()
		no(net:Handle(fakePlayer(1), "Supprimer", {}), "action inconnue")
		no(net:Handle(fakePlayer(1), "Stand", "texte"), "données non table")
		eq(#calls, 0, "PCService jamais appelé")
	end)

	T:test("PCNet : Sit sans Seat refusé", function()
		local net, calls = fakeNet()
		local p = fakePlayer(1)
		no(net:Handle(p, "Sit", {}), "pas de siège")
		no(net:Handle(p, "Sit", { seat = "PCSeat" }), "siège texte")
		no(net:Handle(p, "Sit", { seat = fakeSeat(1, true) }), "table qui imite un siège")
		eq(#calls, 0, "PCService jamais appelé")
	end)

	T:test("PCNet : 7e demande en 1 s refusée (seau 6)", function()
		local net, calls = fakeNet()
		local p = fakePlayer(1)
		for i = 1, 6 do
			ok(net:Handle(p, "Stand"), "demande " .. i)
		end
		local accepted, why, limited = net:Handle(p, "Stand")
		no(accepted, "7e demande")
		eq(limited, true, "marquée limitée")
		ok(tostring(why):find("Trop", 1, true), "raison claire")
		eq(#calls, 6, "6 appels transmis")
	end)

	return T
end
