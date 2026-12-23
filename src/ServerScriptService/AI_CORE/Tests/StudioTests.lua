--!nonstrict
--[[
	StudioTests — étape 5 : entreprises (fonder, inviter, demander, renommer, quitter), réseau
	CityNet (validation, limitation), portes (qui peut entrer) et ascenseurs.
	Joueurs simulés ; le filtre TextService et les notifications sont remplacés.
]]

local TestHarness = require(script.Parent.TestHarness)
local HubManager = require(script.Parent.Parent.World.HubManager)
local City = script.Parent.Parent.World.City
local StudioService = require(City.StudioService)
local CityNet = require(City.CityNet)
local DoorService = require(City.DoorService)
local ElevatorService = require(City.ElevatorService)
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Config = require(Shared:WaitForChild("Config"))

local function fakePlayer(id, name)
	local attrs = {}
	return {
		UserId = id,
		DisplayName = name or ("Joueur" .. id),
		SetAttribute = function(_, k, v)
			attrs[k] = v
		end,
		GetAttribute = function(_, k)
			return attrs[k]
		end,
	}
end

-- hub non construit (pas d'Instances) + service avec dépendances simulées
local function setup(opts)
	opts = opts or {}
	local config = table.clone(Config)
	config.HubBaseCount = opts.count or 12
	local hub = HubManager.new({ config = config })
	local online, notes = {}, {}
	local now = 0
	local studios = StudioService.new({
		hub = hub,
		maxMembers = opts.max or 3,
		clock = function()
			return now
		end,
		filter = opts.filter or function(text)
			return (text:gsub("[Mm]auvais", "#######"))
		end,
		notify = function(p, text)
			notes[p.UserId] = notes[p.UserId] or {}
			table.insert(notes[p.UserId], text)
		end,
		findPlayer = function(userId)
			return online[userId]
		end,
	})
	local function join(id, name)
		local p = fakePlayer(id, name)
		online[id] = p
		return p
	end
	return {
		hub = hub,
		studios = studios,
		join = join,
		notes = notes,
		advance = function(dt)
			now += dt
		end,
		leaveServer = function(p)
			studios:OnPlayerRemoving(p)
			online[p.UserId] = nil
		end,
	}
end

return function()
	local h = TestHarness.new("StudioTests")

	h:test("S1. Fonder un studio libre ; refus si déjà pris ou si on a déjà un studio", function()
		local e = setup()
		local a, b = e.join(1, "Ana"), e.join(2, "Bob")
		h.ok(e.studios:Claim(a, 3), "Ana fonde le studio 3")
		h.eq(e.hub:GetOwner(3), 1, "Ana directrice du 3")
		h.eq(e.hub:GetBaseIndex(1), 3, "la base 3 sert à générer ses jeux")
		local ok, why = e.studios:Claim(b, 3)
		h.eq(ok, false, "studio déjà pris")
		h.ok(type(why) == "string", "raison")
		h.eq((e.studios:Claim(a, 5)), false, "un seul studio par joueur")
		h.eq((e.studios:Claim(b, 99)), false, "studio inexistant")
		h.eq((e.studios:Claim(b, 2.5)), false, "index non entier")
	end)

	h:test("S2. Invitation : seul le directeur invite, acceptation, studio complet", function()
		local e = setup({ max = 3 })
		local a, b, c, d = e.join(1, "Ana"), e.join(2, "Bob"), e.join(3, "Cid"), e.join(4, "Dan")
		e.studios:Claim(a, 1)
		h.eq((e.studios:Invite(b, 3)), false, "un non-directeur ne peut pas inviter")
		h.ok(e.studios:Invite(a, 2), "Ana invite Bob")
		h.ok(e.notes[2] and e.notes[2][1]:find("invite", 1, true), "Bob est prévenu")
		h.eq(e.studios:Snapshot(2).invite.index, 1, "l'invitation apparaît dans l'état de Bob")
		h.ok(e.studios:RespondInvite(b, true), "Bob accepte")
		local index, role = e.studios:RoleOf(2)
		h.eq(index, 1)
		h.eq(role, "member")
		h.ok(e.studios:Invite(a, 3), "Ana invite Cid")
		h.ok(e.studios:RespondInvite(c, true), "Cid accepte (3/3)")
		local ok = e.studios:Invite(a, 4)
		h.eq(ok, false, "studio complet : plus d'invitation")
		h.eq((e.studios:RespondInvite(d, true)), false, "Dan n'a pas d'invitation")
		h.eq(e.studios:Snapshot(1).studios[1].size, 3, "équipe de 3")
	end)

	h:test("S3. Invitation refusée, expirée, ou invalidée par un changement de directeur", function()
		local e = setup()
		local a, b, c = e.join(1, "Ana"), e.join(2, "Bob"), e.join(3, "Cid")
		e.studios:Claim(a, 1)
		e.studios:Invite(a, 2)
		h.ok(e.studios:RespondInvite(b, false), "Bob refuse")
		h.eq((e.studios:RoleOf(2)), nil, "Bob n'est pas membre")
		e.studios:Invite(a, 2)
		e.advance(500)
		h.eq((e.studios:RespondInvite(b, true)), false, "invitation expirée")
		e.studios:Invite(a, 3)
		e.studios:Leave(a) -- Ana ferme son studio
		h.eq((e.studios:RespondInvite(c, true)), false, "invitation d'un studio fermé refusée")
	end)

	h:test("S4. Demande pour rejoindre : acceptée / refusée par le directeur seulement", function()
		local e = setup()
		local a, b, c = e.join(1, "Ana"), e.join(2, "Bob"), e.join(3, "Cid")
		e.studios:Claim(a, 2)
		h.eq((e.studios:RequestJoin(b, 5)), false, "studio libre : on le fonde, on ne demande pas")
		h.ok(e.studios:RequestJoin(b, 2), "Bob demande")
		h.ok(e.studios:RequestJoin(c, 2), "Cid demande")
		h.eq(#e.studios:Snapshot(1).requests, 2, "le directeur voit 2 demandes")
		h.eq(#e.studios:Snapshot(2).requests, 0, "un non-directeur ne voit pas les demandes")
		h.eq((e.studios:AnswerRequest(b, 3, true)), false, "Bob ne peut pas accepter")
		h.ok(e.studios:AnswerRequest(a, 2, true), "Ana accepte Bob")
		h.ok(e.studios:AnswerRequest(a, 3, false), "Ana refuse Cid")
		h.eq((e.studios:RoleOf(2)), 2, "Bob membre")
		h.eq((e.studios:RoleOf(3)), nil, "Cid non membre")
	end)

	h:test("S5. Exclure, quitter, déconnexion du directeur", function()
		local e = setup()
		local a, b, c = e.join(1, "Ana"), e.join(2, "Bob"), e.join(3, "Cid")
		e.studios:Claim(a, 4)
		e.studios:Invite(a, 2)
		e.studios:RespondInvite(b, true)
		e.studios:Invite(a, 3)
		e.studios:RespondInvite(c, true)
		h.eq((e.studios:Kick(b, 3)), false, "un membre ne peut pas exclure")
		h.ok(e.studios:Kick(a, 3), "Ana exclut Cid")
		h.eq((e.studios:RoleOf(3)), nil)
		h.ok(e.studios:Leave(b), "Bob quitte")
		e.studios:Invite(a, 2)
		e.studios:RespondInvite(b, true)
		e.leaveServer(a)
		h.eq(e.hub:GetOwner(4), nil, "studio libéré à la déconnexion du directeur")
		h.eq((e.studios:RoleOf(2)), nil, "les membres perdent le studio")
		local last = e.notes[2][#e.notes[2]]
		h.ok(last:find("déconnecté", 1, true), "Bob est prévenu")
	end)

	h:test("S6. Renommer : directeur seulement, longueur, filtre Roblox appliqué", function()
		local e = setup()
		local a, b = e.join(1, "Ana"), e.join(2, "Bob")
		e.studios:Claim(a, 6)
		h.eq((e.studios:Rename(b, "Hack")), false, "non-directeur refusé")
		h.eq((e.studios:Rename(a, "ab")), false, "trop court")
		h.eq((e.studios:Rename(a, string.rep("x", 30))), false, "trop long")
		local ok, name = e.studios:Rename(a, "  Ana Games  ")
		h.ok(ok, "renommé")
		h.eq(name, "Ana Games", "espaces retirés")
		h.eq(e.hub:GetStudioName(6), "Ana Games", "nom affiché par le hub")
		local _, filtered = e.studios:Rename(a, "Mauvais Studio")
		h.eq(filtered, "####### Studio", "texte filtré par TextService affiché tel quel")
		h.eq((e.studios:Rename(a, "Mauvais")), false, "nom entièrement filtré refusé")
		local failing = setup({
			filter = function()
				return nil, "filtre indisponible"
			end,
		})
		local z = failing.join(9)
		failing.studios:Claim(z, 1)
		h.eq((failing.studios:Rename(z, "Studio Z")), false, "sans filtre, pas de nom")
		e.studios:Leave(a)
		h.eq(e.hub:GetStudioName(6), "Byte Titans", "nom par défaut quand le studio est libéré")
	end)

	h:test("S7. Portes : studio libre ouvert, studio pris réservé à son équipe, Market ouvert", function()
		local e = setup()
		local a, b, c = e.join(1, "Ana"), e.join(2, "Bob"), e.join(3, "Cid")
		local doors = DoorService.new({ studios = e.studios })
		local studioDoor = { kind = "Studio", index = 2, center = Vector3.new(0, 5, 0) }
		local marketDoor = { kind = "Market", center = Vector3.new(0, 5, 0) }
		local near = function(id)
			return { userId = id, position = Vector3.new(3, 3, 0) }
		end
		h.ok((doors:Wants(studioDoor, { near(3) })), "studio libre : visite ouverte")
		e.studios:Claim(a, 2)
		e.studios:Invite(a, 2)
		e.studios:RespondInvite(b, true)
		local open, denied = doors:Wants(studioDoor, { near(3) })
		h.eq(open, false, "visiteur : porte fermée")
		h.eq(denied[1], 3, "visiteur signalé")
		h.ok((doors:Wants(studioDoor, { near(1) })), "directrice : ouverte")
		h.ok((doors:Wants(studioDoor, { near(2) })), "membre : ouverte")
		h.eq(
			(doors:Wants(studioDoor, { { userId = 1, position = Vector3.new(30, 3, 0) } })),
			false,
			"trop loin : fermée"
		)
		h.ok((doors:Wants(marketDoor, { near(3) })), "Market : ouvert à tous")
		local _ = c
	end)

	h:test("S8. Portes et ascenseurs dans la ville construite", function()
		local parent = Instance.new("Folder")
		parent.Parent = workspace
		local config = table.clone(Config)
		local hub = HubManager.new({ config = config, parent = parent })
		local folder = hub:Build()
		local doors = DoorService.new({})
		h.eq(doors:Bind(folder), 24, "24 portes (12 studios + 12 entrées du Market)")
		local door = doors._doors[1]
		h.eq(#door.panels, 2, "deux battants")
		doors:SetOpen(door, true)
		h.eq(door.panels[1].part.CanCollide, false, "porte ouverte : passage libre")
		doors:SetOpen(door, false)
		h.eq(door.panels[1].part.CanCollide, true, "porte fermée : bloque")
		local elevators = ElevatorService.new()
		elevators:Bind(folder)
		local car = folder.Base_1.ElevatorCar
		h.ok(elevators:Request(car, "Toggle"), "ascenseur appelé")
		local ok, why = elevators:Request(car, "High")
		h.eq(ok, false, "pas de nouvelle demande pendant le trajet")
		h.ok(type(why) == "string", "raison")
		h.eq((elevators:Request(car, "Ailleurs")), false, "demande invalide")
		local n = 0
		for _, d in ipairs(folder:GetDescendants()) do
			if d:IsA("BasePart") and d:GetAttribute("AIC_Elevator") then
				n += 1
			end
		end
		h.eq(n, 12, "un ascenseur par studio")
		elevators:Destroy()
		hub:Destroy()
		parent:Destroy()
	end)

	h:test("S9. CityNet : liste blanche, types, limitation de fréquence", function()
		local e = setup()
		local now = 0
		local net = CityNet.new({
			studios = e.studios,
			clock = function()
				return now
			end,
		})
		local a = e.join(1, "Ana")
		h.eq((net:Handle(a, "Supprimer", {})), false, "action inconnue")
		h.eq((net:Handle(a, "Claim", "1")), false, "données non table")
		h.eq((net:Handle(a, "Claim", { index = "1" })), false, "index texte refusé")
		h.eq((net:Handle(a, "Claim", { index = 0 / 0 })), false, "NaN refusé")
		h.ok(net:Handle(a, "Claim", { index = 7 }), "fondation acceptée")
		h.eq((net:Handle(a, "Rename", { name = string.rep("a", 200) })), false, "nom trop long refusé")
		-- 6 jetons au départ, déjà 6 utilisés : la suivante est limitée
		local ok, why = net:Handle(a, "GetState")
		h.eq(ok, false, "limitation de fréquence")
		h.ok(tostring(why):find("Trop", 1, true), "raison claire")
		now += 2
		h.ok(net:Handle(a, "GetState"), "après une pause, de nouveau accepté")
	end)

	h:test("S10. Studio d'office : le premier libre, une seule fois, raisons claires sinon", function()
		local e = setup({ count = 3 })
		local a, b, c, d, f = e.join(1, "Ana"), e.join(2, "Bob"), e.join(3, "Cid"), e.join(4, "Dan"), e.join(5, "Eve")
		h.eq(e.studios:ClaimFree(a), 1)
		h.eq(e.studios:ClaimFree(a), 1, "déjà directrice")
		e.studios:Invite(a, 2)
		e.studios:RespondInvite(b, true)
		local index, why, code = e.studios:ClaimFree(b)
		h.eq(index, nil)
		h.eq(code, "member")
		h.eq(why, "Tu fais partie d'un autre studio. Le quitter pour créer le tien ?")
		h.eq(e.studios:ClaimFree(c), 2)
		h.eq(e.studios:ClaimFree(d), 3)
		index, why, code = e.studios:ClaimFree(f)
		h.eq(index, nil)
		h.eq(code, "full")
		h.eq(why, "Tous les studios sont pris sur ce serveur. Joue aux jeux des autres en attendant !")
		e.leaveServer(c)
		h.eq(e.studios:ClaimFree(f), 2, "la place libérée")
	end)

	return h
end
