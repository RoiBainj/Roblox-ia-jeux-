--!nonstrict
--[[
	Backdrop — fond animé plein écran derrière la fenêtre ouverte en ville. Une scène par fenêtre :
	  boutique  fontaines de pièces ; store     tunnel d'écrans de jeu ;
	  stats     route néon et soleil ; progres  projecteurs, feux d'artifice, trophées ;
	  studios   trains d'engrenages et circuits.

		Backdrop.show(id)     ouvre la scène (impact), ou passe à une autre ; id sans scène = hide()
		Backdrop.hide()       fondu rapide, puis tout est rangé et la boucle s'arrête
		Backdrop.celebrate()  gerbe de pièces et confettis : succès confirmé par le serveur seulement
		Backdrop.preload()    charge les images à l'avance

		Backdrop.new(parent, options?) -> moteur sans boucle (tests) : fx:open(id), fx:tick(dt), fx:close()

	Repère de dessin : 1280 x 720, agrandi pour couvrir l'écran. Tout est fait d'ImageLabel et de
	Frame recyclés ; leur nombre est plafonné, plus bas au tactile ou si l'image ralentit.
	« Réduire les animations » (réglage Roblox) : la scène s'affiche en image fixe.
	Le fond s'efface tant que le personnage marche : on ne se déplace pas à l'aveugle.
	Module CLIENT. Images : UITheme.Effects et UITheme.Logos.
]]

local ContentProvider = game:GetService("ContentProvider")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local UITheme = require(script.Parent.UITheme)

local W, H = 1280, 720
local CX, CY = 640, 380
local TAU = 2 * math.pi
local WHITE = Color3.new(1, 1, 1)
local MAX_PARTS, MAX_PARTS_LIGHT = 210, 90
-- calques, de l'arrière vers l'avant
local Z_BG, Z_SCENE, Z_PARTS, Z_RINGS, Z_FRONT, Z_FLASH = 1, 3, 40, 50, 60, 70

local hex = Color3.fromHex
local function colors(...)
	local list = {}
	for i, code in ipairs({ ... }) do
		list[i] = hex(code)
	end
	return list
end

local Backdrop = {}

-- bg : centre, milieu, bord ; bits : éclats ; icons : icônes projetées
Backdrop.Looks = {
	boutique = {
		bg = colors("#FF7CC4", "#C22F86", "#3E0F3F"),
		glow = hex("#FFD0EC"),
		bits = colors("#FFC96B", "#FF8BD0", "#FFFFFF", "#38BDD6"),
		icons = { "boutique", "etincelles", "devbux", "pub" },
	},
	store = {
		bg = colors("#FF8A3D", "#B3263A", "#1E0A33"),
		glow = hex("#FFE0A6"),
		bits = colors("#FFC96B", "#FF8A5C", "#FFFFFF", "#5DB4FF"),
		icons = { "bloxhub", "objectif", "zone", "victoire" },
	},
	stats = {
		bg = colors("#B98BFF", "#5A35C8", "#150B3D"),
		glow = hex("#FF9BEA"),
		bits = colors("#FF6BD6", "#6BE4FF", "#FFFFFF", "#B79BFF"),
		icons = { "jeux", "visites", "stats", "projets" },
	},
	progres = {
		bg = colors("#5FF0B4", "#0E8F73", "#062D3B"),
		glow = hex("#D6FFE9"),
		bits = colors("#FFC96B", "#5CF0A8", "#FFFFFF", "#FF7F9E", "#5DB4FF"),
		icons = { "victoire", "objectif", "etincelles", "stats" },
	},
	studios = {
		bg = colors("#6FD6FF", "#2367B8", "#0B1840"),
		glow = hex("#CFF3FF"),
		bits = colors("#FFC96B", "#FFF1B8", "#FF9A3D", "#7FE3FF"),
		icons = { "studios", "outil", "materiel", "reglages" },
	},
}

local function rnd(a, b)
	return a + math.random() * (b - a)
