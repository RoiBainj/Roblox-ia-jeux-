--!nonstrict
--[[
	InteriorDresser — habille l'intérieur d'un studio sur l'appareil du joueur : thème, pièce centrale,
	salon, trophées, salle serveur, postes équipés et hologrammes. Purement visuel : rien n'est décidé ici.

	Le mobilier simple du serveur (attribut AIC_Plain) est caché pendant l'habillage et rendu ensuite.

		local h = InteriorDresser.mount(base, themeIndex, templates, { calm, light, parent, cf })
		h:SetRoom(gear)            niveau de la salle (PC du directeur) et matériel en salle serveur
		h:SetDesk(i, gear, name, other)   poste i équipé, au nom de son occupant ; other : celui d'un autre
		                                  joueur, aux petits objets simplifiés sur téléphone
		h:SetGhosts(i, ids)        articles non achetés, en hologramme avec leur prix
		h:SetHeart(info)           { name, theme, visits } du jeu posé ; nil = pas encore de jeu
		h:SetTrophies(stats)       { published, visits, level } ; une valeur inconnue n'est pas affichée
		h:Materialize(i, ids)      fait apparaître les articles ids du poste i en 1,2 s (rien si calm)
		h:Step(dt)                 animations (sans effet si calm)
		h:Destroy()
]]

local Shared = script.Parent
local GearModels = require(Shared:WaitForChild("GearModels"))
local InteriorDecor = require(Shared:WaitForChild("InteriorDecor"))
local InteriorThemes = require(Shared:WaitForChild("InteriorThemes"))
local StudioGear = require(Shared:WaitForChild("StudioGear"))
local CityLayout = require(Shared:WaitForChild("CityLayout"))
local Catalog = require(Shared:WaitForChild("CityCatalog"))
local L = require(Shared:WaitForChild("InteriorLayout"))

local M = Enum.Material
local V, CF = Vector3.new, CFrame.new
local rgb, rad = Color3.fromRGB, math.rad
local WHITE, DARK, METAL = rgb(212, 216, 226), rgb(18, 22, 34), rgb(150, 160, 178)
local MEZ = L.MEZZANINE_Y
local NIGHT = rgb(40, 46, 66)

local InteriorDresser = {}
local Handle = {}
Handle.__index = Handle

local mounted = setmetatable({}, { __mode = "k" }) -- [base] = habillage en place

-- ------------------------------------------------------------------ outils

local function group(self, name)
	local old = self.groups[name]
	if old then
		self:_drop(name)
	end
	local g = Instance.new("Model")
	g.Name = name
	self.groups[name] = g
	return g
end

function Handle:_drop(name)
	local g = self.groups[name]
	if not g then
		return
	end
	self.groups[name] = nil
	for part in pairs(self.moving) do
		if part:IsDescendantOf(g) then
			self.moving[part] = nil
		end
	end
	g:Destroy()
end

-- Pièce simple, dans le repère du studio.
function Handle:_part(parent, size, cf, color, material, props)
	props = props or {}
	local p = GearModels.frozen(Instance.new(props.ClassName or "Part"))
	p.Name = props.Name or "Decor"
	p.Size = size
	p.CFrame = self.cf * cf
	p.Color = material == M.Neon and color:Lerp(NIGHT, 0.32) or color -- néon adouci : le halo fait le reste
	p.Material = material or M.SmoothPlastic
	for k, v in pairs(props) do
		if k ~= "ClassName" and k ~= "Name" then
			p[k] = v
		end
	end
	p.Parent = parent
	return p
end

function Handle:_draw(parent)
	return function(...)
		return self:_part(parent, ...)
	end
end

-- Décor Blender ; ses pièces mobiles (_spinN_, _floatN_, _pulse_) rejoignent les animations.
function Handle:_place(parent, kind, cf, opts)
	local at = self.cf * cf
	local model = GearModels.place(parent, kind, at, self.neon, self.templates, opts)
	for _, p in ipairs(model:GetChildren()) do
		local spin = string.match(p.Name, "_spin(%d)_")
		local float = string.match(p.Name, "_float(%d)_")
		if spin or float or string.find(p.Name, "_pulse_", 1, true) then
			self.moving[p] = {
				at = at,
				offset = at:ToObjectSpace(p.CFrame),
				spin = spin and tonumber(spin),
				float = float and tonumber(float),
				pulse = not spin and not float,
				size = p.Size,
			}
		end
	end
	return model
