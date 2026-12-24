--!nonstrict
--[[
	Recipes — de quelques mots à un mini-jeu complet (données et fonctions pures).

	Une recette = un genre de mini-jeu équilibré : mécaniques, réglages, décors possibles, noms.
	  strong : mots qui nomment le genre (« tour », « labyrinthe ») ; le dernier cité gagne
	  weak   : mots qui le suggèrent (« zombies », « pièces ») ; utilisés sans mot fort seulement
	  closed : le terrain est occupé par la recette, un parcours de plateformes n'y tient pas
	  board  : terrain entièrement réservé (et de taille fixe) : seuls BOARD_EXTRAS et `accepts`
	           peuvent s'y ajouter ; ses propres mécaniques ne se retirent pas
	  fixed  : la carte garde la taille de la recette
	Mots-clés : même écriture que les définitions de mécaniques (sans accents, « stem* » = préfixe).

	Ajouter un genre : une entrée dans LIST. Les décors cités ici doivent être gratuits (ThemeGate).
]]

local Recipes = {}

local LIST = {
	{
		id = "obby",
		label = "parcours",
		strong = { "obby", "parkour", "parcours", "plateforme", "platform*", "sol est de la lave", "floor is lava" },
		weak = { "obstacle", "saut", "saute*", "jump*", "ninja", "checkpoint*", "piege", "trap" },
		mechanics = { "Parkour", "Checkpoints", "Collectibles", "Progression" },
		params = {
			Exploration = { mapSize = 140 },
			Parkour = { layout = 1, platformCount = 22, maxGap = 4, hazardCount = 4, vanishCount = 3, deadly = 1 },
			Checkpoints = { count = 4 },
			Collectibles = { count = 8 },
		},
		themes = { "Jungle", "Ice", "Night" },
		names = { "La Course du Vide", "Saut Périlleux", "Le Grand Parcours", "Pas à Côté" },
		pitch = "saute de plateforme en plateforme, évite les barres qui tournent et ne touche pas le sol",
	},
	{
		id = "tower",
		label = "tour",
		strong = {
			"tour",
			"tower",
			"escalad*",
			"grimpe*",
			"climb*",
			"montagne",
			"mountain",
			"gratte ciel",
			"qui monte",
			"rising",
			"inondation",
			"tsunami",
			"flood",
		},
		weak = {},
		mechanics = { "Parkour", "Checkpoints", "Collectibles", "Progression" },
		params = {
			Exploration = { mapSize = 120 },
			Parkour = { layout = 2, platformCount = 24, maxGap = 4, hazardCount = 3, vanishCount = 3, deadly = 1 },
			Checkpoints = { count = 5 },
			Collectibles = { count = 6 },
			Progression = { requiredPercent = 50 },
		},
		themes = { "Night", "Ice", "Jungle" },
		names = { "La Tour Infinie", "Toujours Plus Haut", "Le Sommet", "La Grande Montée" },
		pitch = "grimpe jusqu'au sommet sans tomber",
	},
	{
		id = "arena",
		label = "arène",
		strong = { "arene", "arena", "combat*", "battle", "bagarre", "guerre", "war", "gladiateur", "fight*" },
		weak = {
			"zombie",
			"monstre",
			"monster",
			"ennemi",
			"enem*",
			"boss",
			"epee",
			"sword",
			"dragon",
			"chevalier",
			"knight",
			"tuer",
			"kill",
			"dinosaure",
			"robot",
			"alien",
			"extraterrestre",
			"pvp",
		},
		mechanics = { "Combat", "Enemies", "Progression" },
		params = {
			Exploration = { mapSize = 110 },
			Enemies = { count = 14, waves = 3, boss = 1 },
			Zombies = { count = 14 },
			Progression = { goalZone = 0 },
		},
		themes = { "Night", "Jungle", "Ice" },
		names = { "La Dernière Vague", "L'Arène Maudite", "Seul Contre Tous", "Le Boss Final" },
		pitch = "attrape ton épée, élimine les vagues d'ennemis puis bats le boss",
	},
	{
		id = "survival",
		label = "survie",
		strong = { "survie", "survival", "survi*", "tenir le plus" },
		weak = { "apocalypse", "invasion" },
		mechanics = { "Survival", "Combat", "Enemies", "Progression" },
		params = {
			Exploration = { mapSize = 110 },
			Survival = { seconds = 75 },
			Enemies = { count = 12, waves = 1, boss = 0 },
			Zombies = { count = 12 },
			Progression = { goalZone = 0 },
		},
		themes = { "Night", "Jungle", "Ice" },
		names = { "Tiens Bon !", "La Nuit la Plus Longue", "Jusqu'à l'Aube", "Dernier Debout" },
		pitch = "tiens jusqu'à la fin du compte à rebours : les ennemis arrivent de plus en plus vite",
	},
	{
		id = "maze",
		label = "labyrinthe",
		strong = {
			"labyrinthe",
			"maze",
			"dedale",
			"horreur",
			"horror",
			"effrayant",
			"scary",
			"peur",
			"hante",
			"hantee",
			"haunted",
			"backroom*",
		},
		weak = { "fantome", "ghost", "echap*", "evade*", "escape" },
		mechanics = { "Maze", "Collectibles", "Enemies", "Progression" },
		params = {
			Exploration = { mapSize = 130 },
			Maze = { size = 8 },
			Collectibles = { count = 5 },
			Combat = { armed = 0 },
			Enemies = { count = 4, waves = 1, boss = 0, mustKill = 0 },
			Zombies = { count = 4 },
		},
		themes = { "Night", "Jungle" },
		names = { "Le Labyrinthe Oublié", "Perdu dans le Noir", "Aucune Sortie", "Les Couloirs Hantés" },
		pitch = "retrouve les objets, fuis les fantômes qui traversent les murs et trouve la sortie",
		closed = true,
	},
	{
		id = "race",
		label = "course",
		strong = { "course", "race", "racing", "circuit", "sprint", "rallye", "marathon", "kart" },
		weak = { "voiture", "moto", "glissade", "ski", "speedrun*", "vitesse", "speed", "contre la montre" },
		mechanics = { "Race", "Timer", "Progression" },
		params = {
			Exploration = { mapSize = 140 },
			Race = { lanes = 4, obstacleCount = 14 },
			Timer = { parSeconds = 60 },
		},
		themes = { "Jungle", "Ice", "Night" },
		names = { "Turbo Sprint", "Le Grand Circuit", "À Fond !", "Dernier Virage" },
		pitch = "fonce jusqu'à l'arrivée : saute les haies, attrape les éclairs et bats le chrono",
		closed = true,
	},
	{
		id = "simulator",
		label = "simulateur",
		strong = { "simulat*", "tycoon", "usine", "factory", "clicker", "idle" },
		weak = {
			"argent",
			"money",
			"riche",
			"rich",
			"economie",
			"economy",
			"boutique",
			"magasin",
			"shop",
			"mine",
			"mineur",
			"cash",
			"ameliorat*",
			"upgrade*",
		},
		mechanics = { "Economy", "Shops", "Collectibles", "Progression" },
		params = {
			Exploration = { mapSize = 120 },
			Economy = { startingMoney = 0, goalPrice = 250 },
			Collectibles = { count = 30 },
			Progression = { goalZone = 0 },
		},
		themes = { "Jungle", "Ice", "Night" },
		names = { "De Zéro à Millionnaire", "L'Empire des Pièces", "Pluie d'Or", "Mon Premier Million" },
		pitch = "ramasse des pièces, achète des améliorations et construis le monument",
		closed = true,
	},
	{
		id = "treasure",
		label = "chasse au trésor",
		strong = { "chasse", "tresor", "treasure", "aventure", "adventure", "explor*", "quete", "quest", "pirate" },
		weak = {
			"collect*",
			"ramass*",
			"recuper*",
			"piece",
			"coin",
			"objet",
			"item",
			"gemme",
			"gem",
			"diamant",
			"etoile",
			"star",
			"ile",
			"island",
			"decouv*",
		},
		mechanics = { "Relief", "Collectibles", "Timer", "Progression" },
		params = {
			Exploration = { mapSize = 140 },
			Relief = { count = 9 },
			Collectibles = { count = 15, spread = 1 },
			Progression = { requiredPercent = 80 },
			Timer = { parSeconds = 120 },
		},
		themes = { "Jungle", "Ice", "Night" },
		names = { "L'Île aux Trésors", "La Chasse est Ouverte", "Le Trésor Perdu", "Les Collines d'Or" },
		pitch = "grimpe sur les collines, trouve les trésors cachés et file à l'arrivée",
	},
	-- ---------------------------------------------------- grands genres de Roblox (0.5.20)
	{
		id = "colors",
		label = "jeu des couleurs",
		strong = { "block party", "color block", "jeu de couleurs", "jeu des couleurs", "danse", "dance", "disco" },
		weak = { "couleur*", "color*" },
		mechanics = { "ColorParty", "Progression" },
		params = { Exploration = { mapSize = 110 }, Progression = { goalZone = 0 } },
		themes = { "Night", "Ice", "Jungle" },
		names = { "Color Party", "La Bonne Couleur", "Pixel Panique", "Piste de Danse" },
		pitch = "cours sur la couleur annoncée avant que les autres dalles ne tombent",
		board = true,
	},
	{
		id = "falling",
		label = "sol qui s'effondre",
		strong = {
			"spleef",
			"tnt run",
			"hexagon*",
			"falling",
			"effondre*",
			"sol qui tombe",
			"sol qui disparait",
			"blocs qui tombent",
			"dalles qui tombent",
		},
		weak = { "tomber" },
		mechanics = { "Crumble", "Survival", "Progression" },
		params = { Exploration = { mapSize = 100 }, Survival = { seconds = 60 }, Progression = { goalZone = 0 } },
		themes = { "Ice", "Night", "Jungle" },
		names = { "Sol Fragile", "Ne T'arrête Pas", "Chute Libre", "Dernier Étage" },
		pitch = "ne t'arrête jamais : chaque dalle touchée s'effondre sous tes pieds",
		board = true,
	},
	{
		id = "glass",
		label = "pont de verre",
		strong = { "pont de verre", "glass bridge", "glass", "verre", "vitre*" },
		weak = {},
		mechanics = { "GlassBridge", "Timer", "Progression" },
		params = { Exploration = { mapSize = 140 }, Timer = { parSeconds = 90 }, Progression = { goalZone = 1 } },
		themes = { "Night", "Ice", "Jungle" },
		names = { "Le Pont de Verre", "Un Pas de Trop", "Gauche ou Droite ?", "Verre Brisé" },
		pitch = "à chaque rangée, une vitre tient et l'autre casse : trouve le bon chemin",
		board = true,
	},
	{
		id = "redlight",
		label = "1, 2, 3 soleil",
		strong = {
			"1 2 3 soleil",
			"un deux trois soleil",
			"trois soleil",
			"red light",
			"green light",
			"feu rouge",
			"feu vert",
			"squid*",
			"poupee",
		},
		weak = { "soleil", "statue*" },
		mechanics = { "RedLight", "Timer", "Progression" },
		params = { Exploration = { mapSize = 140 }, Timer = { parSeconds = 60 }, Progression = { goalZone = 1 } },
		themes = { "Jungle", "Ice", "Night" },
		names = { "1, 2, 3 Soleil", "Ne Bouge Plus !", "La Poupée te Regarde", "Feu Rouge, Feu Vert" },
		pitch = "avance quand la poupée a le dos tourné et ne bouge plus quand elle te regarde",
		board = true,
	},
	{
		id = "sweeper",
		label = "balai tournant",
		strong = {
			"balai*",
			"sweeper",
			"wipeout",
			"tourniquet",
			"fall guys",
			"barre tournante",
			"barre qui tourne",
			"barres qui tournent",
			"barres tournantes",
		},
		weak = {},
		mechanics = { "Sweeper", "Survival", "Progression" },
		params = { Exploration = { mapSize = 100 }, Survival = { seconds = 60 }, Progression = { goalZone = 0 } },
		themes = { "Night", "Ice", "Jungle" },
		names = { "Le Grand Balai", "Saute ou Tombe", "Tourniquet Fou", "Balayé !" },
		pitch = "saute par-dessus les barres qui tournent et reste sur le disque",
		board = true,
	},
	{
		id = "disasters",
		label = "catastrophes naturelles",
		strong = { "catastrophe*", "disaster*", "meteor*", "ouragan", "tornade", "tempete", "orage" },
		weak = { "seisme" },
		mechanics = { "Disasters", "Survival", "Progression" },
		params = { Exploration = { mapSize = 116 }, Survival = { seconds = 75 }, Progression = { goalZone = 0 } },
		themes = { "Jungle", "Ice", "Night" },
		names = { "Alerte Catastrophe", "Fin du Monde", "Tempête en Vue", "Abri ou Colline ?" },
		pitch = "lis l'alerte, cours te mettre à l'abri et survis aux météores, à la foudre et aux inondations",
		board = true,
	},
	{
		id = "defense",
		label = "défense de base",
		strong = {
			"defense*",
			"defend*",
			"tower defense",
			"tower defence",
			"tourelle",
			"turret*",
			"defends la tour",
			"defendre la tour",
			"protege*",
		},
		weak = { "chateau", "base" },
		mechanics = { "Defense", "Combat", "Enemies", "Progression" },
		params = {
			Exploration = { mapSize = 130 },
			Enemies = { count = 20, waves = 4, boss = 1 },
			Zombies = { count = 20 },
			Progression = { goalZone = 0 },
		},
		themes = { "Jungle", "Ice", "Night" },
		names = { "Le Dernier Cristal", "Tourelles en Folie", "Ils Ne Passeront Pas", "Défense Totale" },
		pitch = "achète des tourelles et arrête les ennemis avant qu'ils n'atteignent le cristal",
		board = true,
		accepts = { "Zombies" },
	},
	{
		id = "shooter",
		label = "jeu de tir",
		strong = {
			"jeu de tir",
			"tir",
			"tirer",
			"shooter",
			"shoot*",
			"fps",
			"pistolet",
			"gun",
			"fusil",
			"paintball",
			"sniper",
			"blaster",
		},
		weak = { "laser" },
		mechanics = { "Combat", "Enemies", "Progression" },
		params = {
			Exploration = { mapSize = 120 },
			Combat = { ranged = 1, damage = 14 },
			Enemies = { count = 22, waves = 4, boss = 1 },
			Zombies = { count = 22 },
			Progression = { goalZone = 0 },
		},
		themes = { "Night", "Ice", "Jungle" },
		names = { "Blaster Zone", "Tir à Volonté", "Dernier Chargeur", "Cible Verrouillée" },
		pitch = "prends ton blaster, vise et élimine les vagues avant qu'elles ne t'atteignent",
	},
	{
		id = "farm",
		label = "ferme",
		strong = {
			"ferme",
			"fermier",
			"farm*",
			"jardin*",
			"garden*",
			"agricul*",
			"potager",
			"recolt*",
			"harvest*",
			"legume*",
		},
		weak = { "plante*", "graine", "seed" },
		mechanics = { "Farming", "Collectibles", "Progression" },
		params = {
			Exploration = { mapSize = 116 },
			Collectibles = { count = 12 },
			Progression = { goalZone = 0 },
		},
		themes = { "Jungle", "Ice", "Night" },
		names = { "Mon Petit Potager", "La Ferme d'Or", "Graine de Champion", "Récolte Royale" },
		pitch = "plante, récolte, achète de meilleures graines et construis la serre d'or",
		board = true,
	},
	{
		id = "pets",
		label = "simulateur d'animaux",
		strong = { "simulateur d animaux", "simulateur d animal", "pet simulator", "adopte*", "adopt me" },
		weak = { "animaux", "animal", "pet", "compagnon", "companion", "familier", "oeuf*", "egg*" },
		mechanics = { "Economy", "Shops", "Collectibles", "Pets", "Progression" },
		params = {
			Exploration = { mapSize = 120 },
			Economy = { startingMoney = 0, goalPrice = 500 },
			Collectibles = { count = 30 },
			Progression = { goalZone = 0 },
		},
		themes = { "Jungle", "Ice", "Night" },
		names = { "Mes Petits Monstres", "L'Œuf Magique", "La Team Dragon", "Animaux & Cie" },
		pitch = "ramasse des pièces, ouvre des œufs et laisse tes animaux multiplier tes gains",
		closed = true,
		fixed = true,
	},
	{
		id = "quiz",
		label = "quiz vrai ou faux",
		strong = { "quiz*", "vrai ou faux", "true or false", "trivia", "culture generale", "question*" },
		weak = { "devinette", "school", "ecole" },
		mechanics = { "Quiz", "Progression" },
		params = { Exploration = { mapSize = 100 }, Progression = { goalZone = 0 } },
		themes = { "Night", "Ice", "Jungle" },
		names = { "Vrai ou Faux ?", "Le Grand Quiz", "Cerveau en Feu", "Question Piège" },
		pitch = "cours sur VRAI ou sur FAUX avant que le mauvais plateau ne tombe",
		board = true,
	},
	{
		id = "delivery",
		label = "livraison",
		strong = { "livrais*", "livreur", "livrer", "delivery", "pizza*", "colis", "facteur" },
		weak = { "ville", "city" },
		mechanics = { "Delivery", "Timer", "Progression" },
		params = { Exploration = { mapSize = 130 }, Timer = { parSeconds = 120 }, Progression = { goalZone = 0 } },
		themes = { "Ice", "Night", "Jungle" },
		names = { "Livraison Express", "Pizza Turbo", "Colis Urgent", "Le Livreur Fou" },
		pitch = "prends un colis, trouve la bonne maison et évite les voitures",
		board = true,
	},
	{
		id = "stealth",
		label = "infiltration",
		strong = {
			"infiltr*",
			"espion*",
			"spy",
			"furtif",
			"furtive",
			"stealth",
			"braquage",
			"heist",
			"cambriol*",
			"voleur",
			"jailbreak",
			"prison*",
			"evasion",
		},
		weak = { "garde", "gardien", "police*" },
		mechanics = { "Stealth", "Collectibles", "Timer", "Progression" },
		params = {
			Exploration = { mapSize = 140 },
			Collectibles = { count = 5 },
			Timer = { parSeconds = 120 },
			Progression = { goalZone = 1 },
		},
		themes = { "Night", "Ice", "Jungle" },
		names = { "Évasion", "Pas Vu, Pas Pris", "Le Casse du Siècle", "Dans l'Ombre" },
		pitch = "ramasse les clés et sors sans entrer dans le regard des gardiens",
		board = true,
	},
	{
		id = "football",
		label = "football",
		strong = { "foot*", "soccer", "ballon", "penalty", "marquer des buts" },
		weak = { "sport*" },
		mechanics = { "Football", "Timer", "Progression" },
		params = { Exploration = { mapSize = 130 }, Timer = { parSeconds = 90 }, Progression = { goalZone = 0 } },
		themes = { "Jungle", "Ice", "Night" },
		names = { "Tir au But", "Coupe du Monde", "Roi du Ballon", "But en Or" },
		pitch = "cours dans le ballon pour le frapper et trompe le gardien",
		board = true,
	},
	{
		id = "rooms",
		label = "chambres hantées",
		strong = { "doors", "rooms", "hotel*", "hotel hante", "chambre*", "chambres hantees" },
		weak = { "porte", "door" },
		mechanics = { "Rooms", "Timer", "Progression" },
		params = { Exploration = { mapSize = 140 }, Timer = { parSeconds = 120 }, Progression = { goalZone = 1 } },
		themes = { "Night" },
		names = { "L'Hôtel Sans Fin", "Porte 100", "Ne Reste Pas Là", "La Prochaine Porte" },
		pitch = "trouve la clé de chaque chambre et cache-toi dans l'armoire quand la créature passe",
		board = true,
	},
}