end
local function pick(list)
	return list[math.random(#list)]
end
local function side()
	return math.random() < 0.5 and 1 or -1
end

-- Angle d'un engrenage de 9 dents calé sur le précédent. direction : angle de la droite qui va du
-- centre du premier à celui du second (radians).
function Backdrop.meshAngle(previous, direction)
	return 2 * direction + math.pi - previous - math.pi / 9
end

-- Opacité d'une particule : apparition immédiate, disparition sur le dernier tiers de sa vie.
function Backdrop.fade(t, life)
	return math.min(1, t / 0.07) * math.clamp((1 - t / life) * 3.2, 0, 1)
end

local SHEETS = { coin = true, star = true }

local function imageOf(name)
	local id = UITheme.Effects[name] or UITheme.Logos[name]
	return type(id) == "string" and id ~= "" and id or nil
end

-- ------------------------------------------------------------------ moteur

local Fx = {}
Fx.__index = Fx

function Backdrop.new(parent, options)
	local root = Instance.new("Frame")
	root.Name = "Scene"
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.Position = UDim2.fromScale(0.5, 0.5)
	root.Size = UDim2.fromOffset(W, H)
	root.BackgroundTransparency = 1
	local zoom = Instance.new("UIScale")
	zoom.Parent = root
	root.Parent = parent
	return setmetatable({
		root = root,
		zoom = zoom,
		cover = 1, -- agrandissement du repère pour couvrir l'écran
		light = options and options.light or false,
		parts = {},
		free = {}, -- nom d'image -> éléments disponibles
		els = {}, -- éléments permanents de la scène en cours
		rings = {},
		acc = {},
		t = 0,
		level = 0,
		target = 1,
		trauma = 0,
		flash = 0,
		px = 0, -- parallaxe (souris)
		py = 0,
		tx = 0,
		ty = 0,
		scene = nil,
	}, Fx)
end

-- élément neuf : ImageLabel si `name` est donné, sinon Frame
local function element(name)
	local e
	if name then
		e = Instance.new("ImageLabel")
		e.BackgroundTransparency = 1
		e.Image = imageOf(name) or ""
		if SHEETS[name] then
			e.ImageRectSize = Vector2.new(256, 256)
		end
	else
		e = Instance.new("Frame")
	end
	e.Name = name or "Shape"
	e.AnchorPoint = Vector2.new(0.5, 0.5)
	e.BorderSizePixel = 0
	return e
end

-- place un élément (centre, taille, rotation en radians, opacité)
function Fx:put(e, x, y, w, h, rotation, alpha)
	alpha = math.clamp(alpha, 0, 1) * self.level
	e.Visible = alpha > 0.01
	if not e.Visible then
		return
	end
	e.Position = UDim2.fromOffset(x, y)
	e.Size = UDim2.fromOffset(w, h)
	e.Rotation = math.deg(rotation)
	if e:IsA("ImageLabel") then
		e.ImageTransparency = 1 - alpha
	else
		e.BackgroundTransparency = 1 - alpha
	end
end

-- élément permanent de la scène, créé au premier appel
function Fx:el(key, name, z, color)
	local e = self.els[key]
	if not e then
		e = element(name)
		e.ZIndex = z
		if color then
			e[name and "ImageColor3" or "BackgroundColor3"] = color
		end
		e.Parent = self.root
		self.els[key] = e
	end
	return e
end

function Fx:glow(key, color, x, y, radius, alpha, z)
	self:put(self:el(key, "glow", z or Z_SCENE, color), x, y, radius * 2, radius * 2, 0, alpha)
end

-- trait entre deux points
function Fx:line(key, x1, y1, x2, y2, width, color, alpha, z)
	local dx, dy = x2 - x1, y2 - y1
	local e = self:el(key, nil, z or Z_SCENE, color)
	self:put(e, (x1 + x2) / 2, (y1 + y2) / 2, math.sqrt(dx * dx + dy * dy), width, math.atan2(dy, dx), alpha)
end

-- ------------------------------------------------------------------ particules

--[[
	Particule : { kind = "sprite" | "streak" | "star4" | "paper" | "pixel", name (sprite), x, y,
	vx, vy, g (pesanteur), drag, rot, vr, size, grow, a, life, color, depth (parallaxe), front }
]]
function Fx:add(p)
	if #self.parts >= (self.light and MAX_PARTS_LIGHT or MAX_PARTS) then
		return
	end
	local kind = p.kind
	local name = kind == "star4" and "star4" or p.name
	if (kind == "sprite" or kind == "star4") and not imageOf(name) then
		return
	end
	local key = name or "shape"
	local pool = self.free[key]
	local e = pool and table.remove(pool)
	if not e then
		e = element(name)
		e.Parent = self.root
	end
	e.ZIndex = p.front and Z_FRONT or Z_PARTS
	if p.color then
		e[name and "ImageColor3" or "BackgroundColor3"] = p.color
	end
	p.e, p.key, p.t = e, key, 0
	p.vx, p.vy, p.g, p.drag = p.vx or 0, p.vy or 0, p.g or 0, p.drag or 0
	p.rot, p.vr, p.a, p.depth = p.rot or 0, p.vr or 0, p.a or 1, p.depth or 0
	p.frame, p.spin = rnd(0, 16), p.spin or 20
	table.insert(self.parts, p)
end

function Fx:release(p)
	p.e.Visible = false
	local pool = self.free[p.key]
	if not pool then
		pool = {}
		self.free[p.key] = pool
	end
	table.insert(pool, p.e)
	p.e = nil
end

function Fx:stepParts(dt)
	local parts, kept = self.parts, 0
	for i = 1, #parts do
		local p = parts[i]
		parts[i] = nil
		p.t += dt
		if p.t >= p.life or (p.y > H + 160 and p.vy > 0) then
			self:release(p)
			continue
		end
		if p.drag ~= 0 then
			local k = math.exp(-p.drag * dt)
			p.vx *= k
			p.vy *= k
		end
		p.vy += p.g * dt
		p.x += p.vx * dt
		p.y += p.vy * dt
		p.rot += p.vr * dt
		kept += 1
		parts[kept] = p

		local u, alpha = p.t / p.life, p.a * Backdrop.fade(p.t, p.life)
		local x, y, size = p.x + self.px * p.depth, p.y + self.py * p.depth, p.size
		if p.kind == "streak" then -- trait dans le sens du mouvement
			local speed = math.sqrt(p.vx * p.vx + p.vy * p.vy)
			local len = p.len or 0.045
			self:put(
				p.e,
				x - p.vx * len / 2,
				y - p.vy * len / 2,
				math.max(size, speed * len),
				size,
				math.atan2(p.vy, p.vx),
				alpha
			)
		elseif p.kind == "star4" then
			local s = size * 2 * math.sin(u * math.pi)
			self:put(p.e, x, y, s, s, p.rot, p.a)
		elseif p.kind == "paper" then -- confetti qui tournoie
			self:put(p.e, x, y, size, size * 0.64 * math.abs(math.cos(p.t * p.flip)), p.rot, alpha)
		elseif p.kind == "pixel" then
			self:put(p.e, x, y, size, size, 0, alpha)
		else
			local s = size * (1 + u * (p.grow or 0))
			self:put(p.e, x, y, s, s, p.rot, alpha)
			if SHEETS[p.name] then
				local f = math.floor(p.frame + p.t * p.spin) % 16
				p.e.ImageRectOffset = Vector2.new(f % 4 * 256, f // 4 * 256)
			end
		end
	end
end

-- cadence en particules par seconde
function Fx:every(key, rate, dt, fn)
	if self.target == 0 then
		return
	end
	local n = (self.acc[key] or 0) + rate * dt * (self.light and 0.35 or 0.75)
	while n >= 1 do
		n -= 1
		fn()
	end
	self.acc[key] = n
end

function Fx:paper(x, y, vx, vy)
	self:add({
		kind = "paper",
		x = x,
		y = y,
		vx = vx,
		vy = vy,
		g = 620,
		drag = 1.1,
		color = pick(self.look.bits),
		size = rnd(11, 20),
		vr = rnd(-7, 7),
		flip = rnd(9, 17),
		life = rnd(1.7, 2.7),
		depth = rnd(0.4, 1),
	})
end

function Fx:spark(x, y, count)
	for _ = 1, count do
		local a, v = rnd(0, TAU), rnd(220, 760)
		self:add({
			kind = "streak",
			x = x,
			y = y,
			vx = math.cos(a) * v,
			vy = math.sin(a) * v,
			g = 1100,
			color = pick(self.look.bits),
			size = rnd(2.5, 5),
			life = rnd(0.25, 0.6),
		})
	end
end

function Fx:ring(x, y, radius, width, life, color, delay)
	table.insert(self.rings, { x = x, y = y, r = radius, w = width, life = life, color = color, t = -(delay or 0) })
end

-- ouverture : tout part du centre
function Fx:impact()
	local look = self.look
	local k = self.light and 0.5 or 1
	self.trauma, self.flash = 1, 1
	for i = 0, 2 do
		self:ring(CX, CY, 980, 0.72, 0.62, i == 0 and WHITE or look.bits[i], i * 0.09)
	end
	local count = math.floor(30 * k)
	for i = 1, count do
		local a, v = i / count * TAU + rnd(-0.09, 0.09), rnd(1700, 3000)
		local c, s = math.cos(a), math.sin(a)
		self:add({
			kind = "sprite",
			name = i % 3 == 0 and "star" or i % 3 == 1 and "coin" or pick(look.icons),
			x = CX + c * 150,
			y = CY + s * 130,
			vx = c * v,
			vy = s * v * 0.72,
			drag = 3.6,
			g = 300,
			size = rnd(46, 92),
			vr = rnd(-9, 9),
			spin = 30,
			life = rnd(0.9, 1.35),
			depth = 1,
		})
	end
	for _ = 1, math.floor(34 * k) do
		local a, v = rnd(0, TAU), rnd(1400, 2600)
		self:add({
			kind = "streak",
			x = CX + math.cos(a) * 240,
			y = CY + math.sin(a) * 200,
			vx = math.cos(a) * v,
			vy = math.sin(a) * v,
			drag = 1.6,
			color = pick(look.bits),
			size = rnd(3, 7),
			len = 0.07,
			life = rnd(0.3, 0.6),
		})
	end
end

-- achat ou récompense : deux gerbes de part et d'autre de la fenêtre
function Fx:celebrate()
	if not self.scene or self.target == 0 then
		return
	end
	local k = self.light and 0.5 or 1
	self.trauma = math.max(self.trauma, 0.55)
	self:ring(CX, CY, 860, 0.72, 0.55, UITheme.Colors.accent2)
	for i = 1, math.floor(44 * k) do
		local s = i % 2 == 0 and 1 or -1
		self:add({
			kind = "sprite",
			name = i % 4 == 0 and "star" or "coin",
			x = CX + s * 400,
			y = rnd(300, 560),
			vx = s * rnd(20, 560),
			vy = -rnd(500, 1150),
			g = 1700,
			size = rnd(40, 78),
			spin = rnd(20, 34),
			life = 1.7,
			depth = 1,
		})
	end
	for i = 1, math.floor(40 * k) do
		local s = i % 2 == 0 and 1 or -1
		self:paper(CX + s * 400, rnd(240, 500), s * rnd(100, 900), -rnd(300, 1000))
	end
end

-- ------------------------------------------------------------------ morceaux communs

function Fx:rays(alpha, heart)
	for i, turn in ipairs({ 0.42, -0.27 }) do
		local size = i == 1 and 1500 or 1875
		local pulse = 0.88 + 0.12 * math.sin(self.t * 5)
		local e = self:el("rays" .. i, "rays", Z_SCENE)
		self:put(e, CX, CY, size, size, self.t * turn, alpha * pulse * (i == 1 and 1 or 0.55))
	end
	self:glow("heart", self.look.glow, CX, CY, 620, (heart or 0.5) + 0.12 * math.sin(self.t * 4))
end

function Fx:twinkles(rate, dt)
	self:every("twinkle", rate, dt, function()
		self:add({
			kind = "star4",
			x = rnd(0, W),
			y = rnd(0, H),
			size = rnd(10, 30),
			vr = 3,
			color = pick({ WHITE, hex("#FFF3C4"), self.look.bits[1] }),
			life = rnd(0.35, 0.75),
			depth = 0.7,
		})
	end)
end

-- grandes icônes qui montent sur les côtés, parfois tout près de l'écran
function Fx:floaters(rate, dt)
	self:every("floater", rate, dt, function()
		local near = math.random() < 0.3
		self:add({
			kind = "sprite",
			name = pick(self.look.icons),
			front = near,
			x = side() > 0 and rnd(-30, 300) or rnd(980, 1310),
			y = H + 110,
			vx = rnd(-60, 60),
			vy = -(near and rnd(620, 820) or rnd(300, 460)),
			size = near and rnd(150, 230) or rnd(40, 70),
			a = near and 0.85 or 0.6,
			vr = rnd(-2.4, 2.4),
			life = 3.4,
			depth = near and 2.4 or 0.35,
		})
	end)
end

-- ------------------------------------------------------------------ scènes

local Scenes = {}

function Scenes.boutique(self, dt)
	self:rays(0.4)
	local cols, rows = 11, 6
	for i = 0, cols - 1 do -- trame de points parcourue par une onde
		for j = 0, rows - 1 do
			if self.light and (i + j) % 2 == 1 then
				continue
			end
			local wave = math.sin(self.t * 4.5 - math.sqrt((i - 5) ^ 2 + ((j - 2.5) * 1.3) ^ 2) * 0.95)
			local size = 2 * (9 + wave * 24)
			local e = self:el("dot" .. i .. "_" .. j, "glow", Z_SCENE)
			self:put(e, 40 + i * 120 + (j % 2) * 60, 60 + j * 120, size * 1.6, size * 1.6, 0, 0.22 * (wave + 0.2))
		end
	end
	self:every("coin", 34, dt, function()
		local s, far = side(), math.random() < 0.35
		self:add({
			kind = "sprite",
			name = math.random() < 0.8 and "coin" or "star",
			x = s > 0 and rnd(-10, 90) or rnd(1190, 1290),
			y = H + 40,
			vx = s * (far and rnd(20, 330) or rnd(-20, 270)),
			vy = -(far and rnd(780, 1080) or rnd(980, 1370)),
			g = far and 1050 or 1450,
			size = far and rnd(28, 44) or rnd(52, 88),
			a = far and 0.75 or 1,
			spin = rnd(16, 32),
			life = 3,
			depth = far and 0.3 or 1.1,
		})
	end)
	self:every("jet", 26, dt, function()
		local s = side()
		self:add({
			kind = "streak",
			x = s > 0 and rnd(-10, 110) or rnd(1170, 1290),
			y = H + 10,
			vx = s * rnd(0, 420),
			vy = -rnd(900, 1500),
			g = 1500,
			color = pick(self.look.bits),
			size = rnd(3, 6),
			life = rnd(0.6, 1.2),
		})
	end)
	self:every("paper", 20, dt, function()
		self:paper(rnd(0, W), -20, rnd(-90, 90), rnd(260, 520))
	end)
	self:twinkles(16, dt)
	self:floaters(1.6, dt)
end

local SCREENS = { "screen_orange", "screen_red", "screen_blue" }
function Scenes.store(self, dt)
	local x0, y0 = CX + self.px * 0.4, CY + self.py * 0.4
	self:glow("core", hex("#FF9A4D"), x0, y0, 560, 0.8)
	local count = self.light and 8 or 12
	for i = 0, count - 1 do -- écrans de jeu qui foncent vers le joueur
		local u = (i / count + self.t * 0.5) % 1
		local s = 0.3 * 9 ^ u
		local e = self:el("screen" .. i, SCREENS[i % 3 + 1], Z_SCENE)
		e.ZIndex = Z_SCENE + 1 + math.floor(u * 20)
		local alpha = math.min(1, u * 3) * math.clamp((1 - u) * 5, 0, 1)
		self:put(e, x0, y0, 760 * s, 530 * s, math.sin(self.t * 0.9 + u * 2.4) * 0.16, alpha)
	end
	self:every("speed", 130, dt, function()
		local a, v, d = rnd(0, TAU), rnd(500, 1300), rnd(180, 420)
		self:add({
			kind = "streak",
			x = x0 + math.cos(a) * d,
			y = y0 + math.sin(a) * d * 0.75,
			vx = math.cos(a) * v,
			vy = math.sin(a) * v,
			drag = -2.6,
			color = pick(self.look.bits),
			size = rnd(2, 6),
			len = 0.06,
			life = rnd(0.45, 0.8),
		})
	end)
	self:every("object", 27, dt, function()
		local a, v, k = rnd(0, TAU), rnd(230, 420), math.random()
		self:add({
			kind = "sprite",
			name = k < 0.35 and "star" or k < 0.5 and "coin" or pick(self.look.icons),
			x = x0 + math.cos(a) * 300,
			y = y0 + math.sin(a) * 230,
			vx = math.cos(a) * v,
			vy = math.sin(a) * v,
			drag = -1.5,
			size = rnd(34, 56),
			grow = 2.2,
			vr = rnd(-4, 4),
			life = rnd(1, 1.35),
			depth = 1,
		})
	end)
	self:twinkles(12, dt)
end

local HORIZON, SUN = 330, 440
function Scenes.stats(self, dt)
	local hz, x0 = HORIZON, CX + self.px * 0.5
	local sky = self:el("sky", nil, Z_SCENE, WHITE)
	if not sky:FindFirstChildOfClass("UIGradient") then
		local g = Instance.new("UIGradient")
		g.Rotation = 90
		g.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, hex("#1A0B4E")),
			ColorSequenceKeypoint.new(0.6, hex("#6A2FC4")),
			ColorSequenceKeypoint.new(1, hex("#FF6BC9")),
		})
		g.Parent = sky
	end
	self:put(sky, CX, hz / 2 - 40, W + 160, hz + 80, 0, 1)
	self:glow("halo", hex("#FF7AD0"), x0, hz - 40, 620, 0.75, Z_SCENE + 1)
	local sun = self:el("sun", nil, Z_SCENE + 2, WHITE)
	if not sun:FindFirstChildOfClass("UIGradient") then
		UITheme.corner(sun, SUN)
		local g = Instance.new("UIGradient")
		g.Rotation = 90
		g.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, hex("#FFF0A0")),
			ColorSequenceKeypoint.new(0.3, hex("#FF9A6B")),
			ColorSequenceKeypoint.new(0.5, hex("#FF4FB8")),
			ColorSequenceKeypoint.new(1, hex("#FF4FB8")),
		})
		g.Parent = sun
	end
	self:put(sun, x0, hz + 10, SUN * 2, SUN * 2, 0, 1)
	for i = 0, 8 do -- bandes du soleil : exactement la largeur du disque à cette hauteur
		local u = (i / 9 + self.t * 0.16) % 1
		local thick = 3 + u * 17
		local y = hz - 300 + u * 310 + thick / 2
		local dy = math.max(math.abs(hz + 10 - y), 0) + thick / 2
		local chord = 2 * math.sqrt(math.max(0, SUN * SUN - dy * dy))
		self:put(self:el("band" .. i, nil, Z_SCENE + 3, hex("#7A34C8")), x0, y, chord, thick, 0, 1)
	end
	for i = 0, 27 do -- étoiles, de part et d'autre du soleil
		local x, y = (i * 211.7) % W, (i * 97.3) % (hz - 30)
		if math.abs(x - CX) > 430 then
			local size = 2 * (4 + (i % 4) * 2.4)
			local a = 0.35 + 0.6 * math.sin(self.t * (3 + i % 4) + i)
			self:put(self:el("night" .. i, "star4", Z_SCENE + 2), x + self.px * 0.3, y, size, size, 0, a)
		end
	end
	local ground = self:el("ground", nil, Z_SCENE + 4, WHITE)
	if not ground:FindFirstChildOfClass("UIGradient") then
		local g = Instance.new("UIGradient")
		g.Rotation = 90
		g.Color = ColorSequence.new(hex("#5B1E9E"), hex("#12083A"))
		g.Parent = ground
	end
	self:put(ground, CX, (hz + H + 60) / 2, W + 160, H + 60 - hz, 0, 1)
	for i = -13, 13 do
		self:line("lane" .. i, x0 + i * 46, hz, x0 + i * 300, H + 40, 2.5, hex("#6BE4FF"), 0.5, Z_SCENE + 5)
	end
	for i = 0, 13 do -- traverses qui défilent vers le joueur
		local z = 1 - (i / 14 + self.t * 0.53) % 1
		local y = hz + 26 / (z * 0.98 + 0.055) - 24
		local e = self:el("cross" .. i, nil, Z_SCENE + 6, hex("#FF6BD6"))
		self:put(e, CX, y, W + 160, 1 + (1 - z) * 5, 0, y < H + 40 and 0.2 + (1 - z) * 0.75 or 0)
	end
	self:put(self:el("horizon", nil, Z_SCENE + 7, hex("#FFE6FA")), CX, hz, W + 160, 5, 0, 0.95)
	self:every("ride", 9, dt, function()
		local s = side()
		self:add({
			kind = "sprite",
			name = math.random() < 0.55 and "jeux" or pick({ "projets", "visites", "stats", "star" }),
			x = x0 + s * rnd(150, 260),
			y = hz - 6,
			vx = s * rnd(110, 230),
			vy = rnd(-40, 70),
			drag = -1.55,
			size = 24,
			grow = 5,
			vr = s * rnd(0.4, 2.4),
			life = rnd(1.25, 1.6),
			depth = 1,
		})
	end)
	self:every("pixel", 42, dt, function()
		self:add({
			kind = "pixel",
			x = rnd(0, W),
			y = H + 10,
			vy = -rnd(260, 720),
			color = pick(self.look.bits),
			size = pick({ 6, 9, 13, 18 }),
			a = 0.9,
			life = rnd(0.8, 1.5),
			depth = 0.8,
		})
	end)
	self:every("comet", 2.2, dt, function()
		self:add({
			kind = "streak",
			x = rnd(100, W + 200),
			y = -20,
			vx = -rnd(800, 1200),
			vy = rnd(420, 620),
			color = WHITE,
			size = 4,
			len = 0.17,
			life = 0.7,
		})
	end)
	self:floaters(0.9, dt)
