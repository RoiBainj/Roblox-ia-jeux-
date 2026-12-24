--!nonstrict
--[[
	AI_CORE_Intro — l'écran de chargement animé, premier script lancé chez le joueur (ReplicatedFirst).

	  1. prompt  : une demande s'écrit toute seule, « Crée-moi une ville de jeux », puis « Générer » ;
	  2. vol     : la ville jaillit du sol, le robot surfe entre les immeubles au rythme de la musique,
	               aussi longtemps que le vrai jeu charge (barre de progression réelle) ;
	  3. départ  : accélération, des carreaux couvrent l'écran ;
	  4. arrivée : ils s'ouvrent sur la vraie ville, la caméra plonge vers le joueur.

	Tout est dessiné avec des pièces et des cadres : aucune image à attendre. Le robot (Mascot) arrive
	dès que ReplicatedStorage est là.

	Attributs locaux du joueur :
	  AIC_Intro      = true pendant toute l'intro (AI_CORE_Start attend sa fin pour ouvrir son écran) ;
	  AIC_StartOpen  = true aussi : les boutons du jeu restent cachés ; AI_CORE_Start prend le relais ;
	  AIC_StartReady = posé par AI_CORE_Start quand la ville et le profil sont prêts.
]]

local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local StarterGui = game:GetService("StarterGui")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local TITLE = "DEVELOPER CITY"
local PROMPT = "Crée-moi une ville de jeux !"
local STATUS = {
	"On plante les gratte-ciel…",
	"On allume les néons…",
	"On réveille les robots…",
	"On cache des pièces partout…",
	"On branche les manettes…",
	"On gonfle les nuages…",
}
local MUSIC = "rbxassetid://9038584502" -- « Not Gonna Wait (b 30) », APM Music, Creator Store ; vide = silencieuse
local MUSIC_VOLUME = 0.45
local BPM = 126 -- mesuré sur un enregistrement ; le premier temps tombe au début du morceau
local SFX = { -- mêmes sons que UITheme.Sounds, pas encore chargé ici
	key = "rbxassetid://104534320339711",
	boom = "rbxassetid://115502179827523",
	coin = "rbxassetid://76897459785904",
	go = "rbxassetid://110484948692990",
}

local BOOM_AT = 2 -- secondes : la demande est écrite, la ville jaillit
local MIN_TIME = 8 -- même si tout est chargé, on laisse vivre l'animation
local MAX_TIME = 40 -- on entre quoi qu'il arrive
local LAUNCH_TIME = 1.25
local REVEAL_TIME = 2.4
local CAMERA_STEP = "AI_CORE_IntroCamera"

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local calm = GuiService.ReducedMotionEnabled
local motion = calm and 0 or 1

local INK = Color3.fromRGB(26, 22, 40)
local CORAL = Color3.fromRGB(244, 104, 66)
local GOLD = Color3.fromRGB(255, 201, 107)
local CYAN = Color3.fromRGB(86, 220, 255)
local PINK = Color3.fromRGB(255, 112, 176)
local WHITE = Color3.new(1, 1, 1)
local NIGHT = Color3.fromRGB(17, 14, 38)
local GROUND = Color3.fromRGB(46, 32, 88)

-- ------------------------------------------------------------------ outils

local function make(class, parent, props): any
	local x = Instance.new(class) :: any
	for k, v in pairs(props) do
		x[k] = v
	end
	x.Parent = parent
	return x
end

local function round(parent)
	make("UICorner", parent, { CornerRadius = UDim.new(1, 0) })
end

local function clamp01(x)
	return math.clamp(x, 0, 1)
end

local function smooth(x)
	x = clamp01(x)
	return x * x * (3 - 2 * x)
end

local function outBack(x)
	x = clamp01(x) - 1
	return 1 + 2.2 * x * x * x + 1.2 * x * x
end

local function outCubic(x)
	x = 1 - clamp01(x)
	return 1 - x * x * x
end

