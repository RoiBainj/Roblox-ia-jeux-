--!nonstrict
--[[
	AI_CORE_Sky — lumière, ciel et post-traitement, joués côté client.

	En ville : cycle jour → heure dorée → heure bleue → nuit → aube, calé sur l'horloge du serveur
	(Lighting.AIC_CityEpoch) : tous les joueurs voient la même heure. À la tombée du jour, les
	fenêtres s'allument une par une et les néons montent en intensité.
	Dans un jeu généré : ambiance fixe du thème (AIC_Theme du joueur), en fondu.

	Autres scripts : Lighting:GetAttribute("AIC_Night") donne le degré de nuit local (0 → 1).
	Les effets sont ceux que CityAtmosphere crée côté serveur ; ce script ne fait que les régler.
]]

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Attr = require(Shared:WaitForChild("Constants")).PlayerAttr

local player = Players.LocalPlayer
local rgb = Color3.fromRGB

local CYCLE = 960 -- secondes pour une journée complète
local TICK = 0.25

-- ------------------------------------------------------------------ palettes

-- bright, expo, env (lumière diffuse du ciel) : Lighting ; dens, haze, glare : Atmosphere ; cover : Clouds ; bloom, thr : Bloom
local LOOK = {
	gold = {
		bright = 2.8,
		expo = 0.12,
		env = 1,
		amb = rgb(104, 94, 112),
		out = rgb(132, 116, 130),
		shift = rgb(80, 36, 0),
		dens = 0.3,
		haze = 1.5,
		glare = 0.45,
		air = rgb(250, 210, 186),
		decay = rgb(208, 140, 146),
		cover = 0.56,
		cloud = rgb(255, 220, 200),
		bloom = 0.5,
		thr = 1.6,
		rays = 0.1,
		tint = rgb(255, 246, 234),
		sat = 0.14,
		con = 0.08,
		night = 0,
	},
	sunset = {
		bright = 3.2,
		expo = 0.55,
		env = 0.8,
		amb = rgb(112, 88, 106),
		out = rgb(140, 108, 124),
		shift = rgb(96, 40, 0),
		dens = 0.3,
		haze = 2.05,
		glare = 0.9,
		air = rgb(255, 184, 140),
		decay = rgb(236, 110, 112),
		cover = 0.56,
		cloud = rgb(255, 196, 176),
		bloom = 0.6,
		thr = 1.5,
		rays = 0.12,
		tint = rgb(255, 242, 228),
		sat = 0.16,
		con = 0.08,
		night = 0.2,
	},
	blue = {
		bright = 1.8,
		expo = 0.6,
		env = 0.9,
		amb = rgb(58, 52, 80),
		out = rgb(98, 92, 140),
		shift = rgb(24, 0, 30),
		dens = 0.32,
		haze = 1.7,
		glare = 0.2,
		air = rgb(206, 156, 200),
		decay = rgb(88, 64, 128),
		cover = 0.5,
		cloud = rgb(206, 170, 214),
		bloom = 0.7,
		thr = 1.35,
		rays = 0.04,
		tint = rgb(252, 246, 255),
		sat = 0.14,
		con = 0.08,
		night = 0.75,
	},
	night = {
		bright = 2,
		expo = 0.3,
		env = 0.8,
		amb = rgb(60, 56, 84),
		out = rgb(104, 98, 142),
		shift = rgb(0, 0, 0),
		dens = 0.27,
		haze = 1.2,
		glare = 0,
		air = rgb(128, 112, 164),
		decay = rgb(58, 44, 92),
		cover = 0.42,
		cloud = rgb(112, 104, 146),
		bloom = 0.55,
		thr = 1.6,
		rays = 0,
		tint = rgb(250, 246, 255),
		sat = 0.06,
		con = 0.1,
		night = 1,
	},
	dawn = {
		bright = 2.4,
		expo = 0.35,
		env = 0.8,
		amb = rgb(98, 84, 104),
		out = rgb(128, 110, 134),
		shift = rgb(60, 18, 14),
		dens = 0.36,
		haze = 1.9,
		glare = 0.35,
		air = rgb(248, 204, 198),
		decay = rgb(192, 134, 160),
		cover = 0.5,
		cloud = rgb(255, 208, 204),
		bloom = 0.55,
		thr = 1.55,
		rays = 0.09,
		tint = rgb(255, 246, 242),
		sat = 0.12,
		con = 0.05,
		night = 0.25,
	},
	day = {
		bright = 2.7,
		expo = 0,
		env = 0.8,
		amb = rgb(104, 104, 116),
		out = rgb(138, 138, 148),
		shift = rgb(24, 14, 0),
		dens = 0.26,
		haze = 0.9,
		glare = 0.1,
		air = rgb(206, 216, 230),
		decay = rgb(116, 130, 158),
		cover = 0.52,
		cloud = rgb(255, 255, 255),
		bloom = 0.35,
		thr = 1.9,
		rays = 0.05,
		tint = rgb(255, 252, 246),
		sat = 0.12,
		con = 0.06,
		night = 0,
	},
}