end

-- Volume invisible : on ne traverse pas un meuble que le serveur ne connaît pas.
function Handle:_solid(parent, size, cf)
	self:_part(parent, size, cf, DARK, nil, { Name = "Solid", Transparency = 1, CanCollide = true })
end

local function label(parent, text, font, color, size, position)
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Font = font
	t.Text = text
	t.TextColor3 = color
	t.TextScaled = true
	t.Size = size
	t.Position = position or UDim2.new()
	t.Parent = parent
	return t
end

local function board(part, ppu)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = ppu
	gui.LightInfluence = 0
	gui.MaxDistance = 90
	gui.Parent = part
	return gui
end

-- 12345 → « 12 345 »
local function digits(n)
	local s = string.reverse(tostring(math.floor(n)))
	return (string.gsub(string.reverse((string.gsub(s, "(%d%d%d)", "%1 "))), "^ ", ""))
end

-- ------------------------------------------------------------------ décor fixe du thème

local PLANTS = { -- { x, étage, z }
	{ 28, L.FLOOR, 6 },
	{ -14, L.FLOOR, -7.4 },
	{ 28.4, MEZ, 12.6 },
	{ -5, MEZ, 12.6 },
	{ 28.6, MEZ, 30.6 },
	{ 8.6, L.FLOOR, -7.6 },
	{ -1.4, MEZ, 30.6 },
	{ 28.4, L.FLOOR, -8 },
}

