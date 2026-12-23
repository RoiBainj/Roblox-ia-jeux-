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

	return T
end