-- idée sans genre reconnu : on choisit parmi les premiers genres, pour qu'une ancienne
-- conversation garde le sien
local FALLBACK_COUNT = 8

local BOARD_EXTRAS = { Exploration = true, Progression = true, Collectibles = true, Timer = true, Lives = true }
-- terrains : seulement par leur recette, jamais ajoutés à un autre jeu
local TERRAINS = { Farming = true }
for _, recipe in ipairs(LIST) do
	if recipe.board and recipe.id ~= "farm" then
		TERRAINS[recipe.mechanics[1]] = true
	end
end

local BY_ID = {}
for _, recipe in ipairs(LIST) do
	BY_ID[recipe.id] = recipe
end

local THEME_SUFFIX = {
	Lava = "Édition Volcan",
	Ice = "Édition Glaciale",
	Jungle = "Édition Jungle",
	Space = "Édition Galaxie",
	Candy = "Édition Bonbon",
	Night = "Édition Nocturne",
}

-- idées de la « surprise » : genre + décor gratuit + piment
local SURPRISE_IDEAS = {
	"une tour avec de la lave qui monte",
	"un parcours difficile avec un chrono",
	"une arène de zombies avec un boss",
	"une survie contre des monstres",
	"un labyrinthe hanté",
	"une course contre la montre",
	"un simulateur de pièces",
	"une chasse au trésor avec des monstres",
	"un parcours avec 3 vies",
	"une tour difficile",
	"une défense de base",
	"un jeu de tir contre des robots",
	"un jeu des couleurs",
	"un sol qui s'effondre",
	"un pont de verre",
	"un 1, 2, 3 soleil",
	"un balai tournant",
	"des catastrophes naturelles",
	"une ferme",
	"un simulateur d'animaux",
	"un quiz",
	"une livraison de pizzas",
	"une évasion de prison",
	"un match de football",
	"un hôtel hanté",
}
local SURPRISE_THEMES = { "dans la jungle", "dans la glace", "dans la nuit" }

