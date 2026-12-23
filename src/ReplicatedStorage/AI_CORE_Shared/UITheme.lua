--!nonstrict
--[[
	UITheme — thème d'interface de Developer City + palette sonore UI.

	Règles :
	  - Surfaces bleu nuit (le ciel de la ville), du plus profond au plus relevé. Le corail est
	    réservé à l'action principale ; l'or (accent2) à l'argent et aux récompenses.
	  - Relief : chaque bouton a une tranche sombre sous sa face ; la face s'enfonce à l'appui et
	    se soulève au survol. Les panneaux ont une ombre douce et un filet éclairé par le haut.
	  - Mouvement court (0,1 à 0,3 s) et utile : apparition (pop), compteurs, confettis de
	    réussite. Tout passe par UITheme.tween, qui respecte le réglage Roblox « réduire les
	    animations ».
	  - Tuiles colorées (UITheme.tile) : une couleur par application ou par famille d'articles.
	  - Texte : Fredoka One pour les titres, boutons et montants, BuilderSans pour lire, police à chasse fixe (Code) pour les statuts et
	    méta-informations, comme dans un terminal.
	  - Sons : 6 catégories (Hover, Press, Open, Close, Success, Fail), un seul son par catégorie à
	    la fois, tous dans le SoundGroup « UI ». Success ne se joue que sur une confirmation du
	    serveur (c'est à l'appelant de respecter ça : jamais sur un clic).

	Module CLIENT (utilise SoundService / TweenService côté client). Aucun secret.
]]

local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local UITheme = {}

-- ------------------------------------------------------------------ palette

UITheme.Colors = {
	-- surfaces (du plus profond au plus relevé)
	bg = Color3.fromRGB(17, 18, 29), -- barres de titre et zones encastrées
	field = Color3.fromRGB(23, 25, 39), -- zones de saisie / listes / cartes
	panel = Color3.fromRGB(31, 33, 51), -- surface des fenêtres
	steel = Color3.fromRGB(52, 56, 84), -- surface relevée : boutons secondaires
	border = Color3.fromRGB(70, 75, 110), -- filets de 1 px
	panelEdge = Color3.fromRGB(70, 75, 110), -- (ancien nom) filet des panneaux
	-- texte
	text = Color3.fromRGB(245, 243, 250),
	muted = Color3.fromRGB(176, 179, 206),
	faint = Color3.fromRGB(135, 139, 172),
	-- accent et états
	accent = Color3.fromRGB(232, 98, 66), -- corail : action principale
	accent2 = Color3.fromRGB(255, 201, 107), -- or : DevBux, récompenses
	ok = Color3.fromRGB(92, 214, 150),
	warn = Color3.fromRGB(250, 190, 92),
	danger = Color3.fromRGB(240, 98, 108),
	go = Color3.fromRGB(47, 191, 91), -- acheter, récupérer, jouer
	stop = Color3.fromRGB(240, 65, 79), -- fermer
	off = Color3.fromRGB(86, 90, 128), -- déjà acheté, pas encore disponible
	row = Color3.fromRGB(66, 71, 112), -- lignes et cartes neutres
	-- conversation
	userBubble = Color3.fromRGB(58, 63, 98), -- message du joueur : surface relevée
	botBubble = Color3.fromRGB(41, 44, 68), -- puces, lignes d'historique
	-- contour épais des boutons, tuiles et textes posés sur le jeu (même encre que les logos)
	ink = Color3.fromRGB(26, 22, 40),
}

-- couleur des tuiles : une par application, une par famille d'articles de la Boutique
UITheme.Tints = {
	creer = Color3.fromRGB(56, 189, 214), -- cyan : la baguette et le robot corail ressortent dessus
	projets = Color3.fromRGB(138, 104, 250),
	bloxhub = Color3.fromRGB(48, 138, 246),
	stats = Color3.fromRGB(30, 176, 128),
	boutique = Color3.fromRGB(230, 74, 152),
	tool = Color3.fromRGB(138, 104, 250),
	hardware = Color3.fromRGB(48, 138, 246),
	ad = Color3.fromRGB(230, 74, 152),
	progres = Color3.fromRGB(30, 176, 128),
	studios = Color3.fromRGB(48, 138, 246),
}

UITheme.Font = Enum.Font.FredokaOne
UITheme.MediumFont = Enum.Font.BuilderSansMedium
UITheme.BodyFont = Enum.Font.BuilderSans
UITheme.MonoFont = Enum.Font.Code

-- IDs Roblox des icônes (assets/icons/png/<nom>.png, blanches, teintées par ImageColor3).
-- Vide = pas d'icône : l'interface garde exactement sa mise en page texte seul.
-- Source modifiable : tools/icons/make_icons.py (SVG) ; envoi : tools/roblox/upload_icons.py.
UITheme.Icons = {
	-- AI Studio
	studio = "rbxassetid://135952906404168",
	game = "rbxassetid://113476974235408",
	mechanic = "rbxassetid://123675468414002",
	plus = "rbxassetid://83353244000428",
	history = "rbxassetid://125894941650243",
	catalog = "rbxassetid://104588236519513",
	send = "rbxassetid://124338440980705",
	generate = "rbxassetid://75409861846281",
	stop = "rbxassetid://108847121618748",
	close = "rbxassetid://135431901548755",
	check = "rbxassetid://80696804638045",
	-- jeu généré (HUD)
	replay = "rbxassetid://134574465389883",
	exit = "rbxassetid://80226023556533",
	target = "rbxassetid://83419754069036",
	gem = "rbxassetid://88303557059326",
	heart = "rbxassetid://92548845643252",
	timer = "rbxassetid://140103948124167",
	flag = "rbxassetid://107128045012240",
	trophy = "rbxassetid://93716882054892",
	-- Developer City
	building = "rbxassetid://114944216283861",
	["user-plus"] = "rbxassetid://119370308502442",
	["user-minus"] = "rbxassetid://77789491715521",
	knock = "rbxassetid://117683193864747",
	edit = "rbxassetid://95858002294766",
	bell = "rbxassetid://85123242901519",
	pin = "rbxassetid://120228558799099",
	bolt = "rbxassetid://124068999686244",
	info = "rbxassetid://72479419375920",
}

-- Logos en couleur (assets/logos/png/<nom>.png, 256 px) : jamais teintés.
-- Source modifiable : tools/icons/make_logos.py ; envoi : tools/roblox/upload_ui_assets.py logos.
UITheme.Logos = {
	devbux = "rbxassetid://103330810514736", -- la monnaie du jeu
	visites = "rbxassetid://133288591321606",
	-- boutons et applications
	boutique = "rbxassetid://99306968021673",
	studios = "rbxassetid://117051905111875",
	jeux = "rbxassetid://82876324267934",
	assistant = "rbxassetid://127526374573390",
	projets = "rbxassetid://104671544480963",
	bloxhub = "rbxassetid://109663798886313",
	stats = "rbxassetid://129575648378537",
	-- jeu généré
	objectif = "rbxassetid://115743549896737",
	objets = "rbxassetid://117502329659494",
	chrono = "rbxassetid://136073022402228",
	vies = "rbxassetid://100916763180372",
	victoire = "rbxassetid://121739144688551",
	-- articles et lieux
	outil = "rbxassetid://131537705339566",
	materiel = "rbxassetid://124303696437632",
	pub = "rbxassetid://100101356634007",
	zone = "rbxassetid://94839564038337",
	-- mascotte et icônes de l'atelier IA (assets/icones_ia/planche.webp, tools/icons/cut_sheet.py)
	robot = "rbxassetid://140654806950185",
	["robot-code"] = "rbxassetid://132563748469428",
	["robot-pense"] = "rbxassetid://88760796057579",
	["robot-fete"] = "rbxassetid://98268838650399",
	terminal = "rbxassetid://89411666003228",
	code = "rbxassetid://92681077303802",
	discussion = "rbxassetid://101173615317407",
	envoyer = "rbxassetid://126296071609038",
	etincelles = "rbxassetid://120463977352803",
	reseau = "rbxassetid://127939152008839",
	puce = "rbxassetid://123729130813510",
	cerveau = "rbxassetid://117345177126129",
	-- modèles IA (assets/icones_ia/modeles.webp, tools/icons/cut_models.py)
	ia_pixie = "rbxassetid://124946332040644",
	ia_nova = "rbxassetid://101727221610792",
	ia_atlas = "rbxassetid://127888965891317",
	ia_orion = "rbxassetid://128960894901982",
	ia_zenith = "rbxassetid://114255019661933",
	baguette = "rbxassetid://88372675995772",
	liste = "rbxassetid://93212959285881",
	insecte = "rbxassetid://114521534580149",
	fusee = "rbxassetid://78507431180913",
	reglages = "rbxassetid://137575134303690",
}