end

-- projecteurs : x, vitesse, phase, couleur
local SPOTS = {
	{ 60, 1.3, 0, hex("#FFE9A8") },
	{ 330, 1.05, 2, hex("#8CFFD0") },
	{ 950, 1.15, 4, hex("#8FD0FF") },
	{ 1220, 1.4, 1, hex("#FFE9A8") },
}
function Scenes.progres(self, dt)
	self:rays(0.2, 0.35)
	for i, spot in ipairs(SPOTS) do
		local x, y = spot[1], H + 30
		local a = math.sin(self.t * spot[2] * 1.5 + spot[3]) * 0.62 + (CX - x) / 2600
		local e = self:el("cone" .. i, "cone", Z_SCENE + 1, spot[4])
		self:put(e, x + math.sin(a) * 460, y - math.cos(a) * 460, 270, 920, a, 0.55)
		self:glow("lamp" .. i, spot[4], x, H - 4, 90, 0.9, Z_SCENE + 2)
	end
	self:every("firework", 2, dt, function() -- petits et sur les côtés
		local x, y = side() > 0 and rnd(60, 270) or rnd(1010, 1220), rnd(80, 370)
		local color = pick(self.look.bits)
		self:ring(x, y, 130, 1, 0.4, color)
		local count = self.light and 12 or 22
		for i = 1, count do
			local a, v = i / count * TAU, i % 2 == 0 and 560 or 360
			self:add({
				kind = "streak",
				x = x,
				y = y,
				vx = math.cos(a) * v,
				vy = math.sin(a) * v,
				g = 260,
				drag = 2.4,
				color = i % 2 == 0 and color or WHITE,
				size = 5,
				len = 0.07,
				life = rnd(0.7, 1),
			})
		end
	end)
	self:every("paper", 40, dt, function()
		self:paper(rnd(-20, W + 20), -20, rnd(-160, 160), rnd(240, 560))
	end)
	self:every("star", 13, dt, function()
		self:add({
			kind = "sprite",
			name = math.random() < 0.72 and "star" or "coin",
			x = side() > 0 and rnd(-10, 280) or rnd(1000, 1290),
			y = H + 50,
			vx = rnd(-50, 50),
			vy = -rnd(520, 900),
			size = rnd(36, 78),
			spin = rnd(16, 30),
			life = 1.9,
			depth = 1,
		})
	end)
	for i, x in ipairs({ 128, 1152 }) do -- trophées qui sautent sur place
		local phase = (i - 1) * 1.6
		local b = math.abs(math.sin(self.t * 4.2 + phase))
		local squash = 1 - (1 - b) ^ 6 * 0.16
		local h = 182 * squash
		local e = self:el("cup" .. i, "victoire", Z_SCENE + 3)
		local y = 632 - b * 74 - h / 2
		self:put(e, x + self.px, y, 182 * (2 - squash), h, math.sin(self.t * 2.1 + phase) * 0.1, 1)
	end
	self:twinkles(16, dt)
	self:floaters(0.8, dt)
