--!nonstrict
--[[
	UITheme — thème d'interface inspiré de Claude Code et Codex + palette sonore UI.

	Règles :
	  - Neutres chauds presque noirs (fond, surface, surface relevée), séparés par des filets de
	    1 px plutôt que par des dégradés ou des néons. Un seul accent : le corail de Claude, réservé
	    à l'action principale et aux repères (point de l'assistant, étape en cours).
	  - Boutons plats : remplissage, filet discret, légère réduction à l'appui (pas d'épaisseur).
	    Les boutons gris (Colors.steel) sont des boutons secondaires (surface relevée + filet).
	  - Texte : BuilderSans pour l'interface, police à chasse fixe (Code) pour les statuts et
	    méta-informations, comme dans un terminal.
	  - Sons : 6 catégories (Hover, Press, Open, Close, Success, Fail), un seul son par catégorie à
	    la fois, tous dans le SoundGroup « UI ». Success ne se joue que sur une confirmation du
	    serveur (c'est à l'appelant de respecter ça : jamais sur un clic).

	Module CLIENT (utilise SoundService / TweenService côté client). Aucun secret.
]]

local SoundService = game:GetService("SoundService")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")

local UITheme = {}

-- ------------------------------------------------------------------ palette

UITheme.Colors = {
	-- surfaces (du plus profond au plus relevé)
	bg = Color3.fromRGB(26, 25, 24), -- fond des champs et zones encastrées
	panel = Color3.fromRGB(38, 38, 36), -- surface des fenêtres
	field = Color3.fromRGB(31, 30, 29), -- zones de saisie / listes (encastrées)
	steel = Color3.fromRGB(52, 51, 48), -- surface relevée : boutons secondaires
	border = Color3.fromRGB(70, 68, 64), -- filets de 1 px
	panelEdge = Color3.fromRGB(70, 68, 64), -- (ancien nom) filet des panneaux
	-- texte
	text = Color3.fromRGB(240, 238, 230), -- blanc cassé chaud
	muted = Color3.fromRGB(163, 161, 153),
	faint = Color3.fromRGB(115, 113, 107),
	-- accent et états
	accent = Color3.fromRGB(217, 119, 87), -- corail Claude : action principale
	accent2 = Color3.fromRGB(232, 168, 124), -- corail clair : mise en avant rare
	ok = Color3.fromRGB(116, 170, 118),
	warn = Color3.fromRGB(214, 168, 92),
	danger = Color3.fromRGB(214, 100, 92),
	-- conversation
	userBubble = Color3.fromRGB(52, 51, 48), -- message du joueur : surface relevée
	botBubble = Color3.fromRGB(46, 45, 43), -- puces, lignes d'historique
}

UITheme.Font = Enum.Font.BuilderSansBold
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

local function iconId(name)
	local id = name and UITheme.Icons[name]
	if type(id) ~= "string" or id == "" then
		return nil
	end
	return id:match("^rbx") and id or ("rbxassetid://" .. id)
end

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
	img.ImageColor3 = color or UITheme.Colors.text
	img.ScaleType = Enum.ScaleType.Fit
	img.Size = UDim2.fromOffset(size or 18, size or 18)
	return img
end