-- { moment du cycle (0 → 1), heure (continue, au-delà de 24 = lendemain), palette }
local KEYS = {
	{ 0.00, 17.30, LOOK.gold },
	{ 0.22, 17.74, LOOK.sunset },
	{ 0.32, 18.30, LOOK.blue },
	{ 0.40, 19.60, LOOK.night },
	{ 0.62, 28.00, LOOK.night },
	{ 0.70, 30.35, LOOK.dawn },
	{ 0.76, 31.60, LOOK.dawn },
	{ 0.82, 33.50, LOOK.day },
	{ 0.94, 39.00, LOOK.day },
	{ 1.00, 41.30, LOOK.gold },
}

local function variant(base, changes)
	local t = table.clone(base)
	for k, v in pairs(changes) do
		t[k] = v
	end
	return t
end

-- Ambiances des jeux générés : { heure, palette }
local THEMES = {
	Lava = {
		17.5, -- soleil encore au-dessus de l'horizon : les plateformes doivent rester lisibles
		variant(LOOK.gold, {
			bright = 2.6,
			amb = rgb(126, 92, 88),
			out = rgb(172, 118, 102),
			shift = rgb(90, 20, 0),
			dens = 0.42,
			haze = 2.6,
			air = rgb(230, 120, 80),
			decay = rgb(120, 40, 30),
			cover = 0.72,
			cloud = rgb(120, 70, 66),
			bloom = 0.9,
			thr = 1.2,
			con = 0.14,
			tint = rgb(255, 238, 226),
			night = 0.6,
		}),
	},
	Ice = {
		9.2,
		variant(LOOK.day, {
			expo = 0.05,
			out = rgb(132, 150, 176),
			dens = 0.36,
			haze = 1.6,
			air = rgb(206, 228, 250),
			decay = rgb(130, 160, 205),
			cloud = rgb(240, 248, 255),
			tint = rgb(240, 248, 255),
			sat = 0.04,
			bloom = 0.6,
		}),
	},
	Jungle = {
		10.2,
		variant(LOOK.day, {
			out = rgb(116, 136, 108),
			dens = 0.36,
			haze = 1.7,
			air = rgb(206, 226, 190),
			decay = rgb(110, 140, 104),
			rays = 0.16,
			tint = rgb(250, 255, 240),
			sat = 0.2,
		}),
	},
	Space = {
		0,
		variant(LOOK.night, {
			dens = 0.05,
			haze = 0,
			cover = 0,
			bloom = 1,
			thr = 1.1,
			air = rgb(90, 70, 150),
			decay = rgb(30, 20, 70),
			out = rgb(86, 82, 140),
			con = 0.14,
			sat = 0.24,
		}),
	},
	Candy = {
		16.2,
		variant(LOOK.dawn, {
			bright = 2.6,
			out = rgb(150, 126, 150),
			air = rgb(255, 206, 230),
			decay = rgb(190, 140, 200),
			cloud = rgb(255, 214, 236),
			tint = rgb(255, 244, 250),
			sat = 0.26,
			night = 0,
		}),
	},
	Night = { 0.5, LOOK.night },
}

local function mix(a, b, t, out)
	for k, v in pairs(a) do
		local w = b[k]
		out[k] = type(v) == "number" and v + (w - v) * t or v:Lerp(w, t)
	end
	return out
end

local function cityState(out)
	local epoch = Lighting:GetAttribute("AIC_CityEpoch") or 0
	local p = ((workspace:GetServerTimeNow() - epoch) / CYCLE) % 1
	for i = 1, #KEYS - 1 do
		local a, b = KEYS[i], KEYS[i + 1]
		if p < b[1] then
			local t = (p - a[1]) / (b[1] - a[1])
			mix(a[3], b[3], t * t * (3 - 2 * t), out)
			return (a[2] + (b[2] - a[2]) * t) % 24
		end
	end
	mix(LOOK.gold, LOOK.gold, 0, out)
	return KEYS[1][2]
end

-- ------------------------------------------------------------------ application

local lite = false -- téléphones : ni rayons ni nuages épais
local function refreshDevice()
	lite = UserInputService.PreferredInput == Enum.PreferredInput.Touch