end

-- trains d'engrenages : premier (x, y, couleur), puis { angle vers le suivant, couleur }
local GEAR = 262
local PITCH = GEAR * 0.383 -- rayon primitif
local TRAINS = {
	{ 70, 90, "blue", 1, { 1.22, "orange" }, { 1.98, "green" }, { 0.95, "blue" } },
	{ 1210, 640, "orange", -1, { -1.92, "green" }, { -1.16, "blue" }, { -2.12, "steel" } },
}
function Scenes.studios(self, dt)
	self:rays(0.12, 0.15)
	local wire, pulse = hex("#9FE8FF"), hex("#CFFAFF")
	for i = 0, 8 do -- circuits parcourus par des impulsions
		local s = i % 2 == 1 and 1 or -1
		local y, bend, d = 40 + i * 82, 150 + (i * 137) % 260, 46 * (i % 3 - 1)
		local x = s > 0 and bend or W - bend
		local from, to = s > 0 and -60 or W + 60, s > 0 and W + 60 or -60
		local x2, y2 = x + s * math.abs(d), y + d
		self:line("wa" .. i, from, y, x, y, 5, wire, 0.3)
		if d ~= 0 then
			self:line("wb" .. i, x, y, x2, y2, 5, wire, 0.3)
		end
		self:line("wc" .. i, x2, y2, to, y2, 5, wire, 0.3)
		local at = from + s * ((self.t * 950 + i * 310) % 1500)
		local run = s * (at - x)
		local py = run < 0 and y or y + math.min(run, math.abs(d)) * math.sign(d)
		self:glow("pulse" .. i, wire, at, py, 34, 1, Z_SCENE + 1)
		self:line("tail" .. i, at, py, at - s * 90, py, 5, pulse, (run < 0 or run > 140) and 0.7 or 0, Z_SCENE + 1)
	end
	local big = self:el("big", "gear_steel", Z_SCENE + 1)
	self:put(big, CX + self.px * 0.3, CY + self.py * 0.3, 1120, 1120, self.t * 0.5, 0.1)
	for t, train in ipairs(TRAINS) do
		local x, y, angle = train[1], train[2], self.t * 2.1 * train[4]
		local function gear(i, color)
			local e = self:el("gear" .. t .. "_" .. i, "gear_" .. color, Z_SCENE + 4)
			self:put(e, x + self.px, y + self.py, GEAR, GEAR, angle, 1)
		end
		gear(4, train[3])
		for i = 5, #train do
			local a = train[i][1]
			local cx, cy = x + math.cos(a) * PITCH, y + math.sin(a) * PITCH -- point de contact
			x += math.cos(a) * PITCH * 2
			y += math.sin(a) * PITCH * 2
			angle = Backdrop.meshAngle(angle, a)
			gear(i, train[i][2])
			self:every("mesh" .. t .. i, 22, dt, function()
				self:spark(cx + self.px, cy + self.py, 1)
			end)
		end
	end
	self:every("part", 9, dt, function()
		self:add({
			kind = "sprite",
			name = pick({ "outil", "materiel", "studios", "reglages", "star" }),
			x = side() > 0 and rnd(150, 300) or rnd(980, 1130),
			y = H + 50,
			vx = rnd(-90, 90),
			vy = -rnd(720, 1180),
			g = 900,
			size = rnd(44, 74),
			vr = rnd(-5, 5),
			life = 2.4,
			depth = 1.2,
		})
	end)
	self:every("short", 3, dt, function()
		self:spark(side() > 0 and rnd(40, 280) or rnd(1000, 1240), rnd(80, 640), 9)
	end)
	self:twinkles(12, dt)
	self:floaters(0.8, dt)