-- Icône devant le texte d'une étiquette (TextLabel). Texte centré : l'icône se colle au texte
-- (marges gauche et droite agrandies pareil, le texte reste centré) ; texte calé à gauche :
-- l'icône prend la marge gauche. Renvoie l'ImageLabel (pour la teinter / l'estomper) ou nil.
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
		pad.PaddingLeft = UDim.new(0, 12)
		pad.Parent = label
	end
	local gap = options.gap or 8
	local room = size + gap
	img.ZIndex = label.ZIndex + 1
	img.Parent = label
	if label.TextXAlignment == Enum.TextXAlignment.Left then
		img.AnchorPoint = Vector2.new(1, 0.5)
		img.Position = UDim2.new(0, -gap, 0.5, 0) -- dans la marge gauche agrandie
		pad.PaddingLeft = UDim.new(pad.PaddingLeft.Scale, pad.PaddingLeft.Offset + room)
		return img
	end
	pad.PaddingLeft = UDim.new(pad.PaddingLeft.Scale, pad.PaddingLeft.Offset + room)
	pad.PaddingRight = UDim.new(pad.PaddingRight.Scale, pad.PaddingRight.Offset + room)
	img.AnchorPoint = Vector2.new(1, 0.5)
	local function place()
		-- TextBounds est en pixels écran ; l'échelle réelle (UIScale des parents) vient de l'icône
		local k = img.AbsoluteSize.X > 0 and img.AbsoluteSize.X / size or 1
		img.Position = UDim2.new(0.5, -(label.TextBounds.X / k) / 2 - gap, 0.5, 0)
	end
	label:GetPropertyChangedSignal("TextBounds"):Connect(place)
	img:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
	place()
	return img
end

-- IDs Roblox des sons (à remplir après import de assets/sfx/*.wav). Vide = silencieux.
UITheme.Sounds = {
	Hover = "rbxassetid://96401264867459",
	Press = "rbxassetid://97753772796212",
	Open = "rbxassetid://81016664251847",
	Close = "rbxassetid://77126061837268",
	Success = "rbxassetid://103001215849908",
	Fail = "rbxassetid://94643370768680",
	-- sons de jeu (aventure générée) : assets/sfx/game_*.wav
	Collect = "rbxassetid://100421030491911",
	Checkpoint = "rbxassetid://120237232981787",
	Hurt = "rbxassetid://129204847403208",
	Win = "rbxassetid://79266388680838", -- game_win.wav : victoire
	GameStart = "rbxassetid://115502179827523", -- game_start.wav : entrée dans un jeu
	Respawn = "rbxassetid://114745613611509", -- game_respawn.wav : réapparition pendant une partie
	-- sons de Developer City : assets/sfx/city_*.wav (Door, Elevator*, Teleport sont spatialisés)
	Door = "rbxassetid://131566692210585",
	ElevatorDing = "rbxassetid://80374343581770",
	ElevatorHum = "rbxassetid://136146274102916", -- boucle
	Teleport = "rbxassetid://118713147796019",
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

local function luminance(color)
	return 0.2126 * color.R + 0.7152 * color.G + 0.0722 * color.B
end

-- Couleur de texte lisible sur un fond donné.
function UITheme.onColor(color)
	return luminance(color) > 0.6 and Color3.fromRGB(26, 25, 24) or UITheme.Colors.text
end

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

-- Fenêtre : surface unie, coins arrondis, filet discret. Retourne le filet.
function UITheme.stylePanel(frame, radius)
	frame.BackgroundColor3 = UITheme.Colors.panel
	frame.BackgroundTransparency = 0
	frame.BorderSizePixel = 0
	corner(frame, radius or 12)
	return UITheme.stroke(frame, UITheme.Colors.border, 0)
end

-- Zone encastrée (champ de saisie, liste) : plus sombre que la fenêtre, même filet.
function UITheme.styleField(frame, radius)
	frame.BackgroundColor3 = UITheme.Colors.field
	frame.BackgroundTransparency = 0
	frame.BorderSizePixel = 0
	corner(frame, radius or 8)
	return UITheme.stroke(frame, UITheme.Colors.border, 0.35)
end

-- Barre de défilement fine et neutre.
function UITheme.styleScroll(scroll)
	scroll.ScrollBarThickness = 4
	scroll.ScrollBarImageColor3 = UITheme.Colors.border
	scroll.ScrollBarImageTransparency = 0
	scroll.BorderSizePixel = 0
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
function UITheme.play(category)
	local now = os.clock()
	if lastPlayed[category] and now - lastPlayed[category] < (MIN_GAP[category] or 0.03) then
		return
	end
	lastPlayed[category] = now
	local s = getSound(category)
	if s then
		s:Stop()
		s.TimePosition = 0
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

-- ------------------------------------------------------------------ bouton plat

--[[
	Retourne un TextButton (la racine reste le bouton : Activated, Position, Size, LayoutOrder,
	Visible, Text, BackgroundColor3 marchent comme avant). La racine est invisible et porte un
	enfant « Face » (la surface visible). Text / police / taille / alignement / ZIndex de la racine
	sont recopiés sur la face ; la couleur du texte est choisie selon le fond (lisibilité).
	Le nom historique « depthButton » est gardé : le bouton est désormais plat (style Claude Code).
	Désactiver : bouton:SetAttribute("Disabled", true).
	Options : sound = false pour couper les sons, radius (px, défaut 7),
	          icon = "<nom>" (UITheme.Icons) : icône teintée comme le texte, centrée avec lui ;
	          bouton sans texte = icône seule centrée. Sans identifiant : texte seul, inchangé.
]]
function UITheme.depthButton(parent, text, color, props, options)
	options = options or {}
	local root = Instance.new("TextButton")
	root.AutoButtonColor = false
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0
	root.Text = text
	root.TextTransparency = 1
	root.Font = UITheme.MediumFont
	root.TextSize = 14
	root.TextColor3 = UITheme.Colors.text
	root.BackgroundColor3 = color

	local face = Instance.new("TextLabel")
	face.Name = "Face"
	face.BorderSizePixel = 0
	face.TextWrapped = false
	face.Size = UDim2.fromScale(1, 1)
	face.Parent = root
	corner(face, options.radius or 7)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 10), UDim.new(0, 10)
	pad.Parent = face

	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Thickness = 1
	stroke.Parent = face

	local scale = Instance.new("UIScale")
	scale.Parent = root

	local ICON_GAP = 6
	local iconSize = options.iconSize or 16
	local icon = UITheme.icon(options.icon, iconSize)
	if icon then
		icon.AnchorPoint = Vector2.new(0, 0.5)
		icon.Parent = root -- hors de la face : son UIPadding ne la décale pas
	end

	for k, v in pairs(props or {}) do
		root[k] = v
	end

	local hovered = false

	local function paint()
		local disabled = root:GetAttribute("Disabled") == true
		local base = root.BackgroundColor3
		local dark = luminance(base) < 0.3
		local top = base
		if hovered and not disabled then
			top = dark and lighten(base, 0.07) or shade(base, 1.08)
		end
		face.BackgroundColor3 = top
		face.TextColor3 = UITheme.onColor(base)
		-- surfaces sombres : filet clair et visible ; boutons colorés : filet ton sur ton presque invisible
		stroke.Color = dark and UITheme.Colors.border or lighten(base, 0.25)
		stroke.Transparency = disabled and 0.85 or (dark and 0 or 0.6)
		face.BackgroundTransparency = disabled and 0.5 or 0
		face.TextTransparency = disabled and 0.55 or 0
		if icon then
			icon.ImageColor3 = face.TextColor3
			icon.ImageTransparency = face.TextTransparency
		end
	end

	-- icône + texte forment un seul groupe centré (ou calé à gauche si le texte l'est)
	local function placeIcon()
		if not icon then
			return
		end
		local label = root.Text
		if label == "" then
			pad.PaddingLeft = UDim.new(0, 10)
			icon.Position = UDim2.new(0.5, -iconSize / 2, 0.5, 0)
			return
		end
		local w = UITheme.textWidth(label, root.TextSize, root.Font)
		-- bouton trop étroit (petit écran) : on garde le texte entier, l'icône disparaît.
		-- Comparaison en unités d'interface : AbsoluteSize inclut les UIScale des parents,
		-- TextBounds aussi ; leur rapport donne l'échelle réelle.
		local shown = face.TextBounds.X
		local k = (shown > 0 and w > 0) and shown / w or 1
		local width = root.AbsoluteSize.X / k
		local fits = width <= 0 or w + iconSize + ICON_GAP + 20 <= width + 0.5
		icon.Visible = fits
		if not fits then
			pad.PaddingLeft = UDim.new(0, 10)
			return
		end
		pad.PaddingLeft = UDim.new(0, 10 + iconSize + ICON_GAP)
		if root.TextXAlignment == Enum.TextXAlignment.Left then
			icon.Position = UDim2.new(0, 10, 0.5, 0)
		else
			-- centre du texte = milieu de la zone utile (décalée de iconSize + gap / 2)
			icon.Position = UDim2.new(0.5, (iconSize + ICON_GAP) / 2 - w / 2 - ICON_GAP - iconSize, 0.5, 0)
		end
		icon.ZIndex = root.ZIndex + 2
	end

	local function mirror()
		face.Text = root.Text
		face.Font = root.Font
		face.TextSize = root.TextSize
		face.TextXAlignment = root.TextXAlignment
		face.TextTruncate = root.TextTruncate
		face.ZIndex = root.ZIndex + 1
		placeIcon()
	end

	for _, prop in ipairs({ "Text", "Font", "TextSize", "TextXAlignment", "TextTruncate", "ZIndex" }) do
		root:GetPropertyChangedSignal(prop):Connect(mirror)
	end
	root:GetPropertyChangedSignal("BackgroundColor3"):Connect(paint)
	root:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeIcon)
	face:GetPropertyChangedSignal("TextBounds"):Connect(placeIcon)
	root:GetAttributeChangedSignal("Disabled"):Connect(paint)

	local function setPressed(value)
		TweenService:Create(scale, TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Scale = value and 0.96 or 1,
		}):Play()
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
		paint()
		if options.sound ~= false and root:GetAttribute("Disabled") ~= true then
			UITheme.play("Hover")
		end
	end)
	root.MouseLeave:Connect(function()
		hovered = false
		setPressed(false)
		paint()
	end)
	root.Activated:Connect(function()
		if options.sound ~= false then
			UITheme.play(root:GetAttribute("Disabled") == true and "Fail" or "Press")
		end
	end)

	mirror()
	paint()
	root.Parent = parent
	return root
end

-- Largeur d'un texte (pour les puces à taille fixe : AutomaticSize ne voit pas le padding de la face).
function UITheme.textWidth(text, size, font)
	return TextService:GetTextSize(text, size, font or UITheme.Font, Vector2.new(2000, 100)).X
end

return UITheme