local function gradient(parent, rotation, ...)
	local keys, colors = {}, { ... }
	for i = 1, #colors, 2 do
		table.insert(keys, ColorSequenceKeypoint.new(colors[i], colors[i + 1]))
	end
	if colors[1] > 0 then
		table.insert(keys, 1, ColorSequenceKeypoint.new(0, colors[2]))
	end
	if colors[#colors - 1] < 1 then
		table.insert(keys, ColorSequenceKeypoint.new(1, colors[#colors]))
	end
	return make("UIGradient", parent, { Rotation = rotation, Color = ColorSequence.new(keys) })
end

local function coreGui(on)
	pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.All, on)
end

local soundFolder = make("Folder", SoundService, { Name = "AI_CORE_Intro" })
local sfxCache = {}
local function sfx(name, volume, pitch)
	local s = sfxCache[name]
	if not s then
		s = make("Sound", soundFolder, { Name = name, SoundId = SFX[name] })
		sfxCache[name] = s
	end
	s.Volume, s.PlaybackSpeed, s.TimePosition = volume, pitch or 1, 0
	s:Play()
end

-- ------------------------------------------------------------------ le ciel (2D, derrière la ville)

local gui = make("ScreenGui", nil, {
	Name = "AI_CORE_Intro",
	DisplayOrder = 1000,
	IgnoreGuiInset = true,
	ResetOnSpawn = false,
	ScreenInsets = Enum.ScreenInsets.None,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
})
-- arrête les clics destinés à la ville
local stage = make("TextButton", gui, {
	Name = "Stage",
	Active = true,
	AutoButtonColor = false,
	BackgroundColor3 = NIGHT,
	BorderSizePixel = 0,
	ClipsDescendants = true,
	Modal = true,
	Selectable = false,
	Size = UDim2.fromScale(1, 1),
	Text = "",
})

local CENTER = Vector2.new(0.5, 0.5)
local scene = make("Frame", stage, {
	Name = "Scene",
	BackgroundTransparency = 1,
	Size = UDim2.fromScale(1, 1),
	Visible = false,
})
-- la ligne d'horizon passe par le milieu de ce cadre
local sky = make("Frame", scene, { Name = "Sky", AnchorPoint = CENTER, BorderSizePixel = 0 })
gradient(
	sky,
	90,
	0,
	Color3.fromRGB(16, 12, 44),
	0.26,
	Color3.fromRGB(44, 24, 98),
	0.38,
	Color3.fromRGB(128, 44, 134),
	0.46,
	Color3.fromRGB(240, 92, 104),
	0.5,
	Color3.fromRGB(255, 188, 104),
	0.502,
	GROUND,
	1,
	GROUND
)
sky.BackgroundColor3 = WHITE

local stars = {}
for i = 1, 46 do
	local size = math.random(2, 5)
	local star = make("Frame", sky, {
		AnchorPoint = CENTER,
		BackgroundColor3 = i % 5 == 0 and GOLD or WHITE,
		BorderSizePixel = 0,
		Position = UDim2.fromScale(0.2 + math.random() * 0.6, 0.2 + math.random() * 0.2),
		Size = UDim2.fromOffset(size, size),
	})
	round(star)
	stars[i] = star
end

local sun = make("Frame", sky, {
	Name = "Sun",
	AnchorPoint = CENTER,
	BackgroundTransparency = 1,
	Position = UDim2.fromScale(0.5, 0.47),
	SizeConstraint = Enum.SizeConstraint.RelativeYY,
})
local rays = {}
for i = 1, 9 do
	local ray = make("Frame", sun, {
		AnchorPoint = CENTER,
		BackgroundColor3 = Color3.fromRGB(255, 196, 140),
		BorderSizePixel = 0,
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(5, i % 2 == 0 and 0.09 or 0.17),
	})
	make("UIGradient", ray, {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.5, 0.62),
			NumberSequenceKeypoint.new(1, 1),
		}),
	})
	rays[i] = ray
end
for i, size in ipairs({ 2, 1.6, 1.28 }) do
	round(make("Frame", sun, {
		AnchorPoint = CENTER,
		BackgroundColor3 = Color3.fromRGB(255, 150, 110),
		BackgroundTransparency = 0.94 - i * 0.05,
		BorderSizePixel = 0,
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(size, size),
	}))
end
local disc = make("Frame", sun, {
	BackgroundColor3 = WHITE,
	BorderSizePixel = 0,
	Size = UDim2.fromScale(1, 1),
})
round(disc)
gradient(disc, 90, 0, Color3.fromRGB(255, 240, 170), 0.5, Color3.fromRGB(255, 160, 96), 1, PINK)

-- immeubles lointains
for i = 0, 43 do
	local h = 0.012 + math.random() * 0.03 + (i % 7 == 0 and 0.018 or 0)
	make("Frame", sky, {
		AnchorPoint = Vector2.new(0, 1),
		BackgroundColor3 = Color3.fromRGB(92, 38, 118),
		BorderSizePixel = 0,
		Position = UDim2.fromScale(i / 44, 0.502),
		Size = UDim2.fromScale(1 / 44, h),
	})
end

-- ------------------------------------------------------------------ la ville (3D)

local view = make("ViewportFrame", scene, {
	Name = "City",
	Ambient = Color3.fromRGB(150, 138, 178),
	BackgroundTransparency = 1,
	LightColor = Color3.fromRGB(255, 226, 200),
	LightDirection = Vector3.new(-0.45, -0.7, -0.75),
	Size = UDim2.fromScale(1, 1),
})
local camera = make("Camera", view, { FieldOfView = 70 })
view.CurrentCamera = camera

local function newPart(color, size, shape): any
	return make("Part", view, {
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
		CFrame = CFrame.new(0, -900, 0),
		Color = color,
		Material = Enum.Material.SmoothPlastic,
		Shape = shape or Enum.PartType.Block,
		Size = size or Vector3.one,
	})
end

local ROWS = 13 -- rangées d'immeubles, recyclées devant la caméra
local ROW_GAP = 26
local GROW_TIME = 0.75
local STAND = CFrame.Angles(0, 0, math.pi / 2) -- un cylindre Roblox est couché : on le redresse
local SKINS = { -- { façade, étages éclairés }
	{ Color3.fromRGB(92, 70, 190), GOLD },
	{ Color3.fromRGB(44, 88, 196), CYAN },
	{ Color3.fromRGB(168, 58, 150), Color3.fromRGB(255, 168, 214) },
	{ CORAL, Color3.fromRGB(255, 236, 190) },
	{ Color3.fromRGB(26, 126, 148), Color3.fromRGB(140, 255, 214) },
	{ Color3.fromRGB(62, 52, 128), Color3.fromRGB(255, 150, 104) },
}

local slots = {}