end

Backdrop.Scenes = Scenes

-- ------------------------------------------------------------------ cycle de vie

function Fx:clear()
	for _, p in ipairs(self.parts) do
		self:release(p)
	end
	table.clear(self.parts)
	table.clear(self.rings)
	table.clear(self.acc)
	for _, e in pairs(self.els) do
		e:Destroy()
	end
	table.clear(self.els)
end

function Fx:open(id)
	if self.scene == id then
		self.target = 1
		return
	end
	self:clear()
	self.scene, self.look = id, Backdrop.Looks[id]
	self.target = 1
	self:impact()
end

function Fx:close()
	self.target = 0
end

-- Avance la scène. Renvoie false quand elle est fermée et rangée.
function Fx:tick(dt)
	if not self.scene then
		return false
	end
	self.t += dt
	self.trauma = math.max(0, self.trauma - dt * 2.6)
	self.flash = math.max(0, self.flash - dt * 3.4)
	local follow = math.min(1, dt * 7)
	self.px += (self.tx - self.px) * follow
	self.py += (self.ty - self.py) * follow
	if self.target == 0 or self.hidden then
		self.level = math.max(0, self.level - dt / 0.16)
	else
		self.level = math.min(1, self.level + dt / 0.1)
	end
	if self.target == 0 and self.level == 0 then
		self:clear()
		self.scene = nil
		self.root.Visible = false
		return false
	end
	self.root.Visible = true

	local shake = self.trauma * self.trauma
	self.root.Position = UDim2.new(
		0.5,
		math.sin(self.t * 61) * 13 * shake * self.cover,
		0.5,
		math.sin(self.t * 83) * 10 * shake * self.cover
	)
	self.zoom.Scale = self.cover * (1.03 + shake * 0.05)

	local bg = self.look.bg
	self:put(self:el("edge", nil, Z_BG, bg[3]), CX, H / 2, W + 200, H + 200, 0, 1)
	self:glow("middle", bg[2], CX, CY, 1000, 1, Z_BG + 1)
	self:glow("center", bg[1], CX, CY, 560, 0.9, Z_BG + 1)
	Scenes[self.scene](self, dt)
	self:stepParts(dt)

	local kept = {}
	for i, r in ipairs(self.rings) do
		r.t += dt
		if r.t < r.life then
			table.insert(kept, r)
		end
		if i > 8 then
			break
		end
	end
	self.rings = kept
	for i = 1, 8 do
		local r = kept[i]
		local e = self.els["ring" .. i] or r and self:el("ring" .. i, "ring", Z_RINGS)
		if e then
			if r and r.t > 0 then
				local u = r.t / r.life
				local size = 2 * r.r * (1 - (1 - u) ^ 3)
				e.ImageColor3 = r.color
				self:put(e, r.x, r.y, size, size * r.w, 0, 1 - u)
			else
				e.Visible = false
			end
		end
	end
	self:glow("flash", WHITE, CX, CY, 900, self.flash * 0.45, Z_FLASH)
	return true