-- Images des fonds animés (assets/fx/<nom>.png), lues par Backdrop et UITheme.burst.
-- coin et star : planches de 4 x 4 images de 256 px (une rotation complète).
-- Source : tools/icons/make_fx.py et Blender ; envoi : tools/roblox/upload_ui_assets.py fx.
UITheme.Effects = {
	coin = "rbxassetid://111701513250980",
	star = "rbxassetid://74035648770324",
	gear_blue = "rbxassetid://110999781703539",
	gear_orange = "rbxassetid://136521152401732",
	gear_green = "rbxassetid://77907358671601",
	gear_steel = "rbxassetid://103885345313921",
	-- blanches, teintées en jeu
	rays = "rbxassetid://77745535327438",
	glow = "rbxassetid://72479148562852",
	ring = "rbxassetid://116273183817740",
	star4 = "rbxassetid://93699280934740",
	cone = "rbxassetid://130414985157781",
	-- écrans de jeu du tunnel
	screen_orange = "rbxassetid://93206810715036",
	screen_red = "rbxassetid://100026352820797",
	screen_blue = "rbxassetid://112728538144657",
}

local function iconId(name)
	local id = name and (UITheme.Logos[name] or UITheme.Icons[name])
	if type(id) ~= "string" or id == "" then
		return nil
	end
	return id:match("^rbx") and id or ("rbxassetid://" .. id)
end

function UITheme.isLogo(name)
	return name ~= nil and UITheme.Logos[name] ~= nil
end

-- Identifiant complet d'une icône (pour changer l'image d'un ImageLabel existant), ou nil.
UITheme.imageId = iconId

-- L'icône a-t-elle un identifiant ? (pour adapter un libellé, ex. « + Nouveau » -> « Nouveau »)
function UITheme.hasIcon(name)
	return iconId(name) ~= nil
end

-- ImageLabel d'icône (nil si l'icône n'a pas encore d'identifiant).
function UITheme.icon(name, size, color)
	local id = iconId(name)
	if not id then
		return nil
	end
	local img = Instance.new("ImageLabel")
	img.Name = "Icon"
	img.BackgroundTransparency = 1
	img.Image = id
	-- un logo garde ses couleurs ; une icône blanche est teintée
	img.ImageColor3 = UITheme.isLogo(name) and Color3.new(1, 1, 1) or color or UITheme.Colors.text
	img.ScaleType = Enum.ScaleType.Fit
	img.Size = UDim2.fromOffset(size or 18, size or 18)
	return img
end

-- Appelle fn quand l'image est chargée. Roblox n'émet pas de signal pour IsLoaded (vérifié en
-- Play) : on regarde de moins en moins souvent, jusqu'au chargement ou à la destruction.
local function whenLoaded(img, fn)
	if img.IsLoaded then
		return
	end
	local alive = true
	img.Destroying:Connect(function()
		alive = false
	end)
	task.spawn(function()
		local pause = 0.1
		while alive and not img.IsLoaded do
			task.wait(pause)
			pause = math.min(pause * 1.5, 1)
		end
		if alive then
			fn()
		end
	end)
end

-- Logo ou icône devant le texte d'une étiquette (TextLabel). Le logo et le texte forment un seul
-- groupe, placé selon l'alignement du texte (centré, à gauche, à droite). Tant que l'image n'est
-- pas chargée, elle ne prend aucune place : le texte reste centré dans sa bulle.
-- Renvoie l'ImageLabel (pour la teinter / l'estomper) ou nil.
function UITheme.labelIcon(label, name, options)
	options = options or {}
	local size = options.size or 20
	local img = UITheme.icon(name, size, options.color or label.TextColor3)
	if not img then
		return nil
	end
	local pad = label:FindFirstChildOfClass("UIPadding")
	if not pad then
		pad = Instance.new("UIPadding")
		pad.Parent = label
	end
	local gap = options.gap or 8
	local base = pad.PaddingLeft
	img.ZIndex = label.ZIndex + 1
	img.AnchorPoint = Vector2.new(1, 0.5)
	img.Parent = label
	local function place()
		pad.PaddingLeft = img.IsLoaded and UDim.new(base.Scale, base.Offset + size + gap) or base
		if label.TextXAlignment == Enum.TextXAlignment.Left then
			-- pas encore chargée : dans l'étiquette, car une image hors d'une zone rognée ne se
			-- charge jamais (elle est transparente en attendant)
			img.Position = UDim2.new(0, img.IsLoaded and -gap or size, 0.5, 0)
			return
		end
		-- TextBounds est en pixels écran ; l'échelle réelle (UIScale des parents) vient de l'icône
		local k = img.AbsoluteSize.X > 0 and img.AbsoluteSize.X / size or 1
		local width = label.TextBounds.X / k
		if label.TextXAlignment == Enum.TextXAlignment.Right then
			img.Position = UDim2.new(1, -width - gap, 0.5, 0)
		else
			img.Position = UDim2.new(0.5, -width / 2 - gap, 0.5, 0)
		end
	end
	label:GetPropertyChangedSignal("TextBounds"):Connect(place)
	img:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
	whenLoaded(img, place)
	place()
	return img
end

-- Pièce DevBux devant un montant.
function UITheme.money(label, size)
	return UITheme.labelIcon(label, "devbux", { size = size or 20, gap = 5 })
end