local function scenery(self)
	local g, theme, accent = group(self, "Scenery"), self.theme, self.accent
	local draw = self:_draw(g)
	InteriorDecor.floor(draw, theme, accent, self.light)
	InteriorDecor.wall(draw, theme, accent, self.light)
	InteriorDecor.ceiling(draw, theme, accent, self.light)

	-- mezzanine : tapis à la couleur du thème et liseré
	local mid = (L.MEZZANINE_Z + L.BACK) / 2
	draw(
		V(L.HALF_WIDTH * 2 - 1.4, 0.05, L.BACK - L.MEZZANINE_Z - 1.2),
		CF(0, MEZ + 0.03, mid),
		theme.floor.color:Lerp(theme.wall.color, 0.25),
		theme.floor.material
	)

	-- pièce centrale
	self:_place(g, "HeartPlinth", L.HEART)
	self:_place(g, theme.core, L.HEART * CF(0, 2.05, 0))
	self:_place(g, "ServerGlass", L.SERVER_ROOM)
	if not self.light then
		self:_place(g, "RoomRib", CF(0, 0, -8.6))
		self:_place(g, "RoomRib", CF(0, 0, 9))
	end

	-- salon et réunion
	self:_place(g, "StudioSofa", L.LOUNGE * CF(0, 0, 0.6))
	self:_place(g, "StudioTable", L.TABLE)
	self:_place(g, "StudioShelf", CF(-13, MEZ, 32))
	self:_solid(g, V(16.2, 9, 1.4), CF(-13, MEZ + 4.5, 32))
	local side = CFrame.Angles(0, -math.pi / 2, 0) -- regarde +X
	for i, kind in ipairs({ "StudioArcade", "StudioVending" }) do
		local at = CF(-29, MEZ, 17 + i * 5) * side
		self:_place(g, kind, at)
		self:_solid(g, V(3, 6.4, 2.6), at * CF(0, 3.2, 0))
	end

	-- plantes du thème
	for i = 1, math.min(theme.plants, self.light and 3 or #PLANTS) do
		local p = PLANTS[i]
		local at = CF(p[1], p[2], p[3])
		self:_part(g, V(1.3, 2.2, 2.2), at * CF(0, 0.65, 0) * CFrame.Angles(0, 0, rad(90)), WHITE, nil, {
			Shape = Enum.PartType.Cylinder,
		})
		if self.templates and self.templates:FindFirstChild("TreeSpire") then
			self:_place(
				g,
				i % 2 == 1 and "TreeSpire" or "Flowers",
				at * CF(0, 1.2, 0),
				{ scale = i % 2 == 1 and 0.36 or 0.42 }
			)
		end
	end

	-- 4 lumières au plus ici, la salle en ajoute une ou deux
	for _, l in ipairs({
		{ L.HEART.Position + V(0, 9, 0), theme.floor.second, 26, 1.1 },
		{ V(16, 11, 0), rgb(255, 240, 222), 24, 0.9 },
	}) do
		local holder = self:_part(g, Vector3.one, CF(l[1]), DARK, nil, { Name = "Light", Transparency = 1 })
		local light = Instance.new("PointLight")
		light.Color, light.Range, light.Brightness = l[2]:Lerp(Color3.new(1, 1, 1), 0.35), l[3], l[4]
		light.Shadows = false
		light.Parent = holder
	end
	g.Parent = self.folder
end

-- ------------------------------------------------------------------ niveaux de la salle

local levels = {}

levels[1] = function(self, g)
	for _, x in ipairs({ -13, 14 }) do
		self:_part(g, V(9, 0.16, 0.7), CF(x, 24.6, 1), rgb(238, 240, 250), M.Neon)
		self:_part(g, V(9.6, 0.4, 1.1), CF(x, 24.9, 1), WHITE)
	end
end

levels[2] = function(self, g)
	local x0, x1, z0, z1, y = -L.HALF_WIDTH + 1.1, L.HALF_WIDTH - 1.1, L.FRONT + 1.2, L.BACK - 1.2, L.FLOOR + 0.13
	for _, s in ipairs({
		{ V(0.22, 0.06, z1 - z0), CF(x0, y, (z0 + z1) / 2) },
		{ V(0.22, 0.06, z1 - z0), CF(x1, y, (z0 + z1) / 2) },
		{ V(x1 - x0, 0.06, 0.22), CF(0, y, z1) },
		{ V(0.22, 0.06, 6), CF(-4.6, y, -6) },
		{ V(0.22, 0.06, 6), CF(4.6, y, -6) },
		{ V(L.HALF_WIDTH * 2 - 16, 0.06, 0.22), CF(8, y, 10.4) },
	}) do
		self:_part(g, s[1], s[2], self.glow, M.Neon)
	end
end

-- écran mural : courbes dessinées avec quelques barres
local function wallScreen(self, g, cf, seed)
	self:_part(g, V(10, 5.4, 0.3), cf, WHITE)
	self:_part(g, V(9.5, 4.9, 0.1), cf * CF(0, 0, -0.18), DARK, M.Glass, { Reflectance = 0.08 })
	local rng = Random.new(seed)
	for i = 0, 8 do
		local h = rng:NextNumber(0.6, 3.4)
		local c = i % 4 == 0 and self.theme.floor.second or self.glow
		self:_part(g, V(0.5, h, 0.06), cf * CF(-3.6 + i * 0.9, -2 + h / 2, -0.25), c, M.Neon)
	end
end

levels[3] = function(self, g)
	self:_place(g, "RoomRing", CF(L.HEART.X, 21.5, L.HEART.Z))
	wallScreen(self, g, CF(30.1, 19.4, -1) * CFrame.Angles(0, rad(90), 0), 3)
	wallScreen(self, g, CF(-30.1, 21, -1) * CFrame.Angles(0, rad(-90), 0), 5)
end

levels[4] = function(self, g)
	local y = L.FLOOR + 0.14
	for i, desk in ipairs(L.DESKS) do
		-- du bureau vers l'allée, puis vers le cœur
		local a = (desk * CF(0, 0, i == 1 and 1.8 or -5.6)).Position
		local b = V(L.HEART.X, 0, a.Z)
		if i > 1 then
			b = V(L.HEART.X, 0, 10.8)
		end
		local points = { V(a.X, y, a.Z), V(a.X, y, b.Z), V(b.X, y, b.Z), V(b.X, y, L.HEART.Z) }
		local path, length = {}, 0
		for j = 1, #points - 1 do
			local d = (points[j + 1] - points[j]).Magnitude
			if d > 0.2 then
				local mid = (points[j] + points[j + 1]) / 2
				self:_part(
					g,
					V(0.12, 0.05, d),
					CFrame.lookAt(mid, points[j + 1]),
					self.glow,
					M.Neon,
					{ Transparency = 0.35 }
				)
				table.insert(path, { from = points[j], to = points[j + 1], length = d })
				length += d
			end
		end
		if not self.calm then
			local p = self:_part(g, V(0.4, 0.2, 1.2), CF(points[1]), self.theme.floor.second, M.Neon, { Name = "Flow" })
			self.moving[p] = { path = path, length = length, start = i / #L.DESKS }
		end
	end
end

local COLUMN = V(-14.5, L.FLOOR, 1.5)

levels[5] = function(self, g)
	local up = CFrame.Angles(0, 0, rad(90))
	local round = { Shape = Enum.PartType.Cylinder }
	local h = 26.6
	for _, y in ipairs({ 0.6, h - 0.6 }) do
		self:_part(g, V(1.2, 4.4, 4.4), CF(COLUMN + V(0, y, 0)) * up, WHITE, nil, round)
		self:_part(g, V(0.2, 4.5, 4.5), CF(COLUMN + V(0, y, 0)) * up, self.glow, M.Neon, round)
	end
	self:_part(g, V(h - 2, 3.4, 3.4), CF(COLUMN + V(0, h / 2, 0)) * up, rgb(206, 230, 250), nil, {
		Shape = Enum.PartType.Cylinder,
		Transparency = 0.76,
		Reflectance = 0.1,
	})
	self:_part(g, V(h - 2, 0.9, 0.9), CF(COLUMN + V(0, h / 2, 0)) * up, DARK, M.Metal, round)
	for i = 0, 11 do -- cartes empilées en spirale
		local color = i % 3 == 0 and self.theme.floor.second or self.glow
		local p = self:_part(
			g,
			V(2.7, 0.24, 1),
			CF(COLUMN + V(0, 2.6 + i * 2, 0)) * CFrame.Angles(0, i * 0.52, 0),
			color,
			M.Neon
		)
		self.moving[p] = {
			at = self.cf * CF(COLUMN),
			offset = (self.cf * CF(COLUMN)):ToObjectSpace(p.CFrame),
			spin = 1,
			size = p.Size,
		}
	end
	-- liaisons avec le cœur : au sol et au plafond
	local heart = V(L.HEART.X, 0, L.HEART.Z)
	for _, link in ipairs({ { L.FLOOR + 0.3, 4.2 }, { 21.5, 7.4 } }) do
		local a, b = V(COLUMN.X, link[1], COLUMN.Z), V(heart.X, link[1], heart.Z)
		local dir = (b - a).Unit
		a, b = a + dir * 2, b - dir * link[2]
		self:_part(g, V(0.45, 0.35, (b - a).Magnitude), CFrame.lookAt((a + b) / 2, b), self.glow, M.Neon)
	end
	self:_solid(g, V(3.6, h, 3.6), CF(COLUMN + V(0, h / 2, 0)))
end

local SERVER_KINDS = { LiquidCooling = true, CPUQuantum = true, ServerRack = true }

function Handle:SetRoom(gear)
	for level = 1, #levels do
		local name = "Room" .. level
		if level <= gear.pc and not self.groups[name] then
			local g = group(self, name)
			levels[level](self, g)
			g.Parent = self.folder
		elseif level > gear.pc then
			self:_drop(name)
		end
	end
	for id in pairs(SERVER_KINDS) do
		local name = "Server" .. id
		if gear.items[id] and not self.groups[name] then
			local g = group(self, name)
			local slot = L.serverSlot(id)
			local model = GearModels.build(id, self.neon, self.templates)
			model:PivotTo(self.cf * slot)
			model.Parent = g
			self:_solid(g, V(3.8, 8, 3.4), slot * CF(0, 4, 0))
			g.Parent = self.folder
		elseif not gear.items[id] then
			self:_drop(name)
		end
	end
end

-- ------------------------------------------------------------------ postes et hologrammes

function Handle:SetDesk(i, gear, name, other)
	local desk = L.DESKS[i]
	local simple = self.light and other == true
	local key = StudioGear.encode(gear) .. "|" .. (name or "") .. (simple and "|simple" or "")
	if not desk or self.desks[i] == key then
		return
	end
	self.desks[i] = key
	local g = group(self, "Desk" .. i)
	local model = GearModels.desk(gear, self.neon, self.templates, simple)
	model:PivotTo(self.cf * desk)
	model.Parent = g
	if name and name ~= "" then
		local plate =
			self:_part(g, V(1.9, 0.42, 0.1), desk * CF(-2.5, 3.85, -1.3) * CFrame.Angles(rad(-14), 0, 0), WHITE, nil, {
				Name = "NamePlate",
			})
		label(
			board(plate, 60),
			name,
			Enum.Font.GothamBold,
			DARK,
			UDim2.fromScale(0.92, 0.8),
			UDim2.fromScale(0.04, 0.1)
		)
	end
	g.Parent = self.folder
end

local TOWER_LIFT = { LiquidCooling = 0, CPUQuantum = 0.65, GPUNova = 1.3 } -- étiquettes étagées

function Handle:SetGhosts(i, ids)
	local desk = L.DESKS[i]
	local key = table.concat(ids, ",")
	if not desk or (self.ghosts[i] or "") == key then
		return
	end
	self.ghosts[i] = key
	local name = "Ghosts" .. i
	self:_drop(name)
	if #ids == 0 then
		return
	end
	local g = group(self, name)
	for _, id in ipairs(ids) do
		local price = GearModels.priceOf(id)
		local slot = i == 1 and L.serverSlot(id)
		local model, at
		if slot then
			model = GearModels.build(id, self.neon, self.templates)
			model:PivotTo(self.cf * slot)
			at = self.cf * slot * V(0, 9.2, 0)
		else
			model = GearModels.onDesk(nil, id, self.accent, self.templates)
			local spot = desk
			if StudioGear.tierOf(id) then
				spot = desk * CF(2.3, 0, 0) -- à côté de la tour actuelle
			end
			model:PivotTo(self.cf * spot * GearModels.deskSpot(id))
			local lift = TOWER_LIFT[id]
			if lift then
				at = self.cf * desk * (GearModels.deskSpot(id) * V(0, 5.4 + lift, 0))
			end
		end
		GearModels.ghost(model, self.accent, price, at)
		model:SetAttribute("AIC_Item", id)
		model.Parent = g
	end
	g.Parent = self.folder
end

-- ------------------------------------------------------------------ cœur et trophées

local function themeName(id)
	for _, t in ipairs(Catalog.Themes) do
		if t.id == id then
			return t.name
		end
	end
	return nil
end

function Handle:SetHeart(info)
	local title, lines = "Crée ton premier jeu", {}
	if info and info.name and info.name ~= "" then
		title = info.name
		local decor = themeName(info.theme)
		if decor then
			table.insert(lines, "Décor : " .. decor)
		end
		if type(info.visits) == "number" then
			table.insert(lines, digits(info.visits) .. (info.visits > 1 and " visites" or " visite"))
		end
	end
	local detail = table.concat(lines, "  ·  ")
	local key = title .. "|" .. detail
	if self.heart == key then
		return
	end
	self.heart = key
	local g = group(self, "Heart")
	local holder = self:_part(g, Vector3.one, CF(L.HEART.X, 16.4, L.HEART.Z), DARK, nil, {
		Name = "HeartInfo",
		Transparency = 1,
	})
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(13, 3.6)
	gui.LightInfluence = 0
	gui.MaxDistance = 100
	gui.Adornee = holder
	label(gui, title, Enum.Font.GothamBlack, Color3.new(1, 1, 1), UDim2.fromScale(1, detail == "" and 0.7 or 0.58)).Name =
		"Title"
	if detail ~= "" then
		label(
			gui,
			detail,
			Enum.Font.GothamBold,
			self.accent:Lerp(Color3.new(1, 1, 1), 0.5),
			UDim2.fromScale(1, 0.32),
			UDim2.fromScale(0, 0.64)
		).Name =
			"Detail"
	end
	for _, t in ipairs(gui:GetChildren()) do
		local stroke = Instance.new("UIStroke")
		stroke.Color, stroke.Thickness, stroke.Transparency = DARK, 2, 0.25
		stroke.Parent = t
	end
	gui.Parent = holder
	g.Parent = self.folder
end

function Handle:SetTrophies(stats)
	local cards = {}
	for _, c in ipairs({ { "published", "JEUX PUBLIÉS" }, { "visits", "VISITES" }, { "level", "NIVEAU" } }) do
		if type(stats[c[1]]) == "number" then
			table.insert(cards, { digits(stats[c[1]]), c[2], stats[c[1]] })
		end
	end
	local key = ""
	for _, c in ipairs(cards) do
		key ..= c[1] .. c[2]
	end
	if self.trophies == key then
		return
	end
	self.trophies = key
	local g, wall = group(self, "Trophies"), L.TROPHIES
	self:_part(g, V(17, 9.6, 0.3), wall * CF(0, 6.2, 0), DARK, nil, { Reflectance = 0.04 })
	self:_part(g, V(17, 0.18, 0.5), wall * CF(0, 11.1, -0.1), self.glow, M.Neon)
	self:_part(g, V(16, 0.3, 1.4), wall * CF(0, 2.8, -0.8), WHITE)
	for i, c in ipairs(cards) do
		local x = (i - (#cards + 1) / 2) * 5.2
		local card = self:_part(g, V(4.6, 4, 0.16), wall * CF(x, 8.4, -0.25), DARK:Lerp(self.accent, 0.12))
		local gui = board(card, 40)
		label(
			gui,
			c[1],
			Enum.Font.GothamBlack,
			Color3.new(1, 1, 1),
			UDim2.fromScale(0.9, 0.56),
			UDim2.fromScale(0.05, 0.06)
		)
		label(
			gui,
			c[2],
			Enum.Font.GothamBold,
			self.accent:Lerp(Color3.new(1, 1, 1), 0.45),
			UDim2.fromScale(0.9, 0.22),
			UDim2.fromScale(0.05, 0.68)
		)
		-- coupe : dorée dès la première réussite, grise avant
		local won = c[3] > (c[2] == "NIVEAU" and 1 or 0)
		local gold = won and rgb(255, 202, 92) or rgb(92, 98, 114)
		local foot = wall * CF(x, 2.95, -0.8)
		self:_part(g, V(0.9, 0.35, 0.9), foot * CF(0, 0.18, 0), METAL, M.Metal)
		self:_part(g, V(0.25, 0.7, 0.25), foot * CF(0, 0.7, 0), gold, M.Metal)
		self:_part(g, V(1.2, 1.2, 1.2), foot * CF(0, 1.6, 0), gold, M.Metal, { Shape = Enum.PartType.Ball })
	end
	g.Parent = self.folder
end

-- ------------------------------------------------------------------ achat qui se matérialise

local BIRTH = 1.2

-- Les articles montent du sol en se dessinant, dans un anneau de lumière.
function Handle:Materialize(i, ids)
	if self.calm or self.dead then
		return
	end
	self:_grow(BIRTH) -- termine les apparitions en cours : leurs pièces retrouvent leur transparence
	local models = {}
	local desk = self.groups["Desk" .. i]
	local gear = desk and desk:FindFirstChild("DeskGear")
	for _, id in ipairs(ids) do
		table.insert(models, gear and gear:FindFirstChild(id) or nil)
		if i == 1 then
			table.insert(models, self.groups["Server" .. id])
		end
	end
	for _, model in ipairs(models) do
		local parts = {}
		for _, p in ipairs(model:GetDescendants()) do
			if p:IsA("BasePart") and p.Name ~= "Solid" then
				table.insert(parts, { part = p, transparency = p.Transparency })
				p.Transparency = 1
			end
		end
		if #parts > 0 then
			local box, size = model:GetBoundingBox()
			local wide = math.max(size.X, size.Z) + 0.8
			local foot = box.Position - V(0, size.Y / 2, 0)
			local ring = GearModels.frozen(Instance.new("Part"))
			ring.Name = "Birth"
			ring.Shape = Enum.PartType.Cylinder
			ring.Size = V(0.12, wide, wide)
			ring.Color, ring.Material, ring.Transparency = self.neon, M.Neon, 0.35
			ring.CFrame = CF(foot) * CFrame.Angles(0, 0, rad(90))
			local light = Instance.new("PointLight")
			light.Color, light.Range, light.Brightness, light.Shadows = self.accent, 12, 2, false
			light.Parent = ring
			ring.Parent = self.folder
			table.insert(self.births, { age = 0, parts = parts, ring = ring, foot = foot, height = size.Y })
		end
	end
end

function Handle:_grow(dt)
	for n = #self.births, 1, -1 do
		local b = self.births[n]
		b.age += dt
		local k = math.min(b.age / BIRTH, 1)
		local line = b.foot.Y + b.height * k
		for _, e in ipairs(b.parts) do
			-- chaque pièce apparaît quand l'anneau la dépasse
			local low = e.part.Position.Y - e.part.Size.Y / 2
			local shown = k >= 1 and 1 or math.clamp((line - low) / math.max(e.part.Size.Y, 0.3), 0, 1)
			e.part.Transparency = 1 + (e.transparency - 1) * shown
		end
		b.ring.CFrame = CF(b.foot + V(0, b.height * k, 0)) * CFrame.Angles(0, 0, rad(90))
		if k >= 1 then
			b.ring:Destroy()
			table.remove(self.births, n)
		end
	end
end

-- ------------------------------------------------------------------ animation

function Handle:Step(dt)
	if self.calm or self.dead then
		return
	end
	self.time += dt
	self:_grow(dt)
	local t, parts, frames = self.time, {}, {}
	for p, m in pairs(self.moving) do
		if m.path then
			local d = ((t * 0.16 + m.start) % 1) * m.length
			for _, s in ipairs(m.path) do
				if d <= s.length then
					table.insert(parts, p)
					table.insert(frames, self.cf * CFrame.lookAt(s.from:Lerp(s.to, d / s.length), s.to))
					break
				end
				d -= s.length
			end
		elseif m.pulse then
			p.Size = m.size * (1 + 0.05 * math.sin(t * 2.2))
		else
			local cf = m.at
			if m.spin then
				cf *= CFrame.Angles(0, t * (0.55 - m.spin * 0.09) * (m.spin % 2 == 0 and -1 or 1), 0)
			end
			if m.float then
				cf *= CF(0, 0.18 * math.sin(t * 1.3 + m.float * 1.6), 0)
			end
			table.insert(parts, p)
			table.insert(frames, cf * m.offset)
		end
	end
	if #parts > 0 then
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

-- ------------------------------------------------------------------ montage

local function hide(self, inst)
	if inst:IsA("BasePart") and inst:GetAttribute("AIC_Plain") then
		inst.LocalTransparencyModifier = 1
		self.hidden[inst] = true
	end
end

function InteriorDresser.mount(base, themeIndex, templates, opts)
	opts = opts or {}
	if mounted[base] then
		mounted[base]:Destroy()
	end
	local accent = CityLayout.studioColor(themeIndex)
	local self = setmetatable({
		base = base,
		cf = opts.cf or CityLayout.studioCFrame(themeIndex),
		theme = InteriorThemes[(themeIndex - 1) % #InteriorThemes + 1],
		templates = templates,
		accent = accent,
		glow = accent,
		neon = accent:Lerp(NIGHT, 0.32), -- pièces lumineuses des modèles
		calm = opts.calm == true,
		light = opts.light == true,
		groups = {},
		moving = {},
		hidden = {},
		desks = {},
		ghosts = {},
		births = {},
		time = 0,
	}, Handle)
	mounted[base] = self
	self.folder = Instance.new("Folder")
	self.folder.Name = "AIC_Interior"
	for _, d in ipairs(base:GetDescendants()) do
		hide(self, d)
	end
	-- pièces reçues plus tard (streaming)
	self.added = base.DescendantAdded:Connect(function(d)
		hide(self, d)
	end)
	scenery(self)
	self.folder.Parent = opts.parent or workspace
	return self
end

function Handle:Destroy()
	if self.dead then
		return
	end
	self.dead = true
	self.added:Disconnect()
	for part in pairs(self.hidden) do
		part.LocalTransparencyModifier = 0
	end
	table.clear(self.moving)
	table.clear(self.births)
	table.clear(self.hidden)
	self.folder:Destroy()
	if mounted[self.base] == self then
		mounted[self.base] = nil
	end
end

return InteriorDresser
