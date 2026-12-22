--!nonstrict
--[[
	StorePosters — affiches des jeux du store, dessinées avec des Frames selon le décor du jeu.

	StorePosters.draw(parent, theme, seed) -> Frame qui remplit parent (paysage, plateformes, arrivée)
	StorePosters.look(theme) -> { sky, low, hill, ground, step, glow }   (couleurs)
	Le dessin varie avec seed (identifiant du jeu) : deux jeux du même décor ne se ressemblent pas.
	Aucune image à charger, aucun élément tourné (Roblox ne rogne pas les éléments tournés).
]]

local Posters = {}

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local LOOKS = {
	Jungle = {
		sky = rgb(255, 205, 120),
		low = rgb(64, 160, 120),
		hill = rgb(36, 116, 84),
		ground = rgb(20, 70, 56),
		step = rgb(168, 112, 66),
		glow = rgb(255, 240, 190),
	},
	Ice = {
		sky = rgb(98, 150, 235),
		low = rgb(196, 228, 250),
		hill = rgb(226, 242, 255),
		ground = rgb(150, 196, 232),
		step = rgb(92, 140, 214),
		glow = rgb(255, 255, 255),
	},
	Night = {
		sky = rgb(24, 24, 66),
		low = rgb(92, 66, 150),
		hill = rgb(46, 42, 92),
		ground = rgb(22, 22, 48),
		step = rgb(104, 112, 176),
		glow = rgb(255, 240, 200),
	},
	Lava = {
		sky = rgb(66, 20, 44),
		low = rgb(240, 96, 48),
		hill = rgb(74, 32, 44),
		ground = rgb(255, 150, 40),
		step = rgb(48, 32, 44),
		glow = rgb(255, 210, 110),
	},
	Candy = {
		sky = rgb(150, 208, 255),
		low = rgb(255, 190, 222),
		hill = rgb(255, 146, 196),
		ground = rgb(246, 104, 164),
		step = rgb(255, 246, 214),
		glow = rgb(255, 255, 255),
	},
	Space = {
		sky = rgb(16, 12, 40),
		low = rgb(66, 34, 116),
		hill = rgb(88, 74, 146),
		ground = rgb(46, 38, 90),
		step = rgb(120, 222, 224),
		glow = rgb(255, 158, 128),
	},
}
local DEFAULT = {
	sky = rgb(48, 60, 120),
	low = rgb(232, 118, 92),
	hill = rgb(66, 62, 120),
	ground = rgb(34, 34, 70),
	step = rgb(255, 201, 107),
	glow = rgb(255, 232, 200),
}

function Posters.look(theme)
	return LOOKS[theme] or DEFAULT
end

local function hash(text)
	local h = 7
	for i = 1, #text do
		h = (h * 31 + text:byte(i)) % 2147483647
	end
	return h
end