-- IDs Roblox des sons (à remplir après import de assets/sfx/*.wav). Vide = silencieux.
UITheme.Sounds = {
	Hover = "rbxassetid://96401264867459",
	Press = "rbxassetid://104534320339711",
	Open = "rbxassetid://71916173830604",
	Close = "rbxassetid://131114633261728",
	Success = "rbxassetid://91121593910253",
	Fail = "rbxassetid://140041421670101",
	-- sons de jeu (aventure générée) : assets/sfx/game_*.wav
	Collect = "rbxassetid://76897459785904",
	Checkpoint = "rbxassetid://112302048382615",
	Hurt = "rbxassetid://80261574749711",
	Win = "rbxassetid://78943553034370", -- game_win.wav : victoire
	GameStart = "rbxassetid://115502179827523", -- game_start.wav : entrée dans un jeu
	Respawn = "rbxassetid://114745613611509", -- game_respawn.wav : réapparition pendant une partie
	-- sons de Developer City : assets/sfx/city_*.wav (Door, Elevator*, Teleport sont spatialisés)
	Door = "rbxassetid://131566692210585",
	ElevatorDing = "rbxassetid://80374343581770",
	ElevatorHum = "rbxassetid://136146274102916", -- boucle
	Teleport = "rbxassetid://110484948692990",
	Notify = "rbxassetid://121510659052609",
	Zone = "rbxassetid://129527676566041",
}
UITheme.SoundVolume = {
	Hover = 0.35,
	Press = 0.6,
	Open = 0.6,
	Close = 0.55,
	Success = 0.8,
	Fail = 0.7,
	Collect = 0.7,
	Checkpoint = 0.75,
	Hurt = 0.8,
	Win = 0.85,
	GameStart = 0.6,
	Respawn = 0.5,
	Door = 0.7,
	ElevatorDing = 0.7,
	ElevatorHum = 0.5,
	Teleport = 0.75,
	Notify = 0.6,
	Zone = 0.35,
}

-- ------------------------------------------------------------------ utilitaires

local function shade(color, factor)
	local h, s, v = color:ToHSV()
	return Color3.fromHSV(h, s, math.clamp(v * factor, 0, 1))
end
UITheme.shade = shade

-- Mélange vers le blanc (survol des surfaces sombres, où multiplier la valeur ne suffit pas).
local function lighten(color, amount)
	return color:Lerp(Color3.new(1, 1, 1), amount)
end
UITheme.lighten = lighten

local function corner(parent, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius or 8)
	c.Parent = parent
	return c
end
UITheme.corner = corner

-- Filet de 1 px (bordure des surfaces).
function UITheme.stroke(parent, color, transparency)
	local s = Instance.new("UIStroke")
	s.Color = color or UITheme.Colors.border
	s.Thickness = 1
	s.Transparency = transparency or 0
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
	return s
end

-- Dégradé vertical neutre (multiplie la couleur du parent) : lumière en haut, ombre en bas.
local function sheen(parent, bottom)
	local g = Instance.new("UIGradient")
	g.Rotation = 90
	g.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(bottom, bottom, bottom))
	g.Parent = parent
	return g
end
UITheme.sheen = sheen

-- Ombre portée douce (ou halo coloré si `color` est donné).
function UITheme.shadow(parent, blur, offsetY, transparency, color)
	local s = Instance.new("UIShadow")
	s.BlurRadius = UDim.new(0, blur)
	s.Offset = UDim2.fromOffset(0, offsetY)
	s.Color = color or Color3.new(0, 0, 0)
	s.Transparency = transparency
	s.Parent = parent
	return s
end

-- Contour d'encre épais (fenêtres, cartes, boutons), comme les logos.
local function inkBorder(frame, thickness)
	local s = UITheme.stroke(frame, UITheme.Colors.ink)
	s.Thickness = thickness
	s.LineJoinMode = Enum.LineJoinMode.Round
	return s
end

-- Épaisseur d'encre sous une surface (déborde d'autant que le contour).
local function slab(frame, depth, outline)
	local s = UITheme.shadow(frame, 0, depth, 0, UITheme.Colors.ink)
	s.Name = "Slab"
	s.Spread = UDim2.fromOffset(outline, outline)
	return s
end

-- Reflet net sur le bord haut d'une surface (suit ses coins arrondis).
local function gloss(frame, height, transparency)
	local s = UITheme.shadow(frame, 0, height or 3, transparency or 0.66, Color3.new(1, 1, 1))
	s.Name = "Gloss"
	s.Inset = true
	return s
end

-- Trame de plots, comme sur les briques. À réserver aux surfaces sans UILayout.
function UITheme.studs(parent, radius, transparency)
	local img = Instance.new("ImageLabel")
	img.Name = "Studs"
	img.BackgroundTransparency = 1
	img.Image = UITheme.Effects.glow
	img.ImageTransparency = transparency or 0.72
	img.ScaleType = Enum.ScaleType.Tile
	img.TileSize = UDim2.fromOffset(18, 18)
	img.Size = UDim2.fromScale(1, 1)
	img.ZIndex = 0
	corner(img, radius or 12)
	img.Parent = parent
	return img
end

-- Contour d'encre autour des lettres.
function UITheme.outline(label, thickness)
	local s = Instance.new("UIStroke")
	s.Color = UITheme.Colors.ink
	s.Thickness = thickness or 2
	s.LineJoinMode = Enum.LineJoinMode.Round
	s.Parent = label
	return s
end

-- Fenêtre : surface unie, coins arrondis, contour d'encre, ombre franche. Retourne le contour.
function UITheme.stylePanel(frame, radius)
	frame.BackgroundColor3 = UITheme.Colors.panel
	frame.BackgroundTransparency = 0
	frame.BorderSizePixel = 0
	corner(frame, radius or 14)
	UITheme.shadow(frame, 4, 8, 0.6)
	return inkBorder(frame, 3)
end

-- Zone encastrée (champ de saisie, liste) : plus sombre que la fenêtre, contour d'encre.
function UITheme.styleField(frame, radius)
	frame.BackgroundColor3 = UITheme.Colors.field
	frame.BackgroundTransparency = 0
	frame.BorderSizePixel = 0
	corner(frame, radius or 8)
	return inkBorder(frame, 2)
end

-- Barre de défilement fine et neutre.
function UITheme.styleScroll(scroll)
	scroll.ScrollBarThickness = 7
	scroll.ScrollBarImageColor3 = UITheme.Colors.off
	scroll.ScrollBarImageTransparency = 0
	scroll.BorderSizePixel = 0
end

-- ------------------------------------------------------------------ mouvement

local function reducedMotion()
	return GuiService.ReducedMotionEnabled
end

-- Anime des propriétés (applique tout de suite si le joueur a réduit les animations).
function UITheme.tween(inst, duration, goal, style, direction)
	if reducedMotion() then
		for k, v in pairs(goal) do
			inst[k] = v
		end
		return nil
	end
	local tween = TweenService:Create(
		inst,
		TweenInfo.new(duration, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out),
		goal
	)
	tween:Play()
	return tween
end

-- Petit rebond d'apparition. Crée au besoin le UIScale de l'élément : ne pas l'utiliser sur un
-- élément dont le UIScale sert déjà à autre chose (adaptation à l'écran).
function UITheme.pop(frame, from, duration)
	local scale = frame:FindFirstChildOfClass("UIScale")
	if not scale then
		scale = Instance.new("UIScale")
		scale.Parent = frame
	end
	scale.Scale = reducedMotion() and 1 or (from or 0.9)
	UITheme.tween(scale, duration or 0.24, { Scale = 1 }, Enum.EasingStyle.Back)
end

-- pop à chaque fois que l'élément devient visible
function UITheme.popOnShow(frame, from)
	frame:GetPropertyChangedSignal("Visible"):Connect(function()
		if frame.Visible then
			UITheme.pop(frame, from)
		end
	end)
end

-- Fenêtre qui s'ouvre : les lignes de ses listes arrivent l'une après l'autre. L'avancement vient
-- de l'heure d'ouverture : une liste reconstruite entre-temps (réponse du serveur) continue sur sa
-- lancée. Les lignes qui ont déjà leur propre UIScale ne sont pas touchées.
local CASCADE_ROWS, CASCADE_STEP, CASCADE_TIME = 12, 0.035, 0.24
local cascades = setmetatable({}, { __mode = "k" })
function UITheme.cascade(container)
	if reducedMotion() then
		return
	end
	local token, started = {}, os.clock()
	cascades[container] = token
	task.spawn(function()
		local scales = {}
		while cascades[container] == token and container.Parent do
			local t = os.clock() - started
			if t > CASCADE_ROWS * CASCADE_STEP + CASCADE_TIME then
				break
			end
			local lists = container:IsA("ScrollingFrame") and { container } or container:GetDescendants()
			for _, list in ipairs(lists) do
				if not list:IsA("ScrollingFrame") then
					continue
				end
				local rows = {}
				for _, row in ipairs(list:GetChildren()) do
					if row:IsA("GuiObject") and row.Visible then
						table.insert(rows, row)
					end
				end
				table.sort(rows, function(a, b)
					return a.LayoutOrder < b.LayoutOrder
				end)
				for i = 1, math.min(#rows, CASCADE_ROWS) do
					local scale = rows[i]:FindFirstChildOfClass("UIScale")
					if not scale then
						scale = Instance.new("UIScale")
						scale.Name = "Cascade"
						scale.Parent = rows[i]
						table.insert(scales, scale)
					end
					if scale.Name == "Cascade" then
						local k = math.clamp((t - (i - 1) * CASCADE_STEP) / CASCADE_TIME, 0, 1)
						scale.Scale = 0.6
							+ 0.4 * TweenService:GetValue(k, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
					end
				end
			end
			RunService.Heartbeat:Wait()
		end
		for _, scale in ipairs(scales) do
			scale:Destroy()
		end
	end)
end

-- 12345 -> « 12 345 »
function UITheme.number(n)
	local s = tostring(math.floor(tonumber(n) or 0))
	return (s:reverse():gsub("(%d%d%d)", "%1 "):reverse():gsub("^ ", ""))
end

-- 18600 -> « 18,6K » (compteurs) ; nombre entier sous 10 000 ; tronqué, jamais arrondi au-dessus.
function UITheme.short(n)
	n = math.floor(tonumber(n) or 0)
	if n < 10000 then
		return UITheme.number(n)
	end
	for _, unit in ipairs({ { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } }) do
		if n >= unit[1] then
			local tenths = math.floor(n * 10 / unit[1])
			local whole, rest = tenths // 10, tenths % 10
			return (rest == 0 and ("%d"):format(whole) or ("%d,%d"):format(whole, rest)) .. unit[2]
		end
	end
	return tostring(n)
end

-- Fait défiler un nombre jusqu'à sa nouvelle valeur ; format(n) -> texte. Le premier appel pose
-- la valeur directement ; un gain fait rebondir l'étiquette.
local counters = setmetatable({}, { __mode = "k" })
function UITheme.countTo(label, value, format)
	local entry = counters[label]
	if entry and entry.target == value then
		label.Text = format(entry.shown)
		return
	end
	if not entry or reducedMotion() then
		counters[label] = { shown = value, target = value }
		label.Text = format(value)
		return
	end
	local from, gain = entry.shown, value > entry.target
	entry.target = value
	entry.token = (entry.token or 0) + 1
	local token, started = entry.token, os.clock()
	if gain then
		UITheme.pop(label, 1.18, 0.35)
	end
	task.spawn(function()
		while entry.token == token and label.Parent do
			local k = math.min((os.clock() - started) / 0.6, 1)
			entry.shown = math.floor(from + (value - from) * (1 - (1 - k) ^ 3) + 0.5)
			label.Text = format(entry.shown)
			if k >= 1 then
				break
			end
			RunService.Heartbeat:Wait()
		end
	end)
end

-- Confettis, pièces et étoiles d'interface au centre de `parent` : à réserver aux réussites confirmées par le serveur.
function UITheme.burst(parent, count)
	if reducedMotion() then
		return
	end
	local C = UITheme.Colors
	local palette = { C.accent, C.accent2, C.ok, UITheme.Tints.projets, UITheme.Tints.bloxhub }
	for i = 1, count or 26 do
		-- un éclat sur trois est une pièce ou une étoile (première image de la planche : de face)
		local sheet = i % 3 == 0 and UITheme.Effects[i % 2 == 0 and "coin" or "star"] or ""
		local bit = Instance.new(sheet ~= "" and "ImageLabel" or "Frame")
		bit.Name = "Confetti"
		bit.AnchorPoint = Vector2.new(0.5, 0.5)
		bit.Position = UDim2.fromScale(0.5, 0.45)
		bit.BorderSizePixel = 0
		bit.ZIndex = 50
		if sheet ~= "" then
			local size = math.random(24, 40)
			bit.Size = UDim2.fromOffset(size, size)
			bit.BackgroundTransparency = 1
			bit.Image = sheet
			bit.ImageRectSize = Vector2.new(256, 256)
		else
			bit.Size = UDim2.fromOffset(math.random(6, 11), math.random(6, 11))
			bit.BackgroundColor3 = palette[i % #palette + 1]
			corner(bit, 2)
		end
		bit.Parent = parent
		local angle = math.random() * 2 * math.pi
		local reach = math.random(90, 260)
		local x, y = math.cos(angle) * reach, math.sin(angle) * reach * 0.7
		UITheme.tween(bit, 0.45, {
			Position = UDim2.new(0.5, x, 0.45, y),
			Rotation = math.random(-180, 180),
		}, Enum.EasingStyle.Quint)
		task.delay(0.4, function()
			if bit.Parent then
				UITheme.tween(bit, 0.6, {
					Position = UDim2.new(0.5, x * 1.1, 0.45, y + 120),
					[sheet ~= "" and "ImageTransparency" or "BackgroundTransparency"] = 1,
				}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			end
		end)
		task.delay(1.1, function()
			bit:Destroy()
		end)
	end
end

-- ------------------------------------------------------------------ icônes qui réagissent au clic

local function wobble(t, turns) -- oscille puis s'éteint : 0 au début et à la fin
	return math.sin(2 * math.pi * turns * t) * (1 - t) ^ 2
end
local function bell(t) -- monte puis redescend : 0 au début et à la fin
	return math.sin(math.pi * t)
end
local function hops(t, count) -- petits sauts de plus en plus bas
	return -math.abs(math.sin(math.pi * count * t)) * (1 - t)
end
local function easeOut(t)
	return 1 - (1 - t) ^ 3
end
-- sort dans la direction (dx, dy), puis revient par l'autre côté
local function flyThrough(t, dx, dy)
	if t < 0.45 then
		local k = (t / 0.45) ^ 2
		return dx * k, dy * k, 0, 1 - k, 1 - k
	end
	local k = 1 - easeOut((t - 0.45) / 0.55)
	return -dx * k * 0.7, -dy * k * 0.7, 0, 1 - k, 1 - k
end

--[[
	Un mouvement par icône. Reçoit t (0..1), renvoie x, y (en tailles d'icône), rotation (degrés),
	largeur, hauteur (1 = normale). Doit revenir au repos à t = 1 (vérifié par DevOSTests).
]]
local function jelly(t)
	local s = wobble(t, 3) * 0.32
	return 0, 0, 0, 1 + s, 1 - s
end
local function spin(t)
	local s = 1 + bell(t) * 0.25
	return 0, 0, 360 * easeOut(t), s, s
end
local function heartbeat(t)
	local s = 1 - hops(t, 2) * 0.4
	return 0, 0, 0, s, s
end
local function swing(t)
	return 0, 0, wobble(t, 3) * 28, 1, 1
end
local function flip(t) -- carte ou pièce qui se retourne
	return 0, -bell(t) * 0.25, 0, math.abs(math.cos(2 * math.pi * t)), 1
end
local function rattle(t)
	return wobble(t, 7) * 0.14, 0, wobble(t, 6) * 16, 1, 1
end
local function hop(t)
	local s = wobble(t, 2) * 0.16
	return 0, hops(t, 2) * 0.3, wobble(t, 2) * 14, 1 - s, 1 + s
end
UITheme.Moves = {
	default = jelly,
	-- la mascotte
	robot = hop,
	["robot-code"] = function(t) -- tape à toute vitesse
		return 0, -math.abs(wobble(t, 6)) * 0.16, wobble(t, 8) * 6, 1, 1
	end,
	["robot-pense"] = function(t) -- penche la tête
		return 0, 0, -bell(t) * 20 + wobble(t, 2) * 8, 1, 1
	end,
	["robot-fete"] = function(t) -- salto
		return 0, -bell(t) * 0.2, 360 * easeOut(t), 1, 1
	end,
	-- l'atelier
	terminal = flip,
	code = flip,
	discussion = function(t)
		local s = wobble(t, 2) * 0.25
		return 0, hops(t, 3) * 0.25, wobble(t, 3) * 12, 1 + s, 1 + s
	end,
	envoyer = function(t)
		return flyThrough(t, 1.4, 0)
	end,
	etincelles = spin,
	reseau = spin,
	puce = rattle, -- court-circuit
	cerveau = heartbeat,
	baguette = function(t) -- coup de baguette
		return 0, -bell(t) * 0.15, wobble(t, 2) * 48, 1, 1
	end,
	liste = function(t) -- coup de tampon
		local s = 1 + wobble(t, 1) * 0.5
		return 0, 0, wobble(t, 2) * 8, s, s
	end,
	insecte = function(t) -- détale à gauche et à droite
		return wobble(t, 2) * 0.6, hops(t, 6) * 0.12, wobble(t, 6) * 22, 1, 1
	end,
	fusee = function(t) -- décolle, revient par le bas
		return flyThrough(t, 0.7, -1.5)
	end,
	-- la ville et les jeux
	boutique = swing,
	studios = function(t) -- l'immeuble pousse
		local s = wobble(t, 2) * 0.35
		return 0, -s / 2, 0, 1 - s, 1 + s
	end,
	jeux = rattle,
	stats = hop,
	projets = swing,
	devbux = flip,
	-- icônes blanches des boutons
	send = function(t)
		return flyThrough(t, 1.4, -0.6)
	end,
	exit = function(t)
		return flyThrough(t, 1.2, 0)
	end,
	replay = spin,
	generate = spin,
	game = rattle,
	heart = heartbeat,
	bell = swing,
}

-- Clics rapprochés : le son monte et les étincelles se multiplient.
local comboCount, comboAt = 0, -10
local function nextCombo()
	local now = os.clock()
	comboCount = now - comboAt < 0.7 and math.min(comboCount + 1, 8) or 0
	comboAt = now
	return comboCount
end

-- Étincelles et onde qui partent du centre d'une image. Purement décoratif, détruit tout seul.
local function sparks(img, count)
	local parent = img.Parent
	local size = img.Size.X.Offset
	local center = img.Position
		+ UDim2.fromOffset((0.5 - img.AnchorPoint.X) * size, (0.5 - img.AnchorPoint.Y) * img.Size.Y.Offset)
	local C = UITheme.Colors
	local palette = { C.accent2, C.accent, Color3.fromRGB(116, 226, 240), Color3.fromRGB(214, 132, 250), C.text }

	local ring = Instance.new("Frame")
	ring.Name = "Ring"
	ring.BackgroundTransparency = 1
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.Position = center
	ring.Size = UDim2.fromOffset(size * 0.6, size * 0.6)
	ring.ZIndex = img.ZIndex
	corner(ring, 1000)
	local line = Instance.new("UIStroke")
	line.Color = C.text
	line.Thickness = 3
	line.Parent = ring
	ring.Parent = parent
	UITheme.tween(ring, 0.35, { Size = UDim2.fromOffset(size * 1.7, size * 1.7) })
	UITheme.tween(line, 0.35, { Transparency = 1, Thickness = 0 })
	task.delay(0.4, function()
		ring:Destroy()
	end)

	for i = 1, count do
		local bit = Instance.new("Frame")
		local px = math.random(5, 9)
		bit.Name = "Spark"
		bit.AnchorPoint = Vector2.new(0.5, 0.5)
		bit.Position = center
		bit.Size = UDim2.fromOffset(px, px)
		bit.Rotation = 45
		bit.BackgroundColor3 = palette[i % #palette + 1]
		bit.BorderSizePixel = 0
		bit.ZIndex = img.ZIndex + 1
		corner(bit, i % 2 == 0 and px or 1) -- ronds et losanges
		bit.Parent = parent
		local angle = (i + math.random() * 0.7) / count * 2 * math.pi
		local reach = size * (0.7 + math.random() * 0.5) + 10
		UITheme.tween(bit, 0.5, {
			Position = center + UDim2.fromOffset(math.cos(angle) * reach, math.sin(angle) * reach),
			Size = UDim2.fromOffset(0, 0),
			Rotation = 45 + math.random(-180, 180),
		}, Enum.EasingStyle.Quint)
		task.delay(0.55, function()
			bit:Destroy()
		end)
	end
end

-- Place d'une icône au repos. À utiliser à la place de Position dès qu'elle peut être animée :
-- un changement de mise en page pendant l'animation n'est pas perdu.
local rest = setmetatable({}, { __mode = "k" }) -- image -> { position, size, token }
local function setHome(img, position)
	local entry = rest[img]
	if entry then
		entry.position = position
	else
		img.Position = position
	end
end

-- Joue le mouvement de l'icône `name` sur l'image, avec étincelles. Relançable à tout moment.
function UITheme.animateIcon(img, name, combo)
	if reducedMotion() or not img.Parent or not img.Visible then
		return
	end
	local entry = rest[img]
	if not entry then
		entry = { position = img.Position, size = img.Size, token = 0 }
		rest[img] = entry
	end
	entry.token += 1
	local token, started = entry.token, os.clock()
	local move = UITheme.Moves[name] or UITheme.Moves.default
	img.Position, img.Size, img.Rotation = entry.position, entry.size, 0
	sparks(img, 7 + (combo or 0))
	task.spawn(function()
		while entry.token == token and img.Parent do
			local t = math.min((os.clock() - started) / 0.65, 1)
			if t >= 1 then
				img.Position, img.Size, img.Rotation = entry.position, entry.size, 0
				rest[img] = nil
				return
			end
			local x, y, rotation, sx, sy = move(t)
			local w, h = entry.size.X.Offset, entry.size.Y.Offset
			-- l'icône grandit autour de son centre, quel que soit son point d'ancrage
			img.Position = entry.position
				+ UDim2.fromOffset(
					x * w + (img.AnchorPoint.X - 0.5) * (sx - 1) * w,
					y * h + (img.AnchorPoint.Y - 0.5) * (sy - 1) * h
				)
			img.Size = UDim2.fromOffset(w * sx, h * sy)
			img.Rotation = rotation
			RunService.Heartbeat:Wait()
		end
	end)
end

-- Bouton fait main (hors depthButton) : son + animation de son icône à chaque clic.
function UITheme.clickIcon(button, img, name, sound)
	button.Activated:Connect(function()
		local combo = nextCombo()
		if sound ~= false then
			UITheme.play("Press", 1 + combo * 0.06)
		end
		if img then
			UITheme.animateIcon(img, name, combo)
		end
	end)
end

-- ------------------------------------------------------------------ tuiles et cartes

--[[
	Tuile colorée avec une icône blanche (application, article, jeu).
	options : color, size, icon (nom UITheme.Icons) ou image (id complet), letter (affichée tant que
	l'image n'est pas chargée), radius. Renvoie le Frame.
]]
function UITheme.tile(parent, options)
	local size = options.size or 40
	local tile = Instance.new("Frame")
	tile.Name = "Tile"
	tile.Size = UDim2.fromOffset(size, size)
	tile.BackgroundColor3 = options.color or UITheme.Colors.steel
	tile.BorderSizePixel = 0
	corner(tile, options.radius or math.floor(size * 0.26))
	sheen(tile, 0.72)
	local rim = UITheme.stroke(tile, UITheme.Colors.ink)
	rim.Thickness = size >= 34 and 2 or 1.5

	local letter = Instance.new("TextLabel")
	letter.Name = "Letter"
	letter.BackgroundTransparency = 1
	letter.Size = UDim2.fromScale(1, 1)
	letter.Font = UITheme.Font
	letter.TextSize = math.floor(size * 0.5)
	letter.TextColor3 = Color3.new(1, 1, 1)
	letter.Text = options.letter or ""
	letter.Parent = tile

	local iconSize = math.floor(size * (UITheme.isLogo(options.icon) and 0.8 or 0.6))
	local img = UITheme.icon(options.icon, iconSize, Color3.new(1, 1, 1))
	if not img and type(options.image) == "string" then
		img = Instance.new("ImageLabel")
		img.Name = "Icon"
		img.BackgroundTransparency = 1
		img.ScaleType = Enum.ScaleType.Fit
		img.Size = UDim2.fromOffset(iconSize, iconSize)
		img.Image = options.image
	end
	if img then
		img.AnchorPoint = Vector2.new(0.5, 0.5)
		img.Position = UDim2.fromScale(0.5, 0.5)
		img.Parent = tile
		local function refresh()
			letter.Visible = not img.IsLoaded
		end
		whenLoaded(img, refresh)
		refresh()
	end
	tile.Parent = parent
	return tile
end

-- Carte en relief qui s'éclaire au survol : neutre (ligne de liste), ou de la couleur donnée,
-- avec des plots. Laisser 8 px sous la carte pour sa tranche. Retourne le contour.
function UITheme.styleCard(card, radius, color)
	local base = color or UITheme.Colors.row
	card.BackgroundColor3 = base
	card.BackgroundTransparency = 0
	card.BorderSizePixel = 0
	corner(card, radius or 14)
	sheen(card, color and 0.82 or 0.72)
	gloss(card, 3, color and 0.62 or 0.84)
	slab(card, 5, 3)
	if color then
		UITheme.studs(card, radius or 14)
	end
	card.MouseEnter:Connect(function()
		UITheme.tween(card, 0.12, { BackgroundColor3 = lighten(base, 0.1) })
	end)
	card.MouseLeave:Connect(function()
		UITheme.tween(card, 0.18, { BackgroundColor3 = base })
	end)
	return inkBorder(card, 3)
end

-- Titre de section, entre deux traits.
function UITheme.sectionTitle(parent, order, text)
	local f = Instance.new("Frame")
	f.Name = "Section"
	f.BackgroundTransparency = 1
	f.LayoutOrder = order
	f.Size = UDim2.new(1, 0, 0, 28)
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 12)
	layout.Parent = f
	for i = 1, 3, 2 do
		local line = Instance.new("Frame")
		line.BackgroundColor3 = UITheme.Colors.border
		line.BorderSizePixel = 0
		line.LayoutOrder = i
		line.Size = UDim2.fromOffset(0, 4)
		corner(line, 2)
		local flex = Instance.new("UIFlexItem")
		flex.FlexMode = Enum.UIFlexMode.Fill
		flex.Parent = line
		line.Parent = f
	end
	local l = Instance.new("TextLabel")
	l.Name = "Text"
	l.BackgroundTransparency = 1
	l.AutomaticSize = Enum.AutomaticSize.X
	l.Size = UDim2.fromScale(0, 1)
	l.LayoutOrder = 2
	l.Font = UITheme.Font
	l.TextSize = 19
	l.TextColor3 = UITheme.Colors.text
	l.Text = text
	UITheme.outline(l, 2)
	l.Parent = f
	f.Parent = parent
	return f
end

--[[
	En-tête coloré d'une fenêtre déjà habillée par stylePanel(frame, radius).
	options : title, color, icon (logo), height, radius, big (gros logo qui déborde du coin ; la
	fenêtre ne doit pas rogner son contenu). Le contenu se place sous l'en-tête, ZIndex >= 3.
	Renvoie { bar (zone à glisser et parent des boutons), title, icon, setLook(color, icon) }.
]]
function UITheme.windowHeader(frame, options)
	local height, radius, big = options.height, options.radius, options.big
	local bar = Instance.new("Frame")
	bar.Name = "TitleBar"
	bar.BackgroundTransparency = 1
	bar.Size = UDim2.new(1, 0, 0, height)
	bar.Parent = frame
	-- le fond dépasse sous l'en-tête pour n'arrondir que les coins hauts ; « Seam » cache la suite
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.BackgroundColor3 = options.color
	fill.BorderSizePixel = 0
	fill.Size = UDim2.new(1, 0, 0, height + radius)
	corner(fill, radius)
	sheen(fill, 0.8)
	gloss(fill, 4, 0.66)
	fill.Parent = bar
	UITheme.studs(fill, radius)
	local seam = Instance.new("Frame")
	seam.Name = "Seam"
	seam.BackgroundColor3 = UITheme.Colors.panel
	seam.BorderSizePixel = 0
	seam.Position = UDim2.fromOffset(0, height)
	seam.Size = UDim2.new(1, 0, 0, radius)
	seam.ZIndex = 2
	seam.Parent = frame
	local line = Instance.new("Frame")
	line.Name = "Line"
	line.BackgroundColor3 = UITheme.Colors.ink
	line.BorderSizePixel = 0
	line.Size = UDim2.new(1, 0, 0, 3)
	line.Parent = seam

	local iconSize = big and height + 26 or height - 8
	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.BackgroundTransparency = 1
	title.Position = UDim2.fromOffset(big and iconSize or iconSize + 18, 0)
	title.Size = UDim2.new(1, -(iconSize + (options.reserve or 90)), 1, -2)
	title.Font = UITheme.Font
	title.TextSize = big and 34 or 21
	title.TextColor3 = Color3.new(1, 1, 1)
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextTruncate = Enum.TextTruncate.AtEnd
	title.Text = options.title or ""
	title.ZIndex = 3
	UITheme.outline(title, big and 3 or 2)
	title.Parent = bar

	local header = { bar = bar, title = title, icon = nil }
	function header.setLook(color, icon)
		fill.BackgroundColor3 = color
		if header.icon then
			header.icon:Destroy()
		end
		local img = UITheme.icon(icon, iconSize)
		header.icon = img
		if not img then
			return
		end
		img.Name = "WindowIcon"
		img.AnchorPoint = Vector2.new(0.5, 0.5)
		img.Position = big and UDim2.fromOffset(iconSize / 2 - 18, iconSize / 2 - 22)
			or UDim2.fromOffset(10 + iconSize / 2, height / 2)
		img.ZIndex = 8
		img.Parent = frame
		UITheme.float(img, big and 3 or 0, 5)
	end
	header.setLook(options.color, options.icon)
	return header
end

-- Gros bouton rouge de fermeture.
function UITheme.closeButton(parent, size, props)
	local b = UITheme.depthButton(parent, "X", UITheme.Colors.stop, props, {
		sound = false,
		radius = math.floor(size * 0.28),
		depth = 4,
		outline = size >= 40 and 3 or 2,
	})
	b.Name = "Close"
	b.AnchorPoint = Vector2.new(1, 0.5)
	b.Size = UDim2.fromOffset(size + 4, size)
	b.TextSize = math.floor(size * 0.56)
	return b
end

-- À la manette seulement : place la sélection sur `button`.
function UITheme.selectOnGamepad(button)
	if button and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		GuiService.SelectedObject = button
	end
end

-- Au doigt : pendant la saisie dans `box`, `panel` monte pour que le clavier de l'appareil ne
-- cache pas le champ ; il redescend ensuite.
function UITheme.raiseOnFocus(box, panel)
	local home = nil
	box.Focused:Connect(function()
		if home or UserInputService.PreferredInput ~= Enum.PreferredInput.Touch then
			return
		end
		local scale, parent = 1, panel.Parent
		while parent and parent:IsA("GuiBase2d") do
			local s = parent:FindFirstChildOfClass("UIScale")
			scale *= s and s.Scale or 1
			parent = parent.Parent
		end
		home = panel.Position
		local up = math.max(0, box.AbsolutePosition.Y - 20) / scale
		panel.Position = home - UDim2.fromOffset(0, up)
	end)
	box.FocusLost:Connect(function()
		if home then
			panel.Position = home
			home = nil
		end
	end)
end

-- Barre de progression arrondie ; renvoie (piste, set(proportion 0..1)).
function UITheme.progress(parent, color, height)
	local track = Instance.new("Frame")
	track.Name = "Progress"
	track.BackgroundColor3 = UITheme.Colors.bg
	track.BorderSizePixel = 0
	track.Size = UDim2.new(1, 0, 0, height or 8)
	corner(track, 100)
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.BackgroundColor3 = color or UITheme.Colors.accent
	fill.BorderSizePixel = 0
	fill.Size = UDim2.fromScale(0, 1)
	corner(fill, 100)
	sheen(fill, 0.8)
	fill.Parent = track
	if (height or 8) >= 8 then
		inkBorder(track, 2)
	end
	track.Parent = parent
	return track,
		function(ratio)
			UITheme.tween(fill, 0.45, { Size = UDim2.fromScale(math.clamp(ratio, 0, 1), 1) }, Enum.EasingStyle.Quint)
		end
end

-- ------------------------------------------------------------------ sons

local soundGroup = nil
local sounds = {}
local lastPlayed = {}
local MIN_GAP = { Hover = 0.06, Press = 0.04, Collect = 0.05 }

local function getSound(category)
	local id = UITheme.Sounds[category]
	if type(id) ~= "string" or id == "" then
		return nil
	end
	if sounds[category] then
		return sounds[category]
	end
	if not soundGroup then
		soundGroup = SoundService:FindFirstChild("UI")
		if not soundGroup then
			soundGroup = Instance.new("SoundGroup")
			soundGroup.Name = "UI"
			soundGroup.Volume = 1
			soundGroup.Parent = SoundService
		end
	end
	local s = Instance.new("Sound")
	s.Name = "UI_" .. category
	s.SoundId = id:match("^rbxassetid://") and id or ("rbxassetid://" .. id)
	s.Volume = UITheme.SoundVolume[category] or 0.6
	s.SoundGroup = soundGroup
	s.Parent = soundGroup
	sounds[category] = s
	return s
end

-- Joue un son de la palette. Un seul son par catégorie à la fois (le précédent est coupé).
function UITheme.play(category, pitch)
	local now = os.clock()
	if lastPlayed[category] and now - lastPlayed[category] < (MIN_GAP[category] or 0.03) then
		return
	end
	lastPlayed[category] = now
	local s = getSound(category)
	if s then
		s:Stop()
		s.TimePosition = 0
		s.PlaybackSpeed = pitch or 1
		s:Play()
	end
end

-- Règle le volume de toute l'UI (0..1), pour un futur réglage joueur.
function UITheme.setVolume(volume)
	getSound("Press")
	if soundGroup then
		soundGroup.Volume = math.clamp(volume, 0, 1)
	end
end

-- Son SPATIALISÉ (3D) : joué depuis `where` (Vector3 ou BasePart / Attachment). Chaque appel crée
-- son propre Sound (plusieurs portes peuvent s'ouvrir en même temps), détruit à la fin.
-- options.loop = true : renvoie le Sound en boucle, à arrêter / détruire par l'appelant.
local worldGroup = nil
function UITheme.playAt(category, where, options)
	options = options or {}
	local id = UITheme.Sounds[category]
	if type(id) ~= "string" or id == "" or where == nil then
		return nil
	end
	if not worldGroup then
		worldGroup = SoundService:FindFirstChild("World")
		if not worldGroup then
			worldGroup = Instance.new("SoundGroup")
			worldGroup.Name = "World"
			worldGroup.Volume = 1
			worldGroup.Parent = SoundService
		end
	end
	local holder = where
	local temp = nil
	if typeof(where) == "Vector3" then
		temp = Instance.new("Attachment")
		temp.WorldPosition = where
		temp.Parent = workspace.Terrain
		holder = temp
	end
	local s = Instance.new("Sound")
	s.Name = "SFX_" .. category
	s.SoundId = id:match("^rbxassetid://") and id or ("rbxassetid://" .. id)
	s.Volume = UITheme.SoundVolume[category] or 0.6
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance = options.minDistance or 10
	s.RollOffMaxDistance = options.maxDistance or 90
	s.Looped = options.loop == true
	s.SoundGroup = worldGroup
	s.Parent = holder
	s:Play()
	if not s.Looped then
		s.Ended:Once(function()
			s:Destroy()
			if temp then
				temp:Destroy()
			end
		end)
		task.delay(8, function() -- garde-fou si Ended ne vient jamais (son non chargé)
			if s.Parent then
				s:Destroy()
			end
			if temp and temp.Parent then
				temp:Destroy()
			end
		end)
	end
	return s
end

-- ------------------------------------------------------------------ bouton en relief

--[[
	Retourne un TextButton (la racine reste le bouton : Activated, Position, Size, LayoutOrder,
	Visible, Text, BackgroundColor3 marchent comme avant). La racine est invisible et porte la
	tranche « Edge » (épaisseur sombre) et « Top » (plaque colorée + texte + icône), qui s'enfonce
	sur la tranche à l'appui. Text / police / taille / alignement / ZIndex de la racine sont
	recopiés sur la face ; le texte est blanc, cerné d'encre : lisible sur toutes les couleurs.
	Désactiver : bouton:SetAttribute("Disabled", true).
	Options : sound = false pour couper les sons, radius (px, défaut 9),
	          icon = "<nom>" (UITheme.Icons) : icône teintée comme le texte, centrée avec lui ;
	          bouton sans texte = icône seule centrée. Sans identifiant : texte seul, inchangé ;
	          iconSize (16 ; 24 pour un logo) ; stack = true : icône au-dessus du texte.
	À chaque clic, l'icône joue son mouvement (UITheme.Moves) avec des étincelles.
]]
function UITheme.depthButton(parent, text, color, props, options)
	options = options or {}
	local root = Instance.new("TextButton")
	root.AutoButtonColor = false
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0
	root.Text = text
	root.TextTransparency = 1
	root.Font = UITheme.Font
	root.TextSize = 14
	root.TextColor3 = UITheme.Colors.text
	root.BackgroundColor3 = color

	local DEPTH = options.depth or 4
	local radius = options.radius or 11
	local edge = Instance.new("Frame")
	edge.Name = "Edge"
	edge.BorderSizePixel = 0
	edge.Position = UDim2.fromOffset(0, DEPTH)
	edge.Size = UDim2.new(1, 0, 1, -DEPTH)
	edge.Parent = root
	corner(edge, radius)
	inkBorder(edge, options.outline or 2)

	local top = Instance.new("Frame")
	top.Name = "Top"
	top.BackgroundTransparency = 1
	top.Size = UDim2.new(1, 0, 1, -DEPTH)
	top.Parent = root

	-- la plaque porte la couleur et le dégradé (un UIGradient sur le TextLabel teinterait le texte)
	local plate = Instance.new("Frame")
	plate.Name = "Plate"
	plate.BorderSizePixel = 0
	plate.Size = UDim2.fromScale(1, 1)
	plate.Parent = top
	corner(plate, radius)
	sheen(plate, 0.84)
	gloss(plate, 3)

	local face = Instance.new("TextLabel")
	face.Name = "Face"
	face.BackgroundTransparency = 1
	face.TextWrapped = false
	face.Size = UDim2.fromScale(1, 1)
	face.TextColor3 = UITheme.Colors.text
	local letters = UITheme.outline(face)
	face.Parent = top
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 10), UDim.new(0, 10)
	pad.Parent = face

	inkBorder(plate, options.outline or 2)

	local scale = Instance.new("UIScale")
	scale.Parent = root

	local ICON_GAP = 6
	local iconSize = options.iconSize or (UITheme.isLogo(options.icon) and 24 or 16)
	local icon = UITheme.icon(options.icon, iconSize)
	if icon then
		icon.AnchorPoint = Vector2.new(0, 0.5)
		icon.Parent = top -- hors de la face : son UIPadding ne la décale pas
	end

	for k, v in pairs(props or {}) do
		root[k] = v
	end

	local hovered, pressed = false, false

	local function paint(animated)
		local disabled = root:GetAttribute("Disabled") == true
		local base = disabled and UITheme.Colors.off or root.BackgroundColor3
		local shown = (hovered and not disabled) and lighten(base, 0.12) or base
		if animated then
			UITheme.tween(plate, 0.12, { BackgroundColor3 = shown })
		else
			plate.BackgroundColor3 = shown
		end
		edge.BackgroundColor3 = shade(base, 0.55)
		face.TextTransparency = disabled and 0.3 or 0
		letters.Transparency = disabled and 0.5 or 0
		if icon then
			if not UITheme.isLogo(options.icon) then
				icon.ImageColor3 = face.TextColor3
			end
			icon.ImageTransparency = face.TextTransparency
		end
	end

	-- la face monte d'un pixel au survol, s'enfonce jusqu'à la tranche à l'appui
	local function settle(duration, style)
		local y = pressed and DEPTH or (hovered and root:GetAttribute("Disabled") ~= true and -1 or 0)
		UITheme.tween(top, duration, { Position = UDim2.fromOffset(0, y) }, style)
		UITheme.tween(scale, duration, { Scale = pressed and 0.94 or 1 }, style)
	end

	-- icône + texte forment un seul groupe centré (ou calé à gauche si le texte l'est)
	local function placeIcon()
		if not icon then
			return
		end
		local label = root.Text
		if label == "" then
			pad.PaddingLeft = UDim.new(0, 10)
			setHome(icon, UDim2.new(0.5, -iconSize / 2, 0.5, 0))
			return
		end
		if options.stack then
			pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 2), UDim.new(0, 2)
			pad.PaddingTop = UDim.new(0, icon.IsLoaded and iconSize or 0)
			setHome(icon, UDim2.new(0.5, -iconSize / 2, 0, 3 + iconSize / 2))
			return
		end
		local w = UITheme.textWidth(label, root.TextSize, root.Font)
		-- bouton trop étroit (petit écran) : on garde le texte entier, l'icône disparaît.
		-- Comparaison en unités d'interface : AbsoluteSize inclut les UIScale des parents,
		-- TextBounds aussi ; leur rapport donne l'échelle réelle.
		local shown = face.TextBounds.X
		local k = (shown > 0 and w > 0) and shown / w or 1
		-- largeur fixe : lue directement (à l'appui, l'échelle change et la mesure ne serait plus juste)
		local fixed = root.Size.X.Scale == 0 and root.AutomaticSize == Enum.AutomaticSize.None
		local width = fixed and root.Size.X.Offset or root.AbsoluteSize.X / k / scale.Scale
		local fits = width <= 0 or w + iconSize + ICON_GAP + 20 <= width + 0.5
		icon.Visible = fits
		if not fits or not icon.IsLoaded then -- image absente : le texte reste centré
			pad.PaddingLeft = UDim.new(0, 10)
			return
		end
		pad.PaddingLeft = UDim.new(0, 10 + iconSize + ICON_GAP)
		if root.TextXAlignment == Enum.TextXAlignment.Left then
			setHome(icon, UDim2.new(0, 10, 0.5, 0))
		else
			-- centre du texte = milieu de la zone utile (décalée de iconSize + gap / 2)
			setHome(icon, UDim2.new(0.5, (iconSize + ICON_GAP) / 2 - w / 2 - ICON_GAP - iconSize, 0.5, 0))
		end
	end

	local function mirror()
		face.Text = root.Text
		face.Font = root.Font
		face.TextSize = root.TextSize
		letters.Thickness = root.TextSize >= 18 and 2 or 1.5
		face.TextXAlignment = root.TextXAlignment
		face.TextTruncate = root.TextTruncate
		edge.ZIndex = root.ZIndex
		top.ZIndex = root.ZIndex + 1
		plate.ZIndex = root.ZIndex + 1
		face.ZIndex = root.ZIndex + 2
		if icon then
			icon.ZIndex = root.ZIndex + 3
		end
		placeIcon()
	end

	for _, prop in ipairs({ "Text", "Font", "TextSize", "TextXAlignment", "TextTruncate", "ZIndex" }) do
		root:GetPropertyChangedSignal(prop):Connect(mirror)
	end
	root:GetPropertyChangedSignal("BackgroundColor3"):Connect(function()
		paint(true)
	end)
	root:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeIcon)
	if icon then
		whenLoaded(icon, placeIcon)
	end
	face:GetPropertyChangedSignal("TextBounds"):Connect(placeIcon)
	root:GetAttributeChangedSignal("Disabled"):Connect(function()
		paint(true) -- animé : remplace une animation en cours, qui remettrait l'ancienne couleur
	end)

	local function setPressed(value)
		pressed = value
		if value then
			settle(0.05)
		else
			settle(0.2, Enum.EasingStyle.Back)
		end
	end

	root.InputBegan:Connect(function(input)
		if root:GetAttribute("Disabled") == true then
			return
		end
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
			setPressed(true)
		end
	end)
	root.InputEnded:Connect(function(input)
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
			setPressed(false)
		end
	end)
	root.MouseEnter:Connect(function()
		hovered = true
		paint(true)
		settle(0.1)
		if options.sound ~= false and root:GetAttribute("Disabled") ~= true then
			UITheme.play("Hover")
		end
	end)
	root.MouseLeave:Connect(function()
		hovered = false
		setPressed(false)
		paint(true)
	end)
	root.Activated:Connect(function()
		if root:GetAttribute("Disabled") == true then
			if options.sound ~= false then
				UITheme.play("Fail")
			end
			return
		end
		local combo = nextCombo()
		if options.sound ~= false then
			UITheme.play("Press", 1 + combo * 0.06)
		end
		local img = icon or options.clickImage and options.clickImage()
		if img then
			UITheme.animateIcon(img, options.icon or options.clickName, combo)
		end
	end)

	mirror()
	paint()
	root.Parent = parent
	return root
end

-- ------------------------------------------------------------------ interface posée sur le jeu

-- Texte lisible sur n'importe quel décor : police ronde et contour sombre.
function UITheme.gameText(label, thickness)
	label.BackgroundTransparency = 1
	label.Font = UITheme.Font
	UITheme.outline(label, thickness or 2.5)
	return label
end

local function forever(inst, info, goal)
	TweenService:Create(inst, info, goal):Play()
end

-- Va-et-vient sans fin vers `goal` (rien si le joueur a réduit les animations).
function UITheme.loop(inst, duration, goal)
	if not reducedMotion() then
		forever(inst, TweenInfo.new(duration, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), goal)
	end
end

-- Flotte sur place : monte de `rise` px et se balance de `sway` degrés, sans fin.
function UITheme.float(inst, rise, sway)
	if reducedMotion() then
		return
	end
	local Sine, InOut = Enum.EasingStyle.Sine, Enum.EasingDirection.InOut
	inst.Rotation = -sway
	forever(inst, TweenInfo.new(1.1 + math.random() * 0.4, Sine, InOut, -1, true), { Rotation = sway })
	forever(
		inst,
		TweenInfo.new(0.8 + math.random() * 0.4, Sine, InOut, -1, true),
		{ Position = inst.Position - UDim2.fromOffset(0, rise) }
	)
end

-- Vie au repos d'un gros bouton : le logo flotte (dans `float`), un reflet passe sur la plaque.
local function idle(plate, float)
	if reducedMotion() then
		return
	end
	local Sine, InOut = Enum.EasingStyle.Sine, Enum.EasingDirection.InOut
	float.Rotation = -4
	forever(float, TweenInfo.new(0.9 + math.random() * 0.4, Sine, InOut, -1, true), { Rotation = 4 })
	forever(
		float,
		TweenInfo.new(0.7 + math.random() * 0.3, Sine, InOut, -1, true),
		{ Position = UDim2.new(0.5, 0, 0.5, -4) }
	)

	local shine = Instance.new("Frame")
	shine.Name = "Shine"
	shine.BackgroundColor3 = Color3.new(1, 1, 1)
	shine.BorderSizePixel = 0
	shine.Size = UDim2.fromScale(1, 1)
	corner(shine, 20)
	local band = Instance.new("UIGradient")
	band.Rotation = 25
	band.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.4, 1),
		NumberSequenceKeypoint.new(0.5, 0.45),
		NumberSequenceKeypoint.new(0.6, 1),
		NumberSequenceKeypoint.new(1, 1),
	})
	band.Offset = Vector2.new(-1.2, 0)
	band.Parent = shine
	shine.Parent = plate
	local pause = 1.8 + math.random() * 1.6
	forever(band, TweenInfo.new(0.6, Sine, InOut, -1, false, pause), { Offset = Vector2.new(1.2, 0) })
end

-- Gros bouton carré : logo au centre, nom écrit sur le bas du bouton.
function UITheme.hudButton(parent, text, logo, color, props)
	local img = UITheme.icon(logo, 62)
	local button = UITheme.depthButton(parent, "", color, props, {
		radius = 20,
		depth = 5,
		outline = 3,
		clickName = logo,
		clickImage = function()
			return img
		end,
	})
	button.Size = UDim2.fromOffset(84, 89)
	local top = button:FindFirstChild("Top")
	if img then
		img.AnchorPoint = Vector2.new(0.5, 0.5)
		img.Position = UDim2.new(0.5, 0, 0.5, -7)
		img.ZIndex = button.ZIndex + 3
		local float = Instance.new("Frame")
		float.Name = "Float"
		float.BackgroundTransparency = 1
		float.AnchorPoint = Vector2.new(0.5, 0.5) -- tourne et grandit autour de son centre
		float.Position = UDim2.fromScale(0.5, 0.5)
		float.Size = UDim2.fromScale(1, 1)
		float.ZIndex = button.ZIndex + 3
		local grow = Instance.new("UIScale")
		grow.Parent = float
		img.Parent = float
		float.Parent = top
		idle(top:FindFirstChild("Plate"), float)
		button.MouseEnter:Connect(function()
			UITheme.tween(grow, 0.22, { Scale = 1.16 }, Enum.EasingStyle.Back)
		end)
		button.MouseLeave:Connect(function()
			UITheme.tween(grow, 0.18, { Scale = 1 })
		end)
	end
	local caption = Instance.new("TextLabel")
	caption.Name = "Caption"
	caption.AnchorPoint = Vector2.new(0.5, 1)
	caption.Position = UDim2.new(0.5, 0, 1, 1)
	caption.Size = UDim2.new(1, 30, 0, 22)
	caption.TextSize = 19
	caption.TextColor3 = UITheme.Colors.text
	caption.Text = text
	caption.ZIndex = button.ZIndex + 4
	UITheme.gameText(caption)
	caption.Parent = top
	return button
end

--[[
	Bulle à la taille de son texte (recalculée à chaque changement de texte, de logo ou d'écran).
	Le texte passe à la ligne au-delà de maxWidth. options : textSize, maxWidth, minWidth, padY, padX (marges égales),
	logo + logoSize + logoColor (nom UITheme.Logos ou Icons). Renvoie l'image du logo ou nil.
]]
function UITheme.fitBubble(label, options)
	options = options or {}
	local base = options.textSize or label.TextSize
	local padY = options.padY or 8
	local pad = label:FindFirstChildOfClass("UIPadding")
	if not pad then
		pad = Instance.new("UIPadding")
		pad.Parent = label
	end
	local padX = options.padX or 16
	pad.PaddingLeft, pad.PaddingRight = UDim.new(0, padX), UDim.new(0, padX)
	local logo = options.logo
		and UITheme.labelIcon(label, options.logo, { size = options.logoSize or 24, color = options.logoColor })
	label.TextScaled = false
	label.TextWrapped = true
	local function fit()
		local camera = workspace.CurrentCamera
		-- caméra pas encore prête (1 × 1) : écran standard, recalculé dès que sa taille est connue
		local view = camera and camera.ViewportSize.X > 1 and camera.ViewportSize or Vector2.new(1280, 720)
		local size = math.floor(base * math.clamp(view.Y / 720, 0.7, 1) + 0.5)
		label.TextSize = size
		local side = pad.PaddingLeft.Offset + pad.PaddingRight.Offset
		local widest = math.min(options.maxWidth or 560, math.max(view.X, 320) * 0.7) - side
		-- chiffres remplacés par le plus large : un chrono ne fait pas trembler la bulle
		local bounds =
			TextService:GetTextSize((label.Text:gsub("%d", "8")), size, label.Font, Vector2.new(widest, 2000))
		label.Size = UDim2.fromOffset(
			math.max(options.minWidth or 0, math.ceil(bounds.X) + side + 2),
			math.ceil(bounds.Y) + padY * 2
		)
	end
	label:GetPropertyChangedSignal("Text"):Connect(fit)
	pad:GetPropertyChangedSignal("PaddingLeft"):Connect(fit)
	local camera = workspace.CurrentCamera
	if camera then
		local connection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
		label.Destroying:Connect(function()
			connection:Disconnect()
		end)
	end
	fit()
	return logo
end

-- Largeur d'un texte (pour les puces à taille fixe : AutomaticSize ne voit pas le padding de la face).
function UITheme.textWidth(text, size, font)
	return TextService:GetTextSize(text, size, font or UITheme.Font, Vector2.new(2000, 100)).X
end

return UITheme