end
refreshDevice()
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refreshDevice)

local function apply(clock, s)
	Lighting.ClockTime = clock
	Lighting.Brightness = s.bright
	Lighting.ExposureCompensation = s.expo
	Lighting.Ambient = s.amb
	Lighting.EnvironmentDiffuseScale = s.env
	Lighting.OutdoorAmbient = s.out
	Lighting.ColorShift_Top = s.shift
	local air = Lighting:FindFirstChild("AIC_Atmosphere")
	if air then
		air.Density, air.Haze, air.Glare = s.dens, s.haze, s.glare
		air.Color, air.Decay = s.air, s.decay
	end
	local bloom = Lighting:FindFirstChild("AIC_Bloom")
	if bloom then
		bloom.Intensity, bloom.Threshold = s.bloom * (lite and 0.6 or 1), s.thr
	end
	local rays = Lighting:FindFirstChild("AIC_SunRays")
	if rays then
		rays.Intensity = lite and 0 or s.rays
	end
	local grade = Lighting:FindFirstChild("AIC_ColorGrade")
	if grade then
		grade.TintColor, grade.Saturation, grade.Contrast = s.tint, s.sat, s.con
	end
	local clouds = workspace.Terrain:FindFirstChild("AIC_Clouds")
	if clouds then
		clouds.Cover, clouds.Color = s.cover, s.cloud
		clouds.Density = lite and 0.3 or 0.5
	end
end

-- ------------------------------------------------------------------ fenêtres et néons

local STEPS = 12 -- paliers : on ne touche aux pièces que lorsqu'un palier est franchi
local GLASS_OFF = rgb(96, 128, 160)
local lamps = {} -- [part] = { on = couleur allumée, at = seuil, window = bool }

local function track(tag, window)
	local function add(part)
		if part:IsA("BasePart") and not lamps[part] and part:IsDescendantOf(workspace) then
			local p = part.Position
			-- la teinte d'origine reste sur la pièce : les copies (reflets) la retrouvent
			local on = part:GetAttribute("AIC_On") or part.Color
			part:SetAttribute("AIC_On", on)
			lamps[part] = {
				on = on,
				at = 0.12 + 0.7 * ((math.floor(p.X * 7.3) + math.floor(p.Z * 3.7) + math.floor(p.Y * 5.1)) % 17) / 17,
				window = window,
			}
			lamps[part].fresh = true
		end
	end
	for _, part in ipairs(CollectionService:GetTagged(tag)) do
		add(part)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(add)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(function(part)
		lamps[part] = nil
	end)
end
track("AIC_NightWindow", true)
track("AIC_NightGlow", false)

local function light(part, e, night)
	if e.window then
		local lit = night >= e.at
		if lit ~= e.lit then
			e.lit = lit
			part.Material = lit and Enum.Material.Neon or Enum.Material.Glass
			part.Color = lit and e.on:Lerp(Color3.new(), 0.3) or GLASS_OFF
			part.Reflectance = lit and 0 or 0.35
		end
	else
		-- en plein jour les liserés restent colorés mais ne débordent pas
		part.Color = e.on:Lerp(Color3.new(), 0.42 * (1 - night))
	end
end

local lastStep
local function updateLamps(night)
	local step = math.floor(night * STEPS + 0.5)
	local all = step ~= lastStep
	lastStep = step
	local n = 0
	for part, e in pairs(lamps) do
		if all or e.fresh then
			e.fresh = nil
			light(part, e, step / STEPS)
			n += 1
			if n % 150 == 0 then
				task.wait()
			end
		end
	end
end

-- ------------------------------------------------------------------ boucle

local state, shown = {}, nil
local fade, from = 1, nil
local lastTheme = false
while true do
	local theme = player:GetAttribute(Attr.Theme)
	if theme ~= lastTheme then
		if lastTheme ~= false and shown then
			from, fade = table.clone(shown), 0 -- fondu de 2 s entre la ville et un jeu
		end
		lastTheme = theme
	end
	local preset = THEMES[theme]
	local clock
	if preset then
		clock = preset[1]
		mix(preset[2], preset[2], 0, state)
	else
		clock = cityState(state)
	end
	if fade < 1 then
		fade = math.min(1, fade + TICK / 2)
		shown = mix(from, state, fade, shown or {})
	else
		shown = mix(state, state, 0, shown or {})
	end
	apply(clock, shown)
	Lighting:SetAttribute("AIC_Night", shown.night)
	updateLamps(shown.night)
	task.wait(TICK)
end
