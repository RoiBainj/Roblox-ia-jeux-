--!nonstrict
--[[
	CityTests — Developer City (étapes 1 à 4) : géométrie, contenu des studios, AI CORE MARKET,
	transport rapide, points d'arrivée dégagés, budget d'objets.
	La ville complète (12 studios) est construite une fois dans un dossier jetable.
]]

local TestHarness = require(script.Parent.TestHarness)
local HubManager = require(script.Parent.Parent.World.HubManager)
local City = script.Parent.Parent.World.City
local Layout = require(City.CityLayout)
local TransportService = require(City.TransportService)
local Attractions = require(City.Attractions)
local Landscape = require(City.Landscape)
local NeoMeshData = require(City.NeoMeshData)
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local InteriorLayout = require(Shared:WaitForChild("InteriorLayout"))
local Config = require(Shared:WaitForChild("Config"))
local Catalog = require(Shared:WaitForChild("CityCatalog"))

local function count(root, pred)
	local n = 0
	for _, d in ipairs(root:GetDescendants()) do
		if pred(d) then
			n += 1
		end
	end
	return n
end

local function withCity(fn)
	local parent = Instance.new("Folder")
	parent.Name = "AI_CORE_CityTest"
	parent.Parent = workspace
	local config = table.clone(Config)
	config.HubBaseCount = 12
	local hub = HubManager.new({ config = config, parent = parent })
	local ok, err = pcall(function()
		fn(hub, hub:Build())
	end)
	hub:Destroy()
	parent:Destroy()
	if not ok then
		error(err, 0)
	end
end