local OPENINGS = { "Un jeu", "Mon jeu", "Un nouveau jeu", "Mon nouveau jeu", "Notre jeu", "Encore un jeu" }
local THEME_WORD = {
	Jungle = "jungle",
	Ice = "glace",
	Night = "nuit",
	Lava = "volcan",
	Candy = "bonbons",
	Space = "espace",
}

local function hash(text)
	local h = 5381
	for i = 1, #text do
		h = (h * 33 + text:byte(i)) % 2147483647
	end
	return h
end

function Recipes.List()
	return LIST
end

function Recipes.Get(id)
	return BY_ID[id]
end

-- idée sans genre reconnu : un genre quand même, toujours le même pour la même idée
function Recipes.Fallback(seedText)
	return LIST[hash(seedText or "") % FALLBACK_COUNT + 1]
end

-- cette mécanique est-elle incompatible avec ce genre de jeu ?
function Recipes.Refuses(recipe, id)
	if table.find(recipe.mechanics, id) then
		return false
	end
	if TERRAINS[id] then
		return true
	end
	if recipe.board then
		return not (BOARD_EXTRAS[id] or table.find(recipe.accepts or {}, id))
	end
	if id == "Pets" then
		return recipe.id ~= "simulator"
	end
	return recipe.closed == true and (id == "Parkour" or id == "Checkpoints")