end

-- ------------------------------------------------------------------ fond du joueur

local gui, fx, loop = nil, nil, nil
local slow, moving = 0, 0

local function fit()
	local size = gui.AbsoluteSize
	fx.cover = math.max(size.X / W, size.Y / H, 0.1)
	if size.Y > 1 and size.Y < 500 then
		fx.light = true -- téléphone
	end
end

local function setup()
	gui = Instance.new("ScreenGui")
	gui.Name = "AI_CORE_Backdrop"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.None -- tout l'écran, encoche comprise
	gui.ClipToDeviceSafeArea = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 13 -- juste derrière AI_CORE_CityHUD (14) et AI_CORE_CityUI (15)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	fx = Backdrop.new(gui, { light = UserInputService.PreferredInput == Enum.PreferredInput.Touch })
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
end

local function walking()
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.MoveDirection.Magnitude > 0.1
end

local function stop()
	if loop then
		loop:Disconnect()
		loop = nil
	end
	gui.Enabled = false
end

local function frame(rawDt)
	slow = slow * 0.97 + math.min(rawDt, 0.25) * 0.03
	if slow > 0.036 then -- moins de 28 images par seconde en moyenne
		if not fx.light then
			fx.light = true
			for _, e in pairs(fx.els) do -- les éléments que la version allégée ne dessine plus
				e.Visible = false
			end
		end
	end
	-- masqué dès un vrai déplacement, de retour une demi-seconde après l'arrêt
	moving = walking() and math.min(moving + rawDt, 0.65) or math.max(moving - rawDt, 0)
	if fx.hidden then
		fx.hidden = moving > 0.15
	else
		fx.hidden = moving > 0.3
	end
	local view = Workspace.CurrentCamera and Workspace.CurrentCamera.ViewportSize
	if view and view.X > 1 and UserInputService.PreferredInput ~= Enum.PreferredInput.Touch then
		local mouse = UserInputService:GetMouseLocation()
		fx.tx = -(math.clamp(mouse.X / view.X, 0, 1) - 0.5) * 44
		fx.ty = -(math.clamp(mouse.Y / view.Y, 0, 1) - 0.5) * 28
	end
	if not fx:tick(math.min(rawDt, 0.04)) then
		stop()
	end