function Posters.draw(parent, theme, seed)
	local look = Posters.look(theme)
	local rng = Random.new(hash(tostring(seed)))
	local canvas = Instance.new("Frame")
	canvas.Name = "Poster"
	canvas.Size = UDim2.fromScale(1, 1)
	canvas.BackgroundColor3 = Color3.new(1, 1, 1)
	canvas.BorderSizePixel = 0
	canvas.ClipsDescendants = true
	local sky = Instance.new("UIGradient")
	sky.Rotation = 90
	sky.Color = ColorSequence.new(look.sky, look.low)
	sky.Parent = canvas

	local z = 1
	local function box(x, y, w, h, color, transparency)
		local f = Instance.new("Frame")
		f.BorderSizePixel = 0
		f.Position = UDim2.fromScale(x, y)
		f.Size = UDim2.fromScale(w, h)
		f.BackgroundColor3 = color
		f.BackgroundTransparency = transparency or 0
		f.ZIndex = z
		z += 1
		f.Parent = canvas
		return f
	end
	-- disque centré en (x, y), diamètre en part de la largeur
	local function disc(x, y, d, color, transparency)
		local f = box(x, y, d, d, color, transparency)
		f.SizeConstraint = Enum.SizeConstraint.RelativeXX
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(1, 0)
		c.Parent = f
		return f
	end
	local function round(f, px)
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, px)
		c.Parent = f
		return f
	end

	-- ciel
	local sunX = rng:NextNumber(0.2, 0.8)
	if theme == "Night" or theme == "Space" then
		for _ = 1, 16 do
			disc(
				rng:NextNumber(),
				rng:NextNumber(0, 0.6),
				rng:NextNumber(0.008, 0.02),
				look.glow,
				rng:NextNumber(0, 0.5)
			)
		end
	end
	disc(sunX, 0.24, 0.5, look.glow, 0.82)
	disc(sunX, 0.24, 0.3, look.glow, theme == "Space" and 0 or 0.1)
	if theme == "Space" then
		round(box(sunX - 0.25, 0.235, 0.5, 0.014, look.step), 6) -- anneau
	elseif theme == "Night" then
		disc(sunX + 0.07, 0.215, 0.26, look.sky) -- croissant
	end

	-- lointain
	if theme == "Night" then
		for i = 0, 6 do
			local h = rng:NextNumber(0.14, 0.34)
			box(i / 7, 0.78 - h, 0.12, h + 0.1, look.hill)
			for w = 0, 2 do
				if rng:NextNumber() > 0.35 then
					box(i / 7 + 0.03, 0.81 - h + w * 0.05, 0.025, 0.018, look.glow, 0.15)
				end
			end
		end
	else
		for i = 0, 2 do
			disc(
				i * 0.45 + rng:NextNumber(0, 0.12),
				rng:NextNumber(0.82, 0.92),
				rng:NextNumber(0.6, 0.85),
				look.hill,
				0.1 * i
			)
		end
	end
	-- premier plan propre au décor
	if theme == "Jungle" then
		for _, x in ipairs({ rng:NextNumber(0.06, 0.16), rng:NextNumber(0.82, 0.94) }) do
			box(x - 0.018, 0.56, 0.036, 0.32, rgb(96, 62, 46))
			disc(x, 0.55, 0.26, rgb(44, 140, 84))
			disc(x - 0.06, 0.59, 0.18, rgb(62, 168, 92))
		end
	elseif theme == "Candy" then
		for _, x in ipairs({ rng:NextNumber(0.08, 0.2), rng:NextNumber(0.8, 0.92) }) do
			box(x - 0.01, 0.56, 0.02, 0.3, Color3.new(1, 1, 1))
			disc(x, 0.55, 0.2, rgb(255, 92, 128))
			disc(x, 0.55, 0.12, rgb(255, 226, 236))
		end
	elseif theme == "Ice" then
		for _ = 1, 18 do
			disc(rng:NextNumber(), rng:NextNumber(0.05, 0.8), rng:NextNumber(0.012, 0.026), Color3.new(1, 1, 1), 0.15)
		end
	elseif theme == "Lava" then
		for _ = 1, 12 do
			disc(rng:NextNumber(), rng:NextNumber(0.2, 0.8), rng:NextNumber(0.01, 0.024), look.glow, 0.1)
		end
	end
	box(0, 0.86, 1, 0.14, look.ground)
	box(0, 0.86, 1, 0.012, look.glow, 0.6)

	-- parcours : quatre plateformes qui montent vers le drapeau
	local y = 0.78
	for i = 0, 3 do
		local x = 0.12 + i * 0.2
		round(box(x, y + 0.012, 0.16, 0.034, look.step:Lerp(Color3.new(0, 0, 0), 0.4)), 4)
		round(box(x, y, 0.16, 0.03, look.step), 4)
		if i < 3 then
			y -= rng:NextNumber(0.03, 0.075)
		else
			box(x + 0.07, y - 0.12, 0.012, 0.12, Color3.new(1, 1, 1))
			box(x + 0.082, y - 0.12, 0.075, 0.045, rgb(232, 98, 66))
		end
	end
	canvas.Parent = parent
	return canvas
end

return Posters