end

-- la recette tient-elle à cette mécanique ? (« défense sans ennemis » n'aurait plus de but)
function Recipes.Requires(recipe, id)
	return recipe.board == true and table.find(recipe.mechanics, id) ~= nil
end

function Recipes.Theme(recipe, seedText)
	return recipe.themes[hash("decor " .. (seedText or "")) % #recipe.themes + 1]
end

function Recipes.Title(recipe, theme, seedText)
	local name = recipe.names[hash("nom " .. (seedText or "")) % #recipe.names + 1]
	local suffix = theme and THEME_SUFFIX[theme]
	return suffix and (name .. " — " .. suffix) or name
end

function Recipes.ThemeWord(themeId)
	return THEME_WORD[themeId]
end

-- Phrase qui redonne toujours ce genre, même à la suite d'une autre (le dernier genre cité gagne).
-- random fait varier le nom du jeu d'une fois sur l'autre ; theme impose le décor.
function Recipes.PromptFor(id, random, theme)
	local recipe = BY_ID[id]
	local word = recipe.strong[1]
	for _, w in ipairs(recipe.strong) do
		if not w:find("*", 1, true) then
			word = w
			break
		end
	end
	local opening = random and OPENINGS[random:NextInteger(1, #OPENINGS)] or OPENINGS[1]
	local decor = THEME_WORD[theme]
	return ("%s%s : %s"):format(opening, decor and (" décor " .. decor) or "", (word:gsub("%*", "")))
end

-- random : objet Random (injectable pour les tests)
function Recipes.Surprise(random)
	local idea = SURPRISE_IDEAS[random:NextInteger(1, #SURPRISE_IDEAS)]
	return idea .. " " .. SURPRISE_THEMES[random:NextInteger(1, #SURPRISE_THEMES)]
end

return Recipes