-- Aucune pièce solide (hors sols) dans le volume d'un personnage debout à `cf`.
local function clear(folder, cf)
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { folder }
	local hits = workspace:GetPartBoundsInBox(cf, Vector3.new(2, 4, 2), params)
	local blocking = {}
	for _, p in ipairs(hits) do
		if p.CanCollide then
			blocking[#blocking + 1] = p:GetFullName()
		end
	end
	return #blocking == 0, table.concat(blocking, ", ")
end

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

return function()
	local h = TestHarness.new("CityTests")

	h:test("C1. 12 studios espacés de 30° exactement, tournés vers le Market", function()
		withCity(function(_, folder)
			for i = 1, 12 do
				local base = folder:FindFirstChild("Base_" .. i)
				h.ok(base, "base " .. i)
				local pivot = base:GetPivot()
				local a = math.deg(math.atan2(pivot.Position.X, -pivot.Position.Z)) % 360
				local expected = (i - 1) * 30
				h.ok(
					math.abs(a - expected) < 0.01 or math.abs(a - expected - 360) < 0.01,
					("studio %d à %d° (mesuré %.3f)"):format(i, expected, a)
				)
				h.ok(math.abs(pivot.Position.Magnitude - Layout.STUDIO_RADIUS) < 0.01, "rayon du studio " .. i)
				local toCenter = (-pivot.Position).Unit
				h.ok(pivot.LookVector:Dot(toCenter) > 0.999, "studio " .. i .. " face au centre")
			end
		end)
	end)

	h:test("C2. Chaque studio est complet et utilisable", function()
		withCity(function(hub, folder)
			for i = 1, 12 do
				local base = folder:FindFirstChild("Base_" .. i)
				h.ok(base.Desk:FindFirstChild("StudioPrompt"), "poste principal " .. i)
				local stations = 0
				for _, c in ipairs(base:GetChildren()) do
					if c.Name == "Workstation" and c:FindFirstChild("StudioPrompt") then
						stations += 1
					end
				end
				h.eq(stations, 6, "6 postes de travail interactifs, studio " .. i)
				for _, name in ipairs({
					"Floor",
					"WallBack",
					"Facade",
					"Roof",
					"Mezzanine",
					"Stairs",
					"DevScreen",
					"Sign",
					"Pylon",
					"StatsPanel",
					"ShowcaseScreen",
					"CustomArea",
					"TransitPad",
					"Plot",
				}) do
					h.ok(base:FindFirstChild(name), ("%s présent, studio %d"):format(name, i))
				end
				h.ok(base.PlayPad:FindFirstChild("PlayPrompt"), "dalle Jouer " .. i)
				-- zone de jeux habillée : portique côté centre-ville, décor hors de l'emprise du jeu
				local decor = base:FindFirstChild("PlotDecor")
				h.ok(decor and decor:FindFirstChild("GateBeam"), "portique de la zone " .. i)
				local plotPos = base.Plot.Position
				h.ok(
					decor.GateBeam.Position.Magnitude < plotPos.Magnitude,
					"portique tourné vers le centre, zone " .. i
				)
				local half = Config.HubMaxMapSize / 2
				for _, d in ipairs(decor:GetChildren()) do
					if
						d:IsA("BasePart") and (d.Name == "Curb" or d.Name == "GatePillar" or d.Name == "CornerTower")
					then
						local rel = d.Position - plotPos
						h.ok(
							math.max(math.abs(rel.X), math.abs(rel.Z)) > half,
							("%s hors de l'emprise du jeu, zone %d"):format(d.Name, i)
						)
					end
				end
				h.eq(base.Sign.Label.Text.Text, Layout.studioName(i), "enseigne " .. i)
				local transit = 0
				for _, p in ipairs(base.TransitPad:GetChildren()) do
					if p:IsA("ProximityPrompt") and p:GetAttribute("AIC_Action") == "Transit" then
						transit += 1
					end
				end
				h.eq(transit, 3, "3 destinations au quai du studio " .. i)
			end
			-- panneaux : place libre puis propriétaire
			local stats = folder.Base_1.StatsPanel.Board.Frame
			h.ok(stats.Line1.Text:find("libre", 1, true), "statistiques : place libre")
			hub:Assign(fakePlayer(77))
			h.ok(
				stats.Line1.Text:find("Joueur77", 1, true) or stats.Line1.Text:find("Directeur", 1, true),
				"statistiques : directeur affiché"
			)
			h.eq(folder.Base_1.Desk.StudioPrompt:GetAttribute("AIC_Owner"), 77, "propriétaire sur le poste principal")
			for _, c in ipairs(folder.Base_1:GetChildren()) do
				if c.Name == "Workstation" then
					h.eq(c.StudioPrompt:GetAttribute("AIC_Owner"), 77, "propriétaire sur chaque poste")
				end
			end
			hub:SetStudioStats(1, { games = 2 })
			h.ok(stats.Line4.Text:find("2", 1, true), "statistiques mises à jour (jeux créés)")
		end)
	end)

	h:test("C3. AI CORE MARKET : 12 entrées, noyau, 6 départements complets, 12 quais", function()
		withCity(function(_, folder)
			local market = folder:FindFirstChild("AI_CORE_Market")
			h.ok(market, "Market")
			h.eq(
				count(market.Building, function(d)
					return d.Name == "Awning"
				end),
				12,
				"12 entrées"
			)
			h.ok(market:FindFirstChild("HoloCore"), "noyau holographique")
			h.ok(market.HoloCore.CoreShell.Size.X >= 170, "noyau d'au moins 170 studs")
			h.ok(market.HoloCore:FindFirstChild("HoloLogo"), "logo holographique")
			h.eq(
				count(market.PlazaFX, function(d)
					return d.Name == "Searchlight"
				end),
				8,
				"8 projecteurs"
			)
			local styles = {}
			for i = 1, 12 do
				local style = folder:FindFirstChild("Base_" .. i):GetAttribute("AIC_StudioStyle")
				h.eq(style, Layout.studioStyle(i), "style du studio " .. i)
				styles[style] = true
			end
			h.ok(styles.Tower and styles.Dome and styles.Twin and styles.Spire, "4 silhouettes de studios")
			h.eq(market.HoloCore.ModelStreamingMode, Enum.ModelStreamingMode.Persistent, "noyau toujours chargé")
			for _, info in ipairs(Layout.DEPARTMENTS) do
				local dept = market:FindFirstChild("Dept_" .. info.id)
				h.ok(dept, "département " .. info.id)
				h.ok(dept:FindFirstChild("DeptSign"), "enseigne " .. info.id)
				local vendor = dept:FindFirstChild("Vendor")
				h.ok(vendor and vendor:FindFirstChildOfClass("Humanoid"), "vendeur " .. info.id)
				h.ok(dept:FindFirstChild("Counter"), "comptoir " .. info.id)
			end
			local models = {}
			for _, d in ipairs(market.Dept_AIToolShop:GetDescendants()) do
				if d:GetAttribute("AIC_ModelId") then
					models[d:GetAttribute("AIC_ModelId")] = true
				end
			end
			for _, model in ipairs(Catalog.Models) do
				h.ok(models[model.id], "modèle IA exposé : " .. model.name)
			end
			h.eq(
				count(market.Dept_HardwareShop, function(d)
					return d:IsA("BasePart") and d:GetAttribute("AIC_HardwareId") ~= nil
				end),
				5,
				"5 PC exposés"
			)
			h.eq(
				count(market.Dept_ModelMarket, function(d)
					return d.Name == "Preview"
				end),
				#Catalog.Themes,
				"une maquette par décor"
			)
			for i = 1, 12 do
				local pad = market.TransitHub:FindFirstChild("HubPad_" .. i)
				h.ok(pad and pad:FindFirstChild("TransitPrompt"), "quai vers le studio " .. i)
				h.eq(pad.TransitPrompt:GetAttribute("AIC_To"), i, "destination du quai " .. i)
			end
		end)
	end)

	h:test("C4. Les stands laissent libres les allées et les couloirs du Market", function()
		local margin = Layout.AISLE_HALF_WIDTH + 2.5 -- demi-largeur d'allée + demi-largeur de stand
		for i, s in ipairs(Layout.STAND_SLOTS) do
			local r, delta = s[1], math.rad(math.abs(s[2]))
			h.ok(r * math.sin(delta) >= margin, ("stand %d hors de l'allée centrale"):format(i))
			h.ok(r * math.sin(math.rad(30) - delta) >= margin - 1.5, ("stand %d hors du couloir"):format(i))
			h.ok(r + 4 < Layout.MARKET_RADIUS, ("stand %d à l'intérieur du bâtiment"):format(i))
		end
	end)

	h:test("C5. Points d'arrivée et d'apparition dégagés", function()
		withCity(function(hub, folder)
			for i = 1, 12 do
				local ok, why = clear(folder, Layout.studioArrival(i, 12))
				h.ok(ok, ("arrivée du studio %d dégagée %s"):format(i, why))
				ok, why = clear(folder, Layout.marketArrival(i, 12))
				h.ok(ok, ("arrivée %d dans le Market dégagée %s"):format(i, why))
			end
			local ok, why = clear(folder, CFrame.new(Layout.SPAWN_POSITION + Vector3.new(0, 3.5, 0)))
			h.ok(ok, "point d'apparition dégagé " .. why)
			h.ok(
				(hub:GetReturnCFrame(nil).Position - Layout.SPAWN_POSITION).Magnitude < 5,
				"retour par défaut sur l'esplanade"
			)
		end)
	end)

	h:test("C6. Transport rapide : destinations calculées par le serveur, délai entre deux trajets", function()
		local now = 100
		local transport = TransportService.new({
			count = 12,
			clock = function()
				return now
			end,
		})
		local function prompt(attrs)
			local p = Instance.new("ProximityPrompt")
			for k, v in pairs(attrs) do
				p:SetAttribute(k, v)
			end
			return p
		end
		local next12 = transport:Resolve(prompt({ AIC_Target = "Next", AIC_From = 12 }))
		h.ok(
			(next12.Position - Layout.studioArrival(1, 12).Position).Magnitude < 0.01,
			"studio suivant du 12 = studio 1"
		)
		local prev1 = transport:Resolve(prompt({ AIC_Target = "Prev", AIC_From = 1 }))
		h.ok(
			(prev1.Position - Layout.studioArrival(12, 12).Position).Magnitude < 0.01,
			"studio précédent du 1 = studio 12"
		)
		h.ok(
			transport:Resolve(prompt({ AIC_Target = "Market", AIC_From = 4 })).Position.Magnitude < Layout.MARKET_RADIUS,
			"Market : arrivée dans le bâtiment"
		)
		h.eq(transport:Resolve(prompt({ AIC_Target = "Studio", AIC_To = 13 })), nil, "studio inexistant refusé")
		h.eq(transport:Resolve(prompt({ AIC_Target = "Ailleurs" })), nil, "cible inconnue refusée")

		-- trajet réel d'un personnage simulé
		local character = Instance.new("Model")
		local root = Instance.new("Part")
		root.Name = "HumanoidRootPart"
		root.Anchored = true
		root.Parent = character
		character.PrimaryPart = root
		Instance.new("Humanoid").Parent = character
		character.Parent = workspace
		local player = fakePlayer(5)
		player.Character = character
		local target = prompt({ AIC_Target = "Studio", AIC_To = 7 })
		h.ok(transport:Travel(player, target), "trajet accepté")
		h.ok((root.Position - Layout.studioArrival(7, 12).Position).Magnitude < 0.5, "personnage devant le studio 7")
		local ok, why = transport:Travel(player, target)
		h.eq(ok, false, "deuxième trajet immédiat refusé")
		h.ok(type(why) == "string", "raison donnée")
		now += 2
		h.ok(
			transport:Travel(player, prompt({ AIC_Target = "Market", AIC_From = 7 })),
			"trajet accepté après le délai"
		)
		character:Destroy()
	end)

	h:test("C7. Aucun script dans la ville, budget d'objets et de lumières respecté", function()
		withCity(function(_, folder)
			h.eq(
				count(folder, function(d)
					return d:IsA("LuaSourceContainer")
				end),
				0,
				"aucun script"
			)
			local parts = count(folder, function(d)
				return d:IsA("BasePart")
			end)
			local lights = count(folder, function(d)
				return d:IsA("Light")
			end)
			print(("[CityTests] ville : %d pièces, %d lumières"):format(parts, lights))
			h.ok(parts < 9000, ("budget de pièces (%d < 9000)"):format(parts))
			h.ok(lights <= 80, ("budget de lumières (%d <= 80)"):format(lights))
		end)
	end)

	h:test("C8. Tremplins, spectacle et visite : décor posé, points de chute dégagés, délai respecté", function()
		withCity(function(_, folder)
			local pads = {}
			for _, d in ipairs(folder.Attractions:GetDescendants()) do
				if d.Name == "PadPlate" then
					table.insert(pads, d)
				end
			end
			h.eq(#pads, 12, "tremplins")
			for _, pad in ipairs(pads) do
				local goal = pad:GetAttribute("AIC_To")
				h.eq(typeof(goal), "Vector3", "destination")
				local free, what = clear(folder, CFrame.new(goal + Vector3.new(0, 3.5, 0)))
				h.ok(free, "point de chute encombré : " .. what)
				for _, other in ipairs(pads) do
					h.ok((other.Position - goal).Magnitude > 7, "un tremplin ne retombe pas sur un autre")
				end
			end
			h.ok(folder.Attractions.ShowKiosk.KioskStem:FindFirstChild("ShowPrompt"), "borne du spectacle")
			h.ok(folder.Attractions.TourKiosk.KioskStem:FindFirstChild("TourPrompt"), "borne de la visite")
		end)
		local lighting = Instance.new("Folder")
		h.eq((Attractions.trigger(1000, lighting)), true, "premier spectacle")
		local again, wait = Attractions.trigger(1010, lighting)
		h.eq(again, false, "spectacle déjà lancé")
		h.eq(wait, Attractions.SHOW_COOLDOWN - 10, "attente restante")
		h.eq(lighting:GetAttribute("AIC_ShowStart"), 1000, "départ inchangé")
		h.eq((Attractions.trigger(1000 + Attractions.SHOW_COOLDOWN, lighting)), true, "spectacle suivant")
	end)

	h:test("C9. Le relief ne recouvre ni les sols construits ni l'esplanade, et descend vers l'eau", function()
		withCity(function(_, folder)
			local dist = Landscape.heights(folder)
			local checked = 0
			for _, d in ipairs(folder:GetDescendants()) do
				if d:IsA("BasePart") and (d.Name == "PlotPath" or d.Name == "Plot" or d.Name == "Promenade") then
					for _, u in ipairs({ -0.4, 0, 0.4 }) do
						local at = d.CFrame:PointToWorldSpace(Vector3.new(0, 0, u * d.Size.Z))
						local y = Landscape.at(dist, at.X, at.Z)
						if y then
							checked += 1
							h.ok(y < 0, ("%s recouvert (%.1f) en %s"):format(d.Name, y, tostring(at)))
						end
					end
				end
			end
			h.ok(checked > 60, "sols contrôlés : " .. checked)
			h.eq(Landscape.at(dist, 0, 100), nil, "vide sous l'esplanade (reflets)")
			h.ok(Landscape.at(dist, 0, 620 + 70) < Landscape.WATER_Y, "fond marin")
		end)
	end)

	h:test("C11. Intérieur : 7 bureaux numérotés à leur place, 4 zones, plus d'ancien mobilier", function()
		withCity(function(_, folder)
			for i = 1, 12 do
				local base = folder:FindFirstChild("Base_" .. i)
				local cf = base:GetPivot()
				local seen = {}
				for _, d in ipairs(base:GetChildren()) do
					local n = d:GetAttribute("AIC_DeskIndex")
					if n then
						h.ok(not seen[n], ("bureau %d en double, studio %d"):format(n, i))
						seen[n] = true
						local place = cf * InteriorLayout.DESKS[n]
						local flat = (d.Position - place.Position) * Vector3.new(1, 0, 1)
						h.ok(flat.Magnitude < 0.05, ("bureau %d à sa place, studio %d"):format(n, i))
						h.ok(d.CFrame.LookVector:Dot(place.LookVector) > 0.999, "bureau bien tourné")
						h.eq(d.Name, n == 1 and "Desk" or "Workstation", "nom du bureau " .. n)
						h.eq(d.PCSeat:GetAttribute("AIC_Main"), n == 1, "siège principal " .. n)
						h.ok(d:FindFirstChild("PCScreen"), "cible de la caméra " .. n)
					end
				end
				h.eq(#seen, 7, "7 bureaux, studio " .. i)
				local zones = {}
				for _, d in ipairs(base:GetChildren()) do
					if d.Name == "InteriorAnchor" then
						zones[d:GetAttribute("AIC_Zone")] = true
					end
				end
				h.ok(zones.Heart and zones.Server and zones.Trophies and zones.Lounge, "4 zones, studio " .. i)
				for _, old in ipairs({ "MeetingHolo", "Sofa", "TableBase", "TierScreen", "Monitor" }) do
					h.eq(base:FindFirstChild(old, true), nil, old .. " retiré, studio " .. i)
				end
			end
		end)
	end)

	h:test("C12. De la porte à chaque siège, à la salle serveur et à l'escalier : chemin libre", function()
		withCity(function(_, folder)
			local base = folder.Base_1
			local cf = base:GetPivot()
			local params = OverlapParams.new()
			params.FilterType = Enum.RaycastFilterType.Include
			params.FilterDescendantsInstances = { base }
			-- personnage de 4 studs de large, au-dessus des bordures que l'on enjambe
			local function free(x, z, y)
				for _, p in
					ipairs(workspace:GetPartBoundsInBox(cf * CFrame.new(x, y or 3.6, z), Vector3.new(4, 4, 4), params))
				do
					if p.CanCollide then
						return false
					end
				end
				return true
			end
			local reached, queue = { ["0,-7"] = true }, { { 0, -7 } }
			local head = 1
			while queue[head] do
				local x, z = queue[head][1], queue[head][2]
				head += 1
				for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
					local nx, nz = x + d[1], z + d[2]
					local key = nx .. "," .. nz
					if not reached[key] and math.abs(nx) <= 30 and nz >= -9 and nz <= 32 and free(nx, nz) then
						reached[key] = true
						queue[#queue + 1] = { nx, nz }
					end
				end
			end
			local function near(name, pos)
				for dx = -1, 1 do
					for dz = -1, 1 do
						if reached[(math.round(pos.X) + dx) .. "," .. (math.round(pos.Z) + dz)] then
							return
						end
					end
				end
				h.ok(false, name .. " inaccessible")
			end
			for n, desk in ipairs(InteriorLayout.DESKS) do
				near("siège " .. n, (desk * CFrame.new(0, 0, -4.6)).Position)
			end
			near("salle serveur", Vector3.new(-22, 0, 22))
			near("escalier", Vector3.new(-21, 0, -7))
			h.ok(free(-27, 13, InteriorLayout.MEZZANINE_Y + 3), "haut de l'escalier dégagé")
		end)
	end)

	h:test("C10. Tous les maillages « Lotus » ont un identifiant et des dimensions", function()
		local kinds = 0
		for kind, data in pairs(NeoMeshData) do
			kinds += 1
			h.ok(data.id > 0, kind .. " : identifiant")
			for piece, box in pairs(data.pieces) do
				h.ok(box.size.Magnitude > 0, piece .. " : taille")
			end
		end
		h.ok(kinds >= 37, "maillages : " .. kinds)
	end)

	return h
end