-- redessine un immeuble : dimensions, couleurs et rangée au hasard
local function dress(slot, row)
	local skin = SKINS[math.random(#SKINS)]
	local w = slot.outer and math.random(18, 24) or math.random(13, 18)
	local h = slot.outer and math.random(52, 96) or math.random(18, 52)
	slot.row, slot.born, slot.done = row, nil, false
	slot.height, slot.color, slot.light = h, skin[1], skin[2]
	slot.x = slot.side * (slot.outer and 60 or 32)
	slot.z = -row * ROW_GAP
	slot.delay = math.random() * 0.18

	local function put(i, width, height, y, color)
		local item = slot.items[i]
		item.offset = CFrame.new(0, y, 0) * (slot.round and STAND or CFrame.identity)
		item.part.Size = slot.round and Vector3.new(height, width, width) or Vector3.new(width, height, width)
		item.part.Color = color
	end
	put(1, w, h + 14, h / 2 - 7, skin[1])
	put(2, w + 1.6, 1.4, h, skin[2])
	for i = 3, #slot.items - 1 do
		put(i, w + 0.5, 1.7, h * (i - 2) / (#slot.items - 2), skin[2])
	end
	local top = slot.items[#slot.items]
	top.part.Size = Vector3.one * w * 0.42
	top.part.Color = GOLD
	top.offset = CFrame.new(0, h + w * 0.36, 0) * CFrame.Angles(0.6, 0.5, 0.4)
end

local function lift(slot, y)
	local base = CFrame.new(slot.x, y, slot.z)
	for _, item in ipairs(slot.items) do
		item.part.CFrame = base * item.offset
	end
end

for row = 0, ROWS - 1 do
	for _, side in ipairs({ -1, 1 }) do
		for _, outer in ipairs({ false, true }) do
			local slot = { side = side, outer = outer, round = (row + side) % 3 == 0, items = {} }
			for i = 1, outer and 5 or 7 do
				slot.items[i] = { part = newPart(WHITE) }
			end
			if slot.round then
				for i = 1, #slot.items - 1 do
					slot.items[i].part.Shape = Enum.PartType.Cylinder
				end
			end
			if row % 2 == 0 then
				slot.items[#slot.items].part.Shape = Enum.PartType.Ball
			end
			dress(slot, row + 1)
			table.insert(slots, slot)
		end
	end
end

-- sol, route et lignes de vitesse : le décor suit la caméra par pas entiers
local floorPart = newPart(GROUND, Vector3.new(2040, 1, 2040))
local road = newPart(Color3.fromRGB(28, 22, 58), Vector3.new(26, 0.2, 2040))
local curbs = { newPart(CORAL, Vector3.new(0.7, 0.8, 900)), newPart(CYAN, Vector3.new(0.7, 0.8, 900)) }
local dashes = {}
for i = 1, 22 do
	dashes[i] = newPart(GOLD, Vector3.new(0.8, 0.12, 7))
end

-- portiques lumineux au-dessus de la route
local ARCH_GAP = 156
local arches = {}
for i, color in ipairs({ CYAN, GOLD, PINK }) do
	arches[i] = {
		index = i,
		parts = {
			newPart(color, Vector3.new(1.8, 40, 1.8)),
			newPart(color, Vector3.new(1.8, 40, 1.8)),
			newPart(color, Vector3.new(33.8, 1.8, 1.8)),
		},
	}
end

-- le surf et sa traînée
local board = {
	{ newPart(GOLD, Vector3.new(3, 0.4, 4.6)), CFrame.identity },
	{ newPart(GOLD, Vector3.new(0.4, 3, 3), Enum.PartType.Cylinder), CFrame.new(0, 0, -2.3) * STAND },
	{ newPart(GOLD, Vector3.new(0.4, 3, 3), Enum.PartType.Cylinder), CFrame.new(0, 0, 2.3) * STAND },
	{ newPart(CORAL, Vector3.new(0.8, 0.46, 6.6)), CFrame.identity },
	{ newPart(CYAN, Vector3.new(2, 0.3, 5)), CFrame.new(0, -0.3, 0) },
}
local trail = {}
for i = 1, 34 do
	trail[i] = { part = newPart(WHITE, Vector3.one, Enum.PartType.Ball), age = 9, at = Vector3.zero }
end
local COINS = 12
local coins = {}
for i = 1, COINS do
	coins[i] = { part = newPart(GOLD, Vector3.new(0.4, 2.4, 2.4), Enum.PartType.Cylinder) }
end

-- ------------------------------------------------------------------ titre, barre, effets (2D, devant)

local hud = make("Frame", stage, { Name = "Hud", BackgroundTransparency = 1, ZIndex = 5 })
local hudScale = make("UIScale", hud, {})

local streaks = {}
for i = 1, 26 do
	local line = make("Frame", scene, {
		AnchorPoint = CENTER,
		BackgroundColor3 = i % 4 == 0 and GOLD or WHITE,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 3,
	})
	round(line)
	streaks[i] = { frame = line, angle = i / 26 * math.pi * 2 + math.random() * 0.2, r = math.random() }
end

local rings = {}
for i, color in ipairs({ WHITE, GOLD, CORAL }) do
	local ring = make("Frame", stage, {
		AnchorPoint = CENTER,
		BackgroundTransparency = 1,
		Position = UDim2.fromScale(0.5, 0.5),
		Visible = false,
		ZIndex = 4,
	})
	round(ring)
	rings[i] = { frame = ring, stroke = make("UIStroke", ring, { Color = color, Thickness = 20 }) }
end
local flash = make("Frame", stage, {
	Name = "Flash",
	BackgroundColor3 = Color3.fromRGB(255, 236, 214),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	Size = UDim2.fromScale(1, 1),
	ZIndex = 8,
})

-- la demande écrite à l'IA
local promptBox = make("Frame", hud, {
	Name = "Prompt",
	AnchorPoint = CENTER,
	BackgroundColor3 = Color3.fromRGB(31, 33, 51),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(780, 100),
})
round(promptBox)
local promptEdge = make("UIStroke", promptBox, { Color = WHITE, Thickness = 5 })
local promptGlow = gradient(promptEdge, 0, 0, CORAL, 0.5, GOLD, 1, CYAN)
local promptScale = make("UIScale", promptBox, {})
local promptText = make("TextLabel", promptBox, {
	BackgroundTransparency = 1,
	Font = Enum.Font.FredokaOne,
	Position = UDim2.fromOffset(44, 0),
	Size = UDim2.new(1, -250, 1, 0),
	Text = "",
	TextColor3 = WHITE,
	TextSize = 36,
	TextXAlignment = Enum.TextXAlignment.Left,
})
local promptButton = make("TextLabel", promptBox, {
	AnchorPoint = CENTER,
	BackgroundColor3 = CORAL,
	Font = Enum.Font.FredokaOne,
	Position = UDim2.new(1, -106, 0.5, 0),
	Size = UDim2.fromOffset(180, 70),
	Text = "Générer",
	TextColor3 = WHITE,
	TextSize = 32,
})
round(promptButton)
local buttonScale = make("UIScale", promptButton, {})

-- le titre, lettre par lettre
local TITLE_SIZE = 116
local titleBox = make("Frame", hud, {
	Name = "Title",
	AnchorPoint = Vector2.new(0.5, 0),
	BackgroundTransparency = 1,
	Position = UDim2.new(0.5, 0, 0, 54),
	Visible = false,
})
local letters = {}
do
	local x = 0
	for i = 1, #TITLE do
		local char = TITLE:sub(i, i)
		if char == " " then
			x += TITLE_SIZE * 0.34
		else
			local width = TextService:GetTextSize(char, TITLE_SIZE, Enum.Font.FredokaOne, Vector2.new(500, 500)).X
			local holder = make("Frame", titleBox, {
				AnchorPoint = CENTER,
				BackgroundTransparency = 1,
				Size = UDim2.fromOffset(width, TITLE_SIZE),
			})
			local scale = make("UIScale", holder, {})
			for layer = 1, 2 do -- 1 : épaisseur sombre dessous ; 2 : la lettre
				local label = make("TextLabel", holder, {
					BackgroundTransparency = 1,
					Font = Enum.Font.FredokaOne,
					Position = UDim2.fromOffset(0, layer == 1 and 9 or 0),
					Size = UDim2.fromScale(1, 1),
					Text = char,
					TextColor3 = layer == 1 and INK or WHITE,
					TextSize = TITLE_SIZE,
					ZIndex = layer,
				})
				make("UIStroke", label, { Color = INK, Thickness = 8 })
				if layer == 2 then
					local second = i > 10
					gradient(label, 90, 0.2, second and GOLD or WHITE, 0.85, second and CORAL or GOLD)
				end
			end
			table.insert(letters, { holder = holder, scale = scale, x = x + width / 2 })
			x += width + 3
		end
	end
	titleBox.Size = UDim2.fromOffset(x, TITLE_SIZE)
end

-- la barre de chargement
local BAR_WIDTH = 640
local bar = make("Frame", hud, {
	Name = "Bar",
	AnchorPoint = Vector2.new(0.5, 1),
	BackgroundTransparency = 1,
	Position = UDim2.new(0.5, 0, 1, 140),
	Size = UDim2.fromOffset(BAR_WIDTH, 84),
})
local status = make("TextLabel", bar, {
	BackgroundTransparency = 1,
	Font = Enum.Font.FredokaOne,
	Size = UDim2.new(1, -90, 0, 40),
	Text = STATUS[1],
	TextColor3 = WHITE,
	TextSize = 30,
	TextXAlignment = Enum.TextXAlignment.Left,
})
make("UIStroke", status, { Color = INK, Thickness = 4 })
local percent = make("TextLabel", bar, {
	AnchorPoint = Vector2.new(1, 0),
	BackgroundTransparency = 1,
	Font = Enum.Font.FredokaOne,
	Position = UDim2.fromScale(1, 0),
	Size = UDim2.fromOffset(110, 40),
	Text = "0 %",
	TextColor3 = GOLD,
	TextSize = 34,
	TextXAlignment = Enum.TextXAlignment.Right,
})
make("UIStroke", percent, { Color = INK, Thickness = 4 })
local track = make("Frame", bar, {
	BackgroundColor3 = INK,
	Position = UDim2.fromOffset(0, 48),
	Size = UDim2.new(1, 0, 0, 30),
})
round(track)
make("UIStroke", track, { Color = INK, Thickness = 5 })
local fill = make("Frame", track, { BackgroundColor3 = WHITE, Size = UDim2.fromScale(0.05, 1) })
round(fill)
gradient(fill, 0, 0, CORAL, 1, GOLD)
local shine = make("Frame", fill, {
	BackgroundColor3 = WHITE,
	BackgroundTransparency = 0.55,
	Position = UDim2.fromOffset(10, 5),
	Size = UDim2.new(1, -20, 0, 7),
})
round(shine)
local token = make("TextLabel", track, { -- la pièce DevBux roule au bout de la barre
	AnchorPoint = CENTER,
	BackgroundColor3 = GOLD,
	Font = Enum.Font.FredokaOne,
	Size = UDim2.fromOffset(50, 50),
	Text = "D",
	TextColor3 = Color3.fromRGB(150, 84, 20),
	TextSize = 32,
	ZIndex = 3,
})
round(token)
make("UIStroke", token, { ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Color = INK, Thickness = 5 })

-- les carreaux de la transition
local COLUMNS, LINES = 14, 8
local TILE_COLORS = { CORAL, Color3.fromRGB(255, 142, 82), GOLD, Color3.fromRGB(138, 104, 250), PINK }
local tiles = {}
local tileLayer = make("Frame", gui, {
	Name = "Tiles",
	BackgroundTransparency = 1,
	Size = UDim2.fromScale(1, 1),
	Visible = false,
	ZIndex = 10,
})
for c = 1, COLUMNS do
	for l = 1, LINES do
		local x, y = (c - 0.5) / COLUMNS, (l - 0.5) / LINES
		local tile = make("Frame", tileLayer, {
			AnchorPoint = CENTER,
			BackgroundColor3 = TILE_COLORS[(c + l * 2) % #TILE_COLORS + 1],
			BorderSizePixel = 0,
			Position = UDim2.fromScale(x, y),
			Size = UDim2.new(),
		})
		table.insert(tiles, {
			frame = tile,
			cover = (x + 1 - y) / 2, -- monte en diagonale
			open = math.sqrt((x - 0.5) ^ 2 + (y - 0.5) ^ 2) / 0.71, -- s'ouvre depuis le centre
		})
	end
end

-- 0 = rien, 1 = écran couvert ; `order` : ordre de passage des carreaux
local function paintTiles(amount, order)
	for _, tile in ipairs(tiles) do
		local k = smooth(amount * 1.8 - tile[order] * 0.8)
		tile.frame.Size = UDim2.new(k / COLUMNS, k > 0 and 2 or 0, k / LINES, k > 0 and 2 or 0)
		tile.frame.Rotation = (1 - k) * 90 * motion
		tile.frame.Visible = k > 0.01
	end
end

local screen = Vector2.new(1280, 720)
local function fit()
	local size = gui.AbsoluteSize
	if size.X > 1 then
		screen = size
	end
	local s = math.min(screen.Y / 720, screen.X / 1060)
	hudScale.Scale = s
	hud.Size = UDim2.fromScale(1 / s, 1 / s)
end

-- ------------------------------------------------------------------ chargement réel

local Mascot = nil
task.spawn(function()
	local shared = ReplicatedStorage:WaitForChild("AI_CORE_Shared")
	local module = shared:WaitForChild("Mascot")
	shared:WaitForChild("UITheme")
	Mascot = require(module)
end)

local function rootPart()
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart")
end

local function isReady()
	return player:GetAttribute("AIC_StartReady") == true and game:IsLoaded() and rootPart() ~= nil
end

-- part déjà chargée, d'après de vraies étapes
local function loaded()
	local done = 0.12
	done += Mascot and 0.16 or 0
	done += game:IsLoaded() and 0.2 or 0
	done += Workspace:FindFirstChild("AI_CORE_Hub") and 0.24 or 0
	done += rootPart() and 0.12 or 0
	done += player:GetAttribute("AIC_StartReady") == true and 0.16 or 0
	return done
end

-- ------------------------------------------------------------------ animation

local clock = 0 -- secondes d'animation : une image très longue ne fait pas sauter la scène
local beat, pulse = 0, 0 -- temps de la musique ; 1 au début de chaque temps, puis retombe
local music = nil
local camZ, speed = 0, 0
local wave = 0 -- distance déjà atteinte par la ville qui jaillit
local boost = 0 -- 0 = croisière, 1 = départ
local kick = 0 -- secousse de l'objectif
local shown, stageAt, lastLoaded = 0, 0, 0
local robot = nil
local robotAt = 0
local spinFrom, spinAt = 0, -9
local yaw = math.rad(152) -- le robot surfe de côté, tourné vers la caméra
local roll = 0
local trailNext, trailTimer = 1, 0

local function pathX(z)
	return math.sin(z * 0.021) * 6.5
end

local function stepCity(dt)
	wave = math.min(wave + dt * 330, 292)
	for _, slot in ipairs(slots) do
		if slot.z > camZ + 14 then
			dress(slot, slot.row + ROWS)
			lift(slot, -400)
		end
		if not slot.born and camZ - slot.z < wave then
			slot.born = clock + slot.delay
		end
		if slot.born and not slot.done then
			local k = (clock - slot.born) / GROW_TIME
			if k > 0 then
				lift(slot, -(slot.height + 14) * (1 - outBack(k)))
				local hot = clamp01(1.25 - k)
				slot.items[1].part.Color = slot.color:Lerp(slot.light, hot)
				slot.done = k >= 1.3
			end
		end
	end

	floorPart.CFrame = CFrame.new(0, -0.5, camZ)
	road.CFrame = CFrame.new(0, 0, camZ)
	curbs[1].CFrame = CFrame.new(-13, 0.3, camZ - 400)
	curbs[2].CFrame = CFrame.new(13, 0.3, camZ - 400)
	local first = math.floor(camZ / 16) * 16 + 16
	for i, dash in ipairs(dashes) do
		dash.CFrame = CFrame.new(0, 0.12, first - i * 16)
	end
	for _, arch in ipairs(arches) do
		local z = -arch.index * ARCH_GAP
		if z > camZ + 4 then
			arch.index += #arches
			arch.born = nil
			kick = 1
			z = -arch.index * ARCH_GAP
		end
		if not arch.born and camZ - z < wave then
			arch.born = clock
		end
		local y = arch.born and -44 * (1 - outBack((clock - arch.born) / 0.9)) or -400
		arch.parts[1].CFrame = CFrame.new(-16, y + 4, z)
		arch.parts[2].CFrame = CFrame.new(16, y + 4, z)
		arch.parts[3].CFrame = CFrame.new(0, y + 24, z)
	end
end

local function stepRobot(dt)
	local z = camZ - 14.5 - boost * boost * 46
	if Mascot and not robot then
		robot = Mascot.new(view)
		robotAt = clock
	end
	-- toutes les deux mesures : saut et vrille
	local bar8 = math.floor(beat / 8)
	if bar8 ~= spinFrom and clock > BOOM_AT + 1 then
		spinFrom, spinAt = bar8, clock
	end
	local turn = clamp01((clock - spinAt) / 0.85)
	local hop = math.sin(turn * math.pi) * 5 * motion
	local x = pathX(z)
	local lean = math.cos(z * 0.021) * 0.24 * motion
	local y = 2.6 + math.sin(clock * 3.1) * 0.3 * motion + hop
	local base = CFrame.new(x, y, z) * CFrame.Angles(turn < 1 and math.sin(turn * math.pi) * 0.3 or 0, lean, lean)
	for _, piece in ipairs(board) do
		piece[1].CFrame = base * piece[2]
	end
	if robot then
		local drop = 1 - outCubic((clock - robotAt) / 0.7) -- il tombe du ciel sur sa planche
		local side = spinFrom % 2 == 0 and 1 or -1
		local from = -side * yaw
		local angle = turn < 1 and from + (side * yaw + math.pi * 2 * side - from) * smooth(turn) or side * yaw
		if drop > 0 then
			robot.pose = "jump"
		elseif turn < 1 or boost > 0 then
			robot.pose = "cheer"
		else
			robot.pose = math.floor(beat / 4) % 2 == 0 and "wave" or "show"
		end
		if turn >= 1 and spinAt > 0 then
			robot:bounce(0.3)
			spinAt = -9
		end
		robot.cframe = base * CFrame.new(0, 0.25 + drop * 26, 0) * CFrame.Angles(0, angle, 0)
		robot.scale = 1.3
		robot:step(dt)
	end

	trailTimer -= dt
	while trailTimer <= 0 do -- plusieurs par image si besoin : la traînée reste continue
		trailTimer += 0.012
		local puff = trail[trailNext]
		trailNext = trailNext % #trail + 1
		puff.age = 0
		puff.at = (base * CFrame.new((math.random() - 0.5) * 1.5, -0.1, 3.4 - trailTimer * speed)).Position
		puff.part.Color = trailNext % 3 == 0 and CYAN or trailNext % 3 == 1 and GOLD or CORAL
	end
	for _, puff in ipairs(trail) do
		puff.age += dt
		local size = 1.1 * (1 - puff.age / 0.4)
		puff.part.Size = Vector3.one * math.max(size, 0.05)
		puff.part.CFrame = size > 0 and CFrame.new(puff.at) or CFrame.new(0, -900, 0)
	end

	-- pièces posées sur la trajectoire, par groupes de six
	for i, coin in ipairs(coins) do
		if not coin.z then
			coin.z = -90 - i * 5 - math.floor((i - 1) / 6) * 60
		end
		if z < coin.z then
			coin.z -= 180
			if boost == 0 and coin.seen then
				sfx("coin", 0.16, 1 + (i % 6) * 0.09)
			end
			coin.seen = true
		end
		coin.part.CFrame = camZ - coin.z < wave
				and CFrame.new(pathX(coin.z), 4.4 + math.sin(coin.z) * 0.4, coin.z) * CFrame.Angles(0, clock * 5, 0)
			or CFrame.new(0, -900, 0)
	end
	return x, z
end

local function stepCamera(dt, x, z)
	kick = math.max(0, kick - dt * 2.6)
	-- au début la caméra domine la rue, puis plonge derrière le robot
	local dive = 1 - smooth((clock - BOOM_AT) / 1.9)
	local at = Vector3.new(
		x * 0.45 + math.sin(clock * 0.55) * 6 * motion,
		7.6 + math.sin(clock * 0.41) * 2 * motion + dive * 44,
		camZ + dive * 10
	)
	local goal = Vector3.new(x * 0.7, 5.6 - dive * 6, z - 16)
	roll += ((x - pathX(z - 14)) * 0.02 * motion - roll) * math.min(1, dt * 4)
	local shake = (kick * 0.12 + math.max(0, 0.5 - (clock - BOOM_AT)) * 1.6) * motion
	local jitter = Vector3.new(math.noise(clock * 19, 1), math.noise(clock * 19, 7), 0) * shake
	camera.CFrame = CFrame.lookAt(at + jitter, goal) * CFrame.Angles(0, 0, roll)
	local fov = 68 + (kick * 5 - pulse * 1.6 + boost * 36) * motion
	camera.FieldOfView = fov

	local pitch = math.asin(camera.CFrame.LookVector.Y)
	local turnX = math.atan2(camera.CFrame.LookVector.X, -camera.CFrame.LookVector.Z)
	local focal = screen.Y / 2 / math.tan(math.rad(fov / 2))
	sky.Position = UDim2.new(0.5, -math.tan(turnX) * focal, 0.5, math.tan(pitch) * focal)
	sky.Size = UDim2.fromOffset(math.max(screen.X * 1.9, screen.Y * 3), screen.Y * 4)
	sky.Rotation = math.deg(roll)
	local size = 0.105 + pulse * 0.005 * motion
	sun.Size = UDim2.fromScale(size, size)
	for i, ray in ipairs(rays) do
		ray.Rotation = i * 20 + clock * 7 * motion
	end
	for i = 1, #stars, 3 do
		stars[i].BackgroundTransparency = 0.35 + math.sin(clock * 2.4 + i) * 0.35
	end
end

local function stepFront(dt)
	local since = clock - BOOM_AT
	-- éclair et anneaux du départ
	flash.BackgroundTransparency = calm and 1 or clamp01(0.1 + since / 0.45)
	for i, ring in ipairs(rings) do
		local k = (since - (i - 1) * 0.09) / 0.75
		ring.frame.Visible = k > 0 and k < 1 and not calm
		if ring.frame.Visible then
			local size = outCubic(k) * screen.X * 1.3
			ring.frame.Size = UDim2.fromOffset(size, size)
			ring.stroke.Transparency = k
			ring.stroke.Thickness = 34 * (1 - k) + 1
		end
	end
	-- traits de vitesse
	local power = math.max(boost, 0.7 - since * 0.5, kick * 0.5, 0.12) * motion
	for _, streak in ipairs(streaks) do
		streak.r += dt * (0.7 + power * 2.4)
		if streak.r > 1 then
			streak.r = 0
			streak.angle += 0.7
		end
		local r = (0.28 + streak.r * 0.6) * screen.X * 0.8
		local line = streak.frame
		line.Position = UDim2.new(0.5, math.cos(streak.angle) * r, 0.46, math.sin(streak.angle) * r)
		line.Rotation = math.deg(streak.angle)
		line.Size = UDim2.fromOffset((40 + streak.r * 190) * (0.5 + power), 1 + streak.r * 4)
		line.BackgroundTransparency = 1 - power * streak.r * 0.75
	end

	-- titre : les lettres tombent une par une, puis dansent en vague
	titleBox.Visible = true
	for i, letter in ipairs(letters) do
		local k = (since - 0.12 - i * 0.055) / 0.42
		letter.holder.Visible = k > 0
		local hop = math.max(0, math.sin((beat - i * 0.09) * math.pi)) ^ 6 * 13 * motion
		local away = boost * boost
		letter.scale.Scale = (k < 1 and 1 + 2.4 * (1 - outBack(k)) or 1) * (1 + away * 0.8)
		letter.holder.Rotation = k < 1 and (1 - outCubic(k)) * (i % 2 == 0 and 40 or -40) * motion or 0
		letter.holder.Position = UDim2.fromOffset(
			letter.x + (letter.x - titleBox.Size.X.Offset / 2) * away * 1.2,
			TITLE_SIZE / 2 - hop - away * 240
		)
	end

	-- barre : suit les vraies étapes, et avance doucement entre deux
	local done = loaded()
	if done ~= lastLoaded then
		lastLoaded, stageAt = done, clock
	end
	local goal = boost > 0 and 1 or math.min(0.97, done + 0.14 * (1 - math.exp(-(clock - stageAt) / 5)))
	-- l'animation dure au moins MIN_TIME : la barre ne reste pas pleine à attendre
	if boost == 0 then
		goal = math.min(goal, 0.1 + 0.89 * clock / MIN_TIME)
	end
	shown = math.max(shown, shown + (goal - shown) * (1 - math.exp(-(boost > 0 and 12 or 3.5) * dt)))
	fill.Size = UDim2.fromScale(math.max(shown, 0.05), 1)
	token.Position = UDim2.new(math.max(shown, 0.05), -6, 0.5, -pulse * 5 * motion)
	token.Rotation = shown * 1080 * motion
	percent.Text = math.floor(shown * 100 + 0.5) .. " %"
	local rise = outBack((since - 0.5) / 0.5)
	bar.Position = UDim2.new(0.5, 0, 1, 140 - 176 * rise + boost * boost * 260)
	local turn = math.max(since, 0) / 2.3
	local text = boost > 0 and "C'est parti !" or STATUS[math.floor(turn) % #STATUS + 1]
	if status.Text ~= text then
		status.Text = text
	end
	status.Position = UDim2.fromOffset(0, boost == 0 and (1 - outCubic(turn % 1 * 7)) * 14 * motion or 0)
end

-- la demande s'écrit, le bouton s'enfonce
local typed = 0
local characters = utf8.len(PROMPT) or #PROMPT
local function stepPrompt()
	local appear = outBack(clock / 0.35)
	local count = math.floor(clamp01((clock - 0.3) / 1.15) * characters)
	if count ~= typed then
		typed = count
		if count % 3 == 1 then
			sfx("key", 0.2, 1.3 + math.random() * 0.4)
		end
	end
	local cut = utf8.offset(PROMPT, count + 1) or #PROMPT + 1
	promptText.Text = PROMPT:sub(1, cut - 1) .. (clock * 3 % 1 < 0.6 and "|" or "")
	promptGlow.Rotation = clock * 200 * motion
	local press = clamp01((clock - 1.6) / 0.12)
	buttonScale.Scale = 1 - 0.14 * math.sin(press * math.pi / 2)
	-- tout se tasse juste avant l'explosion
	local squeeze = clamp01((clock - 1.74) / (BOOM_AT - 1.74))
	promptScale.Scale = math.max(0.01, appear * (1 - 0.3 * squeeze * motion))
	promptBox.Rotation = math.sin(clock * 60) * 1.6 * squeeze * motion
end

local function nextFrame()
	local dt = math.min(RunService.RenderStepped:Wait(), 1 / 20)
	clock += dt
	-- le tempo suit la musique si elle joue
	if music and music.IsPlaying and music.TimePosition > 0 then
		beat = music.TimePosition * BPM / 60
	else
		beat += dt * BPM / 60
	end
	pulse = (1 - beat % 1) ^ 3
	return dt
end

local function stepFlight(dt)
	speed += ((58 + boost * 230) * (calm and 0.45 or 1) - speed) * math.min(1, dt * 3)
	camZ -= speed * dt
	stepCity(dt)
	local x, z = stepRobot(dt)
	stepCamera(dt, x, z)
	stepFront(dt)
end

-- ------------------------------------------------------------------ arrivée dans la vraie ville

-- Caméra du jeu pendant l'intro : tournée vers le ciel vide, sinon Roblox dessine aussi la vraie
-- ville derrière l'écran (deux fois moins d'images par seconde).
local AWAY_VIEW = CFrame.lookAt(Vector3.new(0, 9000, 0), Vector3.new(0, 20000, 1))
local gameView = AWAY_VIEW

local function holdCamera()
	RunService:BindToRenderStep(CAMERA_STEP, Enum.RenderPriority.Camera.Value + 1, function()
		local real = Workspace.CurrentCamera
		if real then
			real.CameraType = Enum.CameraType.Scriptable
			real.CFrame = gameView
		end
	end)
end

local function releaseCamera()
	RunService:UnbindFromRenderStep(CAMERA_STEP)
	local real = Workspace.CurrentCamera
	if real and real.CameraType == Enum.CameraType.Scriptable then
		real.CameraType = Enum.CameraType.Custom
	end
end

-- la plongée vers le joueur : 0 = au-dessus de la place, 1 = juste derrière lui
local function swoop(k)
	local root = rootPart()
	if root then
		local at = root.CFrame
		local goal = CFrame.lookAt((at * CFrame.new(0, 5.5, 12)).Position, at.Position + Vector3.new(0, 1.5, 0))
		local from = CFrame.lookAt((at * CFrame.new(34, 62, 78)).Position, at.Position + Vector3.new(0, 8, 0))
		gameView = from:Lerp(goal, k)
	end
end

local function reveal()
	local started = os.clock()
	local blur = make("BlurEffect", Lighting, { Name = "AI_CORE_IntroBlur", Size = 0 })
	stage:Destroy()
	while os.clock() - started < REVEAL_TIME do
		local t = os.clock() - started
		local k = calm and 1 or smooth(t / REVEAL_TIME)
		swoop(k)
		blur.Size = (1 - k) * 10
		paintTiles(1 - clamp01((t - 0.12) / 0.95), "open")
		RunService.RenderStepped:Wait()
	end
	blur:Destroy()
end

-- ------------------------------------------------------------------ déroulé

local function run()
	coreGui(false)
	gui.Parent = playerGui
	holdCamera()
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
	ReplicatedFirst:RemoveDefaultLoadingScreen()

	if MUSIC ~= "" then
		music = make("Sound", soundFolder, { Name = "Music", Looped = true, SoundId = MUSIC, Volume = MUSIC_VOLUME })
	end

	while clock < BOOM_AT do
		nextFrame()
		stepPrompt()
	end

	promptBox.Visible = false
	scene.Visible = true
	if music then
		music:Play()
	end
	sfx("boom", 0.6)
	local limit = os.clock() + MAX_TIME
	while clock < MIN_TIME or not (isReady() or os.clock() > limit) do
		stepFlight(nextFrame())
	end

	sfx("go", 0.6)
	if music then
		TweenService:Create(music, TweenInfo.new(LAUNCH_TIME + REVEAL_TIME), { Volume = 0 }):Play()
	end
	local from = clock
	tileLayer.Visible = true
	swoop(calm and 1 or 0) -- la vraie ville se prépare pendant que les carreaux couvrent l'écran
	while clock < from + LAUNCH_TIME do
		local dt = nextFrame()
		local k = (clock - from) / LAUNCH_TIME
		boost = math.max(0.01, k)
		stepFlight(dt)
		paintTiles(clamp01((k - 0.45) / 0.5), "cover")
	end
	paintTiles(1, "cover")
	RunService.RenderStepped:Wait()
	reveal()
end

-- posés seulement maintenant : si la construction plus haut échouait, le jeu s'ouvrirait normalement
player:SetAttribute("AIC_Intro", true)
player:SetAttribute("AIC_StartOpen", true)
ProximityPromptService.Enabled = false
local touchControls = GuiService.TouchControlsEnabled
GuiService.TouchControlsEnabled = false

local ok, message = xpcall(run, debug.traceback)
if not ok then
	warn("[AI_CORE] Intro interrompue : " .. tostring(message))
end

-- quoi qu'il se soit passé, le jeu est rendu au joueur
releaseCamera()
ReplicatedFirst:RemoveDefaultLoadingScreen()
gui:Destroy()
soundFolder:Destroy()
GuiService.TouchControlsEnabled = touchControls
ProximityPromptService.Enabled = true
coreGui(true)
player:SetAttribute("AIC_Intro", nil)
if player:GetAttribute("AIC_StartReady") ~= true then
	player:SetAttribute("AIC_StartOpen", nil) -- AI_CORE_Start n'est pas prêt : on ne cache rien pour rien
end