end

-- image fixe : la scène avance d'une seconde et demie sans être montrée, puis ne bouge plus
local function still(id)
	fx:clear()
	fx.scene = nil
	fx:open(id)
	for _ = 1, 40 do
		fx:tick(0.04)
	end
	fx.root.Position = UDim2.fromScale(0.5, 0.5)
end

function Backdrop.show(id)
	if not Backdrop.Looks[id] then
		Backdrop.hide()
		return
	end
	if not gui then
		setup()
	end
	gui.Enabled = true
	if GuiService.ReducedMotionEnabled then
		stop()
		gui.Enabled = true
		if fx.scene ~= id then
			still(id)
		end
		return
	end
	if fx.scene ~= id then
		slow, moving = 0, 0
	end
	fx:open(id)
	if not loop then
		loop = RunService.PreRender:Connect(frame)
	end
end

function Backdrop.hide()
	if not gui or not fx.scene then
		return
	end
	if loop then
		fx:close()
	else -- image fixe
		fx:clear()
		fx.scene = nil
		stop()
	end
end

function Backdrop.celebrate()
	if fx and loop then
		fx:celebrate()
	end
end

function Backdrop.preload()
	local list = {}
	for _, id in pairs(UITheme.Effects) do
		if id ~= "" then
			table.insert(list, id)
		end
	end
	for _, look in pairs(Backdrop.Looks) do
		for _, name in ipairs(look.icons) do
			table.insert(list, imageOf(name))
		end
	end
	task.spawn(function()
		pcall(ContentProvider.PreloadAsync, ContentProvider, list)
	end)
end

return Backdrop
